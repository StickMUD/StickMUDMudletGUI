local t = require("harness")

local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."

local accents = { "or", "fire", "water", "earth", "wind", "spirit" }
local kinds = { "page", "raised", "sunk", "text", "dim", "heading", "tab", "tab_on", "tab_line", "button", "button_main", "row",
  "row_link", "mono", "slot", "rail", "strip", "popup", "badge", "spot", "chip", "choice", "choice_on", "tooltip",
  "scroll", "mapper", "input" }

local function theme()
  t.mudlet{}
  return StickMUD.theme
end

-- The declarations of a style's first rule, without the selector, by property.
local function declarations(css)
  local found = {}
  for property, value in (css:match("{(.-)}") or css):gmatch("([%w%-]+)%s*:%s*([^;]+)") do
    found[property] = value
  end
  return found
end

t.test("auto is day on a light background and night otherwise", function()
  local theme = theme()
  t.eq(theme.resolve("auto", { 0, 0, 0 }), "night")
  t.eq(theme.resolve("auto", { 247, 247, 244 }), "day")
  t.eq(theme.resolve("auto", nil), "night")
  t.eq(theme.resolve("day", { 0, 0, 0 }), "day")
  t.eq(theme.resolve("night", { 255, 255, 255 }), "night")
  -- Either side of a relative luminance of 0.4.
  t.eq(theme.resolve("auto", { 169, 169, 169 }), "night")
  t.eq(theme.resolve("auto", { 171, 171, 171 }), "day")
end)

t.test("contrast is the ratio of relative luminances", function()
  local theme = theme()
  t.eq(theme.contrast("#000000", "#ffffff"), 21)
  t.eq(theme.contrast("#ffffff", "#000000"), 21)
  t.eq(string.format("%.2f", theme.contrast("#777777", "#ffffff")), "4.48")
end)

