local t = require("harness")

local path = t.home .. "/StickMUD_Settings.lua"
local old = t.home .. "/Content_Preferences.lua"

local slots = {
  sideTop = { "map", "watch", "room", "bag" },
  sideBottom = { "chat" },
  secondTop = { "character", "effects", "skills" },
  secondBottom = { "players", "party", "events" },
}

local defaults = {
  mode = "balanced", width = "normal", theme = "auto", accent = "auto", matchGame = false, largeVideo = false,
  slots = slots,
  front = { sideTop = "map", sideBottom = "chat", secondTop = "character", secondBottom = "players" },
  hidden = {}, textSize = {}, chat = { times = false, tab = "all" }, watched = {},
}

local function start(files, dpi)
  local m = t.mudlet{ files = files, dpi = dpi }
  local settings = StickMUD.settings
  settings.load()
  return settings, m
end

local function isDefault(settings, but)
  for key, value in pairs(defaults) do
    if not (but and but[key]) then
      t.eq(settings.get(key), value, key)
    end
  end
  t.eq(settings.get("gameColors"), nil)
end

local function saved(m)
  local data = assert(loadstring(m.files[path]))()
  local function read(value)
    if type(value) ~= "table" then
      return value
    end
    local made = {}
    for key, item in pairs(data[value[1]]) do
      made[read(key)] = read(item)
    end
    return made
  end
  return read({ 1 })
end

