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
    { time = 1700000000, channel = "auction", who = "Mortalone", text = "a sword", command = "auction", game = {} })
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

t.test("a line holds the channel's tag, when the game sends one that fits", function()
  local m, state = begin()
  local function heardTag(channel, talker, words, tag)
    m.receive("Comm.Channel.Text", { channel = channel, talker = talker, text = words, tag = tag })
    return state.chat.all[#state.chat.all].tag
  end
  t.eq(heardTag("newbie", "tam", "[Newbie Tam] hi", { "[Newbie ", "]" }), { before = "[Newbie ", after = "]" })
  t.eq(heardTag("ninja", "rina", "Rina > Ninja >> hi", { "", " > Ninja >>" }), { before = "", after = " > Ninja >>" })
  t.eq(heardTag("Party", "", "[Party] The party is disbanded.", { "[Party]", "" }), { before = "[Party]", after = "" })
  t.eq(heardTag("newbie", "tam", "[Newbie Tam] hi"), nil)
  for _, tag in ipairs({ "x", 5, yajl.null, {}, { "[Newbie " }, { "zz", "" }, { "[Newbie ", ">" }, { "[Newbie ", 5 },
    { 5, "]" }, { "[Newbie ", "]", "" } }) do
    t.eq(heardTag("newbie", "tam", "[Newbie Tam] hi", tag), nil)
  end
end)

t.test("with a tag the party's talker is the one the game names", function()
  local m, state = begin()
  local function talker(name, words, tag)
    m.receive("Comm.Channel.Text", { channel = "Party", talker = name, text = words, tag = tag })
    local line = state.chat.party[#state.chat.party]
    return { line.who, line.command }
  end
  t.eq(talker("mira", "[Party: Mira] hi", { "[Party: ", "]" }), { "Mira", "party say" })
  t.eq(talker("mira", "Party, Mira: hi", { "Party, ", "" }), { "Mira", "party say" })
  t.eq(talker("", "[Party] The party is disbanded.", { "[Party]", "" }), {})
  t.eq(talker("mira", "[Party: Mira] hi", { "zz", "" }), { "Mira", "party say" })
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

local plainLook = { card = "gold", name = "plain", banner = "none", frame = "none", scene = "none", movement = "off",
  edge = "none", crest = "none", sweep = "none" }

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
  t.eq(state.players[3], { name = "amy", race = "elf", level = 40, gender = "female", staff = false, away = true,
    pk = true, tier = 0, heart = false, line = false, flair = plainLook })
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
    tier = 0, heart = false, line = false, flair = plainLook,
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

-- A state with a character signed in, and what asks for a player and gives the empty replies.
local function asking()
  local m, state = begin()
  m.receive("Char.Name", fixtures["Char.Name"])
  return m, state, function() m.receive("Game.Players.Info", {}) end
end

t.test("an empty reply after a request ran out may be its late one, and marks nobody", function()
  local m, state, empty = asking()
  state.player("alice")
  m.advance(11)
  state.player("bob")
  m.advance(1)
  local calls = heard("player")
  empty()
  t.eq({ #calls, state.details.bob }, { 0 })
  empty()
  t.eq(state.details.bob, { name = "bob", missing = true })
end)

t.test("two replies in order after one ran out mark the player who was asked for second", function()
  local m, state, empty = asking()
  state.player("alice")
  m.advance(9)
  state.player("bob")
  m.advance(2)
  empty()
  empty()
  t.eq({ state.details.alice, state.details.bob }, { [2] = { name = "bob", missing = true } })
end)

t.test("a request that never has an answer takes one empty reply and no more", function()
  local m, state, empty = asking()
  state.player("silent")
  m.advance(11)
  state.player("bob")
  empty()
  t.eq({ state.details.silent, state.details.bob }, {})
  m.advance(11)
  state.player("cid")
  empty()
  t.eq(state.details.cid, { name = "cid", missing = true })
end)

t.test("a request never answered is given up after a minute, and takes no empty reply then", function()
  local m, state, empty = asking()
  state.player("silent")
  m.advance(61)
  state.player("bob")
  empty()
  t.eq(state.details.bob, { name = "bob", missing = true })
end)

t.test("a named answer ends the requests made before it", function()
  local m, state, empty = asking()
  state.player("silent")
  m.advance(1)
  state.player("bob")
  m.receive("Game.Players.Info", { name = "bob", level = 1 })
  state.player("cid")
  empty()
  t.eq({ state.details.silent, state.details.cid }, { [2] = { name = "cid", missing = true } })
end)

t.test("the requests that wait stay few when the game is silent, and none is left after a disconnect", function()
  local m, state = asking()
  for i = 1, 100 do
    state.player("p" .. i)
    m.advance(2)
  end
  t.ok(#state.pending <= 31, "waiting: " .. #state.pending)
  m.disconnect()
  t.eq(state.pending, {})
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

-- ---- Flair ------------------------------------------------------------------------------------------------------

-- What the list and an answer make of the same fields.
local function received(changes)
  local m, state = begin()
  m.receive("Game.Players.List", { player("bob", 5, changes) })
  m.receive("Game.Players.Info", player("bob", 5, changes))
  return { state.players[1], state.details.bob }
end

t.test("a player in the list and on the card has the tier, words, tag and looks the game sent", function()
  for _, bob in ipairs(received(fixtures.flair)) do
    t.eq({ bob.tier, bob.words, bob.tag }, { 5, "Ask me about ships", "EMBER" })
    t.eq(bob.flair, fixtures.flair.flair)
  end
  for _, bob in ipairs(received({ tier = "3", flair = { frame = "line" } })) do
    t.eq(bob.tier, 3, "a number sent as text")
    t.eq(bob.flair, t.copy(plainLook, { frame = "line" }))
  end
end)

t.test("a player without flair has the defaults, and no words or tag", function()
  for _, changes in ipairs({ {}, { tier = "", flair = "", words = "", clan_tag = "" }, { flair = {} } }) do
    for _, bob in ipairs(received(changes)) do
      t.eq({ bob.tier, bob.flair }, { 0, plainLook })
      t.eq({ bob.words or false, bob.tag or false }, { false, false })
    end
  end
end)

t.test("flair the GUI does not know is the default, and raises nothing", function()
  local null = newproxy()
  for _, tier in ipairs({ -1, 2.5, 6.5, 1 / 0, "Fabled", "nan", true, {}, null }) do
    for _, bob in ipairs(received({ tier = tier })) do
      t.eq(bob.tier, 0, tostring(tier))
    end
  end
  for sent, tier in pairs({ [6] = 6, [8] = 8, ["9"] = 9, [10] = 9, [12] = 9 }) do
    for _, bob in ipairs(received({ tier = sent })) do
      t.eq(bob.tier, tier, "a tier of a newer game has all of those before it: " .. sent)
    end
  end
  for _, flair in ipairs({ "gold", 4, true, { "fire", "water" }, null }) do
    for _, bob in ipairs(received({ flair = flair })) do
      t.eq(bob.flair, plainLook, tostring(flair))
    end
  end
  for _, value in ipairs({ "plasma", "Fire", "", 1, true, {}, null }) do
    for _, bob in ipairs(received({ flair = { card = value, frame = value, movement = value, name = "gold",
      halo = "on" } })) do
      t.eq(bob.flair, t.copy(plainLook, { name = "gold" }), tostring(value))
    end
  end
  -- "wind" is a banner, but no color of a name.
  for _, bob in ipairs(received({ flair = { name = "wind", banner = "wind" } })) do
    t.eq(bob.flair, t.copy(plainLook, { banner = "wind" }))
  end
  -- Only the game judges what a tier allows.
  for _, bob in ipairs(received({ tier = 0, flair = { scene = "fire", movement = "on" } })) do
    t.eq(bob.flair, t.copy(plainLook, { scene = "fire", movement = "on" }))
  end
end)

local themes = { "wildfire", "riptide", "wildwood", "gale", "starfall", "winter", "warlord", "bones", "clockwork",
  "harlequin" }

t.test("each theme can be the edge, the crest, the sweep and the name, and no other part", function()
  for i, theme in ipairs(themes) do
    local other = themes[i % #themes + 1]
    for _, bob in ipairs(received({ flair = { edge = theme, crest = other, sweep = theme, name = other,
      card = theme, banner = theme, frame = theme, scene = theme, movement = theme } })) do
      t.eq(bob.flair, t.copy(plainLook, { edge = theme, crest = other, sweep = theme, name = other }))
    end
  end
  for _, value in ipairs({ "on", "gold", "Gale", "plasma", 7, true, {}, newproxy() }) do
    for _, bob in ipairs(received({ flair = { edge = value, crest = value, sweep = value } })) do
      t.eq(bob.flair, plainLook, tostring(value))
    end
  end
end)

-- In Core_State.lua and Core_Theme.lua the names stand by themselves.
t.test("the state, the colors of a name and what is drawn know the same themes", function()
  local m, state = begin()
  local function names(of)
    local made = {}
    for name in pairs(of) do
      made[#made + 1] = name
    end
    table.sort(made)
    return made
  end
  -- Each value that the state asks for has a tier, so that all it knows come out.
  local all = setmetatable({}, { __index = function() return 1 end })
  gmcp.Char = { Flair = t.copy(fixtures["Char.Flair"]) }
  gmcp.Char.Flair.parts = { edge = all, crest = all, sweep = all, name = all }
  m.raise("gmcp.Char.Flair")
  local colors, drawn = names(StickMUD.theme.nameColors), names(StickMUD.parts.themes)
  t.ok(#colors > 0)
  t.eq(drawn, colors, "drawn")
  for _, part in ipairs({ "edge", "crest", "sweep" }) do
    local known = t.copy(state.flair.parts[part])
    known.none = nil
    t.eq(names(known), colors, part)
  end
  local known = t.copy(state.flair.parts.name)
  for _, plain in ipairs({ "plain", "gold", "fire", "water", "earth", "spirit" }) do
    known[plain] = nil
  end
  t.eq(names(known), colors, "name")
end)

local function hearts(one)
  return { one.heart, one.line }
end

t.test("a player has a heart from the first tier and a gold line from the sixth", function()
  for tier, want in pairs({ [0] = { false, false }, [1] = { true, false }, [5] = { true, false }, [6] = { true, true },
    [7] = { true, true } }) do
    local m, state = begin()
    m.receive("Game.Players.List", { player("bob", 5, { tier = tier }) })
    t.eq(hearts(state.players[1]), want, "in the list, tier " .. tier)
    m.receive("Game.Players.Info", player("amy", 5, { tier = tier }))
    t.eq(hearts(state.details.amy), want, "in an answer, tier " .. tier)
  end
end)

-- ---- Six tiers or nine ------------------------------------------------------------------------------------------

local function ownFlair(tier, parts)
  return t.copy(fixtures["Char.Flair"], { tier = tier, parts = parts })
end

local function tiers(state)
  local made = {}
  for _, one in ipairs(state.players) do
    made[one.name] = one.tier
  end
  return made
end

local function withTiers()
  return { player("ann", 9, { tier = 5 }), player("bob", 8, { tier = 6 }), player("cid", 7) }
end

t.test("in a game with six tiers the sixth is God-like, for the player, in the list and in an answer", function()
  local m, state = begin()
  m.receive("Char.Flair", ownFlair(6, fixtures.sixTiers))
  t.eq(state.flair.tier, 9)
  t.eq({ state.flair.parts.edge, state.flair.parts.crest, state.flair.parts.sweep }, { {}, {}, {} })
  t.eq({ state.flair.parts.name.winter, state.flair.parts.name.spirit }, { nil, 4 })
  m.receive("Game.Players.List", withTiers())
  m.receive("Game.Players.Info", player("bob", 8, { tier = 6 }))
  t.eq(tiers(state), { ann = 5, bob = 9, cid = 0 })
  t.eq(state.details.bob.tier, 9)
  m.receive("Char.Flair", ownFlair(5, fixtures.sixTiers))
  t.eq(state.flair.tier, 5)
end)

t.test("in a game with nine tiers each is what the game says, whatever comes first", function()
  for _, before in ipairs({ true, false }) do
    local m, state = begin()
    if before then
      m.receive("Char.Flair", fixtures["Char.Flair"])
    end
    local rows = {}
    for tier = 1, 9 do
      rows[tier] = player("p" .. tier, 50 - tier, { tier = tier })
    end
    m.receive("Game.Players.List", rows)
    m.receive("Game.Players.Info", rows[6])
    local calls, cards = heard("players"), heard("player")
    m.receive("Char.Flair", ownFlair(6))
    t.eq(state.flair.tier, 6)
    t.eq(column(state.players, "tier"), { 1, 2, 3, 4, 5, 6, 7, 8, 9 })
    t.eq({ state.details.p6.tier, #calls, #cards }, { 6, 0, 0 })
  end
end)

t.test("a list and an answer that came before the game showed that it has six tiers are right at once", function()
  local m, state = begin()
  m.receive("Game.Players.List", withTiers())
  m.receive("Game.Players.Info", player("bob", 8, { tier = 6, deity = "Ra" }))
  m.receive("Game.Players.Info", player("ann", 9, { tier = 5 }))
  m.receive("Game.Players.Info", {})
  local old, answer, calls, cards = state.players, state.details.bob, heard("players"), {}
  StickMUD.bus.on("player", "tiers", function(name)
    cards[#cards + 1] = { name, state.players[2].tier, state.details.bob.tier }
  end)
  m.receive("Char.Flair", ownFlair(0, fixtures.sixTiers))
  t.eq(tiers(state), { ann = 5, bob = 9, cid = 0 })
  t.eq({ state.details.bob.tier, state.details.bob.deity, state.details.ann.tier }, { 9, "Ra", 5 })
  t.eq({ #calls, cards }, { 1, { { "bob", 9, 9 } } })
  t.eq({ old[2].tier, answer.tier }, { 6, 6 }, "what a panel keeps is not changed")
  m.receive("Char.Flair", ownFlair(1, fixtures.sixTiers))
  m.receive("Game.Players.List", withTiers())
  m.receive("Game.Players.Info", player("bob", 8, { tier = 6, deity = "Ra" }))
  t.eq({ #calls, #cards }, { 1, 1 }, "the same again is no news")
end)

t.test("how many tiers the game has is known for its line, whoever plays, and asked anew on the next one", function()
  local m, state = begin()
  named(m, "Char.Name", "Copilot")
  m.receive("Char.Flair", ownFlair(6, fixtures.sixTiers))
  named(m, "Char.Name", "guest")
  t.eq(state.flair, nil)
  m.receive("Game.Players.List", withTiers())
  t.eq(tiers(state).bob, 9)
  m.disconnect()
  m.connect()
  -- A guest gets no Char.Flair, so the tier counts as the game of today counts.
  m.receive("Game.Players.List", withTiers())
  t.eq(tiers(state).bob, 6)
end)

t.test("a game that gets nine tiers while the player is on changes nothing of an older list", function()
  local m, state = begin()
  m.receive("Char.Flair", ownFlair(6, fixtures.sixTiers))
  m.receive("Game.Players.List", withTiers())
  m.receive("Char.Flair", ownFlair(9))
  t.eq({ state.flair.tier, tiers(state).bob }, { 9, 9 })
  m.receive("Game.Players.List", withTiers())
  t.eq(tiers(state).bob, 6)
end)

t.test("a list between a game's change to nine tiers and its next Char.Flair keeps seven and eight", function()
  local m, state = begin()
  m.receive("Char.Flair", ownFlair(6, fixtures.sixTiers))
  local rows = { player("ann", 9, { tier = 6 }), player("bob", 8, { tier = 7 }), player("cid", 7, { tier = 8 }) }
  m.receive("Game.Players.List", rows)
  m.receive("Game.Players.Info", rows[2])
  t.eq({ tiers(state), state.details.bob.tier }, { { ann = 9, bob = 7, cid = 8 }, 7 })
  m.receive("Char.Flair", ownFlair(7))
  t.eq({ state.flair.tier, tiers(state) }, { 7, { ann = 9, bob = 7, cid = 8 } })
end)

t.test("only a six that came before the game showed that it has six tiers is read again", function()
  local m, state = begin()
  m.receive("Game.Players.List", { player("ann", 9, { tier = 6 }), player("bob", 8, { tier = 7 }) })
  m.receive("Char.Flair", ownFlair(0, fixtures.sixTiers))
  t.eq(tiers(state), { ann = 9, bob = 7 })
end)

t.test("the heart and the gold line stay when a list turns out to be of a game with six tiers", function()
  local m, state = begin()
  m.receive("Game.Players.List", withTiers())
  m.receive("Game.Players.Info", player("bob", 8, { tier = 6 }))
  m.receive("Char.Flair", ownFlair(0, fixtures.sixTiers))
  t.eq({ state.players[2].tier, hearts(state.players[2]), hearts(state.details.bob) },
    { 9, { true, true }, { true, true } })
end)

t.test("words and a tag are one line of plain text, not longer than the game allows", function()
  local null = newproxy()
  for _, wrong in ipairs({ 42, true, {}, null, "", "   ", "\n", "\27[31m" }) do
    for _, bob in ipairs(received({ words = wrong, clan_tag = wrong })) do
      t.eq({ bob.words or false, bob.tag or false }, { false, false }, tostring(wrong))
    end
  end
  local accent = "\195\169"
  for sent, kept in pairs({
    ["1 < 2 & <b>bold</b>"] = "1 < 2 & <b>bold</b>",
    ["one\r\ntwo\tthree\0four"] = "one two three four",
    ["one\226\128\168two"] = "one two",
    ["\27[1;31mred\27[0m"] = "red",
    ["  spaces  "] = "spaces",
    [("x"):rep(32)] = ("x"):rep(32),
    [("x"):rep(500)] = ("x"):rep(32),
    [accent:rep(32)] = accent:rep(32),
    [accent:rep(33)] = accent:rep(32),
    [("\240\159\144\137"):rep(33)] = ("\240\159\144\137"):rep(32),
  }) do
    for _, bob in ipairs(received({ words = sent })) do
      t.eq(bob.words, kept)
    end
  end
  for _, bob in ipairs(received({ clan_tag = "<A>\nTOOLONG" })) do
    t.eq(bob.tag, "<A> T")
  end
end)

t.test("words have no C1 control, no space where they are cut, and few bytes even when they are no UTF-8", function()
  for _, case in ipairs({
    { "one\194\133two\r\194\155three", "one two three" },
    { "\194\169 \195\159", "\194\169 \195\159" },
    { ("x"):rep(31) .. " yes", ("x"):rep(31) },
    { ("\191"):rep(5000), nil },
    { "x" .. ("\128"):rep(5000), "x\128\128\128" },
    { ("\128"):rep(127) .. ("\195\169"):rep(40), ("\195\169"):rep(32) },
  }) do
    for _, bob in ipairs(received({ words = case[1] })) do
      t.eq(bob.words, case[2])
    end
  end
end)

t.test("a change of flair alone is news for the list and for the card, and the same flair again is none", function()
  local m, state = begin()
  m.receive("Game.Players.List", { player("bob", 5) })
  m.receive("Game.Players.Info", player("bob", 5))
  local lists, cards = heard("players"), heard("player")
  local sent = {}
  for i, change in ipairs({ { tier = 5 }, { words = "Hello" }, { clan_tag = "EMBER" }, { flair = { card = "fire" } },
    { flair = { card = "wind" } }, {} }) do
    sent = next(change) and t.copy(sent, change) or {}
    for _ = 1, 2 do
      m.receive("Game.Players.List", { player("bob", 5, sent) })
      m.receive("Game.Players.Info", player("bob", 5, sent))
      t.eq({ #lists, #cards }, { i, i })
    end
  end
  t.eq(state.players[1].flair, plainLook)
end)

t.test("the card's answer follows the flair in a newer list", function()
  local shown = fixtures.flair
  for case, now in pairs({
    ["no longer shown"] = {},
    ["a lower tier"] = t.copy(shown, { tier = 2 }),
    ["other words"] = t.copy(shown, { words = "Hello" }),
    ["another tag"] = t.copy(shown, { clan_tag = "WOLF" }),
    ["another look"] = t.copy(shown, { flair = { card = "wind" } }),
  }) do
    local m, state = begin()
    m.receive("Game.Players.List", { player("Bob", 5, shown), player("amy", 5, shown) })
    m.receive("Game.Players.Info", player("Bob", 5, t.copy(shown, { deity = "Ra" })))
    m.receive("Game.Players.Info", player("amy", 5, shown))
    local before, calls = state.details.bob, heard("player")
    m.receive("Game.Players.List", { player("Bob", 5, now), player("amy", 5, shown) })
    t.eq(calls, { { "bob" } }, case)
    local row, answer = state.players[1], state.details.bob
    t.eq({ answer.tier, answer.words or false, answer.tag or false, answer.flair },
      { row.tier, row.words or false, row.tag or false, row.flair }, case)
    t.eq(answer.deity, "Ra", "the rest of the answer stays")
    t.ok(answer.flair ~= row.flair and answer ~= before, "nothing is shared, and the old answer is replaced")
    t.eq({ before.tier, before.words }, { 5, "Ask me about ships" }, "a panel may keep the old answer")
    m.receive("Game.Players.List", { player("Bob", 5, now), player("amy", 5, shown) })
    t.eq(#calls, 1, case)
  end
end)

t.test("a list with the same flair, or from a game without any, is no news for the card", function()
  for _, changes in ipairs({ fixtures.flair, {} }) do
    local m, state = begin()
    m.receive("Game.Players.Info", player("bob", 5, changes))
    local calls, answer = heard("player"), state.details.bob
    m.receive("Game.Players.List", { player("bob", 6, changes) })
    m.receive("Game.Players.List", { player("bob", 7, changes) })
    t.eq(#calls, 0)
    t.ok(state.details.bob == answer)
  end
end)

t.test("no two players share a table of flair, nor does one with the defaults", function()
  local m, state = begin()
  local rows = {}
  for i, one in ipairs(fixtures.players60) do
    rows[i] = t.copy(one, i > 2 and fixtures.flair or {})
  end
  m.receive("Game.Players.List", rows)
  local seen = {}
  for _, one in ipairs(state.players) do
    t.ok(not seen[one.flair])
    seen[one.flair] = true
    one.flair.card = "spoiled"
  end
  m.receive("Game.Players.List", { player("bob", 5) })
  t.eq(state.players[1].flair, plainLook)
end)

t.test("the player's own flair is there once the game sends it", function()
  local m, state = begin()
  local calls = heard("flair")
  m.receive("Char.Status", fixtures["Char.Status"])
  t.eq({ state.flair or false, #calls }, { false, 0 })
  local sent = fixtures["Char.Flair"]
  m.receive("Char.Flair", sent)
  t.eq(state.flair, { tier = 5, shown = true, blocked = false, words = "Ask me about ships",
    choices = sent.choices, parts = sent.parts, marks = { heart = 1, line = 6 } })
  m.receive("Char.Flair", sent)
  t.eq(#calls, 1)
  m.receive("Char.Flair", t.copy(sent, { shown = "0", blocked = "1" }))
  t.eq({ state.flair.shown, state.flair.blocked, #calls }, { false, true, 2 })
end)

t.test("the player's own words are one line of plain text", function()
  local m, state = begin()
  local sent = "  one\n<two>\27[31m " .. ("x"):rep(40)
  m.receive("Char.Flair", { words = sent })
  t.eq(state.flair.words, "one <two> " .. ("x"):rep(22))
end)

t.test("the player's own flair with fields missing or unknown is whole", function()
  local m, state = begin()
  local nothing = { tier = 0, shown = false, blocked = false, choices = plainLook, marks = { heart = 1, line = 6 },
    parts = { card = {}, name = {}, banner = {}, frame = {}, scene = {}, movement = {}, edge = {}, crest = {},
      sweep = {} } }
  for _, wrong in ipairs({ "", 7, true, newproxy() }) do
    m.receive("Char.Flair", wrong)
    t.eq(state.flair, nil, tostring(wrong))
  end
  for _, wrong in ipairs({ {}, { tier = -1, tier_name = "", shown = "", blocked = {}, words = 3, choices = "gold",
    parts = { "card" } }, { tier_name = {}, choices = { "fire" }, parts = "card" } }) do
    m.receive("Char.Flair", wrong)
    t.eq(state.flair, nothing)
  end
  m.receive("Char.Flair", { tier = 7, tier_name = "Mythical" })
  t.eq(state.flair, t.copy(nothing, { tier = 7 }))
  -- A tier that cannot be is no reason to show a value as free.
  m.receive("Char.Flair", { choices = { card = "plasma", frame = "line" }, parts = { halo = { on = 1 },
    frame = { none = "0", line = 3, plasma = 1, laurel = 10, stars = "x", thorns = -1 } } })
  t.eq(state.flair.choices, t.copy(plainLook, { frame = "line" }))
  t.eq(state.flair.parts, t.copy(nothing.parts, { frame = { none = 0, line = 3 } }))
end)

t.test("the player's own flair goes with the character", function()
  for _, message in ipairs({ "Char.Name", "Char.Status" }) do
    local m, state = begin()
    named(m, message, "Copilot")
    m.receive("Char.Flair", fixtures["Char.Flair"])
    local calls = heard("flair")
    named(m, message, "copilot")
    t.eq({ state.flair and state.flair.tier, #calls }, { 5, 0 }, message)
    named(m, message, "Other")
    t.eq({ state.flair or false, #calls }, { false, 1 }, message)
    m.receive("Char.Flair", fixtures["Char.Flair"])
    m.disconnect()
    t.eq({ state.flair or false, #calls }, { false, 3 }, message)
    m.connect()
    m.receive("Char.Flair", fixtures["Char.Flair"])
    named(m, message, "Third")
    t.eq(state.flair and state.flair.tier, 5, "flair that comes before the name is the new character's")
    m.receive("Core.Goodbye", "bye")
    t.eq(state.flair, nil, message)
  end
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
    "Char.Help.List", "Char.Guild.Help.List", "Char.Guild.Help.Info", "Char.Flair",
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
