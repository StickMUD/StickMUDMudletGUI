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
    :gsub("&#39;", "'"):gsub("&amp;", "&"):gsub("\226\128\140", ""))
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
  local name = StickMUD.state.capital(changed[40].name)
  local one = find(m, name)
  t.eq({ one.marks, m.widget(one.name).accessibleName }, { { "Away" }, name .. ", 261 elf mage, away" })
  m.enter("main", "gui layout quiet")
  StickMUD.panels.open("players")
  m.advance(1)
  before = m.changes()
  m.advance(5)
  t.eq(m.changes(), before, "a second that passes changes nothing")
end)

-- ---- What players chose for their row ---------------------------------------------------------------------------

local function flaired(name, looks, changes)
  return row(name, 88, "elf", "mage", t.copy({ tier = 5, words = "Hunting wraiths in Eidolon", clan_tag = "LAN",
    flair = t.copy({ name = "gold", banner = "spirit", frame = "none" }, looks) }, changes))
end

-- The parts of the row that begins with this name.
local function pieces(m, name)
  local base = find(m, name).name
  local made = { base = m.widget(base) }
  for _, part in ipairs({ "text", "portrait", "banner", "tag", "heart", "action1", "action2" }) do
    local widget = m.widget(base .. "_" .. part)
    made[part] = widget and widget.visible and widget or nil
  end
  return made
end

local function use(m, mode, size)
  StickMUD.settings.set("theme", mode)
  StickMUD.settings.set("textSize", { players = size })
  m.advance(0)
end

-- The letters that stand out of the name while a light goes over it: the brightest one, and how many differ at all.
local function lit(widget, token)
  local plainColor, brightest, others = StickMUD.theme.color(token), nil, 0
  for color, letters in widget.text:gmatch('<span style="color: (#%x+);">([^<]*)</span>') do
    letters = letters:gsub("\226\128\140", "")
    if color ~= plainColor then
      others = others + #letters
      if color == StickMUD.theme.color(token == "or_tint" and "ink" or "or_tint") then
        brightest = letters
      end
    end
  end
  return brightest, others
end

t.test("a player's words stand under the name, and what they are while the mouse is on the row and in its tooltip",
  function()
    local m = window(nil, { flaired("bob"), row("orin", 61, "dwarf", "fighter"),
      flaired("mira", {}, { words = "Ask me", tier = 0, clan_tag = "", opt_in_pk = 1 }) })
    t.eq(shown(m), { "Bob Hunting wraiths in Eidolon", "Mira Ask me | PK", "Orin 61 dwarf fighter" })
    local bob, orin = pieces(m, "Bob").base, pieces(m, "Orin").base
    t.eq(bob.tooltip, "Bob (LAN), 88 elf mage, “Hunting wraiths in Eidolon”")
    t.eq(orin.tooltip, nil)
    m.hover(bob.name)
    t.eq(find(m, "Bob").text, "Bob 88 elf mage")
    local list = { flaired("bob", {}, { level = 89 }), row("orin", 61, "dwarf", "fighter") }
    m.receive("Game.Players.List", list)
    m.advance(0)
    t.eq(find(m, "Bob").text, "Bob 89 elf mage", "a new list while the mouse is there")
    m.hover(orin.name)
    t.eq({ find(m, "Bob").text, find(m, "Orin").text }, { "Bob Hunting wraiths in Eidolon", "Orin 61 dwarf fighter" })
    m.hover(pieces(m, "Bob").heart.name)
    t.eq(find(m, "Bob").text, "Bob 89 elf mage", "the heart is a part of the row")
    m.hover()
    t.eq(find(m, "Bob").text, "Bob Hunting wraiths in Eidolon")
  end)

t.test("a row that was under the mouse when its player left is the next one's", function()
  local m = window(nil, { flaired("bob") })
  local base = pieces(m, "Bob").base.name
  m.hover(base)
  m.receive("Game.Players.List", { flaired("mira", {}, { words = "Ask me" }) })
  m.advance(0)
  t.eq(find(m, "Mira"), { name = base, y = find(m, "Mira").y, text = "Mira 88 elf mage", marks = {} })
  m.hover()
  t.eq(find(m, "Mira").text, "Mira Ask me")
end)

