-- The colors of the game's text and the gags. Every change goes to the game as the command that a player would type, and
-- the panel shows what the game then says, also after somebody typed one.
local match, panels, parts, state = StickMUD.match, StickMUD.panels, StickMUD.parts, StickMUD.state
local theme, typing = StickMUD.theme, StickMUD.typing
local capital = state.capital

local inset, gap = 14, 6
-- A finger needs this much. A narrow panel is likely to be on a phone.
local narrow, forFinger = 340, 44

local panel = { id = "display", title = "Colors and gags", icon = "effects", topics = { "display" }, page = "messages",
  open = { messages = { combat = true }, channels = { channels = true }, links = { links = true },
    styles = { styles = true }, gags = { combat = true }, edit = { color = true } } }

local tabTitles = { { id = "messages", title = "Messages" }, { id = "gags", title = "Gags" },
  { id = "channels", title = "Channels" }, { id = "links", title = "Links" }, { id = "styles", title = "Headings" } }

-- ---- What a setting looks like ----------------------------------------------------------------------------------

local function hexOf(color)
  return color and (state.displayCatalog.hex[color] or color:match("^#%x%x%x%x%x%x$"))
end

-- A setting comes in the words that the player could type, a link's in fields: { effects by name, color, back, line }.
local function read(tab, value)
  local look = { effects = {} }
  if tab == "links" then
    for name, how in pairs(type(value) == "table" and value or {}) do
      if name == "color" or name == "line" then
        look[name] = how ~= "" and how or nil
      elseif name == "bg" then
        look.back = how ~= "" and how or nil
      elseif how ~= "off" then
        look.effects[name] = how
      end
    end
    return look
  end
  for word in tostring(value or ""):gmatch("[^ ]+") do
    local back = word:match("^b_(.+)$")
    if back then
      look.back = back
    elseif word == "normal" or word == "default" then
      look = { effects = {} }
    elseif hexOf(word) then
      look.color = word
    else
      look.effects[word] = "on"
    end
  end
  return look
end

local function gameColors()
  local red, green, blue = getBackgroundColor("main")
  local back = string.format("#%02x%02x%02x", red, green, blue)
  local ink = match.ink and string.format("#%02x%02x%02x", unpack(match.ink, 1, 3))
  return back, ink or theme.inkOn(back)
end

