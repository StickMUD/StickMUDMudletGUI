local t = require("harness")
local fixtures = require("fixtures")

local A, B, C, D = ("a"):rep(32), ("b"):rep(32), ("c"):rep(32), ("d"):rep(32)
local address = "https://supporters.stickmud.com"
local ask = "https://supporters%.stickmud%.com/looks%?ids="
local list = "sm_panel_players_list_"

local function row(name, changes)
  return t.copy({ name = name, level = 88, race = "elf", guild = "mage", gender = "female", coder = 0, afk = 0,
    opt_in_pk = 0, exprate_hour = 0 }, changes)
end

local function signIn(m, name)
  m.connect()
  m.receive("Char.Name", { name = name, fullname = name })
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { name = name, fullname = name }))
end

-- Rowena is signed in with these players, and no panel shows them yet.
local function signedIn(rows)
  local m = t.mudlet{ width = 1440, height = 900 }
  m.start()
  signIn(m, "Rowena")
  m.receive("Game.Players.List", rows)
  m.advance(0)
  if StickMUD.panels.isVisible("players") then
    error("the Players panel is there before a test opens it")
  end
  return m
end

local function service(m, changes)
  m.receive("Char.Look.Info", t.copy({ id = A, url = address }, changes))
end

-- The same with the service on and the Players panel open, so that the first request is on its way.
local function watching(rows)
  local m = signedIn(rows or { row("ann", { id = A }), row("bob", { id = B }) })
  service(m)
  StickMUD.panels.open("players")
  m.advance(0)
  return m
end

local function looks(all)
  return yajl.to_string({ looks = all })
end

local function hearts(...)
  local all = {}
  for _, id in ipairs({ ... }) do
    all[id] = { marks = { "heart" } }
  end
  return looks(all)
end

local function player(name)
  for _, one in ipairs(StickMUD.state.players) do
    if one.name == name then
      return one
    end
  end
end

local function hasHeart(name)
  return player(name).heart
end

