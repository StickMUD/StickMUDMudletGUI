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

-- The shapes a druid can take. The game sends the shape as the race while it lasts.
local beasts = {}
for _, beast in ipairs({
  "ancient stag", "ape", "bear", "boar", "crocodile", "dire boar", "dire wolf", "eagle", "elk", "flame fox",
  "frost stag", "great bear", "griffinkin", "hawk", "lynx", "otter", "owl", "panther", "primal wyrmkin", "shadow cat",
  "stag", "stone tortoise", "thunder hawk", "wolf", "world-tree owl",
}) do
  beasts[beast] = beast:gsub(" ", "-")
end

function parts.iconPath(name)
  return resources .. "icons/" .. name .. ".svg"
end

function parts.portraitPath(race, gender)
  local name = tostring(race):lower()
  if beasts[name] then
    return resources .. "art/beasts/" .. beasts[name] .. ".png"
  end
  local file = races[name]
  if not file then
    return parts.iconPath("person")
  end
  local suffix = tostring(gender):lower() == "female" and "-female.png" or "-male.png"
  return resources .. "art/races/" .. file .. suffix
end

function parts.scenePath(realm)
  return resources .. "art/scenes/" .. realm .. ".jpg"
end

-- The banner a player chose for the row in the list, as it looks now. None for "none".
function parts.bannerPath(realm)
  return realm ~= "none" and string.format("%sart/banners/%s-%s.png", resources, realm, theme.mode) or nil
end

-- The frame a player chose for the portrait. None for "none".
function parts.framePath(name)
  return name ~= "none" and resources .. "art/frames/" .. name .. ".png" or nil
end

-- For the kind "scene" what moves over the still scene, for "frame" the whole frame. None for "none".
function parts.movingPath(kind, name)
  return name ~= "none" and string.format("%sart/movement/%s-%s@2x.gif", resources, kind, name) or nil
end

-- What a theme's edge is made of, in points. The tiles of an edge are "length" long along the card and "top", "bottom" or
-- "side" across. An edge may end after any whole "step". The corners lie over the ends, and reach "corner" along them.
local function tile(step)
  return { length = 120, step = step, top = 65, bottom = 42, side = 50, corner = 40 }
end

-- What supporters can put around a card. tools/theme_art.py draws the pictures. "light" is the color of the light that
-- goes over a name in the theme's colors, as gold or ink would not show on some of them.
parts.themes = {
  wildfire = { title = "Wildfire", sweep = "across", tile = tile(12), light = "ink" },
  riptide = { title = "Riptide", sweep = "up", tile = tile(20), light = "or_tint" },
  wildwood = { title = "Wildwood", sweep = "across", tile = tile(20), light = "water_tint" },
  gale = { title = "Gale", sweep = "across", tile = tile(15), light = "or_tint" },
  starfall = { title = "Starfall", sweep = "across", tile = tile(15), light = "earth_tint" },
  winter = { title = "Deep Winter", sweep = "across", tile = tile(15), light = "or_tint" },
  warlord = { title = "Warlord", sweep = "across", tile = tile(15), light = "fire_tint" },
  bones = { title = "Old Bones", sweep = "across", tile = tile(15), light = "spirit_tint" },
  clockwork = { title = "Clockwork", sweep = "across", tile = tile(20), light = "spirit_tint" },
  harlequin = { title = "Harlequin", sweep = "across", tile = tile(20), light = "spirit_tint" },
}
for name, one in pairs(parts.themes) do
  one.colors = theme.nameColors[name]
end

-- "line" is where the card's edge lies in a crest. A sweep has the pixels given here along its way, and a quarter of them
-- lies over the card: the quarter goes from the far end to the first ("across"), or from the first to the last ("up").
parts.themeSizes = { crest = { width = 320, height = 150, line = 125 },
  sparks = { width = 368, height = 590, seconds = 2.32 }, sweep = { across = 736, up = 592 } }

local themePieces = { crest = "crest@2x.png", sweep = "sweep.png", sparks = "sparks@2x.gif" }
for _, piece in ipairs({ "edge-top", "edge-bottom", "edge-left", "edge-right", "corner-top-left", "corner-top-right",
  "corner-bottom-left", "corner-bottom-right" }) do
  themePieces[piece] = piece .. "@2x.gif"
