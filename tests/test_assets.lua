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
  play pause stop volume close menu more left right down check search person creature
]]
local shapes = "tab_notch button_notch bad soon"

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
  t.eq(#wanted, 103)
  local there = {}
  for _, path in ipairs(lines('ls "' .. root .. '/src/resources/icons"')) do
    there[#there + 1] = path:match("^(.*)%.svg$") or path
  end
  table.sort(wanted)
  table.sort(there)
  t.eq(there, wanted, "files in icons/")
end)

t.test("an icon in a color that could not be written whole is drawn as it came, and made again later", function()
  for _, broken in ipairs({ "write", "close" }) do
    local m = t.mudlet()
    local parts, open = StickMUD.parts, io.open
    io.open = function(name, mode)
      local file, problem = open(name, mode)
      if file and mode == "w" then
        file[broken] = function() return nil, "No space left on device" end
      end
      return file, problem
    end
    t.eq(parts.tinted("map", "ink"), parts.iconPath("map"), broken)
    for name in pairs(m.files) do
      t.ok(not name:find("%.svg$"), broken .. " left " .. name)
    end
    io.open = open
    local path = parts.tinted("map", "ink")
    t.ok(path ~= parts.iconPath("map"))
    t.has(m.files[path], StickMUD.theme.color("ink"))
  end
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
    text = { "StickMUD-Regular.ttf", "StickMUD-Italic.ttf", "StickMUD-Bold.ttf" },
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
  t.has(read(fonts .. "SOURCES.txt"), "StickMUD-Regular.ttf")
end)

-- Reads a big-endian number.
local function number(data, at, bytes)
  local value = 0
  for i = at + 1, at + bytes do
    value = value * 256 + data:byte(i)
  end
  return value
end

local function fontTables(font)
  local tables = {}
  for i = 0, number(font, 4, 2) - 1 do
    local at = 12 + 16 * i
    tables[font:sub(at + 1, at + 4)] = { sum = number(font, at + 4, 4), at = number(font, at + 8, 4),
      size = number(font, at + 12, 4) }
  end
  return tables
end

local function sumOf(data)
  local sum = 0
  data = data .. ("\0"):rep(-#data % 4)
  for at = 0, #data - 1, 4 do
    sum = (sum + number(data, at, 4)) % 2 ^ 32
  end
  return sum
end

-- The glyphs of "0" and "9" in each table of characters: { format, zero, nine }.
local function digits(font)
  local cmap, found = fontTables(font).cmap.at, {}
  for i = 0, number(font, cmap + 2, 2) - 1 do
    local at = cmap + number(font, cmap + 8 + 8 * i, 4)
    local format, glyphs = number(font, at, 2), {}
    for _, code in ipairs({ 48, 57 }) do
      if format == 4 then
        local count = number(font, at + 6, 2) / 2
        for k = 0, count - 1 do
          local start = number(font, at + 16 + 2 * count + 2 * k, 2)
          if code >= start and code <= number(font, at + 14 + 2 * k, 2) then
            t.eq(number(font, at + 16 + 6 * count + 2 * k, 2), 0)
            glyphs[#glyphs + 1] = (code + number(font, at + 16 + 4 * count + 2 * k, 2)) % 65536
          end
        end
      else
        t.eq(format, 12)
        for k = 0, number(font, at + 12, 4) - 1 do
          local start = number(font, at + 16 + 12 * k, 4)
          if code >= start and code <= number(font, at + 20 + 12 * k, 4) then
            glyphs[#glyphs + 1] = number(font, at + 24 + 12 * k, 4) + code - start
          end
        end
      end
    end
    found[#found + 1] = { format, glyphs[1], glyphs[2] }
  end
  return found
end

t.test("the text font has figures as high as capitals, and is whole after the change", function()
  local first = { Regular = 1450, Italic = 1068, Bold = 1450 }
  for style, zero in pairs(first) do
    local font = read(root .. "/src/resources/fonts/StickMUD-" .. style .. ".ttf")
    t.eq(digits(font), { { 4, zero, zero + 9 }, { 12, zero, zero + 9 }, { 4, zero, zero + 9 }, { 12, zero, zero + 9 } })
    t.eq(sumOf(font), 0xb1b0afba, style)
    for name, one in pairs(fontTables(font)) do
      if name ~= "head" then
        t.eq(sumOf(font:sub(one.at + 1, one.at + one.size)), one.sum, style .. " " .. name)
      end
    end
    -- The copyright and the addresses still name the original.
    local _, kept = font:gsub(("Vollkorn"):gsub(".", "%%z%0"), "")
    t.eq(kept, 2, style)
  end
end)

t.test("the art says whose it is", function()
  local notice = read(root .. "/src/resources/art/NOTICE.md")
  t.eq(notice:match("^[^\n]*"), "# The pictures in this folder")
  t.has(notice, "belong to StickMUD Entertainment, LLC")
end)

t.test("each text on the licenses has all the icons under MIT, and the pictures and fonts not", function()
  for _, name in ipairs({ "README.md", "CREDITS.md", "LICENSE" }) do
    local text = read(root .. "/" .. name):gsub("%s+", " ")
    t.has(text, "the mark and the signs of the five realms")
    t.has(text, name == "LICENSE" and "It does not cover the pictures" or "not under the MIT License")
    t.has(text, name == "LICENSE" and "or the fonts" or "SIL Open Font License 1.1")
    for _, word in ipairs({ "website", "except", "exception" }) do
      t.ok(not text:find(word, 1, true), name .. " says " .. word)
    end
  end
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