-- The ids that a request asks for.
local function idsOf(request)
  local ids = {}
  for id in request.url:match("%?ids=([^#]*)#%d+$"):gmatch("[^,]+") do
    ids[#ids + 1] = id
  end
  return ids
end

local function plain(text)
  return (text:gsub("<[^>]*>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&#39;", "'")
    :gsub("&amp;", "&"))
end

-- ---- Asking for looks -------------------------------------------------------------------------------------------

t.test("without Char.Look.Info nothing asks the service", function()
  local m = signedIn({ row("ann", { id = A }), row("bob", { id = B }) })
  StickMUD.panels.open("players")
  m.advance(300)
  t.eq(m.http, {})
end)

t.test("Char.Look.Info counts once, though Mudlet raises the event of Char.Look as well", function()
  local m = signedIn({ row("ann", { id = A }) })
  local count = 0
  StickMUD.bus.on("flair", "test", function() count = count + 1 end)
  service(m)
  t.eq({ count, StickMUD.looks.active() }, { 1, true })
  m.receive("Char.Look.Pass", { token = "late", expires_in = 600 })
  t.eq({ count, m.takeErrors() }, { 1, {} })
end)

t.test("the players on screen are asked for in one request", function()
  local m = signedIn({ row("ann", { id = A }), row("bob", { id = B }), row("guest") })
  service(m)
  StickMUD.panels.open("players")
  m.advance(0)
  t.eq(#m.http, 1)
  t.ok(m.http[1].url:find(ask .. A .. "," .. B .. "#%d+$"))
  t.eq({ m.http[1].method, m.http[1].headers }, { "GET", {} })
  m.answer(1, '{"looks": {"' .. B .. '": {"marks": ["heart", "line"], "flair": {"name": "fire"}, "words": "Hi"}}}')
  local bob = StickMUD.state.players[2]
  t.eq({ bob.heart, bob.line, bob.words, bob.flair.name, bob.flair.card }, { true, true, "Hi", "fire", "gold" })
  t.eq(StickMUD.state.players[1].heart, false, "one that the answer leaves out has no flair")
  StickMUD.panels.refresh("players")
  m.advance(5)
  t.eq(#m.http, 1, "what is known is not asked for again")
end)

t.test("only our own addresses are used", function()
  for _, url in ipairs({ "http://supporters.stickmud.com", "https://stickmud.com.example.net", "https://example.net",
    "https://notstickmud.com", "https://x@example.net/.stickmud.com", "https://supporters.stickmud.com/a",
    "https://supporters.stickmud.com?x", "http://127.0.0.1.example.net:80", "", 5, {},
    "https://supporters.stickmud.com//", "https://supporters.stickmud.com\n", "https://supporters.stickmud.com:81",
    "https://.stickmud.com", "https://x@supporters.stickmud.com", "http://localhost", "http://localhost:80@a.net" }) do
    local m = signedIn({ row("bob", { id = B }) })
    m.receive("Char.Look.Info", { id = A, url = url })
    StickMUD.panels.open("players")
    m.advance(1)
    t.eq({ #m.http, StickMUD.looks.active(), StickMUD.state.look }, { 0, false }, tostring(url))
    t.eq(#m.debug, 1, "one line says so")
    t.ok(type(url) ~= "string" or url == "" or not m.debug[1]:find(url, 1, true), "and does not repeat it")
  end
  for _, url in ipairs({ "https://supporters.stickmud.com", "https://supporters-staging.stickmud.com/",
    "https://stickmud.com", "http://127.0.0.1:7720", "http://localhost:7720" }) do
    local m = signedIn({ row("bob", { id = B }) })
    m.receive("Char.Look.Info", { id = A, url = url })
    t.eq(StickMUD.looks.active(), true, url)
    StickMUD.panels.open("players")
    m.advance(0)
    t.eq((m.http[1].url:gsub("#%d+$", "")), url:gsub("/$", "") .. "/looks?ids=" .. B)
  end
end)

t.test("a wrong address leaves the right one in use", function()
  local m = watching()
  m.answer(1, hearts(B))
  service(m, { id = C, url = "https://example.net" })
  t.eq({ StickMUD.looks.active(), StickMUD.state.look, hasHeart("bob") }, { true, { id = A }, true })
end)

t.test("the same Char.Look.Info again asks for nothing, and a new address for all", function()
  local m = watching()
  m.answer(1, hearts(B))
  service(m)
  m.advance(1)
  t.eq({ #m.http, hasHeart("bob") }, { 1, true })
  service(m, { url = "http://127.0.0.1:7720" })
  t.eq({ #m.http, hasHeart("bob") }, { 2, false })
  t.has(m.http[2].url, "http://127.0.0.1:7720/looks?ids=" .. A .. "," .. B)
end)

t.test("250 players are three requests, one after the other", function()
  local rows, seen = {}, {}
  for i = 1, 250 do
    rows[i] = row(string.format("p%03d", i), { id = string.format("%032x", i) })
  end
  local m = watching(rows)
  for n, count in ipairs({ 100, 100, 50 }) do
    m.advance(1)
    t.eq(#m.http, n)
    local ids = idsOf(m.http[n])
    t.eq(#ids, count)
    for _, id in ipairs(ids) do
      seen[id] = true
    end
    m.answer(n, hearts(unpack(ids)))
  end
  m.advance(100)
  t.eq({ #m.http, table.size(seen) }, { 3, 250 })
  for _, one in ipairs(StickMUD.state.players) do
    t.ok(one.heart, one.name)
  end
end)

t.test("one failure is the wait for all of a long list", function()
  local rows = {}
  for i = 1, 250 do
    rows[i] = row(string.format("p%03d", i), { id = string.format("%032x", i) })
  end
  local m = watching(rows)
  m.fail(1, "Connection refused")
  m.advance(59)
  t.eq(#m.http, 1)
  m.advance(1)
  t.eq(#m.http, 2)
  m.fail(2, "Connection refused")
  m.advance(119)
  t.eq(#m.http, 2)
  m.advance(1)
  t.eq(#m.http, 3)
end)

t.test("two players with one id are asked for once", function()
  local m = watching({ row("ann", { id = B }), row("bob", { id = B }) })
  t.eq(idsOf(m.http[1]), { B })
end)

t.test("what is shown is asked for again after two minutes", function()
  local m = watching()
  m.answer(1, hearts(B))
  m.advance(119)
  t.eq(#m.http, 1)
  m.advance(1)
  t.eq(#m.http, 2)
  t.eq(idsOf(m.http[2]), { A, B })
  m.answer(2, looks({}))
  t.eq(hasHeart("bob"), false, "what the answer leaves out now is gone")
  StickMUD.panels.open("players")
  t.eq(StickMUD.panels.isVisible("players"), false)
  m.advance(300)
  t.eq(#m.http, 2, "nothing after the panel was put away")
end)

t.test("a player who comes later is asked for alone", function()
  local m = watching()
  m.answer(1, hearts(B))
  m.advance(10)
  m.receive("Game.Players.List", { row("ann", { id = A }), row("bob", { id = B }), row("cat", { id = C }) })
  t.eq({ hasHeart("bob"), hasHeart("cat") }, { true, false })
  m.advance(0)
  t.eq({ #m.http, idsOf(m.http[2]) }, { 2, { C } })
end)

t.test("a card asks again when its look is older than a minute", function()
  local m = watching()
  m.answer(1, hearts(B))
  m.advance(30)
  StickMUD.card.open("bob")
  m.advance(0)
  t.eq(#m.http, 1)
  StickMUD.card.close()
  m.advance(31)
  t.eq(#m.http, 1)
  StickMUD.card.open("bob")
  m.advance(0)
  t.eq(#m.http, 2)
  t.eq(idsOf(m.http[2]), { B, A }, "the others on screen go along")
  m.advance(0)
  m.answer(2, hearts(B))
  m.receive("Game.Players.Info", row("bob", { id = B, level = 89 }))
  m.advance(58)
  t.eq(#m.http, 2, "a card that stays open does not ask each minute")
end)

t.test("a card of somebody whom no list has yet asks once the game has answered", function()
  local m = signedIn({ row("ann", { id = A }) })
  service(m)
  StickMUD.card.open("bob")
  m.advance(0)
  t.eq(m.http, {})
  m.receive("Game.Players.Info", row("bob", { id = B }))
  m.advance(0)
  t.eq(idsOf(m.http[1]), { B })
  m.answer(1, looks({ [B] = { marks = { "heart" }, words = "Hi" } }))
  m.advance(0)
  local bob = StickMUD.state.details.bob
  t.eq({ bob.heart, bob.words, plain(m.widget("sm_popup_words").text) }, { true, "Hi", "Hi" })
  StickMUD.card.close()
  m.advance(300)
  t.eq(#m.http, 1, "nothing after it closed")
end)

-- The service is on, no panel is there, and each request is answered at once. heard(ids) is told of each one. The
-- results are the Mudlet, pass(seconds), which lets time pass, and show(from, to), which has the players with these
-- numbers on screen.
local function showing(heard)
  local m, answered = t.mudlet{}, 0
  local function answerAll()
    while m.http[answered + 1] do
      answered = answered + 1
      heard(idsOf(m.http[answered]))
      m.answer(answered, looks({}))
    end
  end
  StickMUD.looks.start()
  StickMUD.looks.use(address)
  return m, function(seconds)
    for _ = 1, seconds do
      m.advance(1)
      answerAll()
    end
  end, function(from, to)
    local ids = {}
    for i = from, to do
      ids[#ids + 1] = string.format("%032x", i)
    end
    StickMUD.looks.show("test", ids)
    answerAll()
  end
end

t.test("players who come one after the other are soon asked for together", function()
  for _, case in ipairs({ { 5, 37, 31 }, { 60, 7, 31 }, { 150, 3, 62 } }) do
    local count, apart, most = unpack(case)
    local m, pass, show = showing(function() end)
    for i = 1, count do
      show(1, i)
      pass(apart)
    end
    local before = #m.http
    pass(3600)
    local sent = #m.http - before
    t.ok(sent >= 29 and sent <= most, string.format("%d players: %d requests in an hour", count, sent))
  end
end)

t.test("more players than one request has room for are all asked for again in time, and once in a round", function()
  local now, last, round, sizes = 0, {}, {}, {}
  local _, pass, show = showing(function(ids)
    if table.size(round) == 150 then
      round = {}
    end
    sizes[#sizes + 1] = #ids
    for _, id in ipairs(ids) do
      t.ok(not round[id], "twice in one round")
      t.ok(now - (last[id] or now) <= 121, "too late")
      round[id], last[id] = true, now
    end
  end)
  show(1, 150)
  for _ = 1, 1200 do
    now = now + 1
    pass(1)
  end
  t.eq({ #sizes, sizes[1], sizes[2], sizes[21], sizes[22] }, { 22, 100, 50, 100, 50 })
  t.eq(table.size(last), 150)
  for _, at in pairs(last) do
    t.ok(now - at <= 121, "not again")
  end
end)

t.test("whoever has to be asked for goes first, and looks of a minute ago fill the request up", function()
  local requests = {}
  local _, pass, show = showing(function(ids) requests[#requests + 1] = ids end)
  show(1, 130)
  t.eq(#requests, 2)
  pass(59)
  show(1, 131)
  t.eq(requests[3], { string.format("%032x", 131) }, "a newer look doesn't go along")
  pass(1)
  show(1, 133)
  t.eq({ #requests, #requests[4] }, { 4, 100 })
  t.eq({ requests[4][1], requests[4][2] }, { string.format("%032x", 132), string.format("%032x", 133) })
  t.eq(table.contains(requests[4], string.format("%032x", 131)), false)
end)

-- ---- Failures ---------------------------------------------------------------------------------------------------

t.test("after a failure it waits a minute, then longer, up to ten", function()
  local m = watching()
  m.answer(1, hearts(B))
  m.advance(120)
  -- When requests go out from here on, each of which fails at once.
  local function failures(seconds)
    local times = {}
    for second = 0, seconds do
      if #m.http > 1 and not times[#m.http] then
        times[#m.http] = second
        m.fail(#m.http, "Error transferring " .. m.http[#m.http].url .. " - server replied: File not found")
        t.eq(hasHeart("bob"), true, "the rows keep their hearts")
      end
      m.advance(second < seconds and 1 or 0)
    end
    return { unpack(times, 2, #m.http) }
  end
  t.eq(failures(2100), { 0, 60, 180, 420, 900, 1500, 2100 })
  m.advance(600)
  m.answer(#m.http, hearts(B))
  local sent = #m.http
  m.advance(120)
  t.eq(#m.http, sent + 1)
  m.fail(#m.http, "Connection refused")
  m.advance(59)
  t.eq(#m.http, sent + 1)
  m.advance(1)
  t.eq(#m.http, sent + 2, "a good answer puts the wait back to a minute")
  t.eq(m.debug, {})
end)

t.test("no answer in 20 seconds is a failure, and the late one is dropped", function()
  local m = watching()
  m.advance(79)
  t.eq(#m.http, 1)
  m.advance(1)
  t.eq(#m.http, 2, "20 seconds and a minute later")
  m.answer(1, hearts(A, B))
  t.eq({ hasHeart("bob"), #m.http }, { false, 2 })
  m.answer(2, hearts(B))
  t.eq({ hasHeart("ann"), hasHeart("bob") }, { false, true })
end)

t.test("an answer that is no answer counts as a failure", function()
  local function wrong(body, note)
    local m = watching()
    if not body then
      -- Mudlet's null is no nil.
      yajl.to_value = function() return newproxy() end
    end
    m.answer(1, body or "null")
    t.eq({ hasHeart("bob"), hasHeart("ann") }, { false, false }, note)
    m.advance(59)
    t.eq(#m.http, 1, note)
    m.advance(1)
    t.eq({ #m.http, #m.debug }, { 2, 0 }, note)
  end
  for _, body in ipairs({ "<html>", '{"looks": ', "[]", '{"looks": [{"marks": ["heart"]}]}', '{"looks": "x"}', "null",
    "", "5", '[{"looks": {}}]' }) do
    wrong(body, body)
  end
  wrong(nil, "yajl.null")
end)

t.test("a mistake while an answer is read is a failure like the others", function()
  for _, name in ipairs({ "lookOf", "redress" }) do
    local m = watching()
    local right = StickMUD.state[name]
    StickMUD.state[name] = function() error("a mistake") end
    m.answer(1, hearts(B))
    StickMUD.state[name] = right
    t.eq(#m.takeErrors(), 1, name)
    m.receive("Game.Players.List", { row("bob", { id = B }), row("cat", { id = C }) })
    m.advance(59)
    t.eq(#m.http, 1, name)
    m.advance(1)
    t.eq(#m.http, 2, name)
    m.answer(2, hearts(B, C))
    t.eq(hasHeart("cat"), true, name)
  end
end)

t.test("a computer's clock that is put back holds nothing for long", function()
  -- With a request on its way.
  local m = watching()
  m.setClock(-3600)
  m.advance(1)
  m.answer(1, hearts(B))
  t.eq(hasHeart("bob"), false, "it is over")
  m.advance(60)
  t.eq(#m.http, 2)
  -- With looks that are known.
  m.answer(2, hearts(B))
  m.setClock(-3600)
  m.advance(1)
  t.eq(#m.http, 3)
  m.answer(3, hearts(B))
  m.advance(119)
  t.eq(#m.http, 3)
  m.advance(1)
  t.eq(#m.http, 4)
  -- With a wait after a failure, which begins anew at the most.
  m.fail(4, "Connection refused")
  m.setClock(-3600)
  m.advance(59)
  t.eq(#m.http, 4)
  m.advance(2)
  t.eq(#m.http, 5)
  -- With a card that opens.
  m.answer(5, hearts(B))
  StickMUD.panels.open("players")
  m.setClock(-3600)
  m.advance(1)
  t.eq(#m.http, 5)
  StickMUD.card.open("bob")
  t.eq({ #m.http, idsOf(m.http[6]) }, { 6, { B } })
end)

t.test("a request that Mudlet refuses is a failure", function()
  local m = signedIn({ row("bob", { id = B }) })
  service(m, { url = "http://127.0.0.1:99999" })
  StickMUD.panels.open("players")
  m.advance(1)
  t.eq({ #m.http, m.calls.getHTTP }, { 0, 1 })
  m.advance(59)
  t.eq(m.calls.getHTTP, 1)
  m.advance(1)
  t.eq(m.calls.getHTTP, 2)
end)

-- ---- What a look can be -----------------------------------------------------------------------------------------

t.test("parts, values and marks that the package doesn't know are the default", function()
  for _, look in ipairs({ '{"marks": ["crown", 5], "flair": {"card": "plasma", "hat": "red"}, "words": 7}',
    '{"marks": "heart", "flair": "gold", "words": {}}', '{"flair": {"card": 5}}', '"heart"', "[]", "7" }) do
    local m = watching()
    m.answer(1, '{"looks": {"' .. B .. '": ' .. look .. "}}")
    local bob = player("bob")
    t.eq({ bob.heart, bob.line, bob.flair }, { false, false, StickMUD.state.lookOf({}) }, look)
    t.eq({ bob.words, bob.tier }, { [2] = 0 }, look)
    m.advance(1)
  end
end)

t.test("words are drawn as text", function()
  local m = watching({ row("bob", { id = B }) })
  local odd = "<b>&lt;"
  m.answer(1, looks({ [B] = { words = odd } }))
  m.advance(0)
  local base
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.name:find("^" .. list .. "row%d+$") then
      base = widget
    end
  end
  t.eq(plain(m.widget(base.name .. "_text").text:gsub("<br/?>", " ")), "Bob " .. odd)
  t.has(plain(base.tooltip), "“" .. odd .. "”")
  t.has(base.accessibleName, odd)
  StickMUD.card.open("bob")
  m.advance(0)
  t.eq(plain(m.widget("sm_popup_words").text), odd)
end)

t.test("the list can come before Char.Look.Info or after it", function()
  local rows = { row("ann", { id = A }), row("bob", { id = B, tier = 5, words = "Old", flair = { card = "fire" } }),
    row("cat", { tier = 6 }) }
  local bob = row("bob", { id = B, tier = 5, words = "Old", flair = { card = "fire" }, age = "1d" })
  local made = {}
  for i, first in ipairs({ "list", "look" }) do
    local m = signedIn({})
    StickMUD.panels.open("players")
    if first == "look" then
      service(m)
    end
    m.receive("Game.Players.List", rows)
    m.receive("Game.Players.Info", bob)
    if first == "list" then
      m.advance(0)
      t.eq({ hasHeart("bob"), player("cat").line }, { true, true }, "the old system goes by the list")
      service(m)
    end
    m.advance(0)
    local before = { StickMUD.state.players, StickMUD.state.details }
    t.eq({ player("bob").words, hasHeart("bob"), player("cat").line, player("bob").tier }, { nil, false, false, 0 })
    m.answer(1, looks({ [B] = { marks = { "heart" }, words = "New", flair = { card = "wind" } } }))
    t.eq({ player("bob").words, hasHeart("bob"), hasHeart("cat") }, { "New", true, false })
    made[i] = { before, { StickMUD.state.players, StickMUD.state.details } }
  end
  t.eq(made[1], made[2])
end)

t.test("the game turns the service on while a card is open, and names the ids only then", function()
  local m = signedIn({ row("bob", { tier = 5 }) })
  StickMUD.card.open("bob")
  m.receive("Game.Players.Info", row("bob", { tier = 5, age = "1d" }))
  m.advance(0)
  service(m)
  t.eq({ hasHeart("bob"), #m.http }, { false, 0 })
  m.receive("Game.Players.List", { row("bob", { id = B, tier = 5 }) })
  m.advance(0)
  t.eq(idsOf(m.http[1]), { B })
  m.answer(1, hearts(B))
  t.eq({ hasHeart("bob"), StickMUD.state.details.bob.heart, StickMUD.state.details.bob.age }, { true, true, "1d" })
end)

t.test("new looks tell of each player that changed, and of no other", function()
  local m = watching()
  m.receive("Game.Players.Info", row("bob", { id = B, age = "1d" }))
  local told, lists = {}, 0
  StickMUD.bus.on("player", "test", function(name) told[#told + 1] = name end)
  StickMUD.bus.on("players", "test", function() lists = lists + 1 end)
  local before = StickMUD.state.details.bob
  m.answer(1, hearts(B))
  t.eq({ told, lists }, { { "bob" }, 1 })
  t.eq({ before.heart, StickMUD.state.details.bob.heart, StickMUD.state.details.bob.age }, { false, true, "1d" })
  m.advance(120)
  m.answer(2, hearts(B))
  t.eq({ told, lists }, { { "bob" }, 1 }, "the same looks again are no news")
end)

t.test("a character without an id has no flair and is in no request", function()
  local rows = { row("ann", { id = A }) }
  for i, id in ipairs({ ("b"):rep(31), ("b"):rep(33), ("B"):rep(32), ("g"):rep(32), 5, {}, "" }) do
    rows[#rows + 1] = row("p" .. i, { id = id, tier = 5, words = "Hi", flair = { card = "fire" } })
  end
  rows[#rows + 1] = row("guest", { tier = 5 })
  local m = watching(rows)
  t.eq({ #m.http, idsOf(m.http[1]) }, { 1, { A } })
  m.answer(1, hearts(A, ("b"):rep(31), ("B"):rep(32)))
  for _, one in ipairs(StickMUD.state.players) do
    t.eq({ one.heart, one.words, one.flair.card }, { one.name == "ann", nil, "gold" }, one.name)
  end
  service(m, { id = "x" })
  t.eq({ StickMUD.looks.active(), StickMUD.state.look }, { true, {} }, "a guest sees the others' looks")
end)

-- ---- The end of it ----------------------------------------------------------------------------------------------

t.test("Char.Flair after Char.Look.Info goes back to the old system", function()
  local m = watching()
  m.answer(1, looks({ [B] = { marks = { "heart" }, words = "New" } }))
  StickMUD.card.open("bob")
  m.advance(120)
  t.eq(#m.http, 2)
  m.receive("Char.Flair", fixtures["Char.Flair"])
  t.eq({ StickMUD.looks.active(), StickMUD.state.look, StickMUD.state.flair.tier }, { [1] = false, [3] = 5 })
  m.answer(2, hearts(A))
  t.eq({ hasHeart("ann"), hasHeart("bob"), player("bob").words }, { false, true, "New" }, "until the next list")
  m.receive("Game.Players.List", { row("ann", { id = A, tier = 6, flair = { card = "fire" } }),
    row("bob", { id = B }) })
  local ann = player("ann")
  t.eq({ ann.tier, ann.heart, ann.line, ann.flair.card, hasHeart("bob") }, { 6, true, true, "fire", false })
  m.advance(300)
  t.eq(#m.http, 2)
  t.eq(m.widget("sm_popup_words").visible, false, "the open card follows")
  -- Mudlet raises the event of Char.Look for this one as well.
  m.receive("Char.Look.Pass", { token = "late", expires_in = 600 })
  m.advance(1)
  t.eq({ StickMUD.looks.active(), #m.http }, { false, 2 })
end)

t.test("the look of the character before is dropped", function()
  local m = watching()
  m.disconnect()
  t.eq({ StickMUD.looks.active(), StickMUD.state.look }, { false })
  signIn(m, "Tamsin")
  m.receive("Game.Players.List", { row("bob", { id = B }), row("dan", { id = D }) })
  m.advance(0)
  t.eq(#m.http, 1, "not before the game says so again")
  service(m, { id = C })
  t.eq({ StickMUD.state.look.id, #m.http, idsOf(m.http[2]) }, { C, 2, { B, D } })
  m.answer(1, hearts(B, D))
  t.eq({ hasHeart("bob"), hasHeart("dan") }, { false, false })
  m.answer(2, hearts(D))
  t.eq({ hasHeart("bob"), hasHeart("dan") }, { false, true })
end)

t.test("another character without a new connection leaves the service too", function()
  local m = watching()
  m.receive("Char.Name", { name = "Tamsin", fullname = "Tamsin" })
  t.eq({ StickMUD.looks.active(), StickMUD.state.look }, { false })
  m.answer(1, hearts(B))
  t.eq(hasHeart("bob"), false)
end)

t.test("the uninstall takes the listeners along", function()
  for name, over in pairs({
    stop = function() StickMUD.app.stop() end,
    uninstall = function(m) m.raise("sysUninstallPackage", "StickMUD") end,
  }) do
    local m = t.mudlet{ width = 1440, height = 900 }
    local handlers, timers = m.handlerCount(), m.timerCount()
    m.start()
    signIn(m, "Rowena")
    m.receive("Game.Players.List", { row("bob", { id = B }) })
    service(m)
    StickMUD.panels.open("players")
    m.advance(0)
    StickMUD.card.open("bob")
    m.advance(0)
    t.eq(#m.http, 1)
    over(m)
    m.advance(0)
    -- The three that wait for a start, an install and an uninstall go with the package only.
    t.eq({ m.handlerCount(), m.timerCount() }, { name == "stop" and handlers or handlers - 3, timers }, name)
    m.answer(1, hearts(B))
    m.advance(300)
    t.eq({ #m.http, m.takeErrors() }, { 1, {} }, name)
  end
end)

t.test("looks.stop alone leaves no listener and no timer", function()
  local m = t.mudlet{}
  local handlers, timers = m.handlerCount(), m.timerCount()
  StickMUD.looks.start()
  StickMUD.looks.start()
  t.ok(m.handlerCount() > handlers)
  StickMUD.looks.use(address)
  StickMUD.looks.show("test", { A })
  t.eq({ #m.http, m.timerCount() }, { 1, timers + 1 })
  StickMUD.looks.stop()
  t.eq({ m.handlerCount(), m.timerCount(), StickMUD.looks.active() }, { handlers, timers, false })
  StickMUD.looks.show("test", { B })
  t.eq({ #m.http, m.timerCount() }, { 1, timers }, "and what is shown later starts none")
end)

t.test("a second start in the same session waits for Char.Look.Info, and uses no number twice", function()
  local m = watching()
  StickMUD.app.stop()
  m.start()
  t.eq({ StickMUD.looks.active(), StickMUD.state.look }, { false })
  service(m)
  StickMUD.looks.show("test", { B })
  t.ok(#m.http > 1)
  t.ok(m.http[1].url:match("#%d+$") ~= m.http[2].url:match("#%d+$"))
  m.answer(1, hearts(B))
  t.eq(StickMUD.looks.of(B).heart, false)
end)

-- ---- Other requests ---------------------------------------------------------------------------------------------

-- The service is on, and nothing is shown. ask(name, ...) makes a request whose end is noted in the second result.
local function asking()
  local m, ends = t.mudlet{}, {}
  StickMUD.looks.start()
  StickMUD.looks.use(address)
  return m, ends, function(name, method, path, pass, body)
    StickMUD.looks.request(method, path, { pass = pass, body = body,
      done = function(data) ends[#ends + 1] = { name, data } end,
      failed = function(inTime) ends[#ends + 1] = { name, inTime } end })
  end
end

-- The addresses without the service's part and the number.
local function paths(m)
  local made = {}
  for i, one in ipairs(m.http) do
    made[i] = one.method .. " " .. one.url:match("^https://supporters%.stickmud%.com(.-)#%d+$")
  end
  return made
end

t.test("one request is on its way at a time, and those with a pass go first", function()
  local m, ends, request = asking()
  request("first", "GET", "/tiers")
  request("second", "GET", "/looks?ids=" .. A)
  request("third", "GET", "/look", "p1")
  request("fourth", "PUT", "/look", "p1", '{"words":""}')
  t.eq(paths(m), { "GET /tiers" })
  m.answer(1, '{"a": 1}')
  t.eq(paths(m), { "GET /tiers", "GET /look" })
  m.fail(2, "Host requires authentication", { ["Content-Type"] = "application/json" })
  t.eq(m.http[3].body, '{"words":""}')
  m.answer(3, '{"refused": "No."}')
  m.answer(4, "{}")
  t.eq(paths(m), { "GET /tiers", "GET /look", "PUT /look", "GET /looks?ids=" .. A })
  t.eq(ends, { { "first", { a = 1 } }, { "third", true }, { "fourth", { refused = "No." } }, { "second", {} } })
  t.eq({ m.http[1].headers, m.http[2].headers.Authorization, m.http[3].headers.Authorization },
    { {}, "Bearer p1", "Bearer p1" })
  t.eq(m.timerCount(), 0, "nothing is shown and nothing on its way")
end)

t.test("a request ends once, in time or not, and its 20 seconds begin when it is sent", function()
  local m, ends, request = asking()
  request("first", "GET", "/a")
  request("second", "PUT", "/b", nil, "{}")
  m.advance(19)
  t.eq(ends, {})
  m.advance(1)
  t.eq({ ends, #m.http }, { { { "first", false } }, 2 })
  m.advance(19)
  t.eq(#ends, 1)
  m.answer(1, "{}")
  t.eq(#ends, 1)
  m.advance(1)
  t.eq(ends, { { "first", false }, { "second", false } })
  m.fail(2, "Connection refused")
  m.advance(60)
  t.eq({ #ends, m.timerCount() }, { 2, 0 })
end)

t.test("what one request asks for at its end goes out before what waits without a pass", function()
  local m, ends, request = asking()
  StickMUD.looks.request("GET", "/look", { pass = "p1", done = function() end, failed = function()
    request("again", "GET", "/look", "p2")
  end })
  request("waits", "GET", "/tiers")
  m.fail(1, "Host requires authentication")
  t.eq(paths(m), { "GET /look", "GET /look" })
  m.answer(2, "{}")
  m.answer(3, "{}")
  t.eq(ends, { { "again", {} }, { "waits", {} } })
end)

t.test("a mistake at the end of one request does not hold the next ones", function()
  local m, ends, request = asking()
  StickMUD.looks.request("GET", "/a", { done = function() error("a mistake") end, failed = function() end })
  request("next", "GET", "/b")
  m.answer(1, "{}")
  t.eq(#m.takeErrors(), 1)
  m.advance(1)
  m.answer(2, "{}")
  t.eq(ends, { { "next", {} } })
end)

t.test("a mistake after which nothing is shown any more does not hold the next request either", function()
  local m, ends, request = asking()
  StickMUD.looks.show("test", { A })
  m.answer(1, "{}")
  StickMUD.looks.request("GET", "/a", { failed = function() end, done = function()
    StickMUD.looks.show("test")
    error("a mistake")
  end })
  request("next", "GET", "/b")
  m.answer(2, "{}")
  t.eq(#m.takeErrors(), 1)
  m.advance(1)
  t.eq(#m.http, 3)
  m.answer(3, "{}")
  t.eq({ ends, m.timerCount() }, { { { "next", {} } }, 0 })
end)

t.test("a request that raises an error is a failure, and the next one goes out", function()
  local m, ends, request = asking()
  t.eq(pcall(request, "without a body", "PUT", "/a"), false)
  request("next", "GET", "/b")
  t.eq({ #m.takeErrors(), #m.http, ends }, { 1, 0, {} })
  m.advance(1)
  t.eq({ ends, #m.http }, { { { "without a body", true } }, 1 })
  m.answer(1, "{}")
  t.eq({ ends[2], m.timerCount() }, { { "next", {} }, 0 })
end)

t.test("after leave no request ends, neither the one on its way nor those that wait", function()
  local m, ends, request = asking()
  request("on its way", "GET", "/a")
  request("waits", "GET", "/b", "p1")
  StickMUD.looks.leave()
  request("too late", "GET", "/c")
  m.answer(1, "{}")
  m.advance(100)
  t.eq({ #m.http, ends, m.timerCount() }, { 1, {}, 0 })
  StickMUD.looks.use(address)
  t.eq(#m.http, 1)
end)

t.test("the answers of other packages' requests are left alone", function()
  local m, ends, request = asking()
  request("ours", "GET", "/a")
  getHTTP("https://example.net/x")
  getHTTP("https://example.net/x#17")
  m.answer(2, "{}")
  m.fail(3, "Connection refused")
  m.raise("sysGetHttpDone")
  -- Another address with the number that is waited for.
  local number = m.http[1].url:match("#%d+$")
  for _, other in ipairs({ "https://example.net/x" .. number, "https://supporters.stickmud.com/b" .. number }) do
    m.raise("sysGetHttpDone", other, "{}", {})
    m.raise("sysGetHttpError", "Connection refused", other, {})
  end
  t.eq(ends, {})
  m.answer(1, "{}")
  t.eq(#ends, 1)
end)

t.test("a pass is in a header and nowhere else", function()
  local m, _, request = asking()
  local pass = "secret-pass"
  request("a", "GET", "/look", pass)
  request("b", "PUT", "/look", pass, "{}")
  request("c", "GET", "/look", pass)
  m.fail(1, "Host requires authentication")
  m.answer(2, "<html>")
  m.advance(20)
  for _, one in ipairs(m.http) do
    t.eq(one.headers.Authorization, "Bearer " .. pass)
    t.ok(not one.url:find(pass, 1, true) and not (one.body or ""):find(pass, 1, true))
  end
  t.eq({ #m.http, m.debug, m.printed, m.takeErrors() }, { 3, {}, {}, {} })
  for _, file in pairs(m.files) do
    t.ok(not file:find(pass, 1, true))
  end
end)

-- ---- Tiers and links --------------------------------------------------------------------------------------------

local file = assert(io.open("tests/service/tiers.json"))
local tiersSent = file:read("*a")
file:close()

local function changedTiers(change)
  local data = yajl.to_value(tiersSent)
  change(data)
  return yajl.to_string(data)
end

-- The service is on, no panel shows looks, and somebody needs the tiers. told counts how often "tiers" came.
local function needing()
  local m = signedIn({})
  service(m)
  local told = { 0 }
  StickMUD.bus.on("tiers", "test", function() told[1] = told[1] + 1 end)
  StickMUD.looks.needTiers("test")
  return m, told
end

t.test("tiers are read into places, marks, parts and links", function()
  local m, told = needing()
  t.eq({ #m.http, StickMUD.looks.tiers(), StickMUD.looks.tiersFailed() }, { 1, nil, false })
  m.answer(1, tiersSent)
  local tiers = StickMUD.looks.tiers()
  t.eq({ told[1], StickMUD.looks.tiersFailed(), #tiers.list }, { 1, false, 10 })
  t.eq(tiers.list[1], { name = "Basic", adds = "A heart on your name and card." })
  t.eq({ tiers.places.Basic, tiers.places.Legendary, tiers.places["God-like"] }, { 1, 7, 10 })
  t.eq(tiers.marks, { heart = 1, line = 7 })
  t.eq(tiers.links, { { name = "Patreon", url = "https://www.patreon.com/stickmud" } })
  t.eq(tiers.parts.card, { gold = 0, fire = 0, water = 0, earth = 0, wind = 0, spirit = 0 })
  t.eq({ tiers.parts.name.plain, tiers.parts.name.gold, tiers.parts.movement.on, tiers.parts.sweep.gale },
    { 0, 2, 6, 10 })
  for part, values in pairs(StickMUD.state.looks) do
    t.eq(table.size(tiers.parts[part]), #values, part)
  end
  StickMUD.looks.needTiers("other")
  m.advance(700)
  t.eq({ #m.http, m.debug, m.takeErrors() }, { 1, {}, {} })
end)

t.test("parts and values that the package can't draw are left out", function()
  local m = needing()
  m.answer(1, changedTiers(function(data)
    data.parts.hat = { tall = "Basic", short = "Nobody" }
    data.parts.card.plasma = "Nobody"
    data.parts.card.fire = nil
    data.parts.banner = nil
    data.parts.frame = yajl.null
    data.parts.scene = "all"
  end))
  local parts = StickMUD.looks.tiers().parts
  t.eq({ parts.hat, parts.card.plasma, parts.card.fire, parts.card.gold }, { [4] = 0 })
  t.eq({ parts.banner, parts.frame, parts.scene }, { {}, {}, {} })
end)

t.test("a mark that nobody has is left out", function()
  local m = needing()
  m.answer(1, changedTiers(function(data)
    data.marks = { heart = yajl.null }
  end))
  t.eq(StickMUD.looks.tiers().marks, {})
  local n = needing()
  n.answer(1, changedTiers(function(data)
    data.marks = nil
    data.links = nil
  end))
  t.eq({ StickMUD.looks.tiers().marks, StickMUD.looks.tiers().links }, { {}, {} })
end)

t.test("tiers that make no sense are a failure", function()
  local function wrong(note, body)
    local m, told = needing()
    m.answer(1, body)
    t.eq({ StickMUD.looks.tiers(), StickMUD.looks.tiersFailed(), told[1], #m.debug, #m.takeErrors() },
      { [2] = true, [3] = 1, [4] = 0, [5] = 0 }, note)
    m.advance(59)
    t.eq(#m.http, 1, note)
    m.advance(1)
    t.eq(#m.http, 2, note)
  end
  for _, body in ipairs({ "<html>", "[]", "{}", '{"tiers": [], "parts": {}}', '{"tiers": {}, "parts": {}}' }) do
    wrong(body, body)
  end
  for note, change in pairs({
    ["no tiers"] = function(data) data.tiers = nil end,
    ["tiers that are null"] = function(data) data.tiers = yajl.null end,
    ["an empty list"] = function(data) data.tiers = {} end,
    ["a name twice"] = function(data) data.tiers[2].name = "Basic" end,
    ["a tier that is null"] = function(data) data.tiers[2] = yajl.null end,
    ["a name that is null"] = function(data) data.tiers[10].name = yajl.null end,
    ["an empty name"] = function(data) data.tiers[10].name = "" end,
    ["a name that is a number"] = function(data) data.tiers[10].name = 5 end,
    ["no description"] = function(data) data.tiers[3].description = nil end,
    ["a mark that needs a tier that isn't there"] = function(data) data.marks.line = "Nobody" end,
    ["a mark that is a number"] = function(data) data.marks.heart = 1 end,
    ["marks that are a text"] = function(data) data.marks = "heart" end,
    ["a part that needs a tier that isn't there"] = function(data) data.parts.edge.gale = "Nobody" end,
    ["a part that needs a number"] = function(data) data.parts.edge.gale = 8 end,
    ["no parts"] = function(data) data.parts = nil end,
  }) do
    wrong(note, changedTiers(change))
  end
end)

t.test("tiers are asked for again after longer waits, apart from those of looks", function()
  local m = watching()
  StickMUD.looks.needTiers("test")
  m.answer(1, hearts(B))
  m.fail(2, "Connection refused")
  local asked = 2
  for _, wait in ipairs({ 60, 120, 240, 480, 600, 600 }) do
    local function tierRequests()
      local count = 0
      for _, one in ipairs(m.http) do
        count = count + (one.url:find("/tiers#") and 1 or 0)
      end
      return count
    end
    local before = tierRequests()
    for _ = 1, wait - 1 do
      m.advance(1)
      while m.http[asked + 1] do
        asked = asked + 1
        t.ok(m.http[asked].url:find("/looks?", 1, true), "too early")
        m.answer(asked, hearts(B))
      end
    end
    t.eq(tierRequests(), before, tostring(wait))
    m.advance(1)
    t.eq(tierRequests(), before + 1, tostring(wait))
    asked = asked + 1
    m.fail(asked, "Connection refused")
  end
end)

t.test("without a need no tiers are asked for, and no timer runs", function()
  local m = signedIn({})
  local timers = m.timerCount()
  service(m)
  t.eq({ #m.http, m.timerCount() }, { 0, timers })
  StickMUD.looks.needTiers("test")
  m.fail(1, "Connection refused")
  StickMUD.looks.needTiers("test", false)
  m.advance(700)
  t.eq({ #m.http, m.timerCount(), StickMUD.looks.tiersFailed() }, { 1, timers, true })
  StickMUD.looks.needTiers("test")
  t.eq(#m.http, 2)
  m.answer(2, tiersSent)
  t.eq(m.timerCount(), timers)
end)

t.test("a computer's clock that is put back doesn't hold the tiers", function()
  local m = needing()
  m.fail(1, "Connection refused")
  m.setClock(-3600)
  m.advance(61)
  t.eq(#m.http, 2)
end)

t.test("the tiers are forgotten with the service and with its address", function()
  local m, told = needing()
  m.answer(1, tiersSent)
  service(m, { url = "http://127.0.0.1:7720" })
  t.eq({ StickMUD.looks.tiers(), #m.http }, { [2] = 2 })
  t.has(m.http[2].url, "http://127.0.0.1:7720/tiers#")
  m.answer(2, tiersSent)
  local before = told[1]
  StickMUD.looks.leave()
  t.eq({ StickMUD.looks.tiers(), StickMUD.looks.tiersFailed(), told[1] }, { [2] = false, [3] = before + 1 })
  m.advance(700)
  t.eq(#m.http, 2)
end)