end

-- None for a theme or a piece that is not known, and so none for "none".
function parts.themePath(name, piece)
  local file = parts.themes[name] and themePieces[piece]
  return file and resources .. "art/themes/" .. name .. "-" .. file or nil
end

local nameTokens = { gold = "or_tint", fire = "fire_tint", water = "water_tint", earth = "earth_tint",
  spirit = "spirit_tint" }

-- The color a player chose for the name, a theme for several, or nil for a plain one. parts.colored takes all three.
function parts.nameToken(name)
  return nameTokens[name] or parts.themes[name] and name or nil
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
  local written = file:write(drawing)
  if not (file:close() and written) then
    os.remove(path)
    return plain
  end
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

-- How wide and how high a piece of HTML is drawn, in pixels. The style is that of the label it is meant for.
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
    local wide, high = getLabelSizeHint(ruler)
    widths[key] = { wide or 0, high or 0 }
    known = known + 1
  end
  return widths[key][1], widths[key][2]
end

local joiner = "\226\128\141"
-- Accents, the forms of an emoji and the colors of a skin: each belongs to the letter before it.
local marks = { { 0x300, 0x36F }, { 0x1AB0, 0x1AFF }, { 0x1DC0, 0x1DFF }, { 0x20D0, 0x20FF }, { 0xFE00, 0xFE0F },
  { 0xFE20, 0xFE2F }, { 0x1F3FB, 0x1F3FF }, { 0xE0100, 0xE01EF } }

local function isMark(letter)
  local first, code = letter:byte(), 0
  if first < 0xCC then
    return false
  end
  code = first % (first < 0xE0 and 32 or first < 0xF0 and 16 or 8)
  for i = 2, #letter do
    code = code * 64 + letter:byte(i) % 64
  end
  for _, range in ipairs(marks) do
    if code >= range[1] and code <= range[2] then
      return true
    end
  end
  return false
end

