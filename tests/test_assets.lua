local t = require("harness")

local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."

local icons = [[
  mark map room chat character effects bag players skills events sound sound_off help heart gear
  fire water earth wind spirit gold
  guild shop pub post bank trainer quest
  amulet armour belt boots bracers cloak girdle gloves helmet leggings mask necklace ring ring2 shield shoulders
  dead poisoned confused hallucinating frog drunk hunger thirst draincon drainint draindex drainstr disguise invis
  sit rest brave
  g_bard g_druid g_fighter g_healer g_mage g_necromancer g_ninja g_priest g_psionicist g_thief
  noble clan_leader ranking god
  level rank grave boom monster snowflake egg clover flag parcel
  play pause stop volume close menu more left right check search person creature
]]
local shapes = "tab_notch button_notch bad"

-- As the game's race.h spells them.
local races = {
  "aasimar", "dark elf", "dwarf", "elf", "half-orc", "hobbit", "human", "troll", "ogre", "half-elf", "goblin", "gnome",
  "hobgoblin", "giant", "orc", "half-ogre", "duergar", "gnoll", "deep gnome", "tiefling", "illithid", "firbolg",
}

-- What Qt's SVG Tiny 1.2 draws and the icons need.
local elements = { svg = true, g = true, path = true, circle = true, ellipse = true, rect = true }

local function read(path)
  local file = io.open(path, "rb")
  if not file then
    error(path .. " is missing", 0)
  end
  local bytes = file:read("*a")
  file:close()
  return bytes
end