local function topics()
  local heard = {}
  StickMUD.bus.on("settings", "test", function(key)
    heard[#heard + 1] = key
  end)
  return heard
end

local function told(m, text)
  local count = 0
  for _, echo in ipairs(m.main().echoes) do
    count = count + (echo.text == text and 1 or 0)
  end
  return count
end

t.test("with no file the choices are the defaults, and nothing is written", function()
  local settings, m = start()
  t.eq(settings.path(), path)
  isDefault(settings)
  t.eq(m.files[path], nil)
  t.eq(m.timerCount(), 0)
end)

t.test("a choice is saved and read back", function()
  local settings, m = start()
  settings.set("mode", "quiet")
  t.eq(saved(m).version, 1)
  m.advance(2)
  settings = start(m.files)
  t.eq(settings.get("mode"), "quiet")
  isDefault(settings, { mode = true })
end)

t.test("every kind of value comes back from the file", function()
  local settings, m = start()
  local chosen = {
    width = "wide", theme = "day", accent = "water", matchGame = true, effectsRow = true,
    largeVideo = true,
    gameColors = { fg = { 1, 2, 3 }, bg = { 4, 5, 6 } }, hidden = { bag = true, help = true },
    textSize = { chat = 12, map = 9 }, chat = { times = true, tab = "Guild" }, watched = { intro = true },
  }
  for key, value in pairs(chosen) do
    settings.set(key, value)
  end
  settings.flush()
  settings = start(m.files)
  for key, value in pairs(chosen) do
    t.eq(settings.get(key), value, key)
  end
end)

t.test("a file's unknown panels are dropped, a panel is kept once, and missing ones go home", function()
  local settings = start({ [path] = {
    version = 1,
    slots = {
      sideTop = { "chat", "nonsense", "map", "map", "help" },
      sideBottom = { "chat", "bag" },
      secondTop = { "players" },
      elsewhere = { "room" },
    },
    front = { sideTop = "watch", sideBottom = "bag", secondTop = "character", secondBottom = "players" },
  } })
  t.eq(settings.get("slots"), {
    sideTop = { "chat", "map", "watch", "room" },
    sideBottom = { "bag" },
    secondTop = { "players", "character", "effects", "skills" },
    secondBottom = { "party", "events" },
  })
  t.eq(settings.get("front"), { sideTop = "watch", sideBottom = "bag", secondTop = "character", secondBottom = "party" })
end)

t.test("slots and front are cleaned when set, and a slot may end up empty", function()
  local settings, m = start()
  local heard = topics()
  local moved = settings.get("slots")
  moved.sideBottom = { "junk" }
  table.insert(moved.sideTop, "chat")
  table.insert(moved.secondTop, "map")
  settings.set("slots", moved)
  t.eq(settings.get("slots").sideTop, { "map", "watch", "room", "bag", "chat" })
  t.eq(settings.get("slots").sideBottom, {})
  t.eq(settings.get("slots").secondTop, slots.secondTop)
  t.eq(settings.get("front").sideBottom, nil)
  t.eq(heard, { "slots", "front" })
  settings.set("front", { sideTop = "chat", sideBottom = "chat", secondTop = "map" })
  t.eq(settings.get("front"), { sideTop = "chat", secondTop = "character", secondBottom = "players" })
  settings.flush()
  t.eq(start(m.files).get("slots").sideBottom, {})
end)

t.test("a wrong value in the file gives that key its default and keeps the rest", function()
  local settings, m = start({ [path] = {
    version = 1, mode = "loud", width = 3, theme = "day", accent = "pink", matchGame = "yes", gameColors = "red",
    effectsRow = 1,
    slots = "none", front = 7, hidden = { bag = true, nonsense = true, map = "yes" },
    textSize = { chat = "big", map = 12, nonsense = 10, bag = 2.5, room = 0 },
    chat = { times = "yes", tab = "Clan" }, watched = { intro = true, [2] = true, other = 1 }, extra = true,
  } })
  isDefault(settings, { theme = true, hidden = true, textSize = true, chat = true, watched = true })
  t.eq(settings.get("theme"), "day")
  t.eq(settings.get("hidden"), { bag = true })
  t.eq(settings.get("textSize"), { map = 12 })
  t.eq(settings.get("chat"), { times = false, tab = "Clan" })
  t.eq(settings.get("watched"), { intro = true })
  t.eq(m.files[path .. ".bad"], nil)
end)

t.test("a file that is not Lua gives the defaults and is kept aside", function()
  for _, text in ipairs({ "not lua {{", "", "return 5", "return {{}}" }) do
    local settings, m = start({ [path] = text })
    isDefault(settings)
    t.eq(m.files[path .. ".bad"], text, text)
    t.eq(m.files[path], text, text)
  end
end)

t.test("a damaged file is told, with the name of the copy", function()
  local words = "\nThe file with your choices for the StickMUD GUI was damaged, so some or all of them are gone."
  local kept = " The damaged file is kept here: " .. path .. ".bad"
  for _, files in ipairs({ { [path] = string.rep("\0", 700) }, { [path] = "return {{{", [path .. ".old"] =
    { version = 1, mode = "full" } } }) do
    local _, m = start(files)
    t.eq(told(m, words .. kept .. "\n"), 1)
  end
  local m = t.mudlet{ files = { [path] = "return {{{" } }
  local open = io.open
  io.open = function(name, mode)
    if mode == "wb" then
      return nil, "No space left on device"
    end
    return open(name, mode)
  end
  StickMUD.settings.load()
  t.eq({ told(m, words .. "\n"), #m.main().echoes }, { 1, 1 }, "no copy could be made")
end)

t.test("a copy that did not reach the disk whole is not called one", function()
  local m = t.mudlet{ files = { [path] = "return {{{" } }
  local open = io.open
  io.open = function(name, mode)
    local file, problem = open(name, mode)
    if file and mode == "wb" then
      file.close = function() return nil, "No space left on device" end
    end
    return file, problem
  end
  StickMUD.settings.load()
  t.eq(#m.debug, 1)
  t.has(m.debug[1], "No space left on device")
  t.ok(not m.main().echoes[1].text:find(".bad", 1, true))
end)

t.test("a file that is whole, missing or of another version is not called damaged", function()
  for _, files in ipairs({ {}, { [path] = { version = 1 } }, { [path] = { version = 99 } },
    { [path] = { version = 1 }, [path .. ".new"] = "return {{{" } }) do
    local _, m = start(files)
    t.eq(#m.main().echoes, 0)
  end
end)

t.test("a file of another version gives the defaults and stays until a setting changes", function()
  local settings, m = start({ [path] = { version = 99, mode = "full" } })
  local text = m.files[path]
  isDefault(settings)
  t.eq(m.files[path .. ".v99"], text)
  m.advance(5)
  settings.flush()
  t.eq(m.files[path], text)
  settings.set("mode", "quiet")
  t.eq(saved(m).version, 1)
  t.eq(m.files[path .. ".v99"], text)
end)

local from134 = { ["GUI.ChatAllConsole"] = { fontSize = 12, timestamp = true } }

t.test("the chat's text size and times come over from 134", function()
  local settings, m = start({ [old] = from134 })
  t.eq(settings.get("textSize"), { chat = 12 })
  t.eq(settings.get("chat"), { times = true, tab = "all" })
  isDefault(settings, { textSize = true, chat = true })
  t.eq(saved(m).version, 1)
end)

t.test("134 counted in points, so its text size comes over as large as it was", function()
  t.eq(start({ [old] = from134 }, 96).get("textSize"), { chat = 16 })
end)

t.test("nothing comes over from 134 once there is a settings file", function()
  local settings = start({ [old] = from134, [path] = { version = 1 } })
  isDefault(settings)
end)

t.test("a broken or odd file of 134 brings nothing over", function()
  for _, text in ipairs({ "not lua {{", "return 5", { ["GUI.ChatAllConsole"] = { fontSize = "big" } } }) do
    local settings, m = start({ [old] = text })
    isDefault(settings)
    t.eq(m.files[path], nil)
  end
end)

t.test("set and get refuse what they do not know, and change nothing", function()
  local settings, m = start()
  local heard = topics()
  local function refuses(fn, name)
    local done, problem = pcall(fn)
    t.ok(not done, name)
    t.has(problem, "'" .. name .. "'")
  end
  refuses(function() settings.get("colour") end, "colour")
  refuses(function() settings.set("colour", 1) end, "colour")
  refuses(function() settings.set("version", 2) end, "version")
  for key, value in pairs({
    mode = "loud", width = 1, theme = "dusk", accent = "gold", matchGame = "yes", gameColors = "red", slots = "none",
    front = true, hidden = { nonsense = true }, textSize = { chat = 0 }, chat = { times = true },
    watched = { intro = false },
  }) do
    refuses(function() settings.set(key, value) end, key)
  end
  refuses(function() settings.set("mode", nil) end, "mode")
  refuses(function() settings.set("chat", { times = true, tab = "all", size = 1 }) end, "chat")
  isDefault(settings)
  t.eq(heard, {})
  t.eq(m.files[path], nil)
end)

t.test("a change is announced with its key, and the same value again does nothing", function()
  local settings, m = start()
  local heard = topics()
  settings.set("mode", "balanced")
  settings.set("slots", settings.get("slots"))
  t.eq(heard, {})
  t.eq(m.files[path], nil)
  t.eq(m.timerCount(), 0)
  settings.set("mode", "full")
  t.eq(heard, { "mode" })
end)

t.test("what get hands out and set takes in cannot change what is stored", function()
  local settings = start()
  settings.get("slots").sideTop[1] = "bag"
  settings.get("chat").times = true
  isDefault(settings)
  local chat = settings.get("chat")
  chat.tab = "Tells"
  settings.set("chat", chat)
  chat.tab = "Guild"
  t.eq(settings.get("chat").tab, "Tells")
end)

t.test("the first change is written at once, later ones together when the second ends", function()
  local settings, m = start()
  settings.set("mode", "quiet")
  t.eq(saved(m).mode, "quiet")
  local first = m.files[path]
  settings.set("mode", "full")
  settings.set("width", "wide")
  t.eq(m.files[path], first)
  m.advance(1)
  t.eq(saved(m).mode, "full")
  t.eq(saved(m).width, "wide")
  -- The late write opens a second of its own.
  settings.set("width", "narrow")
  t.eq(saved(m).width, "wide")
  m.advance(1)
  t.eq(saved(m).width, "narrow")
  m.advance(1)
  t.eq(m.timerCount(), 0)
end)

t.test("flush writes what is waiting and leaves no timer", function()
  local settings, m = start()
  settings.flush()
  t.eq(m.files[path], nil)
  settings.set("mode", "quiet")
  settings.set("mode", "full")
  settings.flush()
  t.eq(saved(m).mode, "full")
  t.eq(m.timerCount(), 0)
end)

t.test("loading again keeps a change that was waiting to be written", function()
  local settings, m = start()
  settings.set("mode", "quiet")
  settings.set("mode", "full")
  m.loadScripts()
  StickMUD.settings.load()
  t.eq(StickMUD.settings.get("mode"), "full")
  t.eq(saved(m).mode, "full")
  t.eq(m.timerCount(), 0)
end)

t.test("reset puts the defaults back, announces what changed and saves", function()
  local settings, m = start()
  settings.set("mode", "quiet")
  settings.set("hidden", { bag = true })
  -- What a change before it has left to write would bring the reset to the disk as well.
  m.advance(3)
  t.eq({ saved(m).mode, m.timerCount() }, { "quiet", 0 })
  local heard = topics()
  settings.reset()
  table.sort(heard)
  t.eq(heard, { "hidden", "mode" })
  isDefault(settings)
  m.advance(3)
  isDefault(start(m.files))
end)

t.test("a file that cannot be written is reported once and raises nothing", function()
  local settings, m = start()
  local open = io.open
  io.open = function(name, mode)
    if mode == "w" then
      return nil, name .. ": Permission denied"
    end
    return open(name, mode)
  end
  settings.set("mode", "quiet")
  m.advance(1)
  settings.set("mode", "full")
  settings.flush()
  t.eq(#m.debug, 1)
  t.has(m.debug[1], "Permission denied")
  t.eq(settings.get("mode"), "full")
  io.open = open
  settings.set("mode", "quiet")
  t.eq(saved(m).mode, "quiet")
end)

local unsaved = "\nThe StickMUD GUI could not save your choices. It will try again. Is the disk full?\n"

for _, system in ipairs({ "mac", "android" }) do
  t.test("what could not be saved is told once and tried again until it is saved: " .. system, function()
    local m = t.mudlet{ os = system, width = 400, height = 760 }
    local settings, save, tries = StickMUD.settings, table.save, 0
    table.save = function(name)
      tries = tries + 1
      m.files[name] = ""
      return nil, "No space left on device"
    end
    m.start()
    settings.set("mode", "full")
    m.advance(2)
    t.eq({ told(m, unsaved), settings.unsaved, m.files[path] }, { 1, true })
    local before = tries
    m.advance(60)
    t.eq({ tries - before, told(m, unsaved) }, { 2, 1 })
    settings.flush()
    t.eq(tries - before, 3)
    table.save = save
    m.advance(30)
    t.eq({ saved(m).mode, settings.unsaved }, { "full" })
    t.ok(saved(m).own, "what the player's window had")
    m.advance(60)
    table.save = function() error("nothing is waiting", 0) end
    m.advance(60)
    t.eq({ told(m, unsaved), #m.debug }, { 1, 1 })
  end)

  t.test("an uninstall on a full disk leaves no timer: " .. system, function()
    local m = t.mudlet{ os = system, width = 400, height = 760 }
    table.save = function() return nil, "No space left on device" end
    m.start()
    m.raise("sysUninstallPackage", "StickMUD")
    t.eq(m.timerCount(), 0)
  end)
end

t.test("choices that still cannot be saved are kept when the settings are read again", function()
  local settings, m = start({ [path] = { version = 1, mode = "quiet" } })
  local save = table.save
  table.save = function() return nil, "No space left on device" end
  settings.set("mode", "full")
  settings.load()
  t.eq({ settings.get("mode"), settings.unsaved }, { "full", true })
  table.save = save
  settings.flush()
  t.eq({ saved(m).mode, settings.unsaved }, { "full" })
end)

t.test("a new file that is whole but cannot take its name is not told to the player", function()
  local settings, m = start({ [path] = { version = 1 } })
  os.rename = function() return nil, "Permission denied" end
  settings.set("mode", "quiet")
  t.eq({ told(m, unsaved), settings.unsaved, #m.debug }, { 0, nil, 1 })
end)

local own = { wrap = 200, right = 30, bottom = 0, lowered = 80, raised = 123 }

t.test("the window's own color is kept, also over a reset", function()
  local settings, m = start()
  settings.set("gameColors", { own = { 1, 2, 3, 255 } })
  settings.reset()
  settings.flush()
  t.eq(start(m.files).get("gameColors"), { own = { 1, 2, 3, 255 } })
end)

t.test("the player's own wrap and borders are kept, also over a reset", function()
  local settings, m = start()
  t.eq(settings.get("own"), nil)
  settings.set("own", own)
  settings.set("mode", "quiet")
  local heard = topics()
  settings.reset()
  t.eq(heard, { "mode" })
  t.eq(settings.get("own"), own)
  settings.flush()
  settings, m = start(m.files)
  t.eq(settings.get("own"), own)
  settings.set("own", nil)
  settings.flush()
  t.eq(start(m.files).get("own"), nil)
end)

t.test("impossible own values in the file are dropped, and refused when set", function()
  local settings = start({ [path] = {
    version = 1, own = { wrap = 0, right = "wide", bottom = 1000001, lowered = 80.5, raised = "all", left = 3 },
  } })
  t.eq(settings.get("own"), {})
  t.eq(start({ [path] = { version = 1, own = "none" } }).get("own"), nil)
  t.eq(start({ [path] = { version = 1, own = { wrap = 90, right = -5 } } }).get("own"), { wrap = 90, right = -5 })
  t.ok(not pcall(StickMUD.settings.set, "own", { wrap = 0 }))
  t.ok(not pcall(StickMUD.settings.set, "own", 7))
end)

-- ---- Keeping the file whole -------------------------------------------------------------------------------------

-- Written by the first build of this package in Mudlet 5.1.2, which saved straight into the file.
local firstBuilds = [[
return {{["watched"] = {2},["matchGame"] = true,["own"] = {3},["chat"] = {4},["slots"] = {5},["width"] = "wide",["textSize"] = {6},["hidden"] = {7},["version"] = 1,["front"] = {8},["gameColors"] = {9},["mode"] = "full",["theme"] = "day",["accent"] = "water",},
{["intro"] = true,},
{["raised"] = 91,["lowered"] = 91,["bottom"] = 0,["right"] = 0,["wrap"] = 100,},
{["tab"] = "guild",["times"] = true,},
{["sideBottom"] = {10},["secondBottom"] = {11},["sideTop"] = {12},["secondTop"] = {13},},
{["map"] = 16,["chat"] = 12,},
{["bag"] = true,},
{["sideBottom"] = "chat",["secondBottom"] = "party",["sideTop"] = "room",["secondTop"] = "effects",},
{["own"] = {14},},
{[1] = "chat",},
{[1] = "players",[2] = "party",[3] = "events",},
{[1] = "room",[2] = "map",[3] = "watch",[4] = "bag",},
{[1] = "character",[2] = "effects",[3] = "skills",},
{[1] = 0,[2] = 0,[3] = 0,[4] = 255,},
}]]

local firstChoices = {
  mode = "full", width = "wide", theme = "day", accent = "water", matchGame = true,
  gameColors = { own = { 0, 0, 0, 255 } }, hidden = { bag = true }, textSize = { chat = 12, map = 16 },
  chat = { times = true, tab = "guild" }, watched = { intro = true },
  own = { wrap = 100, right = 0, bottom = 0, lowered = 91, raised = 91 },
  slots = { sideTop = { "room", "map", "watch", "bag" }, sideBottom = { "chat" },
    secondTop = { "character", "effects", "skills" }, secondBottom = { "players", "party", "events" } },
  front = { sideTop = "room", sideBottom = "chat", secondTop = "effects", secondBottom = "party" },
}

local function chosen(settings)
  local made = {}
  for key in pairs(firstChoices) do
    made[key] = settings.get(key)
  end
  return made
end

local function with(changes)
  return t.copy(firstChoices, changes)
end

-- Notes the files as they are after each step that a program can be ended at, with a half written text as one of them.
-- On Windows a file cannot take the name of one that is there. The act with the number in "fails" does not succeed.
local function watchDisk(m, windows, fails)
  local open, rename, remove, steps = io.open, os.rename, os.remove, { acts = 0 }
  local function note(name)
    steps[#steps + 1] = { name = name, files = t.copy(m.files) }
  end
  local function step(name, act)
    steps.acts = steps.acts + 1
    if steps.acts == fails then
      steps.failed = name
      note(name .. ", which failed")
      return nil, "Input/output error"
    end
    local done, problem = act()
    note(name)
    return done, problem
  end
  io.open = function(name, mode)
    if not (mode or "r"):find("w") then
      return open(name, mode)
    end
    local file
    local done, problem = step("open " .. name, function()
      file = open(name, mode)
      return true
    end)
    return done and { close = function() return true end, write = function(_, text)
      file:write(text:sub(1, math.floor(#text / 2)))
      note("half of " .. name)
      return step("write " .. name, function() return file:write(text:sub(math.floor(#text / 2) + 1)) end)
    end } or nil, problem
  end
  os.rename = function(from, to)
    if windows and m.files[to] then
      return nil, to .. ": File exists"
    end
    return step("rename " .. from .. " to " .. to, function() return rename(from, to) end)
  end
  os.remove = function(name)
    if not m.files[name] then
      return remove(name)
    end
    return step("remove " .. name, function() return remove(name) end)
  end
  return steps, function()
    io.open, os.rename, os.remove = open, rename, remove
  end
end

t.test("an update takes over all the choices in a file that the first build wrote", function()
  local settings, m = start({ [path] = firstBuilds })
  t.eq(chosen(settings), firstChoices)
  settings.set("mode", "quiet")
  settings.flush()
  t.eq(chosen(start(m.files)), with{ mode = "quiet" })
end)

for _, system in ipairs({ "mac", "windows" }) do
  t.test("whenever the program ends during a save, the choices are there at the next start: " .. system, function()
    local settings, m = start({ [path] = firstBuilds })
    local steps = watchDisk(m, system == "windows")
    settings.set("mode", "quiet")
    m.advance(1)
    settings.set("mode", "balanced")
    settings.flush()
    t.ok(#steps >= 8, #steps .. " steps")
    local seen = {}
    for _, step in ipairs(steps) do
      local got = chosen(start(step.files))
      seen[got.mode] = true
      t.eq(got, with{ mode = got.mode }, step.name)
    end
    t.eq(seen, { full = true, quiet = true, balanced = true })
  end)

  t.test("a step of a save that fails costs none of the choices: " .. system, function()
    local fails, name = 0, nil
    repeat
      fails = fails + 1
      local settings, m = start({ [path] = firstBuilds })
      local steps, stop = watchDisk(m, system == "windows", fails)
      settings.set("mode", "quiet")
      stop()
      name = steps.failed
      if name then
        local failed = m.files
        t.eq(settings.get("mode"), "quiet", name)
        for _, step in ipairs(steps) do
          local got = chosen(start(step.files))
          t.eq(got, with{ mode = got.mode }, name .. ", ended after " .. step.name)
        end
        -- It is tried again with the next change, and nothing is left lying about.
        settings, m = start(failed)
        settings.set("width", "narrow")
        settings.flush()
        t.eq(chosen(start(m.files)), with{ mode = settings.get("mode"), width = "narrow" }, name)
        t.eq({ m.files[path .. ".new"], m.files[path .. ".old"] }, {}, name)
      end
    until not name
    t.eq(fails, system == "windows" and 6 or 4)
  end)
end

t.test("a save on a full disk that raises no error leaves the file as it was", function()
  local settings, m = start({ [path] = firstBuilds })
  local save = table.save
  table.save = function(name, data)
    save(name, data)
    m.files[name] = m.files[name]:sub(1, 200)
    return true
  end
  settings.set("mode", "quiet")
  table.save = save
  t.eq(m.files[path], firstBuilds)
  t.eq(#m.debug, 1)
  t.eq(chosen(start(m.files)), firstChoices)
end)

t.test("a temporary file that was left over is used only when it is whole", function()
  local settings, m = start({ [path] = firstBuilds })
  settings.set("mode", "quiet")
  local newer = m.files[path]
  for _, case in ipairs({
    { { [path] = firstBuilds, [path .. ".new"] = newer:sub(1, 300) }, "full" },
    { { [path] = firstBuilds, [path .. ".new"] = "" }, "full" },
    { { [path] = firstBuilds, [path .. ".new"] = "return {{}}" }, "full" },
    { { [path] = firstBuilds, [path .. ".new"] = newer }, "quiet" },
    { { [path .. ".new"] = newer }, "quiet" },
    { { [path .. ".new"] = newer, [path .. ".old"] = firstBuilds }, "quiet" },
    { { [path .. ".new"] = newer:sub(1, 300), [path .. ".old"] = firstBuilds }, "full" },
    { { [path] = "return {{{", [path .. ".old"] = firstBuilds }, "full" },
    { { [path] = newer, [path .. ".old"] = firstBuilds }, "quiet" },
  }) do
    local note = table.concat(table.keys(case[1]), " ") .. " " .. case[2]
    settings, m = start(case[1])
    t.eq(chosen(settings), with{ mode = case[2] }, note)
    t.eq({ m.files[path .. ".new"], m.files[path .. ".old"] }, {}, note)
    t.eq(chosen(start(m.files)), with{ mode = case[2] }, note .. ", once more")
  end
end)

t.test("a file of another version still says what the player's window had", function()
  local settings, m = start({ [path] = (firstBuilds:gsub('%["version"%] = 1', '["version"] = 99')) })
  t.eq(settings.get("mode"), "balanced")
  t.eq({ settings.get("own"), settings.get("gameColors") }, { firstChoices.own, firstChoices.gameColors })
  settings.set("mode", "quiet")
  settings = start(m.files)
  t.eq({ settings.get("mode"), settings.get("own"), settings.get("gameColors") },
    { "quiet", firstChoices.own, firstChoices.gameColors })
  settings = start({ [path] = { version = 99, own = { right = "wide", wrap = 90 }, gameColors = "red" } })
  t.eq({ settings.get("own"), settings.get("gameColors") }, { { wrap = 90 } })
end)

t.test("a file that is there but cannot be read is left alone for the session, and the player hears it once", function()
  for _, how in ipairs({ "open", "read" }) do
    local m = t.mudlet{ files = { [path] = firstBuilds, [path .. ".old"] = "older", [old] = {
      ["GUI.ChatAllConsole"] = { fontSize = 12, timestamp = true } } } }
    local settings = StickMUD.settings
    local open = io.open
    if how == "open" then
      m.unreadable[path] = true
    else
      io.open = function(name, mode)
        if name ~= path or mode and mode:find("w") then
          return open(name, mode)
        end
        return { read = function() return nil, "Input/output error" end, close = function() return true end }
      end
    end
    local before = t.copy(m.files)
    settings.load()
    isDefault(settings)
    t.eq(#m.main().echoes, 1)
    t.eq(m.main().echoes[1].text, "\nThe StickMUD GUI could not read your saved choices, so it uses the standard ones "
      .. "for now. Changes you make now are not saved. Your saved choices are still in this file: " .. path
      .. ". Restart Mudlet to try again.\n")
    settings.set("mode", "quiet")
    m.advance(2)
    settings.set("width", "wide")
    settings.flush()
    settings.reset()
    settings.flush()
    settings.load()
    t.eq(#m.main().echoes, 1)
    t.eq(m.files, before, how)
    io.open, m.unreadable[path] = open, nil
    settings.load()
    t.eq(chosen(settings), firstChoices, "at the next start it can be read")
    settings.set("mode", "quiet")
    settings.flush()
    t.eq(chosen(start(m.files)), with{ mode = "quiet" })
  end
end)

t.test("what a save that was cut short left is not lost either when it cannot be read", function()
  local newer = with{ mode = "quiet" }
  -- What is there, which of it cannot be read, whether that ends the saving, and the choices once all can be read.
  for i, case in ipairs({
    { { [".new"] = true }, ".new", true, newer },
    { { [".old"] = true }, ".old", true, newer },
    { { [""] = firstBuilds, [".new"] = true }, ".new", true, newer },
    { { [""] = "return {{{", [".old"] = true }, ".old", true, newer },
    { { [".new"] = "return {{{", [".old"] = true }, ".old", true, newer },
    { { [""] = firstBuilds, [".new"] = true }, "", false, newer },
    { { [""] = firstBuilds, [".old"] = true }, ".old", false, firstChoices },
  }) do
    local note = "case " .. i
    local settings, m = start({ [path] = firstBuilds })
    settings.set("mode", "quiet")
    settings.flush()
    local whole, files = m.files[path], {}
    for suffix, content in pairs(case[1]) do
      files[path .. suffix] = content == true and whole or content
    end
    m = t.mudlet{ files = files }
    settings = StickMUD.settings
    m.unreadable[path .. case[2]] = true
    settings.load()
    if case[3] then
      t.eq(#m.main().echoes, 1, note)
      t.has(m.main().echoes[1].text, "still in this file: " .. path .. case[2] .. ". Restart")
      settings.set("width", "wide")
      settings.flush()
      t.eq(m.files, files, note)
      m.unreadable[path .. case[2]] = nil
      settings.load()
    else
      t.eq(#m.main().echoes, 0, note)
    end
    t.eq(chosen(settings), case[4], note)
  end
end)
