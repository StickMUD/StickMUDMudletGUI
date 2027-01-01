local t = require("harness")
local fixtures = require("fixtures")

local pages = {
  basic = { "bank", "look" }, character = { "six_stats" }, combat = { "healing", "kill" },
  communication = { "guild", "say_to" }, deities = { "boccob" }, development = { "gmcp" }, game = { "rules" },
  guilds = { "bards", "healers" }, policies = { "multiple-char" }, races = { "half-elf" },
  ["tips and tricks"] = { "early healing" }, training = { "melee" }, topics = { "7", "all" }, weather = { "rain" },
  zoo = { "lion" },
}

local channels = {
  { command = "auction", caption = "Auction notices (listen only)", name = "auction" },
  { command = "broadcast", caption = "StickMUD Broadcast channel (listen only, always on)", name = "broadcast" },
  { command = "newbie", caption = "Newbie channel", name = "newbie" },
}

local function signIn(m)
  m.connect()
  m.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { name = "Rowena", fullname = "Rowena" }))
  m.receive("Char.Help.List", pages)
  m.receive("Comm.Channel.List", channels)
  m.advance(0)
end

local function start(options)
  local m = t.mudlet(options or { width = 1440, height = 900 })
  m.start()
  m.advance(0)
  return m
end

-- Rowena is signed in, and the panel is open as a drawer. A page is one of the Settings panel.
local function window(id, page, options)
  local m = start(options)
  signIn(m)
  StickMUD.panels.open(id)
  m.advance(0)
  if page then
    m.click("sm_drawer_own_tab_" .. page)
    m.advance(0)
  end
  return m
end

