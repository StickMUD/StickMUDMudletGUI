-- The one file that reads gmcp. What it hands out is replaced, never changed, so a panel may keep it.
StickMUD.state = StickMUD.state or { handlers = {} }

local state = StickMUD.state
local bus = StickMUD.bus

local modules = {
  "Core 1", "Char 1", "Char.Items 1", "Char.Abilities 1", "Char.Cooldowns 1", "Char.Resistances 1",
  "Char.Defenses 1", "Char.Afflictions 1", "Char.Buffs 1", "Char.Help 1", "Char.Guild.Help 1", "Char.Training 1",
  "Char.Session 1", "Char.Events 1", "Room 1", "Comm.Channel 1", "Group 1", "Game 1", "Game.Players 1",
  "Game.Events 1",
}

local topics = { "connected", "vitals", "enemy", "status", "stats", "room", "people", "items" }

local vitalNumbers = { "hp", "maxhp", "sp", "maxsp", "fp", "maxfp", "nl" }

local enemyPercent = {
  ["mortally wounded"] = 0, ["nearly dead"] = 4, ["in very bad shape"] = 10, ["in bad shape"] = 20,
  ["not in good shape"] = 50, ["slightly hurt"] = 95, ["in good shape"] = 100,
}

local conditions = {
  { "dead", "Dead" }, { "poisoned", "Poisoned" }, { "confused", "Confused" }, { "hallucinating", "Hallucinating" },
  { "frog", "Frog" }, { "drunk", "Drunk" }, { "hunger", "Hungry" }, { "thirst", "Thirsty" },
  { "draincon", "Con drained" }, { "drainint", "Int drained" }, { "draindex", "Dex drained" },
  { "drainstr", "Str drained" }, { "disguise", "Disguised" }, { "invis", "Invisible" }, { "sit", "Sitting" },
  { "rest", "Resting" }, { "brave", "Brave" },
}

local slots = {
  "amulet", "armour", "belt", "boots", "bracers", "cloak", "girdle", "gloves", "helmet", "leggings", "mask",
  "necklace", "ring", "ring2", "shield", "shoulders",
}
local worn = { Yes = true, No = true, Damaged = true }

local exitOrder = {}
for i, names in ipairs({
  { "n", "north" }, { "ne", "northeast" }, { "e", "east" }, { "se", "southeast" }, { "s", "south" },
  { "sw", "southwest" }, { "w", "west" }, { "nw", "northwest" }, { "up" }, { "down" }, { "in" }, { "out" },
}) do
  for _, name in ipairs(names) do
    exitOrder[name] = i
  end
end

local kinds = {
  m = "monster", d = "corpse", w = "worn", W = "wearable", l = "wielded", c = "container", t = "takeable",
}

-- ---- What the game sends is of no certain type: Mudlet's yajl.null even counts as true -------------------------

local function list(v)
  return type(v) == "table" and v or {}
end

local function yes(v)
  return v == "Yes" or v == "true" or v == 1
end

local function text(v)
  return type(v) == "string" and v ~= "" and v or nil
end

local function number(v)
  if type(v) == "string" or type(v) == "number" then
    return tonumber(v)
  end
end

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end
  for key, value in pairs(a) do
    if not same(value, b[key]) then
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

local function copy(what)
  local made = {}
  for key, value in pairs(what) do
    made[key] = value
  end
  return made
end

-- The key is also the topic.
local function publish(key, value)
  if not same(state[key], value) then
    state[key] = value
    bus.emit(key)
  end
end

local function empty()
  return {
    vitals = {},
    status = { conditions = {}, equipment = {} },
    stats = { con = {}, int = {}, dex = {}, str = {} },
    room = { details = {}, exits = {} },
    people = {},
    items = { inv = {}, room = {}, inside = {} },
  }
end

function state.clear()
  for key, value in pairs(empty()) do
    state[key] = value
  end
  for _, topic in ipairs(topics) do
    bus.emit(topic)
  end
end

-- One at a time, because a package update may bring keys the running state lacks.
state.connected = state.connected or false
for key, value in pairs(empty()) do
  state[key] = state[key] or value
end

