local t = require("harness")
local fixtures = require("fixtures")

-- An id as the game makes them: forty hex digits.
local function id(number)
  return string.format("%040x", number)
end

-- Rowena as the game describes her. 205,000,000 of the 354,948,883 between her level and the next are still to go.
local function status(changes)
  return t.copy(t.copy(fixtures["Char.Status"], {
    name = "Rowena", fullname = "Rowena", race = "elf", gender = "female", level = 88, class = "mage",
    title = "the Weaver of Storms", align = "Good", xp = 6199852045, nl = 205000000, qp = 412, session_rooms = 124,
  }), changes)
end

local function vitals(changes)
  return t.copy(t.copy(fixtures["Char.Vitals"], { nl = 205000000 }), changes)
end

local function stats(m, now, max)
  m.receive("Char.Stats", { con = now[1], int = now[2], dex = now[3], str = now[4] })
  m.receive("Char.MaxStats", { maxcon = max[1], maxint = max[2], maxdex = max[3], maxstr = max[4] })
end

-- The GUI after a connection, with one of the three panels in front. In the full layout they have a slot of their own.
local function before(front, options)
  local m = t.mudlet(options or { width = 1440, height = 900 })
  m.start()
  m.enter("main", "gui layout full")
  m.connect()
  if not StickMUD.panels.isVisible(front) then
    StickMUD.panels.open(front)
  end
  m.advance(0)
  return m
end

local function window(front, changes, options)
  local m = before(front, options)
  m.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  m.receive("Char.Status", status(changes))
  m.receive("Char.Vitals", vitals(changes and changes.nl and { nl = changes.nl } or nil))
  stats(m, { 18, 21, 15, 12 }, { 20, 21, 15, 12 })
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

local function size(name, pixels)
  StickMUD.settings.set("textSize", { [name] = pixels })
end

-- What stands below another or beside it must not cover it.
local function apart(m, names)
  for i, one in ipairs(names) do
    for j = i + 1, #names do
      local a, b = m.widget(one), m.widget(names[j])
      t.ok(a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y, one .. " and " .. names[j])
    end
  end
end

