StickMUD.settings = StickMUD.settings or {}

local settings = StickMUD.settings
local bus = StickMUD.bus

local version = 1

-- "slots" comes before "front", which is checked against it.
local keys = {
  "mode", "width", "effectsRow", "theme", "accent", "movement", "matchGame", "gameColors", "slots", "front", "hidden",
  "textSize", "chat", "watched", "largeVideo", "own",
}

local slotNames = { "sideTop", "sideBottom", "secondTop", "secondBottom" }

local defaults = {
  mode = "balanced", width = "normal", effectsRow = false, theme = "auto", accent = "auto", movement = true,
  matchGame = false,
  slots = {
    sideTop = { "map", "watch", "room", "bag" }, sideBottom = { "chat" },
    secondTop = { "character", "effects", "skills" }, secondBottom = { "players", "party", "events" },
  },
  front = { sideTop = "map", sideBottom = "chat", secondTop = "character", secondBottom = "players" },
  hidden = {}, textSize = {}, chat = { times = false, tab = "all" }, watched = {}, largeVideo = false,
}

-- These open as drawers: panels that no slot holds.
local panels = { help = true, sound = true, support = true, flair = true, display = true, settings = true }
local slotted = {}
for _, ids in pairs(defaults.slots) do
  for _, id in ipairs(ids) do
    panels[id], slotted[id] = true, true
  end
end

local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local made = {}
  for key, item in pairs(value) do
    made[key] = copy(item)
  end
  return made
end

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end
  for key, item in pairs(a) do
    if not same(item, b[key]) then
      return false
    end
  end
  for key in pairs(b) do
    if a[key] == nil then
      return false
    end
  end
  return true
end

-- The depth limit also stops a table that holds itself, which a file can describe.
local function plain(value, depth)
  local kind = type(value)
  if kind ~= "table" then
    return kind == "string" or kind == "number" or kind == "boolean"
  end
  if depth > 4 then
    return false
  end
  for key, item in pairs(value) do
    if type(key) == "table" or not plain(item, depth + 1) then
      return false
    end
  end
  return true
end

-- Each cleaner returns what may be stored, or nil for nothing usable, and then whether that is all it was given.
local function choice(...)
  local allowed = {}
  for _, word in ipairs({ ... }) do
    allowed[word] = true
  end
  return function(value)
    if allowed[value] then
      return value, true
    end
  end
end

local function entries(fits)
  return function(value)
    if type(value) ~= "table" then
      return
    end
    local made, all = {}, true
    for key, item in pairs(value) do
      if fits(key, item) then
        made[key] = item
      else
        all = false
      end
    end
    return made, all
  end
end

local clean = {
  mode = choice("quiet", "balanced", "full"),
  width = choice("narrow", "normal", "wide"),
  theme = choice("auto", "day", "night"),
  accent = choice("auto", "or", "fire", "water", "earth", "wind", "spirit"),
  hidden = entries(function(id, on)
    return panels[id] and on == true
  end),
  textSize = entries(function(id, points)
    return panels[id] and type(points) == "number" and points >= 1 and points <= 99 and points % 1 == 0
  end),
  watched = entries(function(id, on)
    return type(id) == "string" and on == true
  end),
}

-- What the player's window had before the layout changed it, and the lowest and highest wrap it has lowered it to.
-- The limits are Mudlet's: a million for a border, any int from 1 for a wrap.
local ownNumbers = entries(function(key, number)
  if type(number) ~= "number" or number % 1 ~= 0 then
    return false
  elseif key == "wrap" or key == "lowered" or key == "raised" then
    return number >= 1 and number < 2 ^ 31
  end
  return (key == "right" or key == "bottom") and math.abs(number) <= 1000000
end)

function clean.own(value)
  if value == nil then
    return nil, true
  end
  return ownNumbers(value)
end

function clean.matchGame(value)
  if type(value) == "boolean" then
    return value, true
  end
end
clean.movement, clean.effectsRow, clean.largeVideo = clean.matchGame, clean.matchGame, clean.matchGame

function clean.gameColors(value)
  if value == nil then
    return nil, true
  elseif type(value) == "table" and plain(value, 1) then
    return copy(value), true
  end
end

