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
  m.receive("Char.Look", t.copy({ id = A, url = address }, changes))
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

t.test("the panel thanks a player by the tier that the game told of", function()
  local m = signedIn()
  m.receive("Char.Flair", t.copy(fixtures["Char.Flair"], { tier = 5 }))
  service(m)
  open(m)
  local thanks = "Thank you for supporting StickMUD. Your tier is Fabled."
  t.eq(words(m)[1], thanks, "by the nine that its number counts")
  answer(m, 1)
  t.eq(words(m)[1], thanks)
  -- As "Your flair" will tell of it, with the tiers of the service.
  StickMUD.state.flair = { tier = 2, tiers = StickMUD.looks.tiers().list }
  StickMUD.bus.emit("flair")
  m.advance(0)
  t.eq(words(m)[1], "Thank you for supporting StickMUD. Your tier is Exceptional.")
  t.eq(StickMUD.support.list(), StickMUD.state.flair.tiers)
  t.eq(#m.http, 1)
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
