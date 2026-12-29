StickMUD.theme = StickMUD.theme or { mode = "night", accent = "or" }

local theme = StickMUD.theme

local banners = {
  fire = { fill = "#b8321c", on = "#ffffff" },
  water = { fill = "#1e5c9a", on = "#ffffff" },
  earth = { fill = "#3c6a34", on = "#ffffff" },
  wind = { fill = "#c5d3dc", on = "#16181c" },
  spirit = { fill = "#643a93", on = "#ffffff" },
  ["or"] = { fill = "#c39732", on = "#16181c" },
}

-- "heart" is the gold tint, as much darker or lighter as it takes to stand out at 3:1 from every tone of a banner.
local modes = {
  day = {
    field = "#e7e9e6", raised = "#f2f3f1", sunk = "#d9dcd8", ink = "#191a1d", dim = "#4b4e55", line = "#bcc1bb",
    focus = "#191a1d", fire_tint = "#a32a16", water_tint = "#1b5590", earth_tint = "#33602b",
    -- The website's #456579 is 4.48:1 on sunk; this is the first step toward ink that reaches 4.5.
    wind_tint = "#456478",
    spirit_tint = "#5e358c", or_tint = "#7a5810", heart = "#49350a",
  },
  night = {
    field = "#14171c", raised = "#1b1f26", sunk = "#0e1014", ink = "#e9e7e0", dim = "#a7aaa8", line = "#363c46",
    focus = "#e9e7e0", fire_tint = "#f2755f", water_tint = "#73b4f0", earth_tint = "#8fc47d", wind_tint = "#c8d8e2",
    spirit_tint = "#bb97ec", or_tint = "#dfb250",
    heart = "#e2ba62",
  },
}

for mode, tokens in pairs(modes) do
  for realm, colors in pairs(banners) do
    tokens[realm .. "_fill"], tokens[realm .. "_on"] = colors.fill, colors.on
  end
  -- Portraits are black ink on paper by day and by night.
  tokens.paper, tokens.paper_ink = "#e6e4dc", "#191a1d"
  -- By day the paper is so close to the page that only a line shows where it ends.
  tokens.paper_line = mode == "day" and tokens.line or tokens.paper
end

-- What Mudlet itself gives the map, as long as the player has not chosen other colors.
theme.mudletMap = { ground = "#000000", lines = "#c0c0c0" }

-- What a name in several colors goes through, from its first letter to its last.
theme.nameColors = {
  wildfire = { night = { "#ffd35c", "#ff9b3d", "#ff7d4a", "#ff6f5e" },
    day = { "#865000", "#a03e00", "#b12712", "#7a1408" } },
  riptide = { night = { "#d5f6ff", "#7fd0ee", "#58aee6", "#74a0f0" },
    day = { "#0c6387", "#165ea3", "#1a4fa0", "#123f6b" } },
  wildwood = { night = { "#e6e98c", "#a7cf6b", "#74b85f", "#4fb37a" },
    day = { "#60600d", "#3f671a", "#28692e", "#1f4a24" } },
  gale = { night = { "#ffffff", "#d3e4ee", "#9dbccd", "#81a0b5" },
    day = { "#446070", "#3a5a70", "#2e4a60", "#1f3346" } },
  starfall = { night = { "#f6e3a0", "#d8a6ea", "#b289e4", "#8397ed" },
    day = { "#79570e", "#8b399f", "#6a3cc0", "#2f46b8" } },
  winter = { night = { "#ffffff", "#c9f1fb", "#8ed3ea", "#5aa6cf" },
    day = { "#0f667c", "#156384", "#1c5390", "#23407f" } },
  warlord = { night = { "#f3f5f7", "#c3cbd3", "#dfb250", "#c99229" },
    day = { "#4f5b68", "#343d47", "#79570e", "#5e4208" } },
  bones = { night = { "#f6efda", "#d8cba6", "#ae9d72", "#e0826c" },
    day = { "#685c37", "#5e5230", "#40371f", "#8e2f20" } },
  clockwork = { night = { "#f7dd8c", "#dca04a", "#d08d57", "#6fb0a4" },
    day = { "#79570e", "#904a17", "#6e3c14", "#1d685d" } },
  harlequin = { night = { "#f3c64d", "#ef7f4d", "#ec86a8", "#5cc4b8" },
    day = { "#79570e", "#9b4112", "#ab2759", "#116863" } },
}

