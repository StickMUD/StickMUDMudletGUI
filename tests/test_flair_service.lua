local t = require("harness")
local fixtures = require("fixtures")

local A = ("a"):rep(32)
local address = "https://supporters.stickmud.com"
local patreon = "https://www.patreon.com/stickmud"
local page = "sm_panel_support_form_page_"
local getting, lost = "Getting the list of tiers.", "The list of tiers can't be loaded right now."

local file = assert(io.open("tests/service/tiers.json"))
local sent = file:read("*a")
file:close()

local function signIn(m, name)
  m.connect()
  m.receive("Char.Name", { name = name, fullname = name })
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { name = name, fullname = name }))
end

local function signedIn()
  local m = t.mudlet{ width = 1440, height = 900 }
  m.start()
  signIn(m, "Rowena")
  m.advance(0)
  return m
end

local function service(m, changes)
  m.receive("Char.Look.Info", t.copy({ id = A, url = address }, changes))
  m.advance(0)
end

local function open(m)
  StickMUD.panels.open("support")
  m.advance(0)
end

local function close(m)
  StickMUD.drawer.close()
  m.advance(0)
end

-- The service is on and "Support StickMUD" is open, so that the request is on its way.
local function supporting()
  local m = signedIn()
  service(m)
  open(m)
  return m
end

local function answer(m, n, body)
  m.answer(n, body or sent)
  m.advance(0)
end

