local parts = StickMUD.parts

local scrollBar, inset = 12, 12
-- The pictures of the banners are 480 by 102. In this much of their width, at the right, only ink can be read.
local bannerWide, bannerShape, bannerStrong = 480, 480 / 102, 0.396
-- As in the theme's small boxes, so that a row's words stand on one line with those in its buttons.
local lower = "3px 0px 0px 0px"

local function plain(html)
  return (html:gsub("<br/?>", ", "):gsub("<[^>]*>", ""):gsub("&nbsp;", " "):gsub("&lt;", "<"):gsub("&gt;", ">")
    :gsub("&quot;", '"'):gsub("&#39;", "'"):gsub("&amp;", "&"))
end

-- Mudlet styles only what is there when the sheet is set, so whoever makes a scroll box, a console or the map asks for
-- this.
function parts.styleProfile()
  local css = StickMUD.theme.css
  setProfileStyleSheet(css("scroll") .. css("mapper", parts.tinted("down", "dim")))
end

-- Whether two items look the same. What their functions do is not asked.
local function alike(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b or type(a) == "function" and type(b) == "function"
  end
  for name, value in pairs(a) do
    if not alike(value, b[name]) then
      return false
    end
  end
  for name in pairs(b) do
    if a[name] == nil then
      return false
    end
  end
  return true
end

-- A box whose content can be higher than itself. The names of the labels in it begin with its own.
function parts.scroll(parent, id, box)
  local scroll = Geyser.ScrollBox:new({ name = parent.name .. "_" .. id, x = box[1], y = box[2], width = box[3],
    height = box[4] }, parent)
  parts.raisePopup()
  parts.styleProfile()
  -- Mudlet adds the room that is free at the content's left once more at its right, and a page with an inset would move
  -- sideways. This leaves none at the left, and 8 pixels at the end of what begins lower than that. It also keeps the
  -- content from ever being empty: Mudlet would then leave the box as high, and as far down, as it was.
  parts.label(scroll, "top", { 0, 8, 1, 1 }, "text")
  return scroll
end

-- options: rowHeight, empty (words for no rows), id, box ({ x, y, w, h }), size (of the text, in pixels). The words and
-- the size are also the list's own fields, to change them. With steady a row is drawn again only when it changed, for
-- long lists, and knows when the mouse is on it; values() is not for those.
-- A row: key, text and note (plain; the note is a second line), wraps (the note takes as many lines, and the row as
-- much height, as it needs), or html instead of both, right (plain), icon, iconToken, portrait (a path), tip, name,
-- onClick, onMenu (right-click), actions, heading, last (no line below), dim, indent (in steps as wide as an icon).
-- A row with a note also takes: pointed (the note while the mouse is on it, if steady), textToken (the color of the
-- text), tag (a few letters after the text), heart (true for one after that), framed (a line of gold around the
-- portrait), banner (a path) and moves (a light goes over the text while the mouse is on it, if steady). The light and
-- the color stay away from a text that reaches the strong part of the banner.
-- An action: text, tip, onClick, and mark, true for a sign that only takes the click along.
function parts.list(parent, options)
  local list = parts.scroll(parent, options.id or "list", options.box or { 0, 0, "100%", "100%" })
  list.size, list.empty = options.size, options.empty
  local rows, free, last = {}, {}, nil
  local empty = parts.label(list, "empty", { 0, 0, "100%", 60 }, "dim")
  parts.style(empty, "dim", nil, "0px " .. inset .. "px")
  local count = 0

  local function ground(row)
    local item = row.item
    local link = item.onClick ~= nil or item.onMenu ~= nil
    local kind = item.last and (link and "spot" or "text")
      or link and (item.banner and "row_banner" or "row_link") .. (row.on and "_on" or "") or "row"
    parts.style(row.base, kind)
  end

  -- What lies over the row takes the mouse from it, so the row remembers which of its labels has it.
  local function watch(row, label)
    local function point(on)
      row.on = on
      local turn = row.turn or ground
      turn(row)
    end
    label:setOnEnter(function() point(label) end)
    label:setOnLeave(function()
      if row.on == label then
        point(nil)
      end
    end)
  end

  local function make()
    count = count + 1
    local row = { id = "row" .. count, parts = {}, signs = {}, actions = {} }
    row.base = parts.label(list, row.id, { 0, 0, 10, 10 }, "row")
    row.text = parts.label(list, row.id .. "_text", { 0, 0, 10, 10 }, "text")
    row.text:enableClickthrough()
    if options.steady then
      watch(row, row.base)
    end
    return row
  end

  local function hideRest(row, from)
    for i = from, #row.actions do
      parts.shown(row.actions[i], false)
    end
  end

  local function hide(row)
    parts.shown(row.base, false)
    parts.shown(row.text, false)
    for _, part in pairs(row.parts) do
      parts.shown(part, false)
    end
    for _, sign in pairs(row.signs) do
      parts.shown(sign, false)
    end
    row.on, row.turn = nil, nil
    parts.still(row.text)
    hideRest(row, 1)
    row.drawn = nil
  end

  local function firstLine(item, room, size)
    return "<b>" .. parts.escape(parts.shorten(tostring(item.text or ""), room, size, "text", true)) .. "</b>"
  end

  -- The text above its note, as HTML, and how high that is.
  local function twoLines(item, room, size, token, on)
    local color, text = StickMUD.theme.color, firstLine(item, room, size)
    if token then
      text = string.format('<span style="color: %s;">%s</span>', color(token), text)
    end
    local note = item.wraps and parts.wrap(item.note, room, size - 1)
      or parts.escape(parts.shorten(on and item.pointed or item.note, room, size - 1))
    local html = string.format('%s<br><span style="font-size: %dpx; color: %s;">%s</span>', text, size - 1,
      color(item.banner and "ink" or "dim"), note)
    return html, select(2, parts.width(html, size))
  end

  -- At the right end of the row. What comes back is where its strong part begins, which no colored name may reach.
  local function banner(row, path, y, w, high)
    local tall = high - 1
    local wide = math.floor(tall * bannerShape + 0.5)
    if not row.parts.banner then
      row.parts.banner = parts.label(list, row.id .. "_banner", { 0, 0, 10, 10 }, "text")
      row.parts.banner:enableClickthrough()
      row.parts.banner:lower()
      row.base:lower()
    end
    -- Mudlet makes the content of a scroll box too narrow when something in it begins left of the box.
    local fits = math.min(wide, w)
    if fits < wide then
      local cut = math.floor((1 - fits / wide) * bannerWide + 0.5)
      parts.style(row.parts.banner, "picture_cut", { path = path, left = cut })
    else
      parts.style(row.parts.banner, "icon", path)
    end
    parts.place(row.parts.banner, w - fits, y, fits, tall)
    return w - bannerStrong * wide
  end

  -- The tag and the heart behind the text, as far as there is room. The heart gets it first.
  local function signs(row, item, left, top, room, size)
    local at, first = parts.width(firstLine(item, room, size), size)
    local side = math.floor(size * 1.1)
    local heart = item.heart and at + 6 + side <= room
    local letters = item.tag and "<b>" .. parts.escape(item.tag) .. "</b>"
    local wide = letters and parts.width(letters, size - 3, "mono") + 12
    local tag = wide and at + 7 + wide + (heart and 6 + side or 0) <= room
    if tag then
      row.signs.tag = row.signs.tag or parts.label(list, row.id .. "_tag", { 0, 0, 10, 10 }, "tag")
      if not row.signs.tag.quiet then
        row.signs.tag.quiet = true
        row.signs.tag:enableClickthrough()
      end
      local tall = math.floor(size * 1.2)
      parts.place(row.signs.tag, left + at + 7, top + math.floor((first - tall) / 2), wide, tall)
      parts.write(row.signs.tag, letters, size - 3, "center")
      at = at + 7 + wide
    end
    if heart then
      local sign = row.signs.heart
      if not sign then
        sign = parts.icon("heart", list, { 0, 0, 10, 10 }, "heart", row.id .. "_heart")
        row.signs.heart = sign
        parts.tip(sign, "Supports StickMUD")
        watch(row, sign)
        sign:setAccessibleRole("text")
        if item.onClick then
          -- Not parts.click, which would make it a second button beside the row.
          sign:setClickCallback(function(event) row.base.pressed(event.button) end)
          sign:setCursor("PointingHand")
        end
      end
      parts.place(sign, left + at + 6, top + math.floor((first - side) / 2), side, side)
    end
    for name, sign in pairs(row.signs) do
      parts.shown(sign, name == "tag" and tag or name == "heart" and heart or false)
    end
  end

  -- Only for a row with neither portrait nor actions.
  local function wrappedHeight(item, w, size)
    local side = math.floor(size * 1.3)
    local room = w - 2 * inset - (item.indent or 0) * (side + 9) - (item.icon and side + 9 or 0)
    if item.right and item.right ~= "" then
      room = room - parts.width(parts.escape(item.right), size - 1, "mono") - 8
    end
    return select(2, twoLines(item, math.max(room, 0), size)) + 10
  end

  local function action(row, i, what, right, y, high, size)
    local label = row.actions[i]
    if not label then
      label = parts.label(list, row.id .. "_action" .. i, { 0, 0, 10, 10 }, "button")
      row.actions[i] = label
      if options.steady then
        watch(row, label)
      end
    end
    parts.style(label, what.mark and (row.item.banner and "chip_solid" or "chip") or "button")
    local tall = math.min(high - 8, math.floor(size * 1.75))
    local wide = parts.width(parts.escape(what.text), size - 1) + 16
    parts.place(label, right - wide, y + math.floor((high - tall) / 2), wide, tall)
    parts.shown(label, true)
    parts.write(label, parts.escape(what.text), size - 1, "center")
    parts.tip(label, what.tip, what.tip or what.text)
    parts.click(label, what.onClick and function(which)
      if which == "LeftButton" then
        row.item.actions[i].onClick()
      end
    end or nil)
    return wide
  end

  local function fill(row, item, y, w, high, size)
    local link = item.onClick ~= nil or item.onMenu ~= nil
    row.turn = nil
    -- What shows under the resting mouse is entered at once, so a row that is used again must not show where it was.
    parts.place(row.base, 0, y, w, high)
    parts.shown(row.base, true)

    local side = math.floor(size * 1.3)
    local left = inset + (item.indent or 0) * (side + 9)
    if item.portrait then
      local tall = high - 10
      local wide = math.floor(tall * 208 / 232)
      row.parts.portrait = row.parts.portrait or parts.portrait(list, { 0, 0, 10, 10 }, row.id .. "_portrait")
      row.parts.portrait.set(item.portrait, item.framed)
      parts.place(row.parts.portrait, left, y + 5, wide, tall)
      left = left + wide + 10
    end
    if item.icon then
      local token = item.iconToken or "dim"
      local icon = row.parts.icon
      if not icon then
        icon = parts.icon(item.icon, list, { 0, 0, 10, 10 }, token, row.id .. "_icon")
        row.parts.icon = icon
      elseif row.icon ~= item.icon then
        icon.setIcon(item.icon)
      end
      row.icon = item.icon
      icon.setToken(token)
      parts.place(icon, left, y + math.floor((high - side) / 2), side, side)
      left = left + side + 9
    end
    local calm = item.banner and banner(row, item.banner, y, w, high) or w
    for name, part in pairs(row.parts) do
      parts.shown(part, item[name] ~= nil and item[name] ~= "")
    end
    if item.html or not item.note then
      for _, sign in pairs(row.signs) do
        parts.shown(sign, false)
      end
    end

    local value = item.right ~= "" and item.right or nil
    local right = w - inset
    local actions = item.actions or {}
    for i = #actions, 1, -1 do
      right = right - action(row, i, actions[i], right, y, high, size) - 6
    end
    hideRest(row, #actions + 1)
    if value then
      local wide = parts.width(parts.escape(value), size - 1, "mono")
      row.parts.right = row.parts.right or parts.label(list, row.id .. "_right", { 0, 0, 10, 10 }, "mono")
      if not row.parts.right.quiet then
        row.parts.right.quiet = true
        row.parts.right:enableClickthrough()
        parts.style(row.parts.right, "mono", nil, lower)
      end
      parts.shown(row.parts.right, true)
      parts.place(row.parts.right, right - wide, y, wide, high)
      parts.write(row.parts.right, parts.escape(value), size - 1, "right")
      right = right - wide - 8
    end

    local room = math.max(right - left, 0)
    local kind = item.heading and "heading" or item.dim and "dim" or "text"
    local big = item.heading and math.floor(size * 1.35) or size
    local html, whole, glows = item.html, item.html and plain(item.html), false
    if not html then
      whole = tostring(item.text or "")
      if item.note then
        local token, tall = item.textToken, nil
        glows = item.moves
        if (token or glows) and left + parts.width(firstLine(item, room, size), size) > calm then
          token, glows = nil, false
        end
        html, tall = twoLines(item, room, size, token)
        if item.tag or item.heart or next(row.signs) then
          signs(row, item, left, y + math.floor((high - tall) / 2), room, size)
        end
        if options.steady then
          function row.turn()
            local line, needs = html, tall
            if row.on then
              line, needs = twoLines(item, room, size, token, true)
            end
            ground(row)
            -- The words stand in the middle. The other line can be less high, and the name must not move for that.
            parts.place(row.text, left, y, room, high + needs - tall)
            if row.on and glows then
              local note = line:sub(line:find("<br>", 1, true), -1)
              parts.gleam(row.text, parts.shorten(tostring(item.text), room, size, "text", true), token, size,
                function(name) return "<b>" .. name .. "</b>" .. note end)
            else
              parts.still(row.text)
              parts.write(row.text, line, size)
            end
          end
        end
        whole = whole .. ", " .. item.note
      else
        html = parts.escape(parts.shorten(whole, room, big, kind))
      end
    end
    parts.shown(row.text, true)
    parts.style(row.text, kind, nil, not item.heading and not item.html and not item.note and lower or nil)
    parts.place(row.text, left, y, room, high)
    if not (row.on and glows) then
      parts.still(row.text)
    end
    -- The row's own name says all of it. A space makes this label silent: without a name Mudlet would tell a screen
    -- reader its text, and each step of the light as a new one.
    parts.tip(row.text, nil, item.name and item.note and " " or "")
    parts.write(row.text, html, big)
    parts.tip(row.base, item.tip or not item.html and html:find("…", 1, true) and whole or nil,
      item.name or item.tip or whole)
    parts.click(row.base, link and function(which)
      local fn = which == "LeftButton" and row.item.onClick or which == "RightButton" and row.item.onMenu
      if fn then
        fn()
      end
    end or nil)
    -- What hid above may have taken the mouse along, when there was no turn yet to say so.
    row.on = row.on and not row.on.hidden and row.on or nil
    ground(row)
    if row.on and row.turn then
      row.turn()
    end
  end

  function list.set(items)
    last = items
    local size = list.size or 14
    local w, h = list:get_width(), list:get_height()
    local high = math.floor(options.rowHeight * size / 14 + 0.5)
    local headingHigh = math.floor(size * 2.3)
    local function heights()
      local all, total = {}, 0
      for i, item in ipairs(items) do
        local wrapped = item.note and item.wraps
        all[i] = item.heading and headingHigh or wrapped and math.max(wrappedHeight(item, w, size), high) or high
        total = total + all[i]
      end
      return all, total
    end
    local tall, total = heights()
    if total > h then
      w = w - scrollBar
      tall = heights()
    end

    local used, y = {}, 0
    for i, item in ipairs(items) do
      local key = item.key or i
      -- Two rows with one key would share their widgets.
      if used[key] then
        key = key .. "#" .. i
      end
      used[key] = item
    end
    for key, row in pairs(rows) do
      if not used[key] then
        hide(row)
        free[#free + 1] = row
        rows[key] = nil
      end
    end
    local seen = {}
    for i, item in ipairs(items) do
      local key = item.key or i
      if seen[key] then
        key = key .. "#" .. i
      end
      seen[key] = true
      local row = rows[key] or table.remove(free) or make()
      local drawn = options.steady and { item = item, y = y, w = w, high = tall[i], size = size,
        mode = StickMUD.theme.mode, accent = StickMUD.theme.accent }
      rows[key], row.item = row, item
      if not (drawn and row.drawn and alike(drawn, row.drawn)) then
        fill(row, item, y, w, tall[i], size)
      end
      row.drawn = drawn
      y = y + tall[i]
    end

    local none = #items == 0 and list.empty ~= nil
    parts.shown(empty, none)
    if none then
      local words, lines = parts.wrap(list.empty, w - 2 * inset, size)
      parts.write(empty, words, size)
      parts.place(empty, 0, 0, "100%", math.floor(lines * size * 1.5) + 16)
    end
  end

  -- New values for the right end of rows, by key. The font is mono, so as long as a value keeps its length nothing
  -- else has to be drawn.
  function list.values(values)
    local moved = false
    for key, value in pairs(values) do
      local row = rows[key]
      local old = row and tostring(row.item.right or "")
      if row and old ~= value then
        moved = moved or #old ~= #value
        row.item.right = value
        if not moved then
          parts.write(row.parts.right, parts.escape(value), (list.size or 14) - 1, "right")
        end
      end
    end
    if moved then
      list.set(last)
    end
  end

  function list.fit()
    if last then
      list.set(last)
    end
  end

  return list
end
