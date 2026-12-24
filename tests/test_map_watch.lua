local t = require("harness")
local fixtures = require("fixtures")

local key = "GUI.GameVideoLabel"
local clip = { name = "steps.mp4", type = "video", key = key }

local function stand(id, title)
  StickMUD.panels.register({
    id = id, title = title, icon = id, topics = {},
    build = function(self, box) StickMUD.parts.label(box, "said", { 0, 0, "100%", 30 }, "text") end,
    draw = function() end,
  })
end

local function window(options)
  local m = t.mudlet(options)
  for id, title in pairs({ room = "Room", bag = "Bag", chat = "Chat", character = "Character", players = "Players" }) do
    stand(id, title)
  end
  m.start()
  m.advance(0)
  return m
end

local function mode(m, name)
  m.enter("main", "gui layout " .. name)
  m.advance(0)
end

local function visible(m, name)
  local widget = m.widget(name)
  return widget ~= nil and widget.visible
end

local function words(m, name)
  local widget = m.widget(name)
  return widget and widget.visible and (widget.text:gsub("<[^>]*>", ""):gsub("&#39;", "'"):gsub("&nbsp;", " ")) or nil
end

local function enter(m, changes)
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], changes))
  m.advance(0)
end

local function inside(a, b)
  return a.x >= b.x and a.y >= b.y and a.x + a.w <= b.x + b.w and a.y + a.h <= b.y + b.h
end

local function overlap(a, b)
  return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

local function front()
  return StickMUD.panels.front("sideTop")
end

local eidolon = { num = 7, name = "Myth Street", area = "City of Eidolon", exits = { north = 8, up = 9 } }

-- ---- The line under the map ---------------------------------------------------------------------------------

t.test("an exit walks, and a way that is not there is dim and does nothing", function()
  local m = window()
  m.mapRooms(7)
  enter(m, eidolon)
  t.eq(words(m, "sm_panel_map_exit_north"), "N")
  t.eq(words(m, "sm_panel_map_exit_up"), "Up")
  m.click("sm_panel_map_exit_north")
  m.click("sm_panel_map_exit_up")
  t.eq(m.sent, { "north", "up" })
  t.eq(m.widget("sm_panel_map_exit_north").accessibleName, "Go north")
  t.has(m.widget("sm_panel_map_exit_north").style, StickMUD.theme.color("spirit_tint"))
  for _, way in ipairs({ "east", "south", "west", "down" }) do
    local label = m.widget("sm_panel_map_exit_" .. way)
    t.ok(label.visible, way)
    t.ok(label.accessibleRole ~= "button", way)
    t.has(label.style, StickMUD.theme.color("dim"))
    t.ok(not label.style:find("bold", 1, true), "not by color alone")
  end
  t.ok(not visible(m, "sm_panel_map_exit_northeast"), "the ways between show only when they are there")
end)

t.test("exits in the game's short words walk by the long ones, and any word is an exit", function()
  local m = window()
  enter(m, { exits = { ne = 1, ["in"] = 2, portal = "" } })
  t.eq(words(m, "sm_panel_map_exit_northeast"), "NE")
  t.eq(words(m, "sm_panel_map_exit_portal"), "Portal")
  m.click("sm_panel_map_exit_northeast")
  m.click("sm_panel_map_exit_in")
  m.click("sm_panel_map_exit_portal")
  t.eq(m.sent, { "northeast", "in", "portal" })
end)

t.test("a room with more exits than fit has the others in a menu", function()
  local m = window()
  local exits = {}
  for i, way in ipairs({ "north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest", "up",
    "down", "in", "out", "portal", "a long and winding stair" }) do
    exits[way] = i
  end
  enter(m, { exits = exits, area = "City of Eidolon" })
  local map = m.widget("sm_panel_map")
  local last, count = nil, 0
  for way in pairs(exits) do
    local label = m.widget("sm_panel_map_exit_" .. way)
    if label and label.visible then
      count = count + 1
      t.ok(inside(label, map), way)
      t.ok(not overlap(label, m.widget("sm_panel_map_area")), way)
      last = last and last.x > label.x and last or label
    end
  end
  local more = m.widget("sm_panel_map_more")
  t.ok(more.visible and inside(more, map) and more.x >= last.x + last.w)
  t.eq(words(m, "sm_panel_map_more"), "+" .. 14 - count)
  m.click("sm_panel_map_more")
  m.click("sm_popup_item" .. 14 - count)
  t.eq(m.sent, { "portal" })
  enter(m, eidolon)
  t.ok(not visible(m, "sm_panel_map_more"))
end)