-- The text as HTML in the way the game would show it, and what lies behind it.
local function painted(text, look)
  local back, ink = gameColors()
  local fore, behind = hexOf(look.color) or ink, hexOf(look.back) or back
  local on, lines = look.effects, {}
  if on.reverse then
    fore, behind = behind, fore
  end
  for name, css in pairs({ underline = "underline", strikethru = "line-through", strikethrough = "line-through",
    overline = "overline" }) do
    if on[name] then
      lines[#lines + 1] = css
    end
  end
  table.sort(lines)
  local html = string.format('<span style="color: %s;%s">%s</span>', fore,
    lines[1] and " text-decoration: " .. table.concat(lines, " ") .. ";" or "", parts.escape(text))
  html = on.italic and "<i>" .. html .. "</i>" or html
  return on.bold and "<b>" .. html .. "</b>" or html, behind
end

local function inWords(tab, value)
  if tab ~= "links" then
    return tostring(value or "normal")
  end
  local look, words = read(tab, value), {}
  for _, effect in ipairs(state.displayCatalog.linkEffects) do
    local how = look.effects[effect.name]
    if how then
      words[#words + 1] = how == "on" and effect.name or how .. " " .. effect.name
    end
  end
  for _, one in ipairs({ { "color", look.color }, { "background", look.back }, { "line color", look.line } }) do
    if one[2] then
      words[#words + 1] = one[1] .. " " .. one[2]
    end
  end
  return words[1] and table.concat(words, ", ") or "normal"
end

-- ---- What is chosen in the editor ---------------------------------------------------------------------------------

local function groupOf(tab, id)
  for _, group in ipairs(state.displayCatalog.groups) do
    if group.tab == tab and group.id == id then
      return group
    end
  end
end

-- What the editor is about, or nil when the game has it no more: { tab, name, desc, command, items, gag }.
local function subject()
  local at = panel.editing
  local group = at and groupOf(at.tab, at.group)
  if not group then
    return nil
  end
  if not at.item then
    return { tab = at.tab, name = "All of " .. group.name, desc = group.desc, command = group.command,
      items = group.items }
  end
  for _, item in ipairs(group.items) do
    if item.id == at.item then
      return { tab = at.tab, name = item.name, desc = item.desc, command = item.command, items = { item }, one = item }
    end
  end
end

-- What get() gives for all of them, or "mixed".
local function common(about, get)
  local first
  for i, item in ipairs(about.items) do
    local value = get(read(about.tab, state.display[about.tab][item.id])) or "none"
    if i > 1 and value ~= first then
      return "mixed"
    end
    first = value
  end
  return first
end

local function effectsOf(tab)
  return tab == "links" and state.displayCatalog.linkEffects or state.displayCatalog.effects
end

local function press(command)
  typing.press(command, true)
end

-- A heading takes only a whole setting, so what it has now goes along. what is an effect's name, "color" or "back".
local function setStyle(about, what, value)
  local look, words = read(about.tab, state.display[about.tab][about.one.id]), {}
  if what == "color" or what == "back" then
    look[what] = value
  else
    look.effects[what] = value
  end
  for _, effect in ipairs(effectsOf(about.tab)) do
    if look.effects[effect.name] then
      words[#words + 1] = effect.name
    end
  end
  words[#words + 1] = look.color
  words[#words + 1] = look.back and "b_" .. look.back
  press(about.command .. " to " .. (words[1] and table.concat(words, " ") or "normal"))
end

local function setEffect(about, effect, value)
  if about.tab == "styles" then
    setStyle(about, effect.name, value ~= "off" and value or nil)
  else
    press(string.format("%s to %s %s", about.command, effect.flag, value))
  end
end

local flags = { color = "-c", back = "-bg", line = "-d" }

-- No name takes the color off.
local function setColor(about, what, name)
  if about.tab == "styles" then
    setStyle(about, what, name)
  else
    press(string.format("%s to %s %s", about.command, flags[what], name or "delete"))
  end
end

-- ---- What the pages consist of ------------------------------------------------------------------------------------

local function reach(wide, least)
  return math.max(least, wide < narrow and forFinger or 0)
end

local function clickable(label, name, tip, onClick)
  parts.tip(label, tip, name)
  parts.click(label, function(which)
    if which == "LeftButton" then
      onClick()
    end
  end)
end

-- A title that opens and closes what is under it.
local function fold(form, list, id, title)
  local opened = panel.open[list]
  form.own(function(sheet, page, x, y, wide)
    local size = panel.textSize
    local high = reach(wide, math.floor(size * 2.2))
    local row = sheet.label(id .. "_fold", "row_link", x, y, wide, high)
    clickable(row, title .. (opened[id] and ", open" or ", closed"), nil, function()
      opened[id] = not opened[id] or nil
      panels.refresh("display")
    end)
    local side = 18
    local icon = sheet.take(id .. "_sign", function()
      return parts.icon("right", page, { 0, 0, side, side }, "ink", id .. "_sign")
    end)
    icon.setIcon(opened[id] and "down" or "right")
    parts.place(icon, x, y + math.floor((high - side) / 2), side, side)
    local words = sheet.label(id .. "_title", "text", x + side + 8, y, wide - side - 8, high,
      "<b>" .. parts.escape(title) .. "</b>", size)
    words:enableClickthrough()
    return high + 2
  end)
  return opened[id]
end

local function gagSwitch(sheet, page, id, item)
  local options = { { id = "show", text = capital(item.shown) }, { id = "hide", text = capital(item.hidden) } }
  local switch = sheet.take(id .. "_gag", function()
    return parts.switch(page, { 0, 0, 10, 10 }, { id = id .. "_gag", name = item.name, options = options,
      size = panel.textSize, onChange = function(way)
        press(item.command .. " " .. way)
        -- The switch shows what the game says, not what was pressed.
        panels.refresh("display")
      end })
  end)
  switch.set(state.display.gags[item.id] == 1 and "hide" or "show")
  return switch
end

local function switchWidth(item)
  local wide = 0
  for _, word in ipairs({ item.shown, item.hidden }) do
    wide = math.max(wide, parts.width("<b>" .. parts.escape(capital(word)) .. "</b>", panel.textSize) + 20)
  end
  return wide * 2
end

-- One setting: its name, drawn as its messages are, what it is for, and a switch when a gag goes with it. A click opens
-- the editor. row: id, name, look (or nil), desc, says, onClick, gag.
local function drawRow(form, row)
  form.own(function(sheet, page, x, y, wide)
    local size = panel.textSize
    local line, tall = math.floor(size * 1.7) + 4, reach(wide, math.floor(size * 1.9) + 2)
    local switchWide = row.gag and switchWidth(row.gag) or 0
    local html, behind = parts.escape(row.name), nil
    if row.look then
      html, behind = painted(row.name, row.look)
    else
      html = "<b>" .. html .. "</b>"
    end
    local nameWide = parts.width(html, size) + (behind and 16 or 0)
    local beside = switchWide > 0 and nameWide + 12 + switchWide <= wide
    local top = beside and math.max(line, tall) or line
    local words, lines = parts.wrap(capital(row.desc or ""), wide, size - 1)
    local wordsHigh = row.desc and math.ceil(lines * (size - 1) * 1.5) or 0
    local high = math.max(5 + top + wordsHigh + (switchWide > 0 and not beside and tall + 4 or 0) + 6,
      row.onClick and wide < narrow and forFinger or 0)
    local base = sheet.label(row.id, row.onClick and "row_link" or "row", x, y, wide, high)
    clickable(base, row.name .. (row.says and ": " .. row.says or "") .. (row.desc and ". " .. capital(row.desc) or "")
      .. (row.onClick and ". Change it" or ""), row.onClick and "Change " .. row.name or nil, row.onClick or function() end)
    sheet.label(row.id .. "_name", behind and "sample" or "text", x, y + 5 + math.floor((top - line) / 2),
      math.min(nameWide, wide), line, html, size, behind and "center" or nil, behind):enableClickthrough()
    if row.desc then
      sheet.label(row.id .. "_desc", "dim", x, y + 5 + top, wide, wordsHigh, words, size - 1):enableClickthrough()
    end
    if row.gag then
      local switch = gagSwitch(sheet, page, row.id, row.gag)
      if beside then
        parts.place(switch, x + wide - switchWide, y + 5 + math.floor((top - tall) / 2), switchWide, tall)
      else
        parts.place(switch, x, y + 5 + top + wordsHigh + 4, math.min(switchWide, wide), tall)
      end
    end
    return high + 2
  end)
end

-- Tiles side by side, as many on a line as fit. A tile: id, text, name, tip, kind, detail, onClick.
local function drawTiles(form, list)
  form.own(function(sheet, _, x, y, wide)
    local size, least = panel.textSize, 0
    for _, tile in ipairs(list) do
      least = math.max(least, parts.width("<b>" .. parts.escape(tile.text) .. "</b>", size) + 18)
    end
    local count = math.max(math.min(#list, math.floor((wide + gap) / (least + gap))), 1)
    local each, high = math.floor((wide - (count - 1) * gap) / count), reach(wide, math.floor(size * 1.6) + 14)
    each = math.min(each, math.max(least, 130))
    for i, tile in ipairs(list) do
      local column, row = (i - 1) % count, math.floor((i - 1) / count)
      local text = parts.escape(tile.text)
      local label = sheet.label(tile.id, tile.kind, x + column * (each + gap), y + row * (high + gap), each, high,
        tile.chosen and "<b>" .. text .. "</b>" or text, size, "center", tile.detail)
      clickable(label, tile.name .. (tile.chosen and ", chosen" or ""), tile.tip, tile.onClick)
    end
    return math.ceil(#list / count) * (high + gap)
  end)
end

-- ---- The lists -------------------------------------------------------------------------------------------------

local function edit(tab, group, item)
  return function()
    panel.editing = { tab = tab, group = group.id, item = item and item.id }
    panels.refresh("display")
  end
end

local gagOf

local function wholeGroup(form, tab, group)
  if not group.command then
    return
  end
  if tab == "gags" then
    local hidden = 0
    for _, item in ipairs(group.items) do
      hidden = hidden + (state.display.gags[item.id] == 1 and 1 or 0)
    end
    form.words(group.id .. "_all", string.format("%s: %d of %d hidden or shortened.", capital(group.desc or group.name),
      hidden, #group.items), "dim")
    form.buttons({
      { id = group.id .. "_hide", text = "Hide all", tip = "Hide " .. (group.desc or group.name),
        onClick = function() press(group.command .. " hide") end },
      { id = group.id .. "_show", text = "Show all", tip = "Show " .. (group.desc or group.name),
        onClick = function() press(group.command .. " show") end },
    })
    return
  end
  drawRow(form, { id = group.id .. "_all", name = "All of " .. group.name, desc = group.desc,
    onClick = edit(tab, group) })
end

local function fillList(form)
  local tab, any = panel.page, false
  if tab ~= "gags" then
    form.words("how", "Click a name to change how it looks.", "dim")
  end
  for _, group in ipairs(state.displayCatalog.groups) do
    if group.tab == tab then
      any = true
      if fold(form, tab, group.id, group.name) then
        wholeGroup(form, tab, group)
        -- The groups above it hold each of these already.
        for _, item in ipairs(group.id == "others" and {} or group.items) do
          local value = state.display[tab][item.id]
          local id = group.id .. "_" .. item.id:gsub(" ", "_")
          if tab == "gags" then
            local on = value == 1
            drawRow(form, { id = id, name = capital(item.name), desc = on and item.hiddenDesc or item.shownDesc,
              says = on and item.hidden or item.shown, gag = item })
          else
            drawRow(form, { id = id, name = item.name, look = read(tab, value), desc = item.desc,
              says = inWords(tab, value), gag = tab == "messages" and gagOf(item.id) or nil,
              onClick = edit(tab, group, item) })
          end
        end
        form.gap(6)
      end
    end
  end
  if not any then
    form.words("none", tab == "links" and "Your links can't be colored here, because Mudlet did not say that it shows "
      .. "links." or "The game has nothing to set here.", "dim")
  end
end

-- The gag of a message, which has the same id.
function gagOf(id)
  for _, group in ipairs(state.displayCatalog.groups) do
    if group.tab == "gags" then
      for _, item in ipairs(group.items) do
        if item.id == id then
          return item
        end
      end
    end
  end
end

-- ---- The editor --------------------------------------------------------------------------------------------------

local function fillEffects(form, about)
  local kinds = {}
  for _, effect in ipairs(effectsOf(about.tab)) do
    local now = common(about, function(look) return look.effects[effect.name] or "off" end)
    if #effect.values > 2 then
      local options = {}
      for i, value in ipairs(effect.values) do
        options[i] = { id = value, text = capital(value) }
      end
      kinds[#kinds + 1] = { effect, options, now }
    else
      local on = now == "on"
      kinds.tiles = kinds.tiles or {}
      table.insert(kinds.tiles, { id = "effect_" .. effect.name, text = capital(effect.name), chosen = on,
        kind = on and "tile_on" or "tile", name = string.format("%s: %s", capital(effect.name), now),
        tip = string.format("Turn %s %s", effect.name, on and "off" or "on"),
        onClick = function() setEffect(about, effect, on and "off" or "on") end })
    end
  end
  if kinds.tiles then
    drawTiles(form, kinds.tiles)
  end
  for _, one in ipairs(kinds) do
    local effect, options, now = unpack(one)
    form.choice("effect_" .. effect.name, capital(effect.name), options, now, function(value)
      setEffect(panel.about, effect, value)
      panels.refresh("display")
    end)
    form.gap(6)
  end
end

local function fillColors(form, about, what, title)
  local now = common(about, function(look) return look[what] end)
  if not fold(form, "edit", what, title .. ": " .. now) then
    return
  end
  local tiles = {}
  if now ~= "none" then
    tiles[1] = { id = what .. "_none", text = "None", kind = "tile", name = title .. ": none",
      tip = "Take the color off", onClick = function() setColor(about, what) end }
  end
  for _, name in ipairs(state.displayCatalog.colors) do
    tiles[#tiles + 1] = { id = what .. "_" .. name, text = name, kind = "swatch", chosen = now == name,
      detail = { fill = hexOf(name), chosen = now == name },
      name = title .. ": " .. name, onClick = function() setColor(about, what, name) end }
  end
  form.gap(4)
  drawTiles(form, tiles)
end

local function fillEditor(form)
  local about = panel.about
  local value = about.one and state.display[about.tab][about.one.id]
  form.own(function(sheet, _, x, y, wide)
    local size = math.floor(panel.textSize * 1.25)
    local look = { effects = {} }
    if about.one then
      look = read(about.tab, value)
    else
      for _, effect in ipairs(effectsOf(about.tab)) do
        local how = common(about, function(one) return one.effects[effect.name] or "off" end)
        look.effects[effect.name] = how ~= "off" and how ~= "mixed" and how or nil
      end
      for _, what in ipairs({ "color", "back" }) do
        local color = common(about, function(one) return one[what] end)
        look[what] = color ~= "mixed" and color ~= "none" and color or nil
      end
    end
    local html, behind = painted(about.name, look)
    local high = math.floor(size * 2.2)
    local label = sheet.label("sample", "sample", x, y, wide, high, html, size, "center", behind)
    parts.tip(label, nil, "How it looks: " .. about.name)
    return high + 8
  end)
  if about.desc then
    form.words("desc", capital(about.desc) .. ".", "dim")
  end
  local mixed = "They differ now. A change here goes to all of them."
  form.words("now", about.one and "Now: " .. inWords(about.tab, value) or mixed)
  local gag = about.one and about.tab == "messages" and gagOf(about.one.id)
  if gag then
    form.own(function(sheet, page, x, y, wide)
      local high = reach(wide, math.floor(panel.textSize * 1.9) + 2)
      parts.place(gagSwitch(sheet, page, "edit_" .. about.one.id:gsub(" ", "_"), gag), x, y,
        math.min(switchWidth(gag), wide), high)
      return high + 8
    end)
  end
  form.gap(4)
  fillEffects(form, about)
  fillColors(form, about, "color", "Text color")
  fillColors(form, about, "back", "Background")
  if about.tab == "links" then
    fillColors(form, about, "line", "Line color")
  else
    form.gap(8)
    local word = about.tab == "styles" and "default" or "normal"
    form.buttons({ { id = "normal", text = about.tab == "styles" and "The game's own color" or "No color or effects",
      onClick = function() press(about.command .. " to " .. word) end } })
  end
end

-- ---- The panel --------------------------------------------------------------------------------------------------

function panel:tabs()
  return tabTitles, self.page
end

function panel:pickTab(id)
  self.page, self.editing = id, nil
end

local function undo()
  local gags = state.displayLast == "gag" or not state.displayLast and panel.page == "gags"
  press(gags and "gag undo" or "colors undo")
end

function panel:build(box)
  self.forms = {}
  self.back = parts.button(box, { 0, 0, 10, 10 }, { id = "back", icon = "left", text = "Back",
    tip = "Back to the list", onClick = function()
      self.editing = nil
      panels.refresh("display")
    end })
  self.undo = parts.button(box, { 0, 0, 10, 10 }, { id = "undo", text = "Undo",
    tip = "Take back your last change", onClick = undo })
end

function panel:draw()
  state.askDisplay()
  local ready = state.display and state.displayCatalog
  self.about = ready and subject() or nil
  local editing = self.about ~= nil
  local wide, size = self.w, self.textSize
  local high = reach(wide, math.floor(size * 1.9) + 2)
  parts.shown(self.back, editing)
  parts.shown(self.undo, ready ~= nil)
  local backWide, undoWide = parts.width("Back", size) + 48, parts.width("Undo", size) + 28
  parts.place(self.back, inset, gap, backWide, high)
  parts.place(self.undo, wide - inset - undoWide, gap, undoWide, high)
  local top = ready and high + 2 * gap or 0
  -- Each setting has a page of its own, so that it begins at its top.
  local id = not ready and "wait" or editing and "edit_" .. (self.editing.item or "all_" .. self.editing.group)
    :gsub(" ", "_") .. "_" .. self.editing.tab or self.page
  if self.shownEditor and self.shownEditor ~= id and self.forms[self.shownEditor] then
    self.forms[self.shownEditor]:hide()
    self.forms[self.shownEditor]:delete()
    self.forms[self.shownEditor], self.shownEditor = nil, nil
  end
  self.shownEditor = editing and id or nil
  self.forms[id] = self.forms[id] or parts.form(self.box, id, { 0, 0, "100%", "100%" })
  for name, form in pairs(self.forms) do
    parts.shown(form, name == id)
  end
  local form = self.forms[id]
  parts.place(form, 0, top, "100%", "100%-" .. top)
  form.draw(size, not ready and function()
    form.words("wait", state.display and "Asking the game for its colors." or state.standing() == "Waiting for the game"
      and "The game does not tell the GUI about colors and gags yet. Type “colors” or “gag” in the game."
      or "Your colors and gags arrive when you sign in.", "dim")
  end or editing and fillEditor or fillList)
end

panels.register(panel)
