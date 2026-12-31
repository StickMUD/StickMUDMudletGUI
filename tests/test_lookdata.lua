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