-- ---- The character --------------------------------------------------------------------------------------------

local on = {}

on["Char.Name"] = function(body)
  body = list(body)
  local status = copy(state.status)
  status.name = text(body.name)
  status.fullname = text(body.fullname)
  publish("status", status)
end

on["Char.Vitals"] = function(body)
  body = list(body)
  local old, vitals = state.vitals, {}
  local changed = false
  for _, key in ipairs(vitalNumbers) do
    vitals[key] = number(body[key])
    changed = changed or vitals[key] ~= old[key]
  end
  local name = text(body.enemy)
  if name and name ~= "None" then
    local phrase = text(body.enemyhealth)
    if phrase == "0" then
      phrase = nil
    end
    vitals.enemy = { name = name, phrase = phrase, percent = phrase and enemyPercent[phrase] }
  end
  state.vitals = vitals
  if changed then
    bus.emit("vitals")
  end
  if not same(old.enemy, vitals.enemy) then
    bus.emit("enemy")
  end
end

local function incentive(body)
  if not yes(body.incentive_eligible) then
    return nil
  end
  local function step(name)
    return {
      progress = number(body["incentive_" .. name .. "_progress"]),
      complete = yes(body["incentive_" .. name .. "_complete"]),
    }
  end
  return {
    active = yes(body.incentive_active),
    remaining = number(body.incentive_time_remaining),
    base = step("base"),
    milestones = { step("m1"), step("m2"), step("m3") },
    next = number(body.incentive_next_milestone),
    complete = yes(body.incentive_all_complete),
  }
end

