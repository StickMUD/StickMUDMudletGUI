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

local modes = {
  day = {
    field = "#e7e9e6", raised = "#f2f3f1", sunk = "#d9dcd8", ink = "#191a1d", dim = "#4b4e55", line = "#bcc1bb",
    focus = "#191a1d", fire_tint = "#a32a16", water_tint = "#1b5590", earth_tint = "#33602b",
    -- The website's #456579 is 4.48:1 on sunk; this is the first step toward ink that reaches 4.5.
    wind_tint = "#456478",
    spirit_tint = "#5e358c", or_tint = "#7a5810",
  },
  night = {
    field = "#14171c", raised = "#1b1f26", sunk = "#0e1014", ink = "#e9e7e0", dim = "#a7aaa8", line = "#363c46",
    focus = "#e9e7e0", fire_tint = "#f2755f", water_tint = "#73b4f0", earth_tint = "#8fc47d", wind_tint = "#c8d8e2",
    spirit_tint = "#bb97ec", or_tint = "#dfb250",
  },
}

for _, tokens in pairs(modes) do
  for realm, colors in pairs(banners) do
    tokens[realm .. "_fill"], tokens[realm .. "_on"] = colors.fill, colors.on
  end
  -- Portraits are black ink on paper by day and by night.
  tokens.paper, tokens.paper_ink = "#e6e4dc", "#191a1d"
end

local fonts = { text = "Vollkorn", display = "Grenze Gotisch", mono = "CommitMono" }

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

function theme.color(token)
  if token == "fill" or token == "on" or token == "tint" then
    return modes[theme.mode][theme.accent .. "_" .. token]
  end
  return modes[theme.mode][token] or unknown("color", token)
end

local function luminance(red, green, blue)
  local function linear(value)
    value = value / 255
    return value <= 0.04045 and value / 12.92 or ((value + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
end

local function hexLuminance(hex)
  local red, green, blue = hex:match("^#(%x%x)(%x%x)(%x%x)$")
  return luminance(tonumber(red, 16), tonumber(green, 16), tonumber(blue, 16))
end

function theme.contrast(hexA, hexB)
  local a, b = hexLuminance(hexA), hexLuminance(hexB)
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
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

local c = theme.color

local function tooltip()
  return string.format('QToolTip{background-color: %s; color: %s; border: 1px solid %s; padding: 4px; font-family: "%s";}',
    c("raised"), c("ink"), c("ink"), fonts.text)
end

-- A label's tooltip takes the label's sheet, so each label style names its selector and brings the tooltip's.
local function label(background, color, more, role)
  return string.format('QLabel{background-color: %s; color: %s; font-family: "%s"; %s}', background, color,
    fonts[role or "text"], more or "border: none;") .. tooltip()
end

local function tab(color, weight, bar)
  return label(c("raised"), color, string.format("border: none; border-bottom: 3px solid %s; font-weight: %s;",
    bar, weight))
end

local function row(background)
  return label(background, c("ink"), string.format("border: none; border-bottom: 1px solid %s;", c("line")))
end

-- Bare declarations: Geyser.Gauge reads the margin, border and padding out of the back sheet.
local function filled(background, more)
  return string.format("background-color: %s; %s", background, more or "border: none;")
end

local styles = {
  page = function() return label(c("field"), c("ink")) end,
  raised = function() return label(c("raised"), c("ink")) end,
  sunk = function() return label(c("sunk"), c("ink")) end,
  text = function() return label("transparent", c("ink")) end,
  dim = function() return label("transparent", c("dim")) end,
  heading = function() return label("transparent", c("ink"), "border: none; font-weight: 600;", "display") end,
  tab = function() return tab(c("dim"), "normal", "transparent") end,
  tab_on = function() return tab(c("ink"), "bold", c("tint")) end,
  button = function()
    return label(c("raised"), c("ink"), string.format("border: 1px solid %s;", c("line")))
  end,
  button_main = function() return label(c("fill"), c("on"), "border: none; font-weight: bold;") end,
  row = function() return row("transparent") end,
  row_hover = function() return row(c("sunk")) end,
  gauge_back = function() return filled(c("sunk"), string.format("border: 1px solid %s;", c("line"))) end,
  gauge_hp = function() return filled(c("fire_fill")) end,
  gauge_sp = function() return filled(c("water_fill")) end,
  gauge_fp = function() return filled(c("earth_fill")) end,
  gauge_enemy = function() return filled(c("spirit_fill")) end,
  tooltip = tooltip,
  scroll = function()
    return string.format("QScrollBar:vertical{background: %s; width: 12px; margin: 0px; border: none;}"
      .. "QScrollBar::handle:vertical{background: %s; min-height: 24px;}"
      .. "QScrollBar::add-line:vertical, QScrollBar::sub-line:vertical{height: 0px;}"
      .. "QScrollBar::add-page:vertical, QScrollBar::sub-page:vertical{background: none;}", c("sunk"), c("dim"))
  end,
  input = function()
    return string.format('QPlainTextEdit{background-color: %s; color: %s; border: 2px solid %s; font-family: "%s";}'
      .. "QPlainTextEdit:focus{border: 3px solid %s;}", c("raised"), c("ink"), c("ink"), fonts.mono, c("focus"))
  end,
}

function theme.css(kind)
  local style = styles[kind] or unknown("style", kind)
  return style()
end