t.test("a room's name that has no place left is in the area's tooltip", function()
  local m = window({ width = 1100, height = 700 })
  m.mapRooms(7)
  enter(m, { num = 7, name = "Myth Street", area = "City of Eidolon",
    exits = { n = 1, ne = 1, e = 1, se = 1, s = 1, w = 1 } })
  t.ok(not visible(m, "sm_panel_map_room"))
  t.has(m.widget("sm_panel_map_area").tooltip, "City of Eidolon, Myth Street")
end)

t.test("the area runs the area command, under its realm's sign", function()
  local m = window()
  m.mapRooms(7)
  enter(m, eidolon)
  t.eq(words(m, "sm_panel_map_area"), "Eidolon")
  t.eq(words(m, "sm_panel_map_room"), "Myth Street")
  m.click("sm_panel_map_area")
  t.eq(m.sent, { "area" })
  t.has(m.widget("sm_panel_map_sign").style, "spirit")
  t.ok(visible(m, "sm_panel_map_sign"))
  -- A place of no realm has no sign, and its name moves up to the edge.
  local x = m.widget("sm_panel_map_area").x
  enter(m, { area = "Grimhold", num = 7 })
  t.ok(not visible(m, "sm_panel_map_sign"))
  t.eq(words(m, "sm_panel_map_area"), "Grimhold")
  t.ok(m.widget("sm_panel_map_area").x < x)
  enter(m, { area = "", num = 7, name = "A <b>bold</b> room" })
  t.eq(m.widget("sm_panel_map_area").text:find("<b>", 1, true), nil)
end)

t.test("before the first room the line says what will be there", function()
  local m = window()
  t.eq(words(m, "sm_panel_map_room"), "The room you are in shows here.")
  t.ok(not visible(m, "sm_panel_map_area") and not visible(m, "sm_panel_map_sign"))
  t.ok(not visible(m, "sm_panel_map_exit_north"))
end)

t.test("a room the map does not have says so, until the map has it", function()
  local m = window()
  enter(m, { num = 7 })
  t.has(words(m, "sm_panel_map_room"), "Not on the map")
  t.has(m.widget("sm_panel_map_room").tooltip, "Common shop")
  m.mapRooms(7)
  m.advance(1)
  t.eq(words(m, "sm_panel_map_room"), "Common shop")
  local timers = m.timerCount()
  enter(m, { num = "", area = "Wilderness", name = "A path", exits = { north = "" } })
  t.has(words(m, "sm_panel_map_room"), "Not on the map")
  m.click("sm_panel_map_exit_north")
  t.eq(m.sent, { "north" })
  t.eq(m.timerCount(), timers, "one shared timer")
end)

-- ---- The map itself -----------------------------------------------------------------------------------------

t.test("one map moves with its panel, and goes when the panel goes", function()
  local m = window()
  local made, new = 0, Geyser.Mapper.new
  Geyser.Mapper.new = function(...)
    made = made + 1
    return new(...)
  end
  local panel, map = m.widget("sm_panel_map"), m.widget("sm_map")
  t.ok(map.visible and inside(map, panel))
  t.eq({ map.x, map.w, map.y, map.h }, { panel.x, panel.w, panel.y, panel.h - 34 })
  StickMUD.panels.show("room")
  m.advance(0)
  t.ok(not visible(m, "sm_map"))
  StickMUD.panels.show("map")
  m.advance(0)
  t.eq(m.widget("sm_map").w, map.w)
  StickMUD.panels.move("map", "sideBottom")
  m.advance(0)
  panel = m.widget("sm_panel_map")
  t.ok(visible(m, "sm_map") and panel.y > map.y and inside(m.widget("sm_map"), panel))
  mode(m, "quiet")
  t.ok(not visible(m, "sm_map"))
  m.click("sm_rail_map")
  m.advance(0)
  t.ok(visible(m, "sm_map") and inside(m.widget("sm_map"), m.widget("sm_drawer")))
  m.resize(1200, 800)
  m.advance(0)
  t.ok(inside(m.widget("sm_map"), m.widget("sm_drawer")))
  t.eq(made, 0, "maps made after the first")
  t.ok(m.calls.createMapper > 0)
end)