on["Char.Status"] = function(body)
  body = list(body)
  local status = {
    -- Char.Name may have named the character before the first status.
    name = text(body.name) or state.status.name,
    fullname = text(body.fullname) or state.status.fullname,
    level = number(body.level),
    guild = body.class ~= "Adventurer" and text(body.class) or nil,
    race = text(body.race),
    gender = text(body.gender),
    title = text(body.title),
    align = text(body.align),
    xp = number(body.xp),
    nl = number(body.nl),
    qp = number(body.qp),
    gold = number(body.gold),
    bank = number(body.bank),
    rooms = number(body.session_rooms),
    login = text(body.session_login),
    conditions = {},
    equipment = {},
    incentive = incentive(body),
  }
  for _, condition in ipairs(conditions) do
    if yes(body[condition[1]]) then
      status.conditions[#status.conditions + 1] = { id = condition[1], word = condition[2] }
    end
  end
  for _, slot in ipairs(slots) do
    if worn[body[slot]] then
      status.equipment[slot] = body[slot]
    end
  end
  publish("status", status)
end

local function stats(body, side, prefix)
  body = list(body)
  local made = {}
  for stat, value in pairs(state.stats) do
    made[stat] = copy(value)
    made[stat][side] = number(body[prefix .. stat])
  end
  publish("stats", made)
end

on["Char.Stats"] = function(body)
  stats(body, "now", "")
end

on["Char.MaxStats"] = function(body)
  stats(body, "max", "max")
end

-- ---- The room -------------------------------------------------------------------------------------------------

local function byCompass(a, b)
  local first, second = exitOrder[a.dir] or math.huge, exitOrder[b.dir] or math.huge
  if first ~= second then
    return first < second
  end
  return a.dir < b.dir
end

on["Room.Info"] = function(body)
  body = list(body)
  local room = {
    num = number(body.num),
    name = text(body.name),
    area = text(body.area),
    realm = StickMUD.realms.of(body.area),
    details = {},
    exits = {},
  }
  for _, detail in ipairs(list(body.details)) do
    room.details[#room.details + 1] = text(detail)
  end
  for dir, num in pairs(list(body.exits)) do
    if type(dir) == "string" then
      room.exits[#room.exits + 1] = { dir = dir, num = number(num) }
    end
  end
  table.sort(room.exits, byCompass)
  publish("room", room)
end

local function person(body)
  body = list(body)
  local name = text(body.name)
  if name then
    local fullname = text(body.fullname) or name
    return { name = name, fullname = fullname:match("^%s*(.-)%s*$") }
  end
end

local function position(rows, key, value)
  for i, row in ipairs(rows) do
    if row[key] == value then
      return i
    end
  end
end

on["Room.Players"] = function(body)
  local people = {}
  for _, entry in ipairs(list(body)) do
    people[#people + 1] = person(entry)
  end
  publish("people", people)
end

on["Room.AddPlayer"] = function(body)
  local added = person(body)
  if added then
    local people = copy(state.people)
    people[position(people, "name", added.name) or #people + 1] = added
    publish("people", people)
  end
end

on["Room.RemovePlayer"] = function(body)
  local at = position(state.people, "name", body)
  if at then
    local people = copy(state.people)
    table.remove(people, at)
    publish("people", people)
  end
end

-- ---- Items ----------------------------------------------------------------------------------------------------

local function item(body)
  body = list(body)
  local id = text(body.id)
  if id then
    return { id = id, name = text(body.name) or "something", kind = kinds[body.attrib] or "plain" }
  end
end

-- "container" stands for one that just arrived, and does not say which.
local function place(location)
  location = text(location)
  return location ~= "container" and location or nil
end

local function itemsAt(location)
  if location == "inv" or location == "room" then
    return state.items[location]
  end
  return state.items.inside[location]
end

local function publishItems(location, rows, gone)
  local items = copy(state.items)
  items.inside = copy(items.inside)
  if location == "inv" or location == "room" then
    items[location] = rows
  elseif location then
    items.inside[location] = rows
  end
  if gone then
    items.inside[gone] = nil
  end
  publish("items", items)
end

on["Char.Items.List"] = function(body)
  body = list(body)
  local location = place(body.location)
  if location then
    local rows = {}
    for _, entry in ipairs(list(body.items)) do
      rows[#rows + 1] = item(entry)
    end
    publishItems(location, rows)
  end
end

-- A container whose contents were never listed stays unknown: one added item is not its contents.
local function put(body)
  body = list(body)
  local location, added = place(body.location), item(body.item)
  local rows = location and itemsAt(location)
  if rows and added then
    rows = copy(rows)
    rows[position(rows, "id", added.id) or #rows + 1] = added
    publishItems(location, rows)
  end
end

on["Char.Items.Add"] = put
on["Char.Items.Update"] = put

on["Char.Items.Remove"] = function(body)
  body = list(body)
  local location, removed = place(body.location), item(body.item)
  if not removed then
    return
  end
  local rows = location and itemsAt(location)
  if rows then
    rows = copy(rows)
    local at = position(rows, "id", removed.id)
    if at then
      table.remove(rows, at)
    end
  end
  publishItems(rows and location, rows, removed.id)
end

function state.openContainer(id)
  if text(id) then
    sendGMCP("Char.Items.Contents " .. id)
  end
end

-- ---- The connection -------------------------------------------------------------------------------------------

local function lost()
  state.connected = false
  state.clear()
end

on["Core.Goodbye"] = lost

-- Mudlet sends its own list on every connection, so this is added to it each time.
local function declare()
  sendGMCP("Core.Supports.Add " .. yajl.to_string(modules))
end

local function read(message)
  local at = gmcp
  for part in message:gmatch("[^%.]+") do
    if type(at) ~= "table" then
      return nil
    end
    at = at[part]
  end
  return at
end

local function listen(event, fn)
  state.handlers[#state.handlers + 1] = registerAnonymousEventHandler(event, fn)
end

function state.stop()
  for _, id in ipairs(state.handlers) do
    killAnonymousEventHandler(id)
  end
  state.handlers = {}
end

function state.start()
  state.stop()
  for message, handle in pairs(on) do
    listen("gmcp." .. message, function() handle(read(message)) end)
  end
  listen("sysProtocolEnabled", function(_, protocol)
    if protocol == "GMCP" then
      declare()
    end
  end)
  listen("sysConnectionEvent", function() publish("connected", true) end)
  listen("sysDisconnectionEvent", lost)

  -- An install or update in mid-session sees no connection event. The game answers a declaration by sending
  -- the current data again.
  local _, _, connected = getConnectionInfo()
  if connected then
    publish("connected", true)
    declare()
  else
    lost()
  end
end