local function plain(text)
  return (text:gsub("<br/?>", " "):gsub("<[^>]*>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"')
    :gsub("&#39;", "'"):gsub("&amp;", "&"))
end

-- What the panel says, from the top down.
local function words(m)
  local made = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.kind == "label" and widget.name:find("^sm_panel_support_")
      and plain(widget.text) ~= "" then
      made[#made + 1] = widget
    end
  end
  table.sort(made, function(a, b) return a.y < b.y or a.y == b.y and a.x < b.x end)
  for i, widget in ipairs(made) do
    made[i] = plain(widget.text)
  end
  return made
end

local function says(m, text)
  return table.contains(words(m), text) and true or false
end

-- The tiers of the fixture, the lowest first.
local function fromService()
  local made = {}
  for _, tier in ipairs(yajl.to_value(sent).tiers) do
    made[#made + 1] = tier.name
    made[#made + 1] = tier.description
  end
  return made
end

-- What stands between the heading of the tiers and the sentence about all of them.
local function listed(m)
  local made, inside = {}, false
  for _, text in ipairs(words(m)) do
    if text:find("^Each tier includes") or text == "Try it on" then
      inside = false
    end
    if inside then
      made[#made + 1] = text
    end
    inside = inside or text == "What each tier adds"
  end
  return made
end

local function changed(change)
  local data = yajl.to_value(sent)
  change(data)
  return yajl.to_string(data)
end

t.test("Support lists what the service says", function()
  local m = supporting()
  t.eq(#m.http, 1)
  t.ok(m.http[1].url:find("^https://supporters%.stickmud%.com/tiers#%d+$"))
  t.eq({ m.http[1].method, m.http[1].headers }, { "GET", {} })
  t.eq(listed(m), { getting }, "never the nine of the package")
  answer(m, 1)
  local all = fromService()
  t.eq({ #all, all[1] }, { 20, "Basic" })
  t.eq(listed(m), all)
  t.ok(says(m, "Support on Patreon") and says(m, patreon) and says(m, "Try it on"))
  m.click(page .. "link1")
  t.eq(m.opened, { patreon })
  close(m)
  open(m)
  m.advance(700)
  t.eq({ #m.http, listed(m) }, { 1, all })
  t.eq(m.takeErrors(), {})
end)

t.test("Support without an answer keeps the Patreon button", function()
  local m = supporting()
  m.fail(1, "Connection refused")
  m.advance(0)
  t.eq(listed(m), { lost })
  m.click(page .. "patreon")
  t.eq(m.opened, { StickMUD.support.address })
  m.advance(59)
  t.eq(#m.http, 1)
  m.advance(1)
  t.eq({ #m.http, listed(m) }, { 2, { lost } })
  answer(m, 2)
  t.eq(listed(m), fromService(), "and the list comes by itself")
  t.eq(m.debug, {})
end)

t.test("a link opens only over https", function()
  local m = supporting()
  answer(m, 1, changed(function(data)
    data.links = {
      { name = "X", url = "javascript:alert(1)" }, { name = "Y", url = "http://example.net" },
      { name = "", url = "https://example.net/a" }, { name = "Z" }, "https://example.net",
      { name = "Site", url = "https://example.net/b" }, { name = "Patreon", url = patreon },
    }
  end))
  t.eq(StickMUD.looks.tiers().links, { { name = "Site", url = "https://example.net/b" },
    { name = "Patreon", url = patreon } })
  t.eq({ says(m, "Support on X"), says(m, "Support on Y"), says(m, "Support on Z") }, { false, false, false })
  m.click(page .. "link1")
  m.click(page .. "link2")
  t.eq(m.opened, { "https://example.net/b", patreon })
  -- With none that can be opened, the one of the package is there.
  local n = supporting()
  answer(n, 1, changed(function(data)
    data.links = { { name = "X", url = "javascript:alert(1)" }, { name = "Y", url = "http://example.net" } }
  end))
  t.eq({ says(n, "Support on X"), says(n, "Support on Y") }, { false, false })
  n.click(page .. "patreon")
  t.eq(n.opened, { patreon })
end)

t.test("a link that comes twice is there once", function()
  local m = supporting()
  answer(m, 1, changed(function(data)
    data.links = { { name = "Patreon", url = patreon }, { name = "Site", url = "https://example.net/a" },
      { name = "Patreon", url = patreon }, { name = "Site", url = "https://example.net/b" },
      { name = "Shop", url = "https://example.net/a" } }
  end))
  t.eq(StickMUD.looks.tiers().links, { { name = "Patreon", url = patreon },
    { name = "Site", url = "https://example.net/a" }, { name = "Site", url = "https://example.net/b" },
    { name = "Shop", url = "https://example.net/a" } })
  for i = 1, 4 do
    m.click(page .. "link" .. i)
  end
  t.eq(m.opened, { patreon, "https://example.net/a", "https://example.net/b", "https://example.net/a" })
end)

t.test("words from the service are only words", function()
  local m = supporting()
  answer(m, 1, changed(function(data)
    data.tiers[1] = { name = "<b>A & B", description = "<i>C</i> & D" }
    data.marks.heart = "<b>A & B"
    data.links = { { name = "<b>A & B", url = "https://example.net/?a=<b>&c" } }
  end))
  t.eq({ listed(m)[1], listed(m)[2] }, { "<b>A & B", "<i>C</i> & D" })
  t.ok(says(m, "Support on <b>A & B") and says(m, "https://example.net/?a=<b>&c"))
  t.ok(m.widget(page .. "link1").tooltip:find("&lt;b&gt;&amp;c", 1, true))
  for _, widget in ipairs(m.widgets()) do
    if widget.name:find("^sm_panel_support_") then
      t.ok(not (widget.text or ""):find("<b>A & B", 1, true) and not (widget.text or ""):find("<i>C", 1, true),
        widget.name)
    end
  end
end)

t.test("without the service Support is as before", function()
  local m = signedIn()
  open(m)
  m.advance(700)
  t.eq(m.http, {})
  t.eq(StickMUD.support.list(), StickMUD.support.tiers)
  t.eq({ #StickMUD.support.tiers, listed(m) }, { 9, {} })
  t.eq(words(m), { "StickMUD is free, and has been since 1991. Patrons pay for the server and the work that keeps the "
    .. "world growing.", "Support on Patreon", patreon })
  m.receive("Char.Flair", fixtures["Char.Flair"])
  m.advance(0)
  t.eq({ #listed(m), m.http }, { 18, {} })
  m.click(page .. "patreon")
  t.eq(m.opened, { patreon })
end)

t.test("the panel thanks a player by the tier that the service told of", function()
  local m = signedIn()
  m.receive("Char.Flair", t.copy(fixtures["Char.Flair"], { tier = 5 }))
  service(m)
  open(m)
  local why = "StickMUD is free, and has been since 1991. Patrons pay for the server and the work that keeps the world "
    .. "growing."
  t.eq(words(m)[1], why, "what the game told of counts no more")
  answer(m, 1)
  t.eq(words(m)[1], why)
  StickMUD.looks.edit()
  m.receive("Char.Look.Pass", { token = "p1", expires_in = 600 })
  answer(m, 2, '{"tier": "Exceptional", "choices": {}, "shown": false}')
  t.eq(words(m)[1], "Thank you for supporting StickMUD. Your tier is Exceptional.")
  t.eq(StickMUD.support.list(), StickMUD.state.flair.tiers)
  t.eq(#m.http, 2)
end)

t.test("an open panel follows the service as it comes and goes", function()
  local m = signedIn()
  open(m)
  service(m)
  t.eq({ #m.http, listed(m) }, { 1, { getting } })
  answer(m, 1)
  service(m, { url = "http://127.0.0.1:7720" })
  t.eq({ #m.http, listed(m) }, { 2, { getting } }, "another address has tiers of its own")
  answer(m, 2)
  t.eq(listed(m), fromService())
  m.receive("Char.Flair", fixtures["Char.Flair"])
  m.advance(700)
  t.eq({ #m.http, listed(m)[1], #listed(m) }, { 2, "Exceptional", 18 })
  t.eq(StickMUD.looks.tiers(), nil)
end)

t.test("a panel that is put away asks no more", function()
  local m = supporting()
  m.fail(1, "Connection refused")
  close(m)
  m.advance(700)
  t.eq(#m.http, 1)
  open(m)
  t.eq({ #m.http, listed(m) }, { 2, { lost } })
  answer(m, 2)
  t.eq(listed(m), fromService())
end)

-- ---- Your flair -------------------------------------------------------------------------------------------------

local B = ("b"):rep(32)
local own, card, ending = "sm_panel_flair_form_page_", "sm_panel_flair_look_card_", "sm_panel_flair_end_"
local field = own .. "words"
local on, off = own .. "shown_switch_on", own .. "shown_switch_off"
local loading, cant = "Getting your flair.", "Your flair can't be loaded right now."
local saved = "Saved. Others can see your old look for up to two minutes."
local nothing = "Nothing was saved. Try again in a moment."
local careful = "There was no answer, so this may not be saved. Try again in a moment."
local howToLink = "Do you support StickMUD already? Type “link discord” in the game, and then “link share yes”. Your "
  .. "tier can take some hours to show."

-- What GET /look answers, and a PUT that was saved.
local function look(changes, choices)
  return yajl.to_string(t.copy({ tier = "Fabled", words = "Gone fishing", shown = true, words_blocked = false,
    choices = t.copy({ card = "fire", name = "gold", banner = "none", frame = "laurel", scene = "none",
      movement = "on", edge = "none", crest = "none", sweep = "none" }, choices) }, changes))
end

local function row(name, id)
  return { name = name, id = id, level = 88, race = "elf", guild = "mage", gender = "female", coder = 0, afk = 0,
    opt_in_pk = 0, exprate_hour = 0 }
end

local function playing(options)
  local m = t.mudlet(options or { width = 1440, height = 900 })
  m.start()
  signIn(m, "Rowena")
  m.receive("Game.Players.List", { row("rowena", A), row("bob", B) })
  m.advance(0)
  return m
end

local function openFlair(m)
  StickMUD.panels.open("flair")
  m.advance(0)
end

local function pass(m, token, seconds)
  m.receive("Char.Look.Pass", { token = token, expires_in = seconds or 600 })
  m.advance(0)
end

local function last(list)
  return list[#list]
end

local function path(request)
  return request.method .. " " .. request.url:match("^https://supporters%.stickmud%.com(/%l+)")
end

local function reply(m, body)
  answer(m, #m.http, body)
end

-- An error that the service itself answers, and one of the connection or of what is before the service.
local function lose(m)
  m.fail(#m.http, "Host requires authentication", { ["Content-Type"] = "application/json" })
  m.advance(0)
end

local function cut(m, headers)
  m.fail(#m.http, "Connection closed", headers)
  m.advance(0)
end

-- How often the game was asked for a pass.
local function asked(m)
  local count = 0
  for _, one in ipairs(m.gmcpSent) do
    count = count + (one == "Char.Look.Edit" and 1 or 0)
  end
  return count
end

-- "Your flair" is open with this look of the service: a text, or what is different in the usual one.
local function trying(changes, choices, options)
  local m = playing(options)
  service(m)
  openFlair(m)
  answer(m, 1)
  pass(m, "p1")
  reply(m, type(changes) == "string" and changes or look(changes, choices))
  return m
end

local function pick(m, id)
  m.click(own .. id)
  m.advance(0)
end

local function press(m, id)
  m.click(ending .. id .. "14")
  m.advance(0)
end

local function said(m, name)
  local widget = m.widget(name or ending .. "says")
  return widget and widget.visible and plain(widget.text) or nil
end

local function chosen(m, id)
  return (m.widget(own .. id).accessibleName:find(", chosen", 1, true)) ~= nil
end

local function commands(m)
  local made = {}
  while m.sent[1] do
    made[#made + 1] = table.remove(m.sent, 1):match("^\\(.*)$")
  end
  return made
end

local function body(m)
  return yajl.to_value(last(m.http).body)
end

local function player(name)
  for _, one in ipairs(StickMUD.state.players) do
    if one.name == name then
      return one
    end
  end
end

t.test("opening Your flair gets a pass and the player's look", function()
  local m = trying()
  t.eq(last(m.gmcpSent), "Char.Look.Edit")
  local get = last(m.http)
  t.eq({ get.method, get.headers.Authorization }, { "GET", "Bearer p1" })
  t.eq({ StickMUD.state.flair.tier, StickMUD.support.list()[6].name }, { 6, "Fabled" })
  local flair = StickMUD.state.flair
  t.eq({ flair.service, flair.shown, flair.blocked, flair.words, flair.marks }, { true, true, false, "Gone fishing",
    { heart = 1, line = 7 } })
  t.eq({ flair.choices.card, flair.choices.movement, flair.parts.name.gold, flair.parts.card.fire, flair.tiers },
    { "fire", "on", 2, 0, StickMUD.looks.tiers().list })
  t.eq({ getCmdLine(field), chosen(m, "card_fire"), chosen(m, "frame_laurel"), said(m) },
    { "Gone fishing", true, true, "You're wearing this." })
  t.eq({ said(m, card .. "words"), said(m, "sm_drawer_note") }, { "Gone fishing", "Fabled, thank you" })
  t.eq({ #m.http, asked(m), commands(m), m.debug, m.timerCount() > 0 }, { 2, 1, {}, {}, true })
end)

t.test("all changes go in one request", function()
  local m = trying()
  pick(m, "scene_fire")
  pick(m, "card_earth")
  m.type(field, "Back soon")
  press(m, "wear")
  local put = last(m.http)
  t.eq({ put.method, put.headers.Authorization }, { "PUT", "Bearer p1" })
  t.eq(yajl.to_value(put.body), { choices = { scene = "fire", card = "earth" }, words = "Back soon" })
  t.eq(commands(m), {}, "and none to the game")
  t.eq({ said(m), m.widget(ending .. "wear14").visible }, { "Saving.", false })
  reply(m, look({ words = "Back soon" }, { scene = "fire", card = "earth" }))
  t.eq({ said(m), getCmdLine(field), chosen(m, "scene_fire") }, { saved, "Back soon", true })
  t.eq({ StickMUD.panels.defs.flair.picks, #m.http, m.printed }, { {}, 3, {} })
end)

t.test("only the words or only a choice go without the other", function()
  local m = trying()
  m.type(field, "")
  m.advance(1)
  press(m, "wear")
  t.eq(last(m.http).body, '{"words":""}')
  reply(m, look({ words = "" }))
  pick(m, "card_wind")
  press(m, "wear")
  t.eq(body(m), { choices = { card = "wind" } })
end)

t.test("what the tier doesn't cover isn't sent", function()
  local m = trying()
  pick(m, "scene_fire")
  pick(m, "edge_gale")
  press(m, "wear")
  t.eq(body(m), { choices = { scene = "fire" } })
  t.eq(said(m), "The edge comes with Mythical. Saving.")
  reply(m, look({}, { scene = "fire" }))
  t.eq({ chosen(m, "edge_gale"), StickMUD.state.flair.choices.edge }, { true, "none" })
  t.eq({ m.widget(ending .. "wear14").visible, said(m, ending .. "patreon14") }, { false, "See it on Patreon" })
end)

-- What the button to the tiers says, its tip, and what it is called.
local function toTiers(m, id)
  local button = m.widget(ending .. id)
  return { said(m, ending .. id), button.tooltip, button.accessibleName }
end

t.test("with two places to support the game, the button goes to both", function()
  local m = trying()
  local places = { { name = "Patreon", url = patreon }, { name = "Ko-fi", url = "https://ko-fi.com/stickmud" } }
  StickMUD.looks.tiers().links = places
  pick(m, "edge_gale")
  local opens = "Opens “Support StickMUD”"
  t.eq(toTiers(m, "patreon14"), { "See the tiers", opens, opens })
  pick(m, "scene_fire")
  t.eq(toTiers(m, "patreon_too14"), { "See the tiers", opens, opens })
  press(m, "patreon_too")
  t.eq({ StickMUD.drawer.id, m.opened }, { "support", {} })
  t.ok(says(m, "Support on Patreon") and says(m, "Support on Ko-fi"))
  StickMUD.panels.open("flair")
  m.advance(0)
  t.eq({ chosen(m, "edge_gale"), chosen(m, "scene_fire") }, { true, true })
end)

t.test("a refusal shows as it is and keeps the picks", function()
  local m = trying()
  local before = StickMUD.state.flair
  pick(m, "scene_fire")
  m.type(field, "Back soon")
  press(m, "wear")
  reply(m, '{"refused": "Fire & <b>ice</b>\\ndon\'t mix."}')
  t.eq(said(m), "Fire & <b>ice</b> don't mix.")
  t.ok(not m.widget(ending .. "says").text:find("<b>ice", 1, true))
  t.eq({ chosen(m, "scene_fire"), getCmdLine(field), StickMUD.state.flair == before }, { true, "Back soon", true })
  t.eq({ StickMUD.state.saving.failed, #m.http, last(m.announced) }, { true, 3, "Fire & <b>ice</b> don't mix." })
  -- It is over with the next pick, and the button sends all of it again.
  pick(m, "card_earth")
  t.eq(said(m), "You can wear everything you have picked.")
  press(m, "wear")
  t.eq(body(m), { choices = { scene = "fire", card = "earth" }, words = "Back soon" })
  reply(m, '{"refused": 5}')
  t.eq({ said(m), #m.http }, { nothing, 4 }, "what is no text isn't shown")
end)

t.test("after a save the own row and card have the new look at once", function()
  local m = trying()
  StickMUD.card.open("Rowena")
  m.advance(0)
  t.eq(path(last(m.http)), "GET /looks")
  reply(m, '{"looks": {}}')
  t.eq({ player("rowena").heart, player("rowena").flair.scene }, { false, "none" })
  StickMUD.card.close()
  pick(m, "scene_fire")
  m.type(field, "Back soon")
  press(m, "wear")
  StickMUD.card.open("Rowena")
  m.advance(0)
  reply(m, look({ words = "Back soon" }, { scene = "fire", sweep = "gale" }))
  local me = player("rowena")
  t.eq({ me.heart, me.line, me.words, me.flair.scene, me.flair.name }, { true, false, "Back soon", "fire", "gold" })
  t.eq(me.flair.sweep, "none", "not what the tier doesn't cover")
  t.eq(said(m, "sm_popup_words"), "Back soon")
  t.eq(said(m), saved)
  -- With the switch off others see the words and what is free.
  StickMUD.card.close()
  m.click(off)
  m.advance(0)
  reply(m, look({ words = "Back soon", shown = false }, { scene = "fire", card = "earth" }))
  me = player("rowena")
  t.eq({ me.heart, me.words, me.flair.scene, me.flair.name, me.flair.card },
    { false, "Back soon", "none", "plain", "earth" })
end)

t.test("an old answer about oneself within 70 seconds of a save is dropped", function()
  local m = trying()
  local old = yajl.to_string({ looks = { [A] = { words = "Old" }, [B] = { words = "New" } } })
  pick(m, "scene_fire")
  press(m, "wear")
  reply(m, look({}, { scene = "fire" }))
  m.advance(60)
  StickMUD.looks.show("test", { A, B }, 60)
  m.advance(9)
  reply(m, old)
  t.eq({ player("rowena").words, player("rowena").flair.scene, player("bob").words }, { "Gone fishing", "fire", "New" })
  local count = #m.http
  m.advance(5)
  t.eq(#m.http, count, "and it isn't asked for again at once")
  StickMUD.looks.show("test", { A, B }, 5)
  reply(m, old)
  t.eq({ player("rowena").words, player("rowena").flair.scene }, { "Old", "none" })
end)

t.test("an error gets a new pass and tries once more", function()
  local m = trying()
  m.advance(5)
  pick(m, "scene_fire")
  press(m, "wear")
  local first = last(m.http).body
  lose(m)
  t.eq({ asked(m), last(m.gmcpSent), #m.http, said(m) }, { 2, "Char.Look.Edit", 3, "Saving." })
  pass(m, "p2")
  t.eq({ #m.http, last(m.http).method, last(m.http).headers.Authorization, last(m.http).body },
    { 4, "PUT", "Bearer p2", first })
  lose(m)
  t.eq({ said(m), chosen(m, "scene_fire"), m.widget(ending .. "wear14").visible }, { nothing, true, true })
  m.advance(100)
  t.eq({ #m.http, asked(m) }, { 4, 2 }, "nothing more by itself")
  -- An answer that makes no sense is an error too, and a second try can do it.
  press(m, "wear")
  pass(m, "p3")
  reply(m, '{"tier": "Fabled"}')
  m.advance(2)
  pass(m, "p4")
  reply(m, look({}, { scene = "fire" }))
  t.eq({ said(m), StickMUD.state.flair.choices.scene }, { saved, "fire" })
end)

t.test("without an answer in time it doesn't claim that nothing was saved", function()
  for note, second in pairs({
    ["none twice"] = function(m) pass(m, "p2") m.advance(21) end,
    ["then an error"] = function(m) pass(m, "p2") lose(m) end,
    ["then no pass"] = function(m) m.advance(11) end,
    ["then a sentence of the game"] = function(m) m.receive("Char.Look.Pass", { error = "Please wait." }) end,
  }) do
    local m = trying()
    pick(m, "scene_fire")
    press(m, "wear")
    m.advance(21)
    t.eq({ asked(m), said(m) }, { 2, "Saving." }, note)
    second(m)
    m.advance(0)
    t.eq({ said(m), chosen(m, "scene_fire") }, { careful, true }, note)
  end
  -- A refusal is an answer: what is refused now wasn't saved before.
  local m = trying()
  pick(m, "scene_fire")
  press(m, "wear")
  m.advance(21)
  pass(m, "p2")
  reply(m, '{"refused": "No."}')
  t.eq(said(m), "No.")
  m = trying()
  m.advance(5)
  pick(m, "scene_fire")
  press(m, "wear")
  lose(m)
  pass(m, "p2")
  m.advance(21)
  t.eq(said(m), careful, "first an error, then none")
  -- It may be saved, so the next opening looks.
  close(m)
  openFlair(m)
  pass(m, "p3")
  t.eq(path(last(m.http)), "GET /look")
  reply(m, look({}, { scene = "fire" }))
  t.eq({ said(m), StickMUD.panels.defs.flair.picks }, { "You're wearing this.", {} })
end)

t.test("only an error of the service itself shows that nothing was saved", function()
  local function save()
    local m = trying()
    m.advance(5)
    pick(m, "scene_fire")
    press(m, "wear")
    return m
  end
  for note, ends in pairs({
    ["the connection breaks twice"] = { cut, cut },
    ["it breaks, then an error of the service"] = { cut, lose },
    ["an error of the service, then it breaks"] = { lose, cut },
    ["a page of the server before it"] = { lose, function(m) cut(m, { ["Content-Type"] = "text/html" }) end },
    ["an answer that is no look"] = { lose, function(m) reply(m, '{"tier": "Fabled"}') end },
    ["an answer that can't be read"] = { lose, function(m) reply(m, "<html>") end },
  }) do
    local m = save()
    ends[1](m)
    pass(m, "p2")
    ends[2](m)
    t.eq({ said(m), chosen(m, "scene_fire"), StickMUD.state.saving.failed }, { careful, true, true }, note)
  end
  local m = save()
  lose(m)
  pass(m, "p2")
  -- As it comes with HTTP/2.
  cut(m, { ["content-type"] = "application/json; charset=utf-8" })
  t.eq(said(m), nothing)
end)

t.test("a new pass isn't asked for within 2 seconds", function()
  local m = playing()
  service(m)
  openFlair(m)
  answer(m, 1)
  pass(m, "p1")
  lose(m)
  t.eq(asked(m), 1)
  -- One that nobody asked for yet doesn't count.
  pass(m, "stray")
  m.advance(1)
  t.eq({ asked(m), #m.http }, { 1, 2 })
  m.advance(1)
  t.eq(asked(m), 2)
  pass(m, "p2")
  t.eq(last(m.http).headers.Authorization, "Bearer p2")
end)

t.test("the game's sentence shows if there is no pass", function()
  local m = playing()
  service(m)
  openFlair(m)
  answer(m, 1)
  m.receive("Char.Look.Pass", { error = "Please <i>wait</i> a moment." })
  m.advance(0)
  t.eq(said(m, own .. "says"), "Please <i>wait</i> a moment.")
  m.click(own .. "again")
  m.advance(2)
  pass(m, "p1", 600)
  reply(m, look())
  m.advance(600)
  pick(m, "scene_fire")
  press(m, "wear")
  m.receive("Char.Look.Pass", { error = "Please wait a moment." })
  m.advance(0)
  t.eq({ said(m), chosen(m, "scene_fire"), #m.http }, { "Please wait a moment.", true, 2 })
  -- Without one, or with one that is no text, it says the same as after an error.
  for _, sent in ipairs({ {}, { error = 5 }, { token = "" }, { token = 5 }, { token = "a\nb" }, "p1" }) do
    m.advance(5)
    press(m, "wear")
    m.receive("Char.Look.Pass", sent)
    m.advance(0)
    t.eq({ said(m), #m.http }, { nothing, 2 })
  end
  m.advance(5)
  press(m, "wear")
  m.advance(9)
  t.eq(said(m), "Saving.")
  m.advance(2)
  t.eq({ said(m), #m.http }, { nothing, 2 }, "nor after 10 seconds without one")
end)

t.test("while it loads the panel says so", function()
  local m = playing()
  service(m)
  openFlair(m)
  t.eq({ said(m, own .. "says"), last(m.announced), StickMUD.state.saving },
    { loading, loading, { doing = "loading" } })
  for _, name in ipairs({ field, own .. "card_title", own .. "again", ending .. "says", card .. "name" }) do
    local widget = m.widget(name)
    t.ok(not (widget and widget.visible), name)
  end
  answer(m, 1)
  t.eq(said(m, own .. "says"), loading)
  m.advance(11)
  t.eq({ said(m, own .. "says"), last(m.announced) }, { cant, cant })
  m.advance(100)
  t.eq({ asked(m), #m.http }, { 1, 1 }, "nothing more by itself")
  m.click(own .. "again")
  m.advance(0)
  t.eq({ said(m, own .. "says"), asked(m), m.widget(own .. "again").visible }, { loading, 2, false })
  pass(m, "p1")
  reply(m, look())
  t.eq({ said(m), said(m, own .. "says"), last(m.announced) }, { "You're wearing this.", nil, "You're wearing this." })
  t.ok(m.widget(card .. "name").visible and m.widget("sm_panel_flair_row_row1").visible)
end)

t.test("Try again asks for the tiers at once too", function()
  local m = playing()
  service(m)
  openFlair(m)
  m.fail(1, "Connection refused")
  m.advance(0)
  t.eq(said(m, own .. "says"), loading, "the look is still on its way")
  pass(m, "p1")
  reply(m, look())
  t.eq({ said(m, own .. "says"), StickMUD.state.flair }, { cant })
  m.click(own .. "again")
  m.advance(0)
  t.eq({ said(m, own .. "says"), path(last(m.http)) }, { loading, "GET /tiers" })
  m.answer(3, sent)
  m.advance(0)
  t.eq(said(m, own .. "card_title"), "Card color")
  -- They can also be the last to fail, when something else was on its way before them.
  m = playing()
  service(m)
  StickMUD.looks.show("test", { B })
  openFlair(m)
  pass(m, "p1")
  m.answer(1, '{"looks": {}}')
  reply(m, look())
  t.eq({ said(m, own .. "says"), path(last(m.http)) }, { loading, "GET /tiers" })
  lose(m)
  t.eq(said(m, own .. "says"), cant)
  -- Or they come by themselves, when it is their time.
  m = playing()
  service(m)
  openFlair(m)
  m.fail(1, "Connection refused")
  pass(m, "p1")
  reply(m, look())
  m.advance(61)
  t.eq(path(last(m.http)), "GET /tiers")
  reply(m, sent)
  t.eq({ said(m), said(m, own .. "says") }, { "You're wearing this." })
end)

t.test("opening it again asks only when the last look is older than a minute", function()
  local m = trying()
  close(m)
  m.advance(50)
  openFlair(m)
  t.eq({ #m.http, asked(m), said(m) }, { 2, 1, "You're wearing this." })
  close(m)
  m.advance(10)
  openFlair(m)
  t.eq({ #m.http, said(m), StickMUD.state.saving }, { 3, "You're wearing this." }, "without a word of loading")
  pick(m, "card_earth")
  reply(m, look({ words = "Hello" }, { scene = "fire" }))
  t.eq({ getCmdLine(field), chosen(m, "scene_fire"), chosen(m, "card_earth") }, { "Hello", true, true })
  -- One that fails changes nothing, and the next opening tries again.
  close(m)
  m.advance(60)
  openFlair(m)
  lose(m)
  m.advance(2)
  pass(m, "p2")
  lose(m)
  t.eq({ #m.http, getCmdLine(field), StickMUD.state.saving }, { 5, "Hello" })
  close(m)
  openFlair(m)
  t.eq(#m.http, 5)
  m.advance(2)
  pass(m, "p3")
  t.eq(#m.http, 6)
  -- A save doesn't wait for a look that is still on its way, and what that says no longer counts.
  press(m, "wear")
  t.eq({ #m.http, last(m.http).method }, { 7, "PUT" })
  answer(m, 6, look({ words = "Older" }))
  t.eq({ getCmdLine(field), said(m) }, { "Hello", "Saving." })
  reply(m, look({ words = "Hello" }, { card = "earth", scene = "fire" }))
  t.eq({ said(m), chosen(m, "card_earth") }, { saved, true })
  -- A pass that was asked for to read it again is good for the save.
  close(m)
  m.advance(600)
  openFlair(m)
  local count = asked(m)
  pick(m, "card_wind")
  press(m, "wear")
  m.advance(1)
  pass(m, "p4")
  t.eq({ asked(m), last(m.http).method, last(m.http).headers.Authorization }, { count, "PUT", "Bearer p4" })
  m.advance(9)
  t.eq({ #m.http, said(m) }, { 8, "Saving." })
  -- What a save has replaced can fail for good, and the save goes on.
  reply(m, look({}, { card = "wind" }))
  close(m)
  m.advance(60)
  openFlair(m)
  lose(m)
  pass(m, "p5")
  pick(m, "card_earth")
  press(m, "wear")
  m.fail(10, "Host requires authentication")
  m.advance(5)
  t.eq({ asked(m), #m.http, last(m.http).method, said(m) }, { count + 1, 11, "PUT", "Saving." })
  reply(m, look({}, { card = "earth" }))
  t.eq(said(m), saved)
end)

t.test("the switch and \"Remove my words\" send one change each", function()
  local m = trying()
  pick(m, "scene_fire")
  m.click(off)
  m.advance(0)
  t.eq({ body(m), commands(m), said(m) }, { { shown = false }, {}, "Saving." })
  t.ok(m.widget(on).accessibleName:find(", chosen", 1, true), "the service has not said so yet")
  reply(m, look({ shown = false }))
  t.ok(m.widget(off).accessibleName:find(", chosen", 1, true))
  t.eq({ said(m), chosen(m, "scene_fire") }, { saved, true })
  m.click(on)
  m.advance(0)
  t.eq(body(m), { shown = true })
  reply(m, '{"refused": "Not now."}')
  t.ok(m.widget(off).accessibleName:find(", chosen", 1, true))
  t.eq(said(m), "Not now.")
  -- An admin has stopped the words.
  m = trying({ words_blocked = true })
  t.eq({ said(m, own .. "words_blocked"), m.widget(field) }, { "An admin has stopped you from setting words." })
  t.eq(StickMUD.state.flair.blocked, true)
  m.click(own .. "words_remove")
  m.advance(0)
  t.eq({ last(m.http).method, last(m.http).body, commands(m) }, { "PUT", '{"words":""}', {} })
  reply(m, look({ words_blocked = true, words = "" }))
  t.eq({ m.widget(own .. "words_remove").visible, player("rowena").words }, { false })
end)

-- The player clicks before the panel is drawn without the look that has just gone.
local function clickAfterLoss(m, button)
  m.receive("Char.Look.Info", { id = B, url = address })
  t.eq(StickMUD.state.flair, nil)
  local requests = #m.http
  m.click(button)
  t.eq({ m.takeErrors(), #m.http, commands(m), StickMUD.state.saving }, { {}, requests, {} }, button)
  m.advance(0)
  t.eq({ said(m, own .. "says"), m.takeErrors() }, { loading, {} }, button)
end

t.test("the switch does nothing once the look is gone", function()
  clickAfterLoss(trying(), off)
end)

t.test("\"Wear this\" does nothing once the look is gone", function()
  local m = trying()
  pick(m, "scene_fire")
  clickAfterLoss(m, ending .. "wear14")
end)

t.test("\"Remove my words\" does nothing once the look is gone", function()
  clickAfterLoss(trying({ words_blocked = true }), own .. "words_remove")
end)

t.test("that something was saved is said until others have the new look", function()
  -- In a small panel with large text the sentence is on the page.
  for name, options in pairs({ [ending .. "says"] = false, [own .. "says"] = { width = 800, height = 600 } }) do
    local m = trying(nil, nil, options or nil)
    if options then
      StickMUD.settings.set("textSize", { flair = 24 })
      m.advance(0)
    end
    StickMUD.looks.save({ choices = { scene = "fire" } })
    m.advance(0)
    reply(m, look({}, { scene = "fire" }))
    t.eq({ said(m, name), last(m.announced) }, { saved, saved }, name)
    m.advance(129)
    t.eq(said(m, name), saved, name)
    local told = #m.announced
    m.advance(2)
    t.eq({ said(m, name), StickMUD.state.saving, m.widget(name).liveRegion },
      { "You're wearing this.", [3] = "polite" }, name)
    t.eq(#m.announced, told, "nobody has to hear of that")
    pick(m, "card_earth")
    t.eq({ #m.announced, last(m.announced) }, { told + 1, said(m, name) }, "but of what comes next")
  end
end)

t.test("that nothing was saved stays until the player goes on", function()
  local m = trying()
  pick(m, "scene_fire")
  press(m, "wear")
  reply(m, '{"refused": "Not now."}')
  m.advance(200)
  t.eq(said(m), "Not now.")
end)

t.test("a second press while it saves does nothing", function()
  local m = trying()
  pick(m, "scene_fire")
  m.click(ending .. "wear14")
  m.click(ending .. "wear14")
  m.click(off)
  m.advance(0)
  t.eq(#m.http, 3)
  t.eq(StickMUD.looks.save({ words = "Hi" }), false)
  m.click(off)
  m.advance(0)
  t.ok(m.widget(on).accessibleName:find(", chosen", 1, true))
  reply(m, look({}, { scene = "fire" }))
  m.advance(30)
  t.eq({ #m.http, StickMUD.state.flair.shown }, { 3, true })
end)

t.test("what is picked or typed while it saves stays, and is a change of its own", function()
  local m = trying()
  pick(m, "scene_fire")
  pick(m, "card_earth")
  m.type(field, "Back soon")
  press(m, "wear")
  pick(m, "scene_none")
  pick(m, "frame_stars")
  m.type(field, "Gone fishing")
  m.advance(1)
  t.eq({ said(m), m.widget(ending .. "wear14").visible }, { "Saving.", false })
  reply(m, look({ words = "Back soon" }, { scene = "fire", card = "earth" }))
  t.eq({ getCmdLine(field), chosen(m, "scene_none"), chosen(m, "frame_stars"), chosen(m, "card_earth") },
    { "Gone fishing", true, true, true })
  press(m, "wear")
  t.eq(body(m), { choices = { scene = "none", frame = "stars" }, words = "Gone fishing" })
  -- Going back to what is worn is no change once nothing was saved.
  pick(m, "scene_fire")
  reply(m, '{"refused": "No."}')
  t.eq(StickMUD.panels.defs.flair.picks, { frame = "stars" })
  -- The panel need not be open for it, and the service's own form of the words takes the place of what was sent.
  m.type(field, "Two  words")
  press(m, "wear")
  close(m)
  reply(m, look({ words = "Two words" }, { scene = "fire", card = "earth", frame = "stars" }))
  openFlair(m)
  t.eq({ getCmdLine(field), StickMUD.panels.defs.flair.picks, said(m) }, { "Two words", {}, saved })
end)

t.test("the player's separator doesn't stop words here", function()
  local m = trying()
  for _, words in ipairs({ "Hi;;quit", "off" }) do
    m.type(field, words)
    m.advance(1)
    press(m, "wear")
    t.eq(body(m), { words = words })
    reply(m, look({ words = words }))
    t.eq({ getCmdLine(field), said(m) }, { words, saved })
  end
  m.type(field, ("x"):rep(33))
  m.advance(1)
  t.eq(said(m), "Words can be 32 characters long at most. Yours are 33.")
  -- Both do in the old system.
  m.receive("Char.Flair", fixtures["Char.Flair"])
  m.advance(0)
  for words, why in pairs({ ["Hi;;quit"] = "Your words can't have “;;” in them, because Mudlet splits a line there.",
    off = "“off” alone would remove your words." }) do
    m.type(field, words)
    m.advance(1)
    t.eq(said(m), why)
  end
end)

t.test("a player without a tier reads how to link", function()
  local m = trying('{"tier": null, "words": "", "shown": true, "words_blocked": false, "choices": {"card": "fire"}}')
  t.eq({ StickMUD.state.flair.tier, said(m, own .. "link") }, { 0, howToLink })
  t.eq(m.widget(own .. "shown"), nil)
  t.eq(said(trying(), own .. "link"), nil)
  m = signedIn()
  m.receive("Char.Flair", t.copy(fixtures["Char.Flair"], { tier = 0 }))
  m.advance(0)
  openFlair(m)
  t.eq({ said(m, own .. "words_title"), said(m, own .. "link") }, { "Your words" })
end)

t.test("a pass that is over isn't used", function()
  local m = trying()
  m.advance(584)
  pick(m, "scene_fire")
  press(m, "wear")
  t.eq({ asked(m), last(m.http).headers.Authorization }, { 1, "Bearer p1" })
  reply(m, look({}, { scene = "fire" }))
  m.advance(16)
  pick(m, "scene_none")
  press(m, "wear")
  t.eq({ asked(m), #m.http }, { 2, 3 })
  pass(m, "p2", 5)
  t.eq({ #m.http, last(m.http).headers.Authorization }, { 4, "Bearer p2" }, "also one that is over soon")
  reply(m, look())
  pick(m, "scene_fire")
  m.advance(2)
  press(m, "wear")
  t.eq({ asked(m), #m.http }, { 3, 4 })
end)

-- A save waits behind a request for the looks of others that hangs, which began this many seconds after the pass came.
local function savingBehind(seconds)
  local m = trying()
  m.advance(seconds)
  StickMUD.looks.show("test", { B })
  t.eq(path(last(m.http)), "GET /looks")
  m.advance(5)
  pick(m, "scene_fire")
  press(m, "wear")
  t.eq({ #m.http, said(m) }, { 3, "Saving." })
  return m
end

t.test("a pass that ends while a save waits its turn isn't used, and that is no try", function()
  local m = savingBehind(575)
  m.advance(15)
  t.eq({ #m.http, asked(m), said(m) }, { 3, 2, "Saving." })
  pass(m, "p2")
  t.eq({ #m.http, last(m.http).method, last(m.http).headers.Authorization }, { 4, "PUT", "Bearer p2" })
  m.advance(2)
  lose(m)
  pass(m, "p3")
  t.eq({ asked(m), #m.http, last(m.http).headers.Authorization }, { 3, 5, "Bearer p3" })
  reply(m, look({}, { scene = "fire" }))
  t.eq(said(m), saved)
end)

t.test("a save that waits its turn goes with its character", function()
  local m = savingBehind(10)
  service(m, { id = B })
  answer(m, 3, '{"looks": {}}')
  m.advance(30)
  for _, one in ipairs(m.http) do
    t.eq(one.method, "GET")
  end
end)

t.test("a request that nobody waits for any more holds up no other", function()
  local m = trying()
  close(m)
  m.advance(60)
  openFlair(m)
  t.eq({ #m.http, path(last(m.http)) }, { 3, "GET /look" })
  service(m, { id = B })
  pass(m, "p2")
  t.eq({ #m.http, path(last(m.http)), last(m.http).headers.Authorization }, { 4, "GET /look", "Bearer p2" })
  answer(m, 3, look({ words = "Older" }))
  t.eq(StickMUD.state.flair, nil)
  reply(m, look({ words = "Newer" }))
  t.eq(StickMUD.state.flair.words, "Newer")
end)

t.test("a save asks for a pass itself when the one asked for before doesn't come", function()
  for note, comes in pairs({ comes = true, ["doesn't come"] = false }) do
    local m = trying()
    close(m)
    m.advance(600)
    openFlair(m)
    t.eq(asked(m), 2, note)
    m.advance(9)
    pick(m, "scene_fire")
    press(m, "wear")
    m.advance(2)
    t.eq({ asked(m), said(m) }, { 3, "Saving." }, note)
    if comes then
      pass(m, "p2")
      t.eq({ last(m.http).method, last(m.http).headers.Authorization }, { "PUT", "Bearer p2" })
    else
      m.advance(11)
      t.eq({ asked(m), said(m) }, { 3, nothing }, note)
    end
  end
end)

t.test("a problem with the words doesn't hide that something is saved", function()
  local m = trying()
  local problem = "Words can be 32 characters long at most. Yours are 40."
  m.type(field, ("x"):rep(40))
  m.advance(1)
  m.click(off)
  m.advance(0)
  t.eq({ said(m), last(m.announced) }, { "Saving. " .. problem, "Saving. " .. problem })
  reply(m, look({ shown = false }))
  t.eq(said(m), saved .. " " .. problem)
end)

t.test("another name without a new connection takes the open panel away", function()
  local m = trying()
  m.receive("Char.Name", { name = "Tamsin", fullname = "Tamsin" })
  m.advance(0)
  t.eq({ StickMUD.panels.there("flair"), StickMUD.panels.isVisible("flair"), StickMUD.drawer.id }, { false, false })
  service(m, { id = B })
  t.eq(StickMUD.panels.there("flair"), true)
end)

t.test("the card's \"Your flair\" is there before the look is loaded", function()
  local m = playing()
  t.eq(StickMUD.panels.there("flair"), false)
  StickMUD.card.open("Rowena")
  m.advance(0)
  t.eq(m.widget("sm_popup_flair"), nil)
  service(m)
  t.eq(StickMUD.panels.there("flair"), true)
  m.click("sm_popup_flair")
  m.advance(0)
  t.eq({ StickMUD.panels.isVisible("flair"), said(m, own .. "says") }, { true, loading })
  -- And so is "Try it on".
  close(m)
  open(m)
  m.click(page .. "flair")
  m.advance(0)
  t.eq(StickMUD.panels.isVisible("flair"), true)
end)

t.test("another character starts anew", function()
  local m = trying()
  pick(m, "scene_fire")
  m.type(field, "Draft")
  close(m)
  m.advance(600)
  openFlair(m)
  pass(m, "p2")
  local late = #m.http
  m.disconnect()
  m.advance(0)
  t.eq({ StickMUD.state.flair, StickMUD.state.saving, StickMUD.panels.there("flair") }, { [3] = false })
  signIn(m, "Tamsin")
  service(m, { id = B })
  pass(m, "p2")
  m.answer(late, look())
  m.advance(0)
  t.eq({ StickMUD.state.flair, #m.http }, { nil, late }, "nothing of the one before")
  m.advance(2)
  openFlair(m)
  t.eq({ said(m, own .. "says"), path(last(m.http)) }, { loading, "GET /tiers" })
  reply(m, sent)
  pass(m, "p3")
  t.eq(last(m.http).headers.Authorization, "Bearer p3")
  reply(m, look({ tier = "Basic", words = "Tamsin's" }, { name = "plain", frame = "none", movement = "off" }))
  t.eq({ StickMUD.panels.defs.flair.picks, getCmdLine(field), StickMUD.state.flair.tier }, { {}, "Tamsin's", 1 })
  t.eq(StickMUD.looks.of(A).heart, false)
  -- The game can also name another one without a new connection.
  pick(m, "card_earth")
  press(m, "wear")
  late = #m.http
  m.receive("Char.Look.Info", { id = A, url = address })
  m.answer(late, look({ words = "Tamsin's" }, { card = "earth" }))
  m.advance(0)
  t.eq({ StickMUD.state.flair, StickMUD.state.saving, StickMUD.looks.of(A).words }, { nil, { doing = "loading" } })
end)

t.test("Char.Flair while the panel is open goes back", function()
  local m = trying()
  pick(m, "card_earth")
  m.receive("Char.Flair", fixtures["Char.Flair"])
  m.advance(0)
  t.eq({ StickMUD.panels.isVisible("flair"), StickMUD.state.flair.service, chosen(m, "card_earth") },
    { true, nil, true })
  local count = #m.http
  press(m, "wear")
  t.eq({ commands(m), said(m), #m.http }, { { "flair card earth" }, "Sent to the game.", count })
  m.advance(700)
  t.eq({ #m.http, asked(m) }, { count, 1 })
  -- Also in the middle of a save, and while it loads.
  m = trying()
  pick(m, "card_earth")
  press(m, "wear")
  m.receive("Char.Flair", fixtures["Char.Flair"])
  m.advance(0)
  t.eq({ StickMUD.state.saving, m.widget(ending .. "wear14").visible }, { nil, true })
  reply(m, look({}, { card = "earth" }))
  t.eq(StickMUD.state.flair.choices.card, "water")
  service(m)
  t.eq({ said(m, own .. "says"), StickMUD.state.flair }, { loading })
  m.receive("Char.Flair", fixtures["Char.Flair"])
  m.advance(0)
  t.eq({ said(m, own .. "says"), said(m, own .. "card_title") }, { nil, "Card color" })
  -- A message without a body turns the service off too, and leaves nothing to show.
  service(m)
  m.receive("Char.Flair", "")
  m.advance(0)
  t.eq({ StickMUD.panels.there("flair"), StickMUD.panels.isVisible("flair") }, { false, false })
end)

t.test("Char.Look.Info while the old system shows Your flair loads the new one", function()
  local m = playing()
  m.receive("Char.Flair", fixtures["Char.Flair"])
  m.advance(0)
  openFlair(m)
  pick(m, "scene_fire")
  service(m)
  t.eq({ StickMUD.panels.isVisible("flair"), said(m, own .. "says"), StickMUD.state.flair }, { true, loading })
  answer(m, 1)
  pass(m, "p1")
  reply(m, look())
  t.eq({ chosen(m, "scene_fire"), StickMUD.panels.defs.flair:note() }, { true, "Fabled, thank you" })
  t.eq(m.widget(card .. "band").moviePaused, false, "and what moves goes on")
  -- With another text size in between the page is a new one, and what was typed is still there.
  m.type(field, "Draft")
  service(m, { url = "http://127.0.0.1:7720" })
  StickMUD.settings.set("textSize", { flair = 16 })
  m.advance(0)
  t.eq(said(m, own .. "says"), loading)
  reply(m, sent)
  m.advance(2)
  pass(m, "p2")
  reply(m, look())
  t.eq({ getCmdLine(field), chosen(m, "scene_fire") }, { "Draft", true })
end)

t.test("an unknown tier or a missing choice breaks nothing", function()
  local m = trying('{"tier": "Mythic", "words": "", "shown": true, "choices": {"card": "fire"}}')
  t.eq({ StickMUD.state.flair.tier, StickMUD.state.flair.choices.sweep }, { 0, "none" })
  local null = yajl.null
  for _, data in ipairs({ { choices = null, shown = null, tier = null, words = null, words_blocked = null },
    { choices = "x", shown = "yes", tier = {}, words = {}, words_blocked = 1 },
    { choices = { card = {}, name = null, scene = 5 }, shown = 1, tier = 6, words = 5 } }) do
    m = trying(yajl.to_string(data))
    local flair = StickMUD.state.flair
    t.eq({ flair.tier, flair.shown, flair.blocked, flair.words, flair.choices.card, flair.choices.name,
      flair.choices.scene }, { 0, false, false, nil, "gold", "plain", "none" })
    t.eq({ said(m), m.debug }, { "You're wearing this.", {} })
  end
  -- Without choices or shown it is no look.
  for _, text in ipairs({ '{"tier": "Fabled", "shown": true}', '{"tier": "Fabled", "choices": {}}', "{}", "[]",
    "<html>", '{"choices": {"card"', '{"refused": "No."}' }) do
    m = trying(text)
    m.advance(2)
    pass(m, "p2")
    reply(m, text)
    t.eq({ said(m, own .. "says"), StickMUD.state.flair, #m.http, m.debug }, { cant, nil, 3, {} }, text)
  end
end)

t.test("a mark that nobody has is on no preview", function()
  local m = playing()
  service(m)
  openFlair(m)
  answer(m, 1, changed(function(data) data.marks = {} end))
  pass(m, "p1")
  reply(m, look({ tier = "God-like" }))
  t.eq(StickMUD.state.flair.marks, { heart = math.huge, line = math.huge })
  local function shows(name)
    local widget = m.widget(name)
    return widget ~= nil and widget.visible
  end
  t.eq({ shows(card .. "mark_support"), shows("sm_panel_flair_look_edge") }, { false, false })
  StickMUD.state.flair.marks = { heart = 10, line = 10 }
  StickMUD.panels.refresh("flair")
  m.advance(0)
  t.eq({ shows(card .. "mark_support"), shows("sm_panel_flair_look_edge") }, { true, true })
  -- The heart goes by its mark and not by there being a tier.
  StickMUD.state.flair.tier, StickMUD.state.flair.marks = 1, { heart = 2, line = 3 }
  StickMUD.panels.refresh("flair")
  m.advance(0)
  t.eq(shows(card .. "mark_support"), false)
end)

t.test("a tier's name from the service is only a text, however long it is", function()
  local names = { "<b>A & B", "A tier" .. (" with a long name"):rep(4) }
  for _, size in ipairs({ { 1440, 900 }, { 1000, 700 }, { 800, 600 } }) do
    for _, text in ipairs({ 14, 18, 24 }) do
      local note = table.concat({ size[1], size[2], text }, " ")
      local m = playing({ width = size[1], height = size[2] })
      StickMUD.settings.set("textSize", { flair = text })
      service(m)
      openFlair(m)
      answer(m, 1, (sent:gsub('"Mythical"', '"' .. names[1] .. '"'):gsub('"Unearthly"', '"' .. names[2] .. '"')))
      pass(m, "p1")
      reply(m, look())
      t.eq({ said(m, own .. "edge_tag"), m.widget(own .. "edge_tag").accessibleName }, { names[1],
        "Comes with " .. names[1] }, note)
      for _, one in ipairs({ "name_gale", "banner_fire", "scene_fire", "edge_gale", "crest_gale" }) do
        pick(m, one)
        local plan, line = StickMUD.panels.defs.flair.plan, m.widget(ending .. "line")
        local whole = m.widget("sm_drawer_back")
        t.ok(whole.y + whole.h - line.y <= plan.endHigh, note .. ": the end is higher than planned with " .. one)
      end
      for _, widget in ipairs(m.widgets()) do
        t.ok(not (widget.text or ""):find("<b>A & B", 1, true) and not (widget.tooltip or ""):find("<b>A", 1, true),
          note .. ": " .. widget.name)
      end
    end
  end
end)

t.test("the lines kept for a sentence go by the list of tiers", function()
  local m = trying(nil, nil, { width = 800, height = 600 })
  StickMUD.settings.set("textSize", { flair = 24 })
  m.advance(0)
  local before = m.widget(own .. "words_title").y
  local flair = t.copy(StickMUD.state.flair)
  flair.tiers[10].name = ("A tier with a very long name "):rep(4)
  StickMUD.state.flair = flair
  StickMUD.panels.refresh("flair")
  m.advance(0)
  t.ok(m.widget(own .. "words_title").y > before)
end)

t.test("the pass is nowhere but in the header", function()
  local secret = "secret-pass"
  local m = playing()
  service(m)
  openFlair(m)
  answer(m, 1)
  pass(m, secret)
  reply(m, look())
  pick(m, "scene_fire")
  press(m, "wear")
  lose(m)
  m.advance(2)
  pass(m, secret)
  lose(m)
  press(m, "wear")
  pass(m, "bad " .. secret)
  m.advance(1)
  local function has(what, seen)
    if type(what) == "string" then
      return what:find(secret, 1, true) ~= nil
    elseif type(what) == "table" and not seen[what] then
      seen[what] = true
      for key, value in pairs(what) do
        if has(key, seen) or has(value, seen) then
          return true
        end
      end
    end
    return false
  end
  t.eq({ has(m.debug, {}), has(m.files, {}), has(m.printed, {}), has(m.sent, {}), has(m.gmcpSent, {}) },
    { false, false, false, false, false })
  t.eq(has(StickMUD.state, {}), false)
  for _, one in ipairs(m.http) do
    t.ok(not has({ one.url, one.body or "" }, {}))
  end
  t.eq(last(m.http).headers.Authorization, "Bearer " .. secret)
  m.disconnect()
  t.eq(has(StickMUD.looks, {}), false, "and it is forgotten at the end")
end)

t.test("the pass is taken out of Mudlet's own table of messages", function()
  local m = playing()
  service(m)
  openFlair(m)
  answer(m, 1)
  pass(m, "p1")
  t.eq(last(m.http).headers.Authorization, "Bearer p1")
  t.eq(gmcp.Char.Look, { Info = { id = A, url = address } }, "and nothing else is")
  reply(m, look())
  -- Also one that nobody waits for.
  pass(m, "p2")
  t.eq(gmcp.Char.Look, { Info = { id = A, url = address } })
  t.eq(m.takeErrors(), {})
end)

t.test("neither a clock that is put back nor the end of the GUI leaves it waiting", function()
  local m = playing()
  service(m)
  openFlair(m)
  answer(m, 1)
  m.setClock(-3600)
  m.advance(2)
  t.eq(said(m, own .. "says"), cant)
  m = trying()
  pick(m, "scene_fire")
  press(m, "wear")
  StickMUD.app.stop()
  t.eq({ StickMUD.state.saving, StickMUD.state.flair, m.timerCount() }, { [3] = 0 })
  m.start()
  service(m)
  t.eq(StickMUD.panels.there("flair"), true)
  openFlair(m)
  t.eq(said(m, own .. "says"), loading)
end)
