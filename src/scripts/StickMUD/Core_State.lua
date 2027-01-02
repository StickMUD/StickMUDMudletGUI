-- The one file that reads gmcp. What it hands out is replaced, never changed, so a panel may keep it. Only the lists of
-- the chat grow in place.
StickMUD.state = StickMUD.state or { handlers = {} }

local state = StickMUD.state
local bus = StickMUD.bus

local modules = {
  "Core 1", "Char 1", "Char.Items 1", "Char.Abilities 1", "Char.Cooldowns 1", "Char.Resistances 1",
  "Char.Defenses 1", "Char.Afflictions 1", "Char.Buffs 1", "Char.Guild 1", "Char.Help 1", "Char.Guild.Help 1",
  "Char.Training 1", "Char.Session 1", "Char.Events 1", "Room 1", "Comm.Channel 1", "Group 1", "Game 1",
  "Game.Players 1", "Game.Events 1", "Char.Look 1", "Char.Display 1",
}

-- "moment", "player" and "guildPage" report that something happened, so clear() leaves them out.
local topics = {
  "connected", "vitals", "enemy", "status", "stats", "room", "people", "items", "effects", "resists", "channels",
  "players", "party", "events", "training", "gains", "help", "flair", "guild",
  "display",
}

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

-- What each part of a player's flair can be, its default first, in the order in which "Your flair" shows it.
local looks = {
  card = { "gold", "fire", "water", "earth", "wind", "spirit" },
  name = { "plain", "gold", "fire", "water", "earth", "spirit" },
  banner = { "none", "fire", "water", "earth", "wind", "spirit" },
  frame = { "none", "line", "laurel", "thorns", "flames", "stars" },
  scene = { "none", "fire", "water", "earth", "wind", "spirit" },
  movement = { "off", "on" },
  edge = { "none" }, crest = { "none" }, sweep = { "none" },
}
for _, theme in ipairs({ "wildfire", "riptide", "wildwood", "gale", "starfall", "winter", "warlord", "bones",
  "clockwork", "harlequin" }) do
  for _, part in ipairs({ "name", "edge", "crest", "sweep" }) do
    table.insert(looks[part], theme)
  end
end
state.looks = looks
local canBe = {}
for part, values in pairs(looks) do
  canBe[part] = {}
  for _, value in ipairs(values) do
    canBe[part][value] = true
  end
end
local highestTier, longestWords, longestTag, longestSentence = 9, 32, 5, 200
-- God-like in a game with six tiers. A seven or eight shows that the game has nine by now.
local lastOfSix = 6
-- The lowest tier with a heart, and the lowest with a gold line.
local oldMarks = { heart = 1, line = 6 }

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

-- Lua's own lower, upper and %s go by the computer's language, and there they break letters of more than one byte.
function state.lower(name)
  return (name:gsub("[A-Z]", function(letter) return string.char(letter:byte() + 32) end))
end

function state.capital(name)
  return name and name:gsub("^[a-z]", function(letter) return string.char(letter:byte() - 32) end)
end

local lower, capital = state.lower, state.capital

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

local function publish(key, value, topic)
  if not same(state[key], value) then
    state[key] = value
    bus.emit(topic or key)
  end
end

-- "None" is an answer too: the first one about a subject is news, also when it changes nothing.
local function tell(key, value)
  if state.told[key] then
    publish(key, value)
  else
    state.told[key], state[key] = true, value
    bus.emit(key)
  end
end

local function endsIn(seconds)
  seconds = number(seconds)
  if seconds and seconds >= 0 then
    return StickMUD.timers.now() + seconds
  end
end

local function empty()
  return {
    -- The subjects that the game has said something about: effects, players, events, training and gains.
    told = {},
    vitals = {},
    status = { conditions = {}, equipment = {} },
    stats = { con = {}, int = {}, dex = {}, str = {} },
    room = { details = {}, exits = {} },
    people = {},
    -- items.inv is nil until its first list: what is added before that is not all that is carried.
    items = { room = {}, inside = {} },
    missing = { inv = true, room = true },
    entered = false,
    effects = {},
    -- The names of the abilities whose effect or cooldown the game told of since the sign-in, in their order.
    abilitiesSeen = {},
    -- Those among them that the player used, by name: only the user of an ability is told of its cooldown.
    abilitiesUsed = {},
    held = { affliction = {}, ability = {}, defense = {}, buff = {}, cooldown = {} },
    resists = {},
    channels = {},
    members = {},
    players = {},
    details = {},
    -- Whom the game has named as signed in since the sign-in, by name.
    met = {},
    asked = {},
    pending = {},
    statusSeen = false,
    events = { active = {}, upcoming = {}, targets = {}, session = {} },
    -- By how many seconds the game's clock is ahead of this computer's: at the least, at the most, and exact if known.
    clock = {},
    training = {},
    gains = {},
    help = {},
    guildHelp = {},
  }
end

local function noChat()
  return { all = {}, guild = {}, clan = {}, tells = {}, ["local"] = {}, party = {} }
end

local function forgetResistRequest()
  StickMUD.timers.stop("resists")
  state.resistsClose, state.resistsAgain = nil, nil
end

local function forgetRequests()
  forgetResistRequest()
  StickMUD.timers.stop("items")
end

-- The looks of players come from the supporter service no more. Returns whether they did, and then state.flair is gone,
-- of which the caller has to tell.
local function leaveLooks()
  local on = StickMUD.looks.active()
  state.look = nil
  StickMUD.looks.leave()
  return on
end

-- The player's colors and gags: what each of them is now, all that can be set, and whether the game was asked for that.
-- The lines of the chat stay, so each takes along the colors it has now.
local function forgetDisplay()
  for _, lines in pairs(state.chat) do
    for _, line in ipairs(lines) do
      line.colors = line.setting and StickMUD.display.tagColors(line.setting) or line.colors
    end
  end
  state.display, state.displayCatalog, state.displayAsked, state.displayLast = nil, nil, nil, nil
end

function state.clear()
  leaveLooks()
  for key, value in pairs(empty()) do
    state[key] = value
  end
  state.party, state.flair, state.guild, state.unlistedSince, state.signedIn = nil, nil, nil, nil, nil
  forgetDisplay()
  StickMUD.timers.stop("state")
  forgetRequests()
  for _, topic in ipairs(topics) do
    bus.emit(topic)
  end