local fonts = { text = "StickMUD", display = "Grenze Gotisch", mono = "CommitMono" }

local function unknown(what, name)
  error(string.format("StickMUD.theme: there is no %s '%s'", what, tostring(name)), 3)
end

function theme.set(choices)
  if choices.mode ~= nil and not modes[choices.mode] then
    unknown("mode", choices.mode)
  end
  if choices.accent ~= nil and not banners[choices.accent] then
    unknown("accent", choices.accent)
  end
  local mode, accent = choices.mode or theme.mode, choices.accent or theme.accent
  if mode ~= theme.mode or accent ~= theme.accent then
    theme.mode, theme.accent = mode, accent
    StickMUD.bus.emit("theme")
  end
end

-- The color in use now, or that of the named mode.
function theme.color(token, mode)
  mode = mode or theme.mode
  if token == "fill" or token == "on" or token == "tint" then
    return modes[mode][theme.accent .. "_" .. token]
  end
  return modes[mode][token] or unknown("color", token)
end

local function luminance(red, green, blue)
  local function linear(value)
    value = value / 255
    return value <= 0.04045 and value / 12.92 or ((value + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
end

-- The three numbers that Mudlet's own functions take for a color.
function theme.numbers(hex)
  local red, green, blue = hex:match("^#(%x%x)(%x%x)(%x%x)$")
  return tonumber(red, 16), tonumber(green, 16), tonumber(blue, 16)
end

-- The color halfway from one to another, or another part of the way. That words in it can be read where they can in both
-- is not so for any two colors. For those of a name and its light a test looks at it.
function theme.between(hexA, hexB, part)
  local a, b = { theme.numbers(hexA) }, { theme.numbers(hexB) }
  for i = 1, 3 do
    a[i] = math.floor(a[i] + (b[i] - a[i]) * (part or 0.5) + 0.5)
  end
  return string.format("#%02x%02x%02x", unpack(a))
end

local function hexLuminance(hex)
  return luminance(theme.numbers(hex))
end

function theme.contrast(hexA, hexB)
  local a, b = hexLuminance(hexA), hexLuminance(hexB)
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
end

-- Words on a color that is not ours: black or white, whichever is easier to read there.
function theme.inkOn(hex)
  return theme.contrast(hex, "#ffffff") > theme.contrast(hex, "#000000") and "#ffffff" or "#000000"
end

function theme.resolve(setting, bg)
  if modes[setting] then
    return setting
  elseif setting ~= "auto" then
    unknown("mode", setting)
  end
  return bg and luminance(bg[1], bg[2], bg[3]) > 0.4 and "day" or "night"
end

function theme.font(role)
  return fonts[role] or unknown("font role", role)
end

-- Consoles take their text size in points, labels in pixels, and only on macOS that is the same. So this measures: a
-- letter of the mono font is 0.6 of its size wide.
local function pixelsInPoint()
  return calcFontSize(100, fonts.mono) / 60
end

function theme.points(pixels)
  return math.max(math.floor(pixels / pixelsInPoint() + 0.5), 1)
end

function theme.pixels(points)
  return math.floor(points * pixelsInPoint() + 0.5)
end

local c = theme.color

local function tooltip()
  return string.format(
    'QToolTip{background-color: %s; color: %s; border: 1px solid %s; padding: 4px; font-family: "%s";}',
    c("raised"), c("ink"), c("ink"), fonts.text)
end

-- A label's tooltip takes the label's sheet, so each label style names its selector and brings the tooltip's.
-- A label with a border would else move its text to the right by an indent of its own.
local function label(background, color, more, role)
  return string.format(
    'QLabel{background-color: %s; color: %s; font-family: "%s"; qproperty-indent: 0; %s}',
    background, color, fonts[role or "text"], more or "border: none;") .. tooltip()
end

local function hover(sheet, declarations)
  return sheet .. string.format("QLabel:hover{%s}", declarations)
end

local function framed(token, sides)
  return string.format("border: none; border-%s: 1px solid %s;", sides, c(token))
end

-- A small box with a word in it. The text font has more room below its letters than above, so centered text would
-- sit too high. A label that sets a padding of its own keeps these 3px at the top.
local function boxed(background, color, border, weight)
  return label(background, color, string.format("border: 1px solid %s; padding: 3px 0px 0px 0px;%s", c(border),
    weight and " font-weight: " .. weight .. ";" or ""))
end

local function row(background)
  return label(background, c("ink"), framed("line", "bottom"))
end

local function picture(background, path, border)
  return label(background, c("ink"), string.format('%s image: url("%s");', border or "border: none;", path))
end

local styles = {
  page = function() return label(c("field"), c("ink")) end,
  raised = function() return label(c("raised"), c("ink")) end,
  sunk = function() return label(c("sunk"), c("ink")) end,
  text = function() return label("transparent", c("ink")) end,
  dim = function() return label("transparent", c("dim")) end,
  mono = function() return label("transparent", c("ink"), nil, "mono") end,
  heading = function() return label("transparent", c("ink"), "border: none; font-weight: 600;", "display") end,
  -- A name that can be clicked.
  heading_link = function()
    return hover(label("transparent", c("ink"), "border: none; font-weight: 600;", "display"),
      string.format("color: %s;", c("tint")))
  end,
  -- Large words on a banner.
  banner = function() return label("transparent", c("on"), "border: none; font-weight: 600;", "display") end,
  -- A way out of a room, and one that is not there.
  way = function()
    return hover(label("transparent", c("tint"), "border: none; font-weight: bold;", "mono"),
      string.format("background-color: %s;", c("sunk")))
  end,
  way_off = function() return label("transparent", c("dim"), "border: none; font-weight: normal;", "mono") end,
  block = function(token) return label(c(token), c("ink")) end,
  icon = function(path) return picture("transparent", path) end,
  -- A picture without that many of its pixels at each side. "movie" is how far from the left and from the bottom a moving
  -- picture lies on it.
  picture_cut = function(detail)
    local movie = detail.movie and string.format(
      " padding: 0px 0px %dpx %dpx; qproperty-alignment: 'AlignLeft | AlignBottom';", detail.movie[2], detail.movie[1])
    return label("transparent", c("ink"), string.format('border: 0px; border-image: url("%s") %d %d %d %d stretch;%s',
      detail.path, detail.top or 0, detail.right or 0, detail.bottom or 0, detail.left or 0, movie or ""))
  end,
  -- A moving picture without that many points at its left and its top. The padding is negative for it, as Qt 6.9 shows
  -- the wrong part of a picture that is aligned to the right or to the bottom.
  movie = function(cut)
    return label("transparent", c("ink"), string.format("border: 0px; padding: %dpx 0px 0px %dpx; "
      .. "qproperty-alignment: 'AlignLeft | AlignTop';", -cut.top, -cut.left))
  end,
  -- A band of these colors that crosses the ground at a slant.
  sheen = function(colors)
    local stops = { "stop: 0.08 " .. c("raised") }
    for i, color in ipairs(colors) do
      stops[#stops + 1] = string.format("stop: %.2f %s", 0.25 + 0.5 * (i - 1) / (#colors - 1), color)
    end
    stops[#stops + 1] = "stop: 0.92 " .. c("raised")
    return label(string.format("qlineargradient(x1: 0, y1: 0, x2: 1, y2: 0.25, %s)", table.concat(stops, ", ")),
      c("ink"))
  end,
  -- The end of a pennant: the picture is what is left of the banner, the background what lies behind it.
  -- When it is a little wider than its picture, the gap must not be between the two.
  notch = function(detail)
    return picture(c(detail.surface), detail.path, "border: none; image-position: left center;")
  end,
  portrait = function(path)
    return picture(c("paper"), path, string.format("border: 1px solid %s;", c("paper_line")))
  end,
  portrait_framed = function(path)
    return picture(c("paper"), path, string.format("border: 2px solid %s;", c("or_fill")))
  end,
  slot = function() return label(c("field"), c("ink"), framed("line", "left")) end,
  rail = function() return label(c("raised"), c("ink"), framed("line", "left")) end,
  strip = function() return label(c("raised"), c("ink"), framed("line", "top")) end,
  popup = function() return label(c("raised"), c("ink"), string.format("border: 1px solid %s;", c("dim"))) end,
  popup_gold = function(edge)
    return label(c("field"), c("ink"), string.format("border: %dpx double %s;", edge, c("or_fill")))
  end,
  popup_gold_open = function(edge)
    return label(c("field"), c("ink"), string.format("border: %dpx double %s; border-bottom: none;", edge,
      c("or_fill")))
  end,
  tab = function()
    return hover(label("transparent", c("dim"), "border: none; font-weight: normal;"),
      string.format("color: %s;", c("ink")))
  end,
  tab_on = function() return label(c("fill"), c("on"), "border: none; font-weight: bold;") end,
  tab_line = function()
    return label("transparent", c("ink"), string.format("border: none; border-bottom: 2px solid %s; font-weight: bold;",
      c("tint")))
  end,
  badge = function() return label(c("fire_fill"), c("fire_on"), "border: none; font-weight: bold;", "mono") end,
  spot = function()
    return hover(label("transparent", c("ink")), string.format("background-color: %s;", c("sunk")))
  end,
  chip = function() return boxed("transparent", c("ink"), "line") end,
  chip_edge = function(token)
    return label("transparent", c("ink"), string.format(
      "border: 1px solid %s; border-left: 3px solid %s; padding: 3px 0px 0px 0px;", c("line"), c(token)))
  end,
  chip_solid = function() return boxed(c("field"), c("ink"), "line") end,
  chip_gold = function() return boxed(c("or_fill"), c("or_on"), "or_fill") end,
  chip_off = function() return boxed(c("sunk"), c("dim"), "sunk") end,
  -- What a player says, on a slip of paper.
  words = function()
    return label(c("paper"), c("paper_ink"), string.format("border: 1px solid %s; padding: 3px 10px 0px 10px;",
      c("paper_line")))
  end,
  -- A few letters in a box so small that it leaves no room for a padding.
  tag = function() return label(c("field"), c("ink"), string.format("border: 1px solid %s;", c("dim")), "mono") end,
  button = function()
    return hover(boxed(c("raised"), c("ink"), "line"), string.format("border-color: %s;", c("ink")))
  end,
  button_main = function()
    return hover(boxed(c("fill"), c("on"), "fill", "bold"), string.format("border-color: %s;", c("on")))
  end,
  choice = function()
    return hover(boxed("transparent", c("ink"), "line", "normal"), string.format("border-color: %s;", c("ink")))
  end,
  choice_on = function() return boxed(c("ink"), c("field"), "ink", "bold") end,
  -- One of a few choices that show what they are, and the chosen one.
  tile = function()
    return hover(label(c("raised"), c("ink"), string.format("border: 1px solid %s;", c("line"))),
      string.format("border-color: %s;", c("ink")))
  end,
  tile_on = function() return label(c("raised"), c("ink"), string.format("border: 2px solid %s;", c("ink"))) end,
  -- A color of the game, with its name on it, and a line of the game's text on the game's own background.
  swatch = function(detail)
    return hover(label(detail.fill, theme.inkOn(detail.fill), string.format("border: %dpx solid %s; padding: 3px 0px 0px 0px;",
      detail.chosen and 3 or 1, c(detail.chosen and "ink" or "line"))), string.format("border-color: %s;", c("ink")))
  end,
  sample = function(fill)
    return label(fill, c("ink"), string.format("border: 1px solid %s; padding: 3px 0px 0px 0px;", c("line")))
  end,
  row = function() return row("transparent") end,
  row_link = function() return hover(row("transparent"), string.format("background-color: %s;", c("sunk"))) end,
  -- With a banner on it. On "sunk" some colors of a name would be too faint there.
  row_banner = function() return hover(row("transparent"), string.format("background-color: %s;", c("raised"))) end,
  -- The two while the mouse is on something that lies over the row.
  row_link_on = function() return row(c("sunk")) end,
  row_banner_on = function() return row(c("raised")) end,
  tooltip = tooltip,
  -- For setProfileStyleSheet: only the scroll boxes and consoles whose names are ours, not the player's scroll bars.
  scroll = function()
    local box = 'QScrollArea[objectName^="sm_"]'
    local css = string.format("%s{background: %s; border: none;}", box, c("field"))
      -- Without this Qt paints what the rows leave free in its own grey.
      .. string.format("%s > QWidget > QWidget{background: transparent;}", box)
    for _, owner in ipairs({ box, 'TConsole[objectName^="sm_"]' }) do
      local bar = owner .. " QScrollBar"
      css = css
        .. string.format("%s:vertical{background: %s; width: 12px; margin: 0px; border: none;}", bar, c("sunk"))
        .. string.format("%s::handle:vertical{background: %s; min-height: 24px; margin: 0px 3px;}", bar, c("dim"))
        .. string.format("%s::add-line:vertical, %s::sub-line:vertical{height: 0px;}", bar, bar)
        .. string.format("%s::add-page:vertical, %s::sub-page:vertical{background: none;}", bar, bar)
    end
    return css
  end,
  -- Also for setProfileStyleSheet: Mudlet's own controls below the map, and what it shows while there is no map.
  mapper = function(arrow)
    local font = string.format('font-family: "%s"; font-size: 13px;', fonts.text)
    local box = string.format("background-color: %s; color: %s; border: 1px solid %s; %s",
      c("raised"), c("ink"), c("line"), font)
    local over = string.format("{background-color: %s; border-color: %s;}", c("sunk"), c("ink"))
    return string.format("dlgMapper QWidget#widget_panel{background-color: %s;}", c("raised"))
      .. string.format("dlgMapper QLabel{background: transparent; color: %s; border: none; %s}", c("ink"), font)
      .. string.format("dlgMapper QToolButton, dlgMapper QComboBox{%s}", box)
      .. string.format("dlgMapper QPushButton{%s padding: 5px 12px;}", box)
      .. "dlgMapper QComboBox{padding: 1px 6px;} dlgMapper QComboBox::drop-down{border: none; width: 20px;}"
      .. (arrow and string.format('dlgMapper QComboBox::down-arrow{image: url("%s"); width: 12px; height: 12px;}',
        arrow) or "")
      .. string.format("dlgMapper QToolButton:hover, dlgMapper QComboBox:hover, dlgMapper QPushButton:hover%s", over)
      .. string.format("dlgMapper QAbstractItemView{%s selection-background-color: %s; selection-color: %s;}", box,
        c("fill"), c("on"))
      .. string.format("dlgMapper QToolButton#toolButton_togglePanel{border: none; color: %s;}", c("dim"))
      -- This card has a sheet of its own with the system's color, which wins over ours. So its words take the system's.
      .. "dlgMapper QFrame#emptyStateOverlay QLabel{color: palette(window-text);}"
  end,
  -- No script can give a command line a name for screen readers or a hint while it is empty, but its sheet can.
  -- Nor can one keep the text in one line. Without its quotes Qt takes NoWrap for a word of its own. The wider border
  -- takes its pixel from the padding, so the text stays.
  input = function(detail)
    local own, typing = "", ""
    if detail then
      own = string.format('padding: %dpx 5px 0px 5px; qproperty-placeholderText: "%s"; qproperty-accessibleName: "%s";'
        .. ' placeholder-text-color: %s; font-size: %dpx; qproperty-lineWrapMode: "NoWrap";'
        .. " qproperty-horizontalScrollBarPolicy: ScrollBarAlwaysOff;", detail.top, detail.hint, detail.name, c("dim"),
        detail.size)
      typing = string.format(" padding: %dpx 4px 0px 4px;", detail.top - 1)
    end
    return string.format('QPlainTextEdit{background-color: %s; color: %s; font-family: "%s"; border: 1px solid %s; %s}'
      .. "QPlainTextEdit:focus{border: 2px solid %s;%s}", c("raised"), c("ink"), fonts.mono, c("dim"), own, c("focus"),
      typing)
  end,
}

-- The detail is a color's token for "block", a picture's path for "icon", "portrait", "portrait_framed" and "mapper"
-- (the arrow of its list), and both for "notch": { path =, surface = }. For "input" it is { hint =, name =, size =,
-- top = }, where top is the room above the text. For "popup_gold" and "popup_gold_open", which has no lower side, it is
-- how wide the edge is, for "sheen" two colors or more.
function theme.css(kind, detail)
  local style = styles[kind] or unknown("style", kind)
  return style(detail)
end
