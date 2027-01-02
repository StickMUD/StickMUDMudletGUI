local t = require("harness")
local fixtures = require("fixtures")

local declaration = 'Core.Supports.Add ["Core 1","Char 1","Char.Items 1","Char.Abilities 1",'
  .. '"Char.Cooldowns 1","Char.Resistances 1","Char.Defenses 1","Char.Afflictions 1","Char.Buffs 1",'
  .. '"Char.Guild 1","Char.Help 1","Char.Guild.Help 1","Char.Training 1","Char.Session 1","Char.Events 1","Room 1",'
  .. '"Comm.Channel 1","Group 1","Game 1","Game.Players 1","Game.Events 1","Char.Look 1","Char.Display 1",'
  .. '"Game.Video 1"]'

local function begin(options)
  local m = t.mudlet(options)
  StickMUD.state.start()
  return m, StickMUD.state
end

-- How often each topic is emitted from here on.
local function listen()
  local heard = {}
  for _, topic in ipairs({ "connected", "vitals", "enemy", "status", "stats", "room", "people", "items" }) do
    heard[topic] = 0
    StickMUD.bus.on(topic, "test", function() heard[topic] = heard[topic] + 1 end)
  end
  return heard
end

local function vitals(changes)
  return t.copy(fixtures["Char.Vitals"], changes)
end

local function status(changes)
  return t.copy(fixtures["Char.Status"], changes)
end

local function item(id, name, attrib)
  return { id = id, name = name or ("thing " .. id), icon = 0, attrib = attrib or "" }
end

local function list(location, ...)
  return { location = location, items = select("#", ...) > 0 and { ... } or "" }
end

local function column(rows, key)
  local made = {}
  for i, row in ipairs(rows) do
    made[i] = row[key]
  end
  return made
end

-- ---- Declaring modules -----------------------------------------------------------------------------------------