function clean.slots(value)
  if type(value) ~= "table" then
    return
  end
  local made, placed = {}, {}
  local function place(slot, id)
    if not placed[id] then
      made[slot][#made[slot] + 1] = id
      placed[id] = true
    end
  end
  for _, slot in ipairs(slotNames) do
    made[slot] = {}
    for _, id in ipairs(type(value[slot]) == "table" and value[slot] or {}) do
      if slotted[id] then
        place(slot, id)
      end
    end
  end
  for _, slot in ipairs(slotNames) do
    for _, id in ipairs(defaults.slots[slot]) do
      place(slot, id)
    end
  end
  return made, true
end

function clean.front(value, values)
  if type(value) ~= "table" then
    return
  end
  local made = {}
  for _, slot in ipairs(slotNames) do
    local ids = values.slots[slot]
    made[slot] = ids[1]
    for _, id in ipairs(ids) do
      if id == value[slot] then
        made[slot] = id
      end
    end
  end
  return made, true
end

function clean.chat(value)
  if type(value) ~= "table" then
    return
  end
  local made, all = copy(defaults.chat), true
  if type(value.times) == "boolean" then
    made.times = value.times
  else
    all = false
  end
  if type(value.tab) == "string" and value.tab ~= "" then
    made.tab = value.tab
  else
    all = false
  end
  for key in pairs(value) do
    all = all and made[key] ~= nil
  end
  return made, all
end

settings.values = settings.values or copy(defaults)

function settings.path()
  return getMudletHomeDir() .. "/StickMUD_Settings.lua"
end

local function report(problem)
  if not settings.reported then
    settings.reported = true
    debugc("StickMUD: could not save the settings: " .. tostring(problem))
  end
end

-- What a save that was cut short can leave beside the file: the new one, and on Windows the one before it.
local function newPath()
  return settings.path() .. ".new"
end

local function oldPath()
  return settings.path() .. ".old"
end

-- What a file holds, or nil unless it is a whole one of ours. table.load runs the file, and into a table of its own, or
-- it would fill in globals.
local function read(path)
  local data = {}
  if io.exists(path) and pcall(table.load, path, data) then
    return data
  end
end

local function readOurs(path)
  local data = read(path)
  return data and type(data.version) == "number" and data or nil
end

-- Puts the new file, which is whole by now, in the place of the one before. On Windows a file cannot take the name of
-- one that is there. When this fails the new one stays, and what was there under one name or the other. At the next
-- start the newest counts.
local function replace()
  local path, new, old = settings.path(), newPath(), oldPath()
  local done, problem = os.rename(new, path)
  if not done and io.exists(path) then
    os.remove(old)
    if os.rename(path, old) then
      done, problem = os.rename(new, path)
    end
  end
  if done then
    os.remove(old)
  end
  return done, problem
end

-- While settings.unsaved is set the newest choices are on the disk nowhere, not even in a new file that is whole.
local function setUnsaved(unsaved)
  settings.unsaved = unsaved or nil
  if not unsaved then
    return
  end
  settings.again = settings.again or tempTimer(30, function()
    settings.again = nil
    settings.flush()
  end)
  if not settings.toldUnsaved then
    settings.toldUnsaved = true
    echo("main", "\nThe StickMUD GUI could not save your choices. It will try again. Is the disk full?\n")
  end
end

local function write()
  if settings.locked then
    return
  end
  local data = { version = version }
  for _, key in ipairs(keys) do
    data[key] = settings.values[key]
  end
  local done, saved, problem = pcall(table.save, newPath(), data)
  if not done then
    saved, problem = nil, saved
  elseif saved and not same(readOurs(newPath()), data) then
    saved, problem = nil, "the file is not whole"
  end
  setUnsaved(not saved)
  if saved then
    saved, problem = replace()
  end
  if saved then
    settings.reported = nil
  else
    report(problem)
  end
end

local save

local function secondOver()
  settings.timer = nil
  if settings.waiting then
    save()
  end
end

-- At most one write a second: the first at once, what follows within the second when it ends.
function save()
  if settings.timer then
    settings.waiting = true
    return
  end
  settings.waiting = nil
  write()
  settings.timer = tempTimer(1, secondOver)
end

function settings.flush()
  if settings.timer then
    killTimer(settings.timer)
    settings.timer = nil
  end
  if settings.waiting or settings.unsaved then
    settings.waiting = nil
    write()
  end
end

function settings.stop()
  settings.flush()
  if settings.again then
    killTimer(settings.again)
    settings.again = nil
  end
end

local function keepAside(suffix)
  local from, problem = io.open(settings.path(), "rb")
  local to, done
  if from then
    to, problem = io.open(settings.path() .. suffix, "wb")
    if to then
      done, problem = to:write(from:read("*a"))
      local closed, closeProblem = to:close()
      if done and not closed then
        done, problem = nil, closeProblem
      end
    end
    from:close()
  end
  if not done then
    report(problem)
  end
  return done
end

local function importFrom134()
  local path = getMudletHomeDir() .. "/Content_Preferences.lua"
  local data = read(path)
  settings.read134 = data ~= nil
  local chat = data and data["GUI.ChatAllConsole"]
  if type(chat) ~= "table" then
    return
  end
  local found = false
  local points = tonumber(chat.fontSize)
  local textSize = clean.textSize({ chat = points and StickMUD.theme.pixels(points) })
  if textSize.chat then
    settings.values.textSize, found = textSize, true
  end
  if type(chat.timestamp) == "boolean" then
    settings.values.chat.times, found = chat.timestamp, true
  end
  if found then
    save()
  end
end

-- The newest whole file, which gets the file's name back if a save was cut short.
local function findOurs()
  local path, new, old = settings.path(), newPath(), oldPath()
  local data = readOurs(new)
  if data then
    local done, problem = replace()
    if not done then
      report(problem)
    end
    return data
  end
  os.remove(new)
  data = readOurs(path)
  if data then
    os.remove(old)
    return data
  end
  if io.exists(path) then
    local kept = keepAside(".bad")
    echo("main", "\nThe file with your choices for the StickMUD GUI was damaged, so some or all of them are gone."
      .. (kept and " The damaged file is kept here: " .. path .. ".bad" or "") .. "\n")
  end
  data = readOurs(old)
  if data then
    os.remove(path)
    os.rename(old, path)
  end
  return data
end

-- The file with the newest choices, if it is there but the computer does not let us read it. A damaged one can be read.
local function unreadable()
  for _, path in ipairs({ newPath(), settings.path(), oldPath() }) do
    local file = io.open(path, "rb")
    local text = file and file:read("*a")
    if file then
      file:close()
    end
    if not text and io.exists(path) then
      return path
    elseif readOurs(path) then
      return
    end
  end
end

-- While settings.locked is set nothing is saved. So nothing of the player's may be changed that a later start knows
-- only from the settings, such as the wrap and the background of the game's window. The same goes for settings.unsaved.
function settings.load()
  -- A second start loads again, and a waiting change must reach the file before it is read.
  settings.flush()
  -- What could not be written is newer than the file.
  if settings.unsaved then
    return
  end
  settings.values = copy(defaults)
  settings.locked = unreadable()
  if settings.locked then
    if not settings.told then
      settings.told = true
      echo("main", "\nThe StickMUD GUI could not read your saved choices, so it uses the standard ones for now. "
        .. "Changes you make now are not saved. Your saved choices are still in this file: " .. settings.locked
        .. ". Restart Mudlet to try again.\n")
    end
    return
  end
  local data = findOurs()
  if not data then
    importFrom134()
  elseif data.version ~= version then
    keepAside(".v" .. data.version)
    -- Not choices, and nothing else knows them.
    settings.values.own, settings.values.gameColors = clean.own(data.own), clean.gameColors(data.gameColors)
  else
    for _, key in ipairs(keys) do
      local value = clean[key](data[key], settings.values)
      if value == nil then
        value = clean[key](defaults[key], settings.values)
      end
      settings.values[key] = value
    end
  end
end

local function known(key, caller)
  if not clean[key] then
    error("StickMUD.settings." .. caller .. ": unknown key '" .. tostring(key) .. "'", 3)
  end
end

function settings.get(key)
  known(key, "get")
  return copy(settings.values[key])
end

function settings.set(key, value)
  known(key, "set")
  local cleaned, all = clean[key](value, settings.values)
  if not all then
    error("StickMUD.settings.set: impossible value for '" .. key .. "': " .. tostring(value), 2)
  end
  if same(cleaned, settings.values[key]) then
    return
  end
  settings.values[key] = cleaned
  local changed = { key }
  if key == "slots" then
    local front = clean.front(settings.values.front, settings.values)
    if not same(front, settings.values.front) then
      settings.values.front = front
      changed[2] = "front"
    end
  end
  save()
  for _, name in ipairs(changed) do
    bus.emit("settings", name)
  end
end

function settings.reset()
  local before = settings.values
  settings.values = copy(defaults)
  -- Not choices, and nothing else knows them.
  settings.values.own, settings.values.gameColors = before.own, before.gameColors
  local changed = {}
  for _, key in ipairs(keys) do
    if not same(before[key], settings.values[key]) then
      changed[#changed + 1] = key
    end
  end
  if #changed > 0 then
    save()
  end
  for _, key in ipairs(changed) do
    bus.emit("settings", key)
  end
end