-- What is drawn as one sign counts as one letter.
local function lettersOf(text)
  local letters, joined = {}, false
  for letter in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if letters[1] and (joined or letter == joiner or isMark(letter)) then
      letters[#letters] = letters[#letters] .. letter
    else
      letters[#letters + 1] = letter
    end
    joined = letter == joiner
  end
  return letters
end

-- How many of the letters, from a place on, fit. All of them together do not.
local function most(letters, from, fits)
  local fit, tooMany = 0, #letters - from + 1
  while tooMany - fit > 1 do
    local middle = math.floor((fit + tooMany) / 2)
    if fits(table.concat(letters, "", from, from + middle - 1)) then
      fit = middle
    else
      tooMany = middle
    end
  end
  return fit
end

-- Spaces are named one by one: "%s" goes by the computer's language, and may take the second byte of "à" for one.
local spaces = "[ \t\r\n]+"

-- The color of each letter: one for all, or a theme's four, spread evenly from the first letter to the last.
local function colorsOf(letters, token)
  local made, run = {}, parts.themes[token] and parts.themes[token].colors[theme.mode]
  for i = 1, #letters do
    if run then
      local at = #letters > 1 and (i - 1) * (#run - 1) / (#letters - 1) or 0
      local from = math.min(math.floor(at), #run - 2)
      made[i] = theme.between(run[from + 1], run[from + 2], at - from)
    else
      made[i] = theme.color(token or "ink")
    end
  end
  return made
end

local noJoiner = "\226\128\140"

local function lettered(letters, colors)
  local runs, last = {}, nil
  for i, letter in ipairs(letters) do
    if colors[i] ~= last then
      runs[#runs + 1] = string.format('%s<span style="color: %s;">', last and "</span>" or "", colors[i])
      last = colors[i]
    end
    -- Where the color changes Qt sets the letters a little wider. With this between all of them no letter moves.
    runs[#runs + 1] = parts.escape(letter) .. noJoiner
  end
  return table.concat(runs) .. (last and "</span>" or "")
end

-- Plain text as HTML in the several colors of a theme, as they are by day or night now.
function parts.manyColors(text, name)
  local letters = lettersOf(text)
  return lettered(letters, colorsOf(letters, name))
end

-- Plain text as HTML in a color, in those of a theme, or with neither as it is.
function parts.colored(text, token)
  if parts.themes[token] then
    return parts.manyColors(text, token)
  end
  local html = parts.escape(text)
  return token and string.format('<span style="color: %s;">%s</span>', theme.color(token), html) or html
end

-- Cuts plain text to a width and ends it with an ellipsis. What comes back is still plain. The token is that of
-- parts.colored, as a text in several colors is wider.
function parts.shorten(text, width, size, kind, bold, token)
  text = tostring(text)
  local function fitting(some)
    local html = parts.colored(some, token)
    return parts.width(bold and "<b>" .. html .. "</b>" or html, size, kind) <= width
  end
  if fitting(text) then
    return text
  end
  local function cut(some)
    return (some:gsub(spaces .. "$", "")) .. "…"
  end
  local letters = lettersOf(text)
  return cut(table.concat(letters, "", 1, most(letters, 1, function(some) return fitting(cut(some)) end)))
end

-- "1st", "2nd", "11th"
function parts.nth(rank)
  local last = rank % 100 >= 11 and rank % 100 <= 13 and 0 or rank % 10
  return string.format("%d%s", rank, last == 1 and "st" or last == 2 and "nd" or last == 3 and "rd" or "th")
end

-- What looks like a link. The click is the label's.
function parts.link(text)
  return string.format('<span style="color: %s; text-decoration: underline;">%s</span>', theme.color("or_tint"),
    parts.escape(text))
end

local styles = { b = "<b>%s</b>", i = "<i>%s</i>", bi = "<b><i>%s</i></b>" }

local function styled(piece)
  local html = parts.escape(piece.text)
  if piece.style == "link" then
    return parts.link(piece.text)
  elseif piece.style == "code" then
    return string.format('<span style="font-family: \'%s\';">%s</span>', theme.font("mono"), html)
  end
  return piece.style and (styles[piece.style]:gsub("%%s", function() return html end)) or html
end

-- Labels do not wrap. This escapes plain text and breaks it into lines of at most a width. The text's own lines
-- stay, and a word that is wider than a line is cut. Instead of a text it takes a list of pieces { text =, style = },
-- where a style is "b", "i", "bi", "code" or "link".
function parts.wrap(text, width, size, kind)
  local function wide(piece)
    return (parts.width(styled(piece), size, kind))
  end
  local space = wide({ text = "a a" }) - wide({ text = "aa" })
  local lines, line, used, word = {}, "", 0, {}
  local function endLine()
    lines[#lines + 1] = line
    line, used = "", 0
  end
  local function add(piece, long)
    line, used = line .. styled(piece), used + long
  end
  local function cut(piece)
    local letters, from = lettersOf(piece.text), 1
    while letters[from] do
      local function fits(some)
        return used + wide({ text = some, style = piece.style }) <= width
      end
      local all = table.concat(letters, "", from)
      local fit = fits(all) and #letters - from + 1 or most(letters, from, fits)
      if fit == 0 and used > 0 then
        endLine()
      else
        fit = math.max(fit, 1)
        local first = { text = table.concat(letters, "", from, from + fit - 1), style = piece.style }
        add(first, wide(first))
        from = from + fit
        if letters[from] then
          endLine()
        end
      end
    end
  end
  local function endWord()
    if not word[1] then
      return
    end
    local long = 0
    for _, piece in ipairs(word) do
      long = long + wide(piece)
    end
    if used > 0 and used + space + long > width then
      endLine()
    elseif used > 0 then
      line, used = line .. " ", used + space
    end
    for _, piece in ipairs(word) do
      if long > width then
        cut(piece)
      else
        add(piece, wide(piece))
      end
    end
    word = {}
  end
  local pieces = type(text) == "table" and text or { { text = tostring(text):gsub(spaces .. "$", "") } }
  for _, piece in ipairs(pieces) do
    for gap, token, ended in piece.text:gmatch("([ \t\r]*)([^ \t\r\n]*)(\n?)") do
      if gap ~= "" then
        endWord()
      end
      if token ~= "" then
        word[#word + 1] = { text = token, style = piece.style }
      end
      if ended ~= "" then
        endWord()
        endLine()
      end
    end
  end
  endWord()
  endLine()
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
  parts.raisePopup()
  return Geyser.Container:new({ name = name, x = box[1], y = box[2], width = box[3], height = box[4] }, parent)
end

-- A label called after its parent and its id. The box is { x, y, w, h }, in pixels or as Geyser writes them.
function parts.label(parent, id, box, kind, detail)
  local label = Geyser.Label:new({ name = parent.name .. "_" .. id, x = box[1], y = box[2], width = box[3],
    height = box[4] }, parent)
  parts.style(label, kind, detail)
  parts.raisePopup()
  return label
end

-- Moves and sizes any part: a label, an icon, a button, a switch, a gauge or a list. What it holds goes along.
-- Sizes such as "100%-110" follow the container. A part with a fit() draws again what depends on its size.
function parts.place(widget, x, y, w, h)
  local at = widget.at
  if at and at[1] == x and at[2] == y and at[3] == w and at[4] == h then
    return
  end
  widget.at = { x, y, w, h }
  widget.x, widget.y, widget.width, widget.height = x, y, w, h
  widget:set_constraints(widget)
  if widget.fit then
    widget.fit()
  end
end

-- Plays a moving picture on a label without words, over and over, or ends it with nil. Returns whether one plays. It is
-- as large as "@2x" in its name makes it: scaled by Mudlet its first step would keep the old size, and jump each time.
-- With anew one that plays begins again.
function parts.movie(label, path, anew)
  if anew or path ~= label.movie then
    if not (path and label:setMovie(path)) then
      path = nil
      if label.movie then
        -- Only another text ends it, and beside a moving picture the text is empty already.
        label:rawEcho(" ")
        label:rawEcho("")
      end
    end
    label.movie, label.resting = path, false
  elseif label.resting then
    label:startMovie()
    label.resting = false
  end
  return path ~= nil
end

-- Holds a moving picture until parts.movie asks for it again. Hiding its label does not stop it.
function parts.restMovie(label)
  if label and label.movie and not label.resting then
    label:pauseMovie()
    label.resting = true
  end
end

-- Shows or hides any part, with all it holds.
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

parts.gleaming = parts.gleaming or {}

local gleaming = parts.gleaming
-- How many tenths of a second the light stays away before it comes again.
local rest = 16

-- The text with the light on its letter number "at", and half of it on those beside that one.
local function gleamOf(one)
  local several, colors = parts.themes[one.token], colorsOf(one.letters, one.token)
  local light = theme.color(several and several.light or one.token == "or_tint" and "ink" or "or_tint")
  for i = math.max(one.at - 1, 1), math.min(one.at + 1, #colors) do
    colors[i] = i == one.at and light or theme.between(colors[i], light)
  end
  return lettered(one.letters, colors)
end

local function gleamDue()
  for label, one in pairs(gleaming) do
    if label.hidden or label.auto_hidden then
      gleaming[label] = nil
    else
      one.at = one.at < #one.letters + rest and one.at + 1 or 0
      parts.write(label, one.around(gleamOf(one)), one.size)
    end
  end
  if not next(gleaming) and parts.gleamTimer then
    killTimer(parts.gleamTimer)
    parts.gleamTimer = nil
  end
end

-- Lets a light go over plain text on a label, letter by letter, again and again until parts.still(label), or until the
-- label is hidden. token is the color of the text, a theme for several, or nil for ink, and around(html) gives all that
-- the label shows.
function parts.gleam(label, text, token, size, around)
  local one = gleaming[label]
  if not (one and one.text == text) then
    one = { text = text, letters = lettersOf(text), at = 0 }
    gleaming[label] = one
  end
  one.token, one.size, one.around = token, size, around
  parts.write(label, around(gleamOf(one)), size)
  parts.gleamTimer = parts.gleamTimer or tempTimer(0.1, gleamDue, true)
end

-- Without a label it ends the light on all of them.
function parts.still(label)
  for other in pairs(gleaming) do
    if not label or other == label then
      gleaming[other] = nil
    end
  end
  if not next(gleaming) and parts.gleamTimer then
    killTimer(parts.gleamTimer)
    parts.gleamTimer = nil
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

-- How wide the notch of a button is, whose drawing is 9 by 30 and keeps its shape.
function parts.notchWidth(high)
  return math.ceil(high * 9 / 30)
end

-- A person on paper: black ink, by day and by night.
function parts.portrait(parent, box, id)
  local portrait = parts.label(parent, id or "portrait", box, "page")
  passClicks(portrait)
  function portrait.set(path, framed)
    local kind = framed and "portrait_framed" or "portrait"
    if path == parts.iconPath("person") then
      parts.style(portrait, kind, function() return parts.tinted("person", "paper_ink") end, "2px")
    else
      parts.style(portrait, kind, path)
    end
  end
  return portrait
end

-- Labels on a box that is drawn again and again, by id. Each is made when a drawing first asks for it, and finish()
-- hides those that the last drawing did not ask for.
function parts.sheet(box)
  local sheet, made, used = {}, {}, {}

  -- Makes it now, though it is not to be seen: Tab goes by the order in which things were made.
  function sheet.ready(id, make)
    made[id] = made[id] or make()
  end

  function sheet.take(id, make)
    made[id] = made[id] or make()
    used[id] = true
    parts.shown(made[id], true)
    return made[id]
  end

  function sheet.label(id, kind, x, y, w, h, html, size, align)
    local label = sheet.take(id, function() return parts.label(box, id, { x, y, w, h }, kind) end)
    parts.style(label, kind)
    parts.place(label, x, y, w, h)
    parts.write(label, html or "", size, align)
    return label
  end

  -- A label without text, which lets clicks through. Returns it.
  function sheet.picture(id, kind, detail, x, y, w, h)
    local picture = sheet.take(id, function()
      local new = parts.label(box, id, { x, y, w, h }, kind, detail)
      new:enableClickthrough()
      return new
    end)
    parts.style(picture, kind, detail)
    parts.place(picture, x, y, w, h)
    return picture
  end

  -- A square of one color.
  function sheet.block(id, token, x, y, w, h)
    return sheet.picture(id, "block", token, x, y, w, h)
  end

  function sheet.finish()
    for id, widget in pairs(made) do
      parts.shown(widget, used[id] == true)
    end
    used = {}
  end

  return sheet
end

-- ---- Controls -------------------------------------------------------------------------------------------------

-- A part of the whole as Geyser writes it. Some languages write 33.3 with a comma, which Geyser does not read.
local function share(part)
  return (string.format("%.4f%%", part * 100):gsub(",", "."))
end

-- What a button, a switch, a gauge or a list consists of is inside it, so that parts.place and parts.shown work on
-- the whole.

-- options: text, icon, tip, main, onClick(), id, size, and surface: the color behind a main button's notch.
function parts.button(parent, box, options)
  parent.buttons = (parent.buttons or 0) + 1
  local id = options.id or "button" .. parent.buttons
  local size = options.size or 14
  local kind = options.main and "button_main" or "button"
  local button = parts.label(parent, id, box, kind)
  local text, tip, name = options.text, options.tip, nil
  local icon = options.icon
    and parts.icon(options.icon, button, { 0, 0, 10, 10 }, options.main and "on" or "ink", "icon")
  local notch = options.main
    and parts.notch("button_notch", button, { 0, 0, 10, 10 }, "fill", options.surface or "raised", "notch")
  function button.fit()
    local html = parts.escape(text)
    local left, right = 0, notch and parts.notchWidth(button:get_height()) or 0
    if notch then
      parts.place(notch, "100%-" .. right, 0, right, "100%")
    end
    if icon then
      local side = math.max(math.min(math.floor(button:get_height()) - 8, 18), 1)
      left = side + (text and 6 or 0)
      local half = math.floor((left + right + (text and parts.width(html, size) or 0)) / 2)
      parts.place(icon, "50%-" .. half, "50%-" .. math.floor(side / 2), side, side)
    end
    parts.style(button, kind, nil, string.format("3px %dpx 0px %dpx", right, left))
    parts.write(button, html, size, "center")
    parts.tip(button, tip, name or tip or text)
  end
  -- Without a name of its own a screen reader says the tip.
  function button.setText(newText, newTip, newName)
    text, tip, name = newText, newTip, newName
    button.fit()
  end
  button.fit()
  parts.click(button, function(which)
    if which == "LeftButton" and options.onClick then
      options.onClick()
    end
  end)
  return button
end

-- One of a few choices, side by side. options: options = { { id =, text = } }, value, onChange(id), name, id, size.
function parts.switch(parent, box, options)
  local count, choices = #options.options, {}
  local switch = parts.container(parent.name .. "_" .. (options.id or "switch"), parent, box)
  switch.value = options.value

  function switch.set(value)
    switch.value = value
    for i, choice in ipairs(options.options) do
      local label, chosen = choices[i], choice.id == value
      parts.style(label, chosen and "choice_on" or "choice")
      parts.tip(label, nil, string.format("%s%s%s", options.name and options.name .. ": " or "", choice.text,
        chosen and ", chosen" or ""))
    end
  end

  for i, choice in ipairs(options.options) do
    -- One pixel shared with the next, so that two borders never stand side by side.
    local label = parts.label(switch, choice.id, { share((i - 1) / count), 0,
      share(1 / count) .. (i < count and "+1" or ""), "100%" }, "choice")
    parts.write(label, parts.escape(choice.text), options.size or 14, "center")
    parts.click(label, function(which)
      if which == "LeftButton" and switch.value ~= choice.id then
        switch.set(choice.id)
        if options.onChange then
          options.onChange(choice.id)
        end
      end
    end)
    choices[i] = label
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
  local label = parts.label(gauge, "label", { 0, 0, "100%", text }, "dim")
  local value = parts.label(gauge, "value", { 0, 0, "100%", text }, options.wordy and "text" or "mono")
  local track = parts.label(gauge, "track", { 0, text + 2, "100%", 9 }, "sunk")
  local fill = parts.label(gauge, "fill", { 0, text + 2, 10, 9 }, "block", options.token)
  local kind = options.wordy and "text" or "mono"
  local words, part, shown = options.label or "", nil, ""

  function gauge.fit()
    local w = gauge:get_width()
    local number = "<b>" .. parts.escape(shown) .. "</b>"
    parts.write(value, number, size, "right")
    parts.write(label, parts.escape(parts.shorten(words, w - parts.width(number, size, kind) - 6, size)), size)
    parts.shown(track, part ~= nil)
    local full = part and math.max(math.min(part, 1), 0) or 0
    parts.shown(fill, full * w >= 0.5)
    parts.place(fill, 0, text + 2, share(full), 9)
  end

  function gauge.tip(tip)
    parts.tip(value, tip)
  end

  -- With no greatest value there is no bar, only the text.
  function gauge.set(now, max, says, name)
    words = name or words
    part = now and max and max > 0 and now / max or nil
    shown = says or now and max and string.format("%d / %d", now, max) or now and tostring(now) or ""
    gauge.fit()
  end
  return gauge
end

-- A line to type in. options: hint, which stands in it while it is empty, name, for a screen reader, if that needs more
-- words (both without quotes), size, and onEnter(text), which gets all that was typed as one line. Only the player's
-- click brings the keyboard there. Hide it before it is deleted: only then the keyboard goes back to the game's line.
function parts.input(parent, id, box, options)
  local input = Geyser.CommandLine:new({ name = parent.name .. "_" .. id, x = box[1], y = box[2], width = box[3],
    height = box[4] }, parent)
  parts.raisePopup()

  local size = options.size or 14
  -- The text stands in the middle. Beside the border Mudlet leaves 2 pixels free around it.
  function input.fit()
    local line = select(2, parts.width("Ag", size, "mono"))
    parts.style(input, "input", { hint = options.hint, name = options.name or options.hint, size = size,
      top = math.max(math.ceil((input:get_height() - line) / 2) - 3, 1) })
  end

  function input.setSize(new)
    size = new
    input.fit()
  end

  function input.typed()
    return (input:getText():gsub("[%z\1-\31\127]+", " "))
  end

  -- What is typed here may be private, and Mudlet would write it to the disk and offer it in the next one.
  setSaveCommandHistory(input.name, false)
  -- Mudlet calls this once for each line of the text, with all of it still there. If the player has set that command
  -- lines empty themselves, that comes after it, and on macOS it hands the keyboard to the game's line. So the setting
  -- is off until this Enter is over.
  input:setAction(function()
    if getConfig("autoClearInputLine") then
      setConfig("autoClearInputLine", false)
      tempTimer(0, function() setConfig("autoClearInputLine", true) end)
    end
    options.onEnter(input.typed())
  end)
  input.fit()
  return input
end