t.test("the modules are declared when GMCP is agreed, and for no other protocol", function()
  local m = begin{ connected = false }
  t.eq(#m.gmcpSent, 0)
  m.connect()
  m.raise("sysProtocolEnabled", "GMCP")
  t.eq(m.gmcpSent[1], declaration)
  m.raise("sysProtocolEnabled", "MSDP")
  t.eq(#m.gmcpSent, 1)
end)

t.test("loading while connected declares at once", function()
  local m = begin()
  t.eq(m.gmcpSent, { declaration })
end)

t.test("when another package goes, the modules are declared again after what it withdrew", function()
  local m, state = begin()
  registerAnonymousEventHandler("sysUninstallPackage", function()
    sendGMCP('Core.Supports.Remove ["Comm.Channel"]')
  end)
  m.raise("sysUninstallPackage", "mudlet-base-ui")
  m.raise("sysUninstallPackage", "Another")
  m.advance(0)
  local withdrawn = 'Core.Supports.Remove ["Comm.Channel"]'
  t.eq(m.gmcpSent, { declaration, withdrawn, withdrawn, declaration })
  m.raise("sysUninstallPackage", "Another")
  state.stop()
  t.eq(m.timerCount(), 0)
  m = begin()
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq({ m.timerCount(), m.gmcpSent }, { 0, { declaration } })
  m = begin{ connected = false }
  m.raise("sysUninstallPackage", "Another")
  m.advance(0)
  t.eq(m.gmcpSent, {})
end)

t.test("starting twice leaves one of each handler, and stop removes them", function()
  local m, state = begin{ connected = false }
  local handlers = m.handlerCount()
  state.stop()
  local others = m.handlerCount()
  t.ok(handlers > others)
  m.loadScripts()
  state.start()
  t.eq(m.handlerCount(), handlers)
  m.connect()
  m.raise("sysProtocolEnabled", "GMCP")
  t.eq(#m.gmcpSent, 1)
  state.stop()
  t.eq(m.handlerCount(), others)
  t.eq(m.timerCount(), 0)
end)

t.test("connected follows the connection, also when loaded in the middle of one", function()
  local m, state = begin()
  t.eq(state.connected, true)
  m.disconnect()
  t.eq(state.connected, false)
  local heard = listen()
  m.connect()
  t.eq(state.connected, true)
  t.eq(heard.connected, 1)
  m.connect()
  t.eq(heard.connected, 1)

  local _, later = begin{ connected = false }
  t.eq(later.connected, false)
end)

-- ---- Vitals ----------------------------------------------------------------------------------------------------

t.test("vitals are numbers, also when sent as text", function()
  local m, state = begin()
  m.receive("Char.Vitals", vitals{ hp = "42" })
  t.eq(state.vitals, { hp = 42, maxhp = 60, sp = 0, maxsp = 60, fp = 0, maxfp = 60, nl = 1202 })
end)

t.test("an enemy of None is no enemy", function()
  local m, state = begin()
  m.receive("Char.Vitals", vitals{ enemy = "None" })
  t.eq(state.vitals.enemy, nil)
end)

t.test("an enemy whose health does not show has a name only", function()
  local m, state = begin()
  m.receive("Char.Vitals", vitals{ enemy = "a troll", enemyhealth = "0" })
  t.eq(state.vitals.enemy, { name = "a troll" })
end)

t.test("each health phrase has its percent", function()
  local m, state = begin()
  local phrases = {
    ["mortally wounded"] = 0, ["nearly dead"] = 4, ["in very bad shape"] = 10, ["in bad shape"] = 20,
    ["not in good shape"] = 50, ["slightly hurt"] = 95, ["in good shape"] = 100,
  }
  for phrase, percent in pairs(phrases) do
    m.receive("Char.Vitals", vitals{ enemy = "a troll", enemyhealth = phrase })
    t.eq(state.vitals.enemy, { name = "a troll", percent = percent, phrase = phrase }, phrase)
  end
end)

t.test("a health phrase not known is kept without a percent", function()
  local m, state = begin()
  m.receive("Char.Vitals", vitals{ enemy = "a troll", enemyhealth = "glowing" })
  t.eq(state.vitals.enemy, { name = "a troll", phrase = "glowing" })
end)

t.test("the same vitals twice are one topic, and the enemy has its own", function()
  local m = begin()
  local heard = listen()
  m.receive("Char.Vitals", vitals())
  m.receive("Char.Vitals", vitals())
  t.eq({ heard.vitals, heard.enemy }, { 1, 0 })
  m.receive("Char.Vitals", vitals{ enemy = "a troll" })
  m.receive("Char.Vitals", vitals{ enemy = "a troll" })
  t.eq({ heard.vitals, heard.enemy }, { 1, 1 })
  m.receive("Char.Vitals", vitals{ enemy = "a troll", hp = 3 })
  t.eq({ heard.vitals, heard.enemy }, { 2, 1 })
end)

-- ---- Status ----------------------------------------------------------------------------------------------------

t.test("the status of a new character", function()
  local m, state = begin()
  m.receive("Char.Status", status())
  t.eq(state.status, {
    name = "Copilot", fullname = "Admin Copilot", level = 1, race = "human", gender = "male", title = "the Newborn",
    align = "Neutral", xp = 0, nl = 1202, qp = 0, gold = 0, bank = 0, rooms = 1,
    login = "Sun Dec 20 22:59:45 2026", conditions = {},
    equipment = {
      amulet = "No", armour = "No", belt = "No", boots = "No", bracers = "No", cloak = "No", girdle = "No",
      gloves = "No", helmet = "No", leggings = "No", mask = "No", necklace = "No", ring = "No", ring2 = "No",
      shield = "No", shoulders = "No",
    },
  })
end)

t.test("conditions are the ones that are Yes, in a fixed order with their words", function()
  local m, state = begin()
  m.receive("Char.Status", status{ brave = "No (30%)" })
  t.eq(state.status.conditions, {})
  m.receive("Char.Status", status{ brave = "Yes", poisoned = "Yes" })
  t.eq(state.status.conditions, { { id = "poisoned", word = "Poisoned" }, { id = "brave", word = "Brave" } })
  local all, ids, words = {}, {
    "dead", "poisoned", "confused", "hallucinating", "frog", "drunk", "hunger", "thirst", "draincon", "drainint",
    "draindex", "drainstr", "disguise", "invis", "sit", "rest", "brave",
  }, {
    "Dead", "Poisoned", "Confused", "Hallucinating", "Frog", "Drunk", "Hungry", "Thirsty", "Con drained",
    "Int drained", "Dex drained", "Str drained", "Disguised", "Invisible", "Sitting", "Resting", "Brave",
  }
  for _, id in ipairs(ids) do
    all[id] = "Yes"
  end
  m.receive("Char.Status", status(all))
  t.eq(column(state.status.conditions, "id"), ids)
  t.eq(column(state.status.conditions, "word"), words)
end)

t.test("a level sent as text is a number, and no incentive for one not eligible", function()
  local m, state = begin()
  m.receive("Char.Status", status{ level = "88", incentive_eligible = "No" })
  t.eq(state.status.level, 88)
  t.eq(state.status.incentive, nil)
end)

t.test("an eligible character has the daily incentive", function()
  local m, state = begin()
  m.receive("Char.Status", status{
    incentive_eligible = "Yes", incentive_active = "Yes", incentive_time_remaining = 600,
    incentive_base_progress = 100, incentive_base_complete = "Yes", incentive_m1_progress = 40,
    incentive_next_milestone = 1,
  })
  t.eq(state.status.incentive, {
    active = true, remaining = 600, ends = 1700000600, next = 1, complete = false, base = { progress = 100, complete = true },
    milestones = {
      { progress = 40, complete = false }, { progress = 0, complete = false }, { progress = 0, complete = false },
    },
  })
end)

t.test("an incentive whose time is up has no end", function()
  local m, state = begin()
  m.receive("Char.Status", status{ incentive_eligible = "Yes", incentive_active = "Yes", incentive_time_remaining = 0 })
  t.eq(state.status.incentive.ends, nil)
end)

-- The game gives the sign-in as its own clock's time, without a zone.
t.test("the sign-in is when the first status after a connection came, and only a new sign-in moves it", function()
  local m, state = begin()
  m.receive("Char.Status", status())
  t.eq(state.signedIn, nil, "the GUI came later than the player")
  m.disconnect()
  m.connect()
  m.advance(20)
  m.receive("Char.Status", status{ session_login = "Sun Dec 20 23:10:00 2026" })
  t.eq(state.signedIn, 1700000020)
  m.advance(100)
  m.receive("Char.Status", status{ session_login = "Sun Dec 20 23:10:00 2026", session_rooms = 5 })
  t.eq(state.signedIn, 1700000020)
  state.stop()
  state.start()
  m.receive("Char.Status", status{ session_login = "Sun Dec 20 23:10:00 2026", session_rooms = 6 })
  t.eq(state.signedIn, 1700000020, "a second start")
  m.disconnect()
  t.eq(state.signedIn, nil)
end)

t.test("equipment keeps the three words the game sends", function()
  local m, state = begin()
  m.receive("Char.Status", status{ helmet = "Yes", cloak = "Damaged", belt = 7 })
  t.eq({ state.status.equipment.helmet, state.status.equipment.cloak, state.status.equipment.belt },
    { "Yes", "Damaged" })
end)

t.test("class is the guild, and Adventurer is none", function()
  local m, state = begin()
  m.receive("Char.Status", status{ class = "thief" })
  t.eq(state.status.guild, "thief")
  m.receive("Char.Status", status{ class = "Adventurer" })
  t.eq(state.status.guild, nil)
end)

t.test("the guild is what the game last said of it, and none when it is empty, wrong or gone", function()
  local m, state = begin()
  m.connect()
  t.eq(state.guild, nil)
  local heard = 0
  StickMUD.bus.on("guild", "test", function() heard = heard + 1 end)
  m.receive("Char.Guild.Info", fixtures["Char.Guild.Info"])
  t.eq(state.guild, { name = "psionicist", level = 22, percent = 41.37, rank = "Shaper of Thought",
    post = "Council member", powers = {
      { name = "Resonance", value = "clear", step = 6, steps = 10, percent = 23, share = 0.623 } } })
  t.eq(heard, 1)
  m.receive("Char.Guild.Info", { guild = "", level = 0, percent = 0, rank = "", post = "", powers = {} })
  t.eq(state.guild, nil)
  m.receive("Char.Guild.Info", { guild = "fighter", level = "3", powers = "none" })
  t.eq(state.guild, { name = "fighter", level = 3, powers = {} })
  m.receive("Char.Guild.Info", "nothing")
  t.eq(state.guild, nil)
  m.receive("Char.Guild.Info", fixtures["Char.Guild.Info"])
  m.disconnect()
  t.eq(state.guild, nil)
end)

t.test("Char.Name alone names the character", function()
  local m, state = begin()
  local heard = listen()
  m.receive("Char.Name", fixtures["Char.Name"])
  m.receive("Char.Name", fixtures["Char.Name"])
  t.eq({ state.status.name, state.status.fullname }, { "Copilot", "Admin Copilot" })
  t.eq(heard.status, 1)
end)

t.test("stats pair what is now with the maximum", function()
  local m, state = begin()
  local heard = listen()
  m.receive("Char.Stats", t.copy(fixtures["Char.Stats"], { con = "3" }))
  m.receive("Char.MaxStats", t.copy(fixtures["Char.MaxStats"], { maxcon = 5 }))
  m.receive("Char.MaxStats", t.copy(fixtures["Char.MaxStats"], { maxcon = 5 }))
  t.eq(state.stats, {
    con = { now = 3, max = 5 }, int = { now = 1, max = 1 }, dex = { now = 1, max = 1 }, str = { now = 1, max = 1 },
  })
  t.eq(heard.stats, 2)
end)

-- ---- Room ------------------------------------------------------------------------------------------------------

t.test("a room on the map", function()
  local m, state = begin()
  local heard = listen()
  m.receive("Room.Info", fixtures["Room.Info"])
  m.receive("Room.Info", fixtures["Room.Info"])
  t.eq(state.room, {
    num = 19, name = "Common shop", area = "City of Tristeza", details = { "shop" },
    exits = { { dir = "east", num = 18 }, { dir = "south", num = 20 } },
  })
  t.eq(heard.room, 1)
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { area = "City of Eidolon" }))
  t.eq(state.room.realm, "spirit")
end)

t.test("a room not on the map has no number, details or exits", function()
  local m, state = begin()
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], {
    num = "", area = "Wilderness", details = "", exits = "",
  }))
  t.eq(state.room.num, nil)
  t.eq(state.room.details, {})
  t.eq(state.room.exits, {})