t.test("a map that is open in its own window comes here on a click", function()
  local m = t.mudlet{}
  m.useMapWindow(true)
  m.start()
  m.advance(0)
  t.ok(not m.widget("sm_map"))
  t.eq(words(m, "sm_panel_map_apart"), "The map is open in its own window.")
  t.eq(words(m, "sm_panel_map_bring"), "Bring it here")
  m.receive("Room.Info", eidolon)
  m.advance(0)
  t.eq(words(m, "sm_panel_map_area"), "Eidolon", "the line works all the same")
  m.click("sm_panel_map_bring")
  m.advance(0)
  t.eq(m.calls.closeMapWidget, 1)
  t.ok(visible(m, "sm_map"))
  t.ok(not visible(m, "sm_panel_map_apart") and not visible(m, "sm_panel_map_bring"))
end)

t.test("a map window the player closes gives the map to the panel", function()
  local m = t.mudlet{}
  m.useMapWindow(true)
  m.start()
  m.advance(3)
  t.ok(not m.widget("sm_map"))
  m.useMapWindow(false)
  m.advance(1)
  t.ok(visible(m, "sm_map") and not visible(m, "sm_panel_map_apart"))
end)

t.test("Mudlet's controls below the map take the theme too, once the map is there", function()
  local m = t.mudlet{}
  local with
  local set = setProfileStyleSheet
  setProfileStyleSheet = function(css)
    with = m.widget("sm_map") ~= nil and css or nil
    return set(css)
  end
  m.start()
  m.advance(0)
  local function sheet()
    return StickMUD.theme.css("mapper", StickMUD.parts.tinted("down", "dim"))
  end
  t.has(with or "", sheet())
  StickMUD.settings.set("theme", "day")
  m.advance(0)
  t.has(m.profileStyle(), sheet())
  StickMUD.app.stop()
  t.eq(m.profileStyle(), "")
end)

t.test("the map takes the theme's colors, and Mudlet's own come back when the GUI stops", function()
  local m = window()
  local before = { ground = { 0, 0, 0, 255 }, lines = { 192, 192, 192 } }
  local function rgb(token)
    local r, g, b = StickMUD.theme.color(token):match("^#(%x%x)(%x%x)(%x%x)$")
    return { tonumber(r, 16), tonumber(g, 16), tonumber(b, 16) }
  end
  for _, look in ipairs({ "day", "night" }) do
    StickMUD.settings.set("theme", look)
    m.advance(0)
    local sunk = rgb("sunk")
    sunk[4] = 255
    t.eq(m.mapColors(), { ground = sunk, lines = rgb("dim") }, look)
  end
  StickMUD.app.stop()
  t.eq(m.mapColors(), before)
end)

t.test("colors of the map that the player chose stay", function()
  local m = t.mudlet{}
  setMapBackgroundColor(20, 40, 20)
  local before = m.mapColors()
  m.start()
  m.advance(0)
  t.eq(m.mapColors(), before)
  StickMUD.app.stop()
  t.eq(m.mapColors(), before)
  -- Chosen while the GUI runs: they are neither replaced nor taken back.
  setMapBackgroundColor(0, 0, 0)
  m.start()
  m.advance(0)
  setMapRoomExitsColor(1, 2, 3)
  before = m.mapColors()
  StickMUD.settings.set("theme", "day")
  m.advance(0)
  StickMUD.app.stop()
  t.eq(m.mapColors(), before)
end)

t.test("after Mudlet closed with our colors in the profile they still count as ours", function()
  local m = window()
  StickMUD.settings.set("theme", "day")
  m.advance(0)
  local left, files = m.mapColors(), m.files
  m = t.mudlet{ files = files }
  setMapBackgroundColor(unpack(left.ground))
  setMapRoomExitsColor(unpack(left.lines))
  m.start()
  m.advance(0)
  StickMUD.app.stop()
  t.eq(m.mapColors(), { ground = { 0, 0, 0, 255 }, lines = { 192, 192, 192 } })
end)

t.test("stopping leaves no map on screen, and a new start has it again", function()
  local m = window()
  StickMUD.app.stop()
  -- Mudlet's own name for it: the map outlives Geyser's widget.
  t.ok(m.widget("mapper") and not visible(m, "mapper"))
  m.start()
  m.advance(0)
  t.ok(visible(m, "sm_map") and inside(m.widget("sm_map"), m.widget("sm_panel_map")))
end)

-- ---- Videos -------------------------------------------------------------------------------------------------