local function lines(command)
  local listing, found = io.popen(command), {}
  for line in listing:lines() do
    found[#found + 1] = line
  end
  listing:close()
  return found
end

local function number(bytes, at, count)
  local value = 0
  for i = at, at + count - 1 do
    value = value * 256 + bytes:byte(i)
  end
  return value
end

local function pngPart(bytes, name)
  local at = 9
  while at < #bytes do
    local length = number(bytes, at, 4)
    if bytes:sub(at + 4, at + 7) == name then
      return bytes:sub(at + 8, at + 7 + length)
    end
    at = at + 12 + length
  end
end

local function pngSize(bytes)
  t.eq(bytes:sub(1, 8), "\137PNG\r\n\26\n")
  local header = pngPart(bytes, "IHDR")
  return { number(header, 1, 4), number(header, 5, 4) }
end

local function jpgSize(bytes)
  t.eq(bytes:sub(1, 2), "\255\216")
  local at = 3
  while at < #bytes do
    local marker = bytes:byte(at + 1)
    if marker >= 0xC0 and marker <= 0xC2 then
      return { number(bytes, at + 7, 2), number(bytes, at + 5, 2) }
    end
    at = at + 2 + number(bytes, at + 2, 2)
  end
end

local function checkDrawing(name, svg)
  for element in svg:gmatch("<([^%s/>]+)") do
    t.ok(elements[element], name .. " has the element " .. element)
  end
  local head = svg:match("<svg[^>]*>")
  t.ok(head:match('%sfill="[^"]+"') and head:match('%sstroke="[^"]+"'), name .. " leaves a color to the default")
  for attribute, color in svg:gmatch('(%a+)="([^"]*)"') do
    if attribute == "fill" or attribute == "stroke" then
      t.ok(color == "#000" or color == "none", name .. " has the color " .. color)
    end
  end
  for _, word in ipairs({ "style", "class", "currentColor", "href", "url(" }) do
    t.ok(not svg:find(word, 1, true), name .. " says " .. word)
  end
  t.ok(svg:find("#000", 1, true), name .. " has no color to tint")
end

t.test("every icon has a drawing Qt can show, in the one color a tint replaces", function()
  t.mudlet()
  local wanted = {}
  for name in icons:gmatch("%S+") do
    local svg = read(StickMUD.parts.iconPath(name))
    checkDrawing(name, svg)
    t.has(svg, 'viewBox="0 0 24 24"')
    wanted[#wanted + 1] = name
  end
  for name in shapes:gmatch("%S+") do
    checkDrawing(name, read(StickMUD.parts.iconPath(name)))
    wanted[#wanted + 1] = name
  end
  t.eq(#wanted, 101)
  local there = {}
  for _, path in ipairs(lines('ls "' .. root .. '/src/resources/icons"')) do
    there[#there + 1] = path:match("^(.*)%.svg$") or path
  end
  table.sort(wanted)
  table.sort(there)
  t.eq(there, wanted, "files in icons/")
end)

t.test("no two icons are the same drawing", function()
  t.mudlet()
  local seen = {}
  for name in icons:gmatch("%S+") do
    local svg = read(StickMUD.parts.iconPath(name))
    t.eq(seen[svg], nil, name)
    seen[svg] = name
  end
end)

t.test("every race has a portrait of each gender, on the theme's paper", function()
  t.mudlet()
  local portraitPath, seen = StickMUD.parts.portraitPath, {}
  for _, race in ipairs(races) do
    local male, female = portraitPath(race, "male"), portraitPath(race, "female")
    for _, path in ipairs({ male, female }) do
      local picture = read(path)
      t.eq(pngSize(picture), { 208, 232 }, path)
      local palette = pngPart(picture, "PLTE") or ""
      t.ok(#palette > 0 and #palette / 3 <= 32, path .. " has " .. #palette / 3 .. " tones")
      local lightest = "#000000"
      for red, green, blue in palette:gmatch("(.)(.)(.)") do
        local tone = string.format("#%02x%02x%02x", red:byte(), green:byte(), blue:byte())
        lightest = tone > lightest and tone or lightest
      end
      t.eq(lightest, StickMUD.theme.color("paper"), path)
      t.eq(seen[picture], nil, path)
      seen[picture] = path
    end
    t.eq(portraitPath(race, "neuter"), male)
    t.eq(portraitPath(race:upper(), "FEMALE"), female)
  end
  t.eq(#lines('ls "' .. root .. '/src/resources/art/races"'), 44)
end)

t.test("a race the package does not know gets the neutral mark", function()
  t.mudlet()
  local person = StickMUD.parts.iconPath("person")
  for _, race in ipairs({ "", "wombat", "../human" }) do
    t.eq(StickMUD.parts.portraitPath(race, "male"), person, race)
  end
  t.eq(StickMUD.parts.portraitPath(nil, nil), person)
  t.eq(StickMUD.parts.portraitPath("human", nil), StickMUD.parts.portraitPath("human", "male"))
end)

t.test("each realm has a scene", function()
  t.mudlet()
  for _, realm in ipairs({ "fire", "water", "earth", "wind", "spirit" }) do
    t.eq(jpgSize(read(StickMUD.parts.scenePath(realm)))[1], 860, realm)
  end
end)

t.test("the fonts carry the names the theme asks for, and their licenses", function()
  t.mudlet()
  local fonts = root .. "/src/resources/fonts/"
  local files = {
    text = { "Vollkorn-Regular.ttf", "Vollkorn-Italic.ttf", "Vollkorn-Bold.ttf" },
    display = { "GrenzeGotisch-SemiBold.ttf" },
    mono = { "CommitMono-400-Regular.otf", "CommitMono-700-Regular.otf" },
  }
  for role, names in pairs(files) do
    -- The name table holds UTF-16, high byte first.
    local family = StickMUD.theme.font(role):gsub(".", "\0%0")
    for _, name in ipairs(names) do
      t.ok(read(fonts .. name):find(family, 1, true), name .. " is not of the family " .. StickMUD.theme.font(role))
    end
  end
  for _, name in ipairs({ "Vollkorn", "GrenzeGotisch", "CommitMono" }) do
    t.has(read(fonts .. "OFL-" .. name .. ".txt"), "SIL OPEN FONT LICENSE")
  end
end)

t.test("the art says whose it is", function()
  t.eq(read(root .. "/src/resources/art/NOTICE.md"):sub(1, 25), "DRAFT, Michael to confirm")
end)

t.test("the resources stay under 8 MB", function()
  local total = 0
  for _, path in ipairs(lines('find "' .. root .. '/src/resources" -type f')) do
    total = total + #read(path)
  end
  t.ok(total > 0 and total < 8 * 1024 * 1024, total .. " bytes")
end)

t.test("every icon a script names exists", function()
  t.mudlet()
  local seen = 0
  for _, path in ipairs(lines('find "' .. root .. '/src/scripts" -name "*.lua"')) do
    local script = read(path)
    for _, call in ipairs({ 'icon%("([^"]+)"', 'iconPath%("([^"]+)"', 'tinted%("([^"]+)"', 'notch%("([^"]+)"',
      'icon = "([^"]+)"' }) do
      for name in script:gmatch(call) do
        seen = seen + 1
        read(StickMUD.parts.iconPath(name))
      end
    end
  end
  t.ok(seen > 0, "no script names an icon")
end)