end)

t.test("exits always come in the same order", function()
  local m, state = begin()
  local exits = {}
  local order = {
    "north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest", "up", "down", "in", "out",
    "enter", "portal",
  }
  for _, dir in ipairs(order) do
    exits[dir] = ""
  end
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { exits = exits }))
  t.eq(column(state.room.exits, "dir"), order)
end)

t.test("people in the room come and go", function()
  local m, state = begin()
  local heard = listen()
  m.receive("Room.Players", "")
  t.eq(state.people, {})
  m.receive("Room.Players", fixtures["Room.Players"])
  m.receive("Room.AddPlayer", { name = "Bob", fullname = " Bob" })
  m.receive("Room.AddPlayer", { name = "Bob", fullname = " Bob" })
  t.eq(state.people, {
    { name = "copilot", fullname = "Admin Copilot is here" }, { name = "Bob", fullname = "Bob" },
  })
  m.receive("Room.RemovePlayer", "Bob")
  m.receive("Room.RemovePlayer", "Bob")
  t.eq(column(state.people, "name"), { "copilot" })
  t.eq(heard.people, 3)
end)

-- ---- Items -----------------------------------------------------------------------------------------------------

t.test("an empty item list", function()
  local m, state = begin()
  m.receive("Char.Items.List", list("inv", item("1")))
  m.receive("Char.Items.List", list("inv"))
  t.eq(state.items, { inv = {}, room = {}, inside = {} })
end)