t.test("without a video there is no Watch tab, and nothing to see of its label", function()
  local m = window()
  t.ok(not visible(m, "sm_sideTop_tab_watch"))
  t.ok(m.widget(key) and not visible(m, key))
  t.eq(StickMUD.watch.playing(), false)
end)

t.test("a video takes the place of the map, and gives it back", function()
  local m = window()
  t.ok(m.play(clip), "Mudlet found the label")
  m.advance(0)
  t.eq(StickMUD.watch.playing(), true)
  t.eq(front(), "watch")
  local label, slot = m.widget(key), m.widget("sm_sideTop")
  t.ok(label.visible and inside(label, slot) and label.w == slot.w - 1 and label.h > 200)
  t.ok(not visible(m, "sm_map"))
  t.eq(StickMUD.drawer.id, nil)
  t.ok(visible(m, "sm_sideTop_tab_watch"))
  m.finish(clip)
  m.advance(1)
  t.eq(front(), "map")
  t.ok(visible(m, "sm_map") and not visible(m, key) and not visible(m, "sm_sideTop_tab_watch"))
  t.eq(StickMUD.watch.playing(), false)
end)

t.test("the panel that was in front before comes back, not always the map", function()
  local m = window()
  StickMUD.panels.show("bag")
  m.play(clip)
  m.advance(0)
  t.eq(words(m, "sm_panel_watch_back"), "Show the bag")
  m.finish(clip)
  m.advance(1)
  t.eq(front(), "bag")
end)

t.test("sounds, and videos for another place, change nothing", function()
  local m = window()
  local other = { name = "other.mp4", type = "video", key = "sm_strip_back" }
  local bell = { name = "bell.mp3", type = "sound", key = key }
  m.play(other)
  m.play(bell)
  m.advance(1)
  t.eq(front(), "map")
  m.play(clip)
  m.advance(0)
  m.play(bell)
  m.finish(bell)
  m.finish(other)
  m.finish(t.copy(clip, { type = "sound" }))
  m.finish(t.copy(clip, { key = "sm_strip_back" }))
  m.advance(1)
  t.eq(front(), "watch")
  t.ok(visible(m, key))
end)

t.test("while a video plays a click shows the map, and Watch stays until the end", function()
  local m = window()
  m.play(clip)
  m.advance(0)
  t.eq(words(m, "sm_panel_watch_back"), "Show the map")
  m.click("sm_panel_watch_back")
  m.advance(0)
  t.eq(front(), "map")
  t.ok(visible(m, "sm_map") and not visible(m, key))
  t.ok(visible(m, "sm_sideTop_tab_watch"))
  -- A video that repeats is started again by Mudlet.
  m.finish(clip)
  m.play(clip)
  m.advance(1)
  t.eq(front(), "map", "a repeat does not take the map away again")
  t.ok(not visible(m, key), "Mudlet showed the label for it")
  m.click("sm_sideTop_tab_watch")
  m.advance(0)
  t.ok(visible(m, key) and not visible(m, "sm_map"))
  -- The end does not take the player away from what is open then.
  m.click("sm_sideTop_tab_room")
  m.finish(clip)
  m.advance(1)
  t.eq(front(), "room")
  t.ok(not visible(m, "sm_sideTop_tab_watch"))
end)

