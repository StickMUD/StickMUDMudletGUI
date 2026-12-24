local t = require("harness")
local fixtures = require("fixtures")

-- A row of Game.Players.List as the game sends it.
local function row(name, level, race, guild, changes)
  return t.copy({ name = name, level = level, race = race, guild = guild, gender = "male", coder = 0, afk = 0,
    opt_in_pk = 0, exprate_hour = 0 }, changes)
end

local function everybody()
  return {
    row("bob", 88, "elf", "mage"),
    row("rowena", 60, "human", "druid", { gender = "female" }),
    row("orin", 61, "dwarf", "fighter", { afk = 1 }),
    row("mira", 47, "tiefling", "healer", { gender = "female", opt_in_pk = 1 }),
    row("tam", 3, "hobbit", "none"),
    row("tamarindo", 1, "human", "none", { coder = 400 }),
  }
end

-- Everything the game can tell of Bob.
local function bob(changes)
  return t.copy(row("bob", 88, "elf", "mage", {
    alignment = "good", age = "41d 6h", clan = "lantern", clan_name = "The Lanternwrights", clan_leader = 1,
    deity = "boccob", kingdom = "Tristeza", noble_title = "Baroness", top_rankings = { cast = 2, ["1h axe"] = 5 },
    top_sailing = { { route = "Tristeza to Chios", rank = 1, num = 4 } },
  }), changes)
end

-- Rowena, level 60, is signed in with five others, and the Players panel is in front.
local function window(options, list, status)
  local m = t.mudlet(options or { width = 1440, height = 900 })
  m.start()
  m.enter("main", "gui layout full")
  m.connect()
  m.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], t.copy({ name = "Rowena", fullname = "Rowena",
    race = "human", gender = "female", level = 60, class = "druid" }, status)))
  if not StickMUD.panels.isVisible("players") then
    StickMUD.panels.open("players")
  end
  m.receive("Game.Players.List", list or everybody())
  m.advance(0)
  -- The Character panel has asked about her.
  m.receive("Game.Players.Info", row("rowena", 60, "human", "druid", { gender = "female" }))
  m.advance(0)
  return m
end