t.test("what is carried is unknown until its first list", function()
  local m, state = begin()
  m.receive("Char.Items.Add", { location = "inv", item = item("1") })
  m.receive("Char.Items.Remove", { location = "inv", item = item("2") })
  t.eq(state.items, { room = {}, inside = {} })
end)

t.test("an item with no name is something, and W is wearable", function()
  local m, state = begin()
  m.receive("Char.Items.List", list("inv", item("1", 0, "W")))
  t.eq(state.items.inv, { { id = "1", name = "something", kind = "wearable" } })
end)

t.test("each attrib letter has its kind", function()
  local m, state = begin()
  local rows = {}
  for i, attrib in ipairs({ "m", "d", "w", "W", "l", "c", "t", "" }) do
    rows[i] = item(tostring(i), nil, attrib)
  end
  m.receive("Char.Items.List", list("room", unpack(rows)))
  t.eq(column(state.items.room, "kind"),
    { "monster", "corpse", "worn", "wearable", "wielded", "container", "takeable", "plain" })
end)

t.test("Update changes an item's kind and leaves it in its place", function()
  local m, state = begin()
  m.receive("Char.Items.List", list("inv", item("1"), item("2", "helm", "W"), item("3")))
  local heard = listen()
  local before = state.items
  m.receive("Char.Items.Update", { location = "inv", item = item("2", "helm (worn)", "w") })
  t.eq(column(state.items.inv, "id"), { "1", "2", "3" })
  t.eq(state.items.inv[2], { id = "2", name = "helm (worn)", kind = "worn" })
  t.eq(before.inv[2].kind, "wearable", "what a panel holds does not change under it")
  m.receive("Char.Items.Update", { location = "inv", item = item("2", "helm (worn)", "w") })
  t.eq(heard.items, 1)
end)

