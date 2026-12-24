-- Stand-in panels with believable content, to judge the frame before the real panels exist. Never in the package.
local parts, panels, theme = StickMUD.parts, StickMUD.panels, StickMUD.theme

local function listPanel(id, title, icon, rowHeight, rows, more)
  local def = { id = id, title = title, icon = icon, topics = {} }
  function def.build(self, box)
    self.list = parts.list(box, { rowHeight = rowHeight, empty = "Nothing here." })
  end
  function def.draw(self)
    self.list.size = self.textSize
    self.list.set(rows)
  end
  for key, value in pairs(more or {}) do
    def[key] = value
  end
  panels.register(def)
end

local function nothing() end

panels.register{
  id = "map", title = "Map", icon = "map",
  build = function(self, box)
    parts.label(box, "field", { 0, 0, "100%", "100%-34" }, "sunk")
    parts.label(box, "line", { 0, "100%-34", "100%", 34 }, "raised")
    self.squares = {}
    for i = 1, 21 do
      self.squares[i] = parts.label(box, "square" .. i, { 0, 0, 20, 20 }, "block", i == 11 and "or_fill" or "fill")
    end
    parts.icon("spirit", box, { 12, "100%-26", 18, 18 }, "tint")
    self.area = parts.label(box, "area", { 38, "100%-34", 100, 34 }, "heading")
    self.room = parts.label(box, "room", { 0, "100%-34", 10, 34 }, "dim")
    self.exits = parts.label(box, "exits", { "100%-130", "100%-34", 118, 34 }, "mono")
  end,
  draw = function(self)
    for i, square in ipairs(self.squares) do
      local column, row = (i - 1) % 7, math.floor((i - 1) / 7)
      parts.place(square, math.floor(self.w / 2) - 160 + column * 50, math.floor((self.h - 34) / 2) - 70 + row * 60,
        20, 20)
    end
    parts.write(self.area, "Eidolon", 20)
    local wide = parts.width("Eidolon", 20, "heading")
    parts.place(self.room, 38 + wide + 8, self.h - 34, self.w - 180 - wide, 34)
    parts.write(self.room, "Myth Street", 14)
    parts.write(self.exits, "<b>N&nbsp;E&nbsp;S&nbsp;W&nbsp;U&nbsp;D</b>", 13, "right")
  end,
}

listPanel("watch", "Watch", "play", 34, {})
listPanel("room", "Room", "room", 34, {
  { key = "h1", text = "People", heading = true },
  { key = "rowena", icon = "person", iconToken = "ink", text = "Rowena", tip = "Rowena, elf mage", onClick = nothing },
  { key = "h2", text = "Creatures", heading = true },
  { key = "wraith", icon = "creature", iconToken = "fire_tint",
    text = "a pale wraith with a very long name that cannot fit in a column of this width at all",
    onClick = nothing, actions = { { text = "look", onClick = nothing }, { text = "consider", onClick = nothing } } },
  { key = "h3", text = "Things", heading = true },
  { key = "lamp", icon = "bag", text = "a brass lantern", onClick = nothing,
    actions = { { text = "get", tip = "Get the lantern", onClick = nothing } } },
  { key = "coins", icon = "gold", iconToken = "or_tint", text = "a heap of gold coins",
    right = "1,204", onClick = nothing },
}, {
  note = function() return "3 here" end,
  options = function() return { { text = "Show exits", onClick = nothing } } end,
})
listPanel("bag", "Bag", "bag", 34, {
  { key = "a", icon = "shield", text = "a kite shield", right = "worn", onClick = nothing },
  { key = "b", icon = "helmet", text = "a horned helmet", right = "worn", onClick = nothing },
})