end

-- Running this script again must not lose what the game has sent.
state.connected = state.connected or false
for key, value in pairs(empty()) do
  state[key] = state[key] or value
end
-- Chat outlasts clear(): it is its owner's until the game names another character.
state.chat = state.chat or noChat()
-- What this connection has shown of the game. Its lines share it, as a later one can tell how those before it are
-- answered.
state.game = state.game or {}

local function belongsTo(name)
  if not name then
    return
  end
  name = lower(name)
  if state.status.name and lower(state.status.name) ~= name then
    if leaveLooks() then
      bus.emit("flair")
    end
    publish("flair", nil)
    publish("guild", nil)
    forgetDisplay()
    bus.emit("display")
  end
  if state.chatOwner and state.chatOwner ~= name then
    state.chat = noChat()
    bus.emit("chat")
  end
  state.chatOwner = name
end

-- ---- The character --------------------------------------------------------------------------------------------

local on = {}

on["Char.Name"] = function(body)
  body = list(body)
  local status = copy(state.status)
  status.name = text(body.name)
  status.fullname = text(body.fullname)
  belongsTo(status.name)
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
  local remaining = number(body.incentive_time_remaining)
  return {
    active = yes(body.incentive_active),
    remaining = remaining,
    ends = remaining and remaining > 0 and endsIn(remaining) or nil,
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
  belongsTo(text(body.name))
  -- The game names the sign-in by its own clock, without a zone. The first status after a connection comes with it.
  if state.signingIn and status.login then
    state.signedIn, state.signingIn = StickMUD.timers.now(), nil
  end
  local newGuild = state.statusSeen and status.guild ~= state.status.guild
  state.statusSeen = true
  publish("status", status)
  -- The game sends these two only at login, on declaration or on request, and the guild's help on joining it as well.
  if newGuild then
    publish("guildHelp", {}, "help")
    sendGMCP("Comm.Channel.List")
    sendGMCP("Char.Guild.Help.List")
  end
end

-- What a guild gives its members beside the level, such as a mage's focus. Another guild may get one with any name, so
-- all that is drawn comes with it. Only one with a scale has a share, from 0 to 1.
local function power(body)
  body = list(body)
  local made = { name = text(body.name), value = text(body.value), note = text(body.note),
    step = number(body.step), steps = number(body.steps), percent = number(body.percent) }
  if not (made.name and made.value) then
    return nil
  end
  if made.step and made.steps and made.steps > 0 then
    made.share = math.max(math.min((made.step + (made.percent or 0) / 100) / made.steps, 1), 0)
  end
  return made
end

-- A character without a guild is told of an empty one.
on["Char.Guild.Info"] = function(body)
  body = list(body)
  local name = text(body.guild)
  local guild = name and {
    name = name,
    level = number(body.level),
    percent = number(body.percent),
    rank = text(body.rank),
    post = text(body.post),
    powers = {},
  }
  for _, one in ipairs(guild and list(body.powers) or {}) do
    guild.powers[#guild.powers + 1] = power(one)
  end
  publish("guild", guild)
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

-- While a character cannot see, the game sends no message about items, and later not what it left out. state.missing
-- names the lists it may owe us. They are asked for as soon as something shows that the character sees again.
local function askMissing()
  StickMUD.timers.stop("items")
  for _, location in ipairs({ "inv", "room" }) do
    if state.missing[location] then
      sendGMCP(location == "inv" and "Char.Items.Inv" or "Char.Items.Room")
    end
  end
end

-- On the next tick, so that several reasons share one request, and a list that comes by itself needs none.
local function askSoon()
  if state.missing.inv or state.missing.room then
    StickMUD.timers.every("items", askMissing)
  end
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
  -- Whoever sees in here gets a list next. That asks for the rest, if there is any.
  StickMUD.timers.stop("items")
  state.entered = true
  if state.room.name and not same(state.room, room) then
    -- No list came for the room just left, so what was picked up there was not told either.
    state.missing.inv = state.missing.inv or state.missing.room
    state.missing.room = true
    state.unlistedSince = StickMUD.timers.now()
    local items = copy(state.items)
    items.room = {}
    publish("items", items)
  end
  publish("room", room)
end

local function person(body)
  body = list(body)
  local name = text(body.name)
  if name then
    local fullname = text(body.fullname) or name
    return { name = name, fullname = fullname:match("^ *(.-) *$") }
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
  -- The first list belongs to entering. Another one comes when light or sight changes, or somebody hides or shows.
  if not state.entered then
    state.missing.inv, state.missing.room = true, true
    askSoon()
  end
  state.entered = false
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

-- Any message about items shows that the character sees. The room's own list comes with entering it; one that comes
-- later ends the dark, in which the inventory may have changed.
local function sees(listed)
  if listed == "inv" then
    state.missing.inv, state.unlistedSince = false, nil
  elseif listed == "room" then
    if state.missing.room and state.unlistedSince and StickMUD.timers.now() - state.unlistedSince >= 1 then
      state.missing.inv = true
    end
    state.missing.room = false
  elseif state.missing.room then
    state.missing.inv = true
  end
  askSoon()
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
  sees(location)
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
  sees()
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
  sees()
end

function state.openContainer(id)
  if text(id) then
    sendGMCP("Char.Items.Contents " .. id)
  end
end

-- The same monitor may arrive as an affliction, an ability and a defense, under one id.
local precedence = { "affliction", "ability", "defense", "buff", "cooldown" }
local shown = { "affliction", "buff", "defense", "ability", "cooldown" }

local countDown

local function showEffects()
  local seen, kept, effects = {}, {}, {}
  for _, kind in ipairs(precedence) do
    kept[kind] = {}
    for _, entry in ipairs(state.held[kind]) do
      if not seen[entry.id] then
        seen[entry.id] = true
        table.insert(kept[kind], entry)
      end
    end
  end
  for _, kind in ipairs(shown) do
    for _, entry in ipairs(kept[kind]) do
      effects[#effects + 1] = entry
    end
  end
  countDown()
  tell("effects", effects)
end

-- Only cooldowns end here. The game removes the rest itself, and may move an end without saying so.
local function expire()
  local now, rows, gone = StickMUD.timers.now(), state.held.cooldown, false
  for i = #rows, 1, -1 do
    if rows[i].ends <= now then
      table.remove(rows, i)
      gone = true
    end
  end
  if gone then
    showEffects()
  end
end

function countDown()
  if state.held.cooldown[1] then
    StickMUD.timers.every("state", expire)
  else
    StickMUD.timers.stop("state")
  end
end

local function effect(kind, id, body, seconds)
  return {
    id = id,
    name = text(body.name) or "something",
    kind = kind,
    desc = text(body.desc),
    cure = text(body.cure),
    ends = endsIn(seconds),
    warn = false,
  }
end

local function hold(kind, entry)
  local rows = state.held[kind]
  rows[position(rows, "id", entry.id) or #rows + 1] = entry
  showEffects()
end

local function seen(name)
  if text(name) and not table.contains(state.abilitiesSeen, name) then
    local names = copy(state.abilitiesSeen)
    names[#names + 1] = name
    state.abilitiesSeen = names
  end
end

local function drop(kind, id)
  local at = position(state.held[kind], "id", id)
  if at then
    table.remove(state.held[kind], at)
    showEffects()
  end
end

local function clears(body)
  return type(body) == "table" and next(body) == nil
end

on["Char.Abilities.Add"] = function(body)
  if clears(body) then
    state.held.ability = {}
    showEffects()
    return
  end
  body = list(body)
  local monitor = list(body.monitor)
  local id = text(monitor.id)
  if id then
    seen(body.name)
    hold("ability", effect("ability", id, body, monitor.expires))
  end
end

on["Char.Abilities.Remove"] = function(body)
  drop("ability", text(list(list(body).monitor).id))
end

on["Char.Abilities.Update"] = function(body)
  local monitor = list(list(body).monitor)
  local at = position(state.held.ability, "id", text(monitor.id))
  if at and number(monitor.warn) == 1 then
    local entry = copy(state.held.ability[at])
    entry.warn = true
    hold("ability", entry)
  end
end

-- The game says nothing when a cooldown ends.
on["Char.Cooldowns.Add"] = function(body)
  if clears(body) then
    state.held.cooldown = {}
    showEffects()
    return
  end
  body = list(body)
  local cooldown = list(body.cooldown)
  local id, remaining = text(cooldown.id), number(cooldown.remaining)
  if id and remaining and remaining > 0 then
    seen(body.name)
    if text(body.name) then
      state.abilitiesUsed[body.name] = true
    end
    hold("cooldown", effect("cooldown", id, body, remaining))
  end
end

-- Defenses, afflictions and buffs share their shapes; a defense has no time.
for kind, message in pairs({ defense = "Char.Defenses", affliction = "Char.Afflictions", buff = "Char.Buffs" }) do
  local function read(body)
    body = list(body)
    local id = text(body.id)
    if id then
      return effect(kind, id, body, body.time)
    end
  end
  on[message .. ".List"] = function(body)
    local rows = {}
    for _, row in ipairs(list(body)) do
      rows[#rows + 1] = read(row)
    end
    state.held[kind] = rows
    showEffects()
  end
  on[message .. ".Add"] = function(body)
    local entry = read(body)
    if entry then
      hold(kind, entry)
    end
  end
  on[message .. ".Remove"] = function(body)
    drop(kind, text(list(body).id))
  end
end

local function resist(body)
  body = list(body)
  local name = text(body.name)
  name = name and name:gsub("^resist_", "")
  if name and name ~= "" then
    return { name = capital(name), desc = text(body.desc) }
  end
end

on["Char.Resistances.List"] = function(body)
  local resists = {}
  for _, row in ipairs(list(body)) do
    resists[#resists + 1] = resist(row)
  end
  publish("resists", resists)
end

local function putResist(body)
  local added = resist(body)
  if added then
    local resists = copy(state.resists)
    resists[position(resists, "name", added.name) or #resists + 1] = added
    publish("resists", resists)
  end
end

on["Char.Resistances.Add"] = putResist
on["Char.Resistances.Update"] = putResist

local resistWindow = 2

local function closeResistWindow()
  if StickMUD.timers.now() >= state.resistsClose then
    local again = state.resistsAgain
    forgetResistRequest()
    if again then
      sendGMCP("Char.Resistances.List")
    end
  end
end

-- Several sources can end at once, so those inside the window share one more request.
local function askResists()
  if state.resistsClose then
    state.resistsAgain = true
  else
    sendGMCP("Char.Resistances.List")
    state.resistsClose = StickMUD.timers.now() + resistWindow
    StickMUD.timers.every("resists", closeResistWindow)
  end
end

-- One source ended, and the game sends no list when nothing is left: drop it, then ask.
on["Char.Resistances.Remove"] = function(body)
  local gone = resist({ name = body })
  if gone then
    local resists = copy(state.resists)
    local at = position(resists, "name", gone.name)
    if at then
      table.remove(resists, at)
      publish("resists", resists)
    end
    askResists()
  end
end

local chatLimit = 500
local fixedTabs = { Tell = "tells", Local = "local", Party = "party", Clan = "clan" }

local function strings(v)
  local made = {}
  for _, entry in ipairs(list(v)) do
    made[#made + 1] = text(entry)
  end
  return made
end

local function tabFor(channel, listed)
  if fixedTabs[channel] then
    return fixedTabs[channel]
  elseif channel:sub(1, 1) == "&" then
    return "clan"
  end
  local guild = state.status.guild
  local word = guild == "necromancer" and "necro" or guild
  if listed and word and channel:sub(1, #word) == word then
    return "guild"
  end
end

-- The game leaves clan channels, private ones ("@") and the party out of its list. The clan's and the party get their
-- command here, but not a notice that nobody spoke.
local function commandFor(channel, listed, who)
  if listed then
    return state.channels[listed].command
  elseif channel == "Party" then
    return who and "party say"
  elseif channel:find("^&[A-Za-z0-9_-]+$") and who and who:find("^[A-Za-z]+$") then
    return channel
  end
end

-- What the game says is the channel's in a line: the text before the talker's name and the text after it. nil when it
-- says nothing, or something that is not in the line.
local function tagIn(sent, words)
  local before, after, more = unpack(list(sent), 1, 3)
  if type(before) == "string" and type(after) == "string" and more == nil
    and words:sub(1, #before) == before and words:find(after, #before + 1, true) then
    return { before = before, after = after }
  end
end

-- A game that sends no tag names the talker of a party line only in the text.
local function talkerIn(channel, talker, words, tag)
  if channel == "Party" and not tag then
    talker = words:match("^%[Party[%]:] ([A-Za-z]+)")
  end
  return talker ~= "Notice" and capital(talker) or nil
end

-- Lines are added in place, as copying 500 of them for each new one would be too slow.
local function addLine(tab, line)
  local lines = state.chat[tab]
  lines[#lines + 1] = line
  if #lines > chatLimit then
    table.remove(lines, 1)
  end
  bus.emit("chat", tab, line)
end

on["Comm.Channel.List"] = function(body)
  local channels = {}
  for _, row in ipairs(list(body)) do
    row = list(row)
    local name = text(row.name)
    if name then
      channels[#channels + 1] = { name = name, caption = text(row.caption) or name, command = text(row.command) }
    end
  end
  publish("channels", channels)
end

on["Comm.Channel.Players"] = function(body)
  local members = {}
  for _, row in ipairs(list(body)) do
    row = list(row)
    local name = text(row.name)
    if name then
      for _, channel in ipairs(strings(row.channels)) do
        members[channel] = members[channel] or {}
        table.insert(members[channel], name)
      end
    end
  end
  for _, names in pairs(members) do
    table.sort(names)
  end
  publish("members", members, "channels")
end

on["Comm.Channel.Text"] = function(body)
  body = list(body)
  local channel, words = text(body.channel), text(body.text)
  if not (channel and words) then
    return
  end
  local at = position(state.channels, "name", channel)
  local tag = tagIn(body.tag, words)
  local who = talkerIn(channel, text(body.talker), words, tag)
  -- It goes into a command, so nothing else may be in it.
  local id = (text(body.reply_id) or ""):match("^[A-Za-z0-9]+$")
  if id and not state.game.givesIds then
    state.game.givesIds, state.idGames = true, (state.idGames or 0) + 1
  end
  local setting = tag and text(body.setting)
  if setting then
    state.game.givesSettings = true
  end
  local line = {
    time = StickMUD.timers.now(),
    channel = channel,
    who = who,
    text = words,
    tag = tag,
    -- Which of the game's color settings its tag has.
    setting = setting,
    command = commandFor(channel, at, who),
    replyId = id,
    game = state.game,
    tab = tabFor(channel, at),
  }
  addLine("all", line)
  if line.tab then
    addLine(line.tab, line)
  end
end

on["Game.Info"] = function(body)
  local event = text(list(body).event)
  if event then
    bus.emit("moment", event)
  end
end

local askAgainAfter, giveUpAfter = 10, 60

local function flag(v)
  return (number(v) or 0) > 0
end

-- One line of plain text. The markup in it is escaped where it is drawn.
local function oneLine(v, longest)
  v = text(v)
  if not v then
    return nil
  end
  v = v:gsub("\27%[[%d;]*m", ""):gsub("\194[\128-\159]", "\n"):gsub("\226\128[\168\169]", "\n")
  v = v:gsub("[%z\1-\31\127]+", " "):match("^ *(.-) *$")
  -- In bytes it is at least as long as in letters.
  if #v <= longest then
    return text(v)
  end
  -- A letter has four bytes at most. Bytes that belong to none are left out.
  local letters = {}
  for letter in v:gmatch("[^\128-\191][\128-\191]?[\128-\191]?[\128-\191]?") do
    letters[#letters + 1] = letter
    if #letters == longest then
      break
    end
  end
  return text((table.concat(letters):gsub(" +$", "")))
end

-- Words as others would get to see them.
function state.wordsOf(typed)
  return oneLine(typed, longestWords)
end
state.longestWords = longestWords

-- A sentence for the player, from the game or the service.
function state.sentenceOf(sent)
  return oneLine(sent, longestSentence)
end

-- The tier a part of flair needs, or nil when there is none like it here.
local function tier(v)
  v = number(v)
  return v and v >= 0 and v <= highestTier and v % 1 == 0 and v or nil
end

-- The tier somebody has. One of a newer game, above those known here, has all of them. Until Char.Flair tells how many
-- the game has it counts as one of nine: a guest gets none, and nobody then has more than the game gives.
local function tierOf(body)
  local v = number(body.tier)
  if not (v and v >= 0 and v % 1 == 0) then
    return 0
  end
  return state.game.sixTiers and v == lastOfSix and highestTier or math.min(v, highestTier)
end

-- Reads the tiers of a list and of answers again that came before the game showed that it has six.
local function recount()
  local function counted(one)
    if one.tier ~= lastOfSix then
      return one
    end
    local made = copy(one)
    made.tier = highestTier
    return made
  end
  local players, changed = {}, {}
  for i, one in ipairs(state.players) do
    players[i] = counted(one)
  end
  for name, answer in pairs(state.details) do
    local now = counted(answer)
    if now.tier ~= answer.tier then
      state.details[name] = now
      changed[#changed + 1] = name
    end
  end
  publish("players", players)
  for _, name in ipairs(changed) do
    bus.emit("player", name)
  end
end

-- The game alone judges what a tier allows. A newer game may send what this package cannot draw.
function state.lookOf(flair)
  flair = list(flair)
  local made = {}
  for part, values in pairs(looks) do
    made[part] = canBe[part][flair[part]] and flair[part] or values[1]
  end
  return made
end

-- Of Char.Look.Info and Char.Flair the last one tells which system the game uses.
on["Char.Flair"] = function(body)
  local on = leaveLooks()
  if type(body) ~= "table" then
    if on then
      bus.emit("flair")
    end
    return
  end
  local sent, needed = list(body.parts), {}
  local before = state.game.sixTiers
  -- The part came with the ninth tier.
  state.game.sixTiers = type(sent.edge) ~= "table"
  if before == nil and state.game.sixTiers then
    recount()
  end
  for part, values in pairs(canBe) do
    local tiers = list(sent[part])
    needed[part] = {}
    for value in pairs(values) do
      needed[part][value] = tier(tiers[value])
    end
  end
  publish("flair", {
    tier = tierOf(body),
    shown = flag(body.shown),
    blocked = flag(body.blocked),
    words = oneLine(body.words, longestWords),
    choices = state.lookOf(body.choices),
    parts = needed,
    marks = oldMarks,
  })
end

-- The name of a character at the supporter service: 32 hex digits. Guests have none.
local function serviceId(v)
  return type(v) == "string" and #v == 32 and v:find("^[0-9a-f]+$") and v or nil
end

-- What a row or an answer has of a player's look. With the service that is what it said last, and no tier.
local function lookIn(body, id)
  if StickMUD.looks.active() then
    local look = StickMUD.looks.of(id)
    return { tier = 0, heart = look.heart, line = look.line, words = look.words, flair = look.flair }
  end
  local tier = tierOf(body)
  return { tier = tier, heart = tier >= oldMarks.heart, line = tier >= oldMarks.line,
    words = oneLine(body.words, longestWords), flair = state.lookOf(body.flair) }
end

local function player(body)
  body = list(body)
  local name = text(body.name)
  if name then
    local id = serviceId(body.id)
    local look = lookIn(body, id)
    return {
      name = name,
      id = id,
      race = text(body.race),
      guild = body.guild ~= "none" and text(body.guild) or nil,
      level = number(body.level),
      gender = text(body.gender),
      staff = flag(body.coder),
      away = flag(body.afk),
      pk = flag(body.opt_in_pk),
      tier = look.tier,
      heart = look.heart,
      line = look.line,
      words = look.words,
      tag = oneLine(body.clan_tag, longestTag),
      flair = look.flair,
    }
  end
end

local function byStanding(a, b)
  if a.staff ~= b.staff then
    return a.staff
  end
  if a.level ~= b.level then
    return (a.level or 0) > (b.level or 0)
  end
  return a.name < b.name
end

-- The answer as it is with the flair of a newer list, or nil when that is the same.
local function withFlairOf(row, answer)
  if row.id ~= answer.id or row.tier ~= answer.tier or row.heart ~= answer.heart or row.line ~= answer.line
    or row.words ~= answer.words or row.tag ~= answer.tag or not same(row.flair, answer.flair) then
    local made = copy(answer)
    made.id, made.tier, made.heart, made.line = row.id, row.tier, row.heart, row.line
    made.words, made.tag, made.flair = row.words, row.tag, copy(row.flair)
    return made
  end
end

on["Game.Players.List"] = function(body)
  local players, named, over, changed = {}, {}, {}, {}
  for _, row in ipairs(list(body)) do
    local one = player(row)
    players[#players + 1] = one
    if one then
      local name = lower(one.name)
      named[name] = true
      state.met[name] = true
      local answer = state.details[name]
      local newer = answer and not answer.missing and withFlairOf(one, answer)
      if newer then
        state.details[name] = newer
        changed[#changed + 1] = name
      end
    end
  end
  -- The game names the same players here and in an answer, so the list ends an older answer that it contradicts.
  for name, found in pairs(state.details) do
    if (found.missing or false) == (named[name] or false) then
      over[#over + 1] = name
    end
  end
  for _, name in ipairs(over) do
    state.details[name], state.asked[name] = nil, nil
  end
  table.sort(players, byStanding)
  tell("players", players)
  for _, names in ipairs({ over, changed }) do
    for _, name in ipairs(names) do
      bus.emit("player", name)
    end
  end
end

-- Puts what the service says now into the rows and answers of these ids, or of everybody.
function state.redress(ids)
  local wanted = {}
  for _, id in ipairs(ids or {}) do
    wanted[id] = true
  end
  local players, changed = {}, {}
  local function dressed(one, name)
    if one.missing or ids and not wanted[one.id] then
      return one
    end
    local look = lookIn(one, one.id)
    look.id, look.tag = one.id, one.tag
    local new = withFlairOf(look, one)
    if new and not table.contains(changed, name) then
      changed[#changed + 1] = name
    end
    return new or one
  end
  for i, one in ipairs(state.players) do
    players[i] = dressed(one, lower(one.name))
  end
  for name, answer in pairs(state.details) do
    state.details[name] = dressed(answer, name)
  end
  publish("players", players)
  for _, name in ipairs(changed) do
    bus.emit("player", name)
  end
end

on["Char.Look.Info"] = function(body)
  body = list(body)
  if not StickMUD.looks.use(body.url) then
    debugc("StickMUD: the game named an address for the looks of players that is not one of ours.")
    return
  end
  local id = serviceId(body.id)
  if not state.look or state.look.id ~= id then
    StickMUD.looks.forget()
  end
  state.look = { id = id }
  bus.emit("flair")
  state.redress()
end

on["Char.Look.Pass"] = function(body)
  -- Any script can read Mudlet's table, and the pass would stay in it.
  gmcp.Char.Look.Pass = nil
  StickMUD.looks.takePass(body)
end

local function details(body)
  local made = player(body)
  made.alignment = text(body.alignment)
  made.age = text(body.age)
  made.clan = text(body.clan)
  made.clanName = text(body.clan_name)
  made.clanLeader = flag(body.clan_leader)
  made.deity = text(body.deity)
  made.nobleTitle = text(body.noble_title)
  -- A noble has one kingdom, as text; a ruler a list of them.
  made.kingdoms = text(body.kingdom) and { body.kingdom } or strings(body.kingdom)
  made.rankings, made.sailing = {}, {}
  for skill, rank in pairs(list(body.top_rankings)) do
    if type(skill) == "string" and number(rank) then
      made.rankings[#made.rankings + 1] = { skill = skill, rank = number(rank) }
    end
  end
  table.sort(made.rankings, function(a, b)
    if a.rank ~= b.rank then
      return a.rank < b.rank
    end
    return a.skill < b.skill
  end)
  for _, row in ipairs(list(body.top_sailing)) do
    row = list(row)
    if text(row.route) then
      made.sailing[#made.sailing + 1] = { route = row.route, rank = number(row.rank), num = number(row.num) }
    end
  end
  return made
end

-- The game answers in order, so a request that ran out keeps its place: its answer may only be late. Some requests are
-- never answered, so it is given up in the end.
local function forgetUnanswered()
  local now = StickMUD.timers.now()
  for i = #state.pending, 1, -1 do
    local one = state.pending[i]
    if now - one.at > giveUpAfter or one.doubtful and now - one.at > askAgainAfter then
      table.remove(state.pending, i)
    end
  end
end

-- "{}" names nobody, so it answers the oldest request in the queue.
local function nobody()
  local now, oldest = StickMUD.timers.now(), table.remove(state.pending, 1)
  if not oldest then
    return
  elseif now - oldest.at <= askAgainAfter then
    return oldest.name
  end
  -- If it never had an answer, this "{}" was that of one still waiting, which then must not keep its place.
  for _, one in ipairs(state.pending) do
    one.doubtful = one.doubtful or now - one.at <= askAgainAfter
  end
end

on["Game.Players.Info"] = function(body)
  if type(body) ~= "table" then
    return
  end
  forgetUnanswered()
  local name, found = text(body.name), nil
  if name then
    found = details(body)
    name = lower(name)
    state.met[name] = true
    for _ = 1, position(state.pending, "name", name) or 0 do
      table.remove(state.pending, 1)
    end
  elseif next(body) == nil then
    name = nobody()
    found = name and { name = name, missing = true }
  end
  if found and not same(state.details[name], found) then
    state.details[name] = found
    bus.emit("player", name)
  end
end

-- Limited, because a panel asks again each time it redraws.
function state.player(name)
  if not text(name) then
    return nil
  end
  name = lower(name)
  local now = StickMUD.timers.now()
  if not state.notSignedIn() and now - (state.asked[name] or 0) >= askAgainAfter then
    state.asked[name] = now
    forgetUnanswered()
    state.pending[#state.pending + 1] = { name = name, at = now }
    sendGMCP("Game.Players.Info " .. yajl.to_string(name))
  end
  return state.details[name]
end

-- Whether the game may still answer about this player.
function state.waiting(name)
  local at = state.asked[lower(name)]
  return at ~= nil and StickMUD.timers.now() - at <= askAgainAfter
end

on["Group"] = function(body)
  body = list(body)
  local members = {}
  for _, row in ipairs(list(body.members)) do
    row = list(row)
    local info, name = list(row.info), text(row.name)
    if name then
      members[#members + 1] = {
        name = name,
        level = number(info.lvl),
        here = yes(info.here),
        hp = number(info.hp),
        maxhp = number(info.maxhp),
        sp = number(info.sp),
        maxsp = number(info.maxsp),
        fp = number(info.fp),
        maxfp = number(info.maxfp),
      }
    end
  end
  local party = members[1] and { name = text(body.groupname), leader = text(body.leader), members = members }
  publish("party", party or nil)
end

local incentiveEvent, huntEvent, bossEvent = "PLRINCENTIVE", "SOLOHUNT", "SOLOBOSS"

-- Each event sends fields of its own, so they are passed on as they come, less anything that is not data.
local function plain(v)
  local kind = type(v)
  if kind == "table" then
    local made = {}
    for key, value in pairs(v) do
      made[key] = plain(value)
    end
    return made
  elseif kind == "string" or kind == "number" or kind == "boolean" then
    return v
  end
end

local function leaders(v)
  if type(v) ~= "table" then
    return nil
  end
  local made = plain(v)
  for _, key in ipairs({ "leaderboard", "entries" }) do
    if made[key] ~= nil then
      local rows = {}
      for _, row in ipairs(list(made[key])) do
        if type(row) == "table" then
          rows[#rows + 1] = row
        end
      end
      made[key] = rows
    end
  end
  return made
end

local function stamp(v)
  v = number(v)
  return v and v > 0 and v or nil
end

local function gameEvent(body)
  body = list(body)
  local id = text(body.id) or text(body.event_id)
  if id and id ~= incentiveEvent then
    return {
      id = id,
      name = text(body.name) or text(body.event_name) or id,
      type = number(body.type) or number(body.event_type),
      starts = stamp(body.start_time),
      ends = stamp(body.end_time),
      top = leaders(body.top),
    }
  end
end

local function gameEvents(body)
  local rows = {}
  for _, row in ipairs(list(body)) do
    rows[#rows + 1] = gameEvent(row)
  end
  return rows
end

-- Its times are those of the game's clock, and the computer's may be off by hours. A clock that is off by less than
-- this passes for right, as an event may begin and end some seconds late.
local clockSlack = 60

-- The game's time, as far as it is known.
function state.gameTime()
  return StickMUD.timers.now() + (state.clock.exact or 0)
end

local function clockIs(gameTime)
  local ahead = gameTime - StickMUD.timers.now()
  state.clock = { least = ahead, most = ahead, exact = ahead }
end

-- What is begun by now, and what is still to come, are the limits. They contradict what was known when the computer's
-- clock was changed since, or when the game is late to end an event. Nothing tells which, so then only they count.
local function limitClock(begun, toCome)
  local now, clock, least, most = StickMUD.timers.now(), state.clock, -math.huge, math.huge
  for _, when in ipairs(begun) do
    least = math.max(least, when - now)
  end
  for _, when in ipairs(toCome) do
    most = math.min(most, when - now)
  end
  if least > (clock.most or most) + clockSlack or most < (clock.least or least) - clockSlack then
    state.clock = { least = least, most = most }
  elseif not clock.exact then
    state.clock = { least = math.max(least, clock.least or least), most = math.min(most, clock.most or most) }
  end
end

local function times(events, key)
  local made = {}
  for _, event in ipairs(events) do
    made[#made + 1] = event[key]
  end
  return made
end

local function publishEvents(changes, how)
  local events, clock = copy(state.events), state.clock
  for key, value in pairs(changes) do
    events[key] = value
  end
  events.unsure = not clock.exact and ((clock.least or 0) > clockSlack or (clock.most or 0) < -clockSlack) or nil
  how = how or publish
  how("events", events)
end

on["Game.Events.Active"] = function(body)
  local active = gameEvents(body)
  limitClock(times(active, "starts"), times(active, "ends"))
  publishEvents({ active = active }, tell)
end

on["Game.Events.Upcoming"] = function(body)
  local upcoming = gameEvents(body)
  limitClock({}, times(upcoming, "starts"))
  publishEvents({ upcoming = upcoming })
end

-- A passive event is started twice, the second time after the Active list, and its end may be the last run's.
on["Game.Events.Start"] = function(body)
  local started = gameEvent(body)
  if started and not position(state.events.active, "id", started.id) then
    if started.starts then
      clockIs(started.starts)
      if started.ends and started.ends <= started.starts then
        started.ends = nil
      end
    end
    local active = copy(state.events.active)
    active[#active + 1] = started
    publishEvents({ active = active })
  end
end

on["Game.Events.End"] = function(body)
  local id = text(list(body).id)
  if not id then
    return
  end
  local active, targets, session = copy(state.events.active), copy(state.events.targets), copy(state.events.session)
  local at = position(active, "id", id)
  if at then
    table.remove(active, at)
  end
  targets[id], session[id] = nil, nil
  publishEvents({ active = active, targets = targets, session = session })
end

on["Game.Events.Target"] = function(body)
  body = list(body)
  local id, target = text(body.event_id), list(body.target)
  local announced, limit, left = stamp(target.announced_at), number(target.time_limit), number(target.time_remaining)
  if announced and limit and left and left > 0 then
    clockIs(announced + limit - left)
  end
  if id and text(target.name) then
    local targets = copy(state.events.targets)
    targets[id] = {
      name = capital(target.name),
      area = text(target.area),
      areaId = number(target.area_id),
      teaser = text(target.teaser_next),
      ends = endsIn(target.time_remaining),
    }
    publishEvents({ targets = targets })
  end
end

-- Three events have no id in their progress.
local function sessionOf(row)
  return text(row.event_id) or row.boss_defeated ~= nil and bossEvent or row.spawn_kills ~= nil and "EBONFLOWRAID"
    or (text(row.best_ship) or text(row.current_ship)) and "SAILTHEWORLD" or nil
end

-- The game sends a target once, when it comes up. After a sign-in only the progress could name it, but today the game
-- sends none for these two events, as it takes nobody for a participant.
local function targetIn(id, row)
  local hunt = list(row.current_treasure)
  if id == huntEvent and text(hunt.name) then
    return { name = hunt.name, area = text(hunt.area), areaId = number(hunt.area_id),
      ends = endsIn(hunt.time_remaining) }
  elseif id == bossEvent and text(row.current_boss) then
    return { name = capital(row.current_boss), area = text(row.current_area) }
  end
end

on["Char.Events.Session"] = function(body)
  local session, targets = {}, copy(state.events.targets)
  for _, row in ipairs(list(body)) do
    row = list(row)
    local id = sessionOf(row)
    if id then
      session[id] = plain(row)
      session[id].top = leaders(row.top)
    end
    if id == huntEvent or id == bossEvent then
      local old, new = targets[id], targetIn(id, row)
      if old and new and lower(old.name) == lower(new.name) then
        new.name, new.areaId, new.teaser = old.name, new.areaId or old.areaId, old.teaser
      end
      targets[id] = new
    end
  end
  publishEvents({ session = session, targets = targets })
end

local function percent(v)
  return number(v) or tonumber((text(v) or ""):match("^%s*(%-?[%d%.]+)%s*%%")) or 0
end

-- The game's order is a mapping's, so it is sorted here to keep an unchanged list unchanged.
on["Char.Training.List"] = function(body)
  local training = {}
  for _, row in ipairs(list(body)) do
    row = list(row)
    local path = {}
    for part in (text(row.skill) or ""):gmatch("[^%.]+") do
      path[#path + 1] = part
    end
    if path[1] then
      training[#training + 1] = {
        path = path,
        name = text(row.name) or path[#path],
        rank = text(row.rank),
        percent = percent(row.percent),
        active = yes(row.active),
      }
    end
  end
  table.sort(training, function(a, b)
    return table.concat(a.path, ".") < table.concat(b.path, ".")
  end)
  tell("training", training)
end

on["Char.Session.Training"] = function(body)
  local gains = {}
  for _, row in ipairs(list(body)) do
    row = list(row)
    if text(row.name) then
      gains[#gains + 1] = { name = row.name, percent = percent(row.percent) }
    end
  end
  table.sort(gains, function(a, b)
    if a.name ~= b.name then
      return a.name < b.name
    end
    return a.percent < b.percent
  end)
  tell("gains", gains)
end

local function categories(body)
  local made = {}
  for category, pages in pairs(list(body)) do
    if type(category) == "string" and type(pages) == "table" then
      made[#made + 1] = { category = category, pages = strings(pages) }
    end
  end
  table.sort(made, function(a, b)
    return a.category < b.category
  end)
  return made
end

on["Char.Help.List"] = function(body)
  publish("help", categories(body))
end

on["Char.Guild.Help.List"] = function(body)
  publish("guildHelp", categories(body), "help")
end

on["Char.Guild.Help.Info"] = function(body)
  body = list(body)
  local topic, info = text(body.topic), text(body.info)
  if topic and info then
    bus.emit("guildPage", { topic = topic, text = info })
  end
end

function state.guildPage(topic)
  if text(topic) then
    sendGMCP("Char.Guild.Help.Info " .. yajl.to_string(topic))
  end
end

-- ---- Colors and gags -------------------------------------------------------------------------------------------

local displayParts = { "messages", "channels", "links", "styles", "gags" }

on["Char.Display.Values"] = function(body)
  body = list(body)
  local display = { background = text(body.background) }
  for _, part in ipairs(displayParts) do
    display[part] = copy(list(body[part]))
  end
  state.display = display
  bus.emit("display")
end

-- Only the entries that changed. The last one tells which of the game's two commands takes it back.
on["Char.Display.Update"] = function(body)
  if not state.display then
    return
  end
  body = list(body)
  local display = copy(state.display)
  display.background = text(body.background) or display.background
  for _, part in ipairs(displayParts) do
    local changed = list(body[part])
    if next(changed) ~= nil then
      display[part] = copy(display[part])
      for id, value in pairs(changed) do
        display[part][id] = value
      end
      state.displayLast = part == "gags" and "gag" or "colors"
    end
  end
  state.display = display
  bus.emit("display")
end

-- A command of the catalog goes to the game, so it has to look like one.
local function command(v)
  v = text(v)
  return v and v:find("^[a-z][A-Za-z0-9 _-]*$") and v or nil
end

local function displayEffects(all)
  local made = {}
  for _, one in ipairs(list(all)) do
    one = list(one)
    local name, flag = text(one.name), text(one.flag)
    if name and flag and flag:find("^%-%a+$") then
      made[#made + 1] = { name = name, flag = flag, values = list(one.values) }
    end
  end
  return made
end

local function displayItems(all)
  local made = {}
  for _, one in ipairs(list(all)) do
    one = list(one)
    local id, does = text(one.id), command(one.command)
    if id and does then
      made[#made + 1] = { id = id, name = text(one.name) or id, desc = text(one.desc), command = does,
        hidden = text(one.hidden) or "hidden", shown = text(one.shown) or "shown",
        hiddenDesc = text(one.hidden_desc), shownDesc = text(one.shown_desc) }
    end
  end
  return made
end

on["Char.Display.Catalog"] = function(body)
  body = list(body)
  local catalog = { colors = {}, hex = {}, effects = displayEffects(body.effects),
    linkEffects = displayEffects(body.link_effects), groups = {} }
  for _, one in ipairs(list(body.colors)) do
    one = list(one)
    local name, hex = text(one.name), text(one.hex)
    if name and name:find("^[a-z]+$") and hex and hex:find("^#%x%x%x%x%x%x$") then
      catalog.colors[#catalog.colors + 1], catalog.hex[name] = name, lower(hex)
    end
  end
  for _, one in ipairs(list(body.groups)) do
    one = list(one)
    local tab, id, items = text(one.tab), text(one.id), displayItems(one.items)
    if tab and id and items[1] then
      catalog.groups[#catalog.groups + 1] = { tab = tab, id = id, name = text(one.name) or id, desc = text(one.desc),
        command = command(one.command), items = items }
    end
  end
  state.displayCatalog = catalog
  bus.emit("display")
end

-- The catalog is long, so the game sends it only on request. Once in a connection is enough.
function state.askDisplay()
  if state.display and not state.displayAsked then
    state.displayAsked = true
    sendGMCP("Char.Display.List")
  end
end

-- ---- The connection -------------------------------------------------------------------------------------------

-- With GMCP off in Mudlet's settings nobody is ever signed in here, as the game cannot say so.
local function withoutGmcp()
  return state.connected and not state.status.name and getConfig("enableGMCP") == false
end

-- Why nothing may go to the game, or nil while a character is signed in. At its prompts the game takes every line for a
-- name or a password. After an install or update in mid-session it takes up to five seconds to say who is signed in.
function state.notSignedIn()
  if state.connected and state.status.name then
    return nil
  end
  if withoutGmcp() then
    return "GMCP is off, so the game cannot tell the GUI who you are. Turn it on in Mudlet's settings, under Connection, "
      .. "Game protocols, and then reconnect."
  end
  return state.unsure and "The game has not said yet who you are." or "You are not signed in."
end

-- What stands in the place of the vitals while there are none.
function state.standing()
  if not state.connected then
    return "Not connected"
  elseif withoutGmcp() then
    return "GMCP is off in Mudlet"
  end
  return (state.unsure or state.status.name) and "Waiting for the game" or "Not signed in"
end

local function lost()
  state.connected, state.unsure = false, nil
  state.clear()
end

on["Core.Goodbye"] = lost

for _, action in ipairs({ "Play", "Pause", "Stop" }) do
  on["Client.Media." .. action] = function(body) bus.emit("media", action:lower(), body) end
end

-- Mudlet sends its own list on every connection, so this is added to it each time.
local function declare()
  local all = state.modules
  if not all then
    all = { unpack(modules) }
    -- The game sends our videos only to a client that says it has a player for them.
    all[#all + 1] = StickMUD.video.can() and "Game.Video 1" or nil
  end
  sendGMCP("Core.Supports.Add " .. yajl.to_string(all))
  if state.unused then
    sendGMCP("Core.Supports.Remove " .. yajl.to_string(state.unused))
  end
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
  StickMUD.timers.stop("state")
  forgetRequests()
  if leaveLooks() then
    bus.emit("flair")
  end
  if state.declaring then
    killTimer(state.declaring)
    state.declaring = nil
  end
end

-- With no lists it asks for all that the panels show. unused names what Mudlet's own list asks for in vain.
function state.start(wanted, unused)
  state.stop()
  state.modules, state.unused = wanted, unused
  for message, handle in pairs(on) do
    -- Mudlet raises an event for each part of a message's name, and says which message came.
    listen("gmcp." .. message, function(event, came)
      if (came or event) == event then
        handle(read(message))
      end
    end)
  end
  listen("sysProtocolEnabled", function(_, protocol)
    if protocol == "GMCP" then
      declare()
    end
  end)
  listen("sysConnectionEvent", function()
    state.signingIn, state.unsure, state.game = true, nil, {}
    publish("connected", true)
  end)
  listen("sysDisconnectionEvent", lost)
  -- On this event a package may withdraw what it asked for, as Mudlet's starter interface does with Comm.Channel.
  listen("sysUninstallPackage", function(_, name)
    if name ~= "StickMUD" and state.connected and not state.declaring then
      state.declaring = tempTimer(0, function()
        state.declaring = nil
        declare()
      end)
    end
  end)

  -- An install or update in mid-session sees no connection event. The game answers a declaration by sending
  -- the current data again.
  local _, _, connected = getConnectionInfo()
  if connected then
    -- The items come before the room, which would empty them again if it differed from an old one.
    local fresh = empty()
    state.missing, state.entered, state.unlistedSince = fresh.missing, fresh.entered, nil
    publish("room", fresh.room)
    publish("items", fresh.items)
    countDown()
    state.unsure = true
    publish("connected", true)
    declare()
  else
    lost()
  end
end
