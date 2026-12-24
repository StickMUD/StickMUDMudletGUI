-- Stand-in panels with believable content, for those that do not exist yet. Never in the package.
local parts, panels = StickMUD.parts, StickMUD.panels

local function listPanel(id, title, icon, rowHeight, rows)
  local def = { id = id, title = title, icon = icon, topics = {} }
  function def.build(self, box)
    self.list = parts.list(box, { rowHeight = rowHeight, empty = "Nothing here." })
  end
  function def.draw(self)
    self.list.size = self.textSize
    self.list.set(rows)
  end
  panels.register(def)
end

listPanel("help", "Help", "help", 34, {})
listPanel("sound", "Sound", "sound", 34, {})
listPanel("support", "Support", "heart", 34, {})
listPanel("settings", "Settings", "gear", 34, {})

return StickMUD.layout.r.mode