t.test("Add and Remove, in the room, the pack and an opened container", function()
  local m, state = begin()
  m.receive("Char.Items.List", list("inv"))
  m.receive("Char.Items.Add", { location = "room", item = item("1") })
  m.receive("Char.Items.Add", { location = "inv", item = item("2", nil, "c") })
  m.receive("Char.Items.Add", { location = "9", item = item("3") })
  t.eq(state.items.inside, {}, "a container never opened stays unknown")
  m.receive("Char.Items.List", list("2"))
  t.eq(state.items.inside, { ["2"] = {} })
  m.receive("Char.Items.Add", { location = "2", item = item("3") })
  t.eq(column(state.items.inside["2"], "id"), { "3" })
  m.receive("Char.Items.Remove", { location = "2", item = item("3") })
  m.receive("Char.Items.Remove", { location = "room", item = item("1") })
  t.eq(state.items.inside["2"], {})
  t.eq(state.items.room, {})
  t.eq(column(state.items.inv, "id"), { "2" })
end)

t.test("another room has none of the last one's items, also when the game sends no list for it", function()
  local m, state = begin()
  m.receive("Char.Items.List", list("room", item("1")))
  m.receive("Room.Info", fixtures["Room.Info"])
  t.eq(column(state.items.room, "id"), { "1" }, "after a login the items come before the room")
  m.receive("Room.Info", fixtures["Room.Info"])
  t.eq(column(state.items.room, "id"), { "1" }, "the same room, sent again")
  m.receive("Char.Items.List", list("inv", item("2")))
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { num = 20 }))
  t.eq(state.items.room, {})
  t.eq(column(state.items.inv, "id"), { "2" })
end)

-- The game's order. To a character who cannot see, it sends no message about items at all.
local function enter(m, num, people, ...)
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { num = num }))
  m.receive("Room.Players", people or "")
  if people then
    m.receive("Char.Items.List", list("room", ...))
  end
end

local function login(m, lit)
  if lit then
    m.receive("Char.Items.List", list("inv", item("1")))
    m.receive("Char.Items.List", list("room", item("2")))
  end
  m.receive("Room.Info", fixtures["Room.Info"])
  m.receive("Room.Players", lit and { { name = "ann" } } or "")
end

