local t = require("harness")

local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."

local icons = [[
  mark map room chat character effects bag players skills events sound sound_off help heart heart_full
  gear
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
local shapes = "tab_notch button_notch words_tip bad soon"

-- As the game's race.h spells them.
local races = {
  "aasimar", "dark elf", "dwarf", "elf", "half-orc", "hobbit", "human", "troll", "ogre", "half-elf", "goblin", "gnome",
  "hobgoblin", "giant", "orc", "half-ogre", "duergar", "gnoll", "deep gnome", "tiefling", "illithid", "firbolg",
}

-- The shapes a druid can take, as the game's druid_forms.h spells them. The game sends the shape as the race.
local beasts = {
  "wolf", "stag", "otter", "bear", "panther", "boar", "hawk", "crocodile", "ape", "dire wolf", "elk", "owl",
  "great bear", "lynx", "eagle", "dire boar", "shadow cat", "thunder hawk", "stone tortoise", "flame fox",
  "frost stag", "griffinkin", "ancient stag", "primal wyrmkin", "world-tree owl",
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
  t.eq(#wanted, 105)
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

local function isPortrait(path, seen)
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

t.test("every race has a portrait of each gender, on the theme's paper", function()
  t.mudlet()
  local portraitPath, seen = StickMUD.parts.portraitPath, {}
  for _, race in ipairs(races) do
    local male, female = portraitPath(race, "male"), portraitPath(race, "female")
    isPortrait(male, seen)
    isPortrait(female, seen)
    t.eq(portraitPath(race, "neuter"), male)
    t.eq(portraitPath(race:upper(), "FEMALE"), female)
  end
  t.eq(#lines('ls "' .. root .. '/src/resources/art/races"'), 44)
end)

t.test("every shape of a druid has one portrait, whatever the gender", function()
  t.mudlet()
  local portraitPath, seen = StickMUD.parts.portraitPath, {}
  for _, beast in ipairs(beasts) do
    local path = portraitPath(beast, "male")
    isPortrait(path, seen)
    t.eq(portraitPath(beast:upper(), "female"), path)
    t.eq(portraitPath(beast, nil), path)
  end
  t.eq(#lines('ls "' .. root .. '/src/resources/art/beasts"'), 25)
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

-- What the flair parts "frame" and "banner" can be, without "none".
local function looks(part)
  local values = {}
  local list = read(root .. "/src/scripts/StickMUD/Core_State.lua"):match("\n  " .. part .. " = { \"none\", (.-) }")
  for value in list:gmatch('"([^"]+)"') do
    values[#values + 1] = value
  end
  return values
end

t.test("every frame and every banner a player can choose has its pictures, and no others are there", function()
  local folder = root .. "/src/resources/art/"
  local there, wanted = { frames = {}, banners = {} }, { frames = {}, banners = {} }
  for name, files in pairs(there) do
    for _, file in ipairs(lines('ls "' .. folder .. name .. '"')) do
      files[file] = true
    end
  end
  for _, frame in ipairs(looks("frame")) do
    wanted.frames[frame .. ".png"] = true
    local header = pngPart(read(folder .. "frames/" .. frame .. ".png"), "IHDR")
    -- The portrait's 208 by 232 and 32 around it, in colors with transparency.
    t.eq({ number(header, 1, 4), number(header, 5, 4), header:byte(10) }, { 272, 296, 6 }, frame)
  end
  for _, realm in ipairs(looks("banner")) do
    for _, mode in ipairs({ "day", "night" }) do
      local name = realm .. "-" .. mode
      wanted.banners[name .. ".png"] = true
      t.eq(pngSize(read(folder .. "banners/" .. name .. ".png")), { 480, 102 }, name)
    end
  end
  t.eq(there, wanted)
end)

t.test("every moving picture is one that the card can play, repeats, and is twice as large as it is shown", function()
  t.mudlet()
  local folder, there, wanted = root .. "/src/resources/art/movement/", {}, {}
  local script = read(root .. "/tools/flair_art.py")
  for _, file in ipairs(lines('ls "' .. folder .. '"')) do
    there[file] = true
  end
  for _, kind in ipairs({ "scene", "frame" }) do
    for _, name in ipairs(looks(kind)) do
      local path = StickMUD.parts.movingPath(kind, name)
      if path then
        local wide, high = 136, 148
        if kind == "scene" then
          -- Where a scene's own point lies in the picture is in the script, and how far that is from its edges in the card.
          local place = { script:match('\n    "' .. name .. '": %(%((%d+), (%d+)%), %((%d+), (%d+)%)%)') }
          t.eq(#place, 4, name .. " has no place in the script")
          wide, high = tonumber(place[1]), tonumber(place[2])
          local origin = StickMUD.card.origins[name]
          t.ok(origin, name .. " has no origin on the card")
          t.eq({ origin[3], origin[4] }, { tonumber(place[3]), high - place[4] }, name .. " lies elsewhere on the card")
        end
        local file = path:match("/StickMUD/art/movement/(.*)$")
        local bytes = read(folder .. file)
        wanted[file] = true
        -- Without it in the name Mudlet would show the picture twice as large.
        t.has(file, "@2x.gif")
        t.eq({ bytes:byte(7) + 256 * bytes:byte(8), bytes:byte(9) + 256 * bytes:byte(10) },
          { 2 * wide, 2 * high }, file)
        t.has(bytes, "NETSCAPE2.0\3\1\0\0")
      end
    end
  end
  t.eq(there, wanted)
  t.ok(next(wanted), "there is none")
end)

t.test("words in ink can be read on every tone of a banner", function()
  t.mudlet()
  local theme = StickMUD.theme
  for _, realm in ipairs(looks("banner")) do
    for _, mode in ipairs({ "day", "night" }) do
      local picture = read(root .. "/src/resources/art/banners/" .. realm .. "-" .. mode .. ".png")
      local colors, alphas = pngPart(picture, "PLTE"), pngPart(picture, "tRNS")
      t.eq(#colors, 3 * #alphas)
      t.eq(alphas:byte(1), 0, "the ground shows where nothing is drawn")
      for _, token in ipairs({ "field", "raised" }) do
        local ground = { theme.numbers(theme.color(token, mode)) }
        for i = 1, #alphas do
          local mixed = {}
          for part = 1, 3 do
            local color, alpha = colors:byte(3 * i - 3 + part), alphas:byte(i) / 255
            mixed[part] = math.floor(color * alpha + ground[part] * (1 - alpha) + 0.5)
          end
          local contrast = theme.contrast(string.format("#%02x%02x%02x", unpack(mixed)), theme.color("ink", mode))
          t.ok(contrast >= 4.5, string.format("%s by %s, %s: %.2f", realm, mode, token, contrast))
        end
      end
    end
  end
end)

-- The script can look at single pixels: at a frame's opening and edges, and at the part of a banner below the words.
t.test("the frames leave the portrait free, the banners all words readable, and all stay small", function()
  local answer = table.concat(lines('python3 -B "' .. root .. '/tools/flair_art.py" --check 2>&1'), "\n")
  t.ok(answer:find("^25 pictures, %d+ bytes, as they should be$"), answer)
end)

-- This draws them all once more, which takes some seconds.
t.test("the frames, the banners and what moves are what the script makes of the scenes and the theme now", function()
  local answer = table.concat(lines('python3 -B "' .. root .. '/tools/flair_art.py" --same 2>&1'), "\n")
  t.ok(answer:find("^25 pictures, %d+ bytes, as they should be$"), answer)
end)

t.test("a moving picture that begins with a code it cannot have is a broken one, and no error", function()
  local answers = lines(string.format([==[python3 -B -c '
import sys
sys.path.insert(0, sys.argv[1] + "/tools")
import flair_art as art
for data in (b"\xf0\x03", b"\x10"):
    try:
        art.unpacked(data, 4)
    except ValueError as problem:
        print(problem)
' "%s" 2>&1]==], root))
  t.eq(answers, { "a code before its time", "a step without its end" })
end)

local themes = { wildfire = "Wildfire", riptide = "Riptide", wildwood = "Wildwood", gale = "Gale",
  starfall = "Starfall", winter = "Deep Winter", warlord = "Warlord", bones = "Old Bones",
  clockwork = "Clockwork", harlequin = "Harlequin" }

t.test("each theme has its title, its colors, its way to sweep and the measures of its edge", function()
  t.mudlet()
  local parts, titles = StickMUD.parts, {}
  for name, one in pairs(parts.themes) do
    titles[name] = one.title
    t.eq({ #one.colors.night, #one.colors.day }, { 4, 4 }, name)
    t.eq(one.sweep, name == "riptide" and "up" or "across", name)
    t.eq({ one.tile.length % one.tile.step, one.tile.top, one.tile.bottom, one.tile.side }, { 0, 65, 42, 50 }, name)
  end
  t.eq(titles, themes)
end)

t.test("a name in a theme's colors reads at 4.5:1 on the card and in the list, also between two of them", function()
  t.mudlet()
  local theme = StickMUD.theme
  for name, one in pairs(StickMUD.parts.themes) do
    for mode, colors in pairs(one.colors) do
      for i, color in ipairs(colors) do
        local list = { color, colors[i + 1] and theme.between(color, colors[i + 1]) }
        for _, each in ipairs(list) do
          for _, ground in ipairs({ "field", "raised", "sunk" }) do
            local contrast = theme.contrast(each, theme.color(ground, mode))
            t.ok(contrast >= 4.5, string.format("%s, %s on %s by %s: %.2f", name, each, ground, mode, contrast))
          end
        end
      end
    end
  end
end)

t.test("every theme has its pictures, as large as the scripts say, and no others are there", function()
  t.mudlet()
  local parts, folder, there, wanted = StickMUD.parts, root .. "/src/resources/art/themes/", {}, {}
  for _, file in ipairs(lines('ls "' .. folder .. '"')) do
    there[file] = true
  end
  local crest, sparks = parts.themeSizes.crest, parts.themeSizes.sparks
  for name, one in pairs(parts.themes) do
    local tile = one.tile
    local wide, reach = tile.length, tile.side + tile.corner
    local sizes = { ["edge-top"] = { wide, tile.top }, ["edge-bottom"] = { wide, tile.bottom },
      ["edge-left"] = { tile.side, wide }, ["edge-right"] = { tile.side, wide },
      ["corner-top-left"] = { reach, tile.top + tile.corner }, ["corner-top-right"] = { reach, tile.top + tile.corner },
      ["corner-bottom-left"] = { reach, tile.bottom + tile.corner },
      ["corner-bottom-right"] = { reach, tile.bottom + tile.corner },
      sparks = { sparks.width, sparks.height }, crest = { crest.width, crest.height }, sweep = false }
    for piece, size in pairs(sizes) do
      local file = parts.themePath(name, piece):match("/StickMUD/art/themes/(.*)$")
      local bytes = read(folder .. file)
      wanted[file] = true
      if piece == "sweep" then
        local long = pngSize(bytes)[one.sweep == "up" and 2 or 1]
        t.eq(long, parts.themeSizes.sweep[one.sweep], file)
        t.eq(long % 4, 0, file)
      else
        t.has(file, "@2x.")
        local has = piece == "crest" and pngSize(bytes)
          or { bytes:byte(7) + 256 * bytes:byte(8), bytes:byte(9) + 256 * bytes:byte(10) }
        t.eq(has, { 2 * size[1], 2 * size[2] }, file)
      end
    end
  end
  t.eq(there, wanted)
  t.eq(parts.themePath("none", "crest"), nil)
  t.eq(parts.themePath("../races", "crest"), nil)
end)

-- The script looks at what the pictures show: seams, edges that cut something off, how much of the card a sweep hides.
t.test("the pictures of the themes repeat without a seam, leave the card free and stay small", function()
  local answer = table.concat(lines('python3 -B "' .. root .. '/tools/theme_art.py" --check 2>&1'), "\n")
  t.ok(answer:find("^110 pictures, %d+ bytes, as they should be$"), answer)
end)

t.test("the check of the themes needs nothing but Python, and says what is wrong with a picture", function()
  local answers = lines(string.format([==[PATH= "$(command -v python3)" -B -c '
import shutil, sys, tempfile
from pathlib import Path
root = Path(sys.argv[1])
sys.path.insert(0, str(root / "tools"))
import flair_art, theme_art as art
kept = art.FOLDER
def swap(files, one, other):
    files[one].write_bytes(files[other].read_bytes())
def steps(files, name, change, **more):
    count, delay = (art.SPARK_STEPS, art.SPARK_DELAY) if name == "sparks" else (art.STEPS, art.DELAY)
    pictures = [rows for _, rows in flair_art.read_gif(files[name])[1]]
    how = {"delay": delay, "again": name != "sparks", **more}
    flair_art.write_gif(files[name], change(pictures), [(0, 0, 0)] * 15, **how)
def still(files, name, change):
    rows = flair_art.read_png(files[name])
    rows = [bytes(value for pixel in change(row) for value in pixel) for row in rows]
    flair_art.write_png(files[name], len(rows[0]) // 4, rows, 6)
same = lambda pictures: pictures
for change in (
    lambda files: None,
    lambda files: files["crest"].unlink(),
    lambda files: files["edge-top"].write_bytes(files["edge-top"].read_bytes()[:-900]),
    lambda files: files["crest"].write_bytes(b""),
    lambda files: swap(files, "edge-left", "edge-top"),
    lambda files: steps(files, "edge-top", same, delay=5),
    lambda files: steps(files, "edge-top", same, again=False),
    lambda files: steps(files, "sparks", same, again=True),
    lambda files: steps(files, "sparks", lambda pictures: pictures[:-1] + pictures[9:10]),
    lambda files: steps(files, "edge-top", lambda pictures: pictures[:1] * art.STEPS),
    lambda files: steps(files, "edge-top", lambda pictures: [rows for rows in pictures[:4] for _ in range(4)]),
    lambda files: steps(files, "edge-top", lambda pictures: [[bytes(value for value in row[10:130] for _ in range(2))
                                                               for row in rows] for rows in pictures]),
    lambda files: steps(files, "edge-top", lambda pictures: [rows[::-1] for rows in pictures]),
    lambda files: steps(files, "corner-top-left", lambda pictures: [[bytes(b or 1 for b in row) for row in rows]
                                                                     for rows in pictures]),
    lambda files: still(files, "sweep", lambda row: [(*pixel[:3], min(3 * pixel[3], 255)) for pixel in row]),
    lambda files: still(files, "sweep", lambda row: row[200:] + row[:200]),
    lambda files: files["crest"].write_bytes(files["crest"].read_bytes() + bytes(200000)),
    lambda files: steps(files, "sparks", lambda pictures: pictures[-1:] * art.SPARK_STEPS),
    lambda files: still(files, "crest", lambda row: [(*pixel[:3], 0) for pixel in row]),
):
    with tempfile.TemporaryDirectory() as folder:
        art.FOLDER = kept
        for path in art.files("gale").values():
            shutil.copy(path, folder)
        art.FOLDER = Path(folder)
        change(art.files("gale"))
        print("; ".join(art.theme_problems("gale")[0]) or "good")
' "%s" 2>&1]==], root))
  for i, wanted in ipairs({
    "^good$",
    "^gale%-crest@2x%.png is missing$",
    "^gale%-edge%-top@2x%.gif is broken$",
    "^gale%-crest@2x%.png is broken$",
    "^gale%-edge%-left@2x%.gif is 240 by 130, not 100 by 240$",
    "^gale%-edge%-top@2x%.gif has not 16 steps of 12 hundredths of a second$",
    "^gale%-edge%-top@2x%.gif plays only once$",
    "^gale%-sparks@2x%.gif plays again and again$",
    "^gale%-sparks@2x%.gif leaves something over the card$",
    "^gale%-edge%-top@2x%.gif does not move$",
    "^gale%-edge%-top@2x%.gif jumps when it begins again$",
    "^gale%-edge%-top@2x%.gif does not go on where the next one begins$",
    "^gale%-edge%-top@2x%.gif is cut off at its outer side; gale%-edge%-top@2x%.gif does not reach the card$",
    "gale%-corner%-top%-left@2x%.gif covers a part of the card",
    "^gale%-sweep%.png hides the card$",
    "^gale%-sweep%.png is not empty at both ends$",
    "^gale: %d+ bytes are more than 260000$",
    "^gale%-sparks@2x%.gif shows nothing$",
    "^gale%-crest@2x%.png shows nothing$",
  }) do
    t.ok((answers[i] or ""):find(wanted), i .. ": " .. tostring(answers[i]))
  end
  t.eq(#answers, 19)
end)

t.test("without a whole scene the script says so in one line, ends with 1 and writes nothing", function()
  local answers = lines(string.format([==[python3 -B -c '
import subprocess, sys, tempfile
from pathlib import Path
root = Path(sys.argv[1])
fire = (root / "src/resources/art/scenes/fire.jpg").read_bytes()
run = "import sys; from pathlib import Path; sys.path.insert(0, sys.argv[1]); import flair_art as art; " \
    "art.ART = Path(sys.argv.pop()); sys.argv.pop(); art.main()"
for data in (None, b"", b"GIF89a", fire[:300], fire[:-2000], fire[:-1], fire[:2] + fire[200:]):
    with tempfile.TemporaryDirectory() as folder:
        scene = Path(folder, "scenes", "fire.jpg")
        scene.parent.mkdir()
        if data is not None:
            scene.write_bytes(data)
        done = subprocess.run([sys.executable, "-B", "-c", run, root / "tools", folder], capture_output=True, text=True)
        said = (done.stdout + done.stderr).replace(folder, "").strip()
        print(done.returncode, len(list(Path(folder).iterdir())), said)
' "%s" 2>&1]==], root))
  t.eq(answers[1], "1 1 /scenes/fire.jpg cannot be read: No such file or directory")
  for i = 2, 7 do
    t.eq(answers[i], "1 1 /scenes/fire.jpg is not a whole JPEG of the kind that this script reads")
  end
  t.eq(#answers, 7)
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
  for _, name in ipairs({ "frames/*.png", "banners/*.png", "movement/*.gif", "tools/flair_art.py",
    "themes/*", "tools/theme_art.py" }) do
    t.has(notice, name)
  end
end)

t.test("README and CREDITS name every kind of picture, and CREDITS what draws them", function()
  for _, name in ipairs({ "README.md", "CREDITS.md" }) do
    local text = read(root .. "/" .. name):gsub("%s+", " ")
    t.has(text, "The race portraits, the realm scenes, the frames, the banners, the moving pictures and the themes")
    t.has(text, "belong to StickMUD Entertainment, LLC")
  end
  t.has(read(root .. "/CREDITS.md"), "tools/flair_art.py")
  t.has(read(root .. "/CREDITS.md"), "tools/theme_art.py")
end)

t.test("the README says of each tier what the Support panel says", function()
  t.mudlet{}
  local text = read(root .. "/README.md")
  for _, tier in ipairs(StickMUD.support.tiers) do
    t.has(text, string.format("| **%s** | %s |", tier.name, tier.adds))
  end
  t.has(text, StickMUD.support.address)
  t.ok(not text:lower():find("donat", 1, true))
  t.has(text:gsub("%s+", " "), "**Flair is only for looks.** It changes how you look to others and nothing else.")
  t.ok(not text:lower():find("advantage", 1, true), "what a tier does in the game is not for the package to judge")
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