local function plain(text)
  return (text:gsub("<br/?>", " "):gsub("<[^>]*>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"')
    :gsub("&#39;", "'"):gsub("&amp;", "&"))
end

local function visible(m, name)
  local widget = m.widget(name)
  return widget ~= nil and widget.visible
end

local function words(m, name)
  return visible(m, name) and plain(m.widget(name).text) or nil
end

local function sent(m)
  local made = {}
  while m.sent[1] do
    made[#made + 1] = table.remove(m.sent, 1)
  end
  return made
end

local function asked(m)
  local made = {}
  while m.gmcpSent[1] do
    made[#made + 1] = table.remove(m.gmcpSent, 1)
  end
  return made
end

-- ---- The list ---------------------------------------------------------------------------------------------------

local list = "sm_panel_players_list_"
local filter = "sm_panel_players_filter"

local function rows(m)
  local made = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.name:find("^" .. list .. "row%d+$") then
      local marks = {}
      for i = 1, 2 do
        marks[i] = words(m, widget.name .. "_action" .. i)
      end
      made[#made + 1] = { name = widget.name, y = widget.y, text = words(m, widget.name .. "_text"), marks = marks }
    end
  end
  table.sort(made, function(a, b) return a.y < b.y end)
  return made
end

local function shown(m)
  local made = {}
  for i, one in ipairs(rows(m)) do
    made[i] = table.concat({ one.text, unpack(one.marks) }, " | ")
  end
  return made
end

local function find(m, name)
  for _, one in ipairs(rows(m)) do
    if one.text:find("^" .. name) then
      return one
    end
  end
  error("no row says " .. name .. ", only: " .. table.concat(shown(m), ", "), 2)
end

t.test("staff come first under a heading, then the players by level, each with what they are and their marks",
  function()
    local m = window()
    t.eq(shown(m), { "Staff", "Tamarindo 1 human adventurer", "Players", "Bob 88 elf mage",
      "Orin 61 dwarf fighter | Away", "Rowena 60 human druid", "Mira 47 tiefling healer | PK",
      "Tam 3 hobbit adventurer" })
    local mira = find(m, "Mira").name
    t.has(m.widget(mira .. "_portrait").style, "art/races/tiefling-female.png")
    t.eq(m.widget(mira .. "_action1").tooltip, "Takes part in player killing")
    t.eq(m.widget(mira).accessibleName, "Mira, 47 tiefling healer, takes part in player killing")
    t.eq(m.widget(find(m, "Orin").name).accessibleName, "Orin, 61 dwarf fighter, away")
    t.eq(words(m, "sm_secondBottom_note"), "6 on")
  end)

t.test("without staff there are no headings", function()
  local m = window(nil, { row("bob", 88, "elf", "mage") })
  t.eq(shown(m), { "Bob 88 elf mage" })
end)

t.test("before the first list the panel says what will be there", function()
  local m = t.mudlet{ width = 1440, height = 900 }
  m.start()
  m.enter("main", "gui layout full")
  m.advance(0)
  t.eq(words(m, list .. "empty"), "Who is signed in shows here.")
  t.ok(not visible(m, "sm_secondBottom_note"), "a number that nobody told")
end)

t.test("the filter finds names, races and guilds, and stays across a refresh", function()
  local m = window()
  m.enter(filter, "ma")
  t.eq(shown(m), { "Staff", "Tamarindo 1 human adventurer", "Players", "Bob 88 elf mage", "Rowena 60 human druid" })
  t.eq(sent(m), {}, "what is typed there never goes to the game")
  local more = everybody()
  more[#more + 1] = row("magda", 12, "gnome", "thief")
  m.receive("Game.Players.List", more)
  m.advance(0)
  t.eq(shown(m), { "Staff", "Tamarindo 1 human adventurer", "Players", "Bob 88 elf mage", "Rowena 60 human druid",
    "Magda 12 gnome thief" })
  t.eq(getCmdLine(filter), "ma")
  m.enter(filter, "Elf  MAGE")
  t.eq(shown(m), { "Bob 88 elf mage" })
  m.enter(filter, "adventurer")
  t.eq(shown(m), { "Staff", "Tamarindo 1 human adventurer", "Players", "Tam 3 hobbit adventurer" })
  m.enter(filter, "b.b")
  t.eq(shown(m), {})
  m.enter(filter, " ")
  t.eq(#shown(m), 9)
  t.ok(not visible(m, "sm_panel_players_clear"), "a space is no filter")
  m.enter(filter, "100% [x]")
  t.eq(shown(m), {})
  t.eq(words(m, list .. "empty"), "Nobody matches “100% [x]”.")
  m.click("sm_panel_players_clear")
  t.eq(#shown(m), 9)
  t.eq(getCmdLine(filter), "")
  t.ok(not visible(m, "sm_panel_players_clear"))
end)

t.test("the filter works while the player types, and no refresh touches what is typed", function()
  local m = window()
  m.click(filter)
  m.type(filter, "ti")
  m.advance(1)
  t.eq(shown(m), { "Mira 47 tiefling healer | PK" })
  m.type(filter, "tie")
  m.receive("Game.Players.List", everybody())
  m.advance(0)
  t.eq(getCmdLine(filter), "tie")
  t.eq(m.keyboard(), filter)
end)

t.test("the filter stays when Mudlet empties a command line by itself", function()
  local m = window{ width = 1440, height = 900, autoClear = true }
  m.enter(filter, "elf")
  m.advance(1)
  t.eq(getCmdLine(filter), "elf")
  t.eq(shown(m), { "Bob 88 elf mage" })
end)

t.test("the filter tells a screen reader what it is", function()
  local m = window()
  t.has(m.widget(filter).style, 'qproperty-accessibleName: "Find a player by name, race or guild"')
  t.has(m.widget(filter).style, 'qproperty-placeholderText: "Find a player"')
end)

local function hundred()
  local made = {}
  for i = 1, 100 do
    made[i] = row(string.char(97 + i % 26, 97 + math.floor(i / 26)) .. "ob", 301 - i, "elf", "mage")
  end
  return made
end

t.test("of 100 players only the one that changed is drawn again", function()
  local m = window(nil, hundred())
  t.eq(#rows(m), 100)
  local before = m.changes()
  m.receive("Game.Players.List", hundred())
  m.advance(0)
  t.eq(m.changes(), before)
  local changed = hundred()
  changed[40].afk = 1
  m.receive("Game.Players.List", changed)
  m.advance(0)
  t.ok(m.changes() - before <= 20, "changes: " .. m.changes() - before)
  m.enter("main", "gui layout quiet")
  StickMUD.panels.open("players")
  m.advance(1)
  before = m.changes()
  m.advance(5)
  t.eq(m.changes(), before, "a second that passes changes nothing")
end)

-- ---- The card ---------------------------------------------------------------------------------------------------

local function on(part)
  return "sm_popup_" .. part
end

local function said(m, part)
  return words(m, on(part))
end

local function fact(m, id)
  local word = said(m, "facts_" .. id .. "_word")
  return word and word .. ": " .. said(m, "facts_" .. id .. "_value")
end

local function open(m, name)
  StickMUD.card.open(name)
  m.advance(0)
end

local function card(m, details)
  open(m, "Bob")
  if details ~= false then
    m.receive("Game.Players.Info", details or bob())
    m.advance(0)
  end
  asked(m)
  sent(m)
end

-- Every visible piece of the card lies inside it, and none that has words over another one.
local function sound(m)
  local at = m.widget("sm_over_card")
  local facts = m.widget(on("facts"))
  local width, height = getMainWindowSize()
  t.ok(at.x >= 0 and at.y >= 0 and at.x + at.w <= width and at.y + at.h <= height, "outside the window")
  local texts = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.name:find("^sm_popup_") and widget.kind ~= "scrollbox" then
      local inside = widget.name:find("^sm_popup_facts_")
      t.ok(widget.x >= at.x and widget.x + widget.w <= at.x + at.w, widget.name .. " beside the card")
      if inside then
        t.ok(facts and widget.y >= facts.y, widget.name)
      else
        t.ok(widget.y >= at.y and widget.y + widget.h <= at.y + at.h, widget.name .. " below the card")
        if widget.text ~= "" or widget.kind == "commandline" then
          texts[#texts + 1] = widget
        end
      end
    end
  end
  if facts and facts.visible then
    texts[#texts + 1] = facts
  end
  for i, a in ipairs(texts) do
    for j = i + 1, #texts do
      local b = texts[j]
      t.ok(a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y, a.name .. " and " .. b.name)
    end
  end
end

t.test("a click on a player opens the card with what the list knows, then with what the game answers", function()
  local m = window()
  asked(m)
  m.click(find(m, "Bob").name)
  m.advance(0)
  t.eq(asked(m), { 'Game.Players.Info "bob"' })
  t.eq(said(m, "name"), "Bob")
  t.eq(said(m, "who"), "Level 88 elf mage")
  t.has(m.widget(on("portrait")).style, "art/races/elf-male.png")
  t.eq({ fact(m, "kingdom1"), fact(m, "clan"), visible(m, on("mark_noble")) }, { nil, nil, false })
  m.receive("Game.Players.Info", bob())
  m.advance(0)
  t.eq(fact(m, "kingdom1"), "Kingdom: Tristeza, baroness")
  t.eq(fact(m, "clan"), "Clan: The Lanternwrights, leader")
  t.eq(fact(m, "rank1"), "Ranked: 2nd in cast")
  t.eq(fact(m, "rank2"), ": 5th in 1h axe")
  t.eq(fact(m, "sail1"), "Sailing: 1st, Tristeza to Chios")
  t.eq(fact(m, "deity"), "Follows: Boccob")
  t.eq(fact(m, "align"), "Alignment: good")
  t.eq(fact(m, "age"), "Age: 41d 6h")
  sound(m)
end)

t.test("a mark in the list does not look like a button, and the filter leaves room for its cross", function()
  local m = window()
  local away, pk = find(m, "Orin").name .. "_action1", find(m, "Mira").name .. "_action1"
  open(m, "Orin")
  t.eq(m.widget(away).style, m.widget(on("away")).style)
  t.eq(m.widget(pk).style, m.widget(away).style)
  m.enter(filter, "elf")
  local typed, cross = m.widget(filter), m.widget("sm_panel_players_clear")
  t.ok(typed.x + typed.w < cross.x, "the cross lies on the box")
end)

t.test("each mark is there only when it is earned, and says what for", function()
  local m = window()
  card(m, row("bob", 88, "elf", "mage", { alignment = "good", age = "41d" }))
  for _, id in ipairs({ "noble", "leader", "ranking", "deity" }) do
    t.ok(not visible(m, on("mark_" .. id)), id)
  end
  m.receive("Game.Players.Info", bob())
  m.advance(0)
  local tips = {}
  for i, id in ipairs({ "noble", "leader", "ranking", "deity" }) do
    tips[i] = m.widget(on("mark_" .. id)).tooltip
    t.eq(m.widget(on("mark_" .. id)).accessibleName, tips[i])
  end
  t.eq(tips, { "Baroness of Tristeza", "Leads The Lanternwrights",
    "2nd in cast, 5th in 1h axe, 1st in sailing Tristeza to Chios", "Follows Boccob" })
  m.receive("Game.Players.Info", bob{ top_rankings = { cast = 6 }, top_sailing = {}, clan_leader = 0 })
  m.advance(0)
  t.ok(not visible(m, on("mark_ranking")) and not visible(m, on("mark_leader")))
  t.eq(fact(m, "clan"), "Clan: The Lanternwrights")
end)

t.test("each link sends the command that shows what it names", function()
  local m = window()
  card(m)
  for id, command in pairs({ kingdom1 = "kingdoms Tristeza", clan = "clan members lantern", rank1 = "best cast",
    rank2 = "best 1h axe", sail1 = "shiptop 4", deity = "help boccob" }) do
    m.click(on("facts_" .. id))
    t.eq(sent(m), { "\\" .. command })
  end
  for _, id in ipairs({ "align", "age" }) do
    t.ok(m.widget(on("facts_" .. id)).accessibleRole ~= "button", id)
  end
  t.eq(m.widget(on("facts_clan")).accessibleName, "Clan: The Lanternwrights, leader")
end)

t.test("a ruler has a list of kingdoms, each with its own link", function()
  local m = window()
  card(m, bob{ kingdom = { "Asahi", "Ered-Mithrin" }, noble_title = "Supreme King" })
  t.eq({ fact(m, "kingdom1"), fact(m, "kingdom2"), fact(m, "title") },
    { "Kingdoms: Asahi", ": Ered-Mithrin", "Title: Supreme King" })
  t.eq(m.widget(on("mark_noble")).tooltip, "Supreme King of Asahi and Ered-Mithrin")
  m.click(on("facts_kingdom2"))
  t.eq(sent(m), { "\\kingdoms Ered-Mithrin" })
end)

t.test("what does not have the form of its kind is only text", function()
  local m = window()
  card(m, bob{ kingdom = "Tristeza;;quit", clan = "a;;b", clan_name = "<b>Lamps</b> & Co", deity = "Soth;;x",
    top_rankings = { ["cast;;quit"] = 1 }, top_sailing = {} })
  for _, id in ipairs({ "kingdom1", "clan", "rank1", "deity" }) do
    t.ok(m.widget(on("facts_" .. id)).accessibleRole ~= "button", id)
  end
  t.eq(fact(m, "clan"), "Clan: <b>Lamps</b> & Co, leader")
  t.ok(not m.widget(on("facts_clan_value")).text:find("<b>", 1, true))
end)

t.test("a god without a page in the game's help is not a link", function()
  local m = window()
  card(m, bob{ deity = "Skert" })
  t.eq(fact(m, "deity"), "Follows: Skert")
  t.ok(m.widget(on("facts_deity")).accessibleRole ~= "button")
end)

t.test("places are written as people say them", function()
  local m = window()
  local said = { [1] = "1st", [2] = "2nd", [3] = "3rd", [4] = "4th", [11] = "11th", [12] = "12th", [13] = "13th",
    [21] = "21st", [112] = "112th" }
  for rank, words in pairs(said) do
    card(m, bob{ top_rankings = { cast = rank }, top_sailing = {} })
    t.eq(fact(m, "rank1"), "Ranked: " .. words .. " in cast")
  end
end)

t.test("somebody without a kingdom, clan or guild has none of it on the card", function()
  local m = window()
  open(m, "Tam")
  m.receive("Game.Players.Info", row("tam", 3, "hobbit", "none", { alignment = "neutral", age = "2h" }))
  m.advance(0)
  t.eq(said(m, "who"), "Level 3 hobbit adventurer")
  t.eq({ fact(m, "kingdom1"), fact(m, "clan"), fact(m, "rank1"), fact(m, "deity") }, {})
  t.eq(fact(m, "align"), "Alignment: neutral")
  sound(m)
end)

t.test("away, staff and player killing are words on the card", function()
  local m = window()
  open(m, "orin")
  t.eq({ said(m, "away"), said(m, "staff"), said(m, "pk") }, { "Away" })
  open(m, "tamarindo")
  t.eq({ said(m, "staff"), said(m, "who") }, { "Staff", "Level 1 human adventurer" })
  t.ok(not visible(m, on("away")) and not visible(m, on("pk")))
  open(m, "mira")
  t.eq(said(m, "pk"), "PK")
  t.eq(m.widget(on("pk")).tooltip, "Takes part in player killing")
  local changed = everybody()
  changed[4].afk = 1
  m.receive("Game.Players.List", changed)
  m.advance(0)
  t.eq({ said(m, "away"), said(m, "name") }, { "Away", "Mira" })
end)

-- ---- Writing to somebody ----------------------------------------------------------------------------------------

t.test("the box sends one tell, empties itself and leaves the card open", function()
  local m = window()
  card(m)
  t.has(m.widget(on("tell")).style, 'qproperty-accessibleName: "Tell Bob"')
  t.has(m.widget(on("tell")).style, 'qproperty-placeholderText: "Tell Bob"')
  m.enter(on("tell"), "hello")
  t.eq(sent(m), { "\\tell bob hello" })
  t.eq(getCmdLine(on("tell")), "")
  t.ok(visible(m, on("name")))
  for _, nothing in ipairs({ "", "   ", "\n \n" }) do
    m.enter(on("tell"), nothing)
  end
  t.eq(sent(m), {})
  m.enter(on("tell"), "hello\nthere\27\nfriend ")
  t.eq(sent(m), { "\\tell bob hello there friend" })
end)

t.test("every tell goes out so that nothing the player has set in the game can change it", function()
  local m = window()
  card(m)
  m.enter(on("tell"), "it's late; drop all")
  t.eq(sent(m), { "\\tell bob it's late; drop all" })
  m.enter(on("tell"), "où est Orin")
  t.eq(sent(m), { "\\tell bob où est Orin" })
end)

t.test("what Mudlet would split is refused in words, and stays in the box to be changed", function()
  for _, autoClear in ipairs({ false, true }) do
    local m = window{ width = 1440, height = 900, autoClear = autoClear }
    card(m)
    m.click(on("tell"))
    m.enter(on("tell"), "hello;;drop all")
    m.advance(0)
    t.eq({ m.keyboard(), getConfig("autoClearInputLine") }, { on("tell"), autoClear })
    t.eq(sent(m), {})
    t.eq(said(m, "problem"), "Not sent. Mudlet splits a line at “;;”.")
    t.eq(getCmdLine(on("tell")), "hello;;drop all")
    t.eq(m.widget(on("problem")).liveRegion, "assertive")
    sound(m)
    m.enter(on("tell"), "hello")
    m.advance(0)
    t.eq({ m.keyboard(), getCmdLine(on("tell")) }, { on("tell"), "" }, "the next tell would be a command")
    t.eq(sent(m), { "\\tell bob hello" })
    t.ok(not visible(m, on("problem")))
  end
end)

t.test("a very long tell is refused in words, and one just short enough is sent", function()
  local m = window()
  card(m)
  m.enter(on("tell"), ("a"):rep(1001))
  m.advance(0)
  t.eq(sent(m), {})
  t.eq(said(m, "problem"), "Not sent. This is longer than 1,000 letters.")
  t.eq(#getCmdLine(on("tell")), 1001)
  m.enter(on("tell"), ("é"):rep(1000))
  t.eq(sent(m), { "\\tell bob " .. ("é"):rep(1000) })
end)

t.test("the keyboard goes to the box only by a click, and back when the card closes", function()
  local m = window()
  for _, close in ipairs({ function() m.command("Escape") end, function() m.click("sm_over_outside") end,
    function() StickMUD.card.close() end, function() m.click(find(m, "Mira").name) end, StickMUD.app.stop,
  }) do
    card(m)
    t.eq(m.keyboard(), "main")
    m.click(on("tell"))
    t.eq(m.keyboard(), on("tell"))
    close()
    m.advance(0)
    t.eq(m.keyboard(), "main")
    StickMUD.card.close()
  end
end)

t.test("nothing the player typed is lost when the list refreshes or details arrive", function()
  local m = window()
  card(m, false)
  m.click(on("tell"))
  m.type(on("tell"), "hello th")
  m.receive("Game.Players.Info", bob())
  local fewer = everybody()
  table.remove(fewer, 2)
  m.receive("Game.Players.List", fewer)
  m.advance(3)
  t.eq({ getCmdLine(on("tell")), m.keyboard(), said(m, "name") }, { "hello th", on("tell"), "Bob" })
end)

local function without(name)
  local fewer = {}
  for _, one in ipairs(everybody()) do
    fewer[#fewer + 1] = one.name ~= name and one or nil
  end
  return fewer
end

t.test("nothing but the player takes away the box, its text or the keyboard", function()
  local m = window()
  card(m)
  m.click(on("tell"))
  m.type(on("tell"), "can you ")
  local function widget()
    return Geyser.windowList.sm_over.windowList.sm_popup.windowList[on("tell")]
  end
  local box = widget()
  for _, one in ipairs({
    { "the list no longer has Bob", function() m.receive("Game.Players.List", without("bob")) end },
    { "the list has him again", function() m.receive("Game.Players.List", everybody()) end },
    { "his details", function() m.receive("Game.Players.Info", bob{ level = 89 }) end },
    { "no details", function()
      m.advance(11)
      StickMUD.state.player("bob")
      m.receive("Game.Players.Info", {})
    end },
    { "a larger text", function() StickMUD.settings.set("textSize", { players = 20 }) end },
    { "day", function() StickMUD.settings.set("theme", "day") end },
    { "a small window", function() m.resize(800, 600) end },
    { "a large window", function() m.resize(1440, 900) end },
    { "another layout", function() StickMUD.layout.setMode("quiet") end },
    { "a moment", function() m.receive("Game.Info", { event = "level" }) end },
    { "a party", function() m.receive("Group", fixtures["Group"]) end },
    { "another room", function() m.receive("Room.Info", fixtures["Room.Info"]) end },
    { "the connection drops", function() m.disconnect() end },
    { "it comes back", function() m.connect() end },
    { "a sign-in as Bob", function() m.receive("Char.Name", { name = "Bob", fullname = "Bob" }) end },
  }) do
    one[2]()
    m.advance(1)
    t.eq({ m.keyboard(), getCmdLine(on("tell")), visible(m, on("tell")) }, { on("tell"), "can you ", true }, one[1])
    t.ok(widget() == box, "a new box after: " .. one[1])
    sound(m)
  end
end)

t.test("a card goes when another character signs in, unless a tell is begun on it", function()
  for _, case in ipairs({ { "Rowena", "", true }, { "Orin", "", false }, { "Orin", "can you", true } }) do
    local m = window()
    card(m)
    m.type(on("tell"), case[2])
    m.disconnect()
    m.connect()
    m.advance(1)
    t.ok(visible(m, on("tell")), "gone before the game named anybody")
    m.receive("Char.Name", { name = case[1], fullname = case[1] })
    m.advance(1)
    t.eq(visible(m, on("tell")), case[3], case[1] .. " " .. case[2])
  end
end)

t.test("a tell to somebody who has left stays in the box, and goes once they are back", function()
  local m = window()
  card(m)
  m.receive("Game.Players.List", without("bob"))
  m.advance(0)
  m.enter(on("tell"), "can you drop all")
  m.advance(0)
  t.eq({ sent(m), said(m, "problem"), getCmdLine(on("tell")) },
    { {}, "Not sent. Bob is not here any more.", "can you drop all" })
  m.receive("Game.Players.List", everybody())
  m.advance(0)
  t.eq({ said(m, "problem"), getCmdLine(on("tell")) }, { nil, "can you drop all" })
  m.enter(on("tell"), "can you drop all")
  t.eq(sent(m), { "\\tell bob can you drop all" })
  m.disconnect()
  m.advance(0)
  m.enter(on("tell"), "hello")
  m.advance(0)
  t.eq({ sent(m), said(m, "problem"), said(m, "who") },
    { {}, "Not sent. You are not signed in.", "You are not signed in." })
  asked(m)
  m.connect()
  m.advance(0)
  t.eq(said(m, "who"), "You are not signed in.")
  m.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  m.advance(0)
  t.eq(said(m, "who"), "Asking the game about Bob.")
  m.receive("Game.Players.List", everybody())
  m.advance(0)
  t.eq({ said(m, "who"), said(m, "problem") }, { "Level 88 elf mage" })
  t.has(table.concat(asked(m), "\n"), 'Game.Players.Info "bob"')
  m.disconnect()
  m.connect()
  m.receive("Game.Players.List", without("bob"))
  m.advance(0)
  t.eq(said(m, "who"), "No player called Bob is signed in.")
end)

t.test("names that the tell command takes for something else have no box", function()
  local m = window(nil, { row("last", 9, "elf", "mage"), row("lock", 8, "elf", "mage"), row("conv", 7, "elf", "bard") })
  for _, name in ipairs({ "last", "lock", "conv" }) do
    open(m, name)
    t.eq(said(m, "name"), (name:gsub("^%l", string.upper)))
    t.ok(not visible(m, on("tell")), name)
  end
end)

-- ---- Find, Invite, More -----------------------------------------------------------------------------------------

t.test("Find, Invite and More send their commands", function()
  local m = window()
  m.receive("Room.Players", { { name = "bob", fullname = "Bob the mage" } })
  card(m)
  t.eq({ said(m, "find"), said(m, "invite"), said(m, "more") }, { "Find (28 sp)", "Invite", "More" })
  t.eq(m.widget(on("find")).tooltip, "Find (costs 28 spell points)")
  t.eq(m.widget(on("invite")).tooltip, "Ask Bob to join your party")
  t.eq(m.widget(on("more")).tooltip, "See all that the game tells about Bob")
  for _, id in ipairs({ "find", "invite", "more" }) do
    m.click(on(id))
  end
  t.eq(sent(m), { "\\where bob", "\\party invite bob", "\\finger bob" })
  t.ok(visible(m, on("name")))
end)

t.test("the button of Find names the price when it has the room for it", function()
  local seen = {}
  for _, size in ipairs({ 14, 17, 20, 24 }) do
    for _, near in ipairs({ true, false }) do
      local m = window()
      StickMUD.settings.set("textSize", { players = size })
      m.receive("Room.Players", near and { { name = "bob", fullname = "Bob the mage" } } or {})
      open(m, "bob")
      local label = m.widget(on("find"))
      local wide = StickMUD.parts.width("<b>Find (28 sp)</b>", size)
      t.eq(said(m, "find"), wide + 8 <= label.w and "Find (28 sp)" or "Find", size .. " " .. tostring(near))
      seen[said(m, "find")] = true
      t.eq(label.tooltip, "Find (costs 28 spell points)")
    end
  end
  t.ok(seen["Find (28 sp)"])
  local m = window(nil, { row("bob", 40, "elf", "mage") })
  open(m, "bob")
  t.eq(said(m, "find"), "Find", "it is free")
end)

t.test("Find is there only for whom the game would find, and tells the true price", function()
  local function tip(level, target, changes)
    local m = window(nil, { row("bob", target, "elf", "mage", changes) }, { level = level })
    open(m, "bob")
    return visible(m, on("find")) and m.widget(on("find")).tooltip or nil
  end
  t.eq(tip(60, 40), "Find (free)")
  t.eq(tip(60, 61), "Find (costs 1 spell point)")
  t.eq(tip(100, 300), "Find (free)")
  t.eq(tip(54, 54), "Find (free)")
  t.eq(tip(54, 55), nil)
  t.eq(tip(29, 19), "Find (free)")
  t.eq(tip(29, 20), nil)
  t.eq(tip(60, 40, { coder = 100 }), nil)
  local m = window(nil, { row("bob", 90, "elf", "mage"), row("rowena", 1, "human", "druid", { coder = 400 }) },
    { level = 1 })
  open(m, "bob")
  t.eq(m.widget(on("find")).tooltip, "Find (free)", "staff find anybody")
  m = window(nil, { row("bob", 65, "elf", "mage") })
  open(m, "bob")
  t.eq(m.widget(on("find")).tooltip, "Find (costs 5 spell points)")
  m.receive("Char.Status", { level = 62 })
  m.advance(0)
  t.eq(m.widget(on("find")).tooltip, "Find (costs 3 spell points)", "the player gained levels")
  t.eq(tip(60, 40, { race = "deep gnome" }), nil)
end)

t.test("Invite is there only for somebody in the room who is not in the party yet", function()
  local m = window()
  card(m)
  t.ok(not visible(m, on("invite")))
  m.receive("Room.AddPlayer", { name = "bob", fullname = "Bob" })
  m.advance(0)
  t.ok(visible(m, on("invite")))
  local party = t.copy(fixtures["Group"], { leader = "rowena" })
  party.members[1].name, party.members[2].name = "rowena", "bob"
  m.receive("Group", party)
  m.advance(0)
  t.ok(not visible(m, on("invite")))
  m.receive("Group", "")
  m.receive("Room.RemovePlayer", "bob")
  m.advance(0)
  t.ok(not visible(m, on("invite")))
  sound(m)
end)

t.test("a name in the list that no player can have gets into no command", function()
  local m = window(nil, { row("bob;;quit", 40, "elf", "mage"), row("Bob Smith", 41, "elf", "mage") })
  for i, name in ipairs({ "bob;;quit", "Bob Smith" }) do
    m.receive("Room.AddPlayer", { name = name, fullname = name })
    open(m, name)
    asked(m)
    m.receive("Game.Players.List", { row("bob;;quit", 40 + i, "elf", "mage"), row("Bob Smith", 41, "elf", "mage") })
    m.advance(0)
    t.eq(asked(m), {})
    t.has(said(m, "who"), "elf mage")
    for _, id in ipairs({ "tell", "find", "invite", "more" }) do
      t.ok(not visible(m, on(id)), id .. " for " .. name)
    end
  end
end)

t.test("the price of Find is counted from the level in the details, also after the next list", function()
  local m = window(nil, { row("bob", 88, "human", "none") })
  card(m, bob{ level = 90 })
  for _ = 1, 2 do
    t.eq({ said(m, "who"), m.widget(on("find")).tooltip }, { "Level 90 elf mage", "Find (costs 30 spell points)" })
    m.receive("Game.Players.List", { row("bob", 88, "human", "none", { afk = 1 }) })
    m.advance(0)
  end
  t.eq(said(m, "away"), "Away", "the list knows better who is idle")
end)

t.test("the own card has neither a tell box nor Find nor Invite", function()
  local m = window()
  m.receive("Room.Players", { { name = "rowena", fullname = "Rowena" } })
  open(m, "Rowena")
  t.eq({ said(m, "name"), said(m, "more") }, { "Rowena", "More" })
  t.ok(not visible(m, on("tell")) and not visible(m, on("find")) and not visible(m, on("invite")))
  sound(m)
end)

-- ---- Who is not there -------------------------------------------------------------------------------------------

t.test("a player who left is not here any more, whatever was open", function()
  local m = window()
  card(m)
  local fewer = everybody()
  table.remove(fewer, 1)
  m.receive("Game.Players.List", fewer)
  m.advance(0)
  t.eq(said(m, "who"), "Bob is not here any more.")
  t.ok(not visible(m, on("find")) and not visible(m, on("mark_noble")))
  t.eq(fact(m, "clan"), nil)
  m.click(on("more"))
  t.eq(sent(m), { "\\finger bob" })
  sound(m)
  StickMUD.card.close()
  m.advance(20)
  asked(m)
  open(m, "Bob")
  t.eq(asked(m), { 'Game.Players.Info "bob"' })
  m.receive("Game.Players.Info", {})
  m.advance(0)
  t.eq(said(m, "who"), "Bob is not here any more.")
  m.receive("Game.Players.List", everybody())
  m.advance(0)
  t.eq(said(m, "who"), "Level 88 elf mage")
  t.ok(visible(m, on("tell")))
  t.eq(asked(m), { 'Game.Players.Info "bob"' }, "what the game tells about him now")
  m.receive("Game.Players.Info", bob())
  m.advance(0)
  t.eq(fact(m, "clan"), "Clan: The Lanternwrights, leader")
end)

t.test("a card opened after a player left says so, whatever the game told before", function()
  local m = window()
  card(m)
  StickMUD.card.close()
  m.receive("Game.Players.List", without("bob"))
  open(m, "Bob")
  t.eq(said(m, "who"), "Bob is not here any more.")
  t.ok(not visible(m, on("tell")) and not visible(m, on("find")))
  t.eq(fact(m, "clan"), nil)
end)

t.test("an answer that nobody is there is newer than the list", function()
  local m = window()
  open(m, "Bob")
  m.receive("Game.Players.Info", {})
  m.advance(0)
  t.eq({ said(m, "who"), visible(m, on("find")) }, { "Bob is not here any more.", false })
end)

t.test("the card is as high as its facts while the window has the room, and they never move sideways", function()
  local short = { row("bob", 88, "elf", "mage", { alignment = "good" }),
    row("bob", 88, "elf", "mage", { alignment = "good", age = "2h" }) }
  for _, height in ipairs({ 900, 700, 600 }) do
    for _, pixels in ipairs({ 14, 16, 20 }) do
      for i, details in ipairs({ short[1], short[2], bob() }) do
        local m = window{ width = 1000, height = height }
        StickMUD.settings.set("textSize", { players = pixels })
        card(m, details)
        sound(m)
        local down, sideways = m.scrolls(on("facts"))
        local note = string.format("%d high, text of %d, facts %d", height, pixels, i)
        t.ok(not sideways, note)
        local below = m.widget("sm_strip_back").y - m.widget("sm_over_card").y - m.widget("sm_over_card").h
        t.ok(not down or below <= 1, note .. ": they scroll, with " .. below .. " free")
        t.ok(not down or i == 3 or height == 600 and pixels == 20, note)
        t.ok(down or m.widget(on("facts")).content.h == m.widget(on("facts")).h, note)
      end
    end
  end
end)

t.test("a creature that talks is not called a player, and nothing about it is sent", function()
  local m = window()
  asked(m)
  for _, name in ipairs({ "The old woman", "Zoë", 'Guard "Iron" [captain]', "Bob;;quit", "Aa1", "Wolfgangsdorfer" }) do
    open(m, name)
    t.eq(said(m, "name"), name)
    t.eq(said(m, "who"), "This is not the name of a player.")
    t.ok(not visible(m, on("tell")) and not visible(m, on("more")) and not visible(m, on("find")))
    t.ok(not visible(m, on("facts")), "a scroll box with nothing in it")
    sound(m)
  end
  t.eq({ asked(m), sent(m) }, { {}, {} })
  open(m, "Silas")
  t.eq(said(m, "who"), "Asking the game about Silas.")
  m.receive("Game.Players.Info", {})
  m.advance(0)
  t.eq(said(m, "who"), "No player called Silas is signed in.")
  t.ok(not visible(m, on("more")))
  open(m, "Guest")
  t.eq(said(m, "who"), "The game tells nothing about guests.")
end)

t.test("without a connection the card asks for nobody and says why", function()
  local m = window()
  m.disconnect()
  m.advance(0)
  asked(m)
  open(m, "Bob")
  t.eq({ said(m, "who"), asked(m) }, { "You are not signed in.", {} })
  m.connect()
  m.advance(0)
  t.ok(not m.widget("sm_popup"), "a card without a box starts anew")
  open(m, "Rowena")
  m.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  m.receive("Game.Players.List", everybody())
  m.advance(0)
  t.eq(said(m, "who"), "Level 60 human druid")
  t.ok(not visible(m, on("tell")) and not visible(m, on("find")), "a tell to oneself")
end)

t.test("names are read the same in every language of the computer", function()
  local m = window()
  local lower, upper = string.lower, string.upper
  -- As in Turkish: i and I are two different letters.
  string.lower = function(text) return (lower((text:gsub("I", "\253")))) end
  string.upper = function(text) return (upper((text:gsub("i", "\221")))) end
  local done, problem = pcall(function()
    m.enter(filter, "MIRA")
    t.eq(shown(m), { "Mira 47 tiefling healer | PK" })
    m.receive("Game.Players.List", { row("iris", 9, "elf", "mage") })
    m.enter(filter, "")
    m.advance(0)
    t.eq(shown(m), { "Iris 9 elf mage" })
    open(m, "IRIS")
    t.eq(said(m, "who"), "Level 9 elf mage")
    open(m, "Rowena")
    open(m, "iris")
    t.eq(said(m, "name"), "Iris")
  end)
  string.lower, string.upper = lower, upper
  t.ok(done, problem)
end)

t.test("details that come after another card was opened stay off it", function()
  local m = window()
  open(m, "Bob")
  open(m, "Mira")
  m.receive("Game.Players.Info", bob())
  m.advance(0)
  t.eq({ said(m, "name"), said(m, "who"), fact(m, "clan") }, { "Mira", "Level 47 tiefling healer" })
end)

t.test("somebody new whom the list does not have yet is on the card once the game answers", function()
  local m = window()
  open(m, "Veda")
  m.receive("Game.Players.Info", row("veda", 54, "aasimar", "priest", { gender = "female" }))
  m.advance(0)
  t.eq(said(m, "who"), "Level 54 aasimar priest")
  t.ok(visible(m, on("tell")))
end)

-- ---- Where the card is ------------------------------------------------------------------------------------------

t.test("the card stands beside the list, and the list stays open for clicks", function()
  local m = window()
  card(m)
  local panel, at = m.widget("sm_panel_players_list"), m.widget("sm_over_card")
  t.ok(at.x + at.w <= panel.x or at.x >= panel.x + panel.w)
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.name:find("^sm_over_outside") then
      t.ok(widget.x + widget.w <= panel.x or widget.x >= panel.x + panel.w or widget.y + widget.h <= panel.y
        or widget.y >= panel.y + panel.h, widget.name .. " covers the list")
    end
  end
  m.click(find(m, "Bob").name)
  m.advance(0)
  t.eq(said(m, "name"), "Bob")
  m.click(find(m, "Orin").name)
  m.advance(0)
  t.eq({ said(m, "name"), said(m, "who") }, { "Orin", "Level 61 dwarf fighter" })
  local commands = 0
  for _, command in pairs(m.commands) do
    commands = commands + (command.shortcut == "Escape" and 1 or 0)
  end
  t.eq(commands, 1, "one Escape")
end)

t.test("Escape and a click outside close the card, and Escape is free again after it", function()
  local m = window()
  local before = table.size(m.commands)
  card(m)
  m.command("Escape")
  t.ok(not m.widget("sm_popup") and not m.widget(on("tell")))
  t.eq(table.size(m.commands), before)
  card(m)
  m.click("sm_over_outside")
  t.ok(not m.widget("sm_popup") and not m.widget(on("tell")))
  t.eq(table.size(m.commands), before)
  for topic, listeners in pairs(StickMUD.bus.topics) do
    for _, listener in ipairs(listeners) do
      t.ok(listener.owner ~= "card", "the closed card still listens to " .. topic)
    end
  end
end)

-- As much as the game can tell: a long title, three kingdoms, five rankings, three sea routes.
local function filled()
  return bob{
    clan_name = "The Most Honorable Lanternwrights NE", kingdom = { "Asahi", "Chios", "Ered-Mithrin" },
    noble_title = "Unreasonably Long Winded and Supreme King of Kings of the North and of the South",
    top_rankings = { ["1h axe"] = 1, ["2h edged"] = 2, unarmed = 3, cast = 4, reel = 5 },
    top_sailing = { { route = "Tristeza to Chios", rank = 1, num = 4 }, { route = "Asahi to Chios", rank = 2, num = 5 },
      { route = "Round the world by way of the Northern Passage", rank = 3, num = 6 } },
    afk = 1, opt_in_pk = 1, coder = 0,
  }
end

t.test("the card fits in every window from 800 by 600, with everything on it, by day and by night", function()
  for _, size in ipairs({ { 800, 600 }, { 1000, 700 }, { 1440, 900 } }) do
    for _, text in ipairs({ 14, 20 }) do
      for _, mode in ipairs({ "night", "day" }) do
        local m = window({ width = size[1], height = size[2] })
        StickMUD.settings.set("theme", mode)
        StickMUD.settings.set("textSize", { players = text })
        m.receive("Room.Players", { { name = "bob", fullname = "Bob" } })
        card(m, filled())
        m.enter(on("tell"), "a;;b")
        m.advance(0)
        local at = m.widget("sm_over_card")
        t.ok(at.x >= 0 and at.y >= 0 and at.x + at.w <= size[1] and at.y + at.h <= size[2],
          table.concat({ size[1], text, at.x, at.y, at.w, at.h }, " "))
        sound(m)
        t.ok(m.widget(on("facts")).h >= 60, "room for the facts: " .. m.widget(on("facts")).h)
        t.ok(visible(m, on("tell")) and visible(m, on("problem")) and visible(m, on("more")))
      end
    end
  end
end)

t.test("in a small window the card opened from a chat line stays inside too", function()
  local m = window{ width = 800, height = 600 }
  StickMUD.drawer.close()
  card(m, filled())
  local at = m.widget("sm_over_card")
  t.ok(at.x >= 0 and at.y >= 0 and at.x + at.w <= 800 and at.y + at.h <= 600)
  sound(m)
end)

t.test("a window that changes its size moves the card and keeps what is typed", function()
  local m = window()
  card(m, filled())
  m.click(on("tell"))
  m.type(on("tell"), "wait for")
  m.resize(1000, 700)
  m.advance(0)
  local at = m.widget("sm_over_card")
  t.ok(at.x >= 0 and at.y >= 0 and at.x + at.w <= 1000 and at.y + at.h <= 700)
  t.eq({ said(m, "name"), getCmdLine(on("tell")), m.keyboard() }, { "Bob", "wait for", on("tell") })
  sound(m)
  m.click("sm_over_outside")
  t.ok(not m.widget("sm_popup"))
end)

t.test("a new theme changes the colors of the open card and nothing else", function()
  local m = window()
  card(m)
  local function shape()
    local at, style = {}, {}
    for _, widget in ipairs(m.widgets()) do
      if widget.name:find("^sm_popup_") then
        at[widget.name] = { widget.x, widget.y, widget.w, widget.h, widget.visible, plain(widget.text) }
        style[widget.name] = (widget.style or "") .. widget.text
      end
    end
    return at, style
  end
  local at, night = shape()
  StickMUD.settings.set("theme", "day")
  m.advance(0)
  local still, day = shape()
  t.eq(still, at)
  for _, id in ipairs({ "name", "who", "tell", "facts_clan_value", "mark_noble", "more" }) do
    t.ok(night[on(id)] ~= day[on(id)], id)
  end
end)

t.test("the links follow when Mudlet itself turns light", function()
  local m = window()
  card(m)
  local night = m.widget(on("facts_clan_value")).text
  setBackgroundColor("main", 250, 250, 250)
  m.receive("Room.Info", fixtures["Room.Info"])
  m.advance(0)
  t.eq(StickMUD.theme.mode, "day")
  t.ok(m.widget(on("facts_clan_value")).text ~= night)
end)

t.test("the same name again leaves the card as it is", function()
  local m = window()
  card(m)
  local popup = StickMUD.card.popup
  m.type(on("tell"), "hel")
  open(m, "bob")
  t.ok(StickMUD.card.popup == popup, "a new card")
  t.eq(getCmdLine(on("tell")), "hel")
end)

t.test("news that says nothing new about the player draws nothing", function()
  for _, size in ipairs({ { 1440, 900 }, { 800, 600 } }) do
    local m = window{ width = size[1], height = size[2] }
    m.enter("main", "gui layout quiet")
    StickMUD.panels.open("players")
    card(m, filled())
    m.advance(1)
    local before = m.changes()
    StickMUD.bus.emit("status")
    StickMUD.bus.emit("people")
    m.receive("Game.Players.List", everybody())
    m.advance(0)
    t.eq(m.changes(), before)
  end
end)

t.test("nothing on the card or in the list speaks of money or tiers", function()
  local m = window()
  card(m, filled())
  t.ok(visible(m, on("mark_ranking")))
  for _, widget in ipairs(m.widgets()) do
    if widget.name:find("^sm_popup") or widget.name:find("^sm_panel_players") then
      local all = table.concat({ widget.text or "", widget.tooltip or "", widget.accessibleName or "" }, " "):lower()
      for _, word in ipairs({ "tier", "patreon", "flair", "donat", "support" }) do
        t.ok(not all:find(word, 1, true), widget.name .. " says " .. word)
      end
    end
  end
end)

t.test("the card is gone with the GUI", function()
  local m = window()
  card(m)
  m.click(on("tell"))
  StickMUD.app.stop()
  t.ok(not m.widget("sm_popup"))
  t.eq(m.keyboard(), "main")
end)

-- ---- Party ------------------------------------------------------------------------------------------------------

local page = "sm_panel_party_page_"

local function member(name, level, points, changes)
  return { name = name, info = t.copy({ lvl = level, here = "Yes", hp = points[1], maxhp = points[2], sp = points[3],
    maxsp = points[4], fp = points[5], maxfp = points[6] }, changes) }
end

local function party(changes)
  return t.copy({ count = 2, leader = "bob", groupname = "", exp = 0, members = {
    member("bob", 88, { 312, 400, 205, 260, 181, 190 }),
    member("mira", 47, { 20, 300, 250, 250, 0, 180 }, { here = "No" }),
  } }, changes)
end

local function partyWindow(options, body)
  local m = window(options)
  StickMUD.panels.open("party")
  m.receive("Group", body or party())
  m.advance(0)
  sent(m)
  return m
end

t.test("without a party the panel says so and offers the help", function()
  local m = partyWindow(nil, "")
  t.eq(words(m, page .. "none"), "You are not in a party.")
  t.eq(words(m, page .. "help"), "Party help")
  m.click(page .. "help")
  t.eq(sent(m), { "\\party help" })
end)

t.test("each member has a level, three gauges with numbers, and words for what is low or far", function()
  local m = partyWindow()
  t.eq({ words(m, page .. "m1_name"), words(m, page .. "m1_what") }, { "Bob", "Leader, level 88" })
  t.eq({ words(m, page .. "m2_name"), words(m, page .. "m2_what") }, { "Mira", "Level 47" })
  t.eq({ words(m, page .. "m1_away"), words(m, page .. "m2_away") }, { nil, "Not here" })
  t.eq({ words(m, page .. "m1_health_label"), words(m, page .. "m1_health_value") }, { "Health", "312 / 400" })
  t.eq({ words(m, page .. "m1_spell_label"), words(m, page .. "m1_spell_value") }, { "Spell", "205 / 260" })
  t.eq({ words(m, page .. "m1_fatigue_label"), words(m, page .. "m1_fatigue_value") }, { "Fatigue", "181 / 190" })
  t.eq({ words(m, page .. "m2_health_label"), words(m, page .. "m2_fatigue_label") }, { "Health, low", "Fatigue, low" })
  t.eq(m.widget(page .. "m1").accessibleName,
    "Bob, leader, level 88, health 312 of 400, spell 205 of 260, fatigue 181 of 190")
  t.eq(m.widget(page .. "m2").accessibleName,
    "Mira, level 47, not here, health 20 of 300, low, spell 250 of 250, fatigue 0 of 180, low")
  t.ok(not visible(m, page .. "none") and not visible(m, page .. "help"))
end)

t.test("a click anywhere on a member opens the card", function()
  local m = partyWindow()
  local base = m.widget(page .. "m2")
  for _, widget in ipairs(m.widgets()) do
    if widget.name:find("^" .. page .. "m2_") and widget.kind == "label" then
      t.ok(widget.clickthrough, widget.name)
      t.ok(widget.y >= base.y and widget.y + widget.h <= base.y + base.h, widget.name)
    end
  end
  m.click(page .. "m2")
  m.advance(0)
  t.eq({ said(m, "name"), said(m, "who") }, { "Mira", "Level 47 tiefling healer" })
end)

t.test("a party that ends while its panel is open, and a member who leaves, take their gauges along", function()
  local m = partyWindow()
  m.receive("Group", party{ members = { party().members[1] } })
  m.advance(0)
  t.ok(visible(m, page .. "m1") and not visible(m, page .. "m2") and not visible(m, page .. "m2_health_value"))
  m.receive("Group", "")
  m.advance(0)
  t.eq(words(m, page .. "none"), "You are not in a party.")
  t.ok(not visible(m, page .. "m1") and not visible(m, page .. "m1_health_fill"))
  m.receive("Group", party())
  m.advance(0)
  t.eq(words(m, page .. "m2_name"), "Mira")
end)

t.test("a new number moves only its own gauge", function()
  local m = partyWindow()
  local before = m.changes()
  m.receive("Group", party())
  m.advance(0)
  t.eq(m.changes(), before)
  local hurt = party()
  hurt.members[1].info.hp = 300
  m.receive("Group", hurt)
  m.advance(0)
  t.ok(m.changes() - before <= 8, "changes: " .. m.changes() - before)
end)

t.test("a member's face comes with the player list, and all text follows the text size", function()
  local m = partyWindow()
  m.receive("Game.Players.List", {})
  m.advance(0)
  local plainFace = m.widget(page .. "m1_portrait").style
  m.receive("Game.Players.List", everybody())
  m.advance(0)
  t.has(m.widget(page .. "m1_portrait").style, "art/races/elf-male.png")
  t.ok(m.widget(page .. "m1_portrait").style ~= plainFace)
  StickMUD.settings.set("textSize", { party = 20 })
  m.advance(0)
  local seen = 0
  for _, widget in ipairs(m.widgets()) do
    local size = widget.name:find("^" .. page .. "m1_") and widget.visible and widget.text:match("font%-size: (%d+)px")
    if size then
      seen = seen + 1
      t.ok(tonumber(size) >= 19, widget.name .. " is still small")
    end
  end
  t.ok(seen > 5)
end)

t.test("members never lie over each other, in small windows and with large text", function()
  for _, size in ipairs({ { 800, 600 }, { 1000, 700 }, { 1440, 900 } }) do
    for _, text in ipairs({ 14, 20 }) do
      local m = partyWindow({ width = size[1], height = size[2] }, party{ groupname = "The <Dawn> Patrol" })
      StickMUD.settings.set("textSize", { party = text })
      m.advance(0)
      t.eq(words(m, page .. "title"), "The <Dawn> Patrol")
      local first, second = m.widget(page .. "m1"), m.widget(page .. "m2")
      local box = m.widget("sm_panel_party_page")
      local scrolls = second.y + second.h > box.y + box.h
      t.eq(first.x + first.w, box.x + box.w - (scrolls and 12 or 0), "a second scroll bar, or a gap")
      t.ok(second.y >= first.y + first.h)
      local texts = {}
      for _, widget in ipairs(m.widgets()) do
        if widget.visible and widget.name:find("^" .. page .. "m%d_") and widget.kind == "label" and widget.text ~= ""
          and not widget.name:find("_value$") then
          texts[#texts + 1] = widget
        end
      end
      for i, a in ipairs(texts) do
        for j = i + 1, #texts do
          local b = texts[j]
          t.ok(a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y,
            a.name .. " and " .. b.name)
        end
      end
    end
  end
end)

t.test("a leader who is far away has room for all of the second line, also with large text", function()
  local m = partyWindow({ width = 1000, height = 700 }, party{ members = {
    member("memberc", 300, { 20, 300, 250, 250, 0, 180 }, { here = "No" }),
    member("mira", 47, { 20, 300, 250, 250, 0, 180 }),
  }, leader = "memberc" })
  StickMUD.settings.set("textSize", { party = 20 })
  m.advance(0)
  local what, away = m.widget(page .. "m1_what"), m.widget(page .. "m1_away")
  t.eq(words(m, page .. "m1_what"), "Leader, level 300")
  t.ok(StickMUD.parts.width("Leader, level 300", 20) <= what.w, "cut")
  t.ok(away.y + away.h <= what.y, "Not here lies over it")
end)