-- What was asked since the last look, a second and more after it.
local function asked(m)
  m.advance(3)
  local made = {}
  while m.gmcpSent[1] do
    made[#made + 1] = table.remove(m.gmcpSent, 1):match("^Char%.Items%.(%a+)$")
  end
  return made
end

t.test("who sees all the time asks for no items", function()
  local m = begin()
  login(m, true)
  t.eq(asked(m), {})
  for i = 20, 25 do
    enter(m, i, {}, item(tostring(i)))
    m.receive("Room.AddPlayer", { name = "bob" })
    m.receive("Room.RemovePlayer", "bob")
    m.receive("Char.Items.Add", { location = "inv", item = item("9") })
    m.receive("Char.Items.Remove", { location = "inv", item = item("9") })
  end
  t.eq(asked(m), {})
end)

t.test("a second list of people in a room asks for the items, once for several", function()
  local m = begin()
  login(m, true)
  enter(m, 20)
  t.eq(asked(m), {}, "in the dark")
  m.receive("Room.Players", { { name = "ann" } })
  t.eq(asked(m), { "Inv", "Room" }, "light returns")
  m.receive("Char.Items.List", list("inv"))
  m.receive("Char.Items.List", list("room"))
  t.eq(asked(m), {}, "answered")
  m.receive("Room.Players", {})
  m.receive("Room.Players", { { name = "ann" } })
  m.receive("Room.Players", {})
  t.eq(asked(m), { "Inv", "Room" }, "somebody hides and shows")
end)

t.test("blind in place the question stays without an answer, and is put again with sight", function()
  local m = begin()
  login(m, true)
  m.receive("Room.Players", "")
  t.eq(asked(m), { "Inv", "Room" })
  m.advance(60)
  t.eq(asked(m), {}, "no answer, no second try")
  m.receive("Room.Players", { { name = "ann" } })
  t.eq(asked(m), { "Inv", "Room" })
end)

t.test("out of the dark into a lit room, the inventory is asked for", function()
  local m = begin()
  login(m, true)
  enter(m, 20)
  enter(m, 21)
  t.eq(asked(m), {})
  enter(m, 22, {}, item("5"))
  t.eq(asked(m), { "Inv" })
  m.receive("Char.Items.List", list("inv"))
  enter(m, 23, {})
  t.eq(asked(m), {})
end)

t.test("nothing is asked for in a room that was left before the next second", function()
  local m = begin()
  login(m, true)
  m.receive("Room.Players", "")
  enter(m, 20)
  t.eq(asked(m), {}, "still blind")
  enter(m, 21, {}, item("5"))
  t.eq(asked(m), { "Inv" })
end)

t.test("after a login in the dark, the first word about items asks for all", function()
  local m = begin()
  login(m)
  t.eq(asked(m), {})
  m.receive("Char.Items.Add", { location = "inv", item = item("5") })
  t.eq(asked(m), { "Inv", "Room" })

  m = begin()
  login(m)
  m.receive("Char.Items.Remove", { location = "inv", item = item("5") })
  t.eq(asked(m), { "Inv", "Room" })

  m = begin()
  login(m)
  enter(m, 20, {}, item("5"))
  t.eq(asked(m), { "Inv" })
end)

-- A creature that dies has the game list the room to all who see it by then.
t.test("a list of the room that ends the dark asks for the inventory, once", function()
  local m = begin()
  login(m, true)
  enter(m, 20)
  t.eq(asked(m), {}, "in the dark")
  m.receive("Char.Items.List", list("room", item("5", "corpse of a rat", "d")))
  t.eq(asked(m), { "Inv" })
  m.receive("Char.Items.List", list("inv"))
  m.receive("Char.Items.List", list("room"))
  t.eq(asked(m), {}, "answered")
end)

t.test("the two answers to one question ask for nothing more", function()
  local m = begin()
  login(m, true)
  enter(m, 20)
  m.advance(5)
  m.receive("Char.Items.Update", { location = "inv", item = item("1", "A torch (lit)") })
  t.eq(asked(m), { "Inv", "Room" })
  m.receive("Char.Items.List", list("inv", item("1")))
  m.receive("Char.Items.List", list("room", item("5")))
  t.eq(asked(m), {})
end)

-- In an unlit room of a city people are seen but not things, and a torch brings no second list of people.
t.test("a torch lit where people were seen all the time asks for both", function()
  local m = begin()
  login(m, true)
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { num = 20 }))
  m.receive("Room.Players", { { name = "ann" } })
  t.eq(asked(m), {})
  m.receive("Char.Items.Update", { location = "inv", item = item("1", "A torch (lit)") })
  t.eq(asked(m), { "Inv", "Room" })
