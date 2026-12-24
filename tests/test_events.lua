local t = require("harness")
local fixtures = require("fixtures")

local list = "sm_panel_events_list_"
-- When the game starts in these tests: Wednesday, 15 November 2023, at noon where the computer is.
local noon

local function plain(text)
  return (text:gsub("<br/?>", " / ", 1):gsub("<br/?>", " "):gsub("<[^>]*>", ""):gsub("&lt;", "<"):gsub("&gt;", ">")
    :gsub("&quot;", '"'):gsub("&#39;", "'"):gsub("&amp;", "&"))
end

local function words(m, name)
  local widget = m.widget(name)
  return widget and widget.visible and plain(widget.text) or nil
end

local function rows(m)
  local made = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.name:find("^" .. list .. "row%d+$") then
      made[#made + 1] = { name = widget.name, y = widget.y, text = words(m, widget.name .. "_text"),
        right = words(m, widget.name .. "_right") }
    end
  end
  table.sort(made, function(a, b) return a.y < b.y end)
  return made
end

local function shown(m)
  local made = {}
  for i, one in ipairs(rows(m)) do
    made[i] = one.right and one.text .. " | " .. one.right or one.text
  end
  return made
end

local function find(m, start)
  for _, one in ipairs(rows(m)) do
    if one.text:sub(1, #start) == start then
      return one, m.widget(one.name)
    end
  end
  error("no row says " .. start .. ", only: " .. table.concat(shown(m), "; "), 2)
end

-- Whether a click on a row does anything.
local function press(m, start)
  local done, problem = pcall(m.click, find(m, start).name)
  t.ok(done or problem:find("does nothing", 1, true), problem)
  return done
end

-- Rowena is signed in, the Events panel is in front, and the game has told nothing of events yet.
local function window(options)
  local m = t.mudlet(t.copy({ width = 1440, height = 900 }, options or {}))
  noon = os.time{ year = 2023, month = 11, day = 15, hour = 12 }
  m.advance(noon - getEpoch())
  m.start()
  m.enter("main", "gui layout full")
  m.connect()
  m.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { name = "Rowena", fullname = "Rowena", level = 60 }))
  if not StickMUD.panels.isVisible("events") then
    StickMUD.panels.open("events")
  end
  m.advance(0)
  return m
end

-- An event as Game.Events.Active has it: begun an hour ago, with half an hour to go.
local function event(id, name, kind, changes)
  return t.copy({ id = id, name = name, type = kind, start_time = noon - 3600, end_time = noon + 1800 }, changes or {})
end

local function soon(id, name, starts)
  return { event_id = id, event_name = name, event_type = 2, start_time = starts, end_time = 0, description = "" }
end