t.test("every text color reads on every surface, by day and night, with each accent", function()
  local theme = theme()
  local texts = { "ink", "dim", "tint", "fire_tint", "water_tint", "earth_tint", "wind_tint", "spirit_tint", "or_tint" }
  local short = {}
  local function check(text, surface, note)
    local ratio = theme.contrast(theme.color(text), theme.color(surface))
    if ratio < 4.5 then
      short[#short + 1] = string.format("%s %s on %s %.2f", note, text, surface, ratio)
    end
  end
  for _, mode in ipairs({ "day", "night" }) do
    for _, accent in ipairs(accents) do
      theme.set{ mode = mode, accent = accent }
      for _, surface in ipairs({ "field", "raised", "sunk" }) do
        for _, text in ipairs(texts) do
          check(text, surface, mode .. " " .. accent)
        end
      end
      check("on", "fill", mode .. " " .. accent)
      check(accent .. "_on", accent .. "_fill", mode)
      check("paper_ink", "paper", mode)
    end
  end
  t.eq(short, {})
end)

t.test("the colors are the website's", function()
  local theme = theme()
  local want = {
    day = { field = "#e7e9e6", raised = "#f2f3f1", sunk = "#d9dcd8", ink = "#191a1d", dim = "#4b4e55",
      line = "#bcc1bb", focus = "#191a1d", fire_tint = "#a32a16", water_tint = "#1b5590", earth_tint = "#33602b",
      wind_tint = "#456579", spirit_tint = "#5e358c", or_tint = "#7a5810" },
    night = { field = "#14171c", raised = "#1b1f26", sunk = "#0e1014", ink = "#e9e7e0", dim = "#a7aaa8",
      line = "#363c46", focus = "#e9e7e0", fire_tint = "#f2755f", water_tint = "#73b4f0", earth_tint = "#8fc47d",
      wind_tint = "#c8d8e2", spirit_tint = "#bb97ec", or_tint = "#dfb250" },
  }
  local both = { fire_fill = "#b8321c", water_fill = "#1e5c9a", earth_fill = "#3c6a34", wind_fill = "#c5d3dc",
    spirit_fill = "#643a93", or_fill = "#c39732", fire_on = "#ffffff", water_on = "#ffffff", earth_on = "#ffffff",
    wind_on = "#16181c", spirit_on = "#ffffff", or_on = "#16181c", paper = "#e6e4dc", paper_ink = "#191a1d" }
  for mode, tokens in pairs(want) do
    theme.set{ mode = mode }
    for _, list in ipairs({ tokens, both }) do
      for token, color in pairs(list) do
        -- The one tint the website's value is too faint for, see the contrast test.
        if not (mode == "day" and token == "wind_tint") then
          t.eq(theme.color(token), color, mode .. " " .. token)
        end
      end
    end
  end
end)

t.test("night and gold to start with, and fill, on and tint follow the accent", function()
  local theme = theme()
  t.eq(theme.color("field"), "#14171c")
  for _, accent in ipairs({ false, unpack(accents) }) do
    if accent then
      theme.set{ accent = accent }
    end
    for _, part in ipairs({ "fill", "on", "tint" }) do
      t.eq(theme.color(part), theme.color((accent or "or") .. "_" .. part), part)
    end
  end
end)

t.test("set changes only what it is given, and says so once", function()
  local theme = theme()
  local heard = 0
  StickMUD.bus.on("theme", "test", function() heard = heard + 1 end)
  theme.set{ mode = "night", accent = "or" }
  theme.set{}
  t.eq(heard, 0)
  theme.set{ mode = "day", accent = "fire" }
  t.eq(heard, 1)
  theme.set{ accent = "water" }
  t.eq(heard, 2)
  t.eq(theme.color("field"), "#e7e9e6")
  theme.set{ mode = "night" }
  t.eq(heard, 3)
  t.eq(theme.color("fill"), "#1e5c9a")
  theme.set{ mode = "night" }
  t.eq(heard, 3)
end)

t.test("a second load keeps the mode and accent", function()
  local m = t.mudlet{}
  StickMUD.theme.set{ mode = "day", accent = "spirit" }
  m.loadScripts()
  t.eq(StickMUD.theme.color("field"), "#e7e9e6")
  t.eq(StickMUD.theme.color("fill"), "#643a93")
end)

t.test("fonts by role", function()
  local theme = theme()
  t.eq(theme.font("text"), "StickMUD")
  t.eq(theme.font("display"), "Grenze Gotisch")
  t.eq(theme.font("mono"), "CommitMono")
end)

t.test("an unknown name is an error that says it", function()
  local theme = theme()
  local heard = 0
  StickMUD.bus.on("theme", "test", function() heard = heard + 1 end)
  local mistakes = {
    nocolor = function() theme.color("nocolor") end,
    nokind = function() theme.css("nokind") end,
    norole = function() theme.font("norole") end,
    dusk = function() theme.set{ mode = "dusk" } end,
    air = function() theme.set{ mode = "day", accent = "air" } end,
    sepia = function() theme.resolve("sepia", { 0, 0, 0 }) end,
  }
  for name, mistake in pairs(mistakes) do
    local done, problem = pcall(mistake)
    t.ok(not done, name .. " passed")
    t.has(problem, "'" .. name .. "'")
  end
  t.eq(heard, 0)
  t.eq(theme.color("field"), "#14171c", "a refused set changed the mode")
end)

t.test("every kind of style is a sheet of the theme's colors, square and flat", function()
  local theme = theme()
  for _, mode in ipairs({ "day", "night" }) do
    theme.set{ mode = mode, accent = "fire" }
    for _, kind in ipairs(kinds) do
      local css, note = theme.css(kind), mode .. " " .. kind
      t.ok(type(css) == "string" and css:find(":"), note)
      t.ok(not css:find("gradient") and not css:find("shadow") and not css:find("radius"), note)
      t.eq(select(2, css:gsub("{", "")), select(2, css:gsub("}", "")), note)
    end
    t.eq(declarations(theme.css("page"))["background-color"], theme.color("field"))
    t.eq(declarations(theme.css("raised"))["background-color"], theme.color("raised"))
    t.eq(declarations(theme.css("sunk"))["background-color"], theme.color("sunk"))
    t.eq(declarations(theme.css("text")).color, theme.color("ink"))
    t.eq(declarations(theme.css("dim")).color, theme.color("dim"))
    t.eq(declarations(theme.css("button_main"))["background-color"], theme.color("fill"))
    t.eq(declarations(theme.css("button_main")).color, theme.color("on"))
    t.has(theme.css("heading"), '"Grenze Gotisch"')
    t.has(theme.css("input"), '"CommitMono"')
    t.has(theme.css("tooltip"), "QToolTip")
    t.has(theme.css("scroll"), "QScrollBar")
  end
end)

t.test("a label's style carries the tooltip's, so that the tooltip does not take the label's", function()
  local theme = theme()
  for _, kind in ipairs(kinds) do
    if kind ~= "tooltip" and kind ~= "scroll" and kind ~= "mapper" and kind ~= "input" then
      t.ok(theme.css(kind):find("^QLabel{"), kind)
      t.has(theme.css(kind), theme.css("tooltip"))
      -- Else a border would push the text to the right.
      t.eq(declarations(theme.css(kind))["qproperty-indent"], "0", kind)
    end
  end
end)

t.test("a block takes a color's name, an icon and a portrait a path", function()
  local theme = theme()
  t.eq(declarations(theme.css("block", "fire_fill"))["background-color"], theme.color("fire_fill"))
  t.has(theme.css("icon", "/a b/map.svg"), 'image: url("/a b/map.svg");')
  local notch = declarations(theme.css("notch", { path = "/n.svg", surface = "raised" }))
  t.eq(notch["background-color"], theme.color("raised"))
  t.eq(declarations(theme.css("portrait", "/x.png"))["background-color"], theme.color("paper"))
  -- The paper is close to the page by day, so a line shows where it ends.
  t.eq(declarations(theme.css("portrait", "/x.png")).border, "1px solid " .. theme.color("paper"))
  theme.set{ mode = "day" }
  t.eq(declarations(theme.css("portrait", "/x.png")).border, "1px solid " .. theme.color("line"))
end)

t.test("the scroll style reaches only our scroll boxes and consoles", function()
  local css = theme().css("scroll")
  for selector in css:gmatch("([^{}]+){") do
    for one in selector:gmatch("[^,]+") do
      t.ok(one:find('^%s*QScrollArea%[objectName%^="sm_"%]') or one:find('^%s*TConsole%[objectName%^="sm_"%] '), one)
    end
  end
  t.has(css, 'TConsole[objectName^="sm_"] QScrollBar::handle:vertical{')
end)

t.test("the style of the map's controls reaches the map only", function()
  local css = theme().css("mapper")
  for selector in css:gmatch("([^{}]+){") do
    for one in selector:gmatch("[^,]+") do
      t.ok(one:find("^%s*dlgMapper "), one)
    end
  end
end)

t.test("the chosen tab and the focused input differ from their resting styles by more than color", function()
  local theme = theme()
  local tab, on = declarations(theme.css("tab")), declarations(theme.css("tab_on"))
  t.eq(tab["font-weight"], "normal")
  t.eq(on["font-weight"], "bold")
  t.eq({ on["background-color"], on.color }, { theme.color("fill"), theme.color("on") })
  local choice, chosen = declarations(theme.css("choice")), declarations(theme.css("choice_on"))
  t.eq({ choice["font-weight"], chosen["font-weight"] }, { "normal", "bold" })
  local input = theme.css("input")
  t.ok(input:match("QPlainTextEdit{.-border: (%d+px)") ~= input:match("QPlainTextEdit:focus{.-border: (%d+px)"))
end)

t.test("the frame of an input is softer while nobody types, and shows well in both themes", function()
  local theme = theme()
  for _, mode in ipairs({ "day", "night" }) do
    theme.set{ mode = mode }
    local css = theme.css("input")
    local rest, typing = css:match("QPlainTextEdit{.-border: %d+px solid (#%x+)"),
      css:match("QPlainTextEdit:focus{.-border: %d+px solid (#%x+)")
    t.eq(typing, theme.color("focus"))
    for _, surface in ipairs({ "field", "raised" }) do
      local soft, strong = theme.contrast(rest, theme.color(surface)), theme.contrast(typing, theme.color(surface))
      t.ok(soft >= 3 and soft < strong * 0.6, string.format("%s on %s: %.1f of %.1f", mode, surface, soft, strong))
    end
  end
end)

t.test("towns belong to their realm", function()
  t.mudlet{}
  local realms = StickMUD.realms
  t.eq(realms.of("City of Eidolon"), "spirit")
  t.eq(realms.of("Town of Cinderfel"), "fire")
  t.eq(realms.of("Village of Grimehold"), "earth")
  t.eq(realms.of("Village of Grimhold"), nil)
  t.eq(realms.of("Wilderness"), nil)
  t.eq(realms.of(""), nil)
  t.eq(realms.of(nil), nil)
  t.eq(realms.of("City of Eidolon Gate"), nil)
  local towns = {
    fire = "Flashburn Emberlight Cinderfel Scorchmark Ashenbane",
    water = "Eloria Crystalcove Misthollow Murkvale Drowndeep",
    earth = "Darkhill Stonehaven Dustmere Grimehold Tombrock",
    wind = "Westhorn Zephyrglade Galewatch Howlmoor Voidgust",
    spirit = "Eidolon Soulrest Twilightveil Hauntfen Dreadshade",
  }
  for realm, names in pairs(towns) do
    for name in names:gmatch("%a+") do
      for _, title in ipairs({ "City of ", "Town of ", "Village of " }) do
        t.eq(realms.of(title .. name), realm, title .. name)
      end
    end
  end
end)

t.test("only the theme and the look data hold colors, and nothing sets the application's style sheet", function()
  local listing = io.popen('find "' .. root .. '/src" -type f \\( -name "*.lua" -o -name aliases.json \\)')
  local seen, found = 0, {}
  for path in listing:lines() do
    seen = seen + 1
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    local name = path:sub(#root + 2)
    if not name:find("/Core_Theme%.lua$") and not name:find("/Core_LookData%.lua$") then
      for _, pattern in ipairs({ "#%x%x%x%x%x%x", "rgb%(", "rgba%(" }) do
        if text:find(pattern) then
          found[#found + 1] = name .. " holds a color: " .. text:match(pattern)
        end
      end
    end
    if text:find("setAppStyleSheet", 1, true) then
      found[#found + 1] = name .. " calls setAppStyleSheet"
    end
  end
  listing:close()
  t.ok(seen > 1, "no scripts found under " .. root .. "/src")
  t.eq(found, {})
end)

t.test("a color is moved toward the ink only as far as it takes to read it", function()
  t.mudlet{}
  local color = StickMUD.color
  t.eq(color.readable("#00ff00", "#191a1d", "#e7e9e6"), "#0f7611")
  t.eq(color.readable("#00ff00", "#e9e7e0", "#14171c"), "#00ff00")
  t.eq(color.readable("#0000ff", "#e9e7e0", "#14171c"), "#7574f0")
  t.eq(color.readable(false, "#e9e7e0", "#14171c"), "#e9e7e0")
  t.eq(color.readable(nil, "#e9e7e0", "#14171c"), "#e9e7e0")
end)
