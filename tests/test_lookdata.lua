local t = require("harness")

t.test("the look data is plain data, which another client can read", function()
  t.mudlet()
  local function plain(value, path)
    for key, one in pairs(value) do
      t.ok(({ table = 1, string = 1, number = 1 })[type(one)], path .. "." .. tostring(key))
      if type(one) == "table" then
        plain(one, path .. "." .. tostring(key))
      end
    end
  end
  plain(StickMUD.lookData, "lookData")
end)

-- Written out here once more, since a wrong number would show in every client at once: sparks beside their fire, or a name
-- in a wrong color.
t.test("the scenes and the colors are the ones that the pictures were drawn for", function()
  t.mudlet()
  t.eq(StickMUD.lookData.scenes, {
    fire = { sight = 0.15, at = { 503, 72, 150, 40, 0 } }, water = { sight = 0.5, at = { 525, 331, 72, 18, 377 } },
    earth = { sight = 0.1, at = { 620, 112, 6, 4, 0 } }, wind = { sight = 0.1, at = { 640, 110, 84, 24, 0 } },
    spirit = { sight = 0.4, at = { 591, 229, 68, 14, 270 } },
  })
  local colors = {}
  for name, one in pairs(StickMUD.lookData.themes) do
    colors[name] = one.colors
  end
  t.eq(colors, {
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
  })
end)

t.test("the names, the pictures and the card take their measures from the look data", function()
  t.mudlet()
  local data, parts = StickMUD.lookData, StickMUD.parts
  for name, one in pairs(data.themes) do
    t.eq(StickMUD.theme.nameColors[name], one.colors, name)
    t.eq({ parts.themes[name].title, parts.themes[name].sweep, parts.themes[name].tile.step },
      { one.title, one.sweep, one.step }, name)
  end
  t.eq(table.size(parts.themes), table.size(data.themes))
  t.eq(parts.themes.wildfire.light, "ink")
  t.eq(parts.themes.riptide.light, "or_tint")
  for name, one in pairs(data.scenes) do
    t.eq(StickMUD.card.origins[name], one.at, name)
  end
end)

local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."

t.test("the tools that draw the themes have the measures of the look data", function()
  t.mudlet()
  local python = io.popen(string.format([==[python3 -B -c '
import json, sys
sys.path.insert(0, sys.argv[1] + "/tools")
import theme_art as art
print(json.dumps({"themes": {theme: art.sweep_of(theme) for theme in art.THEMES}, "out": art.OUT, "corner": art.INNER,
    "length": art.EDGES["edge-top"]["wide"], "crest": art.CREST, "sparks": art.CARD,
    "sweep": {"across": art.SWEEP["across"][0], "up": art.SWEEP["up"][1]}}))
' "%s" 2>&1]==], root))
  local tool = require("json").decode(python:read("*a"))
  python:close()
  local file = assert(io.open(root .. "/tools/theme_art.js", "rb"))
  local script = file:read("*a")
  file:close()
  local themes, sizes = StickMUD.lookData.themes, StickMUD.lookData.sizes
  local edge = sizes.edge

  t.eq(tool.out, { top = edge.top, bottom = edge.bottom, left = edge.side, right = edge.side })
  t.eq({ tool.corner, tool.length }, { edge.corner, edge.length })
  t.eq(tool.crest, { sizes.crest.width, sizes.crest.height })
  t.eq(tool.sparks, { sizes.sparks.width, sizes.sparks.height })
  t.eq(tool.sweep, sizes.sweep)
  t.has(script, string.format("const OUT = { t: %d, b: %d, l: %d, r: %d };", edge.top, edge.bottom, edge.side, edge.side))
  t.has(script, string.format("const TILE = %d;", edge.length))
  t.has(script, string.format("const CARD = [%d, %d];", sizes.sparks.width, sizes.sparks.height))

  local steps, usual = script:match("const STEP = {(.-)};"), tonumber(script:match("STEP%[theme%] || (%d+)"))
  local sweeps, step = {}, {}
  for name, one in pairs(themes) do
    sweeps[name], step[name] = one.sweep, one.step
  end
  t.eq(tool.themes, sweeps)
  local drawn = {}
  for name in pairs(themes) do
    drawn[name] = tonumber(steps:match("%f[%w]" .. name .. ": (%d+)")) or usual
  end
  t.eq(drawn, step)
end)
