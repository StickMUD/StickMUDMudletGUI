StickMUD.parts = StickMUD.parts or {}

local parts = StickMUD.parts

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