local talk = {
  { "7:41", "or_tint", "[newbie]", "Tam: how do I sell all of this?" },
  { "7:41", "or_tint", "[newbie]", "Orin: find a shop, then sell all" },
  { "7:42", "earth_tint", "[druid]", "Rina: malerana is nearly full tonight" },
  { "7:44", "spirit_tint", "[chat]", "Jord: anyone for the boss in Darkhill?" },
  { "7:44", "spirit_tint", "[chat]", "Mira: two minutes, selling first" },
  { "7:46", "water_tint", "Rowena tells you:", "meet me at the bank, I have your sword." },
}
panels.register{
  id = "chat", title = "Chat", icon = "chat", topics = { "chat" }, tab = "all",
  build = function(self, box)
    self.words = parts.label(box, "words", { 12, 0, "100%-24", "100%" }, "mono")
  end,
  draw = function(self)
    local lines = {}
    local high = 0
    for i, line in ipairs(talk) do
      local wrapped, count = parts.wrap(line[1] .. " " .. line[3] .. " " .. line[4], self.w - 24, 13, "mono")
      local head = parts.escape(line[3])
      lines[i] = wrapped:gsub("^%S+", '<span style="color: ' .. theme.color("dim") .. ';">%0</span>')
        :gsub(head:gsub("%p", "%%%0"), '<span style="color: ' .. theme.color(line[2]) .. ';">%0</span>')
      high = high + count * 19
    end
    parts.write(self.words, table.concat(lines, "<br>"), 13)
    parts.place(self.words, 12, self.h - high - 10, self.w - 24, high)
  end,
  tabs = function(self)
    return { { id = "all", title = "All" }, { id = "guild", title = "Guild" }, { id = "clan", title = "Clan" },
      { id = "tells", title = "Tells", badge = 2 }, { id = "local", title = "Local" },
      { id = "party", title = "Party", badge = 4 } }, self.tab
  end,
  pickTab = function(self, id) self.tab = id end,
  news = function() return true end,
}

panels.register{
  id = "character", title = "Character", icon = "character", topics = { "stats" },
  build = function(self, box)
    self.sheet = {}
    for i, stat in ipairs({ { "Str", 18 }, { "Dex", 21 }, { "Con", 16 }, { "Int", 12 } }) do
      local share = (i - 1) * 25 .. "%"
      local word = parts.label(box, "stat" .. i, { share, 10, "25%", 20 }, "dim")
      parts.style(word, "dim", nil, "0px 0px 0px 14px")
      parts.write(word, stat[1], 14)
      local number = parts.label(box, "number" .. i, { share, 30, "25%", 24 }, "mono")
      parts.style(number, "mono", nil, "0px 0px 0px 14px")
      parts.write(number, "<b>" .. stat[2] .. "</b>", 17)
    end
    self.level = parts.gauge(box, { 14, 68, 200, 32 },
      { id = "level", token = "or_fill", label = "Level 34 elf ninja" })
    self.theme = parts.switch(box, { 14, 118, 240, 28 }, { id = "theme", name = "Theme", value = "auto", options = {
      { id = "auto", text = "Auto" }, { id = "day", text = "Day" }, { id = "night", text = "Night" } } })
    parts.button(box, { 14, 160, 110, 30 }, { text = "Next level", main = true, surface = "field", onClick = function()
      parts.confirm("Drop the brass lantern? Somebody else may pick it up before you come back.", "Drop it", nothing)
    end })
    parts.button(box, { "100%-124", 160, 110, 30 }, { text = "Quests", icon = "quest", onClick = nothing })
  end,
  draw = function(self)
    parts.place(self.level, 14, 68, self.w - 28, 32)
    self.level.set(62, 100, "62% to 35")
  end,
}
listPanel("effects", "Effects", "effects", 34, {
  { key = "a", icon = "poisoned", iconToken = "fire_tint", text = "Poisoned", right = "45s" },
  { key = "b", icon = "shield", iconToken = "earth_tint", text = "Shadow ward", right = "2m 10s" },
})
listPanel("skills", "Skills", "skills", 34, {})

local people = {}
for i, one in ipairs({
  { "Rowena", "elf", "mage", 88, "female" }, { "Orin", "dwarf", "fighter", 61, "male" },
  { "Mira", "tiefling", "healer", 47, "female" }, { "Jord", "half-orc", "necromancer", 40, "male" },
  { "Rina", "human", "druid", 29, "female" }, { "Tam", "hobbit", "adventurer", 3, "male" },
  { "Bramblefoot the Unreasonably Long Named", "gnome", "thief", 12, "male" },
  { "Silas", "illithid", "psionicist", 77, "male" },
  { "Veda", "aasimar", "priest", 54, "female" }, { "Ulf", "giant", "fighter", 23, "male" },
}) do
  people[i] = { key = one[1], portrait = parts.portraitPath(one[2], one[5]), text = one[1], last = true,
    note = string.format("%s %s, level %d", one[2], one[3], one[4]),
    right = i == 2 and "bank" or nil, onClick = nothing }
end
listPanel("players", "Players", "players", 50, people, { note = function() return #people .. " on" end })
listPanel("party", "Party", "players", 34, {})
listPanel("events", "Events", "events", 34, {}, { topics = { "events" }, news = function() return true end })
listPanel("help", "Help", "help", 34, {})
listPanel("sound", "Sound", "sound", 34, {})
listPanel("support", "Support", "heart", 34, {})
listPanel("settings", "Settings", "gear", 34, {})

StickMUD.bus.emit("events")
return StickMUD.layout.r.mode
