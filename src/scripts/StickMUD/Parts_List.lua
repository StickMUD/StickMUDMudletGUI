local parts = StickMUD.parts

local scrollBar, inset = 12, 12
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
-- the size are also the list's own fields, to change them.
-- A row: key, text and note (plain; the note is a second line), wraps (the note takes as many lines, and the row as
-- much height, as it needs), or html instead of both, right (plain), icon, iconToken, portrait (a path), tip, name,
-- onClick, onMenu (right-click), actions, heading, last (no line below), dim, indent (in steps as wide as an icon).
-- An action: text, tip, onClick, and mark, true for a sign that only takes the click along.
function parts.list(parent, options)
  local list = parts.scroll(parent, options.id or "list", options.box or { 0, 0, "100%", "100%" })
  list.size, list.empty = options.size, options.empty
  local rows, free, last = {}, {}, nil
  local empty = parts.label(list, "empty", { 0, 0, "100%", 60 }, "dim")
  parts.style(empty, "dim", nil, "0px " .. inset .. "px")
  local count = 0

  local function make()
    count = count + 1
    local row = { id = "row" .. count, parts = {}, actions = {} }
    row.base = parts.label(list, row.id, { 0, 0, 10, 10 }, "row")
    row.text = parts.label(list, row.id .. "_text", { 0, 0, 10, 10 }, "text")
    row.text:enableClickthrough()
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
    hideRest(row, 1)
  end

  -- The text above its note, as HTML, and how high that is.
  local function twoLines(item, room, size)
    local text = parts.escape(parts.shorten(tostring(item.text or ""), room, size, "text", true))
    local note = item.wraps and parts.wrap(item.note, room, size - 1)
      or parts.escape(parts.shorten(item.note, room, size - 1))
    local html = string.format('<b>%s</b><br><span style="font-size: %dpx; color: %s;">%s</span>', text, size - 1,
      StickMUD.theme.color("dim"), note)
    return html, select(2, parts.width(html, size))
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
    end
    parts.style(label, what.mark and "chip" or "button")
    local tall = math.min(high - 8, math.floor(size * 1.75))
    local wide = parts.width(parts.escape(what.text), size - 1) + 16
    parts.shown(label, true)
    parts.place(label, right - wide, y + math.floor((high - tall) / 2), wide, tall)
    parts.write(label, parts.escape(what.text), size - 1, "center")
    parts.tip(label, what.tip, what.tip or what.text)
    parts.click(label, function(which)
      if which == "LeftButton" then
        what.onClick()
      end
    end)
    return wide
  end

  local function fill(row, item, y, w, high, size)
    local link = item.onClick ~= nil or item.onMenu ~= nil
    parts.shown(row.base, true)
    parts.place(row.base, 0, y, w, high)
    parts.style(row.base, item.last and (link and "spot" or "text") or link and "row_link" or "row")

    local side = math.floor(size * 1.3)
    local left = inset + (item.indent or 0) * (side + 9)
    if item.portrait then
      local tall = high - 10
      local wide = math.floor(tall * 208 / 232)
      row.parts.portrait = row.parts.portrait or parts.portrait(list, { 0, 0, 10, 10 }, row.id .. "_portrait")
      row.parts.portrait.set(item.portrait)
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
    for name, part in pairs(row.parts) do
      parts.shown(part, item[name] ~= nil and item[name] ~= "")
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
    local html, whole = item.html, item.html and plain(item.html)
    if not html then
      whole = tostring(item.text or "")
      if item.note then
        html = twoLines(item, room, size)
        whole = whole .. ", " .. item.note
      else
        html = parts.escape(parts.shorten(whole, room, big, kind))
      end
    end
    parts.shown(row.text, true)
    parts.style(row.text, kind, nil, not item.heading and not item.html and not item.note and lower or nil)
    parts.place(row.text, left, y, room, high)
    parts.write(row.text, html, big)
    parts.tip(row.base, item.tip or not item.html and html:find("…", 1, true) and whole or nil,
      item.name or item.tip or whole)
    parts.click(row.base, link and function(which)
      local fn = which == "LeftButton" and item.onClick or which == "RightButton" and item.onMenu
      if fn then
        fn()
      end
    end or nil)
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
      rows[key], row.item = row, item
      fill(row, item, y, w, tall[i], size)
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
