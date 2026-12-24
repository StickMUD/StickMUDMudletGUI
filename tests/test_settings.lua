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
  mode = "balanced", width = "normal", theme = "auto", accent = "auto", matchGame = false, slots = slots,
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
    width = "wide", theme = "day", accent = "water", matchGame = true,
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
  local heard = topics()
  settings.reset()
  table.sort(heard)
  t.eq(heard, { "hidden", "mode" })
  isDefault(settings)
  settings.flush()
  isDefault(start(m.files))
end)

t.test("a file that cannot be written is reported once and raises nothing", function()
  local settings, m = start()
  local open = io.open
  io.open = function(name, mode)
    if name == path and mode == "w" then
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
