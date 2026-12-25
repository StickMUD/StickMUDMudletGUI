local t = require("harness")
local fixtures = require("fixtures")

local function begin(options)
  local m = t.mudlet(options)
  StickMUD.state.start()
  return m, StickMUD.state
end

-- The arguments of every emit of a topic from here on.
local function heard(topic)
  local calls = {}
  StickMUD.bus.on(topic, "test", function(...) calls[#calls + 1] = { ... } end)
  return calls
end

local function column(rows, key)
  local made = {}
  for i, row in ipairs(rows) do
    made[i] = row[key]
  end
  return made
end

local function ability(id, expires, name)
  return { name = name or ("ability " .. id), monitor = { id = id, expires = expires or 30, warn = 0 } }
end

local function harm(id, time, name)
  return { id = id, name = name or ("harm " .. id), desc = "It hurts.", cure = "Rest.", time = time, type = "effect" }
end

local function defense(id, name)
  return { id = id, name = name or ("defense " .. id), desc = "You are warded." }
end

local function ids(state)
  return column(state.effects, "id")
end

t.test("one id from several sources is one entry: an affliction, then an ability, then a defense", function()
  local m, state = begin()
  m.receive("Char.Defenses.List", { defense("a"), defense("b"), defense("c") })
  m.receive("Char.Abilities.Add", ability("a", 30, "monitored"))
  m.receive("Char.Abilities.Add", ability("b", 30, "monitored"))
  m.receive("Char.Afflictions.Add", harm("a", 40, "bleeding"))
  t.eq(#state.effects, 3)
  local by = {}
  for _, entry in ipairs(state.effects) do
    by[entry.id] = entry
  end
  t.eq(by.a, { id = "a", name = "bleeding", kind = "affliction", desc = "It hurts.", cure = "Rest.",
    ends = 1700000040, warn = false })
  t.eq(by.b, { id = "b", name = "monitored", kind = "ability", ends = 1700000030, warn = false })
  t.eq(by.c, { id = "c", name = "defense c", kind = "defense", desc = "You are warded.", warn = false })
  m.receive("Char.Afflictions.Remove", { id = "a", name = "bleeding" })
  t.eq(state.effects[#state.effects].kind, "ability")
end)

t.test("effects are ordered by kind, and by arrival within one", function()
  local m, state = begin()
  m.receive("Char.Cooldowns.Add", { name = "c", cooldown = { id = "c1", duration = 9, remaining = 9 } })
  m.receive("Char.Abilities.Add", ability("a1"))
  m.receive("Char.Defenses.Add", defense("d1"))
  m.receive("Char.Buffs.List", { harm("b1", 20), harm("b2") })
  m.receive("Char.Afflictions.List", { harm("f1"), harm("f2", 5) })
  t.eq(ids(state), { "f1", "f2", "b1", "b2", "d1", "a1", "c1" })
  t.eq(column(state.effects, "kind"),
    { "affliction", "affliction", "buff", "buff", "defense", "ability", "cooldown" })
  t.eq(state.effects[3].cure, "Rest.")
  t.eq(state.effects[4].ends, nil)
  m.receive("Char.Buffs.Remove", { id = "b1", name = "x" })
  m.receive("Char.Defenses.Remove", { id = "d1", name = "x" })
  t.eq(ids(state), { "f1", "f2", "b2", "a1", "c1" })
end)

t.test("an empty Abilities.Add clears the abilities only, and a negative expiry has no end", function()
  local m, state = begin()
  m.receive("Char.Buffs.Add", harm("b1", 20))
  m.receive("Char.Abilities.Add", ability("a1", -1))
  m.receive("Char.Abilities.Add", ability("a2", 8))
  t.eq(state.effects[2].ends, nil)
  local calls = heard("effects")
  m.receive("Char.Abilities.Add", {})
  m.receive("Char.Abilities.Remove", {})
  m.receive("Char.Abilities.Update", {})
  t.eq(ids(state), { "b1" })
  t.eq(#calls, 1)
  m.receive("Char.Abilities.Add", ability("a2", 8))
  m.receive("Char.Abilities.Remove", { name = "x", monitor = { id = "a2" } })
  t.eq(ids(state), { "b1" })
end)

t.test("abilities seen are kept by name in their order until the connection ends", function()
  local m, state = begin()
  t.eq(state.abilitiesSeen, {})
  m.receive("Char.Abilities.Add", fixtures["Char.Abilities.Add"])
  m.receive("Char.Cooldowns.Add", fixtures["Char.Cooldowns.Add"])
  m.receive("Char.Abilities.Remove", fixtures["Char.Abilities.Remove"])
  m.receive("Char.Abilities.Add", fixtures["Char.Abilities.Add"])
  m.receive("Char.Abilities.Add", { monitor = { id = "a1", expires = 5 } })
  t.eq(state.abilitiesSeen, { "ironmind", "crystalshaping" })
  m.disconnect()
  t.eq(state.abilitiesSeen, {})
end)

t.test("a first empty answer about effects, training and gains is news", function()
  local m, state = begin()
  for topic, message in pairs({ effects = "Char.Defenses.List", training = "Char.Training.List",
    gains = "Char.Session.Training" }) do
    local calls = heard(topic)
    t.ok(not state.told[topic], topic)
    m.receive(message, {})
    t.ok(state.told[topic], topic)
    t.eq(#calls, 1, topic)
    m.receive(message, {})
    t.eq(#calls, 1, topic)
  end
  m.disconnect()
  t.eq(state.told, {})
end)

t.test("a cooldown runs out on its own, raising effects once, and the timer then stops", function()
  local m, state = begin()
  m.receive("Char.Cooldowns.Add", { name = "shape", cooldown = { id = "c1", duration = 9, remaining = 5 } })
  t.eq(state.effects, { { id = "c1", name = "shape", kind = "cooldown", ends = 1700000005, warn = false } })
  local calls = heard("effects")
  m.advance(4)
  t.eq(#calls, 0)
  m.advance(2)
  t.eq(state.effects, {})
  t.eq(#calls, 1)
  t.eq(m.timerCount(), 0)
  m.receive("Char.Cooldowns.Add", { name = "shape", cooldown = { id = "c1", duration = 9, remaining = 9 } })
  t.eq(m.timerCount(), 1)
  m.receive("Char.Cooldowns.Add", {})
  t.eq(state.effects, {})
  t.eq(m.timerCount(), 0)
end)

t.test("the countdown goes on after a second start, and stops with the state", function()
  local m, state = begin()
  local function cool()
    m.receive("Char.Cooldowns.Add", { name = "shape", cooldown = { id = "c1", duration = 5, remaining = 5 } })
  end
  cool()
  state.start()
  t.eq(m.timerCount(), 1)
  m.advance(6)
  t.eq(state.effects, {})
  cool()
  state.stop()
  t.eq(m.timerCount(), 0)
  state.start()
  m.disconnect()
  t.eq(state.effects, {})
  t.eq(m.timerCount(), 0)
end)

t.test("only the game ends an ability, which may outlive the end it first gave", function()
  local m, state = begin()
  m.receive("Char.Abilities.Add", ability("a1", 5, "light"))
  m.receive("Char.Buffs.Add", harm("b1", 5))
  m.receive("Char.Afflictions.Add", harm("f1", 5))
  t.eq(m.timerCount(), 0)
  local calls = heard("effects")
  m.advance(60)
  t.eq(ids(state), { "f1", "b1", "a1" })
  t.eq(state.effects[3].ends, 1700000005)
  t.eq(#calls, 0)
  m.receive("Char.Abilities.Remove", { name = "light", monitor = { id = "a1" } })
  t.eq(ids(state), { "f1", "b1" })
end)

t.test("a timed defense stays one row of one kind until the game removes it", function()
  local m, state = begin()
  m.receive("Char.Defenses.Add", defense("m1", "ironmind"))
  m.receive("Char.Abilities.Add", ability("m1", 12, "ironmind"))
  local calls = heard("effects")
  m.advance(13)
  t.eq(column(state.effects, "kind"), { "ability" })
  t.eq(#calls, 0)
  m.receive("Char.Defenses.Remove", { id = "m1", name = "ironmind" })
  m.receive("Char.Abilities.Remove", { name = "ironmind", monitor = { id = "m1" } })
  t.eq(state.effects, {})
  t.eq(#calls, 1)
end)

t.test("Abilities.Update warns, and a known affliction is replaced in its place", function()
  local m, state = begin()
  m.receive("Char.Abilities.Add", ability("a1"))
  local before = state.effects
  m.receive("Char.Abilities.Update", { name = "x", monitor = { id = "a1", warn = 1 } })
  t.eq(state.effects[1].warn, true)
  t.eq(state.effects[1].ends, 1700000030)
  t.eq(before[1].warn, false)
  m.receive("Char.Abilities.Update", { name = "x", monitor = { id = "nobody", warn = 1 } })
  t.eq(#state.effects, 1)
  m.receive("Char.Afflictions.List", { harm("f1"), harm("f2") })
  m.receive("Char.Afflictions.Add", harm("f1", 9, "worse"))
  t.eq(ids(state), { "f1", "f2", "a1" })
  t.eq(state.effects[1].name, "worse")
end)

t.test("Resistances.Remove drops the resistance and asks what is left", function()
  local m, state = begin()
  m.receive("Char.Resistances.List", fixtures["Char.Resistances.List"])
  t.eq(state.resists, { { name = "Fire", desc = "very competent" }, { name = "Physical", desc = "above average" } })
  m.receive("Char.Resistances.Add", fixtures["Char.Resistances.Add"])
  m.receive("Char.Resistances.Update", fixtures["Char.Resistances.Update"])
  t.eq(state.resists[3], { name = "Cold", desc = "quite competent" })
  m.receive("Char.Resistances.Remove", fixtures["Char.Resistances.Remove"])
  t.eq(column(state.resists, "name"), { "Physical", "Cold" })
  t.eq(m.gmcpSent[#m.gmcpSent], "Char.Resistances.List")
end)

t.test("a burst of Resistances.Remove asks at once, and once more when two seconds close", function()
  local m = begin()
  local function asked()
    local n = 0
    for _, message in ipairs(m.gmcpSent) do
      n = n + (message == "Char.Resistances.List" and 1 or 0)
    end
    return n
  end
  local function remove()
    m.receive("Char.Resistances.Remove", "resist_fire")
  end
  remove()
  t.eq(asked(), 1)
  for _ = 1, 7 do
    remove()
  end
  m.advance(1)
  t.eq(asked(), 1)
  m.advance(1)
  t.eq(asked(), 2)
  t.eq(m.timerCount(), 0)
  m.advance(10)
  t.eq(asked(), 2)
  remove()
  t.eq(asked(), 3)
  m.advance(10)
  t.eq(asked(), 3)
end)

t.test("a stop or a disconnect leaves no resistance request waiting", function()
  local m, state = begin()
  for _, leave in ipairs({ state.stop, m.disconnect }) do
    m.connect()
    state.start()
    m.receive("Char.Resistances.Remove", "resist_fire")
    m.receive("Char.Resistances.Remove", "resist_cold")
    local sent = #m.gmcpSent
    leave()
    t.eq(m.timerCount(), 0)
    m.advance(5)
    t.eq(#m.gmcpSent, sent)
    m.connect()
    state.start()
    sent = #m.gmcpSent
    m.receive("Char.Resistances.Remove", "resist_fire")
    t.eq(m.gmcpSent[sent + 1], "Char.Resistances.List")
    state.stop()
  end
end)

local function channels(...)
  local made = {}
  for _, name in ipairs({ ... }) do
    made[#made + 1] = { name = name, caption = name .. " channel", command = name }
  end
  return made
end

local function say(m, channel, talker, words)
  m.receive("Comm.Channel.Text", { channel = channel, talker = talker or "mortalone", text = words or "hello" })
end

local function guilded(m, guild)
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { class = guild }))
end

-- The tabs a line on this channel is added to.
local function tabs(m, channel)
  local calls = heard("chat")
  say(m, channel)
  return column(calls, 1)
end

t.test("a line goes to all and to the tab of its channel", function()
  local m = begin()
  t.eq(tabs(m, "Tell"), { "all", "tells" })
  t.eq(tabs(m, "Local"), { "all", "local" })
  t.eq(tabs(m, "Party"), { "all", "party" })
  t.eq(tabs(m, "&anything"), { "all", "clan" })
  t.eq(tabs(m, "Clan"), { "all", "clan" })
  t.eq(tabs(m, "Shout"), { "all" })
end)

t.test("the guild's own channel goes to the guild tab", function()
  local m, state = begin()
  m.receive("Comm.Channel.List", channels("chat", "druid", "kingdom"))
  guilded(m, "druid")
  t.eq(tabs(m, "druid"), { "all", "guild" })
  t.eq(state.chat.guild[1].command, "druid")
  t.eq(tabs(m, "kingdom"), { "all" })
  t.eq(tabs(m, "chat"), { "all" })
end)

t.test("each guild's channels are those that begin with its word", function()
  local m = begin()
  m.receive("Comm.Channel.List",
    channels("psionicist", "fighter", "fighterofc", "thiefgec", "necrocouncil", "mage"))
  for _, pair in ipairs({ { "psionicist", "psionicist" }, { "fighterofc", "fighter" }, { "thiefgec", "thief" },
    { "necrocouncil", "necromancer" } }) do
    guilded(m, pair[2])
    t.eq(tabs(m, pair[1]), { "all", "guild" }, pair[1])
  end
  guilded(m, "mage")
  t.eq(tabs(m, "fighter"), { "all" })
  guilded(m, "Adventurer")
  t.eq(tabs(m, "mage"), { "all" })
end)

t.test("a line holds its time, channel, talker, text and command", function()
  local m, state = begin()
  m.receive("Comm.Channel.List", fixtures["Comm.Channel.List"])
  t.eq(state.channels[1], fixtures["Comm.Channel.List"][1])
  local calls = heard("chat")
  say(m, "auction", "mortalone", "a sword")
  t.eq(calls[1][2],
    { time = 1700000000, channel = "auction", who = "Mortalone", text = "a sword", command = "auction" })
  say(m, "Tell", 0)
  say(m, "Party", "")
  t.eq(state.chat.tells[1].who, nil)
  t.eq(state.chat.tells[1].command, nil)
  t.eq(state.chat.party[1].who, nil)
  m.receive("Comm.Channel.Text", { channel = "chat", talker = "x" })
  t.eq(#state.chat.all, 3)
end)

t.test("a clan's and the party's lines have the command that answers them", function()
  local m, state = begin()
  local function command(channel, talker, words)
    say(m, channel, talker, words)
    local line = state.chat.all[#state.chat.all]
    return { line.command, line.who }
  end
  t.eq(command("&owls", "mira", "/*owls*/ Mira: hello"), { "&owls", "Mira" })
  t.eq(command("&night_owls-2", "mira", "/*night_owls-2*/ Mira: hello"), { "&night_owls-2", "Mira" })
  t.eq(command("&owls;;quit", "mira", "/*owls;;quit*/ Mira: hello"), { nil, "Mira" })
  t.eq(command("&", "mira", "/**/ Mira: hello"), { nil, "Mira" })
  t.eq(command("&owls", "", "/*owls*/ Mira resigns the clan! Mira resigns the clan!"), {})
  t.eq(command("&owls", "&owls notice", "/*owls*/ &owls notice  Mira has joined"), { nil, "&owls notice" })
  t.eq(command("Party", "", "[Party: Mira] hello"), { "party say", "Mira" })
  t.eq(command("Party", "", "[Party] Mira waves."), { "party say", "Mira" })
  t.eq(command("Party", "", "[Party: Notice] The party is disbanded."), {})
end)

t.test("a tab keeps the newest 500 lines", function()
  local m, state = begin()
  for i = 1, 501 do
    say(m, "Tell", "bob", "line " .. i)
  end
  t.eq(#state.chat.all, 500)
  t.eq(#state.chat.tells, 500)
  t.eq(state.chat.all[1].text, "line 2")
  t.eq(state.chat.all[500].text, "line 501")
end)

local function named(m, message, name)
  m.receive(message, t.copy(fixtures[message], { name = name }))
end

t.test("chat stays through a lost connection, a goodbye and the scripts run again", function()
  local m, state = begin()
  named(m, "Char.Name", "Copilot")
  say(m, "Tell", "bob", "kept")
  local calls = heard("chat")
  m.receive("Core.Goodbye", "bye")
  m.disconnect()
  state.start()
  m.loadScripts()
  state.start()
  t.eq(column(state.chat.tells, "text"), { "kept" })
  t.eq(#calls, 0)
  m.connect()
  state.start()
  m.loadScripts()
  state.start()
  named(m, "Char.Name", "Copilot")
  named(m, "Char.Status", "Copilot")
  t.eq(column(state.chat.all, "text"), { "kept" })
  t.eq(#calls, 0)
  m.disconnect()
  m.loadScripts()
  state.start()
  m.connect()
  named(m, "Char.Name", "Other")
  t.eq(state.chat.all, {})
end)

t.test("a line before the name is kept when the same character comes back", function()
  local m, state = begin()
  named(m, "Char.Status", "Copilot")
  say(m, "Tell", "bob", "old")
  m.disconnect()
  m.connect()
  say(m, "Tell", "bob", "early")
  named(m, "Char.Name", "Copilot")
  t.eq(column(state.chat.all, "text"), { "old", "early" })
end)

t.test("another character's name clears the chat, whichever message brings it", function()
  for _, message in ipairs({ "Char.Name", "Char.Status" }) do
    local m, state = begin()
    named(m, "Char.Name", "Copilot")
    say(m, "Tell", "bob", "old")
    m.disconnect()
    m.connect()
    local calls = heard("chat")
    named(m, message, "Other")
    t.eq(state.chat, { all = {}, guild = {}, clan = {}, tells = {}, ["local"] = {}, party = {} }, message)
    t.eq(calls, { {} }, message)
    say(m, "Tell", "bob", "new")
    named(m, "Char.Name", "Other")
    named(m, "Char.Status", "Other")
    t.eq(column(state.chat.all, "text"), { "new" }, message)
  end
end)

t.test("members lists who is on each channel", function()
  local m, state = begin()
  local calls = heard("channels")
  m.receive("Comm.Channel.Players", { { name = "zed", channels = { "chat" } },
    { name = "amy", channels = { "chat", "mort" } } })
  t.eq(state.members, { chat = { "amy", "zed" }, mort = { "amy" } })
  t.eq(#calls, 1)
end)

t.test("Game.Info is a moment each time it comes, and is not replayed by a clear", function()
  local m = begin()
  local calls = heard("moment")
  m.receive("Game.Info", { event = "level" })
  m.receive("Game.Info", { event = "level" })
  m.receive("Game.Info", { event = "" })
  m.disconnect()
  t.eq(calls, { { "level" }, { "level" } })
end)

local function player(name, level, changes)
  return t.copy({ name = name, level = level, race = "elf", guild = "mage", gender = "female", coder = 0, afk = 0,
    opt_in_pk = 0, exprate_hour = 5 }, changes or {})
end

t.test("players are sorted by staff, level and name, and guild none is no guild", function()
  local m, state = begin()
  m.receive("Game.Players.List", {
    player("zed", 40), player("amy", 40, { guild = "none", afk = 1, opt_in_pk = 1 }), player("bo", 90),
    player("cody", 1, { coder = 100 }),
  })
  t.eq(column(state.players, "name"), { "cody", "bo", "amy", "zed" })
  t.eq(state.players[3],
    { name = "amy", race = "elf", level = 40, gender = "female", staff = false, away = true, pk = true })
  t.eq(state.players[1].staff, true)
  local calls = heard("players")
  local same = {}
  for _, entry in ipairs({ player("cody", 1, { coder = 100 }), player("bo", 90), player("zed", 40),
    player("amy", 40, { guild = "none", afk = 1, opt_in_pk = 1, exprate_hour = 9 }) }) do
    same[#same + 1] = entry
  end
  m.receive("Game.Players.List", same)
  t.eq(#calls, 0)
end)

t.test("player() asks once in ten seconds", function()
  local m, state = begin()
  m.receive("Char.Name", fixtures["Char.Name"])
  m.gmcpSent[1] = nil
  t.eq(state.player("Bob"), nil)
  state.player("bob")
  m.advance(9)
  state.player("bob")
  t.eq(m.gmcpSent, { 'Game.Players.Info "bob"' })
  m.advance(1)
  state.player("bob")
  t.eq(#m.gmcpSent, 2)
  state.player("amy")
  t.eq(#m.gmcpSent, 3)
  state.player(nil)
  state.player("")
  t.eq(#m.gmcpSent, 3)
end)

t.test("player details are kept and announced when they arrive", function()
  local m, state = begin()
  local calls = heard("player")
  state.player("mortaltwo")
  local reply = t.copy(fixtures["Game.Players.Info"], { guild = "bard", clan = "c1", clan_name = "Wolves",
    clan_leader = 1, deity = "Ra", top_rankings = { sword = 2, axe = 1 },
    top_sailing = { { route = "North", rank = 1, num = 3 } }, kingdom = "Chios", noble_title = "Baroness" })
  m.receive("Game.Players.Info", reply)
  t.eq(calls, { { "mortaltwo" } })
  t.eq(state.player("Mortaltwo"), {
    name = "mortaltwo", race = "human", guild = "bard", level = 1, gender = "female", staff = false, away = false,
    pk = false, alignment = "Neutral", age = "58s", clan = "c1", clanName = "Wolves", clanLeader = true,
    deity = "Ra", rankings = { { skill = "axe", rank = 1 }, { skill = "sword", rank = 2 } },
    sailing = { { route = "North", rank = 1, num = 3 } }, kingdoms = { "Chios" }, nobleTitle = "Baroness",
  })
  m.receive("Game.Players.Info", reply)
  t.eq(#calls, 1)
end)

t.test("whoever a list or an answer named was met, and a new sign-in forgets them", function()
  local m = begin()
  local told = 0
  StickMUD.bus.on("players", "test", function() told = told + 1 end)
  m.receive("Game.Players.List", {})
  t.eq({ told, StickMUD.state.told.players }, { 1, true }, "nobody at all is an answer too")
  m.receive("Game.Players.List", { { name = "Amy", level = 1 } })
  m.receive("Game.Players.List", {})
  m.receive("Game.Players.Info", { name = "bob", level = 1 })
  t.eq(StickMUD.state.met, { amy = true, bob = true })
  m.disconnect()
  t.eq(StickMUD.state.met, {})
end)

t.test("a list ends what was known of those it leaves out, and of those it names again", function()
  local m, state = begin()
  m.receive("Char.Name", fixtures["Char.Name"])
  for _, name in ipairs({ "amy", "bob" }) do
    state.player(name)
    m.receive("Game.Players.Info", { name = name, level = 1 })
  end
  state.player("cid")
  m.receive("Game.Players.Info", {})
  state.player("dan")
  local calls, before = heard("player"), #m.gmcpSent
  m.receive("Game.Players.List", { { name = "Amy", level = 1 } })
  t.eq({ state.details.amy.level, state.details.bob, state.details.cid }, { 1, nil, { name = "cid", missing = true } })
  t.eq(calls, { { "bob" } })
  m.receive("Game.Players.List", { { name = "Amy", level = 1 }, { name = "cid", level = 1 } })
  t.eq(state.details.cid, nil)
  t.eq(#m.gmcpSent, before)
  for _, name in ipairs({ "amy", "bob", "cid", "dan" }) do
    state.player(name)
  end
  t.eq(#m.gmcpSent, before + 2, "Bob and Cid may be asked for at once, the others were just now")
end)

t.test("an empty reply marks the player that was asked for as missing", function()
  local m, state = begin()
  m.receive("Char.Name", fixtures["Char.Name"])
  state.player("bob")
  state.player("amy")
  local calls = heard("player")
  m.receive("Game.Players.Info", {})
  m.receive("Game.Players.Info", {})
  m.receive("Game.Players.Info", {})
  t.eq(calls, { { "bob" }, { "amy" } })
  t.eq(state.player("bob"), { name = "bob", missing = true })
  t.eq(state.player("amy").missing, true)
end)

t.test("a request never answered is forgotten, so a later empty reply names the right player", function()
  local m, state = begin()
  m.receive("Char.Name", fixtures["Char.Name"])
  state.player("silent")
  m.advance(11)
  state.player("bob")
  m.receive("Game.Players.Info", {})
  t.eq(state.player("bob"), { name = "bob", missing = true })
  t.eq(state.player("silent"), nil)
end)

t.test("a request forgotten while it waits takes no empty reply", function()
  local m, state = begin()
  m.receive("Char.Name", fixtures["Char.Name"])
  state.player("silent")
  m.advance(11)
  local calls = heard("player")
  m.receive("Game.Players.Info", {})
  t.eq(#calls, 0)
end)

t.test("a group is a party, and an empty text is none", function()
  local m, state = begin()
  t.eq(state.party, nil)
  local calls = heard("party")
  m.receive("Group", fixtures["Group"])
  t.eq(state.party.leader, "mortalone")
  t.eq(state.party.name, nil)
  t.eq(state.party.members[2],
    { name = "mortaltwo", level = 1, here = true, hp = 60, maxhp = 60, sp = 0, maxsp = 60, fp = 0, maxfp = 60 })
  m.receive("Group", fixtures["Group"])
  t.eq(#calls, 1)
  m.receive("Group", "")
  t.eq(state.party, nil)
  t.eq(#calls, 2)
  m.receive("Group", fixtures["Group"])
  m.disconnect()
  t.eq(state.party, nil)
end)

local function active(id, changes)
  return t.copy({ id = id, name = id .. " name", type = 2, start_time = 1700000000, end_time = 1700003600 },
    changes or {})
end

t.test("an end time of 0 is no end, and the incentive is not a running event", function()
  local m, state = begin()
  m.receive("Game.Events.Active", { active("A", { end_time = 0 }), active("PLRINCENTIVE"), active("B") })
  t.eq(column(state.events.active, "id"), { "A", "B" })
  t.eq(state.events.active[1], { id = "A", name = "A name", type = 2, starts = 1700000000 })
  t.eq(state.events.active[2].ends, 1700003600)
  m.receive("Game.Events.Start", active("PLRINCENTIVE"))
  t.eq(#state.events.active, 2)
end)

t.test("Start adds an event once, and End takes it and its progress away", function()
  local m, state = begin()
  local calls = heard("events")
  m.receive("Game.Events.Start", fixtures["Game.Events.Start"])
  local sent = state.events
  m.receive("Game.Events.Start", t.copy(fixtures["Game.Events.Start"], { end_time = 0 }))
  t.eq(#state.events.active, 1)
  t.eq(state.events.active[1].ends, 1797833827)
  t.eq(#calls, 1)
  m.receive("Game.Events.Target", { event_id = "ENHANCEDEXP", target = { name = "x", area = "y" } })
  m.receive("Char.Events.Session", { { event_id = "ENHANCEDEXP", kills = 2 } })
  m.receive("Game.Events.End", { id = "ENHANCEDEXP", name = "n", type = 1 })
  t.eq({ state.events.active, state.events.targets, state.events.session }, { {}, {}, {} })
  t.eq(#sent.active, 1)
end)

t.test("the first list of what is running is news, also when nothing is", function()
  local m, state = begin()
  local calls = heard("events")
  m.receive("Game.Events.Upcoming", {})
  t.eq({ #calls, state.told.events }, { 0 })
  m.receive("Game.Events.Active", {})
  t.eq({ #calls, state.told.events }, { 1, true })
  m.receive("Game.Events.Active", {})
  t.eq(#calls, 1)
  m.disconnect()
  t.eq(state.told.events, nil)
end)

t.test("the game sends the start of an event as it happens, so it tells how far the computer's clock is off", function()
  local m, state = begin()
  t.eq(state.gameTime(), 1700000000)
  m.receive("Game.Events.Active", { active("A", { start_time = 1699999000, end_time = 1700000500 }) })
  t.eq({ state.gameTime(), state.events.unsure }, { 1700000000 })
  m.receive("Game.Events.Start", active("B", { start_time = 1700007200, end_time = 1700009000 }))
  t.eq({ state.gameTime(), state.events.unsure }, { 1700007200 })
  m.advance(3)
  m.receive("Game.Events.Start", active("B", { start_time = 1700007200, end_time = 1700009000 }))
  t.eq(state.gameTime(), 1700007203, "the second word of one start is late")
  -- Lists that agree, or are some seconds off, change nothing.
  m.receive("Game.Events.Active", { active("B", { start_time = 1700007200, end_time = 1700009000 }),
    active("C", { start_time = 1700001000, end_time = 1700007150 }) })
  m.receive("Game.Events.Upcoming", { { event_id = "D", start_time = 1700009000 } })
  t.eq({ state.gameTime(), state.events.unsure }, { 1700007203 })
  m.disconnect()
  t.eq(state.gameTime(), 1700000003)
end)

t.test("a computer's clock that is put right is believed again with the next list", function()
  -- By how much the clock was wrong: the game was that far ahead.
  for _, by in ipairs({ 32400, -32400 }) do
    local m, state = begin()
    m.receive("Game.Events.Start", active("A", { start_time = 1700000000 + by, end_time = 1700001800 + by }))
    t.eq(state.gameTime(), 1700000000 + by)
    m.advance(10)
    m.setClock(by)
    m.receive("Game.Events.Active", { active("A", { start_time = 1700000000 + by, end_time = 1700001800 + by }) })
    t.eq({ state.gameTime() - by, state.events.unsure }, { 1700000010 })
  end
end)

t.test("a clock that was found wrong is believed again when a list says that it is right", function()
  for _, by in ipairs({ 32400, -32400 }) do
    local m, state = begin()
    local running = { active("A", { start_time = 1699999000 + by, end_time = 1700001800 + by }) }
    m.receive("Game.Events.Active", running)
    t.eq(state.events.unsure, true)
    m.receive("Game.Events.Active", running)
    t.eq(state.events.unsure, true, "nothing was put right")
    m.setClock(by)
    m.receive("Game.Events.Active", running)
    t.eq(state.events.unsure, nil)
    -- What is to come tells it as well, where the clock was behind.
    m.setClock(-by)
    m.receive("Game.Events.Active", running)
    t.eq(state.events.unsure, true, "and it can go wrong again")
  end
  local m, state = begin()
  m.receive("Game.Events.Active", { active("A", { start_time = 1700032400, end_time = 0 }) })
  m.setClock(32500)
  m.receive("Game.Events.Upcoming", { { event_id = "D", start_time = 1700034000 } })
  t.eq(state.events.unsure, nil)
end)

t.test("a hunt's target tells the game's time too", function()
  local m, state = begin()
  m.receive("Game.Events.Target", { event_id = "SOLOHUNT", target = { name = "Belt", area = "Chios", area_id = 3,
    announced_at = 1699990000, time_limit = 900, time_remaining = 600 } })
  t.eq(state.gameTime(), 1699990300)
  -- One that ran out has nothing left at any time.
  m.advance(10)
  m.receive("Game.Events.Target", { event_id = "SOLOHUNT", target = { name = "Belt", area = "Chios", area_id = 3,
    announced_at = 1699990000, time_limit = 900, time_remaining = 0 } })
  t.eq(state.gameTime(), 1699990310)
end)

t.test("what is running and what is to come tell when the computer's clock cannot be right", function()
  local now = 1700000000
  local function told(running, coming)
    local m, state = begin()
    m.receive("Game.Events.Active", running)
    m.receive("Game.Events.Upcoming", coming)
    return state.events.unsure or false
  end
  local function soon(starts)
    return { event_id = "SOLOHUNT", event_name = "Solo Hunt", event_type = 4, start_time = starts, end_time = 0,
      description = "" }
  end
  t.eq(told({ active("A", { start_time = now + 50, end_time = now + 3600 }) }, {}), false, "less than a minute")
  t.eq(told({ active("A", { start_time = now + 70, end_time = now + 3600 }) }, {}), true, "begun in the future")
  t.eq(told({ active("A", { start_time = now - 9000, end_time = now - 50 }) }, {}), false)
  t.eq(told({ active("A", { start_time = now - 9000, end_time = now - 70 }) }, {}), true, "over and still running")
  t.eq(told({}, { soon(now - 50) }), false)
  t.eq(told({}, { soon(now - 70) }), true, "to come, and in the past")
  t.eq(told({ active("A", { start_time = 0, end_time = 0 }) }, { soon(0) }), false)
end)

t.test("a clock found wrong stays so when a later list alone would not show it", function()
  local m, state = begin()
  m.receive("Game.Events.Active", { active("A", { start_time = 1700007200, end_time = 0 }) })
  t.eq(state.events.unsure, true)
  m.receive("Game.Events.Active", {})
  t.eq(state.events.unsure, true)
  m.disconnect()
  m.receive("Game.Events.Active", {})
  t.eq(state.events.unsure, nil)
end)

t.test("an end before the start is the last run's, whatever the computer's clock says", function()
  local m, state = begin()
  m.receive("Game.Events.Start", active("A", { start_time = 1700007200, end_time = 1700000100 }))
  t.eq(state.events.active[1].ends, nil)
  m.receive("Game.Events.Start", active("B", { start_time = 1699000000, end_time = 1699003600 }))
  t.eq(state.events.active[2].ends, 1699003600)
end)

t.test("an upcoming event's event_id and event_name are its id and name", function()
  local m, state = begin()
  m.receive("Game.Events.Upcoming", fixtures["Game.Events.Upcoming"])
  t.eq(state.events.upcoming, { { id = "SOLOHUNT", name = "Solo Hunt", type = 4, starts = 1798160400 } })
end)

t.test("a target is kept under its event, with the time left as an end", function()
  local m, state = begin()
  m.receive("Game.Events.Target", fixtures["Game.Events.Target"])
  t.eq(state.events.targets.SOLOHUNT, { name = "Black leather belt", area = "Forest South of Tristeza",
    areaId = 29, teaser = "The mystical device hums... another target will be revealed soon.",
    ends = 1700000900 })
end)

t.test("Sail the World keeps top.entries, and every other event top.leaderboard", function()
  local m, state = begin()
  local entries = { { rank = 1, name = "Amy", ship = "Gull", course = "a,b", duration = 90 } }
  m.receive("Game.Events.Active", {
    active("SAILTHEWORLD", { top = { entries = entries } }), fixtures["Game.Events.Active"][1],
    active("EMPTY", { top = { leaderboard = "" } }),
  })
  t.eq(state.events.active[1].top, { entries = entries })
  t.eq(state.events.active[2].top, fixtures["Game.Events.Active"][1].top)
  t.eq(state.events.active[3].top, { leaderboard = {} })
end)

t.test("the session is the whole list by event, and Sail the World's entry has no id of its own", function()
  local m, state = begin()
  m.receive("Char.Events.Session", fixtures["Char.Events.Session"])
  t.eq(state.events.session.ZOMBIEAPOC, fixtures["Char.Events.Session"][1])
  t.eq(state.events.session.PLRINCENTIVE.next_milestone, 1)
  m.receive("Char.Events.Session", { { best_ship = "Gull", best_duration = 90, best_course = "a,b" } })
  t.eq(state.events.session, { SAILTHEWORLD = { best_ship = "Gull", best_duration = 90, best_course = "a,b" } })
end)

t.test("the raid's and the boss's entries have no id either", function()
  local m, state = begin()
  local raid = { damage = 1200, spawn_kills = 3, rank = 2, killed_ebonflow = 0 }
  local boss = { boss_defeated = "", points = 0 }
  m.receive("Char.Events.Session", { raid, boss, {}, { rank = 1 } })
  t.eq(state.events.session, { EBONFLOWRAID = raid, SOLOBOSS = boss })
end)

t.test("a target comes with the progress after a reconnect, when the game does not send it again", function()
  local m, state = begin()
  m.receive("Char.Events.Session", {
    { event_id = "SOLOHUNT", event_name = "Solo Hunt", treasures_found = 1, rank = 1, total_participants = 3,
      current_treasure = { name = "Silver ring", area = "Chios", area_id = 12, time_remaining = 300 } },
    { current_boss = "skeletor", current_area = "Tristeza", boss_defeated = "", points = 0 },
  })
  t.eq(state.events.targets, {
    SOLOHUNT = { name = "Silver ring", area = "Chios", areaId = 12, ends = 1700000300 },
    SOLOBOSS = { name = "Skeletor", area = "Tristeza" },
  })
  -- The same one keeps what its own message said of it.
  m.receive("Game.Events.Target", { event_id = "SOLOBOSS", target = { name = "Skeletor", area = "Tristeza",
    area_id = 4, teaser_next = "Soon." } })
  m.receive("Char.Events.Session", {
    { current_boss = "Skeletor", current_area = "Tristeza", boss_defeated = "", points = 0 } })
  t.eq(state.events.targets.SOLOBOSS, { name = "Skeletor", area = "Tristeza", areaId = 4, teaser = "Soon." })
  m.receive("Game.Events.Target", { event_id = "SOLOBOSS", target = { name = "queen ant", area = "Chios",
    area_id = 5 } })
  t.eq(state.events.targets.SOLOBOSS.name, "Queen ant", "the game has bosses in small letters")
  -- No boss is out now. The hunt is not in this list, so nothing is known against its target.
  m.receive("Char.Events.Session", { { boss_defeated = "Skeletor", points = 40 } })
  t.eq(column({ state.events.targets.SOLOHUNT, state.events.targets.SOLOBOSS }, "name"), { "Silver ring" })
end)

t.test("a skill's dotted name is its path, and its percent a number", function()
  local m, state = begin()
  m.receive("Char.Training.List", {
    { skill = "combat.melee.sword", name = "Sword", rank = "Good (+2)", percent = "47.73%", active = "Yes" },
    { skill = "combat", name = "Combat", rank = "Fair", percent = "0.00%", active = "No" },
  })
  t.eq(state.training, {
    { path = { "combat" }, name = "Combat", rank = "Fair", percent = 0, active = false },
    { path = { "combat", "melee", "sword" }, name = "Sword", rank = "Good (+2)", percent = 47.73, active = true },
  })
  m.receive("Char.Session.Training", fixtures["Char.Session.Training"])
  t.eq(state.gains, { { name = "Ironmind", percent = 0.37 }, { name = "Psionic", percent = 0.33 } })
end)

t.test("help is by category, and a guild page is asked for and announced", function()
  local m, state = begin()
  local help, pages = heard("help"), heard("guildPage")
  m.receive("Char.Help.List", fixtures["Char.Help.List"])
  m.receive("Char.Guild.Help.List", fixtures["Char.Guild.Help.List"])
  t.eq(state.help, {
    { category = "communication", pages = { "allow", "ask" } },
    { category = "guilds", pages = { "bards", "demote" } },
  })
  t.eq(column(state.guildHelp, "category"), { "commands", "general" })
  t.eq(#help, 2)
  state.guildPage("piano")
  t.eq(m.gmcpSent[#m.gmcpSent], 'Char.Guild.Help.Info "piano"')
  m.receive("Char.Guild.Help.Info", fixtures["Char.Guild.Help.Info"])
  t.eq(pages, { { { topic = "piano", text = fixtures["Char.Guild.Help.Info"].info } } })
  local sent = #m.gmcpSent
  state.guildPage(nil)
  t.eq(#m.gmcpSent, sent)
end)

local function listRequests(m)
  local made = {}
  for _, message in ipairs(m.gmcpSent) do
    if message == "Comm.Channel.List" or message == "Char.Guild.Help.List" then
      made[#made + 1] = message
    end
  end
  return made
end

t.test("a new guild in mid-session asks for the channels and guild help once", function()
  local m, state = begin()
  guilded(m, "mage")
  guilded(m, "mage")
  t.eq(listRequests(m), {})
  m.receive("Char.Guild.Help.List", fixtures["Char.Guild.Help.List"])
  local calls = heard("help")
  guilded(m, "Adventurer")
  t.eq(state.guildHelp, {})
  t.eq(#calls, 1)
  t.eq(listRequests(m), { "Comm.Channel.List", "Char.Guild.Help.List" })
  guilded(m, "Adventurer")
  t.eq(#listRequests(m), 2)
  guilded(m, "druid")
  t.eq(#listRequests(m), 4)
end)

t.test("a disconnect and the next session's first status ask for nothing", function()
  local m = begin()
  guilded(m, "mage")
  m.disconnect()
  m.connect()
  guilded(m, "druid")
  t.eq(listRequests(m), {})
  m.receive("Core.Goodbye", "bye")
  guilded(m, "bard")
  t.eq(listRequests(m), {})
end)

local function emptied(value)
  if type(value) ~= "table" then
    return value
  end
  if value[1] ~= nil or next(value) == nil then
    return ""
  end
  local made = {}
  for key, inner in pairs(value) do
    made[key] = emptied(inner)
  end
  return made
end

t.test("every fixture is received without error, then again with every list empty", function()
  local m, state = begin()
  local messages = {}
  for name in pairs(fixtures) do
    if name:find(".", 1, true) or name == "Group" then
      messages[#messages + 1] = name
    end
  end
  table.sort(messages)
  for _, name in ipairs(messages) do
    m.receive(name, fixtures[name])
  end
  m.receive("Game.Players.List", fixtures.players60)
  for _, effect in ipairs(fixtures.effects20) do
    m.receive("Char.Abilities.Add", effect)
  end
  t.eq(#state.players, 60)
  t.ok(#state.effects >= 20)
  for _, name in ipairs(messages) do
    m.receive(name, emptied(fixtures[name]))
  end
  m.advance(400)
  t.eq(m.debug, {})
end)

t.test("a body of a wrong type gives the empty result", function()
  local m, state = begin()
  local names = {
    "Char.Abilities.Add", "Char.Abilities.Remove", "Char.Abilities.Update", "Char.Cooldowns.Add",
    "Char.Resistances.List", "Char.Resistances.Add", "Char.Resistances.Update", "Char.Resistances.Remove",
    "Char.Defenses.List", "Char.Defenses.Add", "Char.Defenses.Remove", "Char.Afflictions.List",
    "Char.Afflictions.Add", "Char.Afflictions.Remove", "Char.Buffs.List", "Char.Buffs.Add", "Char.Buffs.Remove",
    "Comm.Channel.List", "Comm.Channel.Players", "Comm.Channel.Text", "Game.Info", "Game.Players.List",
    "Game.Players.Info", "Group", "Game.Events.Active", "Game.Events.Upcoming", "Game.Events.Start",
    "Game.Events.End", "Game.Events.Target", "Char.Events.Session", "Char.Training.List", "Char.Session.Training",
    "Char.Help.List", "Char.Guild.Help.List", "Char.Guild.Help.Info",
  }
  local odd = { 7, "text", { 1, true, "x" }, { id = {}, name = 5, monitor = "x", members = "x", target = 3 } }
  for _, body in ipairs(odd) do
    for _, name in ipairs(names) do
      if name ~= "Char.Resistances.Remove" or type(body) ~= "string" then
        m.receive(name, body)
      end
    end
  end
  t.eq(state.effects, {})
  t.eq(state.resists, {})
  t.eq(state.players, {})
  t.eq(state.party, nil)
  t.eq(state.events, { active = {}, upcoming = {}, targets = {}, session = {} })
  t.eq(state.training, {})
  t.eq(state.gains, {})
  t.eq(state.chat.all, {})
end)