local function top(id, name, leaders)
  return { event_id = id, event_name = name, total_participants = #leaders, leaderboard = leaders }
end

local function tell(m, active, session, coming)
  m.receive("Game.Events.Active", active)
  if session then
    m.receive("Char.Events.Session", session)
  end
  if coming then
    m.receive("Game.Events.Upcoming", coming)
  end
  m.advance(0)
end

-- ---- What is running ------------------------------------------------------------------------------------------

t.test("before the game tells of events the panel says what will be there, and then that there are none", function()
  local m = window()
  t.eq(shown(m), {})
  t.eq(words(m, list .. "empty"), "What is going on shows here.")
  t.eq(words(m, "sm_secondBottom_note"), nil)
  tell(m, {})
  t.eq(shown(m), {})
  t.eq(words(m, list .. "empty"), "No events right now.")
end)

t.test("a running event has its name and its time left, and the words No end time without one", function()
  local m = window()
  tell(m, { event("ENHANCEDEXP", "Enhanced Experience Rate", 1),
    event("EBONFLOWRAID", "Ebonflow Town Raid", 2, { end_time = 0 }) })
  t.eq(shown(m), { "Running now", "Enhanced Experience Rate | 30m 00s", "Ebonflow Town Raid / No end time" })
  t.eq(words(m, "sm_secondBottom_note"), "2 now")
  local _, base = find(m, "Enhanced")
  t.eq(base.accessibleName, "Enhanced Experience Rate")
end)

t.test("what ends first comes first, and what has no end last", function()
  local m = window()
  tell(m, { event("C", "Third", 1, { end_time = 0 }), event("B", "Second", 1, { end_time = noon + 200 }),
    event("D", "Also third", 1, { end_time = 0 }), event("A", "First", 1, { end_time = noon + 100 }) })
  t.eq(shown(m), { "Running now", "First | 1m 40s", "Second | 3m 20s", "Also third / No end time",
    "Third / No end time" })
end)

t.test("an event that starts while the panel is open comes in, and goes when the game ends it", function()
  local m = window()
  tell(m, { event("ENHANCEDEXP", "Enhanced Experience Rate", 1) })
  -- The game's clock is two hours ahead of the computer's, and the start tells so.
  m.receive("Game.Events.Start", event("ZOMBIEAPOC", "Zombie Apocalypse", 2, { start_time = noon + 7200,
    end_time = noon + 10800 }))
  m.advance(0)
  t.eq(find(m, "Zombie").right, "1h 00m")
  m.receive("Game.Events.End", { id = "ZOMBIEAPOC", name = "Zombie Apocalypse", type = 2 })
  m.receive("Game.Events.End", { id = "ENHANCEDEXP", name = "Enhanced Experience Rate", type = 1 })
  m.advance(0)
  t.eq(shown(m), {})
  t.eq(words(m, list .. "empty"), "No events right now.")
  t.eq(words(m, "sm_secondBottom_note"), nil)
end)

t.test("a countdown at zero says Ending until the game ends the event", function()
  local m = window()
  tell(m, { event("ZOMBIEAPOC", "Zombie Apocalypse", 2, { end_time = noon + 3 }) })
  m.advance(2)
  t.eq(find(m, "Zombie").right, "1s")
  m.advance(1)
  t.eq(find(m, "Zombie").right, "Ending")
  m.advance(200)
  t.eq(find(m, "Zombie").right, "Ending")
  -- The game is five minutes late by then, so this is no longer true.
  m.advance(100)
  t.eq(shown(m), { "Running now", "Zombie Apocalypse / Was due to end at 12:00" })
  m.advance(43200)
  t.eq(shown(m), { "Running now", "Zombie Apocalypse / Was due to end on Wed, Nov 15, 12:00" })
  m.receive("Game.Events.End", { id = "ZOMBIEAPOC", name = "Zombie Apocalypse", type = 2 })
  m.advance(0)
  t.eq(shown(m), {})
end)

-- ---- Your progress --------------------------------------------------------------------------------------------

local progress = {
  { "CAPTURETHEFLAG", "Capture the Flag", 3, { red_flags = 1, blue_flags = 0, white_flags = 4, areas_total = 12,
    areas_completed = 3, areas_remaining = 9, rank = 2, total_participants = 9,
    progress = { { area_id = 1, area_name = "Chios", completed = 1 } } },
    "You: 1 red flag, 4 white flags, 3 of 12 areas, 2nd of 9 when last told" },
  { "CAPTURETHECLOVER", "Capture the Clover", 3, { four_leaf_clovers = 1, clovers = 12, areas_total = 12,
    areas_completed = 5, areas_remaining = 7, rank = 1, total_participants = 1 },
    "You: 1 four-leaf clover, 12 clovers, 5 of 12 areas, 1st of 1 when last told" },
  { "DELIVERTHEPACKAGE", "Deliver the Package", 3, { gold_packages = 1, silver_packages = 2, white_packages = 3,
    npc_deliveries = 6, areas_total = 12, areas_completed = 5, areas_remaining = 7, rank = 3,
    total_participants = 4 },
    "You: 1 gold package, 2 silver packages, 3 white packages, 6 deliveries, 5 of 12 areas, 3rd of 4 when last told" },
  { "EASTEREGGHUNT", "Easter Egg Hunt", 3, { white_eggs = 2, variety_count = 1, areas_total = 12,
    areas_completed = 3, areas_remaining = 9, rank = 4, total_participants = 11 },
    "You: 2 white eggs, 1 colored egg, 3 of 12 areas, 4th of 11 when last told" },
  { "BEATTHEBOSS", "Beat the Boss", 2, { areas_total = 2, areas_completed = 1, areas_remaining = 1, progress = {
    { area_id = 1, area_name = "Chios", completed = 1, bosses_killed = 3, bosses_total = 3, by_rank = {} },
    { area_id = 2, area_name = "Tristeza", completed = 0, bosses_killed = 1, bosses_total = 5, by_rank = {} } } },
    "You: 4 of 8 bosses, 1 of 2 areas" },
  { "FISHINGTOURNAMENT", "Fishing Tournament", 3, { catches = 9, points = 120, best_catch = "a silver pike",
    best_points = 40, rank = 11, total_participants = 22 },
    "You: 9 catches, 120 points, best catch a silver pike, 11th of 22 when last told" },
  { "ZOMBIEAPOC", "Zombie Apocalypse", 2, { kills = 1, rank = 21, total_participants = 22 },
    "You: 1 kill, 21st of 22 when last told" },
  { "TROOPERAPOC", "Storm Trooper Apocalypse", 2, { kills = 7, rank = 1, total_participants = 3 },
    "You: 7 kills, 1st of 3 when last told" },
  { "TURKEYAPOC", "Turkey Apocalypse", 2, { kills = 7, rank = 0, total_participants = 3 }, "You: 7 kills" },
  { "WEREWOLFAPOC", "Werewolf Apocalypse", 2, { kills = 5, party_kills = 2, rank = 2, total_participants = 6,
    areas_total = 12, areas_with_werewolves = 4, areas_cleared = 3, progress = {} },
    "You: 5 kills, 2 party kills, 2nd of 6 when last told. "
    .. "All players together: 3 of 12 areas cleared when last told" },
  { "MURDERTHEMASCOT", "Murder the Mascot", 3, { mascots_killed = 2, areas_total = 12, areas_completed = 2,
    areas_remaining = 10, rank = 1, total_participants = 2 },
    "You: 2 mascots, 2 of 12 areas, 1st of 2 when last told" },
  { "PKCARNAGE", "PK Carnage", 2, { kills = 3, unique_kills = 2, deaths = 1, rank = 2, total_participants = 5 },
    "You: 3 kills, 2 different players, 1 death, 2nd of 5 when last told" },
  { "SNOWFLAKECOLLECT", "Snowflake Collection", 3, { common_snowflakes = 20, special_count = 1, areas_total = 12,
    areas_completed = 6, areas_remaining = 6, rank = 13, total_participants = 14 },
    "You: 20 snowflakes, 1 special snowflake, 6 of 12 areas, 13th of 14 when last told" },
  -- Of these the game tells nothing when something changes, and of all but the tree nothing at all today.
  { "SOLOHUNT", "Solo Hunt", 4, { treasures_found = 2, rank = 1, total_participants = 3 },
    "You, when last told: 2 treasures, 1st of 3" },
  { "TRIMTHETREE", "Trim the Tree", 6, { hung = 3, lit = 1, hooks_left = 2, branches_lit = 41, branches_total = 120,
    stage = 2 }, "You, when last told: 3 baubles hung, 1 branch lit, 2 hooks left. "
    .. "All players together: 41 of 120 branches lit when last told" },
  { "SOLOBOSS", "Solo Boss", 4, { boss_defeated = "Skeletor", points = 40 },
    "You, when last told: 40 points, defeated Skeletor", true },
  { "EBONFLOWRAID", "Ebonflow Town Raid", 2, { damage = 1200, spawn_kills = 1, rank = 2, killed_ebonflow = 1 },
    "You, when last told: 1200 damage, 1 spawn killed, killed Ebonflow, 2nd", true },
  { "SAILTHEWORLD", "Sail the World", 5, { best_ship = "Gull", best_duration = 3725, best_course = "Tr,Ch",
    current_ship = "Tern", current_duration = 60, current_course = "Tr" },
    "You, when last told: best time 1h 02m with Gull (Tr,Ch), sailing Tern", true },
}

for _, one in ipairs(progress) do
  local id, name, kind, body, line, unnamed = unpack(one)
  t.test(name .. ": your progress, from its own fields", function()
    local m = window{ width = 2000, height = 1200 }
    local own = t.copy(body, not unnamed and { event_id = id, event_name = name } or {})
    tell(m, { event(id, name, kind) }, { own })
    t.eq(shown(m), { "Running now", name .. " / " .. line .. " | 30m 00s" })
  end)
end

t.test("a field that is missing leaves its words out, and without any there is no line", function()
  local m = window()
  local function line(session)
    tell(m, { event("CAPTURETHEFLAG", "Capture the Flag", 3) }, { t.copy(session, { event_id = "CAPTURETHEFLAG" }) })
    return shown(m)[2]
  end
  t.eq(line{ white_flags = 4, rank = 2 }, "Capture the Flag / You: 4 white flags, 2nd when last told | 30m 00s")
  t.eq(line{ white_flags = 4, areas_completed = 2, total_participants = 3 },
    "Capture the Flag / You: 4 white flags | 30m 00s")
  t.eq(line{ rank = 2, total_participants = 3 }, "Capture the Flag | 30m 00s")
  t.eq(line{}, "Capture the Flag | 30m 00s")
end)

t.test("an event with an unknown id shows its name and its time only", function()
  local m = window()
  tell(m, { event("MOONRACE", "Moon Race", 3) },
    { { event_id = "MOONRACE", event_name = "Moon Race", kills = 3, points = 4, areas_total = 3, areas_completed = 1,
      rank = 1, total_participants = 2 } })
  t.eq(shown(m), { "Running now", "Moon Race | 30m 00s" })
end)

t.test("who has done nothing yet is told so, and has no place", function()
  local m = window()
  -- The game itself calls such a player the first of one.
  tell(m, { event("ZOMBIEAPOC", "Zombie Apocalypse", 2) }, fixtures["Char.Events.Session"])
  t.eq(shown(m), { "Running now", "Zombie Apocalypse / You: nothing yet | 30m 00s" })
  -- Of these the game would not have told what came since.
  tell(m, { event("SOLOHUNT", "Solo Hunt", 4) }, { { event_id = "SOLOHUNT", treasures_found = 0, rank = 0,
    total_participants = 0 } })
  t.eq(shown(m), { "Running now", "Solo Hunt | 30m 00s" })
end)

-- ---- The leaders ----------------------------------------------------------------------------------------------

local function zombies(count, own)
  local leaders = {}
  for i = 1, count do
    leaders[i] = { rank = i, name = i == own and "Rowena" or "Player" .. string.char(96 + (i - 1) % 26 + 1),
      kills = count + 1 - i, timestamp = 1690000000 }
  end
  return event("ZOMBIEAPOC", "Zombie Apocalypse", 2, { top = top("ZOMBIEAPOC", "Zombie Apocalypse", leaders) })
end

t.test("the first five leaders and the player's own place, of fifty", function()
  local m = window{ width = 1440, height = 1400 }
  tell(m, { zombies(50, 30) })
  t.eq(shown(m), { "Running now", "Zombie Apocalypse | 30m 00s", "Best of earlier runs",
    "1. Playera | 50 kills", "2. Playerb | 49 kills", "3. Playerc | 48 kills", "4. Playerd | 47 kills",
    "5. Playere | 46 kills", "30. You | 21 kills" })
  tell(m, { zombies(50, 1) })
  t.eq(#shown(m), 8)
  t.eq(find(m, "1.").text, "1. You")
  tell(m, { zombies(50) })
  t.eq(#shown(m), 8)
  tell(m, { zombies(1) })
  t.eq(shown(m)[4], "1. Playera | 1 kill")
  tell(m, { zombies(0) })
  t.eq(shown(m), { "Running now", "Zombie Apocalypse | 30m 00s" })
end)

t.test("points count before kills, and party kills with one's own", function()
  local m = window()
  local function first(row)
    tell(m, { event("X", "X", 2, { top = { leaderboard = { t.copy(row, { rank = 1, name = "amy" }) } } }) })
    return shown(m)[4]
  end
  t.eq(first{ points = 1, kills = 3 }, "1. Amy | 1 point")
  t.eq(first{ kills = 5, party_kills = 2 }, "1. Amy | 7 kills")
  t.eq(first{ clovers = 5 }, "1. Amy")
end)

t.test("Sail the World's leaders come with ship, course and time", function()
  local m = window()
  tell(m, { event("SAILTHEWORLD", "Sail the World", 5, { top = { entries = {
    { rank = 1, name = "Amy", ship = "Gull", course = "Tr,Ch", duration = 3725 },
    { rank = 2, name = "Rowena", ship = "Tern" },
    { rank = 3, name = "Bob", duration = 5000 },
  } } }) })
  t.eq(shown(m), { "Running now", "Sail the World | 30m 00s", "Best of earlier runs",
    "1. Amy / Gull, Tr,Ch | 1h 02m", "2. You / Tern", "3. Bob | 1h 23m" })
  local function high(start)
    return select(2, find(m, start)).h
  end
  t.ok(high("1.") > high("3."), "the second line needs room")
end)

t.test("a leader's name opens the player card, if it is the name of a player", function()
  local m = window()
  tell(m, { event("X", "X", 2, { top = { leaderboard = {
    { rank = 1, name = "Amy", kills = 5 }, { rank = 2, name = "Somebody else", kills = 4 } } } }) })
  local _, amy = find(m, "1.")
  t.eq(amy.accessibleName, "1. Amy, 5 kills")
  t.eq(amy.tooltip, nil)
  m.click(amy.name)
  m.advance(0)
  t.has(words(m, "sm_popup_name") or "", "Amy")
  StickMUD.card.close()
  t.eq(find(m, "2.").text, "2. Somebody else")
  t.eq(press(m, "2."), false)
end)

-- ---- The target -----------------------------------------------------------------------------------------------

local function hunt(m, target)
  tell(m, { event("SOLOHUNT", "Solo Hunt", 4) })
  m.receive("Game.Events.Target", { event_id = "SOLOHUNT", target = target })
  m.advance(0)
end

local belt = { name = "Black leather belt", area = "Forest South of Tristeza", area_id = 29, time_remaining = 900,
  teaser_next = "The mystical device hums... another target will be revealed soon." }

t.test("a target has its name, its area and its time, and a click runs the map's goto", function()
  local m = window{ mapper = true }
  hunt(m, belt)
  t.eq(shown(m), { "Running now", "Solo Hunt | 30m 00s",
    "Black leather belt / Target in Forest South of Tristeza | 15m 00s" })
  local _, base = find(m, "Black leather belt")
  t.eq(base.tooltip, "Black leather belt. Go to Forest South of Tristeza")
  m.click(base.name)
  t.eq(m.went, { "Forest South of Tristeza" })
  t.eq(m.sent, {}, "goto is no command of the game")
  m.receive("Game.Events.Target", { event_id = "SOLOHUNT", target = { name = "Silver ring", area = "Chios",
    time_remaining = 2 } })
  m.advance(0)
  t.eq(shown(m)[3], "Silver ring / Target in Chios | 2s")
  m.advance(2)
  t.eq(shown(m)[3], "Silver ring / Target in Chios | Time is up")
end)

t.test("without the mapper's alias an area is only text", function()
  local m = window()
  hunt(m, belt)
  local _, base = find(m, "Black leather belt")
  t.eq(base.tooltip, nil)
  t.eq(press(m, "Black"), false)
end)

t.test("the alias may be gone by the time of the click", function()
  local m = window{ mapper = true }
  hunt(m, belt)
  m.mapper(false)
  m.click(find(m, "Black leather belt").name)
  t.eq({ m.went, m.sent }, { {}, {} })
end)

t.test("the link may drop just before the click", function()
  local m = window{ mapper = true }
  hunt(m, belt)
  local row = find(m, "Black leather belt").name
  m.disconnect()
  m.click(row)
  t.eq({ m.went, m.sent }, { {}, {} })
end)

t.test("only an area that the alias takes for one goes into it", function()
  local m = window{ mapper = true, separator = "South" }
  local function goes(area)
    m.receive("Game.Events.Target", { event_id = "SOLOHUNT", target = { name = "Belt", area = area } })
    m.advance(0)
    press(m, "Belt")
    return table.remove(m.went)
  end
  hunt(m, belt)
  -- The star and the brackets are in names that the game has.
  for _, area in ipairs({ "Ann's Half-Moon Bay, St. Ives", "*Demon World", "City of Ork (Ork Sity)" }) do
    t.eq(goes(area), area)
  end
  for _, area in ipairs({ "Forest South of Tristeza", "1234", "Level 2", "feature inn", "Feature Inn",
    "Mt. Runaway", "The Long Dash", "Glide", "a;b", "a|b", "a%b", "x\nquit", "'", " Chios" }) do
    t.eq(goes(area), nil, area)
  end
  t.eq(m.sent, {})
end)

t.test("a target without a running event is not shown", function()
  local m = window()
  m.receive("Game.Events.Target", { event_id = "SOLOHUNT", target = belt })
  tell(m, {})
  t.eq(shown(m), {})
end)

-- ---- Coming up ------------------------------------------------------------------------------------------------

t.test("nothing running, and what is to come: its local start and the time until then, soonest first", function()
  local m = window()
  tell(m, {}, nil, { soon("B", "Next week", noon + 9 * 86400), soon("SOLOHUNT", "Solo Hunt", noon + 1800),
    soon("A", "The day after", noon + 86400 + 3600), soon("C", "No time told", 0) })
  t.eq(shown(m), { "No events right now.", "Coming up", "Solo Hunt / Today, 12:30 | in 30m 00s",
    "The day after / Tomorrow, 13:00 | in 1d 1h", "Next week / Fri, Nov 24, 12:00 | in 9d 0h", "No time told" })
end)

t.test("one that is due says Starting, and after five minutes it is gone", function()
  local m = window()
  tell(m, {}, nil, { soon("SOLOHUNT", "Solo Hunt", noon + 2) })
  m.advance(2)
  t.eq(find(m, "Solo").right, "Starting")
  m.advance(300)
  -- It did not start, and the game does not say so.
  t.eq(shown(m), {})
  t.eq(words(m, list .. "empty"), "No events right now.")
  t.eq(StickMUD.timers.listeners["panel.events"], nil)
  tell(m, {}, nil, { soon("A", "Late", noon + 303), soon("B", "Later", noon + 400) })
  m.advance(301)
  t.eq(shown(m), { "No events right now.", "Coming up", "Later / Today, 12:06 | Starting" })
end)

t.test("Today and Tomorrow stay true past midnight", function()
  local m = window()
  tell(m, {}, nil, { soon("SOLOHUNT", "Solo Hunt", noon + 86400) })
  t.eq(shown(m)[3], "Solo Hunt / Tomorrow, 12:00 | in 1d 0h")
  m.advance(43201)
  t.eq(shown(m)[3], "Solo Hunt / Today, 12:00 | in 11h 59m")
end)

-- ---- The computer's clock -------------------------------------------------------------------------------------

t.test("with a clock that cannot be right there is no countdown, but the time of day, and a word why", function()
  local m = window()
  tell(m, { event("ZOMBIEAPOC", "Zombie Apocalypse", 2, { start_time = noon + 7200, end_time = noon + 10800 }) }, nil,
    { soon("SOLOHUNT", "Solo Hunt", noon + 14400) })
  t.eq(shown(m), { "This computer's clock / It does not agree with the game's, so there are no countdowns.",
    "Running now", "Zombie Apocalypse / Ends Wed, Nov 15, 15:00", "Coming up", "Solo Hunt / Wed, Nov 15, 16:00" })
  -- Nothing to count, nothing to say.
  tell(m, {}, nil, {})
  t.eq(shown(m), {})
end)

t.test("an end already past at the sign-in: some seconds are an event about to end, minutes a wrong clock", function()
  local m = window()
  tell(m, { event("ZOMBIEAPOC", "Zombie Apocalypse", 2, { end_time = noon - 20 }) })
  t.eq(find(m, "Zombie").right, "Ending")
  tell(m, { event("ZOMBIEAPOC", "Zombie Apocalypse", 2, { end_time = noon - 600 }) })
  t.eq(shown(m)[3], "Zombie Apocalypse / Ends Wed, Nov 15, 11:50")
end)

t.test("a clock that is put right while an event runs brings the right countdown back", function()
  local m = window()
  local running = event("ZOMBIEAPOC", "Zombie Apocalypse", 2, { start_time = noon + 32400, end_time = noon + 34200 })
  tell(m, {})
  m.receive("Game.Events.Start", running)
  m.setClock(32400)
  tell(m, { running }, nil, { soon("SOLOHUNT", "Solo Hunt", noon + 36000) })
  t.eq(find(m, "Zombie").right, "30m 00s")
  t.eq(find(m, "Solo").right, "in 1h 00m")
end)

-- ---- What can go wrong ----------------------------------------------------------------------------------------

t.test("wrong types in every field break nothing", function()
  local m = window()
  for _, wrong in ipairs({ "x", "", -1, 0.5, true, false, {}, { 1 }, { { 1 } }, function() end }) do
    local session = { event_id = "FISHINGTOURNAMENT" }
    for _, key in ipairs({ "catches", "points", "best_catch", "best_points", "rank", "total_participants",
      "areas_total", "areas_completed", "progress" }) do
      session[key] = wrong
    end
    local boss = { event_id = "BEATTHEBOSS", areas_total = wrong, areas_completed = wrong,
      progress = { wrong, { bosses_killed = wrong, bosses_total = wrong } } }
    local row = { rank = wrong, name = "Amy", kills = wrong, points = wrong, ship = wrong, course = wrong,
      duration = wrong }
    tell(m, { event("FISHINGTOURNAMENT", "Fishing Tournament", wrong, { start_time = wrong, end_time = wrong,
      top = { leaderboard = { row, { name = wrong }, wrong }, entries = wrong } }),
      event("BEATTHEBOSS", "Beat the Boss", 2, { top = wrong }),
      event("SAILTHEWORLD", "Sail the World", 5, { top = { entries = { row, wrong } } }) },
      { session, boss, { best_ship = "Gull", best_duration = wrong, best_course = wrong, current_ship = wrong },
        wrong },
      { { event_id = "SOLOHUNT", event_name = wrong, start_time = wrong } })
    m.receive("Game.Events.Target", { event_id = "BEATTHEBOSS", target = { name = "Belt", area = wrong,
      time_remaining = wrong } })
    m.advance(1)
    t.eq(find(m, "Beat").text:match("^Beat the Boss"), "Beat the Boss")
  end
  m.receive("Game.Events.Active", "")
  m.receive("Game.Events.Upcoming", { { event_id = "SOLOHUNT" } })
  m.advance(1)
  t.eq(shown(m), { "No events right now.", "Coming up", "SOLOHUNT" })
end)

t.test("names are text, however long and whatever is in them", function()
  local m = window()
  local long = "The <b>Great</b> & " .. ("very "):rep(40) .. "long event"
  tell(m, { event("SAILTHEWORLD", long, 5, { top = { entries = { { rank = 1, name = "<i>Amy</i>", ship = "<u>Gull</u>",
    course = "<a>", duration = 60 } } } }) }, nil, { soon("Y", "<s>Soon</s>", noon + 60) })
  local one, base = find(m, "The <b>Great</b> & very")
  t.has(one.text, "…")
  t.eq(one.right, "30m 00s")
  t.has(base.tooltip, "very long event")
  t.eq(find(m, "1.").text, "1. <i>Amy</i> / <u>Gull</u>, <a>")
  t.eq(find(m, "<s>").text, "<s>Soon</s> / Today, 12:01")
end)

t.test("two events at once keep their progress, their leaders and their targets apart", function()
  local m = window{ width = 1440, height = 1400 }
  local zombie = zombies(1)
  zombie.end_time = noon + 60
  tell(m, { event("SOLOHUNT", "Solo Hunt", 4), zombie },
    { { event_id = "SOLOHUNT", treasures_found = 1, rank = 1, total_participants = 1, current_treasure = belt },
      { event_id = "ZOMBIEAPOC", kills = 3, rank = 1, total_participants = 2 } })
  t.eq(shown(m), { "Running now", "Zombie Apocalypse / You: 3 kills, 1st of 2 when last told | 1m 00s",
    "Best of earlier runs",
    "1. Playera | 1 kill", "Solo Hunt / You, when last told: 1 treasure, 1st of 1 | 30m 00s",
    "Black leather belt / Target in Forest South of Tristeza | 15m 00s" })
end)

t.test("a reconnect during an event forgets it until the game tells of it again", function()
  local m = window()
  hunt(m, belt)
  m.disconnect()
  m.advance(0)
  t.eq(shown(m), {})
  t.eq(words(m, list .. "empty"), "What is going on shows here.")
  m.connect()
  tell(m, { event("SOLOHUNT", "Solo Hunt", 4) }, { { event_id = "SOLOHUNT", treasures_found = 1, rank = 1,
    total_participants = 1, current_treasure = belt } })
  t.eq(#shown(m), 3)
end)

t.test("a passing second writes the times and builds nothing", function()
  local m = window()
  hunt(m, belt)
  m.receive("Game.Events.Upcoming", { soon("A", "Later", noon + 1000) })
  m.advance(1)
  local panel, sets = StickMUD.panels.defs.events, 0
  local set = panel.list.set
  panel.list.set = function(...)
    sets = sets + 1
    return set(...)
  end
  m.advance(30)
  t.eq(sets, 0)
  t.eq({ find(m, "Solo").right, find(m, "Black leather belt").right, find(m, "Later").right },
    { "29m 29s", "14m 29s", "in 16m 09s" })
end)

t.test("the timer runs only while there is something to count", function()
  local m = window()
  local listeners = StickMUD.timers.listeners
  tell(m, { event("A", "Endless", 1, { end_time = 0 }) })
  t.eq(listeners["panel.events"], nil)
  tell(m, { event("A", "Endless", 1) })
  t.ok(listeners["panel.events"])
  tell(m, {}, nil, {})
  t.eq(listeners["panel.events"], nil)
end)

t.test("the rail marks an event that has begun while the panel was away, once", function()
  local m = window()
  tell(m, { event("A", "First", 1) })
  StickMUD.panels.open("players")
  m.advance(0)
  tell(m, { event("A", "First", 1, { end_time = noon + 100 }) }, { { event_id = "A", kills = 1 } }, {})
  t.eq(StickMUD.panels.isNew("events"), false)
  tell(m, { event("A", "First", 1), event("B", "Second", 1) })
  t.eq(StickMUD.panels.isNew("events"), true)
  StickMUD.panels.open("events")
  m.advance(0)
  t.eq(StickMUD.panels.isNew("events"), false)
  StickMUD.panels.open("players")
  m.advance(0)
  -- The same event again later is a new one.
  tell(m, { event("A", "First", 1) })
  tell(m, { event("A", "First", 1), event("B", "Second", 1) })
  t.eq(StickMUD.panels.isNew("events"), true)
end)

t.test("what runs at the sign-in is no news, but what starts after it is", function()
  local m = window()
  StickMUD.panels.open("players")
  m.advance(0)
  local function new()
    m.advance(0)
    return StickMUD.panels.isNew("events")
  end
  for _ = 1, 2 do
    m.disconnect()
    m.connect()
    m.receive("Game.Events.Active", { event("A", "First", 1) })
    t.eq(new(), false)
  end
  m.receive("Game.Events.Start", event("B", "Second", 1, { start_time = noon, end_time = noon + 60 }))
  t.eq(new(), true)
  -- Nothing runs, and then something starts.
  StickMUD.panels.open("events")
  m.advance(0)
  StickMUD.panels.open("players")
  m.disconnect()
  m.connect()
  m.receive("Game.Events.Active", {})
  t.eq(new(), false)
  m.receive("Game.Events.Start", event("A", "First", 1))
  t.eq(new(), true)
end)

t.test("after an update of the package what runs already is no news, and what starts then is", function()
  -- The game sends its lists again, the same or with a new end.
  for _, ends in ipairs({ noon + 1800, noon + 900 }) do
    local m = window()
    StickMUD.panels.open("players")
    m.advance(0)
    tell(m, { event("A", "First", 1) })
    m.raise("sysUninstallPackage", "StickMUD")
    m.loadScripts()
    m.raise("sysInstallPackage", "StickMUD", "/x")
    m.advance(0)
    t.ok(not StickMUD.panels.isVisible("events"))
    tell(m, { event("A", "First", 1, { end_time = ends }) })
    t.eq(StickMUD.panels.isNew("events"), false)
    m.receive("Game.Events.Start", event("B", "Second", 1, { start_time = noon, end_time = noon + 60 }))
    m.advance(0)
    t.eq(StickMUD.panels.isNew("events"), true)
  end
end)

t.test("text of 20 pixels and the day's colors keep every row's words", function()
  for _, bg in ipairs({ { 0, 0, 0 }, { 255, 255, 255 } }) do
    local m = window{ bg = bg, width = 1000, height = 700 }
    StickMUD.settings.set("textSize", { events = 20 })
    tell(m, { zombies(6, 6) }, { { event_id = "ZOMBIEAPOC", kills = 3, rank = 1, total_participants = 2 } },
      { soon("A", "Later", noon + 1000) })
    if not StickMUD.panels.isVisible("events") then
      StickMUD.panels.open("events")
      m.advance(0)
    end
    t.eq(#shown(m), 11)
    local last
    for _, one in ipairs(rows(m)) do
      local widget = m.widget(one.name)
      t.ok(not last or widget.y >= last, "a row lies over the one above it")
      last = widget.y + widget.h
      t.eq(widget.accessibleName ~= nil and widget.accessibleName ~= "", true, one.text)
    end
  end
end)
