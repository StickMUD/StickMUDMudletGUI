local t = require("harness")
local fixtures = require("fixtures")
local old134 = require("old134")

local restartLine = "The old StickMUD GUI left something on the screen. Restart Mudlet once to clear it."

local function named(m, pattern)
  local list = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.name:find(pattern) then
      list[#list + 1] = widget.name
    end
  end
  return list
end

-- What is 134's on the screen: every widget that is not ours.
local function old(m)
  local list = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.w > 0 and not widget.name:find("^sm_") and widget.name ~= "GUI.GameVideoLabel" then
      list[#list + 1] = widget.name
    end
  end
  return list
end

local function count(text, words)
  return select(2, text:gsub(words:gsub("%p", "%%%0"), ""))
end

-- The game offers the package in a running Mudlet: the old one goes, the new scripts run, then the events come, in
-- this order in 5.1.2, which raises the first one at once and the second on the next tick. meanwhile() is what happens
-- until the new package has arrived.
local function offer(m, meanwhile)
  m.raise("sysUninstallPackage", "StickMUD")
  if meanwhile then
    meanwhile()
  end
  m.loadScripts()
  m.raise("sysServerGuiInstalled", "StickMUD")
  m.raise("sysInstallPackage", "StickMUD", "/x")
  m.advance(0)
end

-- A Mudlet in which 134 runs. The package that the harness loaded is put away first.
local function with134(options, about)
  local m = t.mudlet(options)
  m.raise("sysUninstallPackage", "StickMUD")
  return m, old134(m, about)
end

local function listen(m)
  local raised = {}
  registerAnonymousEventHandler("sysServerGuiInstalled", function(_, name) raised[#raised + 1] = name end)
  return raised
end

-- ---- What 134 leaves --------------------------------------------------------------------------------------------

t.test("an upgrade in a running Mudlet leaves nothing of 134 on the screen", function()
  local m = with134()
  t.ok(#old(m) > 200, "the stand-in for 134 is not there")
  GUI.MyThing = Geyser.Label:new({ name = "GUI.MyThing", x = 5, y = 5, width = 50, height = 20 })
  GUI.myNotes = { "mine" }
  offer(m)
  t.eq(old(m), { "GUI.MyThing" })
  t.eq(named(m, "^GUI%.[^M]"), { "GUI.GameVideoLabel" })
  t.eq(named(m, "^Chat"), {})
  t.eq(m.widget("GUI.GameVideoLabel").visible, false)
  t.ok(m.widget("sm_rail").visible)
  m.advance(5)
  local kept = {}
  for key in pairs(GUI) do
    kept[#kept + 1] = key
  end
  table.sort(kept)
  t.eq(kept, { "MyThing", "myNotes" })
end)

t.test("without anything of the player's the global GUI stays, and is empty", function()
  local m = with134()
  offer(m)
  m.advance(5)
  t.eq(type(GUI), "table")
  t.eq(next(GUI), nil)
end)

t.test("widgets of 134 that hang on a version before it go too", function()
  local m, before = with134()
  local list, container = GUI.CharEventsListLabel, before.all["GUI.EventsScrollBox"]
  -- An upgrade from 133 in the same session makes the panels again and keeps what was already there.
  for _, key in ipairs({ "Top", "Bottom", "Middle", "Right" }) do
    GUI[key].container:remove(GUI[key])
    GUI[key] = nil
  end
  GUI.Right = Geyser.Label:new({ name = "GUI.Right", x = 0, y = 0, width = 10, height = 10 })
  t.ok(list.container == container)
  offer(m)
  for _, name in ipairs({ "GUI.CharEventsListLabel", "GUI.BoxHealth", "GUI.AbilityGauge1_back", "GUI.GamePlayersRow_1",
    "GUI.HelpTopicLabel_1_1", "GUI.PlayerDetailPopup", "GUI.Right" }) do
    t.ok(not m.widget(name), name)
  end
end)

t.test("none of 134's handlers and timers runs on", function()
  local m, before = with134()
  offer(m)
  local borders = m.borders()
  for i = #before.ran, 1, -1 do
    before.ran[i] = nil
  end
  m.raise("sysProtocolEnabled", "GMCP")
  m.raise("sysMapDownloadEvent")
  m.raise("sysMediaStarted", "a.mp3", "/a.mp3", "music", "", "")
  m.raise("sysMediaFinished", "a.mp3", "/a.mp3", "music", "", "")
  m.raise("sysWindowMousePressEvent", 1, 1)
  for _, message in ipairs({ "Char.Events.Session", "Game.Events.Active", "Game.Events.Upcoming", "Game.Events.Start",
    "Game.Events.End" }) do
    m.receive(message, fixtures[message] or {})
  end
  m.advance(60)
  t.eq(before.ran, {})
  t.eq(m.borders(), borders)
  m.resize(1300, 800)
  t.eq({ m.borders().top, m.borders().left }, { 0, 0 })
  t.eq(m.borders().bottom, StickMUD.layout.r.borders.bottom)
  for _, name in ipairs({ "gmcpProtocolHandlerId", "mapDownloadHandlerId", "sysMediaStartedHandlerId",
    "sysMediaFinishedHandlerId", "eventsCountdownTimer" }) do
    t.eq(_G[name], nil, name)
  end
end)

t.test("a 134 that was loaded only just now does not build its map or read its data later", function()
  local m, before = with134({}, { fresh = true })
  offer(m)
  m.advance(5)
  t.eq(before.ran, {})
  t.ok(not m.widget("GUI.MapperConsole"))
  t.eq(next(GUI), nil)
  t.ok(m.widget("sm_panel_map").visible)
end)

-- What 134 has registered itself, and its timers, go on without its package. A second after its start it makes its map.
t.test("a slow download of the new package changes nothing, with the old one's timers and handlers still going", function()
  for _, case in ipairs({ { 2.5 }, { 6 }, { 2.5, true }, { 6, true } }) do
    local gap, fresh = unpack(case)
    local note = gap .. (fresh and " s after a start" or " s")
    local m, before = with134({}, { fresh = fresh })
    m.receive("Char.Vitals", fixtures["Char.Vitals"])
    offer(m, function()
      m.advance(gap / 2)
      for _, message in ipairs({ "Char.Vitals", "Room.Info", "Char.Events.Session", "Game.Events.Active", "Group" }) do
        m.receive(message, fixtures[message])
      end
      m.resize(1300, 800)
      t.eq(m.borders().top, 40, "134 has answered the new size")
      m.advance(gap / 2)
      t.ok(#before.ran > 0)
    end)
    for i = #before.ran, 1, -1 do
      before.ran[i] = nil
    end
    t.eq(old(m), {}, note)
    local own = StickMUD.settings.get("own")
    t.eq({ own.right, own.bottom }, { 0, 0 }, note)
    t.eq({ m.borders().top, m.borders().right }, { 0, StickMUD.layout.r.borders.right }, note)
    m.receive("Char.Name", fixtures["Char.Name"])
    m.receive("Char.Vitals", t.copy(fixtures["Char.Vitals"], { hp = 44 }))
    m.receive("Char.Events.Session", fixtures["Char.Events.Session"])
    m.resize(1440, 900)
    m.advance(10)
    t.has(m.widget("sm_strip_health_value").text, "44 / 60")
    t.ok(m.widget("sm_panel_map").visible, note)
    t.eq({ before.ran, old(m), next(GUI) }, { {}, {} }, note)
    t.eq({ m.borders().top, m.borders().bottom }, { 0, 54 }, note)
    t.eq(count(m.main().text, restartLine), 0, note)
    m.raise("sysUninstallPackage", "StickMUD")
    t.eq(m.borders(), { top = 0, right = 0, bottom = 0, left = 0 }, note)
  end
end)

t.test("the borders that 134 set are not taken for the player's", function()
  local m = with134()
  offer(m)
  t.eq(StickMUD.settings.get("own").right, 0)
  t.eq(StickMUD.settings.get("own").bottom, 0)
  t.eq({ m.borders().top, m.borders().right }, { 0, StickMUD.layout.r.borders.right })
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(m.borders(), { top = 0, right = 0, bottom = 0, left = 0 })
end)

local none = { top = 0, right = 0, bottom = 0, left = 0 }

t.test("the borders of every older version go at once, and stay away after an uninstall", function()
  for _, version in ipairs({ 134, 118, 113, 91, 65 }) do
    local m = with134({}, { version = version })
    t.ok(m.borders().top == 45 and m.borders().right == 662)
    offer(m)
    t.eq(m.borders(), { top = 0, right = 434, bottom = 54, left = 0 }, version)
    t.eq(old(m), {}, version)
    m.raise("sysUninstallPackage", "StickMUD")
    t.eq(m.borders(), none, version)
  end
end)

local onlyBefore119 = { "Left", "GroupConsole", "InfoConsole", "SessionConsole", "TrainingConsole" }

t.test("a player's own widget with a name that only versions before 119 had stays at an upgrade from 119 on", function()
  for _, version in ipairs({ 134, 119 }) do
    local m = with134({}, { version = version })
    local mine = {}
    for i, name in ipairs(onlyBefore119) do
      mine[i] = "GUI." .. name
      GUI[name] = Geyser.Label:new({ name = mine[i], x = 0, y = 0, width = 50, height = 50 })
    end
    offer(m)
    for i, name in ipairs(onlyBefore119) do
      t.ok(m.widget(mine[i]) and GUI[name], mine[i] .. " is gone, from " .. version)
    end
    t.eq(#old(m), #mine, version)
  end
end)

t.test("the same names go when an older version made them", function()
  for name, version in pairs({ Left = 113, GroupConsole = 74, InfoConsole = 73, SessionConsole = 59,
    TrainingConsole = 59 }) do
    local m = with134({}, { version = version })
    t.ok(m.widget("GUI." .. name), name)
    offer(m)
    t.eq({ m.widget("GUI." .. name), GUI[name] }, {}, name)
    t.eq(old(m), {}, name)
  end
end)

t.test("a player's own GUI is not an old version's, also with the scroll bars' style from the forum", function()
  local m = t.mudlet{}
  GUI = { Right = Geyser.Label:new({ name = "GUI.Right", x = 0, y = 0, width = 50, height = 50 }), ScrollStyle = 1 }
  setBorderSizes(7, 0, 0, 0)
  t.eq(StickMUD.cleanup134.run(), 0)
  t.eq({ GUI.ScrollStyle, m.borders().top }, { 1, 7 })
  t.ok(m.widget("GUI.Right"))
  GUI.ScrollStyle = nil
  function on_content_box_press() end
  t.eq(StickMUD.cleanup134.run(), 0)
  t.ok(m.widget("GUI.Right"))
end)

t.test("the video that 134 showed is stopped", function()
  local m = with134()
  nextContentBox = "BoxVideo"
  m.play({ name = "steps.mp4", type = "video", key = "GUI.GameVideoLabel" })
  m.files[m.home .. "/media"] = "steps.mp4"
  offer(m)
  t.eq(m.calls.purgeMediaCache, 1)
end)

t.test("no restart line comes when every panel of 134 is gone, whatever else it leaves", function()
  local m = with134()
  t.ok(GUI.ScrollStyle)
  offer(m)
  m.advance(5)
  t.eq(old(m), {})
  t.eq(count(m.main().text, restartLine), 0)
end)

t.test("the restart line comes once, when a panel of 134 would not go", function()
  local m = with134()
  GUI.BoxGold.delete = function() error("stuck", 0) end
  offer(m)
  t.eq(count(m.main().text, restartLine), 1)
  m.advance(3)
  GUI.Right = Geyser.Label:new({ name = "GUI.Right", x = 0, y = 0, width = 50, height = 50 })
  offer(m)
  m.start()
  t.ok(m.widget("GUI.Right"), "the player's panel, made after the upgrade")
  t.eq(count(m.main().text, restartLine), 1)
end)

t.test("what a widget of 134 says when it would not go is in the Errors view", function()
  local m = with134()
  GUI.BoxGold.delete = function() error("stuck", 0) end
  offer(m)
  t.has(table.concat(m.debug, "\n"), "GUI.BoxGold: stuck")
end)

t.test("cleaning up counts the widgets that would not go", function()
  local m = with134()
  t.ok(StickMUD == nil)
  m.loadScripts()
  GUI.BoxGold.delete = function() error("stuck", 0) end
  -- What it is in cannot go either.
  t.ok(StickMUD.cleanup134.run() > 1)
  t.eq(old(m), {})
  t.eq(named(m, "^GUI%.Box"), { "GUI.BoxGold" })
  t.eq(StickMUD.cleanup134.run(), 0)
end)

t.test("a Mudlet older than 5.1 gets an empty window and is told why, and 134's files wait for a newer one", function()
  local prefs = t.home .. "/Content_Preferences.lua"
  local m = with134({ files = { [prefs] = { ["GUI.ChatAllConsole"] = { fontSize = 18 } } } })
  for _, name in ipairs({ "setAccessibleName", "setAccessibleRole", "setLiveRegion" }) do
    Geyser.Label[name] = nil
  end
  getMudletVersion = function() return "5.0.2" end
  offer(m)
  t.eq(m.takeErrors(), {})
  t.eq(old(m), {})
  t.eq(named(m, "^sm_"), {})
  t.eq(m.borders(), { top = 0, right = 0, bottom = 0, left = 0 })
  t.eq(count(m.main().text, "This StickMUD GUI needs Mudlet 5.1 or newer, and this is Mudlet 5.0.2."), 1)
  t.ok(m.files[prefs])
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(m.takeErrors(), {})
end)

t.test("a phone with a Mudlet older than 5.1 is told so, and gets no vitals bar", function()
  local m = t.mudlet{ os = "android", width = 400, height = 760 }
  for _, name in ipairs({ "setAccessibleName", "setAccessibleRole", "setLiveRegion" }) do
    Geyser.Label[name] = nil
  end
  getMudletVersion = function() return "5.0.2" end
  offer(m)
  t.eq(m.takeErrors(), {})
  t.eq(named(m, "^sm_"), {})
  t.eq(m.borders(), { top = 0, right = 0, bottom = 0, left = 0 })
  t.eq(count(m.main().text, "This StickMUD GUI needs Mudlet 5.1 or newer, and this is Mudlet 5.0.2."), 1)
end)

t.test("without 134 the clean-up touches nothing", function()
  local m = t.mudlet{}
  local updates = 0
  function updateBorders() updates = updates + 1 end
  m.start()
  updateBorders()
  t.eq({ StickMUD.cleanup134.run(), GUI, updates }, { 0, nil, 1 })
  -- A player's own panels have the same names when they come from Mudlet's guide to Geyser.
  GUI = { Right = Geyser.Label:new({ name = "GUI.Right", x = 0, y = 0, width = 50, height = 50 }), mobile = 7 }
  t.eq(StickMUD.cleanup134.run(), 0)
  t.eq(GUI.mobile, 7)
  t.eq(m.widget("GUI.Right").visible, true)
  t.eq(m.main().text, "")
end)

-- ---- 134's files ------------------------------------------------------------------------------------------------

t.test("the chat's text size comes along, and then 134's two files go", function()
  local m = with134({ files = { [t.home .. "/Content_Preferences.lua"] =
    { ["GUI.ChatAllConsole"] = { fontSize = 18, timestamp = true } }, [t.home .. "/notes.lua"] = "mine" } })
  offer(m)
  t.eq(StickMUD.settings.get("textSize"), { chat = 18 })
  t.eq(StickMUD.settings.get("chat").times, true)
  t.eq(m.files[m.home .. "/Layout_Settings.lua"], nil)
  t.eq(m.files[m.home .. "/Content_Preferences.lua"], nil)
  t.eq(m.files[m.home .. "/notes.lua"], "mine")
  t.ok(m.files[m.home .. "/StickMUD_Settings.lua"])
end)

t.test("134's preferences stay as long as ours are not on the disk", function()
  local m = with134({ files = { [t.home .. "/Content_Preferences.lua"] =
    { ["GUI.ChatAllConsole"] = { fontSize = 18 } } } })
  m.raise("sysUninstallPackage", "StickMUD")
  m.loadScripts()
  local save = table.save
  table.save = function() return nil, "the disk is full" end
  m.raise("sysInstallPackage", "StickMUD", "/x")
  table.save = save
  t.ok(m.files[m.home .. "/Content_Preferences.lua"])
end)

t.test("134's preferences stay when the disk was full, and are read at the next start", function()
  local path = t.home .. "/StickMUD_Settings.lua"
  local m = with134({ files = { [t.home .. "/Content_Preferences.lua"] =
    { ["GUI.ChatAllConsole"] = { fontSize = 18 } } } })
  m.loadScripts()
  local save = table.save
  -- It empties the file before it writes.
  table.save = function(file)
    m.files[file] = ""
    return nil, "no space left on device"
  end
  m.raise("sysInstallPackage", "StickMUD", "/x")
  table.save = save
  t.eq(m.files[path], nil)
  t.ok(m.files[m.home .. "/Content_Preferences.lua"])
  local files = t.copy(m.files)
  m = t.mudlet{ files = files }
  m.raise("sysLoadEvent", true)
  m.advance(2)
  t.eq(StickMUD.settings.get("textSize"), { chat = 18 })
  t.eq(m.files[m.home .. "/Content_Preferences.lua"], nil)
end)

for _, system in ipairs({ "windows", "android" }) do
  t.test("a first start on a full disk does not make our borders the player's at the next: " .. system, function()
    local m = with134({ os = system }, { phone = system == "android" })
    m.loadScripts()
    local save = table.save
    table.save = function(file)
      m.files[file] = ""
      return nil, "no space left on device"
    end
    m.raise("sysInstallPackage", "StickMUD", "/x")
    table.save = save
    t.ok(m.files[m.home .. "/Layout_Settings.lua"], "gone before ours was on the disk")
    local ours = m.borders()
    m = t.mudlet{ os = system, files = t.copy(m.files) }
    -- Mudlet saved them with the profile.
    setBorderSizes(ours.top, ours.right, ours.bottom, ours.left)
    m.raise("sysLoadEvent", true)
    m.advance(2)
    t.eq(m.files[m.home .. "/Layout_Settings.lua"], nil)
    m.raise("sysUninstallPackage", "StickMUD")
    t.eq(m.borders(), none)
  end)
end

t.test("134's files stay while ours cannot be read", function()
  local m = t.mudlet{}
  local ours, layout = m.home .. "/StickMUD_Settings.lua", m.home .. "/Layout_Settings.lua"
  m.files[ours], m.files[layout] = { version = 1 }, { left = 1 }
  m.unreadable[ours] = true
  m.start()
  m.advance(3)
  t.ok(m.files[layout], "gone, though ours may never have held what it told")
end)

t.test("134's preferences stay when they could not be read", function()
  local prefs = t.home .. "/Content_Preferences.lua"
  local m = t.mudlet{ files = { [prefs] = { ["GUI.ChatAllConsole"] = { fontSize = 18 } },
    [t.home .. "/Layout_Settings.lua"] = "return {{}}" } }
  m.unreadable[prefs] = true
  m.start()
  m.advance(2)
  t.ok(m.files[prefs])
  t.eq(m.files[m.home .. "/Layout_Settings.lua"], nil)
end)

-- ---- Start and stop ---------------------------------------------------------------------------------------------

t.test("installed by hand it tells Mudlet's own interface, once and before it takes its place", function()
  local m = t.mudlet{}
  local raised, borders = listen(m), nil
  setBorderSizes(0, 300, 0, 0)
  -- Mudlet's starter interface gives its place back when it hears that a game has one.
  registerAnonymousEventHandler("sysServerGuiInstalled", function() setBorderSizes(0) end)
  m.raise("sysInstallPackage", "Other", "/x")
  t.eq(raised, {})
  m.raise("sysInstallPackage", "StickMUD", "/x")
  m.advance(5)
  t.eq(raised, { "StickMUD" })
  t.eq(StickMUD.settings.get("own").right, 0)
end)

t.test("offered by the game it starts once, after Mudlet's own interface has gone", function()
  local m = t.mudlet{}
  setBorderSizes(0, 300, 0, 0)
  registerAnonymousEventHandler("sysServerGuiInstalled", function(_, name)
    if name == "StickMUD" and m.borders().right == 300 then
      setBorderSizes(0)
    end
  end)
  local starts, load = 0, StickMUD.settings.load
  function StickMUD.settings.load()
    starts = starts + 1
    load()
  end
  m.raise("sysServerGuiInstalled", "StickMUD")
  m.raise("sysInstallPackage", "StickMUD", "/x")
  m.advance(5)
  t.eq({ starts, StickMUD.settings.get("own").right }, { 1, 0 })
end)

t.test("an uninstall leaves nothing", function()
  local m = t.mudlet{ bg = { 10, 0, 30 } }
  setBorderSizes(3, 12, 8, 5)
  offer(m)
  StickMUD.settings.set("matchGame", true)
  m.receive("Char.Vitals", fixtures["Char.Vitals"])
  m.receive("Char.Status", fixtures["Char.Status"])
  m.receive("Room.Info", fixtures["Room.Info"])
  m.advance(3)
  m.raise("sysUninstallPackage", "Other")
  t.ok(m.widget("sm_rail").visible)
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(m.widgets(), {})
  t.eq({ m.handlerCount(), m.timerCount(), table.size(m.commands) }, { 0, 0, 0 })
  t.eq(m.borders(), { top = 3, right = 12, bottom = 8, left = 5 })
  t.eq(m.main().wrap, 100)
  t.eq(m.main().background, { 10, 0, 30, 255 })
  t.eq(m.profileStyle(), "")
  t.ok(StickMUD == nil)
end)

t.test("a new sign-in after an uninstall raises no error", function()
  local m = t.mudlet{}
  offer(m)
  m.receive("Char.Vitals", fixtures["Char.Vitals"])
  m.raise("sysUninstallPackage", "StickMUD")
  m.disconnect()
  m.connect()
  m.raise("sysProtocolEnabled", "GMCP")
  for _, message in ipairs({ "Char.Vitals", "Char.Status", "Room.Info", "Char.Items.List" }) do
    m.receive(message, fixtures[message] or {})
  end
  m.resize(1200, 700)
  m.advance(120)
  t.eq(m.takeErrors(), {})
  t.eq(m.widgets(), {})
end)

t.test("an update keeps the choices, and forgets a panel that the new version does not have", function()
  local m = t.mudlet{}
  offer(m)
  StickMUD.settings.set("mode", "quiet")
  offer(m)
  StickMUD.panels.register({ id = "gone", title = "Gone", icon = "map", topics = {}, build = function() end,
    draw = function() end })
  m.advance(0)
  local widgets, handlers, timers = #m.widgets(), m.handlerCount(), m.timerCount()
  offer(m)
  t.eq(StickMUD.settings.get("mode"), "quiet")
  t.eq(StickMUD.panels.defs.gone, nil)
  t.eq({ #m.widgets(), m.handlerCount(), m.timerCount() }, { widgets, handlers, timers })
end)

t.test("an update gives the map's own list a font of another size first, and ours after it", function()
  local m = t.mudlet{}
  offer(m)
  local sheets, set = {}, setProfileStyleSheet
  setProfileStyleSheet = function(css)
    sheets[#sheets + 1] = css
    return set(css)
  end
  offer(m)
  local at
  for i, css in ipairs(sheets) do
    at = css == "dlgMapper QComboBox{font-size: 1px;}" and i or at
  end
  t.ok(at and at > 1, "the list keeps the font that went with the old package")
  t.has(sheets[at + 1], "dlgMapper QComboBox::drop-down")
  t.has(m.profileStyle(), "dlgMapper QComboBox::drop-down")
  -- With no panel on the screen nothing else sets the sheet, and the map may be in a window of Mudlet's.
  StickMUD.settings.set("mode", "quiet")
  offer(m)
  t.has(m.profileStyle(), "dlgMapper QComboBox::drop-down")
end)

t.test("a video that plays during an update or an uninstall is stopped, and its file is kept", function()
  local m = t.mudlet{}
  offer(m)
  local clip = { name = "steps.mp4", type = "video", key = "GUI.GameVideoLabel" }
  m.files[m.home .. "/media"] = "steps.mp4"
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(m.calls.purgeMediaCache, 0, "without a video other sounds must play on")
  m.loadScripts()
  m.raise("sysInstallPackage", "StickMUD", "/x")
  m.play(clip)
  m.advance(1)
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(m.calls.purgeMediaCache, 1)
  t.eq(m.files[m.home .. "/media"], "steps.mp4")
end)

t.test("files that cannot be put aside are not risked for a video", function()
  local m = t.mudlet{}
  offer(m)
  m.play({ name = "steps.mp4", type = "video", key = "GUI.GameVideoLabel" })
  m.files[m.home .. "/media"] = "bell.wav"
  m.advance(1)
  local rename = os.rename
  os.rename = function() return nil, "in use" end
  m.raise("sysUninstallPackage", "StickMUD")
  os.rename = rename
  t.eq(m.calls.purgeMediaCache, 0)
end)

t.test("a media folder that was left aside comes back at the next start", function()
  local home = t.home
  local m = t.mudlet{ files = { [home .. "/media.kept"] = "bell.wav" } }
  m.start()
  t.eq({ m.files[home .. "/media"], m.files[home .. "/media.kept"] }, { "bell.wav" })
  -- With a new folder beside it neither is touched.
  m = t.mudlet{ files = { [home .. "/media.kept"] = "bell.wav", [home .. "/media"] = "new" } }
  m.start()
  t.eq({ m.files[home .. "/media"], m.files[home .. "/media.kept"] }, { "new", "bell.wav" })
end)

t.test("a video that is streamed has no file, and is stopped too", function()
  local m = t.mudlet{}
  offer(m)
  m.play({ name = "steps.mp4", type = "video", key = "GUI.GameVideoLabel" })
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(m.calls.purgeMediaCache, 1)
end)

-- What a step does before its error, if it does anything, is there to be cleaned away.
local function breakStep(where, name, late)
  local real = StickMUD[where][name]
  StickMUD[where][name] = function(...)
    if late then
      real(...)
    end
    error("boom in " .. where .. "." .. name, 0)
  end
end

local failed = "\nThe StickMUD GUI could not start. The details are in the Errors view of Mudlet's script editor.\n"

local function playersOwn(system)
  local m = t.mudlet{ width = 1100, bg = { 10, 20, 30 }, os = system }
  setBorderSizes(0, 30, 10, 0)
  return m
end

local function has(m)
  return { m.borders().right, m.borders().bottom, m.main().wrap, m.main().background, #m.widgets(), m.timerCount(),
    table.size(m.commands) }
end

local before = { 30, 10, 100, { 10, 20, 30, 255 }, 0, 0, 0 }

t.test("when a step of the start fails, nothing stays on the screen and the player is told", function()
  for _, case in ipairs({
    { "settings", "load" }, { "cleanup134", "run" }, { "match", "start" }, { "match", "apply" }, { "state", "start" },
    { "sound", "start" }, { "typing", "start" }, { "rail", "start" }, { "strip", "start" }, { "layout", "start" },
    { "watch", "start" }, { "map", "start" }, { "panels", "start" }, { "moments", "start" }, { "rail", "draw" },
    { "strip", "draw" }, { "phone", "start", "android" },
  }) do
    for _, late in ipairs({ false, true }) do
      local note = table.concat({ case[1], case[2], tostring(late) }, " ")
      local m = playersOwn(case[3])
      breakStep(case[1], case[2], late)
      m.raise("sysLoadEvent", true)
      m.advance(2)
      t.eq(has(m), before, note)
      t.eq(StickMUD.app.running or false, false, note)
      t.eq({ #m.main().echoes, m.main().echoes[1].text }, { 1, failed }, note)
      t.eq(#m.debug, 1, note)
      t.has(m.debug[1], "boom in " .. case[1] .. "." .. case[2])
      m.raise("sysUninstallPackage", "StickMUD")
      t.ok(StickMUD == nil, note)
    end
  end
end)

-- The next session, with what Mudlet saved of this one's window in the profile.
local function nextSession(m, system, bg)
  local wrap, borders = getWindowWrap("main"), m.borders()
  m = t.mudlet{ width = 1100, os = system, files = m.files, bg = bg or { unpack(m.main().background, 1, 3) } }
  setWindowWrap("main", wrap)
  setBorderSizes(borders.top, borders.right, borders.bottom, borders.left)
  return m
end

local function sessionBefore(system)
  local m = playersOwn(system)
  m.raise("sysLoadEvent", true)
  StickMUD.settings.set("matchGame", true)
  m.advance(35)
  m.raise("sysExitEvent")
  t.ok(m.borders().bottom ~= 10)
  return m
end

t.test("when a step of the start fails in a later session, the player's window comes back all the same", function()
  for _, case in ipairs({
    { "settings", "load" }, { "cleanup134", "run" }, { "match", "start" }, { "state", "start" }, { "layout", "start" },
    { "strip", "draw" }, { "settings", "load", "android" }, { "cleanup134", "run", "android" },
    { "phone", "start", "android" },
  }) do
    local where, name, system = unpack(case)
    for _, late in ipairs({ false, true }) do
      local note = table.concat({ where, name, tostring(late), system }, " ")
      local m = nextSession(sessionBefore(system), system)
      local had = has(m)
      breakStep(where, name, late)
      m.raise("sysLoadEvent", true)
      m.advance(2)
      t.eq({ #m.main().echoes, m.main().echoes[1].text }, { 1, failed }, note)
      if where == "settings" and not late then
        -- Without the settings nobody knows what the player had, so all of it waits for the next good start.
        t.eq(has(m), had, note)
        m.raise("sysUninstallPackage", "StickMUD")
        m = nextSession(m, system)
        m.raise("sysLoadEvent", true)
        m.advance(2)
        m.raise("sysUninstallPackage", "StickMUD")
      end
      t.eq(has(m), before, note)
    end
  end
end)

t.test("a start that fails takes a background of ours that is still there for nobody's choice", function()
  local m = sessionBefore()
  local ours = { unpack(m.main().background, 1, 3) }
  StickMUD.settings.set("matchGame", false)
  m.advance(2)
  -- Mudlet ended without saving the profile after that.
  m = nextSession(m, nil, ours)
  breakStep("cleanup134", "run")
  m.raise("sysLoadEvent", true)
  t.eq(m.main().background, before[4])
  m = nextSession(m)
  m.start()
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(m.main().background, before[4])
end)

t.test("a phone keeps the player's border when a first start fails before it is known", function()
  for _, step in ipairs({ { "settings", "load" }, { "cleanup134", "run" } }) do
    local m = playersOwn("android")
    breakStep(unpack(step))
    m.raise("sysLoadEvent", true)
    t.eq(has(m), before)
  end
end)

t.test("when a step of the stop fails, the others still run", function()
  for _, case in ipairs({
    { "moments", "stop" }, { "parts", "closePopup" }, { "chat", "stop" }, { "typing", "stop" }, { "watch", "stop" },
    { "map", "stop" }, { "panels", "stop" }, { "rail", "stop" }, { "strip", "stop" }, { "sound", "stop" },
    { "state", "stop" }, { "layout", "stop" }, { "match", "stop" }, { "settings", "stop" }, { "phone", "stop", "ios" },
    { "state", "stop", "ios" },
  }) do
    local where, name, system = unpack(case)
    local m = playersOwn(system)
    m.raise("sysInstallPackage", "StickMUD", "/x")
    StickMUD.settings.set("matchGame", true)
    m.advance(2)
    t.ok(m.borders().bottom ~= 10)
    -- The step does its own work: all that the others do is looked at.
    breakStep(where, name, true)
    m.raise("sysUninstallPackage", "StickMUD")
    t.eq(has(m), before, where)
    t.eq(m.handlerCount(), 0, where)
    t.ok(StickMUD == nil, where)
    t.eq(#m.debug, 1, where)
    t.has(m.debug[1], "boom in " .. where)
  end
end)

t.test("a widget that would not go keeps none of the others", function()
  local m = playersOwn()
  m.raise("sysInstallPackage", "StickMUD", "/x")
  Geyser.windowList.sm_rail.delete = function() error("stuck", 0) end
  m.raise("sysUninstallPackage", "StickMUD")
  for _, widget in ipairs(m.widgets()) do
    t.has(widget.name, "sm_rail")
  end
  t.eq({ m.borders().right, m.borders().bottom }, { 30, 10 })
  t.ok(StickMUD == nil)
  t.has(m.debug[1], "stuck")
end)

t.test("a typed layout says so when there is none to change", function()
  local none = "\nThe StickMUD GUI shows no panels here, so there is no layout to change.\n"
  local function told(m)
    local echoes = #m.main().echoes
    m.enter("main", "gui layout full")
    m.enter("main", "gui layout")
    t.eq({ #m.main().echoes - echoes, m.main().echoes[echoes + 1].text, m.main().echoes[echoes + 2].text },
      { 2, none, none })
    t.eq(StickMUD.settings.get("mode"), "balanced")
  end
  local m = t.mudlet{ os = "android", width = 400, height = 760 }
  m.start()
  told(m)
  m = t.mudlet{}
  Geyser.Label.setAccessibleRole = nil
  m.start()
  told(m)
  m = t.mudlet{}
  breakStep("strip", "start")
  m.start()
  told(m)
end)

-- ---- On a phone -------------------------------------------------------------------------------------------------

local function phone(m)
  m.raise("sysInstallPackage", "StickMUD", "/x")
  m.connect()
  m.raise("sysProtocolEnabled", "GMCP")
  m.receive("Char.Vitals", fixtures["Char.Vitals"])
  m.advance(1)
end

for _, system in ipairs({ "android", "ios" }) do
  t.test("a phone gets the vitals bar and nothing else: " .. system, function()
    local m = t.mudlet{ os = system, width = 400, height = 760 }
    phone(m)
    for _, widget in ipairs(m.widgets()) do
      t.ok(widget.name:find("^sm_phone") or widget.name:find("^sm_ruler_"), widget.name)
    end
    t.eq(m.gmcpSent[#m.gmcpSent - 1], 'Core.Supports.Add ["Core 1","Char 1"]')
    t.eq(m.gmcpSent[#m.gmcpSent], 'Core.Supports.Remove ["Char.Items"]')
    t.eq({ m.borders().top, m.borders().right, m.borders().left }, { 0, 0, 0 })
    local bar = m.widget("sm_phone_back")
    t.eq(m.borders().bottom, bar.h)
    t.eq({ bar.x, bar.y + bar.h, bar.w }, { 0, 760, 400 })
    t.eq(m.main().wrap, 100)
    t.eq(table.size(m.commands), 0)
    m.enter("main", "gui layout full")
    m.advance(1)
    t.eq(m.borders().right, 0)
  end)
end

t.test("the phone's gauges say what the strip says, and the enemy comes and goes", function()
  local m = t.mudlet{ os = "android", width = 400, height = 760 }
  phone(m)
  t.eq(m.widget("sm_phone_enemy_label").visible, false)
  m.receive("Char.Vitals", t.copy(fixtures["Char.Vitals"],
    { hp = 50, maxhp = 200, enemy = "Orc", enemyhealth = "in bad shape" }))
  m.advance(0)
  t.has(m.widget("sm_phone_health_value").html, "<b>50</b>")
  t.eq(m.widget("sm_phone_health_label").text:find("Health", 1, true) ~= nil, true)
  local track, fill = m.widget("sm_phone_health_track"), m.widget("sm_phone_health_fill")
  t.eq(fill.w, math.floor(track.w / 4 + 0.5))
  t.has(fill.style:lower(), StickMUD.theme.color("fire_fill"))
  t.has(m.widget("sm_phone_enemy_label").text, ">Orc<")
  t.eq(m.widget("sm_phone_enemy_value").text:find("shape"), nil)
  t.ok(m.widget("sm_phone_enemy_fill").w < m.widget("sm_phone_enemy_track").w)
  local bar, right = m.widget("sm_phone_back"), 0
  for _, id in ipairs({ "health", "spell", "fatigue", "enemy" }) do
    for _, part in ipairs({ "label", "value", "track" }) do
      local one = m.widget("sm_phone_" .. id .. "_" .. part)
      t.ok(one.visible, one.name)
      t.ok(one.x > right and one.x + one.w < 400, one.name .. " is not beside the others")
      t.ok(one.w == track.w and one.y >= bar.y and one.y + one.h <= bar.y + bar.h, one.name .. " is not in the bar")
    end
    local own = m.widget("sm_phone_" .. id .. "_track")
    t.ok(own.y >= m.widget("sm_phone_" .. id .. "_label").y + 19, "the text of " .. id .. " is on its bar")
    right = own.x + own.w
  end
  m.resize(760, 400)
  t.has(m.widget("sm_phone_enemy_label").text, ">Orc<")
  t.has(m.widget("sm_phone_enemy_value").text, "in bad shape")
  m.receive("Char.Vitals", t.copy(fixtures["Char.Vitals"], { enemy = "None" }))
  m.advance(0)
  t.eq(m.widget("sm_phone_enemy_label").visible, false)
end)

t.test("without the game the phone's bar holds words over its whole width, and no gauges", function()
  local m = t.mudlet{ os = "android", width = 400, height = 760 }
  phone(m)
  local fighting = t.copy(fixtures["Char.Vitals"], { enemy = "Orc", enemyhealth = "in bad shape" })
  local function check(playing)
    m.advance(0)
    for _, id in ipairs({ "health", "spell", "fatigue", "enemy" }) do
      for _, part in ipairs({ "label", "value", "track" }) do
        t.eq(m.widget("sm_phone_" .. id .. "_" .. part).visible, playing, id .. " " .. part)
      end
    end
    t.eq(m.widget("sm_phone_note").visible, not playing, "the note")
  end
  m.receive("Char.Vitals", fighting)
  check(true)
  m.disconnect()
  check(false)
  local note, bar = m.widget("sm_phone_note"), m.widget("sm_phone_back")
  t.has(note.text, "Not connected")
  t.ok(note.x >= bar.x and note.x + note.w <= bar.x + bar.w and note.w > bar.w * 0.9, "the note is not as wide")
  t.ok(note.y >= bar.y and note.y + note.h <= bar.y + bar.h and note.h > 20, "the note is not in the bar")
  phone(m)
  m.receive("Char.Vitals", fighting)
  check(true)
end)

t.test("the phone's bar follows the window, and knows the size of a phone's pixels where Mudlet tells it", function()
  local m = t.mudlet{ os = "android", width = 400, height = 760 }
  phone(m)
  t.eq(m.borders().bottom, 38)
  local small = m.widget("sm_phone_health_label").h
  m.resize(1080, 2280)
  t.eq(m.borders().bottom, 114)
  t.eq(m.widget("sm_phone_health_label").h, math.floor(39 * 1.5))
  t.ok(small < 20)
  t.has(m.widget("sm_phone_health_value").html, " / ")
  setBackgroundColor("main", 255, 255, 255)
  m.resize(1080, 2281)
  t.has(m.widget("sm_phone_back").style:lower(), StickMUD.theme.color("raised", "day"))
  local told = {}
  getMainWindowInfo = function() return { pixelScale = 2 } end
  setAdaptiveLayout = function(...) told.fits = { ... } end
  setPackageInfo = function(...) told.info = { ... } end
  m.resize(1081, 2280)
  t.eq(m.borders().bottom, 76)
  m.raise("sysUninstallPackage", "StickMUD")
  m.loadScripts()
  m.raise("sysInstallPackage", "StickMUD", "/x")
  t.eq(told, { fits = { "StickMUD", true }, info = { "StickMUD", "mobile", "yes" } })
end)

t.test("on a phone an uninstall leaves nothing", function()
  local m = t.mudlet{ os = "android", width = 400, height = 760 }
  setBorderSizes(4, 0, 9, 3)
  phone(m)
  m.start()
  m.advance(0)
  t.eq(m.borders(), { top = 4, right = 0, bottom = 38, left = 3 })
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(m.widgets(), {})
  t.eq({ m.handlerCount(), m.timerCount() }, { 0, 0 })
  t.eq(m.borders(), { top = 4, right = 0, bottom = 9, left = 3 })
  t.ok(StickMUD == nil)
  -- What the player changes meanwhile counts the next time.
  setBorderSizes(0, 0, 20, 0)
  m.loadScripts()
  phone(m)
  StickMUD.app.stop()
  StickMUD.bus.emit("vitals")
  t.eq(m.borders().bottom, 20)
  t.eq(m.widgets(), {})
end)

t.test("Mudlet closed on a phone does not take our border for the player's", function()
  local m = t.mudlet{ os = "android", width = 400, height = 760 }
  setBorderSizes(0, 0, 9, 0)
  phone(m)
  local files = t.copy(m.files)
  m = t.mudlet{ os = "android", width = 400, height = 760, files = files }
  setBorderSizes(0, 0, 38, 0)
  phone(m)
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(m.borders().bottom, 9)
end)

t.test("on a phone the panels and borders of a version without a phone's bar go", function()
  for _, version in ipairs({ 129, 118 }) do
    local m = with134({ os = "android", width = 400, height = 760 }, { version = version })
    t.ok(m.borders().top > 0 and m.borders().right > 0)
    offer(m)
    t.eq(m.borders(), { top = 0, right = 0, bottom = 38, left = 0 }, version)
    t.eq(old(m), {}, version)
    m.raise("sysUninstallPackage", "StickMUD")
    t.eq(m.borders(), none, version)
  end
end)

t.test("134's phone bar gives way to ours", function()
  local m = with134({ os = "android", width = 400, height = 760 }, { phone = true })
  offer(m)
  t.eq(old(m), {})
  m.resize(400, 700)
  t.eq(m.borders().bottom, 38)
  t.eq(mobileResizeHandlerId, nil)
  t.eq(count(m.main().text, restartLine), 0)
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(m.borders().bottom, 0)
end)