local function sent(m)
  local made = {}
  while m.sent[1] do
    made[#made + 1] = table.remove(m.sent, 1)
  end
  return made
end

-- ---- Character --------------------------------------------------------------------------------------------------

local function on(part)
  return "sm_panel_character_page_" .. part
end

local function said(m, part)
  return words(m, on(part))
end

local slots = {
  amulet = "Amulet", armour = "Armor", belt = "Belt", boots = "Boots", bracers = "Bracers", cloak = "Cloak",
  girdle = "Girdle", gloves = "Gloves", helmet = "Helmet", leggings = "Leggings", mask = "Mask",
  necklace = "Necklace", ring = "Ring", ring2 = "Second ring", shield = "Shield", shoulders = "Shoulders",
}

t.test("a character has a portrait, a name, and one line of what they are", function()
  local m = window("character")
  t.has(m.widget(on("portrait")).style, "art/races/elf-female.png")
  t.eq(said(m, "name"), "Rowena")
  t.eq(said(m, "who"), "Level 88 elf mage")
  t.eq(said(m, "level_label"), "42% to level 89")
  local track, fill = m.widget(on("level_track")), m.widget(on("level_fill"))
  t.ok(math.abs(fill.w - track.w * 0.42) <= 1)
  t.eq(m.widget(on("level_value")).tooltip, "205,000,000 experience to go")
end)

-- What a status says with so much still to go to level 89.
local function togo(left)
  return status{ nl = left, xp = 6404852045 - left }
end

t.test("a new experience moves only the bar", function()
  local m = window("character")
  local before = m.widget(on("who")).text
  -- The game sends the status at the next heartbeat, and the vitals only when points or the enemy change too.
  m.receive("Char.Status", togo(100000000))
  m.advance(0)
  t.eq(said(m, "level_label"), "71% to level 89")
  t.eq(m.widget(on("who")).text, before)
  m.receive("Char.Status", togo(1))
  m.advance(0)
  t.eq(said(m, "level_label"), "99% to level 89")
  -- After a death there can be more to go than there is between the two levels.
  m.receive("Char.Status", togo(900000000))
  m.advance(0)
  t.eq(said(m, "level_label"), "0% to level 89")
end)

t.test("a new level is not measured with what the vitals said before it", function()
  local m = window("character", { level = 1, xp = 1201, nl = 1 })
  t.eq(said(m, "level_label"), "99% to level 2")
  m.receive("Char.Status", status{ level = 2, xp = 1202, nl = 1254 })
  m.advance(0)
  t.eq(said(m, "level_label"), "0% to level 3")
  t.eq(m.widget(on("level_value")).tooltip, "1,254 experience to go")
  m.receive("Char.Vitals", vitals{ nl = 1254 })
  m.advance(0)
  t.eq(said(m, "level_label"), "0% to level 3")
end)

t.test("a status that does not say what is left leaves it to the vitals", function()
  local m = before("character")
  local silent = status()
  silent.nl = nil
  m.receive("Char.Status", silent)
  m.receive("Char.Vitals", vitals())
  m.advance(0)
  t.eq(said(m, "level_label"), "205,000,000 experience to level 89")
end)

t.test("with nothing left to gain it speaks of experience only, as the game may ask for quest points too", function()
  local m = window("character", { level = 29, xp = 26000000, nl = 0 })
  t.eq(said(m, "level_label"), "Enough experience for level 30")
  local track, fill = m.widget(on("level_track")), m.widget(on("level_fill"))
  t.eq(fill.w, track.w)
end)

t.test("the bar is right for a first level, a high one and the highest", function()
  local m = window("character", { level = 1, xp = 0, nl = 1202 })
  t.eq(said(m, "level_label"), "0% to level 2")
  m = window("character", { level = 1, xp = 601, nl = 601 })
  t.eq(said(m, "level_label"), "50% to level 2")
  -- From the game's own table: 200 begins at 376,200,380,128 and 201 at 385,605,389,631.
  m = window("character", { level = 200, xp = 380902884879, nl = 4702504752 })
  t.eq(said(m, "level_label"), "49% to level 201")
  m = window("character", { level = 300, xp = 4444324582000, nl = 0 })
  t.eq(said(m, "level_label"), "Level 300, the highest")
  t.ok(not visible(m, on("level_track")))
end)

t.test("when the game's levels are not those we know, it says what is left and no share", function()
  local m = window("character", { level = 88, xp = 1000, nl = 5000 })
  t.eq(said(m, "level_label"), "5,000 experience to level 89")
  t.ok(not visible(m, on("level_track")))
end)

t.test("each stat has its greatest value, and a lowered one says so in a word", function()
  local m = window("character")
  t.eq({ said(m, "con_word"), said(m, "con_number"), said(m, "con_mark") }, { "Con", "18/20", "low" })
  t.eq(m.widget(on("con")).accessibleName, "Con 18/20, low")
  t.eq({ said(m, "int_number"), said(m, "int_mark") }, { "21/21" })
  t.eq(m.widget(on("int")).accessibleName, "Int 21/21")
  stats(m, { 20, 21, 15, 14 }, { 20, 21, 15, 12 })
  m.advance(0)
  t.eq({ said(m, "con_number"), said(m, "con_mark") }, { "20/20" })
  t.eq({ said(m, "str_number"), said(m, "str_mark") }, { "14/12", "raised" })
end)

t.test("the character's clan is found in every language of the computer", function()
  local m = window("character", { name = "Iris" })
  local lower = string.lower
  -- As in Turkish: i and I are two different letters.
  string.lower = function(text) return (lower((text:gsub("I", "\253")))) end
  local done, problem = pcall(function()
    m.receive("Game.Players.Info", t.copy(fixtures["Game.Players.Info"], { name = "iris",
      clan_name = "The Ember Court" }))
    m.advance(0)
    t.eq(said(m, "clan_value"), "The Ember Court")
  end)
  string.lower = lower
  t.ok(done, problem)
end)

t.test("title, alignment, clan, kingdom and quest points each have a row", function()
  local m = window("character")
  t.eq({ said(m, "title_word"), said(m, "title_value") }, { "Title", "the Weaver of Storms" })
  t.eq({ said(m, "align_word"), said(m, "align_value") }, { "Alignment", "Good" })
  t.eq({ said(m, "quests_word"), said(m, "quests_value") }, { "Quest points", "412" })
  t.ok(not visible(m, on("clan")) and not visible(m, on("kingdom")), "nothing is known of these yet")
  t.eq(m.gmcpSent[#m.gmcpSent], 'Game.Players.Info "rowena"')
  m.receive("Game.Players.Info", t.copy(fixtures["Game.Players.Info"], { name = "rowena", clan = "ember",
    clan_name = "The Ember Court", clan_leader = 1, kingdom = "Tristeza", noble_title = "Baroness" }))
  m.advance(0)
  t.eq(said(m, "clan_value"), "The Ember Court, leader")
  t.eq(said(m, "kingdom_value"), "Tristeza, Baroness")
end)

t.test("the character's own details are asked for again after a new connection", function()
  for _, wait in ipairs({ 5, 200 }) do
    local m = window("character")
    m.advance(wait)
    m.disconnect()
    m.connect()
    local before = #m.gmcpSent
    m.receive("Char.Name", fixtures["Char.Name"])
    m.receive("Char.Status", status())
    m.advance(1)
    local asked = 0
    for i = before + 1, #m.gmcpSent do
      asked = asked + (m.gmcpSent[i] == 'Game.Players.Info "rowena"' and 1 or 0)
    end
    t.eq(asked, 1, "after " .. wait .. " s")
  end
end)

t.test("the character's own details are asked for once, not with each new status", function()
  local m = window("character")
  local function asked()
    local count = 0
    for _, message in ipairs(m.gmcpSent) do
      count = count + (message == 'Game.Players.Info "rowena"' and 1 or 0)
    end
    return count
  end
  m.receive("Game.Players.Info", t.copy(fixtures["Game.Players.Info"], { name = "rowena" }))
  local before = asked()
  for i = 1, 60 do
    m.receive("Char.Status", status{ session_rooms = 124 + i })
    m.receive("Char.Vitals", vitals{ hp = i })
    m.advance(1)
  end
  t.eq(asked(), before)
end)

t.test("a click on the title, the quest points and the headings does what it says", function()
  local m = window("character")
  sent(m)
  m.click(on("quests"))
  m.click(on("equipment"))
  m.click(on("session"))
  t.eq(sent(m), { "\\quests", "\\equipment", "\\session status" })
  m.click(on("title"))
  t.eq(getCmdLine(), "title ")
  t.eq(sent(m), {})
end)

t.test("a title that the game does not let the player change is not a button", function()
  -- The command is for lords of the sixth rank: level 35.
  local m = window("character", { level = 34, xp = 0, nl = 1 })
  t.ok(m.widget(on("title")).accessibleRole ~= "button")
  t.eq(m.widget(on("title")).tooltip, nil)
  m = window("character", { level = 35, xp = 0, nl = 1 })
  t.eq(m.widget(on("title")).accessibleRole, "button")
end)

local function guild(m, changes)
  m.receive("Char.Guild.Info", t.copy(fixtures["Char.Guild.Info"], changes))
  m.advance(0)
end

t.test("the guild: its level with a bar, the rank, the post and each power in words", function()
  local m = window("character")
  t.ok(not visible(m, on("guild")), "a game that does not tell of it")
  guild(m)
  t.eq(said(m, "guild"), "Guild")
  t.eq({ said(m, "guild_level_label"), said(m, "guild_level_value") }, { "Guild level 22", "41.37%" })
  local track, fill = m.widget(on("guild_level_track")), m.widget(on("guild_level_fill"))
  t.ok(math.abs(fill.w - track.w * 0.4137) <= 1)
  t.eq(m.widget(on("guild_level_value")).tooltip, "41.37% to guild level 23")
  t.eq({ said(m, "rank_word"), said(m, "rank_value") }, { "Rank", "Shaper of Thought" })
  t.eq({ said(m, "post_word"), said(m, "post_value") }, { "Post", "Council member" })
  t.eq({ said(m, "power_bar_1_label"), said(m, "power_bar_1_value") }, { "Resonance", "clear" })
  track, fill = m.widget(on("power_bar_1_track")), m.widget(on("power_bar_1_fill"))
  t.ok(math.abs(fill.w - track.w * 0.623) <= 1, "six steps of ten, and 23% of the next")
  t.eq(m.widget(on("power_bar_1_value")).tooltip, "Resonance: clear, step 6 of 10, 23% to the next")
  apart(m, { on("con_number"), on("guild"), on("guild_level_label"), on("rank"), on("post"), on("power_bar_1_label"),
    on("title") })
  sent(m)
  m.click(on("guild"))
  t.eq(sent(m), { "\\score guild" })
end)

t.test("no post is no row, and a power without a scale is a row without a bar", function()
  local m = window("character")
  guild(m, { guild = "thief", rank = "Cutpurse", post = "", powers = {
    { id = "taxes", name = "Taxes", value = "120 gold" },
    { id = "faith", name = "Faith", value = "moderate", step = 5, steps = 10, note = "Caine" } } })
  t.eq(said(m, "rank_value"), "Cutpurse")
  t.ok(not visible(m, on("post")))
  t.eq({ said(m, "power_1_word"), said(m, "power_1_value") }, { "Taxes", "120 gold" })
  t.ok(not visible(m, on("power_bar_1")))
  t.eq({ said(m, "power_bar_2_label"), said(m, "power_bar_2_value") }, { "Faith (Caine)", "moderate" })
  t.eq(m.widget(on("power_bar_2_value")).tooltip, "Faith (Caine): moderate, step 5 of 10")
  guild(m, { guild = "fighter", rank = "Swordsman", post = "", powers = {} })
  t.eq(said(m, "rank_value"), "Swordsman")
  for _, part in ipairs({ "power_1", "power_1_word", "power_bar_1", "power_bar_2" }) do
    t.ok(not visible(m, on(part)), part)
  end
end)

t.test("who leaves the guild has no section, and another character has none of the last one's", function()
  local m = window("character")
  guild(m)
  guild(m, { guild = "", level = 0, percent = 0, rank = "", post = "", powers = {} })
  for _, part in ipairs({ "guild", "guild_level", "rank", "post", "power_bar_1" }) do
    t.ok(not visible(m, on(part)), part)
  end
  guild(m)
  t.ok(visible(m, on("guild")))
  m.receive("Char.Status", status{ name = "Tam", fullname = "Tam", class = "Adventurer" })
  m.advance(0)
  t.ok(not visible(m, on("guild")))
end)

t.test("a guild the package has never heard of, with long and strange words, stays in the panel", function()
  for _, pixels in ipairs({ 14, 20 }) do
    local m = window("character", nil, { width = 1100, height = 900 })
    size("character", pixels)
    guild(m, { guild = "ranger", rank = "Keeper of the <b>Seven</b> Forgotten Paths & Fords of the North", powers = {
      { id = "w", name = "The favor of every wolf in the wood", value = "<i>many</i>" },
      { id = "x", name = "The favor of every bear in the wood", value = "extremely weak", step = 12, steps = 10 },
      { id = "y", name = "Broken" }, "nothing", { id = "z", name = "<b>Owls", value = "9", steps = 0, step = 0 } } })
    t.eq(said(m, "rank_value"), "Keeper of the <b>Seven</b> Forgotten Paths & Fords of the North")
    t.eq(said(m, "power_1_value"), "<i>many</i>")
    t.eq(said(m, "power_bar_2_value"), "extremely weak")
    t.eq({ said(m, "power_3_word"), said(m, "power_3_value") }, { "<b>Owls", "9" })
    local box = m.widget("sm_panel_character_page")
    for _, widget in ipairs(m.widgets()) do
      if widget.visible and widget.name:find("^" .. on("")) then
        t.ok(widget.x >= box.x and widget.x + widget.w <= box.x + box.w - 12, widget.name .. " fits beside the scroll bar")
      end
    end
    apart(m, { on("rank"), on("power_1"), on("power_bar_2_label"), on("power_3"), on("title") })
  end
end)

t.test("conditions are an icon and a word each, and there is no heading without one", function()
  local m = window("character")
  t.ok(not visible(m, on("conditions")))
  m.receive("Char.Status", status{ poisoned = "Yes", hunger = "Yes" })
  m.advance(0)
  t.eq(said(m, "conditions"), "Conditions")
  t.eq({ said(m, "condition_poisoned"), said(m, "condition_hunger") }, { "Poisoned", "Hungry" })
  t.ok(visible(m, on("condition_poisoned_icon")))
  sent(m)
  m.click(on("condition_hunger"))
  t.eq(sent(m), { "\\conditions" })
  m.receive("Char.Status", status{ hunger = "Yes" })
  m.advance(0)
  t.ok(not visible(m, on("condition_poisoned")) and visible(m, on("condition_hunger")))
end)

t.test("equipment: what is worn, what is not, and what is damaged, which has a mark of its own", function()
  local m = window("character", { boots = "Damaged", helmet = "Yes" })
  t.eq(m.widget(on("slot_boots")).tooltip, "Boots: damaged")
  t.eq(m.widget(on("slot_helmet")).tooltip, "Helmet: worn")
  t.eq(m.widget(on("slot_belt")).tooltip, "Belt: none")
  t.ok(visible(m, on("slot_boots_damaged")))
  t.has(m.widget(on("slot_boots_damaged")).style, "/bad-")
  t.ok(not visible(m, on("slot_helmet_damaged")) and not visible(m, on("slot_belt_damaged")))
  t.ok(m.widget(on("slot_helmet")).style ~= m.widget(on("slot_belt")).style)
  sent(m)
  m.click(on("slot_boots"))
  t.eq(sent(m), { "\\equipment" })
  m.receive("Char.Status", status{ boots = "Yes", helmet = "Yes" })
  m.advance(0)
  t.eq(m.widget(on("slot_boots")).tooltip, "Boots: worn")
  t.ok(not visible(m, on("slot_boots_damaged")))
end)

t.test("all sixteen damaged at once: each with its name and its mark, none over another", function()
  local all, names = {}, {}
  for slot in pairs(slots) do
    all[slot] = "Damaged"
    names[#names + 1] = on("slot_" .. slot)
  end
  local m = window("character", all)
  for slot, word in pairs(slots) do
    t.eq(m.widget(on("slot_" .. slot)).tooltip, word .. ": damaged")
    t.eq(m.widget(on("slot_" .. slot)).accessibleName, word .. ": damaged")
    t.ok(visible(m, on("slot_" .. slot .. "_damaged")), slot)
  end
  t.eq(#names, 16)
  apart(m, names)
end)

local incentive = {
  incentive_eligible = "Yes", incentive_active = "Yes", incentive_time_remaining = 7500, incentive_base_progress = 100,
  incentive_base_complete = "Yes", incentive_m1_progress = 40, incentive_next_milestone = 1,
}

t.test("the daily incentive: the reward, three milestones and the time left", function()
  local m = window("character")
  t.ok(not visible(m, on("incentive")) and not visible(m, on("m1")), "only for lords")
  m.receive("Char.Status", status(incentive))
  m.advance(0)
  t.eq(said(m, "incentive"), "Daily incentive")
  t.eq({ said(m, "base_label"), said(m, "base_value") }, { "Reward", "done" })
  t.eq({ said(m, "m1_label"), said(m, "m1_value") }, { "Milestone 1", "40%" })
  t.eq({ said(m, "m2_label"), said(m, "m2_value") }, { "Milestone 2", "0%" })
  t.eq({ said(m, "m3_label"), said(m, "m3_value") }, { "Milestone 3", "0%" })
  t.eq({ said(m, "left_word"), said(m, "left_value") }, { "Time left", "2h 05m" })
  m.advance(60)
  t.eq(said(m, "left_value"), "2h 04m")
end)

t.test("an incentive that has not begun, or whose time is up, shows no time", function()
  local m = window("character", t.copy(incentive, { incentive_active = "No", incentive_time_remaining = 0,
    incentive_base_progress = 0, incentive_base_complete = "No", incentive_m1_progress = 0 }))
  t.eq(said(m, "left_word"), "Not begun yet")
  t.eq(said(m, "left_value"), "")
  t.ok(not visible(m, on("base")))
  m.receive("Char.Status", status(t.copy(incentive, { incentive_time_remaining = 2 })))
  m.advance(0)
  t.eq(said(m, "left_value"), "2s")
  m.advance(3)
  t.ok(not visible(m, on("left")))
  t.eq(said(m, "m1_value"), "40%")
end)

t.test("the session: rooms walked and the time since the sign-in, which a new status does not begin again", function()
  local m = window("character")
  t.eq({ said(m, "rooms_word"), said(m, "rooms_value") }, { "Rooms walked", "124" })
  t.eq({ said(m, "since_word"), said(m, "since_value") }, { "Signed in", "0s" })
  m.advance(3660)
  m.receive("Char.Status", status{ session_rooms = 125 })
  m.advance(0)
  t.eq(said(m, "rooms_value"), "125")
  t.eq(said(m, "since_value"), "1h 01m")
end)

t.test("signed in, but nothing received yet: no numbers, no names, no claims", function()
  local m = before("character")
  t.eq(said(m, "empty"), "Who you are shows here.")
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.name:find("^" .. on("")) and widget.name ~= on("empty")
      and widget.name ~= on("top") then
      t.eq(widget.name, "nothing else")
    end
  end
  m.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  m.advance(0)
  t.eq(said(m, "name"), "Rowena")
  t.ok(not visible(m, on("empty")))
  for _, part in ipairs({ "portrait", "who", "level", "con", "title", "quests", "equipment", "session", "rooms" }) do
    t.ok(not visible(m, on(part)), part)
  end
end)

t.test("no guild, an unknown race, and a gender the game has no word for", function()
  local m = window("character", { class = "Adventurer", race = "dragonborn", level = 3, xp = 0, nl = 1 })
  t.eq(said(m, "who"), "Level 3 dragonborn adventurer")
  t.has(m.widget(on("portrait")).style, "icons/person-")
end)

t.test("a long title and a long guild line are wrapped, and nothing lies over anything", function()
  local title = "the Unreasonably Long Winded Keeper of the Seven Forgotten Libraries of the North & <b>South</b>"
  for _, pixels in ipairs({ 14, 20 }) do
    for _, width in ipairs({ 1440, 1100 }) do
      local m = before("character", { width = width, height = 900 })
      size("character", pixels)
      m.receive("Char.Status", status(t.copy(incentive, { title = title, race = "deep gnome", class = "necromancer",
        poisoned = "Yes", hallucinating = "Yes", confused = "Yes" })))
      stats(m, { 18, 21, 15, 112 }, { 20, 21, 15, 112 })
      m.advance(0)
      t.eq(said(m, "title_value"), title)
      t.eq(said(m, "who"), "Level 88 deep gnome necromancer")
      apart(m, { on("portrait"), on("name"), on("who"), on("level_label"), on("con_number"), on("int_number"),
        on("dex_number"), on("str_number"), on("title"), on("align"), on("quests"), on("condition_poisoned"),
        on("condition_hallucinating"), on("condition_confused"), on("equipment"), on("slot_boots"), on("m1_label"),
        on("m3_label"), on("rooms") })
      local box = m.widget("sm_panel_character_page")
      for _, widget in ipairs(m.widgets()) do
        if widget.visible and widget.name:find("^" .. on("")) then
          t.ok(widget.x >= box.x and widget.x + widget.w <= box.x + box.w - 12, widget.name .. " fits beside the scroll bar")
        end
      end
    end
  end
end)

t.test("between a name and its value there is a clear gap, at each text size", function()
  for size_ = 10, 24 do
    local m = window("character", incentive)
    -- Here every letter is as wide as the next. In our font these are wider.
    local hint = getLabelSizeHint
    getLabelSizeHint = function(name)
      local wide, high = hint(name)
      return wide + 4 * select(2, m.widget(name).text:gsub("[mwRST]", "")), high
    end
    m.receive("Game.Players.Info", { name = "rowena", clan_name = "The Ember Court", kingdom = "Tristeza" })
    size("character", size_)
    m.advance(0)
    for _, id in ipairs({ "title", "align", "clan", "kingdom", "quests", "left", "rooms", "since" }) do
      local word, value = m.widget(on(id .. "_word")), m.widget(on(id .. "_value"))
      t.ok(word and word.visible, id)
      local gap = value.x - word.x - StickMUD.parts.width(word.text:match("<div[^>]*>(.*)</div>"), size_)
      t.ok(gap >= 12, string.format("%s, text of %d: %d", id, size_, gap))
    end
  end
end)

t.test("the page scrolls down when it has to, and never sideways", function()
  for _, height in ipairs({ 2600, 900, 600 }) do
    for pixels = 14, 20 do
      local m = window("character", t.copy(incentive, { poisoned = "Yes" }), { width = 1440, height = height })
      size("character", pixels)
      m.advance(0)
      local down, sideways = m.scrolls("sm_panel_character_page")
      t.eq(down, height < 2600, height)
      t.ok(not sideways, string.format("%d high, text of %d", height, pixels))
    end
  end
end)

t.test("a new text size reaches every part of a panel that is already drawn", function()
  local m = window("character", t.copy(incentive, { poisoned = "Yes" }))
  size("character", 20)
  m.advance(0)
  for _, part in ipairs({ "who", "level_label", "title_value", "condition_poisoned", "m1_value", "since_value" }) do
    t.has(m.widget(on(part)).text, "font-size: 20px", part)
  end
  t.eq(said(m, "name"), "Rowena")
end)

t.test("wide stats stand two by two, narrow ones in one line", function()
  local m = window("character")
  t.eq(m.widget(on("str_number")).y, m.widget(on("int_number")).y)
  stats(m, { 118, 121, 115, 112 }, { 120, 121, 115, 112 })
  size("character", 20)
  m.advance(0)
  t.eq(m.widget(on("str_number")).y, m.widget(on("dex_number")).y)
  t.ok(m.widget(on("str_number")).y < m.widget(on("int_number")).y)
  for _, stat in ipairs({ "str", "dex", "con", "int" }) do
    local number = m.widget(on(stat .. "_number"))
    t.ok(StickMUD.parts.width(number.text:match("<b>.*</b>"), 24, "mono") <= number.w, stat)
  end
end)

t.test("by day and by night the panel keeps its shape, and takes the other colors", function()
  local m = window("character", { boots = "Damaged" })
  local function shape()
    local made, styles = {}, {}
    for _, widget in ipairs(m.widgets()) do
      if widget.visible and widget.name:find("^" .. on("")) then
        made[widget.name], styles[widget.name] = { widget.x, widget.y, widget.w, widget.h }, widget.style
      end
    end
    return made, styles
  end
  local at, night = shape()
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  local still, day = shape()
  t.eq(still, at)
  t.ok(night[on("name")] ~= day[on("name")])
  t.ok(night[on("slot_boots_damaged")] ~= day[on("slot_boots_damaged")])
end)

t.test("a second passing changes nothing on screen but the times", function()
  local m = window("character", incentive)
  m.advance(3700)
  local before = m.changes()
  m.advance(1)
  t.eq(m.changes(), before)
end)

-- ---- Rows of a list ---------------------------------------------------------------------------------------------

local function rows(m, panel)
  local list, made = "sm_panel_" .. panel .. "_list_", {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.name:find("^" .. list .. "row%d+$") then
      made[#made + 1] = { name = widget.name, y = widget.y, h = widget.h, text = words(m, widget.name .. "_text"),
        right = words(m, widget.name .. "_right") }
    end
  end
  table.sort(made, function(a, b) return a.y < b.y end)
  return made
end

-- "Deaf Rest cures it. | 58s"
local function shown(m, panel)
  local made = {}
  for i, row in ipairs(rows(m, panel)) do
    made[i] = row.text .. (row.right and " | " .. row.right or "")
  end
  return made
end

local function find(m, panel, text)
  for _, row in ipairs(rows(m, panel)) do
    if row.text == text then
      return row
    end
  end
  error("no row says " .. text .. ", only: " .. table.concat(shown(m, panel), ", "), 2)
end

local function has(m, panel, text)
  for _, row in ipairs(rows(m, panel)) do
    if row.text == text then
      return true
    end
  end
  return false
end

local function empty(m, panel)
  return words(m, "sm_panel_" .. panel .. "_list_empty")
end

-- ---- Effects ----------------------------------------------------------------------------------------------------

local function ability(m, name, number, expires)
  m.receive("Char.Abilities.Add", { name = name, monitor = { id = id(number), expires = expires, warn = 0 } })
end

local function gone(m, name, number)
  m.receive("Char.Abilities.Remove", { name = name, monitor = { id = id(number) } })
end

local function cooldown(m, name, number, seconds)
  m.receive("Char.Cooldowns.Add", { name = name,
    cooldown = { id = id(number), duration = seconds, remaining = seconds } })
end

t.test("each kind of effect has a section, and one that is empty is left out", function()
  local m = window("effects", { class = "psionicist" })
  t.eq(shown(m, "effects"), {})
  t.eq(empty(m, "effects"), "What affects you shows here.")
  m.receive("Char.Defenses.List", {})
  m.advance(0)
  t.eq(empty(m, "effects"), "No effects right now.")
  m.receive("Char.Afflictions.List", fixtures["Char.Afflictions.List"])
  m.advance(0)
  t.eq(shown(m, "effects"), { "Afflictions", "Deaf A priest's elixir of hearing cures it. | 58s",
    "Kistrike No known cure | 1m 35s" })
  t.eq(empty(m, "effects"), nil)
  ability(m, "ironmind", 7, 120)
  m.receive("Char.Buffs.Add", fixtures["Char.Buffs.Add"])
  m.receive("Char.Defenses.Add", { id = id(8), name = "phalanx", desc = "Phalanx" })
  cooldown(m, "crystalshaping", 9, 4)
  m.receive("Char.Resistances.List", fixtures["Char.Resistances.List"])
  m.advance(0)
  t.eq(shown(m, "effects"), { "Afflictions", "Deaf A priest's elixir of hearing cures it. | 58s",
    "Kistrike No known cure | 1m 35s", "Abilities", "Ironmind | 2m 00s", "Buffs", "Hasted | 20s", "Defenses",
    "Phalanx", "Cooldowns", "Crystalshaping | 4s", "Resistances", "Fire | very competent",
    "Physical | above average" })
  t.eq(m.widget(find(m, "effects", "Hasted").name).tooltip, "You act twice each round.")
end)

t.test("a long cure is wrapped in full, and pushes the next row down", function()
  local m = window("effects")
  local cure = "Drink the water of the spring below the old monastery on Mount Skye at dawn, or ask a healer of the "
    .. "tenth circle to lift it."
  m.receive("Char.Afflictions.List", { { id = id(1), name = "curse", cure = cure, desc = "Cursed.", time = 58 },
    { id = id(2), name = "deaf", time = 58 } })
  m.advance(0)
  local list = rows(m, "effects")
  t.eq(list[2].text, "Curse " .. cure)
  t.ok(list[2].h > 60)
  t.ok(list[3].y >= list[2].y + list[2].h)
end)

t.test("an ability that ran out waits with a word, and a click uses it again", function()
  local m = window("effects", { class = "psionicist" })
  ability(m, "ironmind", 7, 120)
  m.advance(0)
  local row = find(m, "effects", "Ironmind")
  t.ok(m.widget(row.name).accessibleRole ~= "button", "a running one is not a button")
  gone(m, "ironmind", 7)
  m.advance(0)
  t.eq(shown(m, "effects"), { "Abilities", "Ironmind | ready" })
  row = find(m, "effects", "Ironmind")
  t.eq(m.widget(row.name).tooltip, "Use Ironmind")
  sent(m)
  m.click(row.name)
  t.eq(sent(m), { "\\ironmind" })
end)

t.test("a click between two drawings sends nothing for an ability that runs or cools down by then", function()
  local m = window("effects", { class = "psionicist" })
  ability(m, "ironmind", 7, 120)
  gone(m, "ironmind", 7)
  m.advance(0)
  local row = find(m, "effects", "Ironmind")
  sent(m)
  ability(m, "ironmind", 11, 120)
  m.click(row.name)
  t.eq(sent(m), {})
  gone(m, "ironmind", 11)
  cooldown(m, "ironmind", 12, 30)
  m.click(row.name)
  t.eq(sent(m), {})
  m.advance(0)
  t.eq(shown(m, "effects"), { "Cooldowns", "Ironmind | 30s" })
end)

t.test("an ability ends while its row is under a click", function()
  local m = window("effects", { class = "psionicist" })
  ability(m, "ironmind", 7, 120)
  m.advance(0)
  local row = find(m, "effects", "Ironmind")
  gone(m, "ironmind", 7)
  t.ok(m.widget(row.name).accessibleRole ~= "button")
  m.advance(0)
  t.eq(shown(m, "effects"), { "Abilities", "Ironmind | ready" })
end)

t.test("an ability is offered as the game takes it: with another verb, or with room for a target", function()
  local m = window("effects", { class = "mage" })
  for i, name in ipairs({ "light", "wall", "haste", "shield" }) do
    ability(m, name, i, 60)
    gone(m, name, i)
  end
  m.advance(0)
  -- Haste is not a mage's, and a shield is what a healer casts on others.
  t.eq(shown(m, "effects"), { "Abilities", "Light | ready", "Wall | ready" })
  sent(m)
  m.click(find(m, "effects", "Light").name)
  t.eq(sent(m), { "\\cast light" })
  m.click(find(m, "effects", "Wall").name)
  t.eq(sent(m), {})
  t.eq(getCmdLine(), "wall ")
  t.eq(m.widget(find(m, "effects", "Wall").name).tooltip, "Write “wall” for you to finish")
end)

-- What is offered to a member after these effects have come and gone, and what clicks on it send and write.
local function clicks(class, names)
  local m = window("effects", { class = class })
  for i, name in ipairs(names) do
    ability(m, name, i, 60)
    gone(m, name, i)
  end
  m.advance(0)
  sent(m)
  local made = {}
  for _, row in ipairs(rows(m, "effects")) do
    if row.right == "ready" then
      clearCmdLine()
      m.click(row.name)
      made[#made + 1] = { row.text, table.concat(sent(m), ", "), getCmdLine() }
    end
  end
  return made
end

t.test("no click attacks a room, uses up a corpse, or plays for everybody who is there", function()
  -- Without a target a fan of knives goes at everyone, other players too.
  t.eq(clicks("thief", { "fan of knives", "demon_flame" }), { { "Demon flame", "\\dflame", "" } })
  -- Bare, these take the first corpse in the room, whosever it is.
  t.eq(clicks("necromancer", { "absorblife", "animatedead", "deathshroud" }),
    { { "Absorblife", "", "absorblife " }, { "Animatedead", "", "animatedead " },
      { "Deathshroud", "\\deathshroud", "" } })
  -- Bare, these help every player who listens, and helping one who may be attacked opens the bard to attacks.
  t.eq(clicks("bard", { "inspiration", "fortification", "relaxation", "darkness" }),
    { { "Inspiration", "", "inspiration " }, { "Fortification", "", "fortification " },
      { "Relaxation", "", "relaxation " }, { "Darkness", "\\darkness", "" } })
end)

t.test("an ability without any training yet that ran without a cooldown is taken for somebody else's", function()
  local m = window("effects", { class = "psionicist" })
  for i, name in ipairs({ "ironmind", "mindsight", "precognition", "biofeedback" }) do
    ability(m, name, i, 60)
    gone(m, name, i)
  end
  local function trained(path, rank, active)
    return { skill = path, name = "Any", rank = rank, percent = "0.00%", active = active or "Yes" }
  end
  m.advance(0)
  t.eq(#rows(m, "effects"), 5)
  m.receive("Char.Training.List", {
    trained("psionic.psychometabolism.ironmind", "Nearly non-existent"),
    trained("psionic.clairsentience.mindsight", "Non-existent"),
    trained("psionic.clairsentience.precognition", "Non-existent (+2)"),
    -- What another guild taught says nothing of this one's.
    trained("arcane.divination.biofeedback", "Non-existent", "No"),
  })
  m.advance(0)
  t.eq(shown(m, "effects"), { "Abilities", "Ironmind | ready", "Biofeedback | ready" })
end)

t.test("a cooldown shows that the player used the ability, also before the first training point", function()
  local m = window("effects", { class = "psionicist" })
  for i, name in ipairs({ "mindsight", "precognition" }) do
    ability(m, name, i, 60)
    gone(m, name, i)
  end
  cooldown(m, "mindsight", 9, 4)
  local list = {}
  for i, name in ipairs({ "mindsight", "precognition" }) do
    list[i] = { skill = "psionic.clairsentience." .. name, name = "Any", rank = "Non-existent", percent = "0.00%",
      active = "Yes" }
  end
  m.receive("Char.Training.List", list)
  m.advance(4)
  t.eq(shown(m, "effects"), { "Abilities", "Mindsight | ready" })
end)

t.test("without a guild no ability is offered", function()
  local m = window("effects", { class = "Adventurer" })
  ability(m, "shield", 1, 60)
  m.advance(0)
  t.eq(shown(m, "effects"), { "Abilities", "Shield | 1m 00s" })
  gone(m, "shield", 1)
  m.advance(0)
  t.eq(shown(m, "effects"), {})
  t.eq(empty(m, "effects"), "No effects right now.")
end)

t.test("a running ability without an end says so in a word, and one that ends soon in two", function()
  local m = window("effects", { class = "psionicist" })
  ability(m, "stillpoint", 1, -1)
  ability(m, "ironmind", 2, 9)
  m.receive("Char.Abilities.Update", { name = "ironmind", monitor = { warn = 1, id = id(2) } })
  m.advance(0)
  t.eq(shown(m, "effects"), { "Abilities", "Stillpoint | active", "Ironmind (ends soon) | 9s" })
end)

t.test("the name of an affliction's row says what cures it, and leaves the time to its own label", function()
  local m = window("effects", { class = "psionicist" })
  m.receive("Char.Afflictions.List", { { id = id(1), name = "deaf", cure = "Rest cures it.", time = 58 },
    { id = id(2), name = "kistrike", time = 95 } })
  ability(m, "ironmind", 3, 9)
  m.receive("Char.Abilities.Update", { name = "ironmind", monitor = { warn = 1, id = id(3) } })
  m.advance(0)
  local deaf = find(m, "effects", "Deaf Rest cures it.").name
  t.eq(m.widget(deaf).accessibleName, "Deaf, Rest cures it.")
  t.eq(m.widget(find(m, "effects", "Kistrike No known cure").name).accessibleName, "Kistrike, No known cure")
  t.eq(m.widget(find(m, "effects", "Ironmind (ends soon)").name).accessibleName, "Ironmind, ends soon")
  m.advance(3)
  t.eq({ m.widget(deaf).accessibleName, words(m, deaf .. "_right"), m.widget(deaf .. "_right").accessibleName },
    { "Deaf, Rest cures it.", "55s" })
end)

t.test("a time that is over is not shown, and never counts below zero", function()
  local m = window("effects", { class = "psionicist" })
  ability(m, "ironmind", 2, 3)
  m.receive("Char.Buffs.Add", t.copy(fixtures["Char.Buffs.Add"], { time = 2 }))
  m.advance(2)
  t.eq(shown(m, "effects"), { "Abilities", "Ironmind | 1s", "Buffs", "Hasted" })
  m.advance(5)
  t.eq(shown(m, "effects"), { "Abilities", "Ironmind | active", "Buffs", "Hasted" })
end)

t.test("the same effect added twice is one row", function()
  local m = window("effects")
  m.receive("Char.Buffs.Add", fixtures["Char.Buffs.Add"])
  m.receive("Char.Buffs.Add", t.copy(fixtures["Char.Buffs.Add"], { time = 40 }))
  m.advance(0)
  t.eq(shown(m, "effects"), { "Buffs", "Hasted | 40s" })
end)

t.test("two effects that end in one second go in one drawing", function()
  local m = window("effects")
  cooldown(m, "wall", 1, 5)
  cooldown(m, "aura", 2, 5)
  cooldown(m, "shadow", 3, 50)
  m.advance(0)
  local panel, draws = StickMUD.panels.defs.effects, 0
  local draw = panel.draw
  panel.draw = function(...)
    draws = draws + 1
    return draw(...)
  end
  m.advance(4)
  t.eq(draws, 0, "counting down draws nothing anew")
  t.eq(shown(m, "effects"), { "Cooldowns", "Wall | 1s", "Aura | 1s", "Shadow | 46s" })
  m.advance(1)
  t.eq(draws, 1)
  t.eq(shown(m, "effects"), { "Abilities", "Wall | ready", "Aura | ready", "Cooldowns", "Shadow | 45s" })
  panel.draw = draw
end)

t.test("a second passing writes the times and nothing else, and nothing at all when another panel is in front", function()
  local m = window("effects")
  for i = 1, 40 do
    m.receive("Char.Buffs.Add", { id = id(i), name = "buff " .. i, desc = "Buff.", time = 1000 + i })
  end
  m.advance(1)
  local function inOneSecond()
    local before = m.changes()
    m.advance(1)
    return m.changes() - before
  end
  local both = inOneSecond()
  StickMUD.panels.open("skills")
  m.advance(2)
  -- The strip below the game counts down three of them.
  local strip = inOneSecond()
  t.ok(strip <= 6)
  t.eq(both - strip, 40)
end)

t.test("a time that gets shorter gives its room to the name", function()
  local m = window("effects")
  m.receive("Char.Buffs.Add", t.copy(fixtures["Char.Buffs.Add"], { time = 61 }))
  m.advance(0)
  local row = find(m, "effects", "Hasted")
  local before = m.widget(row.name .. "_right").w
  m.advance(3)
  t.eq(shown(m, "effects"), { "Buffs", "Hasted | 58s" })
  local right = m.widget(row.name .. "_right")
  t.ok(right.w < before)
  t.ok(m.widget(row.name .. "_text").x + m.widget(row.name .. "_text").w <= right.x)
end)

t.test("a name out of the game cannot become markup, or a command", function()
  local m = window("effects", { class = "psionicist" })
  ability(m, "<b>x</b>; quit", 1, 60)
  m.advance(0)
  t.eq(shown(m, "effects"), { "Abilities", "<b>x</b>; quit | 1m 00s" })
  gone(m, "<b>x</b>; quit", 1)
  m.advance(0)
  t.eq(shown(m, "effects"), {})
end)

t.test("the abilities seen are forgotten with the connection", function()
  local m = window("effects", { class = "psionicist" })
  ability(m, "ironmind", 1, 60)
  gone(m, "ironmind", 1)
  m.advance(0)
  t.eq(shown(m, "effects"), { "Abilities", "Ironmind | ready" })
  m.disconnect()
  m.advance(0)
  t.eq(shown(m, "effects"), {})
  t.eq(empty(m, "effects"), "What affects you shows here.")
end)

t.test("the times go on where a panel is put, and stop where it is not seen", function()
  local m = window("effects")
  local function counts()
    return StickMUD.timers.listeners["panel.effects"] ~= nil
  end
  local function left()
    return shown(m, "effects")[2]
  end
  m.receive("Char.Buffs.Add", t.copy(fixtures["Char.Buffs.Add"], { time = 50 }))
  m.advance(0)
  t.eq({ counts(), left() }, { true, "Hasted | 50s" })
  StickMUD.panels.move("effects", "sideTop")
  m.advance(1)
  t.eq({ counts(), left() }, { true, "Hasted | 49s" })
  m.enter("main", "gui layout quiet")
  m.advance(1)
  t.eq(counts(), false, "it has no place")
  m.click("sm_rail_effects")
  m.advance(0)
  t.eq({ counts(), left() }, { true, "Hasted | 48s" })
  m.advance(1)
  t.eq(left(), "Hasted | 47s", "in the drawer")
  m.click("sm_drawer_close")
  m.advance(0)
  t.eq(counts(), false, "the drawer is closed")
  m.enter("main", "gui layout full")
  m.advance(1)
  t.eq({ counts(), left() }, { true, "Hasted | 46s" })
  StickMUD.app.stop()
  t.eq({ counts(), m.timerCount() }, { false, 0 })
end)

-- ---- Skills -----------------------------------------------------------------------------------------------------

local function skill(path, rank, percent, active)
  local name = path:match("[^.]+$"):gsub("^%l", string.upper)
  return { skill = path, name = name, rank = rank, percent = percent .. "%", active = active or "Yes" }
end

local training = {
  skill("combat", "Fair", "20.00"), skill("combat.weapon", "Poor", "11.50"),
  skill("combat.weapon.1h pointed", "Great (+2)", "47.73"), skill("combat.weapon.unarmed", "Awful", "3.10", "No"),
  skill("psionic.clairsentience.mindsight", "Decent", "9.00"),
}

t.test("skills are a tree, closed at first, and a branch shows the best rank in it", function()
  local m = window("skills", { class = "psionicist" })
  t.eq(empty(m, "skills"), "What you learn shows here.")
  m.receive("Char.Training.List", training)
  m.advance(0)
  t.eq(shown(m, "skills"), { "Training", "Combat Best: Great (+2)", "Psionic Best: Decent" })
  t.eq(m.widget(find(m, "skills", "Combat Best: Great (+2)").name).accessibleName, "Combat, best: Great (+2), closed")
  m.click(find(m, "skills", "Combat Best: Great (+2)").name)
  m.advance(0)
  t.eq(shown(m, "skills"), { "Training", "Combat Best: Great (+2)", "Overall Fair, 20.00%",
    "Weapon Best: Great (+2)", "Psionic Best: Decent" })
  m.click(find(m, "skills", "Weapon Best: Great (+2)").name)
  m.advance(0)
  t.eq(shown(m, "skills"), { "Training", "Combat Best: Great (+2)", "Overall Fair, 20.00%",
    "Weapon Best: Great (+2)", "Overall Poor, 11.50%", "1h pointed Great (+2), 47.73%",
    "Unarmed Awful, 3.10%, not active", "Psionic Best: Decent" })
  m.click(find(m, "skills", "Combat Best: Great (+2)").name)
  m.advance(0)
  t.eq(shown(m, "skills"), { "Training", "Combat Best: Great (+2)", "Psionic Best: Decent" })
end)

t.test("an opened branch stays open while signed in, also when a skill is gained in it or the panel was away", function()
  local m = window("skills", { class = "psionicist" })
  m.receive("Char.Training.List", training)
  m.advance(0)
  m.click(find(m, "skills", "Psionic Best: Decent").name)
  m.advance(0)
  t.ok(has(m, "skills", "Clairsentience Best: Decent"))
  StickMUD.panels.open("effects")
  m.advance(0)
  StickMUD.panels.open("skills")
  local more = { unpack(training) }
  more[#more + 1] = skill("psionic.clairsentience.scan", "Bad", "1.00")
  m.receive("Char.Training.List", more)
  m.advance(0)
  m.click(find(m, "skills", "Clairsentience Best: Decent").name)
  m.advance(0)
  t.ok(has(m, "skills", "Scan Bad, 1.00%"))
  m.disconnect()
  m.connect()
  m.receive("Char.Training.List", training)
  m.advance(0)
  t.eq(shown(m, "skills"), { "Training", "Combat Best: Great (+2)", "Psionic Best: Decent" })
end)

t.test("this session's gains are on top, and none is said only after the game has told", function()
  local m = window("skills", { class = "psionicist" })
  m.receive("Char.Training.List", training)
  m.advance(0)
  t.ok(not has(m, "skills", "This session"))
  m.receive("Char.Session.Training", {})
  m.advance(0)
  t.eq({ unpack(shown(m, "skills"), 1, 3) }, { "This session", "No gains yet this session.", "Training" })
  m.receive("Char.Session.Training", fixtures["Char.Session.Training"])
  m.advance(0)
  t.eq({ unpack(shown(m, "skills"), 1, 4) }, { "This session", "Ironmind | +0.37%", "Psionic | +0.33%", "Training" })
end)

t.test("a guild without abilities and a player without a guild have only what the game told", function()
  local m = window("skills", { class = "Adventurer" })
  m.receive("Char.Session.Training", {})
  m.receive("Char.Training.List", {})
  m.receive("Char.Guild.Help.List", {})
  m.advance(0)
  t.eq(shown(m, "skills"), { "This session", "No gains yet this session." })
end)

local pages = { general = { "ability_levels", "bard_ranks", "piano" }, commands = { "bard", "campsite" } }

local function guild(changes)
  local m = window("skills", { class = "bard" })
  m.receive("Char.Guild.Help.List", changes or pages)
  m.advance(0)
  return m
end

local function requests(m)
  local made = {}
  for _, message in ipairs(m.gmcpSent) do
    made[#made + 1] = message:match("^Char%.Guild%.Help%.Info (.*)$")
  end
  return made
end

local function open(m, category, page)
  m.click(find(m, "skills", category).name)
  m.advance(0)
  m.click(find(m, "skills", page).name)
  m.advance(0)
end

local function page(part)
  return "sm_panel_skills_page_" .. part
end

-- The blocks of the page that is open, from the top.
local function read(m)
  local made = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.name:find("^" .. page("block%d+$")) then
      made[#made + 1] = { y = widget.y, text = plain(widget.text) }
    end
  end
  table.sort(made, function(a, b) return a.y < b.y end)
  for i, block in ipairs(made) do
    made[i] = block.text
  end
  return made
end

t.test("the guild's help pages: asked for on a click, shown when they come, and a way back", function()
  local m = guild()
  t.eq(shown(m, "skills"), { "Guild help", "Commands", "General" })
  t.eq(requests(m), {})
  open(m, "General", "Piano")
  t.eq(requests(m), { '"piano"' })
  t.eq(rows(m, "skills"), {})
  t.eq(words(m, page("empty")), "Asked for the guild's page about piano.")
  m.receive("Char.Guild.Help.Info", fixtures["Char.Guild.Help.Info"])
  m.advance(0)
  t.eq(read(m), { "Piano", "Description", "There is a special piano that was left behind at the abandoned Performing "
    .. "Arts Center along Godshire in Tristeza. Anyone can play it, if they know how.",
    "The piano has a magical property when played by a Bard. It will transport the player to the Bard's guild "
    .. "entrance." })
  m.click("sm_panel_skills_back")
  m.advance(0)
  t.eq(shown(m, "skills"), { "Guild help", "Commands", "General", "Ability levels", "Bard ranks", "Piano" })
  t.eq(read(m), {})
end)

t.test("a page that comes after the player has left it is not shown", function()
  local m = guild()
  open(m, "General", "Piano")
  m.click("sm_panel_skills_back")
  m.advance(0)
  m.receive("Char.Guild.Help.Info", fixtures["Char.Guild.Help.Info"])
  m.advance(0)
  t.eq(read(m), {})
  t.ok(has(m, "skills", "Piano"))
  m.click(find(m, "skills", "Bard ranks").name)
  m.advance(0)
  m.receive("Char.Guild.Help.Info", fixtures["Char.Guild.Help.Info"])
  m.advance(0)
  t.eq(read(m), {})
  t.eq(words(m, page("empty")), "Asked for the guild's page about bard ranks.")
end)

t.test("a page that comes together with something else is not lost", function()
  local m = guild()
  open(m, "General", "Piano")
  m.receive("Char.Guild.Help.Info", fixtures["Char.Guild.Help.Info"])
  m.receive("Char.Training.List", training)
  m.advance(0)
  t.eq(read(m)[1], "Piano")
end)

t.test("a page names others of the guild's, and only those can be opened from it", function()
  local m = guild()
  open(m, "General", "Piano")
  m.receive("Char.Guild.Help.Info", { topic = "piano",
    info = "See {{the levels;help guild ability levels;Help}} and !!bard ranks!! or !!score!!." })
  m.advance(0)
  t.eq(read(m), { "See the levels and bard ranks or score." })
  t.eq({ words(m, page("link1")), words(m, page("link2")), words(m, page("link3")) }, { "Ability levels", "Bard ranks" })
  m.click(page("link1"))
  m.advance(0)
  t.eq(requests(m), { '"piano"', '"ability_levels"' })
end)

t.test("a page and the buttons at its end are laid out in one go", function()
  local m = guild()
  open(m, "General", "Piano")
  local text = StickMUD.panels.defs.skills.text
  local fit, times = text.fit, 0
  text.fit = function()
    times = times + 1
    fit()
  end
  m.receive("Char.Guild.Help.Info", { topic = "piano", info = "See !!bard ranks!!." })
  m.advance(0)
  t.eq(words(m, page("link1")), "Bard ranks")
  t.eq(times, 1)
end)

t.test("another guild has other pages, and the one that was open goes", function()
  local m = guild()
  open(m, "General", "Piano")
  m.receive("Char.Guild.Help.Info", fixtures["Char.Guild.Help.Info"])
  m.receive("Char.Status", status{ class = "mage" })
  m.advance(0)
  t.eq(read(m), {})
  t.ok(not visible(m, "sm_panel_skills_back"))
end)

t.test("text size 20: what the three panels show stays inside them", function()
  for _, front in ipairs({ "effects", "skills" }) do
    local m = window(front, { class = "psionicist" }, { width = 1100, height = 800 })
    size(front, 20)
    m.receive("Char.Training.List", training)
    m.receive("Char.Afflictions.List", fixtures["Char.Afflictions.List"])
    m.receive("Char.Resistances.List", fixtures["Char.Resistances.List"])
    m.advance(0)
    if front == "skills" then
      m.click(find(m, "skills", "Combat Best: Great (+2)").name)
      m.advance(0)
    end
    local list = rows(m, front)
    t.ok(#list > 4)
    for i, row in ipairs(list) do
      local text, right = m.widget(row.name .. "_text"), row.right and m.widget(row.name .. "_right")
      t.ok(not list[i + 1] or row.y + row.h <= list[i + 1].y, row.text)
      t.ok(not right or text.x + text.w <= right.x, row.text)
      t.ok(text.w > 0, row.text)
    end
  end
end)

t.test("300 trained skills with every branch open: a new list of the same changes nothing", function()
  local many = {}
  for i = 1, 6 do
    for j = 1, 5 do
      for k = 1, 10 do
        many[#many + 1] = skill(string.format("art%d.field%d.skill%02d", i, j, k), "Fair", "10.00")
      end
    end
  end
  local m = window("skills", { class = "psionicist" })
  m.receive("Char.Training.List", many)
  m.advance(0)
  for _, prefix in ipairs({ "Art", "Field" }) do
    for _, row in ipairs(rows(m, "skills")) do
      if row.text:find("^" .. prefix) then
        m.click(row.name)
      end
    end
    m.advance(0)
  end
  t.eq(#rows(m, "skills"), 1 + 6 + 30 + 300)
  local first
  for _, row in ipairs(rows(m, "skills")) do
    first = first or row.text:find("10.00%", 1, true) and row.name
  end
  local before = m.changes()
  many[1].percent = "11.00%"
  m.receive("Char.Training.List", many)
  m.advance(0)
  t.ok(m.changes() - before <= 4, "one row: its text measured and written, and what a screen reader says")
  t.has(words(m, first .. "_text"), "11.00%")
end)

-- ---- A page of Markdown -------------------------------------------------------------------------------------------

local function document(text, width, pixels)
  local m = t.mudlet()
  m.start()
  local box = StickMUD.parts.container("sm_box", Geyser, { 0, 0, width or 400, 300 })
  local made = StickMUD.parts.page(box, { 0, 0, "100%", "100%" }, { size = pixels })
  made.set(text)
  local blocks = {}
  for _, widget in ipairs(m.widgets()) do
    local number = widget.name:match("^sm_box_page_block(%d+)$")
    if number and widget.visible then
      blocks[tonumber(number)] = widget
    end
  end
  return m, blocks, made
end

local function texts(blocks)
  local made = {}
  for i, block in ipairs(blocks) do
    made[i] = plain(block.text)
  end
  return made
end

t.test("Markdown: headings, bold, italic and code, with the rest escaped", function()
  local _, blocks = document("# Wall of <fire>\n\nCast **it** *now* with `cast wall`, ***or*** not.\n## Cost")
  t.eq(texts(blocks), { "Wall of <fire>", "Cast it now with cast wall, or not.", "Cost" })
  t.has(blocks[1].text, "Wall of &lt;fire&gt;")
  t.has(blocks[1].style, "Grenze")
  t.has(blocks[2].text, "<b>it</b>")
  t.has(blocks[2].text, "<i>now</i>")
  t.has(blocks[2].text, "CommitMono")
end)

t.test("Markdown: lists have marks, and a list within a list is further in", function()
  local m, blocks = document("- One **thing**\n  * Another\n\n3. Third")
  t.eq(texts(blocks), { "One thing", "Another", "Third" })
  t.eq({ words(m, "sm_box_page_mark1"), words(m, "sm_box_page_mark2"), words(m, "sm_box_page_mark3") },
    { "•", "•", "3." })
  t.ok(blocks[1].x < blocks[2].x)
end)

t.test("Markdown: a table is a block for each row, with the words of its heading, however wide it is", function()
  local _, blocks = document("| Tier | Forms | Cost |\n|:---|:---:|---:|\n| 1 | wolf, bear | 35 |\n| 2 | `owl` | |")
  t.eq(texts(blocks), { "Tier: 1 Forms: wolf, bear Cost: 35", "Tier: 2 Forms: owl" })
  _, blocks = document("| Only | this |\n|---|---|\nAnd then\n\n| last |")
  t.eq(texts(blocks), { "Only this", "And then", "last" }, "a heading without rows is not lost")
end)

t.test("Markdown: lines that were broken at eighty columns run on, and short ones stay lines", function()
  local _, blocks = document("Beginning my pilgrimage with only my robes, my staff, and my faith, I began\n"
    .. "climbing the gentle foothills.\nLevel : 42\nSample    : Bird, Hawk, Eagle, Condor or Hunting falcon\n"
    .. "Materials : Wine", 900)
  t.has(blocks[1].text, "I began climbing the gentle foothills.<br>Level : 42<br>Sample : Bird, Hawk, Eagle, Condor "
    .. "or Hunting falcon<br>Materials : Wine")
end)

t.test("Markdown: a line of dashes under a line makes it a heading", function()
  local _, blocks = document("Elixir of Acuity\n----------------\nLevel : 42\n\n---")
  t.eq(texts(blocks), { "Elixir of Acuity", "Level : 42", "" })
  t.has(blocks[1].style, "Grenze")
end)

t.test("Markdown: what is not known stays readable", function()
  local _, blocks = document("> angel 1 attack\n> angel all leave\n\n%^BOLD%^Loud%^RESET%^ ~~old~~ ******\n\n"
    .. "------\n\n2 * 3 * 4 and snake_case_name\n\n```\ncast wall <where>\n  north\n```\n**never closed")
  t.eq(texts(blocks), { "> angel 1 attack > angel all leave", "Loud ~~old~~", "", "2 * 3 * 4 and snake_case_name",
    "cast\194\160wall\194\160<where> \194\160\194\160north", "**never closed" })
end)

t.test("Markdown: nothing is wider than the page, and no block lies over the next", function()
  local text = "# " .. ("long heading "):rep(8) .. "\n\n" .. ("word "):rep(60) .. ("x"):rep(200) .. "\n\n- "
    .. ("item "):rep(40) .. "\n\n```\n" .. ("code "):rep(40) .. "\n```\n\n| A | B |\n|---|---|\n| "
    .. ("cell "):rep(50) .. " | b |"
  for _, pixels in ipairs({ 14, 20 }) do
    local _, blocks = document(text, 260, pixels)
    t.eq(#blocks, 5)
    for i, block in ipairs(blocks) do
      t.ok(block.x + block.w <= 260 - 12)
      for line in (block.text:match("<div[^>]*>(.*)</div>") .. "<br>"):gmatch("(.-)<br>") do
        t.ok(StickMUD.parts.width(line, i == 1 and math.floor(pixels * 1.7) or pixels) <= block.w, line)
      end
      t.ok(not blocks[i + 1] or block.y + block.h <= blocks[i + 1].y)
      t.ok(select(2, getLabelSizeHint(block.name)) <= block.h, "as high as its text")
    end
    t.ok(not blocks[4].text:find("\194\160", 1, true), "code that does not fit breaks between words")
  end
end)

t.test("Markdown: a new page takes the old one's place, and a shorter one leaves nothing behind", function()
  local m, _, made = document("One\n\nTwo\n\n- Three")
  local hidden = m.calls.hideWindow
  made.set("Four")
  -- Mudlet takes a scroll box back to its top only when nothing is left in it for a moment.
  t.eq(m.calls.hideWindow - hidden, 4)
  t.eq(words(m, "sm_box_page_block1"), "Four")
  t.ok(not visible(m, "sm_box_page_block2") and not visible(m, "sm_box_page_mark3"))
end)