local function plain(text)
  return (text:gsub("<br/?>", " "):gsub("<[^>]*>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"')
    :gsub("&#39;", "'"):gsub("&amp;", "&"))
end

-- The labels that a panel shows, from the top, with their words.
local function labels(m, id)
  local made = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.kind == "label" and widget.name:find("^sm_panel_" .. id .. "_") then
      widget.words = plain(widget.html or "")
      made[#made + 1] = widget
    end
  end
  table.sort(made, function(a, b)
    return a.y < b.y or a.y == b.y and (a.x < b.x or a.x == b.x and a.name < b.name)
  end)
  return made
end

local function words(m, id)
  local made = {}
  for _, label in ipairs(labels(m, id)) do
    made[#made + 1] = label.words ~= "" and label.words or nil
  end
  return made
end

local function all(m, id)
  return table.concat(words(m, id), "\n")
end

-- What can be clicked and says exactly this, or is called this for a screen reader.
local function find(m, id, what)
  for _, label in ipairs(labels(m, id)) do
    if not label.clickthrough and (label.words == what or label.accessibleName == what) then
      return label
    end
  end
end

local function press(m, id, what)
  local label = find(m, id, what) or error("nothing to click says " .. what .. ", only:\n" .. all(m, id), 2)
  m.click(label.name)
  m.advance(0)
end

local function sent(m)
  local made = {}
  while m.sent[1] do
    made[#made + 1] = table.remove(m.sent, 1)
  end
  return made
end

-- The note of a row: what stands under its title.
local function note(m, id, row)
  for _, label in ipairs(labels(m, id)) do
    if label.name:find("_page_" .. row .. "_note$") then
      return label.words
    end
  end
end

local function corner(m)
  local widget = m.widget("sm_drawer_note")
  return widget and widget.visible and plain(widget.html) or nil
end

local function get(key)
  return StickMUD.settings.get(key)
end

local function background(m)
  return { unpack(m.main().background, 1, 3) }
end

local function field(mode)
  return { StickMUD.theme.numbers(StickMUD.theme.color("field", mode)) }
end

local matchOn, matchOff = "Make the game window match: On", "Make the game window match: Off"

-- Mudlet ends without saving the profile, so its background is again the one that was saved. The settings file is as
-- this Mudlet left it.
local function crash(m, saved, ink)
  return window("settings", nil, { width = 1440, height = 900, bg = saved, ink = ink, files = m.files })
end

local function typed(m, text)
  m.type("sm_panel_help_filter", text)
  m.advance(1)
end

-- ---- Help -------------------------------------------------------------------------------------------------------

t.test("help: categories are closed at first, each opens its pages, and a page asks the game for it", function()
  local m = window("help")
  t.eq(words(m, "help"), { "Basic", "Character", "Combat", "Communication", "Deities", "Development", "Game",
    "Guilds", "Policies", "Races", "Tips and tricks", "Topics", "Training", "Weather", "Zoo" })
  press(m, "help", "Combat, closed")
  t.eq({ unpack(words(m, "help"), 3, 6) }, { "Combat", "Healing", "Kill", "Communication" })
  press(m, "help", "Healing")
  t.eq(sent(m), { "\\help healing" })
  t.eq(m.printed, { "help healing" })
  press(m, "help", "Combat, open")
  t.eq(#words(m, "help"), 15)
end)

t.test("help: a filter shows the matching pages under their categories, open, and its button brings all back", function()
  local m = window("help")
  typed(m, "heal")
  t.eq(words(m, "help"), { "Combat", "Healing", "Guilds", "Healers", "Tips and tricks", "Early healing" })
  typed(m, "SIX st")
  t.eq(words(m, "help"), { "Character", "Six stats" })
  typed(m, "races")
  t.eq(words(m, "help"), { "Races", "Half-elf" })
  typed(m, "<b>")
  t.eq(words(m, "help"), { "Nothing matches “<b>”." })
  press(m, "help", "Show every category")
  t.eq(#words(m, "help"), 15)
  t.eq(StickMUD.panels.defs.help.input.typed(), "")
end)

t.test("help: before the game has sent its list the panel says when it comes", function()
  local m = start()
  StickMUD.panels.open("help")
  m.advance(0)
  t.eq(words(m, "help"), { "Help topics arrive when you sign in." })
  t.ok(not m.widget("sm_panel_help_filter").visible)
  signIn(m)
  t.eq(#words(m, "help"), 15)
  press(m, "help", "Zoo, closed")
  m.disconnect()
  m.advance(0)
  t.eq(words(m, "help"), { "Help topics arrive when you sign in." })
  signIn(m)
  t.eq(#words(m, "help"), 15, "all closed again")
end)

t.test("help: a page that the game would not find by its name alone is asked for with its category", function()
  local m = window("help")
  local function command(page)
    typed(m, page)
    press(m, "help", (page:gsub("^%l", string.upper):gsub("_", " ")))
    return sent(m)[1]
  end
  t.eq(command("say_to"), "\\help say_to")
  t.eq(command("half-elf"), "\\help half-elf")
  t.eq(command("guild"), "\\help communication guild")
  t.eq(command("7"), "\\help topics 7")
  t.eq(command("all"), "\\help topics all")
  t.eq(command("melee"), "\\help melee")
  m.receive("Char.Guild.Help.List", { mage = { "Melee", "early_healing" } })
  t.eq(command("melee"), "\\help training melee", "the guild has a page of that name too")
  t.eq(command("early healing"), "\\help tips and tricks early healing")
end)

t.test("help: a page or category of a strange form is shown and sends nothing", function()
  local m = window("help")
  m.receive("Char.Help.List", { basic = { "bank;quit", "look\nquit", "<b>x</b>", "\\quit" }, ["a;b"] = { "bank" } })
  m.advance(0)
  typed(m, "a")
  typed(m, "b")
  t.has(all(m, "help"), "Bank;quit")
  t.has(all(m, "help"), "<b>x</b>")
  for _, label in ipairs(labels(m, "help")) do
    t.ok(not label.name:find("_row%d+$") or label.accessibleRole ~= "button", label.accessibleName)
  end
end)

t.test("help: a refresh neither changes what is typed nor takes the keyboard, with 200 pages", function()
  local m = window("help")
  local many = {}
  for i = 1, 200 do
    many[i] = string.format("page_%03d", i)
  end
  m.receive("Char.Help.List", { basic = many, combat = { "kill" } })
  m.click("sm_panel_help_filter")
  typed(m, "page 19")
  t.eq(#words(m, "help"), 13, "a heading, 019, 119 and 190 to 199")
  m.type("sm_panel_help_filter", "page 1")
  m.receive("Char.Help.List", { basic = many, combat = { "kill", "wimpy" } })
  m.advance(0)
  t.eq(StickMUD.panels.defs.help.input.typed(), "page 1")
  t.eq(m.keyboard(), "sm_panel_help_filter")
  m.advance(1)
  t.eq(#words(m, "help"), 120)
end)

-- ---- Sound ------------------------------------------------------------------------------------------------------

local kinds = { { "Talk", "comm" }, { "Combat", "combat" }, { "Fishing", "fishing" }, { "Your condition", "status" },
  { "Events", "event" }, { "Interface", "ui" }, { "World", "world" } }

t.test("sound: every button sends its command, and the player sees it", function()
  local m = window("sound")
  local wanted = {}
  for _, one in ipairs({ { "Sound on", "media on" }, { "Sound off", "media off" },
    { "Ambience on", "media ambience on" }, { "Ambience off", "media ambience off" } }) do
    press(m, "sound", one[1])
    wanted[#wanted + 1] = one[2]
  end
  for _, kind in ipairs(kinds) do
    press(m, "sound", kind[1] .. ": mute")
    press(m, "sound", kind[1] .. ": unmute")
    wanted[#wanted + 1] = "media mute " .. kind[2]
    wanted[#wanted + 1] = "media unmute " .. kind[2]
  end
  press(m, "sound", "All the sound commands")
  wanted[#wanted + 1] = "media"
  t.eq(m.printed, wanted)
  for i, command in ipairs(sent(m)) do
    t.eq(command, "\\" .. wanted[i])
  end
end)

t.test("sound: there is a row for each kind, and nothing that this game version does not offer", function()
  local m = window("sound")
  t.eq(words(m, "sound"), { "Nothing is playing.", "All sound", "Sound on", "Sound off", "Ambience", "Ambience on",
    "Ambience off", "Talk", "Mute", "Unmute", "Combat", "Mute", "Unmute", "Fishing", "Mute", "Unmute",
    "Your condition", "Mute", "Unmute", "Events", "Mute", "Unmute", "Interface", "Mute", "Unmute", "World", "Mute",
    "Unmute", "All the sound commands" })
end)

t.test("sound: a row says what was pressed last and when, and forgets it with the connection", function()
  local m = window("sound")
  t.eq(note(m, "sound", "combat"), nil)
  press(m, "sound", "Combat: mute")
  t.eq(note(m, "sound", "combat"), "Muted just now")
  t.eq(note(m, "sound", "comm"), nil)
  press(m, "sound", "Combat: mute")
  t.eq(note(m, "sound", "combat"), "Muted just now")
  t.eq(#sent(m), 2, "the game answers a second press itself")
  m.advance(200)
  t.eq(note(m, "sound", "combat"), "Muted 3 min ago")
  press(m, "sound", "Combat: unmute")
  t.eq(note(m, "sound", "combat"), "Unmuted just now")
  press(m, "sound", "Sound off")
  press(m, "sound", "Ambience on")
  t.eq({ note(m, "sound", "all"), note(m, "sound", "ambience") }, { "Turned off just now", "Turned on just now" })
  m.click("sm_rail_sound")
  m.advance(0)
  t.eq(note(m, "sound", "all"), "Turned on just now", "the speaker is the same switch")
  m.advance(7200)
  t.eq(note(m, "sound", "combat"), "Unmuted over an hour ago")
  m.disconnect()
  signIn(m)
  t.eq({ note(m, "sound", "combat"), note(m, "sound", "all") }, {})
end)

t.test("sound: the note of All sound follows a typed command too, and the corner does not", function()
  local m = window("sound")
  press(m, "sound", "Sound on")
  m.advance(120)
  m.enter("main", "media off")
  m.advance(0)
  t.eq(note(m, "sound", "all"), "Turned off just now")
  t.eq(m.widget("sm_rail_sound").tooltip, "Turn sound on. Right-click for more.")
  t.eq(StickMUD.typing.last, "media on")
  m.enter("main", "say media on")
  m.advance(0)
  t.eq(note(m, "sound", "all"), "Turned off just now")
end)

t.test("sound: a press that Mudlet would not send is not noted, and the game's window says why", function()
  local m = window("sound", nil, { width = 1440, height = 900, separator = "mute" })
  press(m, "sound", "Combat: mute")
  t.eq({ sent(m), note(m, "sound", "combat") }, { {} })
  t.has(m.main().text, "Not sent.")
  press(m, "sound", "Ambience on")
  t.eq(note(m, "sound", "ambience"), "Turned on just now")
end)

t.test("sound: it names what is playing, without folder or ending", function()
  local m = window("sound")
  local function first()
    return words(m, "sound")[1]
  end
  m.play({ type = "music", name = "ambience/forest.mp3", key = "a" })
  m.advance(0)
  t.eq(first(), "Playing: forest")
  m.play({ type = "sound", name = "night_birds.v2.wav", key = "b" })
  m.play({ type = "sound", name = "forest.mp3", key = "c" })
  m.advance(0)
  t.eq(first(), "Playing: forest, night birds.v2")
  for _, one in ipairs({ { "ambience/forest.mp3", "a", "music" }, { "night_birds.v2.wav", "b", "sound" },
    { "forest.mp3", "c", "sound" } }) do
    m.finish({ type = one[3], name = one[1], key = one[2] })
  end
  m.advance(0)
  t.eq(first(), "Nothing is playing.")
end)

t.test("sound: nothing can be pressed before the sign-in", function()
  local m = start()
  StickMUD.panels.open("sound")
  m.advance(0)
  local before = { "Nothing is playing.", "You can change the game's sound when you are signed in." }
  t.eq(words(m, "sound"), before)
  m.connect()
  m.advance(0)
  t.eq(words(m, "sound"), before)
  signIn(m)
  t.ok(find(m, "sound", "Sound on"))
end)

t.test("sound: the page in Settings is the same one", function()
  local m = window("sound")
  local drawer = words(m, "sound")
  press(m, "sound", "Fishing: mute")
  StickMUD.panels.open("settings")
  m.advance(0)
  m.click("sm_drawer_own_tab_sound")
  m.advance(0)
  t.eq(note(m, "settings", "fishing"), "Muted just now")
  press(m, "settings", "Fishing: unmute")
  t.eq(m.printed, { "media mute fishing", "media unmute fishing" })
  t.eq(note(m, "settings", "fishing"), "Unmuted just now")
  local page = words(m, "settings")
  table.remove(page, table.index_of(page, "Unmuted just now"))
  t.eq(page, drawer)
end)

-- ---- Support ----------------------------------------------------------------------------------------------------

t.test("support: the title, the two sentences, and the button that opens Patreon", function()
  local m = window("support")
  t.eq(StickMUD.panels.defs.support.title, "Support StickMUD")
  t.eq(m.widget("sm_rail_support").tooltip, "Support StickMUD")
  t.eq(words(m, "support"), {
    "StickMUD is free, and has been since 1991. Patrons pay for the server and the work that keeps the world growing.",
    "Support on Patreon", "https://www.patreon.com/stickmud",
  })
  t.eq(m.opened, {})
  press(m, "support", "Support on Patreon")
  t.eq(m.opened, { "https://www.patreon.com/stickmud" })
  t.eq(m.sent, {})
end)

t.test("no script says the word that means giving items to new players", function()
  local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."
  local listing = io.popen('grep -rnE "[Dd]onat" "' .. root .. '/src"')
  local found = listing:read("*a")
  listing:close()
  t.eq(found, "")
end)

-- ---- Settings ---------------------------------------------------------------------------------------------------

t.test("settings: its pages", function()
  local m = window("settings")
  local titles = {}
  for _, tab in ipairs((StickMUD.panels.defs.settings:tabs())) do
    titles[#titles + 1] = tab.title
  end
  t.eq(titles, { "Layout", "Channels", "Sound", "About" })
  for _, id in ipairs({ "layout", "channels", "sound", "about" }) do
    t.ok(m.widget("sm_drawer_own_tab_" .. id).visible, id)
  end
end)

t.test("settings: the layout's choices", function()
  local m = window("settings")
  press(m, "settings", "Layout: Full")
  t.eq({ get("mode"), StickMUD.layout.r.mode }, { "full", "full" })
  t.has(all(m, "settings"), "Two columns of panels stand beside the game.")
  t.has(all(m, "settings"), "Full has widths of its own.")
  press(m, "settings", "Layout: Balanced")
  press(m, "settings", "Column width: Wide")
  t.eq({ get("width"), StickMUD.layout.r.slots.sideTop.w }, { "wide", 460 })
  press(m, "settings", "Day or night: Day")
  t.eq({ get("theme"), StickMUD.theme.mode }, { "day", "day" })
  for _, one in ipairs({ { "Fire", "fire" }, { "Water", "water" }, { "Earth", "earth" }, { "Wind", "wind" },
    { "Spirit", "spirit" }, { "Gold", "or" } }) do
    press(m, "settings", "Accent color: " .. one[1])
    t.eq({ get("accent"), StickMUD.theme.accent }, { one[2], one[2] })
    t.ok(find(m, "settings", "Accent color: " .. one[1] .. ", chosen"))
  end
  press(m, "settings", "Accent color: Auto")
  t.eq(get("accent"), "auto")
end)

t.test("settings: Movement is on at first, is only about what this player sees, and is kept", function()
  local m = window("settings")
  t.eq(get("movement"), true)
  t.ok(find(m, "settings", "Movement: On, chosen"))
  t.has(all(m, "settings"), "Some players' cards have pictures and edges that move, a light that goes over the name, "
    .. "and a sweep when they open. With Off, none of it moves. This is only about what you see.")
  press(m, "settings", "Movement: Off")
  t.eq({ get("movement"), m.sent }, { false, {} })
  t.ok(find(m, "settings", "Movement: Off, chosen"))
  StickMUD.settings.flush()
  StickMUD.settings.load()
  t.eq(get("movement"), false)
end)

t.test("settings: the effects get a row of their own, which is off at first", function()
  local m = window("settings")
  t.ok(find(m, "settings", "Effects on their own row: Off, chosen"))
  press(m, "settings", "Effects on their own row: On")
  t.eq({ get("effectsRow"), StickMUD.layout.r.strip.row, m.sent }, { true, 34, {} })
  t.ok(find(m, "settings", "Effects on their own row: On, chosen"))
end)

t.test("settings: a layout that the window has no room for says so", function()
  local m = window("settings", nil, { width = 1000, height = 700 })
  press(m, "settings", "Layout: Full")
  t.has(all(m, "settings"), "The window is too small for Full.")
end)

t.test("settings: the page follows a layout and a theme that are changed elsewhere", function()
  local m = window("settings")
  m.enter("main", "gui layout full")
  m.advance(0)
  t.ok(find(m, "settings", "Layout: Full, chosen"))
  m.enter("main", "gui layout quiet")
  m.advance(0)
  t.ok(find(m, "settings", "Layout: Quiet, chosen"))
  t.eq(StickMUD.drawer.id, "settings")
  StickMUD.settings.set("theme", "day")
  m.advance(0)
  t.ok(find(m, "settings", "Day or night: Day, chosen"))
end)

local switched = { map = "Map", room = "Room", chat = "Chat", character = "Character", effects = "Effects",
  bag = "Bag", players = "Players", party = "Party", skills = "Skills", events = "Events", help = "Help" }

t.test("settings: a panel that is turned off is nowhere but in Settings, in every layout", function()
  for _, mode in ipairs({ "quiet", "balanced", "full" }) do
    local m = window("settings")
    m.enter("main", "gui layout " .. mode)
    m.advance(0)
    for id, title in pairs(switched) do
      press(m, "settings", title .. ": Hide")
      t.eq(get("hidden")[id], true)
      t.ok(find(m, "settings", title .. ": Hide, chosen"), title)
    end
    for id in pairs(switched) do
      local icon = m.widget("sm_rail_" .. id)
      t.ok(not (icon and icon.visible), mode .. ": the rail has " .. id)
      t.ok(not StickMUD.panels.isVisible(id), mode .. ": " .. id .. " is on screen")
    end
    for _, slot in ipairs({ "sideTop", "sideBottom", "secondTop", "secondBottom" }) do
      t.eq(StickMUD.panels.inSlot(slot), {})
    end
    for _, id in ipairs({ "sound", "support", "settings" }) do
      t.ok(m.widget("sm_rail_" .. id).visible, id)
    end
    for id, title in pairs(switched) do
      press(m, "settings", title .. ": Show")
      local icon = m.widget("sm_rail_" .. id)
      t.ok(id == "party" or icon and icon.visible, mode .. ": the rail lacks " .. id)
    end
    t.eq(get("hidden"), {})
    t.eq(StickMUD.panels.isVisible("map"), mode ~= "quiet")
  end
end)

t.test("settings: the panels that stay have no switch, and a file cannot hide them", function()
  local m = window("settings")
  for _, title in ipairs({ "Settings", "Support StickMUD", "Sound", "Watch" }) do
    t.eq(find(m, "settings", title .. ": Hide"), nil)
  end
  StickMUD.settings.set("hidden", { settings = true, support = true, sound = true })
  m.advance(0)
  for _, id in ipairs({ "sound", "support", "settings" }) do
    t.ok(m.widget("sm_rail_" .. id).visible, id)
  end
  t.ok(StickMUD.panels.isVisible("settings"))
end)

t.test("settings: Put back works for Help, which has no place in a column", function()
  local m = window("settings")
  press(m, "settings", "Help: Hide")
  t.ok(not m.widget("sm_rail_help").visible)
  StickMUD.panels.open("help")
  m.advance(0)
  m.click("sm_drawer_menu")
  m.click("sm_popup_item1")
  m.advance(0)
  t.eq(get("hidden"), {})
  t.ok(m.widget("sm_rail_help").visible)
end)

t.test("settings: the front panel of a column can be turned off", function()
  local m = window("settings")
  t.eq(StickMUD.panels.front("sideTop"), "map")
  press(m, "settings", "Map: Hide")
  t.eq(StickMUD.panels.front("sideTop"), "room")
  t.ok(StickMUD.panels.isVisible("room") and not StickMUD.panels.isVisible("map"))
end)

t.test("settings: the reset asks first, and says what it changes and what not", function()
  local m = window("settings")
  local changes = { mode = "full", width = "wide", theme = "day", accent = "fire", hidden = { bag = true },
    textSize = { chat = 18 }, matchGame = true, movement = false, effectsRow = true }
  for key, value in pairs(changes) do
    StickMUD.settings.set(key, value)
  end
  m.advance(0)
  press(m, "settings", "Reset the layout")
  t.eq(plain(m.widget("sm_popup_question").html), "Put the layout, panels, colors, movement, text sizes and chat "
    .. "choices back to how they came, and leave your channels and sounds as they are?")
  m.click("sm_popup_no")
  t.eq(get("mode"), "full")
  press(m, "settings", "Reset the layout")
  m.click("sm_popup_yes")
  m.advance(0)
  t.eq({ get("mode"), get("width"), get("theme"), get("accent"), get("hidden"), get("textSize"), get("matchGame"),
    get("movement"), get("effectsRow") }, { "balanced", "normal", "auto", "auto", {}, {}, false, true, false })
  t.ok(StickMUD.panels.isVisible("settings"))
  t.ok(find(m, "settings", "Layout: Balanced, chosen"))
  t.eq(m.sent, {})
end)

t.test("settings: a reset while a video plays leaves the video", function()
  local m = window("settings")
  local clip = { type = "video", name = "intro.mp4", key = "GUI.GameVideoLabel" }
  m.enter("main", "gui layout full")
  t.ok(m.play(clip))
  m.advance(0)
  press(m, "settings", "Reset the layout")
  m.click("sm_popup_yes")
  m.advance(0)
  t.ok(m.widget("GUI.GameVideoLabel").visible)
  m.finish(clip)
  m.advance(1)
  t.eq(StickMUD.panels.front("sideTop"), "map")
end)

t.test("settings: every choice is there after a restart", function()
  local m = window("settings")
  for _, choice in ipairs({ "Layout: Full", "Column width: Narrow", "Day or night: Day", "Accent color: Wind",
    "Bag: Hide", "Help: Hide" }) do
    press(m, "settings", choice)
  end
  StickMUD.app.stop()
  m = window("settings", nil, { width = 1440, height = 900, files = m.files })
  for _, choice in ipairs({ "Layout: Full", "Column width: Narrow", "Day or night: Day", "Accent color: Wind",
    "Bag: Hide", "Help: Hide" }) do
    t.ok(find(m, "settings", choice .. ", chosen"), choice)
  end
  t.eq({ StickMUD.layout.r.mode, StickMUD.theme.mode, StickMUD.theme.accent }, { "full", "day", "wind" })
  t.ok(not m.widget("sm_rail_help"))
end)

t.test("settings: a file with unknown, missing or impossible values still opens the page", function()
  local path = t.home .. "/StickMUD_Settings.lua"
  for _, data in ipairs({
    { version = 1, mode = "full", sky = "rain" },
    { version = 1, hidden = { bag = true, tent = true }, accent = "pink", matchGame = "yes" },
    { version = 2, mode = "holo" },
    { version = 1, matchGame = false, gameColors = { own = { "red", 2 } } },
    { version = 1, matchGame = true, gameColors = { bg = 7 } },
  }) do
    local m = window("settings", nil, { width = 1440, height = 900, files = { [path] = data } })
    t.ok(find(m, "settings", "Layout: " .. (data.mode == "full" and "Full" or "Balanced") .. ", chosen"))
  end
end)

t.test("settings: the corner shows the last command it sent, without the backslash", function()
  local m = window("settings", "channels")
  t.eq(corner(m), nil)
  press(m, "settings", "Turn the newbie channel on")
  t.eq(corner(m), "channel newbie on")
  m.click("sm_drawer_own_tab_sound")
  m.advance(0)
  press(m, "settings", "Your condition: unmute")
  t.eq(corner(m), "media unmute status")
  press(m, "settings", "All the sound commands")
  t.eq(corner(m), "media")
  m.disconnect()
  m.advance(0)
  t.eq(corner(m), nil)
end)

t.test("settings: a command that is longer than the corner is cut, not left out", function()
  local m = window("settings", "channels", { width = 1000, height = 700 })
  StickMUD.settings.set("width", "narrow")
  m.receive("Comm.Channel.List", { { name = ("long"):rep(12), caption = "Long" } })
  m.advance(0)
  press(m, "settings", "On")
  t.has(corner(m), "channel long")
  t.has(corner(m), "…")
end)

t.test("channels: a row for each, with what was pressed last, and no switch for one that the game keeps on", function()
  local m = window("settings", "channels")
  t.eq(words(m, "settings"), { "Auction", "On", "Off", "Auction notices (listen only)", "Broadcast",
    "StickMUD Broadcast channel (listen only, always on)", "Newbie", "On", "Off", "Newbie channel" })
  press(m, "settings", "Turn the newbie channel on")
  t.eq(note(m, "settings", "newbie"), "Newbie channel. Turned on just now")
  press(m, "settings", "Turn the newbie channel off")
  t.eq(note(m, "settings", "newbie"), "Newbie channel. Turned off just now")
  t.eq(sent(m), { "\\channel newbie on", "\\channel newbie off" })
  t.eq(note(m, "settings", "auction"), "Auction notices (listen only)")
end)

t.test("channels: one that appears while the page is open gets its row, and one that goes loses it", function()
  local m = window("settings", "channels")
  m.receive("Comm.Channel.List", { channels[3], { name = "mage", caption = "Mage guild" } })
  m.advance(0)
  t.eq(words(m, "settings"), { "Newbie", "On", "Off", "Newbie channel", "Mage", "On", "Off", "Mage guild" })
  press(m, "settings", "Turn the mage channel off")
  t.eq(sent(m), { "\\channel mage off" })
end)

t.test("channels: a name of a strange form gets no row, and without channels the page says when they come", function()
  local m = window("settings", "channels")
  m.receive("Comm.Channel.List", { { name = "a b", caption = "x" }, { name = "a;quit", caption = "y" },
    { name = "\\x", caption = "z" } })
  m.advance(0)
  t.eq(words(m, "settings"), { "Your channels arrive when you sign in." })
  m.disconnect()
  m.advance(0)
  t.eq(words(m, "settings"), { "Your channels arrive when you sign in." })
end)

t.test("about: version, credits, licenses and links", function()
  local m = window("settings", "about")
  local said = all(m, "settings")
  for _, part in ipairs({ "Version " .. StickMUD.app.version, "MIT License",
    "The race portraits, the realm scenes, the frames, the banners, the moving pictures and the themes belong to "
      .. "StickMUD Entertainment, LLC.",
    "The icons, with the mark and the signs of the five realms, are under the same license.", "Vollkorn",
    "Grenze Gotisch", "Commit Mono", "SIL Open Font License 1.1", "https://discord.gg/BduazjAKxR" }) do
    t.has(said, part)
  end
  t.ok(not said:find("website", 1, true))
  press(m, "settings", "Discord")
  t.eq(m.opened, { "https://discord.gg/BduazjAKxR" })
  press(m, "settings", "Support StickMUD")
  t.eq(StickMUD.drawer.id, "support")
  StickMUD.panels.open("settings")
  m.advance(0)
  t.ok(find(m, "settings", "Discord"), "the page that was open is open again")
  press(m, "settings", "Open the Help panel")
  t.eq(StickMUD.drawer.id, "help")
end)

-- ---- Make the game window match ---------------------------------------------------------------------------------

t.test("match: on takes the theme's background and saves the old one, off puts it back", function()
  local m = window("settings", nil, { width = 1440, height = 900, bg = { 10, 0, 30 } })
  t.eq(background(m), { 10, 0, 30 })
  press(m, "settings", "Make the game window match: On")
  t.eq(background(m), field("night"))
  t.eq({ getSelection("main") }, { "", 0, 0 }, "nothing stays marked in the game's window")
  press(m, "settings", "Make the game window match: Off")
  t.eq(background(m), { 10, 0, 30 })
  m.advance(61)
  t.eq(background(m), { 10, 0, 30 })
end)

-- The profile was saved while ours was in it.
local function matchedAndSaved()
  local m = window("settings", nil, { width = 1440, height = 900, bg = { 10, 0, 30 } })
  press(m, "settings", matchOn)
  m = crash(m, background(m))
  t.eq(background(m), field("night"))
  return m
end

local function onAndOff(m, own)
  t.eq({ background(m), get("matchGame") }, { own, false })
  press(m, "settings", matchOn)
  t.eq(background(m), field("night"))
  press(m, "settings", matchOff)
  t.eq(background(m), own)
end

t.test("match: the player's color is not lost when Mudlet ends without saving the profile after Off", function()
  local m = matchedAndSaved()
  press(m, "settings", matchOff)
  t.eq(background(m), { 10, 0, 30 })
  onAndOff(crash(m, field("night")), { 10, 0, 30 })
end)

t.test("match: nor after a reset", function()
  local m = matchedAndSaved()
  press(m, "settings", "Reset the layout")
  m.click("sm_popup_yes")
  m.advance(0)
  t.eq(background(m), { 10, 0, 30 })
  onAndOff(crash(m, field("night")), { 10, 0, 30 })
end)

t.test("match: nor one that the player picked by hand while it was on", function()
  local m = matchedAndSaved()
  setBackgroundColor("main", 60, 0, 0)
  m.advance(31)
  t.eq({ background(m), get("matchGame") }, { { 60, 0, 0 }, false })
  onAndOff(crash(m, field("night")), { 60, 0, 0 })
end)

t.test("match: nor when On and Off follow each other after such an end", function()
  local m = matchedAndSaved()
  press(m, "settings", matchOff)
  m = crash(m, field("night"))
  press(m, "settings", matchOn)
  m = crash(m, field("night"))
  t.eq(background(m), field("night"))
  press(m, "settings", matchOff)
  t.eq(background(m), { 10, 0, 30 })
end)

t.test("match: after Off a color that the player picks is theirs, and the next On and Off give it back", function()
  local m = matchedAndSaved()
  press(m, "settings", matchOff)
  setBackgroundColor("main", 0, 60, 0)
  m.advance(61)
  t.eq({ background(m), get("matchGame") }, { { 0, 60, 0 }, false })
  press(m, "settings", matchOn)
  m.advance(31)
  t.eq({ background(m), get("matchGame") }, { field("night"), true })
  press(m, "settings", matchOff)
  t.eq(background(m), { 0, 60, 0 })
  m = crash(m, { 0, 60, 0 })
  t.eq(background(m), { 0, 60, 0 })
  -- Also one that is by chance ours.
  setBackgroundColor("main", unpack(field("night")))
  m.advance(61)
  t.eq(background(m), field("night"))
end)

t.test("match: a color that is by chance ours, picked after Off, is there after a restart too", function()
  local m = matchedAndSaved()
  press(m, "settings", matchOff)
  setBackgroundColor("main", unpack(field("night")))
  m.advance(31)
  m = crash(m, field("night"))
  t.eq({ background(m), get("matchGame") }, { field("night"), false })
end)

t.test("match: after Off a new color is not lost when Mudlet ends without saving the profile", function()
  local m = matchedAndSaved()
  press(m, "settings", matchOff)
  setBackgroundColor("main", 0, 60, 0)
  m.advance(31)
  onAndOff(crash(m, field("night")), { 0, 60, 0 })
end)

t.test("match: a color picked while the GUI was gone is the player's own when it comes back", function()
  local m = matchedAndSaved()
  StickMUD.app.stop()
  setBackgroundColor("main", 0, 60, 0)
  m.start()
  m.advance(0)
  t.eq({ background(m), get("matchGame") }, { field("night"), true })
  StickMUD.app.stop()
  t.eq(background(m), { 0, 60, 0 })
end)

t.test("match: a color picked just before Mudlet closed is a choice too", function()
  local m = matchedAndSaved()
  setBackgroundColor("main", 60, 0, 0)
  onAndOff(crash(m, { 60, 0, 0 }), { 60, 0, 0 })
end)

t.test("match: any color but the last one of ours is a choice, also the player's old one", function()
  for _, picked in ipairs({ { 10, 0, 30 }, { 231, 233, 230 } }) do
    local m = window("settings", nil, { width = 1440, height = 900, bg = { 10, 0, 30 } })
    press(m, "settings", matchOn)
    setBackgroundColor("main", unpack(picked))
    m.advance(61)
    t.eq({ background(m), get("matchGame") }, { picked, false })
  end
end)

t.test("match: a text color that is changed later is seen, also while the window matches", function()
  local m = window("settings", nil, { width = 1440, height = 900, bg = { 10, 0, 30 } })
  press(m, "settings", matchOn)
  m.setInk(90, 90, 90)
  m.advance(31)
  t.eq({ background(m), get("matchGame") }, { { 10, 0, 30 }, true })
  t.has(all(m, "settings"), "Your background stays for now")
end)

t.test("match: while no line shows the text color the page says that it waits", function()
  local m = window("settings", nil, { width = 1440, height = 900, gameLines = { false, false } })
  local waits = "This waits for more text from the game"
  t.ok(not all(m, "settings"):find(waits, 1, true))
  press(m, "settings", matchOn)
  t.has(all(m, "settings"), waits)
  t.eq({ background(m), get("matchGame") }, { { 0, 0, 0 }, true })
  m.setLines(false, true, false)
  m.advance(31)
  t.eq(background(m), field("night"))
  t.ok(not all(m, "settings"):find(waits, 1, true))
  m.setLines(false)
  m.advance(31)
  t.eq(background(m), field("night"), "the color it has read once still counts")
  t.ok(not all(m, "settings"):find(waits, 1, true))
end)

t.test("match: when the saved choices could not be read the background stays, and the page says why", function()
  local path = t.home .. "/StickMUD_Settings.lua"
  local m = t.mudlet{ width = 1440, height = 900, bg = { 10, 0, 30 }, files = { [path] = { version = 1 } } }
  m.unreadable[path] = true
  m.start()
  signIn(m)
  StickMUD.panels.open("settings")
  m.advance(0)
  local why = "Your background stays as it is"
  t.ok(not all(m, "settings"):find(why, 1, true))
  press(m, "settings", matchOn)
  t.has(all(m, "settings"), why)
  t.eq({ background(m), get("matchGame") }, { { 10, 0, 30 }, true })
  press(m, "settings", matchOff)
  t.ok(not all(m, "settings"):find(why, 1, true))
end)

t.test("match: while the choices cannot be saved the background stays, and the page says why", function()
  local m = window("settings", nil, { width = 1440, height = 900, bg = { 10, 0, 30 } })
  local save, why = table.save, "could not save your choices"
  table.save = function() return nil, "No space left on device" end
  press(m, "settings", matchOn)
  t.has(all(m, "settings"), why)
  t.eq({ background(m), get("matchGame") }, { { 10, 0, 30 }, true })
  table.save = save
  m.advance(60)
  t.eq(background(m), field("night"))
  t.ok(not all(m, "settings"):find(why, 1, true))
  table.save = function() return nil, "No space left on device" end
  press(m, "settings", matchOff)
  t.eq(background(m), { 10, 0, 30 }, "to give it back needs nothing saved")
end)

t.test("match: a script's cursor and what it has selected in the game's window stay", function()
  local m = window("settings", nil, { width = 1440, height = 900, gameLines = { true, false, true, true } })
  moveCursor("main", 7, 1)
  selectSection("main", 2, 5)
  StickMUD.settings.set("matchGame", true)
  t.eq(background(m), field("night"))
  t.eq({ getColumnNumber("main"), getLineNumber("main") }, { 7, 1 })
  t.eq({ getSelection("main") }, { "5 letters of line 1", 2, 5 })
  -- Mudlet does not tell in which line it is, and to select another text would be worse than none.
  moveCursor("main", 0, 3)
  m.advance(31)
  t.eq({ getSelection("main") }, { "", 0, 0 })
  t.eq({ getColumnNumber("main"), getLineNumber("main") }, { 0, 3 })
end)

t.test("match: the old color is on disk before the window changes", function()
  local m = window("settings")
  local before
  local set = setBackgroundColor
  function setBackgroundColor(...)
    before = before or {}
    table.load(StickMUD.settings.path(), before)
    return set(...)
  end
  press(m, "settings", "Make the game window match: On")
  t.eq(before.gameColors.own, { 0, 0, 0, 255 })
end)

t.test("match: a background that the player changed since stays, and ends the matching", function()
  local m = window("settings")
  press(m, "settings", "Make the game window match: On")
  setBackgroundColor("main", 60, 0, 0)
  press(m, "settings", "Make the game window match: Off")
  t.eq(background(m), { 60, 0, 0 })
  press(m, "settings", "Make the game window match: On")
  setBackgroundColor("main", 0, 60, 0)
  m.advance(31)
  t.eq({ background(m), get("matchGame") }, { { 0, 60, 0 }, false })
  t.ok(find(m, "settings", "Make the game window match: Off, chosen"))
end)

t.test("match: it follows day and night, as long as the game's text can be read there", function()
  local m = window("settings", nil, { width = 1440, height = 900, bg = { 255, 255, 255 }, ink = { 0, 0, 0 } })
  press(m, "settings", "Make the game window match: On")
  t.eq(background(m), field("day"))
  m.setInk(120, 120, 120)
  press(m, "settings", "Day or night: Night")
  t.eq(background(m), { 255, 255, 255 }, "this text is too faint on both, so the player's own comes back")
  t.has(all(m, "settings"), "Your background stays for now")
  m.setInk(200, 200, 200)
  m.advance(31)
  t.eq(background(m), field("night"))
  t.ok(not all(m, "settings"):find("stays for now", 1, true))
end)

t.test("match: the usual light text keeps the player's own background by day", function()
  local m = window("settings")
  press(m, "settings", "Make the game window match: On")
  press(m, "settings", "Day or night: Day")
  t.eq(background(m), { 0, 0, 0 })
  t.has(all(m, "settings"), "the game's text would be too faint on this one")
  press(m, "settings", "Day or night: Night")
  t.eq(background(m), field("night"))
  press(m, "settings", "Make the game window match: Off")
  t.eq(background(m), { 0, 0, 0 })
end)

t.test("match: Auto goes by the player's own background, not by ours", function()
  local grey = { 110, 90, 90 }
  local m = window("settings", nil, { width = 1440, height = 900, bg = { 250, 250, 250 }, ink = { 0, 0, 0 } })
  t.eq(StickMUD.theme.mode, "day")
  press(m, "settings", "Day or night: Night")
  m.setInk(200, 200, 200)
  press(m, "settings", matchOn)
  t.eq(background(m), field("night"))
  m.setInk(unpack(grey))
  press(m, "settings", "Day or night: Auto")
  t.eq({ StickMUD.theme.mode, background(m) }, { "day", field("day") })
  -- Also at a start, with ours for the night still in the profile.
  m = crash(m, field("night"), grey)
  t.eq({ StickMUD.theme.mode, background(m) }, { "day", field("day") })
end)

t.test("match: the plain text color is looked for among the last lines, and without any nothing changes", function()
  local m = window("settings", nil, { width = 1440, height = 900, gameLines = { true, false, false } })
  press(m, "settings", "Make the game window match: On")
  t.eq(background(m), field("night"))
  m = window("settings", nil, { width = 1440, height = 900, gameLines = { false, false } })
  press(m, "settings", "Make the game window match: On")
  t.eq({ background(m), get("matchGame") }, { { 0, 0, 0 }, true })
end)

t.test("match: over a restart of Mudlet and an update the player's own color is known", function()
  local m = window("settings", nil, { width = 1440, height = 900, bg = { 10, 0, 30 } })
  press(m, "settings", "Make the game window match: On")
  StickMUD.settings.flush()
  -- Mudlet closes without stopping a package, and saves the background with the profile.
  local files, ours = m.files, background(m)
  m = window("settings", nil, { width = 1440, height = 900, bg = ours, files = files })
  t.eq(background(m), field("night"))
  t.ok(find(m, "settings", "Make the game window match: On, chosen"))
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(background(m), { 10, 0, 30 }, "an uninstall gives it back")
  m.loadScripts()
  m.raise("sysInstallPackage", "StickMUD", "/x")
  m.advance(0)
  t.eq(background(m), field("night"))
  StickMUD.settings.set("matchGame", false)
  t.eq(background(m), { 10, 0, 30 })
end)

t.test("match: a Mudlet that ended before it saved the profile starts with either color", function()
  local path = t.home .. "/StickMUD_Settings.lua"
  local file = { version = 1, matchGame = true, gameColors = { own = { 10, 0, 30, 255 } } }
  t.mudlet{}
  for _, saved in ipairs({ { 10, 0, 30 }, field("day"), field("night") }) do
    local m = window("settings", nil, { width = 1440, height = 900, bg = saved, files = { [path] = file } })
    t.eq(background(m), field("night"))
    press(m, "settings", "Make the game window match: Off")
    t.eq(background(m), { 10, 0, 30 })
  end
end)

t.test("match: a reset while it is on puts the player's background back", function()
  local m = window("settings", nil, { width = 1440, height = 900, bg = { 10, 0, 30 } })
  press(m, "settings", "Make the game window match: On")
  press(m, "settings", "Reset the layout")
  m.click("sm_popup_yes")
  m.advance(0)
  t.eq({ background(m), get("matchGame") }, { { 10, 0, 30 }, false })
end)

t.test("match: a reset leaves a background that the player chose a moment ago", function()
  local m = window("settings")
  press(m, "settings", "Make the game window match: On")
  press(m, "settings", "Reset the layout")
  setBackgroundColor("main", 60, 0, 0)
  m.click("sm_popup_yes")
  m.advance(31)
  t.eq({ background(m), get("matchGame") }, { { 60, 0, 0 }, false })
end)

t.test("match: without the player's wish the window's color is never set", function()
  local set = 0
  local m = start()
  local real = setBackgroundColor
  function setBackgroundColor(name, ...)
    set = set + (name == "main" and 1 or 0)
    return real(name, ...)
  end
  signIn(m)
  StickMUD.panels.open("settings")
  m.advance(0)
  press(m, "settings", "Day or night: Day")
  press(m, "settings", "Reset the layout")
  m.click("sm_popup_yes")
  m.advance(61)
  StickMUD.app.stop()
  t.eq(set, 0)
end)

t.test("the words on the banner button have the same room at both sides at each text size", function()
  local m = window("support")
  for size = 10, 24 do
    StickMUD.settings.set("textSize", { support = size })
    m.advance(0)
    local name = "sm_panel_support_form_page_patreon"
    local button, notch = m.widget(name), m.widget(name .. "_notch")
    t.eq(button.w - notch.w - StickMUD.parts.width("<b>Support on Patreon</b>", size), 24, size)
  end
end)

-- ---- Room for it all --------------------------------------------------------------------------------------------

t.test("about: the longest text is whole in the smallest window, with the largest text", function()
  local m = window("settings", "about", { width = 800, height = 600 })
  StickMUD.settings.set("width", "narrow")
  StickMUD.settings.set("textSize", { settings = 24 })
  m.advance(0)
  local label, count = m.widget("sm_panel_settings_about_page_art"), 0
  for line in (label.html:match("^<div[^>]*>(.*)</div>$") .. "<br>"):gmatch("(.-)<br/?>") do
    count = count + 1
    t.ok(StickMUD.parts.width(line, 24) <= label.w, line)
  end
  t.ok(count > 5 and count * 24 * 1.5 <= label.h, count .. " lines in " .. label.h)
  t.has(plain(label.html), "LLC first.")
  local _, sideways = m.scrolls("sm_panel_settings_about_page")
  t.ok(not sideways, "it moves sideways")
end)

t.test("everything has a name and stays inside, narrow and wide, with large text, by day and by night", function()
  local m = window("settings", nil, { width = 1000, height = 700 })
  for _, width in ipairs({ "narrow", "wide" }) do
    for _, size in ipairs({ 14, 20 }) do
      for _, mode in ipairs({ "day", "night" }) do
        StickMUD.settings.set("width", width)
        StickMUD.settings.set("textSize", { settings = size, sound = size, support = size, help = size })
        StickMUD.settings.set("theme", mode)
        for _, page in ipairs({ "layout", "channels", "sound", "about", "drawer sound", "drawer support" }) do
          local id = page:match("^drawer (.*)") or "settings"
          if StickMUD.drawer.id ~= id then
            StickMUD.panels.open(id)
          end
          m.advance(0)
          if id == "settings" then
            -- A tab without room is in the menu at the end of the row.
            local tab = m.widget("sm_drawer_own_tab_" .. page)
            if not (tab and tab.visible) then
              m.click("sm_drawer_own_more")
              tab = m.widget("sm_popup_item1")
              t.eq(tab.accessibleName, "About")
            end
            m.click(tab.name)
            m.advance(0)
          end
          local _, sideways = m.scrolls(string.format("sm_panel_%s_%s_page", id, id == "settings" and page or "form"))
          t.ok(not sideways, string.format("%s, %s, %d: it moves sideways", page, width, size))
          local r = StickMUD.layout.r.drawer
          local shown = labels(m, id)
          t.ok(#shown > 2, page)
          -- Where the content scrolls, the bar takes 12 pixels, and nothing stands close to it.
          local right = r.x + r.w - 18
          for i, label in ipairs(shown) do
            local where = string.format("%s, %s, %d: %s", page, width, size, label.name)
            t.ok(label.x >= r.x and label.x + label.w <= right, where .. " leaves the drawer")
            local drawn = tonumber((label.html or ""):match("font%-size: (%d+)px"))
            t.ok(label.words == "" or drawn == size or drawn == math.floor(size * 1.35), where .. " has another size")
            t.ok(label.accessibleRole ~= "button" or (label.accessibleName or "") ~= "", where .. " has no name")
            for j = i + 1, #shown do
              local other = shown[j]
              local inside = other.name:find(label.name, 1, true) or label.name:find(other.name, 1, true)
              t.ok(inside or label.words == "" or other.words == "" or label.x + label.w <= other.x + 1
                or other.x + other.w <= label.x + 1 or label.y + label.h <= other.y + 1
                or other.y + other.h <= label.y + 1, where .. " lies over " .. other.name)
            end
          end
        end
      end
    end
  end
end)

t.test("the sounds are rows with what each button says and sends", function()
  local m = start()
  signIn(m)
  local rows, ids = StickMUD.choices.sounds(), {}
  for i, row in ipairs(rows) do
    ids[i] = row.id
  end
  t.eq(ids, { "all", "ambience", "comm", "combat", "fishing", "status", "event", "ui", "world" })
  t.eq(rows[1].picks[2], { id = "off", text = "Sound off", tip = "Turn all sound off", command = "media off",
    word = "Turned off" })
  t.eq(rows[3].picks[1], { id = "comm_mute", text = "Mute", tip = "Talk: mute", command = "media mute comm",
    word = "Muted" })
  t.eq(rows[3].note, nil)
  StickMUD.choices.press(rows[3], rows[3].picks[1])
  t.eq(StickMUD.choices.sounds()[3].note, "Muted just now")
end)

t.test("the channels are rows, and one that the game keeps on has no buttons", function()
  local m = start()
  signIn(m)
  m.receive("Comm.Channel.List", { { name = "chat", caption = "Chat for all", command = "chat" },
    { name = "broadcast", caption = "News (listen only, always on)", command = "broadcast" },
    { name = "no good", caption = "No", command = "no" } })
  local rows = StickMUD.choices.channels()
  t.eq({ #rows, rows[1].title, rows[1].note, rows[1].picks[2].command },
    { 2, "Chat", "Chat for all", "channel chat off" })
  t.eq(rows[2].picks, {})
  StickMUD.choices.press(rows[1], rows[1].picks[2])
  t.eq(StickMUD.choices.channels()[1].note, "Chat for all. Turned off just now")
end)