-- The rows that look pointed at, and which of those the mouse is on.
local function pointed(m)
  local found = {}
  for _, one in ipairs(rows(m)) do
    local style = m.widget(one.name).style
    local color = style:match("^QLabel{background%-color: (#%x+)")
    found[#found + 1] = color and one.text:match("^%a+") or nil
  end
  return found
end

t.test("a row that moves away from the resting mouse, and loses what the mouse was on, is not pointed at", function()
  for _, looks in ipairs({ { banner = "none" }, { banner = "wind" } }) do
    for _, part in ipairs({ "heart", "action1" }) do
      local m = window(nil, { flaired("bob", looks, { afk = 1 }), flaired("mira", looks) })
      m.hover(pieces(m, "Bob")[part].name)
      t.eq(pointed(m), { "Bob" }, part)
      m.receive("Game.Players.List", { flaired("mira", looks, { level = 90 }), flaired("orin", looks, { level = 89 }),
        flaired("bob", looks, { tier = 0 }) })
      m.advance(0)
      local bob = find(m, "Bob")
      t.eq(bob.text, "Bob Hunting wraiths in Eidolon", part)
      for _, name in ipairs(pointed(m)) do
        t.ok(name ~= "Bob", part .. ": Bob is still pointed at")
      end
      m.hover()
      t.eq(pointed(m), {}, part)
    end
  end
end)

t.test("a row that is used again is not pointed at because it lay under the mouse before", function()
  local m = window(nil, { flaired("bob"), flaired("mira", {}, { afk = 1 }) })
  local mira = pieces(m, "Mira")
  for _, part in ipairs({ "base", "action1" }) do
    m.receive("Game.Players.List", { flaired("bob"), flaired("mira", {}, { afk = 1 }) })
    m.advance(0)
    m.hover(mira[part].name)
    m.receive("Game.Players.List", { flaired("bob") })
    m.advance(0)
    t.eq(pointed(m), {})
    m.receive("Game.Players.List", { flaired("orin", {}, { level = 90, afk = 1 }), flaired("bob", {}, { level = 89 }) })
    m.advance(0)
    t.eq(pieces(m, "Orin").base.name, mira.base.name, "the same row")
    t.eq(pointed(m), {}, part)
    t.eq(find(m, "Orin").text, "Orin Hunting wraiths in Eidolon", part)
    m.hover()
  end
end)

t.test("the clan tag stands after the name and the heart after the tag, and both leave the row one button", function()
  local m = window(nil, { flaired("bob", { banner = "none" }, { afk = 1 }), flaired("mira", {}, { tier = 0 }),
    flaired("orin", {}, { clan_tag = "" }) })
  local bob = pieces(m, "Bob")
  t.eq(plain(bob.tag.text), "LAN")
  t.has(bob.tag.style, "border: 1px solid")
  t.eq(bob.tag.clickthrough, true)
  local name = StickMUD.parts.width("<b>Bob</b>", 14)
  t.ok(bob.tag.x >= bob.text.x + name + 4 and bob.tag.x <= bob.text.x + name + 10, "tag at " .. bob.tag.x)
  t.ok(bob.heart.x > bob.tag.x + bob.tag.w, "the heart lies on the tag")
  t.ok(bob.heart.x + bob.heart.w <= bob.text.x + bob.text.w, "the heart lies on the marks")
  t.ok(bob.tag.y >= bob.base.y and bob.tag.y + bob.tag.h <= bob.base.y + bob.base.h / 2 + 2, "beside the name")
  t.has(bob.heart.style, "icons/heart-")
  t.eq(bob.heart.tooltip, "Supports StickMUD")
  t.eq(bob.heart.accessibleRole, "text")
  t.eq(bob.heart.cursor, mudlet.cursor.PointingHand)
  t.eq(bob.base.accessibleName, "Bob, clan LAN, Supports StickMUD, Hunting wraiths in Eidolon, 88 elf mage, away")
  t.eq(pieces(m, "Mira").base.accessibleName, "Mira, clan LAN, Hunting wraiths in Eidolon, 88 elf mage")
  t.eq({ pieces(m, "Mira").heart, pieces(m, "Orin").tag }, {})
  t.ok(pieces(m, "Orin").heart.x < bob.heart.x + 20, "the heart moves up where there is no tag")
  asked(m)
  m.click(bob.heart.name)
  m.advance(0)
  t.eq(asked(m), { 'Game.Players.Info "bob"' })
end)

t.test("what other players wrote is only text, and long words end where the row ends", function()
  local odd = "<b>&amp; %s %1 \"it's\" </b><img>"
  local m = window(nil, { flaired("bob", {}, { words = odd, clan_tag = "<i>&" }),
    flaired("mira", {}, { words = ("W"):rep(32), afk = 1, opt_in_pk = 1 }) })
  local bob, mira = pieces(m, "Bob"), pieces(m, "Mira")
  t.eq(find(m, "Bob").text, "Bob " .. odd)
  t.eq(plain(bob.tag.text), "<i>&")
  for _, text in ipairs({ bob.text.text, bob.tag.text, bob.base.tooltip }) do
    t.ok(not text:find("<i>", 1, true) and not text:find("<img", 1, true), text)
  end
  t.has(bob.base.tooltip, "&lt;b&gt;&amp;amp; %s %1 &quot;it&#39;s&quot; &lt;/b&gt;&lt;img&gt;")
  t.has(bob.base.accessibleName, odd)
  m = window({ width = 1000, height = 700 }, { flaired("mira", {}, { words = ("W"):rep(32), afk = 1, opt_in_pk = 1 }) })
  mira = pieces(m, "Mira")
  t.ok(find(m, "Mira").text:find("^Mira W+…$"), find(m, "Mira").text)
  t.ok(StickMUD.parts.width(find(m, "Mira").text:sub(6), 13) <= mira.text.w, "wider than its room")
  t.has(mira.base.tooltip, ("W"):rep(32))
end)

t.test("a banner lies at the right end of the row, below what stands on it, and the mouse goes through it", function()
  for _, size in ipairs({ 14, 20 }) do
    local m = window({ width = 1000, height = 700 }, { row("orin", 90, "dwarf", "fighter"),
      flaired("bob", { frame = "stars" }, { afk = 1 }) })
    -- The list grows its rows one by one, so this banner is younger than the row it belongs to.
    m.receive("Game.Players.List", { row("orin", 90, "dwarf", "fighter"), flaired("bob", { banner = "none" }) })
    m.receive("Game.Players.List", { flaired("orin"), flaired("bob", { frame = "stars" }, { afk = 1 }) })
    use(m, "night", size)
    for _, name in ipairs({ "Orin", "Bob" }) do
      local one = pieces(m, name)
      local high = one.base.h - 1
      t.eq({ one.banner.w, one.banner.h }, { math.min(math.floor(high * 480 / 102 + 0.5), one.base.w), high })
      t.eq({ one.banner.x + one.banner.w, one.banner.y }, { one.base.x + one.base.w, one.base.y })
      t.has(one.banner.style, 'art/banners/spirit-night.png")')
      t.eq(one.banner.clickthrough, true)
      t.ok(one.banner.z > one.base.z)
      for _, part in ipairs({ "text", "portrait", "tag", "heart", "action1" }) do
        t.ok(not one[part] or one.banner.z < one[part].z, "the banner lies over the " .. part)
      end
      m.click(one.base.name)
      StickMUD.parts.closePopup()
    end
    use(m, "day", size)
    t.has(pieces(m, "Bob").banner.style, 'art/banners/spirit-day.png")')
  end
end)

t.test("on a banner the second line is in ink, the marks have a ground, and the row under the mouse is the lighter one",
  function()
    local m = window(nil, { flaired("bob", {}, { afk = 1 }), flaired("mira", { banner = "none" }, { afk = 1 }) })
    for _, mode in ipairs({ "night", "day" }) do
      use(m, mode, 14)
      local color = StickMUD.theme.color
      local with, without = pieces(m, "Bob"), pieces(m, "Mira")
      t.has(with.text.text, "font-size: 13px; color: " .. color("ink"))
      t.has(without.text.text, "font-size: 13px; color: " .. color("dim"))
      t.has(with.base.style, "QLabel:hover{background-color: " .. color("raised"))
      t.has(without.base.style, "QLabel:hover{background-color: " .. color("sunk"))
      t.has(with.action1.style, "QLabel{background-color: " .. color("field"))
      t.has(without.action1.style, "QLabel{background-color: transparent")
    end
  end)

local nameLooks = { "plain", "gold", "fire", "water", "earth", "spirit" }

local function nameColor(m, name)
  return pieces(m, name).text.text:match('^<div[^>]*><b><span style="color: (#%x+);">')
end

-- Checks the contrast of colors with all banners, from the left up to a part of their width. No pixel there is worse for
-- a color than the lightest or the darkest one, unless the color lies between the two. The pictures are packed, so the
-- script that draws them reads them.
local function onBanners(colors, mode, part, least)
  local answer = io.popen(string.format([==[python3 -B -c '
import sys
sys.path.insert(0, sys.argv[1])
import flair_art as art
mode, part, wanted = sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
for realm in art.CUTS:
    rows = art.read_png(art.ART / "banners" / f"{realm}-{mode}.png")
    pixels = {pixel for row in rows for pixel in row[:round(len(row) * part)]}
    for ground in art.GROUNDS:
        under = [tuple(map(round, art.over(pixel[:3], pixel[3] / 255, art.MODES[mode][ground]))) for pixel in pixels]
        ends = [end(under, key=art.luminance) for end in (min, max)]
        for color in sys.argv[5:]:
            least = min(art.contrast(one, art.rgb(color)) for one in ends)
            if art.luminance(ends[0]) < art.luminance(art.rgb(color)) < art.luminance(ends[1]):
                least = 1
            print("good" if least >= wanted else f"{color} on {realm}, {ground}: {least:.2f}")
' "%s/tools" %s %s %s "%s" 2>&1]==], arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or ".", mode, part, least,
    table.concat(colors, '" "')))
  local good = 0
  for line in answer:lines() do
    t.eq(line, "good", mode)
    good = good + 1
  end
  answer:close()
  t.eq(good, 5 * 2 * #colors)
end

t.test("each color of a name reads at 4.5:1 on the row, on the row under the mouse and on each banner", function()
  local list = {}
  for i, look in ipairs(nameLooks) do
    list[i] = flaired("p" .. look, { name = look, banner = "none" })
  end
  local m = window(nil, list)
  for _, mode in ipairs({ "day", "night" }) do
    use(m, mode, 14)
    local theme, colors = StickMUD.theme, {}
    t.eq(nameColor(m, "Pplain"), nil, "a plain name is drawn as ever")
    for i = 2, #nameLooks do
      local color = nameColor(m, "P" .. nameLooks[i])
      t.eq(color, theme.color((nameLooks[i] == "gold" and "or" or nameLooks[i]) .. "_tint"), nameLooks[i])
      colors[#colors + 1] = color
      for _, ground in ipairs({ "field", "raised", "sunk" }) do
        t.ok(theme.contrast(color, theme.color(ground)) >= 4.5, nameLooks[i] .. " on " .. ground .. " by " .. mode)
      end
    end
    onBanners(colors, mode, 1 - 0.396, 4.5)
  end
end)

-- ---- Names in several colors ------------------------------------------------------------------------------------

local joiner = "\226\128\140"

local function themeNames()
  local names = {}
  for name in pairs(StickMUD.parts.themes) do
    names[#names + 1] = name
  end
  table.sort(names)
  return names
end

-- Each letter of a text with the color it has.
local function letterColors(html)
  local made = {}
  for color, letters in html:gmatch('<span style="color: (#%x+);">([^<]*)</span>') do
    for letter in letters:gmatch("(.-)" .. joiner) do
      made[#made + 1] = { letter, color }
    end
  end
  return made
end

local function colorsIn(html)
  local made = {}
  for i, one in ipairs(letterColors(html)) do
    made[i] = one[2]
  end
  return made
end

t.test("a theme's four colors run evenly over the letters of a text, for the look that is on", function()
  window()
  local parts, theme = StickMUD.parts, StickMUD.theme
  t.eq(#themeNames(), 10)
  for _, mode in ipairs({ "night", "day" }) do
    theme.set({ mode = mode })
    for _, name in ipairs(themeNames()) do
      local four = theme.nameColors[name][mode]
      local function colors(text)
        return colorsIn(parts.manyColors(text, name))
      end
      t.eq(colors("Abcd"), four, name)
      t.eq(colors("A"), { four[1] }, name .. ", one letter")
      t.eq(colors("Ab"), { four[1], four[4] }, name .. ", two letters")
      local seven = colors("Abcdefg")
      t.eq({ seven[1], seven[3], seven[5], seven[7] }, four, name)
      t.eq({ seven[2], seven[4], seven[6] }, { theme.between(four[1], four[2]), theme.between(four[2], four[3]),
        theme.between(four[3], four[4]) }, name)
      -- A third of the way from the first color to the second.
      local ten, from, to = colors("Abcdefghij"), { theme.numbers(four[1]) }, { theme.numbers(four[2]) }
      for i, value in ipairs({ theme.numbers(ten[2]) }) do
        t.ok(math.abs(value - from[i] - (to[i] - from[i]) / 3) <= 0.5, name)
      end
      t.eq({ ten[1], ten[4], ten[7], ten[10] }, four, name)
    end
  end
end)

t.test("a text in several colors is cut into letters as they are drawn, with the joiner after each", function()
  window()
  local parts = StickMUD.parts
  local letters = { "&lt;", "&amp;", "\195\169", "e\204\129", "龍", "\240\159\145\169\226\128\141\240\159\154\128" }
  local html = parts.manyColors("<&\195\169e\204\129龍\240\159\145\169\226\128\141\240\159\154\128", "gale")
  local found = {}
  for i, one in ipairs(letterColors(html)) do
    found[i] = one[1]
  end
  t.eq(found, letters)
  t.eq((html:gsub("<[^>]*>", "")), table.concat(letters, joiner) .. joiner)
  t.eq(parts.manyColors("", "gale"), "")
end)

t.test("a name keeps its theme's colors in the list, under the mouse too, and follows day and night", function()
  for _, banner in ipairs({ "none", "water" }) do
    local m = window(nil, { flaired("bob", { name = "winter", banner = banner }), flaired("mira") })
    for _, mode in ipairs({ "night", "day", "night" }) do
      use(m, mode, 14)
      local four = StickMUD.theme.nameColors.winter[mode]
      local want = { four[1], StickMUD.theme.between(four[2], four[3]), four[4] }
      t.eq(colorsIn(pieces(m, "Bob").text.text), want, mode)
      m.hover(pieces(m, "Bob").base.name)
      t.eq(find(m, "Bob").text, "Bob 88 elf mage")
      t.eq(colorsIn(pieces(m, "Bob").text.text), want, mode .. ", pointed at")
      m.advance(2)
      t.eq({ StickMUD.parts.gleamTimer }, {}, "no light without movement")
      m.hover()
    end
    local base = pieces(m, "Bob").base
    t.eq(base.tooltip, "Bob (LAN), 88 elf mage, “Hunting wraiths in Eidolon”")
    t.eq(base.accessibleName, "Bob, clan LAN, Supports StickMUD, Hunting wraiths in Eidolon, 88 elf mage")
    t.eq(pieces(m, "Bob").text.accessibleName, " ")
  end
end)

-- A text can be wider when its pairs of letters are not moved together. Here it is, by that much for each joiner.
local function spread(m, by)
  local measure = getLabelSizeHint
  getLabelSizeHint = function(name)
    local wide, high = measure(name)
    return wide + by * select(2, m.widget(name).text:gsub(joiner, "")), high
  end
  return function() getLabelSizeHint = measure end
end

t.test("the tag and the heart stand behind a name in several colors, however wide it is drawn", function()
  local m = window(nil, { flaired("bob", { name = "winter" }), flaired("ann") })
  local undo = spread(m, 1)
  use(m, "night", 15)
  local function behind(name)
    local one = pieces(m, name)
    return one.tag.x - one.text.x
  end
  t.eq(behind("Bob"), behind("Ann") + 3)
  undo()
end)

t.test("a name in several colors that has no room is cut, and one that reaches a banner's strong end is ink", function()
  local long = "bartholomewthegreatandthewise"
  local m = window({ width = 1000, height = 700 }, { flaired(long, { name = "wildfire", banner = "none",
    movement = "on" }, { afk = 1, opt_in_pk = 1 }), flaired("x" .. long, { name = "wildfire", movement = "on" }) })
  local undo = spread(m, 6)
  use(m, "night", 24)
  local function text()
    return pieces(m, "Bar").text
  end
  local shown, words = letterColors(text().text), plain(text().text:match("<b>.-</b>"))
  t.eq({ shown[1], shown[#shown] }, { { "B", "#ffd35c" }, { "…", "#ff6f5e" } })
  t.ok(StickMUD.parts.width(text().text:match("<b>.-</b>"), 24) <= text().w, "it is wider than its label")
  m.hover(pieces(m, "Bar").base.name)
  m.advance(0.3)
  t.eq(plain(text().text:match("<b>.-</b>")), words, "with the light it is cut at another letter")
  t.eq(colorsIn(pieces(m, "X").text.text), {})
  m.hover(pieces(m, "X").base.name)
  m.advance(0.3)
  t.eq({ colorsIn(pieces(m, "X").text.text), StickMUD.parts.gleamTimer }, { {} })
  m.hover()
  local ink, colored = 0, 0
  for count = 3, 18 do
    local name = "O" .. ("i"):rep(count - 1)
    m.receive("Game.Players.List", { flaired(name, { name = "wildfire" }) })
    use(m, "night", 14)
    local one = pieces(m, name)
    local ends = one.text.x + count * 7 + math.ceil(count * 7 / 5) + 6 * count
    local calm = one.banner.x + one.banner.w - 0.396 * one.banner.h * 480 / 102
    -- The width is rounded, so what ends within two pixels of the strong part is left out.
    if math.abs(ends - calm) > 2 then
      t.eq(colorsIn(one.text.text)[1] ~= nil, ends < calm, name)
    end
    ink, colored = ink + (ends > calm and 1 or 0), colored + (ends < calm and 1 or 0)
  end
  t.ok(ink > 2 and colored > 2, ink .. " in ink")
  undo()
end)

-- How far apart two colors look: 2 can just be seen, and black and white are 100 apart.
local function apart(one, other)
  local function lab(hex)
    local linear = {}
    for i, value in ipairs({ StickMUD.theme.numbers(hex) }) do
      value = value / 255
      linear[i] = value <= 0.04045 and value / 12.92 or ((value + 0.055) / 1.055) ^ 2.4
    end
    local red, green, blue = unpack(linear)
    local function f(value)
      return value > 0.008856 and value ^ (1 / 3) or 7.787 * value + 16 / 116
    end
    local x, y = f((0.4124 * red + 0.3576 * green + 0.1805 * blue) / 0.95047),
      f(0.2126 * red + 0.7152 * green + 0.0722 * blue)
    return 116 * y, 500 * (x - y), 200 * (y - f((0.0193 * red + 0.1192 * green + 0.9505 * blue) / 1.08883))
  end
  local a, b, sum = { lab(one) }, { lab(other) }, 0
  for i = 1, 3 do
    sum = sum + (a[i] - b[i]) ^ 2
  end
  return math.sqrt(sum)
end

t.test("the light over a name stands out from its letter and from those beside it, and moves none", function()
  local m = window()
  local parts, theme = StickMUD.parts, StickMUD.theme
  local label = parts.label(StickMUD.panels.defs.players.box, "lit", { 0, 0, 200, 30 }, "text")
  local tokens = themeNames()
  for _, token in ipairs({ "ink", "or_tint", "fire_tint", "water_tint", "earth_tint", "spirit_tint" }) do
    tokens[#tokens + 1] = token
  end
  for _, mode in ipairs({ "day", "night" }) do
    use(m, mode, 14)
    for _, token in ipairs(tokens) do
      for _, text in ipairs({ "Bo", "Rowena", "Bartholomew" }) do
        local note = table.concat({ token, mode, text }, " ")
        parts.gleam(label, text, token ~= "ink" and token or nil, 14, function(html) return html end)
        local html = m.widget(label.name).text
        local still, bare = colorsIn(parts.manyColors(text, token)), html:gsub("<[^>]*>", "")
        t.eq(#still, #text, note)
        for i = 1, #text do
          m.advance(0.1)
          html = m.widget(label.name).text
          local now = colorsIn(html)
          local light = now[i]
          t.eq((html:gsub("<[^>]*>", "")), bare, note)
          t.ok(apart(light, still[i]) >= 30, string.format("%s, letter %d: %.0f", note, i, apart(light, still[i])))
          for _, beside in ipairs({ i - 1, i + 1 }) do
            if now[beside] then
              t.eq(now[beside], theme.between(still[beside], light), note)
              t.ok(apart(light, now[beside]) >= 15, string.format("%s, beside letter %d: %.0f", note, i,
                apart(light, now[beside])))
            end
          end
          if now[i + 2] then
            t.eq(now[i + 2], still[i + 2], note)
          end
        end
        parts.still(label)
      end
    end
  end
end)

t.test("a name in several colors reads at 4.5:1 on the row and on each banner, also with the light on it", function()
  local m = window()
  local names = themeNames()
  for _, mode in ipairs({ "day", "night" }) do
    use(m, mode, 14)
    local theme, colors, known = StickMUD.theme, {}, {}
    -- A name of another length has other colors between a theme's four, and one has eleven letters at the most.
    for long = 1, 11 do
      local list = {}
      for i, look in ipairs(names) do
        list[i] = flaired((("abcdefghijklm"):sub(i, i) .. "nopqrstuvw"):sub(1, long), { name = look, banner = "none",
          movement = "on" })
      end
      m.receive("Game.Players.List", list)
      m.advance(0)
      for i, look in ipairs(names) do
        local row = pieces(m, StickMUD.state.capital(list[i].name))
        m.hover(row.base.name)
        for step = 0, long do
          local now = colorsIn(m.widget(row.text.name).text)
          t.eq(#now, long)
          for _, color in ipairs(now) do
            if not known[color] then
              known[color] = true
              colors[#colors + 1] = color
              for _, ground in ipairs({ "field", "raised", "sunk" }) do
                local contrast = theme.contrast(color, theme.color(ground))
                t.ok(contrast >= 4.5, string.format("%s, %s on %s by %s: %.2f", look, color, ground, mode, contrast))
              end
            end
          end
          m.advance(0.1)
          t.ok(step == long or StickMUD.parts.gleamTimer, look)
        end
      end
    end
    t.ok(#colors > 10 * 60, #colors)
    onBanners(colors, mode, 1 - 0.396, 4.5)
  end
end)

-- Mudlet makes the content of a scroll box too narrow when something in it begins left of the box.
t.test("a banner wider than its row loses its left end", function()
  local m = window({ width = 1000, height = 700 }, { flaired("bob"), flaired("mira") })
  for _, size in ipairs({ 14, 16, 18, 20 }) do
    use(m, "night", size)
    local one = pieces(m, "Bob")
    local cut = tonumber(one.banner.style:match('spirit%-night%.png"%) 0 0 0 (%d+) stretch')) or 0
    t.ok(one.banner.x >= one.base.x, size .. ": it begins at " .. one.banner.x)
    -- Neither stretched nor squeezed.
    t.ok(math.abs(one.banner.w / one.banner.h - (480 - cut) / 102) < 0.03, size .. ": " .. cut .. " pixels are cut")
    t.eq(size < 18 or cut > 0, true, size)
  end
end)

t.test("a name that reaches into the strong end of a banner is in ink, and no light goes over it", function()
  local long = "bartholomewthegreat"
  for _, look in ipairs({ { "gold", "or_tint" }, { "plain", "ink" } }) do
    local function moves(name, looks)
      return flaired(name, t.copy({ name = look[1], movement = "on" }, looks))
    end
    local m = window({ width = 1000, height = 700 }, { moves("bob"), moves(long), moves("x" .. long,
      { banner = "none" }) })
    local function tinted()
      return look[1] ~= "plain" and StickMUD.theme.color(look[2]) or nil
    end
    local function lights(name)
      m.hover(pieces(m, name).base.name)
      m.advance(0.2)
      local found = lit(pieces(m, name).text, look[2]) ~= nil
      t.eq(StickMUD.parts.gleamTimer ~= nil, found, name)
      t.eq(find(m, name).text, name .. " 88 elf mage")
      m.hover()
      return found
    end
    local function check(name)
      local one = pieces(m, name)
      local size = StickMUD.settings.get("textSize").players or 14
      local calm = one.banner.x + one.banner.w - 0.396 * one.banner.h * 480 / 102
      local ends = one.text.x + math.min((StickMUD.parts.width("<b>" .. name .. "</b>", size)), one.text.w)
      t.eq(nameColor(m, name), ends <= calm and tinted() or nil, name)
      t.eq(lights(name), ends <= calm, "a light over " .. name .. ", " .. look[1])
      return ends <= calm
    end
    t.eq({ check("Bob"), check("Bartholomewthegreat") }, { true, false })
    local free = "X" .. long
    t.eq({ nameColor(m, free), lights(free) }, { tinted(), true }, "without a banner")
    local growing = {}
    for i = 1, 16 do
      growing[i] = moves(string.char(96 + i) .. ("i"):rep(i))
    end
    m.receive("Game.Players.List", growing)
    m.advance(0)
    for _, one in ipairs(growing) do
      check(one.name:gsub("^%l", string.upper))
    end
    m.receive("Game.Players.List", { moves("bob") })
    use(m, "night", 24)
    check("Bob")
  end
end)

t.test("a name reads at 4.5:1 while the light goes over it, on the row and on each banner", function()
  local list = {}
  for i, look in ipairs(nameLooks) do
    list[i] = flaired("p" .. look, { name = look, banner = "none", movement = "on" })
  end
  local m = window(nil, list)
  for _, mode in ipairs({ "day", "night" }) do
    use(m, mode, 14)
    local theme, colors, known = StickMUD.theme, {}, {}
    for _, look in ipairs(nameLooks) do
      local one, own = pieces(m, "P" .. look), {}
      m.hover(one.base.name)
      m.advance(0.3)
      for color in pieces(m, "P" .. look).text.text:match("<b>(.-)</b>"):gmatch("color: (#%x+)") do
        own[color] = true
      end
      t.eq(table.size(own), 3, look .. ": its color, the light and what lies between")
      for color in pairs(own) do
        for _, ground in ipairs({ "field", "raised", "sunk" }) do
          t.ok(theme.contrast(color, theme.color(ground)) >= 4.5, table.concat({ look, color, ground, mode }, " "))
        end
        if not known[color] then
          known[color] = true
          colors[#colors + 1] = color
        end
      end
    end
    onBanners(colors, mode, 1 - 0.396, 4.5)
  end
end)

t.test("all hearts of a list have one color, which stands out at 3:1 from everything that can be under it", function()
  for _, mode in ipairs({ "day", "night" }) do
    local m = window({ width = 1000, height = 700 }, { flaired("bob"), flaired("mira", { banner = "none" }),
      flaired("bartholomew", {}, { clan_tag = "" }), flaired("orin", { banner = "wind", name = "plain" }) })
    use(m, mode, 14)
    local color
    for _, name in ipairs({ "Bob", "Mira", "Bartholomew", "Orin" }) do
      local own = pieces(m, name).heart.style:match("icons/heart%-(%x+)")
      color = color or own
      t.eq(own, color, name .. " by " .. mode)
    end
    for _, ground in ipairs({ "field", "raised", "sunk" }) do
      t.ok(StickMUD.theme.contrast("#" .. color, StickMUD.theme.color(ground)) >= 3, ground .. " by " .. mode)
    end
    onBanners({ "#" .. color }, mode, 1, 3)
  end
end)

t.test("in a row without room the name stays whole, then the heart, then the tag", function()
  local all = { afk = 1, opt_in_pk = 1, clan_tag = "EMBER" }
  local left = {}
  for _, size in ipairs({ 14, 17, 20, 24 }) do
    local m = window({ width = 1000, height = 700 }, { flaired("bob", {}, all), flaired("bramblefoot", {}, all),
      flaired("mirabel", {}, all) })
    use(m, "night", size)
    for _, name in ipairs({ "Bob", "Bram", "Mira" }) do
      local one = pieces(m, name)
      t.ok(one.heart or not one.tag, name .. " has a tag and no heart at " .. size)
      for _, part in ipairs({ "tag", "heart" }) do
        if one[part] then
          t.ok(one[part].x + one[part].w <= one.action1.x, name .. ": the " .. part .. " lies on a mark")
        end
      end
      left[(one.tag and "tag " or "") .. (one.heart and "heart" or "")] = true
      t.has(one.base.accessibleName, "Supports StickMUD")
    end
    local before = m.changes()
    m.receive("Game.Players.List", { flaired("bob", {}, all), flaired("bramblefoot", {}, all),
      flaired("mirabel", {}, all) })
    m.advance(0)
    t.eq(m.changes(), before, "nothing changed")
  end
  t.eq(left, { ["tag heart"] = true, heart = true, [""] = true })
end)

t.test("the rows follow the width of the panel, and nothing stays of a player who left", function()
  local m = window(nil, { flaired("bob", {}, { afk = 1 }), flaired("mira", {}, { afk = 1 }) })
  local before = pieces(m, "Bob").base.w
  m.resize(1350, 900)
  m.advance(1)
  local bob = pieces(m, "Bob")
  t.ok(bob.base.w < before, "as wide as it was")
  t.eq({ bob.banner.x + bob.banner.w, bob.action1.x + bob.action1.w + 12 }, { bob.base.x + bob.base.w,
    bob.base.x + bob.base.w })
  m.receive("Game.Players.List", { flaired("bob", {}, { afk = 1 }) })
  m.advance(0)
  for _, widget in ipairs(m.widgets()) do
    t.ok(not (widget.visible and widget.name:find("^" .. list .. "row2")), widget.name)
  end
end)

t.test("a frame is a line of gold around the portrait", function()
  local m = window(nil, { flaired("bob", { frame = "laurel" }), flaired("mira") })
  local gold = "border: 2px solid " .. StickMUD.theme.color("or_fill")
  t.has(pieces(m, "Bob").portrait.style, gold)
  t.has(pieces(m, "Bob").portrait.style, "art/races/elf-male.png")
  t.ok(not pieces(m, "Mira").portrait.style:find(gold, 1, true))
end)

-- All that can be seen of the list.
local function seen(m)
  local made = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.name:find("^" .. list) and widget.kind == "label" then
      made[#made + 1] = { widget.x, widget.y, widget.w, widget.h, widget.text, widget.style, widget.tooltip or "",
        widget.accessibleName or "", widget.accessibleRole == "button", widget.clickthrough }
    end
  end
  local function at(one)
    return table.concat({ one[2], one[1], one[3], one[4] }, " ")
  end
  table.sort(made, function(a, b) return at(a) < at(b) end)
  return made
end

t.test("a row without flair, with a look this package does not know, or that lost its flair is as it was before",
  function()
    local bare = seen(window())
    local odd = everybody()
    for i, one in ipairs(odd) do
      odd[i] = t.copy(one, { tier = 0, words = "  ", clan_tag = "", flair = { name = "plaid", banner = "disco",
        frame = 7, card = "fire" } })
    end
    t.eq(seen(window(nil, odd)), bare)
    local full = everybody()
    for i, one in ipairs(full) do
      full[i] = t.copy(one, fixtures.flair)
    end
    local m = window(nil, full)
    t.ok(#seen(m) > #bare)
    m.receive("Game.Players.List", everybody())
    m.advance(0)
    t.eq(seen(m), bare)
  end)

t.test("a heading that takes over a player's row stays a heading when the mouse passes", function()
  local function pass(m)
    for _, one in ipairs(rows(m)) do
      m.hover(one.name)
    end
    m.hover()
  end
  local m = window(nil, { row("tamarindo", 90, "human", "none", { coder = 400 }), flaired("mira"),
    flaired("orin", {}, { race = "dwarf" }) })
  local before = shown(m)
  for _, typed in ipairs({ "dwarf", "", "human", "" }) do
    m.enter(filter, typed)
    pass(m)
  end
  t.eq(shown(m), before, "after the filter")
  m = window(nil, { flaired("bob"), flaired("mira") })
  m.receive("Game.Players.List", { flaired("mira"), flaired("tamarindo", {}, { coder = 400 }) })
  m.advance(0)
  pass(m)
  t.eq(shown(m), { "Staff", "Tamarindo Hunting wraiths in Eidolon", "Players", "Mira Hunting wraiths in Eidolon" })
end)

t.test("words that come while the mouse rests on a row wait until it leaves", function()
  local m = window(nil, { row("bob", 88, "elf", "mage") })
  local base = pieces(m, "Bob").base.name
  m.hover(base)
  m.receive("Game.Players.List", { flaired("bob") })
  m.advance(0)
  t.eq(find(m, "Bob").text, "Bob 88 elf mage")
  m.hover()
  t.eq(find(m, "Bob").text, "Bob Hunting wraiths in Eidolon")
end)

t.test("the row stays pointed at while the mouse is on its heart or its marks", function()
  local all = { afk = 1, opt_in_pk = 1 }
  local m = window({ width = 1920, height = 1080 }, { flaired("bob", {}, all),
    flaired("mira", { banner = "none" }, all) })
  for name, ground in pairs({ Bob = "raised", Mira = "sunk" }) do
    local rest = pieces(m, name)
    for _, part in ipairs({ "base", "heart", "action1", "action2" }) do
      m.hover(rest[part].name)
      t.eq(find(m, name).text, name .. " 88 elf mage", part)
      t.has(pieces(m, name).base.style, "QLabel{background-color: " .. StickMUD.theme.color(ground))
      m.hover()
      t.eq({ pieces(m, name).base.style, pieces(m, name).text.text }, { rest.base.style, rest.text.text }, part)
    end
  end
  -- A mark that goes away under the mouse leaves it on the row.
  m.hover(pieces(m, "Bob").action1.name)
  m.receive("Game.Players.List", { flaired("bob"), flaired("mira", { banner = "none" }) })
  m.advance(0)
  t.eq(shown(m), { "Bob 88 elf mage", "Mira Hunting wraiths in Eidolon" })
  m.hover()
  t.eq(shown(m), { "Bob Hunting wraiths in Eidolon", "Mira Hunting wraiths in Eidolon" })
end)

t.test("the name keeps its place while the mouse is on the row, whatever letters the words have", function()
  local m = window(nil, { flaired("bob", {}, { words = "Hi 龍" }) })
  local real = getLabelSizeHint
  -- As with a font that Mudlet takes for letters that ours does not have.
  function getLabelSizeHint(name)
    local wide, high = real(name)
    return wide, high + (m.widget(name).text:find("龍", 1, true) and 7 or 0)
  end
  use(m, "night", 15)
  local function top()
    local text = pieces(m, "Bob").text
    return text.y + math.floor((text.h - select(2, StickMUD.parts.width(text.text:match("^<div[^>]*>(.*)</div>$"), 15)))
      / 2)
  end
  local rest, tag = top(), pieces(m, "Bob").tag.y
  m.hover(pieces(m, "Bob").base.name)
  t.eq(find(m, "Bob").text, "Bob 88 elf mage")
  t.eq({ top(), pieces(m, "Bob").tag.y }, { rest, tag })
  m.hover()
  t.eq(top(), rest)
end)

t.test("in a narrow row the line that shows while the mouse is there is cut to the row too", function()
  local m = window(nil, { flaired("bob", {}, { race = "deep gnome", guild = "psionicist", words = "Hi", afk = 1,
    opt_in_pk = 1 }) })
  use(m, "night", 20)
  local bob = pieces(m, "Bob")
  m.hover(bob.base.name)
  local line = find(m, "Bob").text:sub(5)
  t.ok(line:find("^88 d.*…$"), line)
  t.ok(StickMUD.parts.width(line, 19) <= bob.text.w, "wider than its room")
end)

-- A generator of its own, so that each run has the same numbers.
local function dice(seed)
  return function(sides)
    seed = seed * 16807 % 2147483647
    return math.floor(seed / 65536) % sides + 1
  end
end

t.test("after any lists, themes, widths, text sizes and passes of the mouse the list looks like a new one", function()
  local roll = dice(9)
  local function pick(...)
    return (select(roll(select("#", ...)), ...))
  end
  local people = { "bob", "mira", "orin", "tam", "rina", "veda", "silvana", "bramblefoot" }
  local function anybody()
    local made = {}
    for _, name in ipairs(people) do
      if roll(3) > 1 then
        local one = row(name, roll(3) * 20, pick("elf", "dwarf", "deep gnome"), pick("mage", "none"),
          { coder = pick(0, 0, 0, 400), afk = pick(0, 1), opt_in_pk = pick(0, 0, 1) })
        if roll(3) > 1 then
          one = flaired(name, { name = pick("plain", "gold", "fire"), banner = pick("none", "wind", "earth"),
            frame = pick("none", "line") }, t.copy(one, { tier = pick(0, 1, 5), clan_tag = pick("", "LAN", "EMBER"),
            words = pick("", "Hi", "Hunting wraiths in Eidolon") }))
        end
        made[#made + 1] = one
      end
    end
    return made
  end
  local m = window()
  local list, width, mode, size, typed = everybody(), 1440, "night", 14, ""
  local rounds = {}
  for round = 1, 40 do
    for _ = 1, 4 do
      local what = roll(6)
      if what <= 2 then
        list = anybody()
        m.receive("Game.Players.List", list)
      elseif what == 3 then
        typed = pick("", "", "elf", "dwarf", "b")
        m.enter(filter, typed)
      elseif what == 4 then
        width = pick(1350, 1440, 1920)
        m.resize(width, 900)
      else
        mode, size = pick("day", "night"), pick(14, 14, 17, 20)
        use(m, mode, size)
      end
      m.advance(1)
      for _ = 1, 3 do
        local there = rows(m)
        if there[1] then
          local base = there[roll(#there)].name
          local part = base .. pick("", "", "_heart", "_action1", "_action2")
          m.hover(visible(m, part) and part or base)
        end
      end
    end
    m.hover()
    rounds[round] = { got = seen(m), list = list, width = width, mode = mode, size = size, typed = typed }
  end
  -- A second window takes the place of the first, so the new ones come after all of it.
  for round, one in ipairs(rounds) do
    local new = window({ width = one.width, height = 900 }, one.list)
    use(new, one.mode, one.size)
    new.enter(filter, one.typed)
    new.advance(1)
    local want = seen(new)
    for i = 1, math.max(#one.got, #want) do
      t.eq(one.got[i], want[i], "round " .. round)
    end
  end
end)

t.test("flair does not change the order of the list or what the filter finds", function()
  local full = everybody()
  for i, one in ipairs(full) do
    full[i] = t.copy(one, fixtures.flair)
  end
  local m = window(nil, full)
  local order = {}
  for i, one in ipairs(shown(m)) do
    order[i] = one:gsub(" Ask me about ships", "")
  end
  t.eq(order, { "Staff", "Tamarindo", "Players", "Bob", "Orin | Away", "Rowena", "Mira | PK", "Tam" })
  m.enter(filter, "mage")
  t.eq(shown(m), { "Bob Ask me about ships" })
end)

t.test("of 60 players with full flair only the one that changed is drawn again", function()
  local function sixty(words)
    local made = {}
    for i, one in ipairs(fixtures.players60) do
      made[i] = t.copy(one, fixtures.flair)
    end
    made[40].words = words
    return made
  end
  local m = window(nil, sixty("Here"))
  local css, drawn = StickMUD.theme.css, 0
  function StickMUD.theme.css(kind, detail)
    drawn = drawn + (kind == "row_banner" and 1 or 0)
    return css(kind, detail)
  end
  local before = m.changes()
  m.receive("Game.Players.List", sixty("Here"))
  m.advance(0)
  t.eq({ m.changes() - before, drawn }, { 0, 0 })
  m.receive("Game.Players.List", sixty("There"))
  m.advance(0)
  t.ok(m.changes() - before <= 10, "changes: " .. m.changes() - before)
  t.eq(drawn, 1, "rows gone through")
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

-- ---- What a player chose for the card ---------------------------------------------------------------------------

-- All that is drawn of the card, from the bottom up, a line for each label: name, place, words, tooltip, what a screen
-- reader says, whether it takes clicks, and its style without that of its tooltip.
local function drawn(m)
  local labels, made = {}, {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.kind == "label"
      and (widget.name:find("^sm_popup_") or widget.name == "sm_over_card") then
      labels[#labels + 1] = widget
    end
  end
  table.sort(labels, function(a, b) return a.z < b.z end)
  for i, widget in ipairs(labels) do
    made[i] = table.concat({ widget.name, table.concat({ widget.x, widget.y, widget.w, widget.h }, " "), widget.text,
      widget.tooltip or "", widget.accessibleName or "",
      widget.clickthrough and "through" or widget.accessibleRole or "",
      (widget.style:gsub("QToolTip{[^}]*}", "")) }, " | ")
  end
  return made
end

local card135 = arg[0]:gsub("run%.lua$", "card135.txt")

t.test("a card without flair is as in version 135, label for label", function()
  local kept = {}
  for line in io.lines(card135) do
    kept[#kept + 1] = line
  end
  for _, extra in ipairs({ {}, { tier = 0, words = " ", clan_tag = "", flair = { card = "plaid", name = 7,
    frame = "disco", scene = "moon", banner = "fire", movement = "sideways" } } }) do
    local made = {}
    for _, mode in ipairs({ "night", "day" }) do
      local m = window()
      StickMUD.settings.set("theme", mode)
      m.receive("Room.Players", { { name = "bob", fullname = "Bob" } })
      card(m, t.copy(bob{ afk = 1, opt_in_pk = 1 }, extra))
      for _, line in ipairs(drawn(m)) do
        made[#made + 1] = line
      end
    end
    for i = 1, math.max(#kept, #made) do
      t.eq(made[i], kept[i], "line " .. i)
    end
  end
end)

-- Bob, who has chosen everything, tier 5 when nothing else is said.
local function chosen(looks, changes)
  return t.copy(bob(), t.copy({ tier = 5, words = "Hunting wraiths in Eidolon", clan_tag = "LAN",
    flair = t.copy({ card = "fire", name = "gold", banner = "none", frame = "laurel", scene = "spirit",
      movement = "off" }, looks) }, changes))
end

local realms = { "fire", "water", "earth", "wind", "spirit" }
local everyFrame = { "line", "laurel", "thorns", "flames", "stars" }

local function piece(m, id)
  local widget = m.widget(on(id))
  return widget and widget.visible and widget or nil
end

local function covers(a, b)
  return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

-- What stands on the card itself, not in the scrolling rows.
local function written(m)
  local made = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.kind == "label" and widget.name:find("^sm_popup_") and plain(widget.text) ~= ""
      and not widget.name:find("^sm_popup_facts_") then
      made[#made + 1] = widget
    end
  end
  return made
end

t.test("the band has the color of the card, for each of the six, and gold for one it does not know", function()
  local m = window()
  for look, token in pairs({ gold = "or", fire = "fire", water = "water", earth = "earth", wind = "wind",
    spirit = "spirit", plaid = "or" }) do
    card(m, chosen({ card = look, scene = "none" }))
    local band = piece(m, "band")
    t.has(band.style, "QLabel{background-color: " .. StickMUD.theme.color(token .. "_fill"))
    t.eq({ band.w, band.h }, { 364, 52 }, look)
  end
end)

t.test("a scene stands in the band's place, neither stretched nor squeezed, and the portrait rises into it", function()
  for _, scene in ipairs(realms) do
    for _, size in ipairs({ { 1440, 900, 14 }, { 1440, 900, 20 }, { 1000, 700, 14 }, { 800, 600, 14 } }) do
      local m = window({ width = size[1], height = size[2] })
      StickMUD.settings.set("textSize", { players = size[3] })
      card(m, chosen({ scene = scene }))
      local band, portrait, at = piece(m, "band"), piece(m, "portrait"), m.widget(on("back"))
      local top, bottom = band.style:match("art/scenes/" .. scene .. '%.jpg"%) (%d+) 0 (%d+) 0 stretch')
      local note = scene .. " in " .. size[1] .. " with text of " .. size[3]
      t.ok(top, note .. ": " .. band.style)
      t.ok(math.abs((422 - top - bottom) / 860 - band.h / band.w) < 0.003, note .. " is squeezed")
      t.eq({ band.x, band.y, band.w }, { at.x, at.y, at.w }, note)
      t.ok(band.h >= 52 and band.h <= 132, note .. ": " .. band.h)
      t.ok(size[2] < 900 or band.h == 132, note .. " has the room for all of it: " .. band.h)
      t.ok(portrait.y >= band.y + 28 and portrait.y < band.y + band.h - 20, note)
      sound(m)
    end
  end
end)

t.test("a scene gives way before the rows have to scroll", function()
  for height = 560, 900, 20 do
    local m = window({ width = 1000, height = height })
    card(m, chosen())
    local tall = piece(m, "band").h
    t.ok(tall == 52 or not m.scrolls(on("facts")), height .. ": the rows scroll below a scene of " .. tall)
    sound(m)
  end
end)

t.test("the parts lie over each other in one order, whenever the player chooses them", function()
  local m = window()
  card(m)
  local order = { "band", "band_line", "mat", "portrait", "frame", "presence", "presence_square", "away" }
  for _, looks in ipairs({ { frame = "none" }, {}, { scene = "none" }, { frame = "stars" } }) do
    m.receive("Game.Players.Info", chosen(looks, { afk = 1 }))
    m.receive("Game.Players.List", { chosen(looks, { afk = 1 }) })
    m.advance(0)
    local last = 0
    for _, id in ipairs(order) do
      local one = piece(m, id)
      t.ok(not one or one.z > last, id .. " is too low")
      last = one and one.z or last
    end
    t.eq({ piece(m, "band_line") ~= nil, piece(m, "mat") ~= nil, piece(m, "frame") ~= nil },
      { looks.scene ~= "none", looks.scene ~= "none" and looks.frame == "none", looks.frame ~= "none" })
  end
end)

t.test("a frame stands around the portrait, lets clicks through and covers nothing", function()
  for _, size in ipairs({ { 1440, 900 }, { 800, 600 }, { 400, 800 }, { 360, 700 } }) do
    for _, text in ipairs({ 10, 14, 20, 24 }) do
      for _, scene in ipairs({ "none", "water" }) do
        local m = window({ width = size[1], height = size[2] })
        StickMUD.settings.set("textSize", { players = text })
        for _, frame in ipairs(everyFrame) do
          local name = frame == "stars" and "bartholomew" or "bob"
          local looks = { frame = frame, scene = scene }
          m.receive("Game.Players.List", { chosen(looks, { name = name, coder = 400, afk = 1, opt_in_pk = 1,
            tier = 9 }) })
          open(m, name)
          local note = table.concat({ size[1], text, frame, scene }, " ")
          local one, portrait = piece(m, "frame"), piece(m, "portrait")
          t.eq({ one.x, one.y, one.w, one.h }, { portrait.x - 16, portrait.y - 16, 136, 148 }, note)
          t.has(one.style, 'image: url("')
          t.has(one.style, "art/frames/" .. frame .. '.png")')
          t.eq(one.clickthrough, true)
          for _, widget in ipairs(written(m)) do
            t.ok(not covers(one, widget), note .. ": it covers " .. widget.name)
          end
          t.ok(not covers(one, piece(m, "words_tip")), note .. ": it covers the tip")
          sound(m)
        end
      end
    end
  end
end)

-- The moving pictures on the scene and on the frame.
local function moving(m)
  local made = {}
  for _, id in ipairs({ "band", "frame" }) do
    local widget = m.widget(on(id))
    made[id] = widget and widget.movie and widget.movie:match("/StickMUD/(.*)$")
  end
  return made
end

local sparks, flames = "art/movement/scene-fire@2x.gif", "art/movement/frame-flames@2x.gif"

t.test("who chose movement has sparks over the scene of fire and a frame of flames that burn", function()
  for _, mode in ipairs({ "night", "day" }) do
    local m = window()
    StickMUD.settings.set("theme", mode)
    card(m, chosen({ scene = "fire", frame = "flames" }))
    t.eq(moving(m), {})
    local still = drawn(m)
    m.receive("Game.Players.Info", chosen({ scene = "fire", frame = "flames", movement = "on" }))
    m.advance(0)
    t.eq(moving(m), { band = sparks, frame = flames })
    -- The scene stays below the sparks. The still flames would be seen beside those that move.
    t.has(piece(m, "band").style, "art/scenes/fire.jpg")
    t.ok(not piece(m, "frame").style:find("url", 1, true), piece(m, "frame").style)
    local now, others = drawn(m), 0
    t.eq(#now, #still)
    for i, line in ipairs(now) do
      others = others + (line == still[i] and 0 or 1)
      local id = line:match("^" .. on("(%l+) |"))
      t.ok(line == still[i] or id == "frame" or id == "band" or id == "name", line)
    end
    t.eq(others, 3)
    local size = { piece(m, "frame").w, piece(m, "frame").h }
    t.eq(size, { 136, 148 }, "the picture is drawn for this size")
    m.receive("Game.Players.Info", chosen({ scene = "fire", frame = "flames" }))
    m.advance(0)
    t.eq({ moving(m), drawn(m) }, { {}, still })
  end
end)

t.test("what moves over a scene stays at its place in it on every card, and in sight", function()
  for _, size in ipairs({ { 1440, 900 }, { 1000, 700 }, { 800, 600 }, { 1000, 560 }, { 400, 800 }, { 360, 700 } }) do
    for _, text in ipairs({ 10, 14, 20, 24 }) do
      local m = window({ width = size[1], height = size[2] })
      StickMUD.settings.set("textSize", { players = text })
      for _, scene in ipairs(realms) do
        card(m, chosen({ scene = scene, movement = "on" }))
        local band, note = piece(m, "band"), table.concat({ scene, size[1], size[2], text }, " ")
        local top = band.style:match(scene .. '%.jpg"%) (%d+) 0')
        local below, left = band.style:match("padding: 0px 0px (%d+)px (%d+)px;")
        t.has(band.style, "qproperty-alignment: 'AlignLeft | AlignBottom';")
        local x, y, fromLeft, under = unpack(StickMUD.card.origins[scene])
        local scale = band.w / 860
        local down = (y - top) * scale
        t.ok(math.abs(x * scale - (left + fromLeft)) <= 1, note .. ": beside it, " .. left)
        -- The wind may blow a little higher or lower, the others belong to something in the picture.
        t.ok(math.abs(down - (band.h - below - under)) <= (scene == "wind" and 16 or 1), note .. ": " .. below)
        t.ok(down > 8 and down < band.h - 2, note .. ": it is not in sight")
      end
    end
  end
end)

t.test("each moves by itself, and what is not chosen any more stands still", function()
  local m = window()
  card(m)
  for _, one in ipairs({
    { { scene = "fire", frame = "none" }, { band = sparks } },
    { { scene = "none", frame = "flames" }, { frame = flames } },
    { { scene = "wind", frame = "flames" }, { band = "art/movement/scene-wind@2x.gif", frame = flames } },
    { { scene = "fire", frame = "stars" }, { band = sparks, frame = "art/movement/frame-stars@2x.gif" } },
    { { scene = "fire", frame = "flames" }, { band = sparks, frame = flames } },
    { { scene = "none", frame = "none" }, {} },
    { { scene = "none", frame = "none", card = "fire" }, {} },
    { { scene = "fire", frame = "flames", movement = "off" }, {} },
    { { scene = "wind", frame = "stars", movement = "off" }, {} },
  }) do
    m.receive("Game.Players.Info", chosen(t.copy({ movement = "on" }, one[1])))
    m.advance(0)
    t.eq(moving(m), one[2], one[1].scene .. " and " .. one[1].frame)
    local frame = piece(m, "frame")
    t.eq(frame ~= nil, one[1].frame ~= "none")
    t.eq(piece(m, "band").style:find("padding: 0px 0px", 1, true) ~= nil, one[2].band ~= nil)
    t.ok(not frame or frame.movie or frame.style:find("art/frames/" .. one[1].frame .. ".png", 1, true))
  end
end)

t.test("what moves goes on through news, a new theme, a new size and a tell, and ends with the card", function()
  local m = window()
  local looks = { scene = "fire", frame = "flames", movement = "on" }
  card(m, chosen(looks))
  m.receive("Game.Players.List", { chosen(looks, { afk = 1, words = "Gone fishing" }) })
  m.advance(0)
  StickMUD.settings.set("theme", "day")
  m.advance(0)
  m.resize(1000, 600)
  m.advance(1)
  t.eq(moving(m), { band = sparks, frame = flames })
  t.eq({ m.widget(on("band")).movies, m.widget(on("frame")).movies }, { 1, 1 }, "it began again")
  StickMUD.card.close()
  t.eq({ m.widget(on("band")), m.widget(on("frame")) }, {})
end)

t.test("without its moving picture a card shows the still one, and what moved before ends", function()
  local m = window()
  card(m, chosen({ scene = "fire", frame = "flames", movement = "on" }))
  t.eq(moving(m), { band = sparks, frame = flames })
  StickMUD.parts.movingPath = function(_, name) return name ~= "none" and "/nowhere/" .. name .. "@2x.gif" or nil end
  m.receive("Game.Players.Info", chosen({ scene = "water", frame = "stars", movement = "on" }))
  m.advance(0)
  t.eq(moving(m), {})
  t.eq({ m.widget(on("band")).movie, m.widget(on("frame")).movie }, {})
  t.has(piece(m, "band").style, "art/scenes/water.jpg")
  t.has(piece(m, "frame").style, "art/frames/stars.png")
end)

t.test("a light goes over the name of who chose movement, letter by letter, and rests before it comes again", function()
  local m = window()
  card(m, chosen({ name = "fire" }))
  local still, idle = piece(m, "name").text, m.timerCount()
  m.advance(3)
  t.eq(piece(m, "name").text, still)
  for _, one in ipairs({ { "fire", "fire_tint" }, { "gold", "or_tint" }, { "plain", "ink" } }) do
    m.receive("Game.Players.Info", chosen({ name = one[1], movement = "on" }))
    m.advance(0)
    t.eq(m.timerCount(), idle + 1)
    local seen, rests = {}, 0
    for _ = 1, 40 do
      m.advance(0.1)
      local letter, others = lit(piece(m, "name"), one[2])
      t.ok(others <= 3, one[1] .. ": " .. others)
      rests = rests + (others == 0 and 1 or 0)
      if letter and letter ~= seen[#seen] then
        seen[#seen + 1] = letter
      end
      t.eq(said(m, "name"), "Bob")
      t.eq(piece(m, "name").accessibleName, "Bob")
    end
    t.has(table.concat(seen), "Bob", one[1])
    t.ok(rests > 10, one[1] .. " never rests: " .. rests)
  end
  m.receive("Game.Players.Info", chosen({ name = "fire" }))
  m.advance(0)
  t.eq({ piece(m, "name").text, m.timerCount() }, { still, idle })
end)

t.test("the light goes on through news about the player, and its timer ends with the card", function()
  local m = window()
  m.receive("Game.Players.List", { chosen({ movement = "on" }) })
  m.advance(1)
  local idle = m.timerCount()
  open(m, "bob")
  m.advance(0.2)
  t.eq(lit(piece(m, "name"), "or_tint"), "o")
  m.receive("Game.Players.List", { chosen({ movement = "on" }, { afk = 1 }) })
  m.advance(0)
  t.eq(lit(piece(m, "name"), "or_tint"), "o", "it began again")
  StickMUD.card.close()
  m.advance(0)
  t.eq(m.timerCount(), idle)
  m.advance(1)
  t.eq(m.takeErrors(), {})
end)

t.test("the setting Movement stops all on an open card at once, and starts it again", function()
  local m = window()
  card(m, chosen({ scene = "fire", frame = "flames", movement = "on" }))
  m.advance(0.2)
  local sent = #m.sent
  StickMUD.settings.set("movement", false)
  m.advance(0)
  t.eq(moving(m), {})
  t.has(piece(m, "frame").style, "art/frames/flames.png")
  local still = piece(m, "name").text
  m.advance(3)
  t.eq({ piece(m, "name").text, select(2, lit(piece(m, "name"), "or_tint")) }, { still, 0 })
  StickMUD.settings.set("movement", true)
  m.advance(0)
  t.eq(moving(m), { band = sparks, frame = flames })
  m.advance(0.1)
  t.ok(lit(piece(m, "name"), "or_tint"))
  t.eq(#m.sent, sent)
end)

t.test("in the list the light goes over a name only while the mouse is on its row", function()
  local function text(m, name)
    return pieces(m, name).text
  end
  local m = window(nil, { flaired("bob", { name = "fire", movement = "on" }), flaired("mira", { movement = "off" }),
    flaired("orin", { name = "plain", movement = "on" }) })
  m.advance(1)
  local idle, still = m.timerCount(), text(m, "Bob").text
  m.advance(3)
  t.eq(text(m, "Bob").text, still)
  m.hover(pieces(m, "Bob").base.name)
  m.advance(0.1)
  t.eq({ lit(text(m, "Bob"), "fire_tint") }, { "B", 2 })
  t.eq(find(m, "Bob").text, "Bob 88 elf mage")
  t.eq(m.timerCount(), idle + 1)
  m.receive("Game.Players.List", { flaired("bob", { name = "fire", movement = "on" }, { level = 89 }),
    flaired("mira", { movement = "off" }), flaired("orin", { name = "plain", movement = "on" }) })
  m.advance(0)
  t.eq(lit(text(m, "Bob"), "fire_tint"), "B")
  m.hover(pieces(m, "Mira").base.name)
  t.eq({ text(m, "Bob").text, m.timerCount() }, { still, idle })
  m.hover(pieces(m, "Orin").base.name)
  m.advance(0.1)
  t.eq(lit(text(m, "Orin"), "ink"), "O")
  StickMUD.settings.set("movement", false)
  m.advance(0)
  t.eq({ select(2, lit(text(m, "Orin"), "ink")), StickMUD.parts.gleamTimer }, { 0 })
  StickMUD.settings.set("movement", true)
  m.advance(0.1)
  t.ok(lit(text(m, "Orin"), "ink"))
  m.enter("main", "gui layout quiet")
  m.advance(0.1)
  t.eq(StickMUD.panels.isVisible("players"), false)
  t.eq({ next(StickMUD.parts.gleaming), StickMUD.parts.gleamTimer }, {}, "it goes on where nobody sees it")
end)

-- What a screen reader finds in a row: Mudlet takes a label's text where the label has no name.
local function spoken(m, name)
  local base, made = pieces(m, name).base.name, {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and (widget.name == base or widget.name:find(base .. "_", 1, true) == 1) then
      local said = (widget.accessibleName or "") ~= "" and widget.accessibleName or plain(widget.text or "")
      made[#made + 1] = said:find("%S") and said or nil
    end
  end
  return made
end

t.test("a screen reader hears a player's row once, and nothing of the light", function()
  local function told(changes)
    return { flaired("bob", { movement = "on" }, t.copy({ tier = 0, clan_tag = "" }, changes)) }
  end
  local m = window(nil, told())
  local all = "Bob, Hunting wraiths in Eidolon, 88 elf mage"
  t.eq(spoken(m, "Bob"), { all })
  local own = pieces(m, "Bob").text.accessibleName
  t.ok((own or "") ~= "", "without a name of its own each letter would be news")
  m.hover(pieces(m, "Bob").base.name)
  for _ = 1, 30 do
    m.advance(0.1)
    t.eq({ pieces(m, "Bob").text.accessibleName, spoken(m, "Bob") }, { own, { all } })
  end
  local text = pieces(m, "Bob").text.name
  m.receive("Game.Players.List", { row("tamarindo", 1, "human", "none", { coder = 400 }) })
  m.advance(0)
  for _, one in ipairs(rows(m)) do
    t.ok(#spoken(m, one.text:match("^%a+")) > 0, one.text .. " is silent")
  end
  local heading = m.widget(find(m, "Staff").name .. "_text")
  t.eq(heading.accessibleName or "", "", "a heading that was a player's row, " .. text)
end)

t.test("the light over a name ends when another script puts its panel in the place of the list", function()
  local m = window(nil, { flaired("bob", { movement = "on" }) })
  m.advance(1)
  m.hover(pieces(m, "Bob").base.name)
  m.advance(0.1)
  local parts, panels = StickMUD.parts, StickMUD.panels
  t.ok(parts.gleamTimer)
  local own = {}
  for key, value in pairs(panels.defs.players) do
    own[key] = value
  end
  own.box = nil
  panels.register(own)
  t.ok(not next(parts.gleaming) and not parts.gleamTimer, "it writes on labels that are gone")
  m.advance(1)
  t.eq(m.takeErrors(), {})
end)

t.test("the light takes a letter with its accent as one, and what looks like HTML as text", function()
  local m = window()
  local parts, theme, none = StickMUD.parts, StickMUD.theme, "\226\128\140"
  local label = parts.label(StickMUD.panels.defs.players.box, "lit", { 0, 0, 200, 30 }, "text")
  parts.gleam(label, "<&\"\195\169e\204\129", nil, 14, function(html) return "<b>" .. html .. "</b>" end)
  local letters = { "&lt;", "&amp;", "&quot;", "\195\169", "e\204\129" }
  for i, letter in ipairs(letters) do
    m.advance(0.1)
    local html = m.widget(label.name).text
    t.has(html, string.format('<span style="color: %s;">%s</span>', theme.color("or_tint"), letter .. none))
    t.eq((html:gsub("<[^>]*>", "")), table.concat(letters, none) .. none, i)
  end
  parts.still(label)
end)

t.test("the light over a name ends with the GUI", function()
  local m = window(nil, { flaired("bob", { name = "fire", movement = "on" }) })
  m.advance(1)
  m.hover(pieces(m, "Bob").base.name)
  m.advance(0.1)
  local parts = StickMUD.parts
  t.ok(parts.gleamTimer)
  m.raise("sysUninstallPackage", "StickMUD")
  t.ok(not next(parts.gleaming) and not parts.gleamTimer, "it writes on labels that are gone")
end)

t.test("the words stand beside the portrait as they were written", function()
  local m = window()
  card(m, chosen())
  local words, portrait = piece(m, "words"), piece(m, "portrait")
  t.eq(plain(words.text), "Hunting wraiths in Eidolon")
  t.eq(words.tooltip, nil)
  t.eq(words.accessibleName, "Bob's words: Hunting wraiths in Eidolon")
  t.ok(words.x >= portrait.x + portrait.w and words.y + words.h <= portrait.y + portrait.h + 16)
  local band = piece(m, "band")
  t.ok(words.y >= band.y + band.h, "they lie on the band")
  local tip = piece(m, "words_tip")
  t.eq({ tip.x + tip.w, tip.clickthrough }, { words.x + 1, true })
  local odd = "<b>&amp; %s %1 \"it's\" </b><img>"
  m.receive("Game.Players.List", { chosen({}, { words = odd, clan_tag = "<i>&" }) })
  m.advance(0)
  t.eq({ said(m, "words"), said(m, "tag") }, { odd, "<i>&" })
  t.ok(not piece(m, "words").text:find("<img", 1, true) and not piece(m, "tag").text:find("<i>&", 1, true))
  t.has(piece(m, "words").accessibleName, odd)
  m.receive("Game.Players.List", { chosen({}, { words = "" }) })
  m.advance(0)
  t.eq({ piece(m, "words"), piece(m, "words_tip") }, {})
end)

t.test("long words take the lines there is room for, and the tooltip has the rest", function()
  -- Each is one letter to a player, which is not cut apart.
  local family = ("\240\159\145\169\226\128\141"):rep(15) .. "\240\159\145\169"
  local accented = "e" .. ("\204\129"):rep(31)
  for _, size in ipairs({ { 1440, 900 }, { 400, 800 } }) do
    for _, text in ipairs({ 10, 14, 18, 24 }) do
      for _, looks in ipairs({ { scene = "none" }, { scene = "wind", frame = "none" }, {} }) do
        for _, all in ipairs({ ("W"):rep(32), "Ask me about the old lighthouses", "WWWWWWW WWWWWWW WWWWWWWWWWWWWWWW",
          ("\195\169"):rep(32), family, accented, "x" }) do
          local m = window({ width = size[1], height = size[2] })
          StickMUD.settings.set("textSize", { players = text })
          m.receive("Game.Players.List", { chosen(looks, { words = all, coder = 400, afk = 1, opt_in_pk = 1 }) })
          card(m, false)
          local label, name = piece(m, "words"), piece(m, "name")
          local note = table.concat({ size[1], text, looks.scene or "spirit", all }, " ")
          t.ok(label.y + label.h <= name.y, note .. ": they reach into the name")
          local cut = label.text:find("…", 1, true) ~= nil
          local html = label.text:gsub("^<div[^>]*>", ""):gsub("</div>$", "")
          local pixels = tonumber(label.text:match("font%-size: (%d+)px"))
          t.ok(pixels == text or pixels >= 14 and pixels < text, note .. ": " .. pixels)
          t.ok(not cut or pixels <= 14, note .. ": cut before it was written smaller")
          t.eq(label.w, StickMUD.parts.width(html, pixels) + 22, note)
          local card = m.widget(on("back"))
          t.ok(label.x + label.w <= card.x + card.w - 18, note .. ": they reach into the edge")
          t.eq((label.tooltip or ""):gsub("</?qt>", ""), cut and all or "", note)
          t.eq(label.accessibleName, "Bob's words: " .. all)
          if cut and (all == family or all == accented) then
            t.eq(html, "<i>…</i>", note)
          else
            t.ok(not cut or #label.text > 60, note)
          end
          sound(m)
        end
      end
    end
  end
  local m = window()
  card(m, chosen({}, { words = "Ask me about the old lighthouses" }))
  t.eq(piece(m, "words").tooltip, nil, "two lines at the usual size")
  t.has(piece(m, "words").text, "<i>Ask")
  m = window({ width = 280, height = 1400 })
  StickMUD.settings.set("textSize", { players = 24 })
  local long = ("W"):rep(32)
  card(m, chosen({}, { words = long }))
  local words = piece(m, "words")
  t.ok(plain(words.text):gsub(" ", ""):find("^WW+…$"), words.text)
  t.has(words.text, "font-size: 14px")
  t.eq({ words.tooltip, words.accessibleName }, { long, "Bob's words: " .. long })
  t.ok(words.y + words.h <= piece(m, "name").y)
  m = window({ width = 180, height = 700 })
  card(m, chosen({}, { words = long }))
  t.eq(plain(piece(m, "words").text), "…", "with room for nothing the tooltip has all of it")
  t.eq(piece(m, "words").tooltip, long)
end)

t.test("the clan tag stands after the name, and a long name makes room for it", function()
  for _, text in ipairs({ 14, 24 }) do
    local m = window({ width = 400, height = 800 })
    StickMUD.settings.set("textSize", { players = text })
    m.receive("Game.Players.List", { chosen({}, { name = "wwwwwwwwwww", clan_tag = "WWWWW" }), chosen() })
    for _, who in ipairs({ "wwwwwwwwwww", "Bob" }) do
      open(m, who)
      local name, tag = piece(m, "name"), piece(m, "tag")
      t.ok(tag.x >= name.x + name.w and tag.x <= name.x + name.w + 14, who .. " and the tag")
      t.ok(name.w < 200 or who ~= "Bob", "the tag stands far from the name")
      t.ok(tag.y > name.y and tag.y + tag.h < name.y + name.h)
      t.ok(tag.x + tag.w <= piece(m, "who").x + piece(m, "who").w, "the tag leaves the card")
      t.has(tag.style, "border: 1px solid " .. StickMUD.theme.color("dim"))
      t.eq(tag.accessibleName, "Clan " .. (who == "Bob" and "LAN" or "WWWWW"))
      t.eq(plain(name.text):lower(), who:lower())
    end
  end
end)

-- What a style or a text says of a color, as "#123456".
local function paint(widget)
  local ground = widget.style:match("background%-color: (#?%w+)")
  return ground, widget.text:match('color: (#%x+)') or widget.style:match("[^-]color: (#%x+)")
end

t.test("all that is written on the card reads at 4.5:1 with every color and scene, by day and night", function()
  local m = window()
  local looks = {}
  for i, look in ipairs({ "gold", unpack(realms) }) do
    looks[#looks + 1] = { card = look, scene = "none", name = nameLooks[i] }
    looks[#looks + 1] = look ~= "gold" and { scene = look, name = nameLooks[i], frame = "none" } or nil
  end
  t.eq(#looks, 11)
  local contrast, color = StickMUD.theme.contrast, StickMUD.theme.color
  for _, mode in ipairs({ "day", "night" }) do
    StickMUD.settings.set("theme", mode)
    local seen = {}
    for _, look in ipairs(looks) do
      card(m, chosen(look, { coder = 400, afk = 1, opt_in_pk = 1, tier = 9 }))
      m.receive("Game.Players.List", { chosen(look, { coder = 400, afk = 1, opt_in_pk = 1, tier = 9 }) })
      m.advance(0)
      local band = piece(m, "band")
      for _, widget in ipairs(written(m)) do
        local ground, ink = paint(widget)
        if ground == "transparent" then
          t.ok(not covers(band, widget), widget.name .. " has only the band as its ground")
          ground = color("field")
        end
        t.ok(contrast(ground, ink) >= 4.5, table.concat({ widget.name, mode, ink, ground }, " "))
        seen[widget.name] = true
      end
      local ink = piece(m, "name").text:match("color: (#%x+)")
      t.eq(ink, look.name ~= "plain" and color((look.name == "gold" and "or" or look.name) .. "_tint") or nil,
        look.name)
      for _, id in ipairs({ "support", "statue" }) do
        local sign = piece(m, "mark_" .. id .. "_icon").style:match("icons/[%w_]+%-(%x+)")
        t.ok(contrast("#" .. sign, (paint(piece(m, "mark_" .. id)))) >= 4.5, id)
      end
    end
    for _, id in ipairs({ "staff", "away", "pk", "words", "name", "tag", "who" }) do
      t.ok(seen[on(id)], id .. " was not looked at")
    end
  end
end)

t.test("the heart is there from the first tier, the gold edge from the sixth, the statue only at the ninth", function()
  local m = window()
  local plainEdge = "border: 1px solid " .. StickMUD.theme.color("dim")
  for tier = 0, 9 do
    m.receive("Game.Players.List", { chosen({}, { tier = tier }) })
    card(m, chosen({}, { tier = tier }))
    local heart, statue, edge, box = piece(m, "mark_support"), piece(m, "mark_statue"), m.widget("sm_over_card"),
      m.widget(on("back"))
    t.eq({ heart ~= nil, statue ~= nil }, { tier > 0, tier == 9 }, tier)
    if heart then
      t.eq({ heart.tooltip, heart.accessibleName }, { "Supports StickMUD", "Supports StickMUD" })
      t.has(heart.style, "background-color: " .. StickMUD.theme.color("or_fill"))
      t.has(piece(m, "mark_support_icon").style, "icons/heart_full-")
      t.ok(heart.x > piece(m, "mark_deity").x and heart.y == piece(m, "mark_deity").y, "after the earned ones")
    end
    if statue then
      t.eq({ statue.tooltip, statue.accessibleName }, { "Has a statue in the game", "Has a statue in the game" })
    end
    t.has(edge.style, tier >= 6 and "double " .. StickMUD.theme.color("or_fill") or plainEdge)
    local line = tier >= 6 and 7 or 1
    t.eq({ box.x - edge.x, box.y - edge.y, edge.w - box.w, edge.h - box.h }, { line, line, 2 * line, 2 * line }, tier)
    t.eq(box.w, 364, "the card is as wide inside as ever")
    sound(m)
  end
end)

t.test("a card that is open when the game shows that it has six tiers has the statue at once", function()
  local m = window()
  m.receive("Game.Players.List", { chosen({}, { tier = 6 }) })
  card(m, chosen({}, { tier = 6 }))
  t.eq(piece(m, "mark_statue"), nil)
  m.receive("Char.Flair", t.copy(fixtures["Char.Flair"], { parts = fixtures.sixTiers }))
  m.advance(0)
  t.ok(piece(m, "mark_statue"))
  t.eq(asked(m), {}, "the game is not asked again")
  sound(m)
end)

t.test("a name on the card has its theme's colors, and follows day and night", function()
  local m = window()
  for _, tag in ipairs({ "LAN", "" }) do
    card(m, chosen({ name = "harlequin" }, { clan_tag = tag }))
    for _, mode in ipairs({ "day", "night" }) do
      StickMUD.settings.set("theme", mode)
      m.advance(0)
      local name, four = piece(m, "name"), StickMUD.theme.nameColors.harlequin[mode]
      t.eq(colorsIn(name.text), { four[1], StickMUD.theme.between(four[2], four[3]), four[4] }, mode)
      t.eq({ said(m, "name"), name.accessibleName, name.tooltip }, { "Bob", "Bob" })
      t.ok(getLabelSizeHint(name.name) <= name.w)
      sound(m)
    end
    m.receive("Game.Players.Info", bob())
    m.advance(0)
    t.eq(colorsIn(piece(m, "name").text), {}, "it stays when the flair is gone")
  end
end)

t.test("a long name in several colors is written smaller and then cut, and its tag stands behind it", function()
  local cut = {}
  for _, size in ipairs({ { 1440, 900 }, { 360, 700 } }) do
    for _, text in ipairs({ 14, 24 }) do
      local m = window({ width = size[1], height = size[2] }, { chosen({ name = "bones" }, { name = "bartholomew",
        clan_tag = "WWWWW" }) })
      local undo = spread(m, 6)
      StickMUD.settings.set("textSize", { players = text })
      open(m, "Bartholomew")
      local name, tag = piece(m, "name"), piece(m, "tag")
      local note = size[1] .. " with text of " .. text
      t.ok(getLabelSizeHint(name.name) <= name.w, note .. ": the name is wider than its label")
      t.ok(tag.x >= name.x + name.w and tag.x + tag.w <= piece(m, "who").x + piece(m, "who").w, note)
      t.eq({ name.accessibleName, name.tooltip }, { "Bartholomew", said(m, "name") ~= "Bartholomew" and "Bartholomew"
        or nil }, note)
      cut[#cut + 1] = name.tooltip ~= nil
      undo()
    end
  end
  t.eq(cut, { false, false, false, true }, "it is written smaller before it is cut")
end)

t.test("the light goes over a name in several colors on the card and in the list, and leaves them", function()
  local m = window(nil, { chosen({ name = "warlord", movement = "on" }) })
  card(m, chosen({ name = "warlord", movement = "on" }))
  local still = StickMUD.parts.manyColors("Bob", "warlord")
  t.eq(colorsIn(still)[1], "#f3f5f7")
  m.advance(0.1)
  t.eq(colorsIn(piece(m, "name").text)[1], StickMUD.theme.color("fire_tint"))
  t.eq({ said(m, "name"), piece(m, "name").accessibleName }, { "Bob", "Bob" })
  StickMUD.settings.set("theme", "day")
  m.advance(0.1)
  t.eq(colorsIn(piece(m, "name").text)[2], StickMUD.theme.color("fire_tint"), "it goes on by day")
  StickMUD.settings.set("movement", false)
  m.advance(0)
  t.eq(colorsIn(piece(m, "name").text)[1], "#4f5b68")
  StickMUD.settings.set("theme", "night")
  m.advance(0)
  t.has(piece(m, "name").text, still)
  StickMUD.settings.set("movement", true)
  StickMUD.card.close()
  t.has(pieces(m, "Bob").text.text, still)
  m.hover(pieces(m, "Bob").base.name)
  m.advance(0.2)
  t.eq(colorsIn(pieces(m, "Bob").text.text)[2], StickMUD.theme.color("fire_tint"))
  m.advance(0.4)
  t.has(pieces(m, "Bob").text.text, still, "it rests")
end)

t.test("the heart shows before the game has answered", function()
  local m = window(nil, { chosen({}, { tier = 1 }) })
  open(m, "Bob")
  t.eq({ piece(m, "mark_support") ~= nil, piece(m, "mark_noble") }, { true, nil })
  sound(m)
end)

t.test("with the gold edge and everything on it the card stays inside every window", function()
  for _, size in ipairs({ { 1440, 900 }, { 1000, 700 }, { 800, 600 }, { 400, 800 }, { 360, 700 } }) do
    for _, text in ipairs({ 14, 24 }) do
      local m = window({ width = size[1], height = size[2] })
      StickMUD.settings.set("textSize", { players = text })
      m.receive("Room.Players", { { name = "bob", fullname = "Bob" } })
      card(m, t.copy(filled(), chosen({}, { tier = 9, words = ("W"):rep(32), afk = 1, opt_in_pk = 1, coder = 400 })))
      sound(m)
      local card = m.widget("sm_over_card")
      t.ok(card.y + card.h <= m.widget("sm_strip_back").y or size[2] < 700 or text == 24, "it covers the strip")
    end
  end
end)

t.test("what the player no longer has goes from the open card at once", function()
  local m = window()
  open(m, "Bob")
  m.receive("Game.Players.Info", bob())
  m.advance(0)
  local bare = drawn(m)
  local all = chosen({}, { tier = 6 })
  m.receive("Game.Players.List", { all })
  m.advance(0)
  t.ok(#drawn(m) > #bare and piece(m, "frame"))
  m.receive("Game.Players.List", { bob() })
  m.advance(0)
  t.eq(drawn(m), bare, "after a list")
  m.receive("Game.Players.List", { all })
  m.advance(0)
  m.receive("Game.Players.Info", bob())
  m.advance(0)
  t.eq(drawn(m), bare, "after an answer that is newer than the list")
end)

t.test("news that says nothing new about a player's looks draws nothing", function()
  local m = window(nil, { chosen({}, { tier = 6 }) })
  card(m, chosen({}, { tier = 6 }))
  local before = m.changes()
  m.receive("Game.Players.List", { chosen({}, { tier = 6 }) })
  StickMUD.bus.emit("status")
  m.advance(0)
  t.eq(m.changes(), before)
  StickMUD.settings.set("theme", "day")
  m.advance(0)
  before = m.changes()
  StickMUD.bus.emit("status")
  m.advance(0)
  t.eq(m.changes(), before, "by day")
end)

t.test("your own card has a way to your flair, once the game tells of it and there is a panel for it", function()
  local own = { id = "flair", title = "Your flair", icon = "heart", topics = {}, build = function() end,
    draw = function() end }
  local m = window()
  StickMUD.panels.register(own)
  open(m, "Rowena")
  t.eq({ said(m, "flair"), said(m, "more") }, { nil, "More" }, "on today's game")
  m = window()
  StickMUD.panels.defs.flair = nil
  open(m, "Rowena")
  m.receive("Char.Flair", fixtures["Char.Flair"])
  m.advance(0)
  t.eq(said(m, "flair"), nil, "a button without anything to open")
  StickMUD.panels.register(t.copy(own))
  StickMUD.bus.emit("flair")
  m.advance(0)
  t.eq({ said(m, "flair"), said(m, "more") }, { "Your flair", "More" })
  sound(m)
  local opened = {}
  StickMUD.panels.open = function(id) opened[#opened + 1] = id end
  sent(m)
  m.click(on("flair"))
  t.eq({ opened, sent(m), m.widget("sm_popup") }, { { "flair" }, {} })
  open(m, "Bob")
  t.eq(said(m, "flair"), nil, "on the card of somebody else")
end)

t.test("the card is gone with the GUI", function()
  local m = window()
  card(m)
  m.click(on("tell"))
  StickMUD.app.stop()
  t.ok(not m.widget("sm_popup"))
  t.eq(m.keyboard(), "main")
end)

t.test("a card that the game does not answer stops saying that it asks", function()
  local m = window()
  open(m, "Zed")
  t.eq(said(m, "who"), "Asking the game about Zed.")
  m.advance(9)
  t.eq(said(m, "who"), "Asking the game about Zed.")
  m.advance(3)
  t.eq(said(m, "who"), "The game has not answered about Zed.")
  local timers = m.timerCount()
  StickMUD.card.close()
  open(m, "Zed")
  t.eq(said(m, "who"), "Asking the game about Zed.", "opened again, it asks again")
  StickMUD.card.close()
  m.advance(0)
  t.eq(StickMUD.timers.listeners.card, nil)
  t.ok(m.timerCount() <= timers)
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
  t.eq(words(m, page .. "m1_health_value"), "300 / 400")
  local track, fill = m.widget(page .. "m1_health_track"), m.widget(page .. "m1_health_fill")
  t.ok(math.abs(fill.w - track.w * 0.75) <= 1, "fill " .. fill.w .. " of " .. track.w)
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
