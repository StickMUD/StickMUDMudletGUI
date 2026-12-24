StickMUD.parts = StickMUD.parts or {}

local parts = StickMUD.parts
local theme = StickMUD.theme

local resources = getMudletHomeDir() .. "/StickMUD/"

local races = {}
for _, race in ipairs({
  "aasimar", "dark elf", "deep gnome", "duergar", "dwarf", "elf", "firbolg", "giant", "gnoll", "gnome", "goblin",
  "half-elf", "half-ogre", "half-orc", "hobbit", "hobgoblin", "human", "illithid", "ogre", "orc", "tiefling", "troll",
}) do
  races[race] = race:gsub(" ", "-")
end

function parts.iconPath(name)
  return resources .. "icons/" .. name .. ".svg"
end

function parts.portraitPath(race, gender)
  local file = races[tostring(race):lower()]
  if not file then
    return parts.iconPath("person")
  end
  local suffix = tostring(gender):lower() == "female" and "-female.png" or "-male.png"
  return resources .. "art/races/" .. file .. suffix
end

function parts.scenePath(realm)
  return resources .. "art/scenes/" .. realm .. ".jpg"
end

local drawn = {}

-- A copy of an icon in the theme's color. With a list of tokens, each black in the file takes the next one.
function parts.tinted(name, token)
  local tokens = type(token) == "table" and token or { token }
  local colors, names = {}, {}
  for i, one in ipairs(tokens) do
    colors[i] = theme.color(one)
    names[i] = colors[i]:sub(2)
  end
  local plain = parts.iconPath(name)
  local path = string.format("%sicons/%s-%s.svg", resources, name, table.concat(names, "-"))
  if drawn[path] or io.exists(path) then
    drawn[path] = true
    return path
  end
  local source = io.open(plain, "r")
  if not source then
    return plain
  end
  local seen = 0
  local drawing = source:read("*a"):gsub("#000%f[^%x]", function()
    seen = seen + 1
    return colors[seen] or colors[#colors]
  end)
  source:close()
  local file = io.open(path, "w")
  if not file then
    return plain
  end
  file:write(drawing)
  file:close()
  return path
end

-- ---- Text -----------------------------------------------------------------------------------------------------

local entities = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#39;" }

function parts.escape(text)
  return text == nil and "" or (tostring(text):gsub("[&<>\"']", entities))
end

-- Sizes are pixels here. Geyser's own echo counts in points, which Windows and Linux draw a third larger.
local function sized(html, size, align)
  return string.format('<div%s style="font-size: %dpx;">%s</div>', align and ' align="' .. align .. '"' or "",
    size or 14, html)
end

local widths, known = {}, 0

-- How wide a piece of HTML is drawn, in pixels. The style is that of the label it is meant for.
function parts.width(html, size, kind)
  kind = kind or "text"
  local key = table.concat({ kind, size or 14, html }, "|")
  if not widths[key] then
    if known > 3000 then
      widths, known = {}, 0
    end
    local ruler = "sm_ruler_" .. kind
    if not Geyser.windowList[ruler] then
      local label = Geyser.Label:new({ name = ruler, x = 0, y = 0, width = 10, height = 10, hidden = true })
      parts.style(label, kind)
    end
    Geyser.windowList[ruler]:rawEcho(sized(html, size))
    widths[key] = getLabelSizeHint(ruler) or 0
    known = known + 1
  end
  return widths[key]
end

-- Cuts plain text to a width and ends it with an ellipsis. What comes back is still plain.
function parts.shorten(text, width, size, kind, bold)
  text = tostring(text)
  local function fitting(some)
    local html = parts.escape(some)
    return parts.width(bold and "<b>" .. html .. "</b>" or html, size, kind) <= width
  end
  if fitting(text) then
    return text
  end
  local letters = {}
  for letter in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    letters[#letters + 1] = letter
  end
  local fits, tooLong = 0, #letters
  while tooLong - fits > 1 do
    local middle = math.floor((fits + tooLong) / 2)
    local cut = table.concat(letters, "", 1, middle):gsub("%s+$", "") .. "…"
    if fitting(cut) then
      fits = middle
    else
      tooLong = middle
    end
  end
  return (table.concat(letters, "", 1, fits):gsub("%s+$", "")) .. "…"
end

-- Labels do not wrap. This escapes plain text and breaks it into lines of at most a width.
function parts.wrap(text, width, size, kind)
  local space = parts.width("a a", size, kind) - parts.width("aa", size, kind)
  local lines, used = { "" }, 0
  for word in tostring(text):gmatch("%S+") do
    word = parts.escape(word)
    local wide = parts.width(word, size, kind)
    if used > 0 and used + space + wide > width then
      lines[#lines + 1], used = word, wide
    else
      lines[#lines], used = lines[#lines] .. (used > 0 and " " or "") .. word, used + (used > 0 and space or 0) + wide
    end
  end
  return table.concat(lines, "<br>"), #lines
end

-- ---- Labels ---------------------------------------------------------------------------------------------------

-- Everything below remembers what it last did to a widget, so saying the same again changes nothing on screen.

local function dress(label)
  local detail = label.detail
  if type(detail) == "function" then
    detail = detail()
  end
  local padding = label.padding and string.format("QLabel{padding: %s;}", label.padding) or ""
  local css = theme.css(label.kind, detail) .. padding
  if css ~= label.css then
    label.css = css
    label:setStyleSheet(css)
  end
end

-- The kind is one of theme.css. A detail may be a function, which is asked again when the theme changes.
function parts.style(label, kind, detail, padding)
  label.kind, label.detail, label.padding = kind, detail, padding
  dress(label)
end

function parts.redress()
  local function walk(inside)
    for _, widget in pairs(inside.windowList) do
      if widget.kind then
        dress(widget)
      end
      walk(widget)
    end
  end
  for name, widget in pairs(Geyser.windowList) do
    if name:find("^sm_") then
      if widget.kind then
        dress(widget)
      end
      walk(widget)
    end
  end
end

function parts.container(name, parent, box)
  return Geyser.Container:new({ name = name, x = box[1], y = box[2], width = box[3], height = box[4] }, parent)
end

-- A label called after its parent and its id. The box is { x, y, w, h }, in pixels or as Geyser writes them.
function parts.label(parent, id, box, kind, detail)
  local label = Geyser.Label:new({ name = parent.name .. "_" .. id, x = box[1], y = box[2], width = box[3],
    height = box[4] }, parent)
  parts.style(label, kind, detail)
  return label
end

function parts.place(widget, x, y, w, h)
  local at = widget.at
  if at and at[1] == x and at[2] == y and at[3] == w and at[4] == h then
    return
  end
  widget.at = { x, y, w, h }
  widget.x, widget.y, widget.width, widget.height = x, y, w, h
  widget:set_constraints(widget)
end

function parts.shown(widget, on)
  if on and widget.hidden then
    widget:show()
  elseif not on and not widget.hidden then
    widget:hide()
  end
end

function parts.write(label, html, size, align)
  html = sized(html, size, align)
  if html ~= label.html then
    label.html = html
    label:rawEcho(html)
  end
end

-- Qt shows entities as they are unless it takes the text for HTML, and it breaks only HTML into lines.
local function tooltip(text)
  local html = parts.escape(text)
  return (html ~= text or #text > 60) and "<qt>" .. html .. "</qt>" or text
end

-- What the mouse shows and what a screen reader says: the same words, unless a name is given.
function parts.tip(label, tip, name)
  name = name or tip or ""
  if label.clicksPass then
    label:disableClickthrough()
    label.clicksPass = false
  end
  if tip ~= label.tipText then
    label.tipText = tip
    if tip then
      label:setToolTip(tooltip(tip), 10)
    else
      label:resetToolTip()
    end
  end
  if name ~= label.spoken then
    label.spoken = name
    label:setAccessibleName(name)
  end
end

local function passClicks(label)
  label:enableClickthrough()
  label.clicksPass = true
end

-- The function gets the button's name: "LeftButton", "RightButton" or "MidButton".
function parts.click(label, fn)
  if not label.pressed and fn then
    label:setClickCallback(function(event)
      if label.pressed then
        label.pressed(event.button)
      end
    end)
  end
  if (fn ~= nil) ~= (label.pressed ~= nil) then
    if fn then
      label:setCursor("PointingHand")
      label:setAccessibleRole("button")
    else
      label:resetCursor()
      label:setAccessibleRole("text")
    end
  end
  label.pressed = fn
end

function parts.icon(name, parent, box, token, id)
  parent.icons = (parent.icons or 0) + 1
  local icon = parts.label(parent, id or "icon" .. parent.icons, box, "text")
  passClicks(icon)
  local function draw()
    parts.style(icon, "icon", function() return parts.tinted(name, token) end)
  end
  function icon.setToken(new)
    token = new
    draw()
  end
  function icon.setIcon(new)
    name = new
    draw()
  end
  draw()
  return icon
end

-- The notched end of a banner, over its last pixels. The fill is the banner's, the surface what it sits on.
function parts.notch(name, parent, box, fill, surface, id)
  local notch = parts.label(parent, id, box, "text")
  passClicks(notch)
  parts.style(notch, "notch", function() return { path = parts.tinted(name, fill), surface = surface } end)
  return notch
end

-- A person on paper: black ink, by day and by night.
function parts.portrait(parent, box, id)
  local portrait = parts.label(parent, id or "portrait", box, "page")
  passClicks(portrait)
  function portrait.set(path)
    if path == parts.iconPath("person") then
      parts.style(portrait, "portrait", function() return parts.tinted("person", "paper_ink") end, "2px")
    else
      parts.style(portrait, "portrait", path)
    end
  end
  return portrait
end

-- ---- Controls -------------------------------------------------------------------------------------------------

-- options: text, icon, tip, main, onClick(), id, size, and surface: the color behind a main button's notch.
function parts.button(parent, box, options)
  parent.buttons = (parent.buttons or 0) + 1
  local id = options.id or "button" .. parent.buttons
  local size = options.size or 14
  local kind = options.main and "button_main" or "button"
  local button = parts.label(parent, id, box, kind)
  local width, height = button:get_width(), button:get_height()
  local side, icon = math.min(height - 8, 18), nil
  if options.icon then
    icon = parts.icon(options.icon, parent, { box[1], box[2], side, side }, options.main and "on" or "ink",
      id .. "_icon")
  end
  if options.main then
    parts.notch("button_notch", parent, { box[1] + width - 9, box[2], 9, height }, "fill", options.surface or "raised",
      id .. "_notch")
  end
  function button.setText(text, tip)
    local html = parts.escape(text)
    local left, right = 0, options.main and 9 or 0
    if icon then
      local gap = text and 6 or 0
      left = math.floor((width - right - side - gap - (text and parts.width(html, size) or 0)) / 2)
      parts.place(icon, box[1] + left, box[2] + math.floor((height - side) / 2), side, side)
      left = left + side + gap
    end
    parts.style(button, kind, nil, string.format("0px %dpx 0px %dpx", right, left))
    parts.write(button, html, size, icon and "left" or "center")
    parts.tip(button, tip, tip or text)
  end
  button.setText(options.text, options.tip)
  parts.click(button, function(which)
    if which == "LeftButton" and options.onClick then
      options.onClick()
    end
  end)
  return button
end

-- One of a few choices, side by side. options: options = { { id =, text = } }, value, onChange(id), name, id, size.
function parts.switch(parent, box, options)
  local id = options.id or "switch"
  local count = #options.options
  local switch = { value = options.value, choices = {} }
  local wide = box[3] / count

  function switch.set(value)
    switch.value = value
    for i, choice in ipairs(options.options) do
      local label, chosen = switch.choices[i], choice.id == value
      parts.style(label, chosen and "choice_on" or "choice")
      parts.tip(label, nil, string.format("%s%s%s", options.name and options.name .. ": " or "", choice.text,
        chosen and ", chosen" or ""))
    end
  end

  for i, choice in ipairs(options.options) do
    local from, to = math.floor(wide * (i - 1)), math.floor(wide * i)
    -- One pixel shared with the next, so that two borders never stand side by side.
    local width = to - from + (i < count and 1 or 0)
    local label = parts.label(parent, id .. "_" .. choice.id, { box[1] + from, box[2], width, box[4] }, "choice")
    parts.write(label, parts.escape(choice.text), options.size or 14, "center")
    parts.click(label, function(which)
      if which == "LeftButton" and switch.value ~= choice.id then
        switch.set(choice.id)
        if options.onChange then
          options.onChange(choice.id)
        end
      end
    end)
    switch.choices[i] = label
  end
  switch.set(options.value)
  return switch
end

-- A word and numbers over a bar. The numbers never lie on the bar. options: token (a color), label, id, size,
-- and wordy, for a value in words.
function parts.gauge(parent, box, options)
  local id = options.id or "gauge"
  local size = options.size or 13
  local gauge = parts.container(parent.name .. "_" .. id, parent, box)
  local text = math.floor(size * 1.5)
  local label = parts.label(gauge, "label", { 0, 0, 10, text }, "dim")
  local value = parts.label(gauge, "value", { 0, 0, 10, text }, options.wordy and "text" or "mono")
  local track = parts.label(gauge, "track", { 0, text + 2, 10, 9 }, "sunk")
  local fill = parts.label(gauge, "fill", { 0, text + 2, 10, 9 }, "block", options.token)
  local kind = options.wordy and "text" or "mono"
  local words, part, shown = options.label or "", nil, ""

  local function draw()
    local w = gauge:get_width()
    local number = "<b>" .. parts.escape(shown) .. "</b>"
    parts.write(value, number, size, "right")
    parts.place(value, 0, 0, w, text)
    parts.write(label, parts.escape(parts.shorten(words, w - parts.width(number, size, kind) - 6, size)), size)
    parts.place(label, 0, 0, w, text)
    parts.shown(track, part ~= nil)
    parts.place(track, 0, text + 2, w, 9)
    local full = part and math.floor(w * math.max(math.min(part, 1), 0) + 0.5) or 0
    parts.shown(fill, full > 0)
    if full > 0 then
      parts.place(fill, 0, text + 2, full, 9)
    end
  end

  -- With no greatest value there is no bar, only the text.
  function gauge.set(now, max, says, name)
    words = name or words
    part = now and max and max > 0 and now / max or nil
    shown = says or now and max and string.format("%d / %d", now, max) or now and tostring(now) or ""
    draw()
  end

  function gauge.put(x, y, w, h)
    parts.place(gauge, x, y, w, h)
    draw()
  end
  return gauge
end