t.test("the only control is the way back: nothing here can pause or stop the game's video", function()
  local m = window()
  m.play(clip)
  m.advance(0)
  local buttons = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.accessibleRole == "button" and widget.name:find("^sm_panel_watch") then
      buttons[#buttons + 1] = widget.name
    end
  end
  t.eq(buttons, { "sm_panel_watch_back" })
end)

t.test("in Quiet a video opens as a drawer, and closes it again", function()
  local m = window()
  mode(m, "quiet")
  m.play(clip)
  m.advance(0)
  t.eq(StickMUD.drawer.id, "watch")
  t.ok(visible(m, key) and inside(m.widget(key), m.widget("sm_drawer")))
  t.ok(m.widget(key).h <= m.widget(key).w * 10 / 16, "as high as a wide picture needs, not the whole drawer")
  m.finish(clip)
  m.advance(1)
  t.ok(not visible(m, "sm_drawer") and not visible(m, key))
  -- A drawer that was open is open again.
  StickMUD.panels.open("room")
  m.play(clip)
  m.advance(0)
  t.eq(StickMUD.drawer.id, "watch")
  m.finish(clip)
  m.advance(1)
  t.eq(StickMUD.drawer.id, "room")
end)

t.test("a video beside the game's text leaves an open drawer alone", function()
  local m = window()
  StickMUD.panels.move("room", "secondTop")
  StickMUD.panels.open("room")
  t.eq(StickMUD.drawer.id, "room")
  m.play(clip)
  m.advance(0)
  t.eq(StickMUD.drawer.id, "room")
  t.ok(visible(m, key))
end)

t.test("a video that follows at once keeps the place, and the panel to come back to", function()
  local m = window()
  StickMUD.panels.show("room")
  m.play(clip)
  m.advance(2)
  -- Another one with the same key: Mudlet ends the first, then starts the second.
  local second = t.copy(clip, { name = "more.mp4" })
  m.finish(clip)
  m.advance(0.2)
  t.eq(front(), "watch")
  m.play(second)
  m.advance(2)
  t.eq(front(), "watch")
  t.ok(visible(m, key))
  m.finish(clip)
  m.advance(1)
  t.eq(front(), "watch", "the end of the first is not the end of the second")
  m.finish(second)
  m.advance(1)
  t.eq(front(), "room")
end)

t.test("nothing lies under the video that has to be seen: it hides for a menu that would be there", function()
  local m = window()
  m.play(clip)
  m.advance(0)
  m.click("sm_sideTop_menu")
  m.advance(0)
  t.ok(overlap(m.widget("sm_over_card"), m.widget("sm_panel_watch_stage")))
  t.ok(not visible(m, key))
  m.click("sm_over_outside")
  m.advance(0)
  t.ok(visible(m, key))
  m.click("sm_sideBottom_menu")
  m.advance(0)
  t.eq(visible(m, key), not overlap(m.widget("sm_over_card"), m.widget("sm_panel_watch_stage")))
end)

t.test("a video that never starts leaves nothing behind", function()
  local m = window()
  -- Mudlet shows the label before it tries the file.
  showWindow(key)
  local label = m.widget(key)
  t.ok(label.w <= 1 and label.h <= 1)
  m.finish(clip)
  m.advance(1)
  t.eq(front(), "map")
  t.ok(not visible(m, key))
end)

t.test("a hidden Watch panel comes back with the next video", function()
  local m = window()
  m.play(clip)
  m.advance(0)
  StickMUD.panels.hide("watch")
  m.advance(0)
  t.eq(front(), "map")
  t.ok(not visible(m, key))
  m.finish(clip)
  m.advance(1)
  m.play(clip)
  m.advance(0)
  t.ok(visible(m, key))
end)

t.test("the video goes along with its panel and with the window", function()
  local m = window({ width = 1700, height = 1000 })
  m.play(clip)
  m.advance(0)
  StickMUD.panels.move("watch", "sideBottom")
  m.advance(0)
  t.ok(visible(m, key) and inside(m.widget(key), m.widget("sm_sideBottom")))
  m.resize(1300, 800)
  m.advance(0)
  t.ok(visible(m, key) and inside(m.widget(key), m.widget("sm_sideBottom")))
end)

t.test("a drop of the connection does not end a video that goes on", function()
  local m = window()
  m.play(clip)
  m.advance(0)
  m.disconnect()
  m.advance(1)
  t.ok(visible(m, key))
  m.finish(clip)
  m.advance(1)
  t.ok(visible(m, "sm_map"))
end)

t.test("a label of 134 with the same name is no error, and stopping takes ours away", function()
  local m = t.mudlet{}
  createLabel(key, 1, 1, 100, 100, 1)
  m.start()
  m.advance(0)
  t.ok(m.play(clip))
  m.advance(0)
  t.ok(visible(m, key))
  StickMUD.app.stop()
  t.ok(not m.widget(key) and not StickMUD.watch.playing())
  m.finish(clip)
  m.advance(1)
  m.start()
  m.advance(0)
  t.eq(front(), "map")
end)

-- ---- Moments ------------------------------------------------------------------------------------------------

local function moment(m, event)
  m.receive("Game.Info", { event = event })
  m.advance(0)
end

t.test("a moment shows for three seconds over the side column, and the map stays", function()
  local m = window()
  moment(m, "level")
  t.eq(words(m, "sm_moment_words"), "You gained a level")
  local banner, side = m.widget("sm_moment"), m.widget("sm_sideTop")
  t.eq({ banner.x, banner.y, banner.w, banner.h }, { side.x, side.y, side.w, 64 })
  t.ok(m.widget("sm_moment_back").z > m.widget("sm_map").z)
  t.ok(visible(m, "sm_map"))
  t.eq(m.widget("sm_moment_words").liveRegion, "polite")
  t.has(m.widget("sm_moment_icon").style, "level")
  m.advance(2.9)
  t.ok(visible(m, "sm_moment_words"))
  m.advance(0.2)
  t.ok(not visible(m, "sm_moment_words") and not visible(m, "sm_moment_back"))
  -- Else a screen reader would not say the same words again.
  t.eq(m.widget("sm_moment_words").text:gsub("<[^>]*>", ""), "")
end)

t.test("what is drawn during a moment does not cover it", function()
  local m = window()
  moment(m, "level")
  StickMUD.panels.open("room")
  StickMUD.panels.open("watch")
  m.play(clip)
  m.advance(0)
  t.ok(m.widget("sm_moment_back").z > m.widget("sm_panel_watch_line").z)
end)

t.test("in Quiet a moment shows above the strip", function()
  local m = window()
  mode(m, "quiet")
  moment(m, "flag_red")
  local banner, strip, rail = m.widget("sm_moment"), m.widget("sm_strip"), m.widget("sm_rail")
  t.eq(words(m, "sm_moment_words"), "You took the red flag")
  t.eq({ banner.y + banner.h, banner.x + banner.w }, { strip.y, rail.x })
end)

t.test("one moment follows another, the same one waits once, and a click ends it", function()
  local m = window()
  moment(m, "level")
  m.advance(1)
  moment(m, "egg_white")
  for _ = 1, 20 do
    moment(m, "zombie")
  end
  t.eq(words(m, "sm_moment_words"), "You gained a level")
  m.advance(2)
  t.eq(words(m, "sm_moment_words"), "You found an egg")
  m.click("sm_moment_back")
  m.advance(0)
  t.eq(words(m, "sm_moment_words"), "A zombie falls")
  m.advance(3)
  t.ok(not visible(m, "sm_moment_words"))
end)

t.test("every word the game sends has a banner that fits, and no other word has one", function()
  for _, size in ipairs({ { 1100, 700 }, { 1920, 1080 } }) do
    local m = window({ width = size[1], height = size[2] })
    for _, event in ipairs({
      "level", "rank", "rip", "boom", "zombie", "trooper", "turkey", "werewolf", "snowflake_common",
      "snowflake_special", "egg_white", "egg_colored", "clover3", "clover4", "flag_white", "flag_red", "flag_blue",
      "delivery",
    }) do
      moment(m, event)
      local label = m.widget("sm_moment_words")
      t.ok(label.visible, event)
      t.ok(not label.text:find("…", 1, true), event)
      t.ok(select(2, label.text:gsub("<br>", "")) <= 1, event .. " needs three lines")
      t.ok(getLabelSizeHint("sm_moment_words") <= label.w, event .. " is cut")
      m.advance(3)
      t.ok(not visible(m, "sm_moment_words"), event)
    end
    moment(m, "comet")
    t.ok(not visible(m, "sm_moment"))
  end
end)

t.test("a moment stays under a popup, and beside a video", function()
  local m = window()
  m.play(clip)
  m.advance(0)
  moment(m, "level")
  local banner = m.widget("sm_moment")
  t.ok(visible(m, key))
  t.ok(not overlap(banner, m.widget(key)), "the video would lie over it")
  m.advance(3)
  m.finish(clip)
  m.advance(1)
  StickMUD.parts.confirm("Drop it?", "Drop", function() end)
  moment(m, "rank")
  t.ok(m.widget("sm_over_card").z > m.widget("sm_moment_back").z)
  t.ok(m.widget("sm_popup_question").z > m.widget("sm_moment_words").z)
end)

t.test("a moment does not outlast the GUI, and moves with the layout", function()
  local m = window()
  moment(m, "level")
  moment(m, "rank")
  mode(m, "quiet")
  local banner, strip = m.widget("sm_moment"), m.widget("sm_strip")
  t.eq(banner.y + banner.h, strip.y)
  StickMUD.app.stop()
  t.eq(m.timerCount(), 0)
  t.ok(not m.widget("sm_moment") and not StickMUD.parts.banner)
  m.start()
  m.advance(0)
  t.ok(not visible(m, "sm_moment"))
end)
