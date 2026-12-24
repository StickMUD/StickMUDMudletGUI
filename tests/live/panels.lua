-- Stand-in panels with believable content, for those that do not exist yet. Never in the package.
local parts, panels = StickMUD.parts, StickMUD.panels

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