end)

-- The game answers a declaration with the items first and the room after them.
t.test("an update while the player walks keeps the items of the room the player is in by then", function()
  local m, state = begin()
  login(m, true)
  state.stop()
  state.start()
  t.eq(state.room, { details = {}, exits = {} })
  t.eq(state.items, { room = {}, inside = {} })
  t.eq(state.missing, { inv = true, room = true })
  m.receive("Char.Items.List", list("inv", item("1")))
  m.receive("Char.Items.List", list("room", item("5")))
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { num = 20 }))
  m.receive("Room.Players", "")
  t.eq(column(state.items.room, "id"), { "5" })
  t.eq(column(state.items.inv, "id"), { "1" })
  t.eq(asked(m), {})
end)

t.test("a question for items does not outlive the connection", function()
  local m = begin()
  login(m, true)
  m.receive("Room.Players", "")
  t.eq(m.timerCount(), 1)
  m.raise("sysDisconnectionEvent")
  t.eq(m.timerCount(), 0)
  t.eq(asked(m), {})
end)

t.test("openContainer asks for the contents, without quotes", function()
  local m, state = begin()
  state.openContainer("123")
  t.eq(m.gmcpSent[#m.gmcpSent], "Char.Items.Contents 123")
end)

t.test("removing a container forgets what was in it", function()
  local m, state = begin()
  m.receive("Char.Items.List", list("inv", item("7", "a bag", "c")))
  m.receive("Char.Items.List", list("7", item("8")))
  m.receive("Char.Items.Remove", { location = "inv", item = item("7", "a bag", "c") })
  t.eq(state.items.inside["7"], nil)
  t.eq(state.items.inv, {})
end)

-- ---- Nothing of one character stays for the next --------------------------------------------------------------

local function playAnn(m)
  m.receive("Char.Vitals", vitals())
  m.receive("Char.Status", status{ name = "Ann", fullname = "Ann" })
  m.receive("Char.Items.List", list("inv", item("1")))
  m.receive("Room.Info", fixtures["Room.Info"])
  m.receive("Room.Players", fixtures["Room.Players"])
end

local function forgotten(state)
  t.eq(state.connected, false)
  t.eq(state.status.name, nil)
  t.eq(state.items.inv, nil)
  t.eq(state.vitals.hp, nil)
  t.eq(state.room.name, nil)
  t.eq(state.people, {})
end

t.test("a lost connection clears everything and tells every panel", function()
  local m, state = begin()
  playAnn(m)
  local heard = listen()
  m.raise("sysDisconnectionEvent")
  forgotten(state)
  t.eq(heard, { connected = 1, vitals = 1, enemy = 1, status = 1, stats = 1, room = 1, people = 1, items = 1 })
  m.connect()
  m.receive("Char.Name", { name = "Bea" })
  t.eq(state.status.name, "Bea")
  t.eq(state.items.inv, nil)
  t.eq(state.status.level, nil)
end)

t.test("Core.Goodbye clears the same way", function()
  local m, state = begin()
  playAnn(m)
  m.receive("Core.Goodbye", fixtures["Core.Goodbye"])
  forgotten(state)
  m.receive("Char.Name", { name = "Bea" })
  t.eq(state.status.name, "Bea")
  t.eq(state.items.inv, nil)
end)

-- ---- Wrong types -----------------------------------------------------------------------------------------------

t.test("a value of the wrong type gives the empty result", function()
  local m, state = begin()
  -- What Mudlet's yajl.null is: not a table, and true.
  local null = newproxy()
  local messages = {
    "Char.Name", "Char.Vitals", "Char.Status", "Char.Stats", "Char.MaxStats", "Room.Info", "Room.Players",
    "Room.AddPlayer", "Room.RemovePlayer", "Char.Items.List", "Char.Items.Add", "Char.Items.Remove",
    "Char.Items.Update",
  }
  for _, wrong in ipairs({ null, "", "text", 5, true, {}, { null, 5 } }) do
    for _, message in ipairs(messages) do
      m.receive(message, wrong)
    end
  end
  local fields = {
    enemy = null, enemyhealth = null, hp = null, name = null, fullname = null, class = null, level = null,
    poisoned = null, incentive_eligible = null, num = null, area = null, exits = null, details = { null, 5 },
    location = null, item = null, items = { null, "x", { id = null }, { id = "1", name = null, attrib = null } },
  }
  for _, message in ipairs(messages) do
    m.receive(message, fields)
  end
  t.eq(state.vitals, {})
  t.eq(state.status.name, nil)
  t.eq(state.status.conditions, {})
  t.eq(state.room, { details = {}, exits = {} })
  t.eq(state.people, {})
  t.eq(state.items, { room = {}, inside = {} })
  m.receive("Char.Items.List", { location = "inv", items = fields.items })
  t.eq(state.items.inv, { { id = "1", name = "something", kind = "plain" } })
end)

-- ---- Timers ----------------------------------------------------------------------------------------------------

t.test("one timer serves all listeners and stops with the last", function()
  local m = t.mudlet()
  local timers, a, b = StickMUD.timers, 0, 0
  t.eq(m.timerCount(), 0)
  timers.every("a", function() a = a + 1 end)
  timers.every("b", function() b = b + 1 end)
  t.eq(m.timerCount(), 1)
  m.advance(3)
  t.eq({ a, b }, { 3, 3 })
  timers.stop("a")
  timers.stop("a")
  t.eq(m.timerCount(), 1)
  m.advance(1)
  t.eq({ a, b }, { 3, 4 })
  timers.stop("b")
  t.eq(m.timerCount(), 0)
  timers.every("a", function() a = a + 1 end)
  m.loadScripts()
  StickMUD.timers.every("a", function() a = a + 10 end)
  t.eq(m.timerCount(), 1)
  m.advance(1)
  t.eq(a, 13)
end)

t.test("a failing listener does not stop the others", function()
  local m = t.mudlet()
  local ran = 0
  StickMUD.timers.every("bad", function() error("boom") end)
  StickMUD.timers.every("good", function() ran = ran + 1 end)
  m.advance(3)
  t.eq(ran, 3)
  t.eq(#m.debug, 1)
  t.has(m.debug[1], "boom")
  m.takeErrors()
end)

t.test("countdown text", function()
  t.mudlet()
  local timers = StickMUD.timers
  t.eq(timers.now(), 1700000000)
  local texts = {
    [0] = "0s", [45] = "45s", [44.2] = "45s", [185] = "3m 05s", [7800] = "2h 10m", [7500] = "2h 05m",
    [356400] = "4d 3h",
  }
  for seconds, text in pairs(texts) do
    t.eq(timers.text(seconds), text, seconds)
  end
  t.eq(timers.text(-5), "0s")
  t.eq(timers.text(nil), "0s")
end)

t.test("names keep their letters whatever the computer's language", function()
  local m = t.mudlet{}
  StickMUD.state.start()
  t.inUtf8Locale(function()
    m.receive("Room.Players", { { name = "bela", fullname = " Bela voilà" } })
    t.eq(StickMUD.state.people[1].fullname, "Bela voilà")
    m.receive("Char.Resistances.List", { { name = "resist_あ" }, { name = "resist_fire" } })
    t.eq({ StickMUD.state.resists[1].name, StickMUD.state.resists[2].name }, { "あ", "Fire" })
    m.receive("Char.Name", { name = "Copilot" })
    StickMUD.state.player("ÉMILE")
    t.eq(m.gmcpSent[#m.gmcpSent], 'Game.Players.Info "Émile"')
  end)
end)
