local t = require("harness")
local fixtures = require("fixtures")

local titles = {
  map = "Map", watch = "Watch", room = "Room", bag = "Bag", chat = "Chat", character = "Character",
  effects = "Effects", skills = "Skills", players = "Players", party = "Party", events = "Events", help = "Help",
  sound = "Sound", support = "Support", settings = "Settings",
}
local icons = { watch = "play", room = "god", support = "heart", settings = "gear", party = "players" }

-- A stand-in panel. It notes how often it was drawn and with what.
local function stand(id, more)
  local def = { id = id, title = titles[id], icon = icons[id] or id, topics = {}, draws = {} }
  function def.build(self, box)
    self.said = StickMUD.parts.label(box, "said", { 0, 0, "100%", 30 }, "text")
  end
  function def.draw(self, ...)
    self.draws[#self.draws + 1] = { ... }
  end
  for key, value in pairs(more or {}) do
    def[key] = value
  end
  StickMUD.panels.register(def)
  return def
end

local function window(options, prepare)
  local m = t.mudlet(options)
  local made = {}
  for _, id in ipairs({ "map", "room", "chat", "character", "players" }) do
    made[id] = stand(id)
  end
  if prepare then
    prepare(made, m)
  end
  m.start()
  m.advance(0)
  return m, made
end

local function mode(m, name)
  m.enter("main", "gui layout " .. name)
  m.advance(0)
end

local function visible(m, name)
  local widget = m.widget(name)
  return widget ~= nil and widget.visible
end

local function sm(m)
  local list = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.name:find("^sm_") and not widget.name:find("^sm_ruler_") then
      list[#list + 1] = widget
    end
  end
  return list
end

local function changesDuring(m, fn)
  local before = m.changes()
  fn()
  return m.changes() - before
end

-- ---- When a panel draws -------------------------------------------------------------------------------------

t.test("a hidden panel does not draw, and draws once with no topic when it is shown", function()
  local m = t.mudlet{}
  stand("map")
  local room = stand("room", { topics = { "vitals" } })
  m.start()
  m.advance(0)
  StickMUD.bus.emit("vitals")
  m.advance(0)
  t.eq(#room.draws, 0)
  t.ok(not m.widget("sm_panel_room"), "a panel nobody has seen was built")
  StickMUD.panels.show("room")
  m.advance(0)
  t.eq(room.draws, { {} })
  t.eq(StickMUD.panels.front("sideTop"), "room")
  t.ok(StickMUD.panels.isVisible("room"))
  t.ok(not StickMUD.panels.isVisible("map"))
end)

t.test("a visible panel draws with the topic and what came with it, on the next timer", function()
  local m = t.mudlet{}
  local chat = stand("chat", { topics = { "chat" } })
  m.start()
  m.advance(0)
  chat.draws = {}
  StickMUD.bus.emit("chat", "all", "line")
  t.eq(#chat.draws, 0)
  m.advance(0)
  t.eq(chat.draws, { { "chat", "all", "line" } })
end)

t.test("a panel that was put away before its turn does not draw", function()
  local m, made = window({}, function(made) made.map.topics = { "room" } end)
  local before = #made.map.draws
  StickMUD.bus.emit("room")
  StickMUD.panels.show("room")
  m.advance(0)
  t.eq(#made.map.draws, before)
end)

t.test("a panel that is put away, or fails to draw, is told so", function()
  local told = 0
  local m, made = window({}, function(made)
    made.map.topics = { "room" }
    function made.map:away() told = told + 1 end
  end)
  StickMUD.panels.show("room")
  t.eq(told, 1)
  StickMUD.panels.show("map")
  m.advance(0)
  function made.map:draw() error("no map today") end
  StickMUD.bus.emit("room")
  m.advance(0)
  t.eq(told, 2)
end)

t.test("what comes in one step is drawn once", function()
  local m = t.mudlet{}
  local topics = { topics = { "vitals", "room", "stats" } }
  local map, chat = stand("map", topics), stand("chat", topics)
  m.start()
  m.advance(0)
  map.draws, chat.draws = {}, {}
  for _, topic in ipairs(topics.topics) do
    StickMUD.bus.emit(topic)
  end
  m.advance(0)
  t.eq(map.draws, { {} })
  t.eq(chat.draws, { {} })
  -- Twice the same topic: its name still says what to draw, but which line it was does not.
  StickMUD.bus.emit("room", 1)
  StickMUD.bus.emit("room", 2)
  m.advance(0)
  t.eq(map.draws, { {}, { "room" } })
end)

t.test("a panel draws again when its size or the theme changes", function()
  local m, made = window()
  local before = #made.chat.draws
  local w = made.chat.w
  t.ok(w > 0 and made.chat.h > 0)
  m.resize(1700, 1000)
  m.advance(0)
  t.eq(#made.chat.draws, before + 1)
  t.ok(made.chat.w > w)
  t.eq(made.chat.w, made.chat.box:get_width())
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  t.eq(#made.chat.draws, before + 2)
  t.eq(#made.room.draws, 0)
end)

t.test("a panel that fails says so, and the others still draw", function()
  local m, made = window({}, function(made)
    made.map.draw = function() error("no such exit") end
    made.map.topics, made.chat.topics = { "room" }, { "room" }
  end)
  t.has(table.concat(m.debug, "\n"), "no such exit")
  local reported = #m.debug
  t.eq(m.widget("sm_panel_map_problem").text:gsub("<[^>]+>", ""), "This panel hit a problem.")
  t.ok(visible(m, "sm_panel_map_problem"))
  local before = #made.chat.draws
  StickMUD.bus.emit("room")
  m.advance(0)
  t.eq(#made.chat.draws, before + 1)
  t.eq(#m.debug, reported, "the same problem is reported once")
  made.map.draw = function() end
  StickMUD.bus.emit("room")
  m.advance(0)
  t.ok(not visible(m, "sm_panel_map_problem"))
end)

local function childrenOf(m, name)
  local count = 0
  for _, widget in ipairs(m.widgets()) do
    count = count + (widget.name:find("^" .. name .. "_") and 1 or 0)
  end
  return count
end

t.test("an error in any function of a panel costs that panel only", function()
  for _, name in ipairs({ "build", "draw", "tabs", "note", "available", "options", "news", "pickTab" }) do
    local m, made = window({}, function(made)
      made.map.topics, made.map[name] = { "room" }, function() error("broken " .. name) end
      if name == "pickTab" then
        made.map.tabs = function() return { { id = "a", title = "A" }, { id = "b", title = "B" } }, "a" end
      end
    end)
    t.eq(table.size(m.commands), 3, name)
    t.ok(StickMUD.panels.isVisible("chat"), name)
    t.eq(#made.chat.draws, 1, name)
    mode(m, "full")
    t.ok(StickMUD.panels.isVisible("character") and StickMUD.panels.isVisible("players"), name)
    if name == "pickTab" then
      m.click("sm_sideTop_own_tab_b")
    elseif name ~= "available" then
      m.click("sm_sideTop_menu")
      t.ok(m.widget("sm_popup_item1"), name)
      m.click("sm_over_outside")
    end
    mode(m, "quiet")
    StickMUD.bus.emit("room")
    StickMUD.bus.emit("room")
    m.advance(0)
    m.resize(1500, 900)
    mode(m, "balanced")
    t.eq(StickMUD.layout.r.mode, "balanced", name)
    t.ok(StickMUD.panels.isVisible("chat"), name)
    t.eq(StickMUD.panels.isVisible("map"), name ~= "available", name)
    t.eq(#m.debug, 1, name)
    t.has(m.debug[1], "broken " .. name)
    StickMUD.app.stop()
    t.eq(sm(m), {}, name)
  end
end)

t.test("a panel that answers with something unusable costs that panel only too", function()
  local answers = {
    tabs = { { { id = "a" } }, { { title = "A" } }, { { id = "a", title = "A", badge = "3" } }, "all" },
    options = { { { text = "Show exits" } }, { { onClick = function() end } } },
    note = { {} },
  }
  for name, list in pairs(answers) do
    for i, answer in ipairs(list) do
      local m = window({}, function(made) made.map[name] = function() return answer end end)
      t.ok(StickMUD.panels.isVisible("map") and StickMUD.panels.isVisible("chat"), name .. i)
      t.eq(table.size(m.commands), 3, name .. i)
      m.click("sm_sideTop_menu")
      t.ok(m.widget("sm_popup_item1"), name .. i)
      t.eq(#m.debug, 1, name .. i)
      t.eq(#m.takeErrors(), 1, name .. i)
    end
  end
  local picked
  local m = window({}, function(made)
    made.room.badge = "many"
    made.chat.tabs = function() return {} end
    made.chat.pickTab = function(_, id) picked = id end
  end)
  t.ok(visible(m, "sm_sideTop_tab_room"))
  m.click("sm_sideBottom_tab_chat")
  t.eq(picked, nil, "without tabs of its own a panel shows its title, which is none of them")
end)

t.test("a panel whose build fails waits until it is shown again, and starts over then", function()
  local builds = 0
  local m, made = window({}, function(made)
    made.map.topics = { "room" }
    made.map.build = function(_, box)
      builds = builds + 1
      for i = 1, 5 do
        StickMUD.parts.label(box, "part" .. i, { 0, 0, 10, 10 }, "text")
      end
      error("no map")
    end
  end)
  local count = childrenOf(m, "sm_panel_map")
  t.eq({ builds, count }, { 1, 6 })
  for _ = 1, 20 do
    StickMUD.bus.emit("room")
    m.advance(0)
  end
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  t.eq({ builds, childrenOf(m, "sm_panel_map") }, { 1, count })
  t.ok(visible(m, "sm_panel_map_problem"))
  for turn = 2, 4 do
    m.click("sm_rail_room")
    m.click("sm_rail_map")
    m.advance(0)
    t.eq({ builds, childrenOf(m, "sm_panel_map") }, { turn, count })
  end
  made.map.build = function(_, box) StickMUD.parts.label(box, "part1", { 0, 0, 10, 10 }, "text") end
  m.click("sm_rail_room")
  m.click("sm_rail_map")
  m.advance(0)
  t.eq(childrenOf(m, "sm_panel_map"), 1)
  t.eq(#made.map.draws, 1)
  t.eq(#m.debug, 1, "the same problem is reported once")
  t.has(m.debug[1], "no map")
end)

t.test("a panel may call its own fields what it likes", function()
  local own = { "shown", "built", "fresh", "level", "problem", "reported", "due", "kept" }
  local m, made = window({}, function(made)
    made.map.draw = function(self)
      for _, name in ipairs(own) do
        self[name] = { "mine" }
      end
    end
  end)
  mode(m, "full")
  m.click("sm_rail_room")
  m.click("sm_rail_map")
  m.advance(0)
  t.ok(StickMUD.panels.isVisible("map"))
  for _, name in ipairs(own) do
    t.eq(made.map[name], { "mine" }, name)
  end
end)

t.test("a panel that is not there is left out, and so is one that is not available", function()
  local m = window({}, function(made)
    made.players.available = function() return false end
    StickMUD.panels.defs.party, StickMUD.panels.defs.events, StickMUD.panels.defs.help = nil, nil, nil
  end)
  t.ok(visible(m, "sm_sideTop_tab_map"))
  t.ok(not m.widget("sm_sideTop_tab_watch"))
  t.ok(not m.widget("sm_rail_help"))
  t.ok(not visible(m, "sm_rail_players"))
  mode(m, "full")
  t.eq(StickMUD.panels.front("secondBottom"), nil)
  t.ok(visible(m, "sm_secondBottom_empty"))
end)

-- ---- The list -----------------------------------------------------------------------------------------------

local function listed(count)
  local rows = {}
  for i = 1, count do
    rows[i] = { key = "k" .. i, icon = "person", text = "Player " .. i, right = tostring(i), tip = "Look at " .. i,
      onClick = function() end }
  end
  return rows
end

local function listOf(m, options)
  local box = Geyser.Container:new({ name = "sm_box", x = 1000, y = 100, width = 300, height = 400 })
  return StickMUD.parts.list(box, options or { rowHeight = 30, empty = "Nobody else is here." })
end

local function rowsOf(m)
  local all, hidden = 0, 0
  for _, widget in ipairs(m.widgets()) do
    if widget.name:find("^sm_box_list_row%d+$") then
      all = all + 1
      hidden = hidden + (widget.visible and 0 or 1)
    end
  end
  return all, hidden
end

t.test("a list keeps its rows, and touches only what changed", function()
  local m = t.mudlet{}
  local list = listOf(m)
  list.set(listed(60))
  t.eq({ rowsOf(m) }, { 60, 0 })
  list.set(listed(40))
  t.eq({ rowsOf(m) }, { 60, 20 })
  t.eq(changesDuring(m, function() list.set(listed(40)) end), 0)
  local rows = listed(40)
  rows[7].right = "8"
  t.eq(changesDuring(m, function() list.set(rows) end), 1)
  t.eq(m.calls.deleteLabel or 0, 0)
end)

t.test("a new list asks for the scroll style again, which reaches only the boxes that are there", function()
  local m = t.mudlet{}
  local boxes
  local set = setProfileStyleSheet
  setProfileStyleSheet = function(css)
    boxes = m.widget("sm_box_list") and "list" or "none"
    return set(css)
  end
  listOf(m)
  t.eq(boxes, "list")
  t.has(m.profileStyle(), StickMUD.theme.css("scroll"))
end)

t.test("a row that moves takes its widgets along", function()
  local m = t.mudlet{}
  local list = listOf(m)
  list.set(listed(3))
  local rows = listed(3)
  table.remove(rows, 1)
  local writes = m.calls.echo
  list.set(rows)
  t.eq(m.calls.echo, writes, "nothing was written again")
  t.ok(not visible(m, "sm_box_list_row1"))
  t.eq(m.widget("sm_box_list_row2").y, 100)
end)

t.test("a click on a row runs what the row last said", function()
  local m = t.mudlet{}
  local list = listOf(m)
  local heard = {}
  local function rows(word)
    return { { key = "a", text = "A", onClick = function() heard[#heard + 1] = word end,
      actions = { { text = "get", tip = "Get it", onClick = function() heard[#heard + 1] = "get " .. word end } } } }
  end
  list.set(rows("one"))
  list.set(rows("two"))
  m.click("sm_box_list_row1")
  m.click("sm_box_list_row1_action1")
  t.eq(heard, { "two", "get two" })
  t.eq(m.widget("sm_box_list_row1_action1").accessibleName, "Get it")
end)

t.test("an empty list says what would fill it", function()
  local m = t.mudlet{}
  local list = listOf(m)
  list.set({})
  t.has(m.widget("sm_box_list_empty").text, "Nobody else is here.")
  t.ok(visible(m, "sm_box_list_empty"))
  list.set(listed(1))
  t.ok(not visible(m, "sm_box_list_empty"))
end)

t.test("a list escapes its text, shortens what does not fit, and keeps the whole of it for the tooltip", function()
  local m = t.mudlet{}
  local list = listOf(m)
  local long = "a <b>very</b> long name of a thing that lies here since the world was made and never moved"
  list.set({ { key = "a", text = long }, { key = "b", text = "<i>" }, { key = "h", text = "Things", heading = true } })
  t.has(m.widget("sm_box_list_row1_text").text, "a &lt;b&gt;very")
  t.has(m.widget("sm_box_list_row1_text").text, "…")
  t.has(m.widget("sm_box_list_row1").tooltip, "never moved")
  t.has(m.widget("sm_box_list_row2_text").text, "&lt;i&gt;")
  list.set({ { key = "a", text = long, note = "a thing" } })
  t.ok(StickMUD.parts.width("<b>" .. m.widget("sm_box_list_row1_text").text:match("<b>(.-)</b>") .. "</b>", 14)
    <= m.widget("sm_box_list_row1_text").w)
  t.ok((getLabelSizeHint("sm_box_list_row1_text")) <= m.widget("sm_box_list_row1_text").w)
end)

t.test("nothing at the right end of a row is nothing, also as an empty text", function()
  local m = t.mudlet{}
  local list = listOf(m)
  list.set({ { key = "a", text = "A", right = "55" } })
  t.ok(visible(m, "sm_box_list_row1_right"))
  list.set({ { key = "a", text = "A", right = "" } })
  t.ok(not visible(m, "sm_box_list_row1_right"))
  list.set({ { key = "a", text = "A", right = 7 } })
  t.ok(visible(m, "sm_box_list_row1_right"))
  t.has(m.widget("sm_box_list_row1_right").text, ">7<")
end)

t.test("a list with a box in pixels takes its rows and its empty words along", function()
  local m = t.mudlet{}
  local list = listOf(m, { rowHeight = 30, empty = "Nobody else is here.", box = { 10, 20, 200, 100 } })
  list.set({})
  local function box(name)
    local widget = m.widget(name)
    return { widget.x, widget.y, widget.w }
  end
  t.eq(box("sm_box_list_empty"), { 1010, 120, 200 })
  StickMUD.parts.place(list, 40, 60, 250, 100)
  t.eq(box("sm_box_list_empty"), { 1040, 160, 250 })
  list.set(listed(2))
  StickMUD.parts.place(list, 0, 0, 180, 100)
  t.eq(box("sm_box_list_row1"), { 1000, 100, 180 })
  StickMUD.parts.shown(list, false)
  t.ok(not visible(m, "sm_box_list_row1"))
end)

t.test("a note that wraps is shown in full, makes its row higher, and leaves the others as they are", function()
  local m = t.mudlet{}
  local list = listOf(m)
  local note = ("Ask a priest for it. "):rep(6) .. "<Now>"
  list.set({ { key = "a", text = "A", note = note, wraps = true, right = "5s", icon = "bad" }, { key = "b", text = "B" } })
  local text = m.widget("sm_box_list_row1_text")
  t.eq((text.text:gsub("<br>", " "):gsub("<[^>]*>", "")), "A " .. StickMUD.parts.escape(note))
  t.ok(select(2, getLabelSizeHint("sm_box_list_row1_text")) <= text.h)
  for line in text.text:match("<span[^>]*>(.*)</span>"):gmatch("[^<>]+") do
    t.ok(line == "br" or StickMUD.parts.width(line, 13) <= text.w, line)
  end
  t.ok(text.x + text.w <= m.widget("sm_box_list_row1_right").x)
  t.eq(m.widget("sm_box_list_row2").y, text.y + text.h)
  t.eq(m.widget("sm_box_list_row2").h, 30)
  list.set({ { key = "a", text = "A", wraps = true }, { key = "b", text = "B" } })
  t.eq(m.widget("sm_box_list_row1").h, 30, "no note, no more height")
  list.set({ { key = "a", text = "A", note = "B", wraps = true } })
  t.ok(m.widget("sm_box_list_row1").h >= 14 * 1.4 + 13 * 1.4, "room for two lines at least")
end)

t.test("new values alone write no more than that, until one needs another width", function()
  local m = t.mudlet{}
  local list = listOf(m)
  list.set({ { key = "a", text = "A", right = "12s" }, { key = "b", text = "B", right = "30s" }, { key = "c", text = "C" } })
  t.eq(changesDuring(m, function() list.values({ a = "11s", b = "30s" }) end), 1)
  t.has(m.widget("sm_box_list_row1_right").text, ">11s<")
  local wide = m.widget("sm_box_list_row1_right").w
  list.values({ a = "9s", b = "", gone = "1s" })
  t.has(m.widget("sm_box_list_row1_right").text, ">9s<")
  t.ok(m.widget("sm_box_list_row1_right").w < wide)
  t.ok(not visible(m, "sm_box_list_row2_right"))
  t.eq(m.widget("sm_box_list_row1").w, 300)
  StickMUD.parts.place(list, 0, 0, 200, 400)
  t.has(m.widget("sm_box_list_row1_right").text, ">9s<")
end)

-- ---- Modes --------------------------------------------------------------------------------------------------

t.test("the mark steps through the modes", function()
  local m = window()
  local function now()
    return StickMUD.layout.r.mode
  end
  t.eq(now(), "balanced")
  m.click("sm_rail_mark")
  t.eq(now(), "full")
  m.click("sm_rail_mark")
  t.eq(now(), "quiet")
  t.eq(m.borders().right, 46)
  m.click("sm_rail_mark")
  t.eq(now(), "balanced")
end)

t.test("the alias chooses a mode, or takes the next one, and is not sent to the game", function()
  local m = window()
  m.enter("main", "gui layout quiet")
  t.eq(StickMUD.settings.get("mode"), "quiet")
  m.enter("main", "gui layout")
  t.eq(StickMUD.settings.get("mode"), "balanced")
  m.enter("main", "gui layout full")
  t.eq(StickMUD.settings.get("mode"), "full")
  t.eq(m.sent, {})
  m.enter("main", "gui layout huge")
  t.eq(m.sent, { "gui layout huge" })
end)

t.test("Mudlet's menu has the three modes while the GUI runs", function()
  local m = window()
  t.eq(table.size(m.commands), 3)
  m.command("Quiet layout")
  t.eq(StickMUD.settings.get("mode"), "quiet")
  StickMUD.app.stop()
  t.eq(table.size(m.commands), 0)
end)

t.test("a Mudlet without a command menu works too", function()
  local m = t.mudlet{}
  addCommand = nil
  stand("map")
  m.start()
  m.advance(0)
  m.click("sm_sideTop_menu")
  m.click("sm_over_outside")
  StickMUD.app.stop()
end)

t.test("a window that is too small for a mode says why nothing changed", function()
  local m = window({ width = 1100 })
  t.eq(StickMUD.layout.r.mode, "balanced")
  m.click("sm_rail_mark")
  t.eq(StickMUD.layout.r.mode, "balanced")
  t.has(m.widget("sm_rail_mark").tooltip, "The window is too small for Full.")
  t.has(m.main().text, "The window is too small for Full.")
  m.resize(1440, 900)
  t.eq(StickMUD.layout.r.mode, "full")
  t.ok(not m.widget("sm_rail_mark").tooltip:find("too small", 1, true))
end)

t.test("no click on the mark is without an answer in a small window", function()
  local m = window({ width = 1000, height = 700 })
  t.eq(StickMUD.layout.r.mode, "quiet")
  local function answer()
    local before = #m.main().text
    m.click("sm_rail_mark")
    t.eq(StickMUD.layout.r.mode, "quiet")
    return (m.main().text:sub(before + 1):gsub("^%s+", ""):gsub("%s+$", ""))
  end
  t.eq(answer(), "The window is too small for Full.")
  t.eq(answer(), "The layout stays Quiet. The window is too small for Full.")
  t.eq(answer(), "The window is too small for Balanced.")
  local before = m.main().text
  StickMUD.app.setMode("quiet")
  t.eq(m.main().text, before, "Quiet was asked for by name, and it is there")
  m.resize(1440, 900)
  mode(m, "quiet")
  mode(m, "quiet")
  m.click("sm_rail_mark")
  t.eq(m.main().text, before, "with room there is nothing to explain")
end)

-- ---- The rail -----------------------------------------------------------------------------------------------

t.test("a rail icon brings its panel to the front, or opens and closes it as a drawer", function()
  local m = window()
  t.eq(StickMUD.panels.front("sideTop"), "map")
  m.click("sm_rail_room")
  t.eq(StickMUD.panels.front("sideTop"), "room")
  t.eq(StickMUD.settings.get("front").sideTop, "room")
  t.ok(not visible(m, "sm_drawer"))
  mode(m, "quiet")
  local borders = m.borders()
  t.ok(not visible(m, "sm_panel_room"))
  m.click("sm_rail_room")
  t.ok(visible(m, "sm_drawer") and visible(m, "sm_panel_room"))
  t.eq(m.borders(), borders)
  t.eq(StickMUD.drawer.id, "room")
  m.click("sm_rail_room")
  t.ok(not visible(m, "sm_drawer") and not visible(m, "sm_panel_room"))
end)

t.test("a drawer lies beside the rail, over the game, and has a button that closes it", function()
  local m = window()
  m.click("sm_rail_character")
  local r = StickMUD.layout.r
  local drawer = m.widget("sm_drawer")
  t.eq({ drawer.x, drawer.y, drawer.w, drawer.h }, { r.drawer.x, r.drawer.y, r.drawer.w, r.drawer.h })
  t.ok(visible(m, "sm_panel_character"))
  m.click("sm_rail_players")
  t.ok(visible(m, "sm_panel_players") and not visible(m, "sm_panel_character"))
  m.click("sm_drawer_close")
  t.ok(not visible(m, "sm_drawer"))
end)

t.test("Party has a rail icon only when no panel of its slot has one", function()
  local m = window()
  mode(m, "quiet")
  StickMUD.panels.move("players", "sideBottom")
  StickMUD.panels.move("events", "sideBottom")
  t.ok(not visible(m, "sm_rail_party"), "Players and Events are on the rail")
  StickMUD.panels.move("players", "secondBottom")
  StickMUD.panels.move("events", "secondBottom")
  t.ok(not visible(m, "sm_rail_party"))
  StickMUD.panels.hide("players")
  t.ok(not visible(m, "sm_rail_party"), "Events still opens its slot")
  StickMUD.panels.hide("events")
  t.ok(visible(m, "sm_rail_party"))
  m.click("sm_rail_party")
  m.advance(0)
  t.eq({ StickMUD.drawer.id, visible(m, "sm_panel_party") }, { "party", true })
  StickMUD.panels.show("events")
  t.ok(not visible(m, "sm_rail_party"))
end)

t.test("a drawer closes when its panel gets a place of its own", function()
  local m = window()
  m.click("sm_rail_players")
  t.ok(visible(m, "sm_drawer"))
  mode(m, "full")
  t.ok(not visible(m, "sm_drawer"))
  t.eq(StickMUD.panels.front("secondBottom"), "players")
  local panel, slot = m.widget("sm_panel_players"), StickMUD.layout.r.slots.secondBottom
  t.ok(panel.visible and panel.x >= slot.x and panel.x + panel.w <= slot.x + slot.w and panel.y > slot.y)
end)

t.test("a drawer's panel that is gone leaves the drawer, and one that the player hid stays hidden", function()
  local here = true
  local m = window({}, function(made)
    made.room.available = function() return here end
  end)
  StickMUD.panels.hide("room")
  StickMUD.panels.open("room")
  m.advance(0)
  t.eq(StickMUD.drawer.id, "room")
  here = false
  StickMUD.panels.arrange()
  m.advance(0)
  t.eq({ StickMUD.drawer.id, visible(m, "sm_drawer") }, { nil, false })
  t.eq(StickMUD.settings.get("hidden"), { room = true })
end)

t.test("every rail icon has a tooltip and the same accessible name", function()
  local m = window()
  local seen = 0
  for _, widget in ipairs(m.widgets()) do
    if widget.name:find("^sm_rail_%a+$") and widget.name ~= "sm_rail_back" then
      seen = seen + 1
      t.ok(widget.tooltip and widget.tooltip ~= "", widget.name)
      t.eq(widget.accessibleName, widget.tooltip, widget.name)
    end
  end
  t.eq(seen, 14)
  t.has(m.widget("sm_rail_map").tooltip, "Map")
end)

t.test("a click on each icon of the rail does what the icon stands for", function()
  local m = window({ width = 1920, height = 1080 }, function()
    for id in pairs(titles) do
      stand(id)
    end
  end)
  m.receive("Char.Name", { name = "Rowena" })
  local clicked = 0
  for _, name in ipairs({ "quiet", "balanced", "full" }) do
    mode(m, name)
    for id in pairs(titles) do
      if id == "sound" then
        m.click("sm_rail_sound")
        m.click("sm_rail_sound", "RightButton")
      elseif visible(m, "sm_rail_" .. id) then
        clicked = clicked + 1
        m.click("sm_rail_" .. id)
      end
      m.advance(0)
      t.ok(StickMUD.panels.isVisible(id) or not visible(m, "sm_rail_" .. id), name .. ": " .. id)
    end
  end
  t.eq({ clicked, #m.sent }, { 3 * 12, 3 })
  m.click("sm_rail_mark")
  t.eq(StickMUD.settings.get("mode"), "quiet")
end)

t.test("something new in a hidden panel shows on the rail until the panel is shown", function()
  local m = window({}, function(made)
    made.chat.topics = { "chat" }
    made.chat.news = function(_, topic) return topic == "chat" end
  end)
  StickMUD.bus.emit("chat", "all", {})
  m.advance(0)
  t.ok(not visible(m, "sm_rail_chat_news"), "the chat is on screen")
  mode(m, "quiet")
  StickMUD.bus.emit("chat", "all", {})
  m.advance(0)
  t.ok(visible(m, "sm_rail_chat_news"))
  t.has(m.widget("sm_rail_chat").tooltip, "something new")
  m.click("sm_rail_chat")
  m.advance(0)
  t.ok(not visible(m, "sm_rail_chat_news"))
  t.eq(m.widget("sm_rail_chat").tooltip, "Chat")
  m.click("sm_rail_chat")
  t.ok(not visible(m, "sm_rail_chat_news"), "seen is seen")
end)

t.test("a hidden panel hears of every event, not only of the first", function()
  local m, made = window({}, function(made)
    made.room.topics, made.room.badge = { "chat" }, 0
    made.room.news = function(self)
      self.badge = self.badge + 1
      StickMUD.panels.tabs("room")
      return true
    end
  end)
  for _ = 1, 3 do
    StickMUD.bus.emit("chat")
  end
  t.eq(made.room.badge, 3)
  t.has(m.widget("sm_sideTop_tab_room").accessibleName, "3 new")
  t.ok(visible(m, "sm_sideTop_tab_room_badge"))
  t.ok(visible(m, "sm_rail_room_news"))
end)

t.test("the panels on screen are marked on the rail", function()
  local m = window()
  t.ok(visible(m, "sm_rail_map_on") and visible(m, "sm_rail_chat_on"))
  t.ok(not visible(m, "sm_rail_room_on"))
  m.click("sm_rail_room")
  t.ok(visible(m, "sm_rail_room_on") and not visible(m, "sm_rail_map_on"))
end)

t.test("the rail stays inside a low window", function()
  local m = window({ width = 1000, height = 420 }, function()
    for id in pairs(titles) do
      stand(id)
    end
  end)
  local r = StickMUD.layout.r.rail
  local below = 0
  for _, widget in ipairs(m.widgets()) do
    if widget.name:find("^sm_rail_%a+$") and widget.visible then
      t.ok(widget.y >= below and widget.y + widget.h <= r.y + r.h, widget.name)
    end
  end
end)

-- ---- The speaker --------------------------------------------------------------------------------------------

t.test("the speaker turns all sound off and on", function()
  local m = window({}, function() stand("sound") end)
  m.receive("Char.Name", { name = "Rowena" })
  t.eq(StickMUD.sound.known, nil)
  t.eq(m.widget("sm_rail_sound").tooltip, "Turn sound off. Right-click for more.")
  m.click("sm_rail_sound")
  t.eq(m.sent, { "\\media off" })
  t.eq(StickMUD.sound.known, "off")
  t.has(m.widget("sm_rail_sound_icon").style, "/sound_off-")
  t.eq(m.widget("sm_rail_sound").tooltip, "Turn sound on. Right-click for more.")
  m.click("sm_rail_sound")
  t.eq(m.sent, { "\\media off", "\\media on" })
  t.eq(StickMUD.sound.known, "on")
  t.ok(not m.widget("sm_rail_sound_icon").style:find("sound_off", 1, true))
  m.click("sm_rail_sound", "RightButton")
  t.eq(#m.sent, 2)
  t.eq(StickMUD.drawer.id, "sound")
end)

t.test("the speaker does not promise a panel that is not there", function()
  local m = window({}, function() StickMUD.panels.defs.sound = nil end)
  t.eq(m.widget("sm_rail_sound").tooltip, "Turn sound off.")
  m.click("sm_rail_sound", "RightButton")
  t.eq(m.sent, {})
end)

t.test("sound that plays shows that sound is on", function()
  local m = window()
  local sound = StickMUD.sound
  m.raise("sysMediaStarted", "intro.mp4", "/media", "video", "clip", "")
  t.eq(sound.known, nil)
  t.eq(sound.playing, {})
  m.raise("sysMediaStarted", "rain.mp3", "/media", "music", "weather", "")
  t.eq(sound.known, "on")
  t.eq(sound.playing, { { key = "weather", name = "rain.mp3", path = "/media", type = "music" } })
  m.raise("sysMediaStarted", "bell.wav", "/media", "sound", "", "")
  t.eq(#sound.playing, 2)
  m.raise("sysMediaFinished", "bell.wav", "/media", "sound", "other", "")
  t.eq(#sound.playing, 2)
  m.raise("sysMediaFinished", "rain.mp3", "/media", "music", "weather", "")
  t.eq(#sound.playing, 1)
end)

t.test("a paused sound does not play until it goes on", function()
  local m = window()
  m.raise("sysMediaStarted", "rain.mp3", "/media/rain.mp3", "music", "weather", "")
  local page = StickMUD.sound
  local drawn = 0
  StickMUD.bus.on("sound", "test", function() drawn = drawn + 1 end)
  m.raise("sysMediaPaused", "rain.mp3", "/media/rain.mp3", "music", "weather", "")
  t.eq({ page.playing, drawn }, { {}, 1 })
  m.raise("sysMediaStarted", "rain.mp3", "/media/rain.mp3", "music", "weather", "")
  t.eq({ #page.playing, drawn }, { 1, 2 })
end)

t.test("sounds of one name in other folders or of other types are told apart", function()
  local m = window()
  local function says(event, path, kind)
    m.raise(event, "hit.wav", path, kind, "", "")
  end
  says("sysMediaStarted", "/media/combat/hit.wav", "sound")
  says("sysMediaStarted", "/media/spells/hit.wav", "sound")
  says("sysMediaStarted", "/media/spells/hit.wav", "music")
  t.eq(#StickMUD.sound.playing, 3)
  says("sysMediaFinished", "/media/spells/hit.wav", "music")
  says("sysMediaFinished", "/media/spells/hit.wav", "sound")
  t.eq(StickMUD.sound.playing, { { key = "", name = "hit.wav", path = "/media/combat/hit.wav", type = "sound" } })
end)

t.test("music that was asked for again under another key ends under that key", function()
  local m = window()
  m.raise("sysMediaStarted", "rain.mp3", "/media/rain.mp3", "music", "a", "")
  m.raise("sysMediaFinished", "rain.mp3", "/media/rain.mp3", "music", "b", "")
  t.eq(StickMUD.sound.playing, {})
end)

t.test("what the speaker says offline is forgotten, because the game never heard it", function()
  local m = window({ connected = false })
  m.click("sm_rail_sound")
  t.eq(StickMUD.sound.known, nil)
  StickMUD.sound.known = "off"
  m.connect()
  t.eq(StickMUD.sound.known, nil)
  t.eq(m.widget("sm_rail_sound").tooltip, "Turn sound off. Right-click for more.")
end)

t.test("a sound is in the list once, and none is after a new start", function()
  local m = window()
  m.raise("sysMediaStarted", "bell.wav", "/media", "sound", "weather", "")
  m.raise("sysMediaStarted", "bell.wav", "/media", "sound", "weather", "")
  t.eq(#StickMUD.sound.playing, 1)
  m.raise("sysMediaStarted", "bell.wav", "/media", "sound", "other", "")
  t.eq(#StickMUD.sound.playing, 2)
  m.start()
  t.eq(StickMUD.sound.playing, {})
end)

t.test("the speaker hears what the player or an alias sends", function()
  local m = window()
  m.receive("Char.Name", { name = "Rowena" })
  m.enter("main", "media off")
  t.eq(StickMUD.sound.known, "off")
  send("media on")
  t.eq(StickMUD.sound.known, "on")
  send(" MEDIA  off ")
  t.eq(StickMUD.sound.known, "off")
  send("say media on")
  t.eq(StickMUD.sound.known, "off")
  m.raise("sysMediaStarted", "bell.wav", "/media", "sound", "", "")
  m.disconnect()
  t.eq(StickMUD.sound.known, nil)
  t.eq(StickMUD.sound.playing, {})
  t.eq(m.widget("sm_rail_sound").tooltip, "Turn sound off. Right-click for more.")
end)

-- ---- The strip ----------------------------------------------------------------------------------------------

local function vitals(changes)
  return t.copy({ hp = 312, maxhp = 400, sp = 205, maxsp = 260, fp = 181, maxfp = 190, nl = 1, enemy = "None",
    enemyhealth = "0" }, changes)
end

local function plainText(widget)
  return (widget.text:gsub("<[^>]*>", ""))
end

t.test("before any data the strip says so", function()
  local m = window({ connected = false })
  t.eq(plainText(m.widget("sm_strip_note")), "Not connected")
  t.ok(visible(m, "sm_strip_note"))
  t.ok(not visible(m, "sm_strip_health") and not visible(m, "sm_strip_enemy"))
  m.connect()
  m.receive("Char.Vitals", vitals())
  m.advance(0)
  t.ok(not visible(m, "sm_strip_note"))
  t.eq(plainText(m.widget("sm_strip_health_value")), "312 / 400")
  t.eq(plainText(m.widget("sm_strip_spell_value")), "205 / 260")
  t.eq(plainText(m.widget("sm_strip_fatigue_value")), "181 / 190")
  m.disconnect()
  m.advance(0)
  t.ok(visible(m, "sm_strip_note") and not visible(m, "sm_strip_health"))
end)

t.test("a gauge fills by what is left", function()
  local m = window()
  m.receive("Char.Vitals", vitals({ hp = 100 }))
  m.advance(0)
  local track, fill = m.widget("sm_strip_health_track"), m.widget("sm_strip_health_fill")
  t.eq(track.h, 9)
  t.ok(math.abs(fill.w - track.w / 4) <= 1, fill.w .. " of " .. track.w)
  m.receive("Char.Vitals", vitals({ hp = 500 }))
  m.advance(0)
  t.eq(m.widget("sm_strip_health_fill").w, track.w)
  m.receive("Char.Vitals", vitals({ hp = -20 }))
  m.advance(0)
  t.ok(not visible(m, "sm_strip_health_fill"))
  t.eq(plainText(m.widget("sm_strip_health_value")), "-20 / 400")
end)

t.test("the enemy shows while there is one, with a bar only when its health is known", function()
  local m = window()
  m.receive("Char.Vitals", vitals())
  m.advance(0)
  t.ok(not visible(m, "sm_strip_enemy"))
  m.receive("Char.Vitals", vitals({ enemy = "Wraith & co", enemyhealth = "bad shape" }))
  m.advance(0)
  t.ok(visible(m, "sm_strip_enemy"))
  t.eq(plainText(m.widget("sm_strip_enemy_label")), "Wraith &amp; co")
  t.eq(plainText(m.widget("sm_strip_enemy_value")), "bad shape")
  t.ok(not StickMUD.state.vitals.enemy.percent or visible(m, "sm_strip_enemy_fill"))
  m.receive("Char.Vitals", vitals({ enemy = "Wraith", enemyhealth = "strangely calm" }))
  m.advance(0)
  t.eq(StickMUD.state.vitals.enemy.percent, nil)
  t.ok(visible(m, "sm_strip_enemy_label") and not visible(m, "sm_strip_enemy_track"))
end)

local function buffs(count, ends)
  local list = {}
  for i = 1, count do
    list[i] = { name = "ward " .. i, expires = ends and tostring(ends) or nil }
  end
  return list
end

local function effects(count, seconds)
  local list = {}
  for i = 1, count do
    list[i] = { id = "e" .. i, name = "Ward " .. i, kind = i == 2 and "affliction" or "buff",
      ends = seconds and StickMUD.timers.now() + seconds }
  end
  StickMUD.state.effects = list
  StickMUD.bus.emit("effects")
end

t.test("what does not fit leaves the strip: effects beyond three, then the portrait", function()
  local m = window({ width = 1000 })
  m.receive("Char.Vitals", vitals())
  effects(5)
  m.advance(0)
  local shown = 0
  for i = 1, 5 do
    shown = shown + (visible(m, "sm_strip_effect" .. i) and 1 or 0)
  end
  t.ok(shown <= 3 and shown >= 1)
  t.eq(plainText(m.widget("sm_strip_more")), "+" .. 5 - shown)
  t.ok(visible(m, "sm_strip_portrait"))
  m.resize(640, 700)
  m.advance(0)
  t.ok(not visible(m, "sm_strip_portrait"))
  local right = 0
  for _, name in ipairs({ "health", "spell", "fatigue" }) do
    local gauge = m.widget("sm_strip_" .. name)
    t.ok(gauge.visible and gauge.w >= 96 and gauge.x >= right, name)
    right = gauge.x + gauge.w
  end
  t.ok(right <= 640)
end)

t.test("the gauges write their numbers alike", function()
  local m = window({ width = 1000 })
  m.receive("Char.Vitals", vitals({ enemy = "Wraith" }))
  effects(5, 65)
  m.advance(0)
  t.eq(plainText(m.widget("sm_strip_health_value")), "312")
  t.eq(plainText(m.widget("sm_strip_spell_value")), "205")
  t.eq(plainText(m.widget("sm_strip_fatigue_value")), "181")
end)

t.test("three effects and a count fit at 1000 when there is no enemy", function()
  local m = window({ width = 1000 })
  m.receive("Char.Vitals", vitals())
  effects(5)
  m.advance(0)
  t.eq(plainText(m.widget("sm_strip_more")), "+2")
end)

t.test("effects give way until ten letters of the enemy's name can be read, or all of a shorter one", function()
  for width = 700, 1920, 61 do
    local m = window({ width = width })
    for name, least in pairs({ ["The troll king of the north"] = "The troll ", Troll = "Troll",
      ["Zoë Zoë Zoë"] = "Zoë Zoë Zo" }) do
      m.receive("Char.Vitals", vitals({ hp = 12345, maxhp = 20000, enemy = name, enemyhealth = "not in good shape" }))
      effects(20, 65)
      m.advance(0)
      local said, note = plainText(m.widget("sm_strip_enemy_label")), width .. ": "
      local chips = visible(m, "sm_strip_effect1")
      if chips or width > 900 then
        t.ok(said:sub(1, #least) == least or said == least:gsub(" $", "") .. "…", note .. said)
      end
      local right = m.widget("sm_strip_enemy").x + m.widget("sm_strip_enemy").w
      t.ok(right <= (chips and m.widget("sm_strip_effect1").x or m.widget("sm_strip_more").x), note .. "it is covered")
      t.ok(m.widget("sm_strip_health").w >= 96, note .. m.widget("sm_strip_health").w)
    end
  end
end)

t.test("effects count down once a second, and only while one has an end", function()
  local m = window()
  m.receive("Char.Vitals", vitals())
  effects(2)
  m.advance(0)
  t.eq(changesDuring(m, function() m.advance(5) end), 0)
  t.eq(StickMUD.timers.listeners.strip, nil)
  effects(1, 65)
  m.advance(0)
  t.has(plainText(m.widget("sm_strip_effect1")), "1m 05s")
  t.eq(changesDuring(m, function() m.advance(1) end), 1)
  t.has(plainText(m.widget("sm_strip_effect1")), "1m 04s")
  m.advance(70)
  t.eq(plainText(m.widget("sm_strip_effect1")):gsub("%s+$", ""), "Ward 1")
  t.eq(changesDuring(m, function() m.advance(5) end), 0)
end)

local function inRow(options, count, enemy)
  local m = window(options)
  StickMUD.settings.set("effectsRow", true)
  m.receive("Char.Vitals", vitals({ enemy = enemy }))
  effects(count, 65)
  m.advance(0)
  return m
end

local function shownEffects(m)
  local count = 0
  while visible(m, "sm_strip_effect" .. count + 1) do
    count = count + 1
  end
  return count
end

t.test("in a row of their own the effects are under the gauges, and more of them fit", function()
  local m = inRow({ width = 1000 }, 6, "Wraith")
  t.eq(shownEffects(m), 6)
  t.ok(not visible(m, "sm_strip_more"))
  local box, gauge, last = m.widget("sm_strip"), m.widget("sm_strip_health"), nil
  for i = 1, 6 do
    local chip = m.widget("sm_strip_effect" .. i)
    t.ok(chip.y >= gauge.y + gauge.h and chip.y + chip.h <= box.y + box.h, "effect " .. i .. " is not in its row")
    t.ok(not last or chip.x > last.x + last.w, "effect " .. i .. " covers the one before")
    last = chip
  end
  t.eq(m.widget("sm_strip_effect1").x, gauge.x)
  t.ok(visible(m, "sm_strip_enemy"))
  StickMUD.settings.set("effectsRow", false)
  m.advance(0)
  t.ok(shownEffects(m) <= 3)
  t.eq(plainText(m.widget("sm_strip_more")), "+" .. 6 - shownEffects(m))
end)

t.test("what does not fit in the row of the effects is counted at its end", function()
  for _, mode in ipairs({ "quiet", "full" }) do
    for width = 400, 1920, 95 do
      local m = inRow({ width = width }, 40, "Wraith")
      StickMUD.layout.setMode(mode)
      m.advance(0)
      local shown, more, note = shownEffects(m), m.widget("sm_strip_more"), mode .. " at " .. width
      t.ok(shown >= 1, note)
      t.eq(plainText(more), "+" .. 40 - shown, note)
      local last = m.widget("sm_strip_effect" .. shown)
      t.eq({ more.y, more.h }, { last.y, last.h }, note)
      t.ok(more.x > last.x + last.w and more.x + more.w <= width, note)
    end
  end
end)

t.test("the row of the effects is used to its last pixel", function()
  local m = inRow({ width = 1920 }, 8, "Wraith")
  local r, last = StickMUD.layout.r.strip, m.widget("sm_strip_effect8")
  local function widthOf(w)
    r.w = w
    StickMUD.strip.draw()
    return { shownEffects(m), visible(m, "sm_strip_more") and plainText(m.widget("sm_strip_more")) or "" }
  end
  local exact = last.x + last.w - r.x + 14
  t.eq(widthOf(exact), { 8, "" })
  t.eq(widthOf(exact - 1), { 7, "+1" })
  local more = m.widget("sm_strip_more")
  exact = more.x + more.w - r.x + 14
  t.eq(widthOf(exact), { 7, "+1" })
  t.eq(widthOf(exact - 1), { 6, "+2" })
end)

t.test("in their row the effects count down, and an edge has the color of the kind", function()
  local m = inRow({}, 2)
  t.has(plainText(m.widget("sm_strip_effect1")), "1m 05s")
  t.eq(changesDuring(m, function() m.advance(1) end), 2)
  t.has(plainText(m.widget("sm_strip_effect1")), "1m 04s")
  for i, token in ipairs({ "earth_fill", "fire_fill" }) do
    t.has(m.widget("sm_strip_effect" .. i).style, "border-left: 3px solid " .. StickMUD.theme.color(token))
  end
end)

t.test("a cooldown that ends leaves the strip without an error", function()
  local m = window()
  m.receive("Char.Vitals", vitals())
  m.receive("Char.Buffs.List", { { id = "b", name = "Swift", time = 30 } })
  m.receive("Char.Cooldowns.Add", { name = "Backstab", cooldown = { id = "c", duration = 3, remaining = 3 } })
  m.advance(0)
  local count = #StickMUD.state.effects
  t.has(plainText(m.widget("sm_strip_effect" .. count)), "Backstab")
  -- The state's turn on the timer may come first. Then the strip has a chip without an effect until it draws.
  local now = StickMUD.timers.now
  StickMUD.timers.now = function() return now() + 3 end
  local swift = m.widget("sm_strip_effect1").text
  StickMUD.timers.listeners.state()
  t.eq(#StickMUD.state.effects, count - 1)
  StickMUD.timers.listeners.strip()
  StickMUD.timers.now = now
  t.ok(m.widget("sm_strip_effect1").text ~= swift)
  m.advance(4)
  t.ok(not visible(m, "sm_strip_effect" .. count))
  t.eq(m.debug, {})
end)

t.test("a cooldown has another shape than an effect that runs", function()
  local m = window()
  m.receive("Char.Vitals", vitals())
  StickMUD.state.effects = { { id = "a", name = "A", kind = "buff" }, { id = "b", name = "B", kind = "affliction" },
    { id = "c", name = "C", kind = "cooldown", ends = StickMUD.timers.now() + 9 } }
  StickMUD.bus.emit("effects")
  m.advance(0)
  local drawings = {}
  for i = 1, 3 do
    drawings[i] = m.widget("sm_strip_effect" .. i .. "_sign").style:match("/icons/(%a+)%-") or "square"
  end
  t.eq(drawings, { "square", "bad", "soon" })
end)

t.test("a bad effect differs from a good one by its sign and its words", function()
  local m = window()
  m.receive("Char.Vitals", vitals())
  effects(2)
  m.advance(0)
  t.ok(m.widget("sm_strip_effect1_sign").style ~= m.widget("sm_strip_effect2_sign").style)
  t.has(m.widget("sm_strip_effect2").accessibleName, "affliction")
end)

-- ---- Tabs and menus -----------------------------------------------------------------------------------------

t.test("a tab brings its panel to the front, and the front tab looks different", function()
  local m = window()
  m.click("sm_sideTop_tab_room")
  m.advance(0)
  t.eq(StickMUD.panels.front("sideTop"), "room")
  t.has(m.widget("sm_sideTop_tab_room").style, "font-weight: bold")
  t.has(m.widget("sm_sideTop_tab_map").style, "font-weight: normal")
  t.ok(visible(m, "sm_sideTop_tab_room_notch") and not visible(m, "sm_sideTop_tab_map_notch"))
  t.has(m.widget("sm_sideTop_tab_room").accessibleName, "open")
end)

local function menu(m)
  local texts, names = {}, {}
  for i = 1, 20 do
    local item = m.widget("sm_popup_item" .. i)
    if item then
      texts[i] = item.accessibleName
      names[item.accessibleName] = item.name
    end
  end
  return texts, names
end

t.test("a panel's menu moves it, hides it and sizes its text", function()
  local m, made = window({}, function(made)
    made.room.options = function() return { { text = "Show exits", onClick = function() end } } end
  end)
  m.click("sm_rail_room")
  m.click("sm_sideTop_menu")
  local texts, names = menu(m)
  t.eq(texts, { "Show exits", "Move to bottom", "Smaller text", "Larger text", "Hide" })
  m.click(names["Larger text"])
  m.advance(0)
  t.eq(made.room.textSize, 15)
  t.eq(StickMUD.settings.get("textSize").room, 15)
  t.ok(not m.widget("sm_popup"), "a menu closes with its choice")
  m.click("sm_sideTop_menu")
  m.click(select(2, menu(m))["Move to bottom"])
  m.advance(0)
  t.eq(StickMUD.panels.front("sideBottom"), "room")
  t.ok(visible(m, "sm_panel_room"))
  t.eq(StickMUD.panels.front("sideTop"), "map")
  m.click("sm_sideBottom_menu")
  local before = #m.main().echoes
  m.click(select(2, menu(m))["Hide"])
  m.advance(0)
  t.eq(#m.main().echoes, before + 1)
  t.has(m.main().text, "Hidden. Settings shows it again.")
  t.eq(StickMUD.settings.get("hidden"), { room = true })
  t.eq(StickMUD.panels.front("sideBottom"), "chat")
  t.ok(not visible(m, "sm_panel_room"))
  t.ok(not visible(m, "sm_rail_room") and not visible(m, "sm_rail_room_icon"))
  -- What opens it all the same, such as Mudlet's own Map button does for the map, shows it as a drawer.
  StickMUD.panels.open("room")
  m.advance(0)
  t.eq(StickMUD.drawer.id, "room")
  m.click("sm_drawer_menu")
  m.click(select(2, menu(m))["Put back"])
  m.advance(0)
  t.eq(StickMUD.panels.front("sideBottom"), "room")
  t.ok(not visible(m, "sm_drawer") and visible(m, "sm_rail_room"))
end)

t.test("a popup closes on Escape, on a click outside it, and when the window changes", function()
  local m = window()
  local commands = table.size(m.commands)
  local function open()
    m.click("sm_sideTop_menu")
    t.ok(visible(m, "sm_over_card"))
    local card = m.widget("sm_over_card")
    t.ok(card.x >= 0 and card.y >= 0 and card.x + card.w <= 1440 and card.y + card.h <= 900)
  end
  open()
  m.command("Escape")
  t.ok(not m.widget("sm_popup"))
  t.eq(table.size(m.commands), commands)
  open()
  m.click("sm_over_outside")
  t.ok(not m.widget("sm_popup"))
  open()
  m.resize(1300, 900)
  t.ok(not m.widget("sm_popup"))
  open()
  StickMUD.parts.confirm("Sure?", "Yes", function() end)
  m.click("sm_over_outside")
  t.ok(not m.widget("sm_popup"), "one at a time")
  t.eq(table.size(m.commands), commands, "the first one left its Escape behind")
end)

t.test("what a panel makes while a popup is open stays under the popup", function()
  local m = window({}, function(made)
    made.map.topics = { "room" }
    made.map.draw = function(self, topic)
      if topic then
        StickMUD.parts.label(self.box, "late", { 0, 0, 50, 50 }, "sunk")
      end
    end
  end)
  m.click("sm_sideTop_menu")
  StickMUD.bus.emit("room")
  m.advance(0)
  t.ok(m.widget("sm_popup_item1").z > m.widget("sm_over_card").z)
  t.ok(m.widget("sm_over_outside").z > m.widget("sm_panel_map_late").z)
end)

t.test("a new effect and a new icon stay under an open popup", function()
  local m = window()
  m.receive("Char.Vitals", vitals())
  m.advance(0)
  m.click("sm_sideTop_menu")
  effects(1)
  stand("bag")
  m.advance(0)
  t.ok(visible(m, "sm_strip_effect1") and visible(m, "sm_rail_bag"))
  for _, name in ipairs({ "sm_strip_effect1", "sm_strip_effect1_sign", "sm_rail_bag", "sm_rail_bag_icon" }) do
    t.ok(m.widget(name).z < m.widget("sm_over_outside").z, name)
  end
  t.ok(m.widget("sm_popup_item1").z > m.widget("sm_over_card").z)
end)

t.test("a popup beside something leaves that free, and can take a new place when the window changes", function()
  local m = window()
  local free, moves, popup = { x = 900, y = 200, w = 300, h = 400 }, 0, nil
  popup = StickMUD.parts.popup(free, 200, 100, function() end, { side = true, moved = function()
    moves = moves + 1
  end })
  popup.place(free, 200, 100, free)
  local function card()
    local at = m.widget("sm_over_card")
    return { at.x, at.y, at.w, at.h }
  end
  t.eq(card(), { 700, 200, 200, 100 })
  local covered = 0
  for i = 1, 4 do
    local side = m.widget("sm_over_outside" .. (i > 1 and i or ""))
    t.ok(side.x + side.w <= 900 or side.x >= 1200 or side.y + side.h <= 200 or side.y >= 600, side.name)
    covered = covered + side.w * side.h
  end
  t.eq(covered, 1440 * 900 - 300 * 400)
  popup.place(free, 200, 450, free)
  t.eq(card(), { 700, 150, 200, 450 }, "no lower than what it stands beside")
  popup.place({ x = 100, y = 200, w = 300, h = 400 }, 200, 100, nil)
  t.eq(card(), { 400, 200, 200, 100 }, "at the right when the left has no room")
  t.ok(not visible(m, "sm_over_outside2"))
  t.eq({ m.widget("sm_over_outside").w, m.widget("sm_over_outside").h }, { 1440, 900 })
  m.resize(1300, 900)
  t.eq({ moves, popup.closed or false }, { 1, false })
  m.click("sm_over_outside")
  t.ok(popup.closed and not m.widget("sm_popup"))
end)

t.test("a question runs its answer once, and Cancel does nothing", function()
  local m = window()
  local asked = 0
  local function ask()
    StickMUD.parts.confirm("Drop the <Lantern>?", "Drop it", function() asked = asked + 1 end)
  end
  ask()
  t.has(m.widget("sm_popup_question").text, "&lt;Lantern&gt;")
  m.click("sm_popup_no")
  t.eq(asked, 0)
  ask()
  m.click("sm_popup_yes")
  t.eq(asked, 1)
  t.ok(not m.widget("sm_popup"))
end)

t.test("a panel alone in its place shows its own tabs there", function()
  local m, made = window({}, function(made)
    made.chat.tab = "all"
    made.chat.tabs = function(self)
      return { { id = "all", title = "All" }, { id = "tells", title = "Tells", badge = 3 } }, self.tab
    end
    made.chat.pickTab = function(self, id) self.tab = id end
  end)
  t.ok(not m.widget("sm_sideBottom_tab_chat"))
  t.has(m.widget("sm_sideBottom_tab_tells").accessibleName, "3 new")
  m.click("sm_sideBottom_tab_tells")
  m.advance(0)
  t.eq(made.chat.tab, "tells")
  t.ok(visible(m, "sm_sideBottom_tab_tells_notch"))
  -- With another panel beside it, its tabs take a row of their own.
  local h = made.chat.h
  StickMUD.panels.move("room", "sideBottom")
  StickMUD.panels.show("chat")
  m.advance(0)
  t.ok(visible(m, "sm_sideBottom_tab_chat") and visible(m, "sm_sideBottom_own_tab_tells"))
  t.eq(made.chat.h, h - 32)
  -- Two banners, one right under the other, would look like one.
  t.ok(visible(m, "sm_sideBottom_tab_chat_notch") and not visible(m, "sm_sideBottom_own_tab_tells_notch"))
  t.has(m.widget("sm_sideBottom_own_tab_tells").style, "font-weight: bold")
  t.has(m.widget("sm_sideBottom_own_tab_tells").style, "border-bottom: 2px")
end)

local function chatty(made)
  made.chat.tab = "all"
  made.chat.tabs = function(self)
    local list = {}
    for i, title in ipairs({ "All", "Guild", "Clan", "Tells", "Local", "Newbie", "Party" }) do
      list[i] = { id = title:lower(), title = title, badge = title == "Party" and 4 or nil }
    end
    return list, self.tab
  end
  made.chat.pickTab = function(self, id) self.tab = id end
end

t.test("tabs that have no room are in the menu, and the row says how many there are", function()
  local m, made = window({ width = 1000, height = 700 }, chatty)
  m.click("sm_rail_chat")
  m.advance(0)
  local shown, last = 0, nil
  for _, id in ipairs({ "all", "guild", "clan", "tells", "local", "newbie", "party" }) do
    local tab = m.widget("sm_drawer_own_tab_" .. id)
    if tab and tab.visible then
      shown, last = shown + 1, tab
    end
  end
  t.ok(shown > 1 and shown < 7)
  local more, drawer = m.widget("sm_drawer_own_more"), m.widget("sm_drawer")
  t.ok(more.visible and more.x >= last.x + last.w and more.x + more.w <= drawer.x + drawer.w)
  t.eq(plainText(more), "+" .. 7 - shown)
  t.has(more.accessibleName, "Party")
  m.click("sm_drawer_menu")
  local texts, names = menu(m)
  t.eq(#texts, 7 - shown + 2)
  m.click(names["Party (4 new)"])
  m.advance(0)
  t.eq(made.chat.tab, "party")
  t.ok(visible(m, "sm_drawer_own_tab_party"), "the tab that is open always has its place")
  m.click("sm_drawer_own_more")
  texts, names = menu(m)
  t.eq(#texts, tonumber(plainText(m.widget("sm_drawer_own_more")):sub(2)))
  m.click(names[texts[1]])
  t.eq(made.chat.tab, texts[1]:lower())
end)

t.test("the count of the tabs without room tells that one of them has something new", function()
  local m, made = window({ width = 1000, height = 700 }, chatty)
  m.click("sm_rail_chat")
  m.advance(0)
  local more, news = m.widget("sm_drawer_own_more"), m.widget("sm_drawer_own_more_news")
  t.ok(news and news.visible, "no mark")
  t.ok(news.z > more.z and news.x > more.x and news.x + news.w < more.x + more.w and news.y > more.y)
  t.has(news.style, StickMUD.theme.color("fire_tint"))
  t.has(more.tooltip, "Party (4 new)")
  t.has(more.accessibleName, "Party (4 new)")
  m.click("sm_drawer_own_more")
  m.click("sm_popup_item1")
  t.ok(visible(m, "sm_drawer_own_more_news"))
  made.chat.tab = "party"
  StickMUD.panels.tabs("chat")
  t.ok(visible(m, "sm_drawer_own_more"))
  t.ok(not visible(m, "sm_drawer_own_more_news"), "what is new is on screen now")
  t.ok(not m.widget("sm_drawer_own_more").accessibleName:find("new)", 1, true))
end)

t.test("a row with room for all its tabs says nothing of more", function()
  local m = window({}, chatty)
  mode(m, "quiet")
  t.ok(not visible(m, "sm_drawer_own_more"))
  mode(m, "balanced")
  t.ok(visible(m, "sm_sideBottom_tab_party") ~= visible(m, "sm_sideBottom_more"))
  t.ok(not visible(m, "sm_sideTop_more"))
end)

t.test("a place without a panel has no menu button", function()
  local m = window({}, function(made)
    made.players.available = function() return false end
    StickMUD.panels.defs.party, StickMUD.panels.defs.events = nil, nil
  end)
  mode(m, "full")
  t.ok(not visible(m, "sm_secondBottom_menu") and visible(m, "sm_secondTop_menu"))
end)

-- ---- Parts --------------------------------------------------------------------------------------------------

t.test("text from the game cannot bring markup of its own", function()
  t.mudlet{}
  t.eq(StickMUD.parts.escape([[<b>"Rock" & 'Roll'</b>]]), "&lt;b&gt;&quot;Rock&quot; &amp; &#39;Roll&#39;&lt;/b&gt;")
  t.eq(StickMUD.parts.escape(12), "12")
  t.eq(StickMUD.parts.escape(nil), "")
end)

local function box(m)
  return m, Geyser.Container:new({ name = "sm_box", x = 0, y = 0, width = 200, height = 100 })
end

t.test("an input gives all its lines as one, and is emptied only by who uses it", function()
  for _, autoClear in ipairs({ false, true }) do
    local m, parent = box(t.mudlet{ autoClear = autoClear })
    local got, input, clears = {}, nil, false
    input = StickMUD.parts.input(parent, "a", { 0, 0, 200, 34 }, { hint = "Tell Orin", onEnter = function(text)
      got[#got + 1] = text
      if clears then
        input:clear()
      end
    end })
    t.ok(m.widget("sm_box_a").forgets, "Mudlet writes what is typed here to the disk")
    t.has(m.widget("sm_box_a").style, 'qproperty-placeholderText: "Tell Orin"; qproperty-accessibleName: "Tell Orin"')
    m.enter("sm_box_a", "one\r\n\ttwo")
    m.advance(0)
    t.eq({ got[1], input:getText() }, { "one two", "one\r\n\ttwo" })
    got, clears = {}, true
    m.enter("sm_box_a", "one\ntwo")
    m.advance(0)
    t.eq({ got, input:getText() }, { { "one two", "" }, "" })
    clears = false
    m.enter("sm_box_a", "three")
    input:hide()
    input:delete()
    m.advance(0)
    t.eq(m.widget("sm_box_a"), nil)
  end
end)

t.test("what is typed stands in the middle of an input at each text size, in one line, and stays there with the focus",
  function()
    local m, parent = box(t.mudlet{})
    local input = StickMUD.parts.input(parent, "a", { 0, 0, 10, 10 }, { hint = "Tell Orin", onEnter = function() end })
    for size = 10, 24 do
      for _, high in ipairs({ math.floor(size * 1.4) + 14, math.floor(size * 1.4) + 15 }) do
        input.setSize(size)
        StickMUD.parts.place(input, 0, 0, 200, high)
        local css = m.widget("sm_box_a").style
        t.has(css, "font-size: " .. size .. "px")
        local line = select(2, StickMUD.parts.width("Ag", size, "mono"))
        local at = {}
        for i, rule in ipairs({ "QPlainTextEdit{(.-)}", "QPlainTextEdit:focus{(.-)}" }) do
          local border, top, left = css:match(rule):match("border: (%d+)px.-padding: (%d+)px %d+px 0px (%d+)px")
          -- Mudlet leaves 2 pixels free around the text of a command line.
          local above = border + top + 2
          t.ok(math.abs(high - line - 2 * above) <= 1, string.format("text of %d in %d: %d above", size, high, above))
          t.ok(high - border - top - border >= line + 5, "less room than that lets the text scroll")
          at[i] = { above, border + left }
        end
        t.eq(at[1], at[2], "the text jumps")
      end
    end
    -- A line that wraps would show only its last row, below the end of the one before.
    t.has(m.widget("sm_box_a").style, 'qproperty-lineWrapMode: "NoWrap"; qproperty-horizontalScrollBarPolicy: '
      .. "ScrollBarAlwaysOff;")
  end)

t.test("a sheet makes each label once, and hides what a drawing does not ask for", function()
  local m, parent = box(t.mudlet{})
  local sheet = StickMUD.parts.sheet(parent)
  local first = sheet.label("a", "text", 0, 0, 50, 20, "one", 14)
  sheet.block("b", "line", 0, 20, 50, 1)
  sheet.finish()
  t.ok(sheet.label("a", "dim", 5, 0, 50, 20, "two", 14) == first)
  sheet.finish()
  t.eq({ m.widget("sm_box_a").x, m.widget("sm_box_a").visible, m.widget("sm_box_b").visible }, { 5, true, false })
  t.ok(m.widget("sm_box_b").clickthrough)
  t.eq((StickMUD.parts.wrap({ { text = "<a>", style = "link" } }, 200, 14)), StickMUD.parts.link("<a>"))
end)

t.test("a tooltip reads as written, with the same words for a screen reader", function()
  local m = t.mudlet{}
  local box = Geyser.Container:new({ name = "sm_box", x = 0, y = 0, width = 100, height = 100 })
  local label = StickMUD.parts.label(box, "a", { 0, 0, 10, 10 }, "text")
  StickMUD.parts.tip(label, "Look at Orin")
  t.eq(m.widget("sm_box_a").tooltip, "Look at Orin")
  -- Without the tag Qt would show the entity itself.
  StickMUD.parts.tip(label, "Look at Orin's <axe>")
  t.eq(m.widget("sm_box_a").tooltip, "<qt>Look at Orin&#39;s &lt;axe&gt;</qt>")
  t.eq(m.widget("sm_box_a").accessibleName, "Look at Orin's <axe>")
  StickMUD.parts.tip(label, nil, "Orin")
  t.eq({ m.widget("sm_box_a").tooltip or "", m.widget("sm_box_a").accessibleName }, { "", "Orin" })
end)

t.test("an icon is a file in the color of its token, written once", function()
  local m = t.mudlet{}
  local box = Geyser.Container:new({ name = "sm_box", x = 0, y = 0, width = 100, height = 100 })
  local icon = StickMUD.parts.icon("map", box, { 0, 0, 21, 21 }, "dim")
  local color = StickMUD.theme.color("dim"):sub(2)
  local path = m.home .. "/StickMUD/icons/map-" .. color .. ".svg"
  t.has(m.widget(icon.name).style, 'image: url("' .. path .. '")')
  t.has(m.files[path], "#" .. color)
  t.ok(not m.files[path]:find("#000[^%x]"))
  m.files[path] = "kept"
  StickMUD.parts.icon("map", box, { 30, 0, 21, 21 }, "dim")
  t.eq(m.files[path], "kept")
  icon.setToken("ink")
  t.has(m.widget(icon.name).style, "map-" .. StickMUD.theme.color("ink"):sub(2))
end)

t.test("a switch shows its choice by more than color and tells of a new one", function()
  local m = t.mudlet{}
  local box = Geyser.Container:new({ name = "sm_box", x = 0, y = 0, width = 300, height = 100 })
  local heard = {}
  local switch = StickMUD.parts.switch(box, { 0, 0, 240, 28 }, { name = "Theme", value = "auto",
    options = { { id = "auto", text = "Auto" }, { id = "day", text = "Day" } },
    onChange = function(id) heard[#heard + 1] = id end })
  t.eq(m.widget("sm_box_switch_auto").accessibleName, "Theme: Auto, chosen")
  t.eq(m.widget("sm_box_switch_day").accessibleName, "Theme: Day")
  t.has(m.widget("sm_box_switch_auto").style, "bold")
  m.click("sm_box_switch_day")
  m.click("sm_box_switch_day")
  t.eq(heard, { "day" })
  switch.set("auto")
  t.eq(heard, { "day" })
  t.eq(m.widget("sm_box_switch_auto").accessibleName, "Theme: Auto, chosen")
end)

t.test("a button has a name, and a main one a notch in the color of what it sits on", function()
  local m = t.mudlet{}
  local box = Geyser.Container:new({ name = "sm_box", x = 0, y = 0, width = 300, height = 100 })
  local clicks = 0
  StickMUD.parts.button(box, { 0, 0, 100, 30 }, { text = "Watch", tip = "Watch the video", main = true, id = "go",
    surface = "field", onClick = function() clicks = clicks + 1 end })
  m.click("sm_box_go")
  m.click("sm_box_go", "RightButton")
  t.eq(clicks, 1)
  t.eq(m.widget("sm_box_go").accessibleName, "Watch the video")
  local notch = m.widget("sm_box_go_notch").style
  t.has(notch, "button_notch-" .. StickMUD.theme.color("fill"):sub(2))
  t.has(notch, "background-color: " .. StickMUD.theme.color("field"))
end)

t.test("the notch of a main button is as high as the button, whatever its height", function()
  local m = t.mudlet{}
  local box = Geyser.Container:new({ name = "sm_box", x = 0, y = 0, width = 300, height = 100 })
  local button = StickMUD.parts.button(box, { 0, 0, 200, 30 }, { text = "Go", main = true, id = "go" })
  t.eq(m.widget("sm_box_go_notch").w, 9)
  for high = 20, 60 do
    StickMUD.parts.place(button, 10, 5, 200, high)
    local notch = m.widget("sm_box_go_notch")
    t.eq({ notch.x + notch.w, notch.y, notch.h }, { 210, 5, high })
    -- The drawing is 9 by 30 and keeps its shape, so in less width it would be lower than the button.
    t.ok(notch.w >= high * 9 / 30 and notch.w < high * 9 / 30 + 1, high .. " high, " .. notch.w .. " wide")
    t.has(m.widget("sm_box_go").style, "padding: 3px " .. notch.w .. "px 0px 0px")
  end
  t.has(m.widget("sm_box_go_notch").style, "image-position: left center;")
end)

-- Each control, made at { 0, 0, 120, 30 } in a container of 300 by 100.
local function controls(m)
  local parts = StickMUD.parts
  local box = Geyser.Container:new({ name = "sm_box", x = 100, y = 100, width = 300, height = 100 })
  local at = { 0, 0, 120, 30 }
  local list = parts.list(box, { rowHeight = 20, id = "list", box = { 0, 0, 120, 30 } })
  list.set({ { key = "a", text = "A", icon = "map" } })
  local gauge = parts.gauge(box, at, { id = "gauge", token = "fire_fill", label = "Health" })
  gauge.set(1, 2)
  return box, {
    label = parts.label(box, "label", at, "text"),
    icon = parts.icon("map", box, at, "ink", "icon"),
    button = parts.button(box, at, { id = "button", text = "Go", icon = "map", main = true, onClick = function() end }),
    switch = parts.switch(box, at, { id = "switch", options = { { id = "a", text = "A" }, { id = "b", text = "B" },
      { id = "c", text = "C" } }, value = "a" }),
    gauge = gauge, list = list,
  }
end

local function under(m, name)
  local found = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.name == name or widget.name:find("^" .. name .. "_") then
      found[#found + 1] = widget
    end
  end
  return found
end

t.test("every part is placed, resized and hidden as a whole, in the same way", function()
  local m = t.mudlet{}
  local parts = StickMUD.parts
  local box, all = controls(m)
  local function inside(id, x, y, w, h)
    for _, one in ipairs(under(m, "sm_box_" .. id)) do
      t.ok(one.x >= x and one.y >= y and one.x + one.w <= x + w and one.y + one.h <= y + h
        or not one.visible, one.name)
    end
  end
  for id, part in pairs(all) do
    parts.place(part, 150, 40, 140, 34)
    local whole = m.widget("sm_box_" .. id)
    t.eq({ whole.x, whole.y, whole.w, whole.h }, { 250, 140, 140, 34 }, id)
    inside(id, 250, 140, 140, 34)
    parts.shown(part, false)
    for _, one in ipairs(under(m, "sm_box_" .. id)) do
      t.ok(not one.visible, one.name .. " stayed")
    end
    parts.shown(part, true)
    t.ok(m.widget("sm_box_" .. id).visible, id)
    parts.place(part, "100%-110", 10, 100, 30)
    inside(id, 290, 110, 100, 30)
  end
  local notch, last = m.widget("sm_box_button_notch"), m.widget("sm_box_switch_c")
  t.eq({ notch.x + notch.w, last.x + last.w }, { 390, 390 })
  -- They keep to the right edge when the window gives the panel another size.
  box:resize(400, 100)
  for id in pairs(all) do
    inside(id, 390, 110, 100, 30)
  end
  t.eq(m.widget("sm_box_button_notch").x, 481)
  t.eq(m.widget("sm_box_gauge_fill").w, 50)
  -- And half of the panel stays half of it.
  for _, part in pairs(all) do
    parts.place(part, 0, 10, "50%", 30)
  end
  local icon = m.widget("sm_box_button_icon").x
  box:resize(600, 100)
  t.eq(m.widget("sm_box_button_notch").x, 100 + 300 - 9)
  t.eq(m.widget("sm_box_button_icon").x, icon + 50)
  t.eq(m.widget("sm_box_gauge_fill").w, 150)
  local last = m.widget("sm_box_switch_c")
  t.eq(last.x + last.w, 400)
end)

t.test("a share is written with a point, also where the computer's language writes a comma", function()
  local m = t.mudlet{}
  local format = string.format
  string.format = function(pattern, ...)
    local text = format(pattern, ...)
    return pattern:find("%.%df") and text:gsub("%.", ",") or text
  end
  local done, problem = pcall(controls, m)
  string.format = format
  t.ok(done, problem)
  t.eq(m.widget("sm_box_switch_b").x, 140)
end)

t.test("a control may be made at the right edge, and a switch leaves no gap between its choices", function()
  local m = t.mudlet{}
  local parts = StickMUD.parts
  local box = Geyser.Container:new({ name = "sm_box", x = 0, y = 0, width = 300, height = 100 })
  parts.button(box, { "100%-110", 0, 100, 30 }, { id = "go", text = "Go", icon = "map" })
  parts.switch(box, { "100%-110", 40, 100, 30 }, { id = "s", value = "a",
    options = { { id = "a", text = "A" }, { id = "b", text = "B" }, { id = "c", text = "C" } } })
  t.eq(m.widget("sm_box_go").x, 190)
  local icon = m.widget("sm_box_go_icon")
  t.ok(icon.x > 190 and icon.x < 240)
  local a, b, c = m.widget("sm_box_s_a"), m.widget("sm_box_s_b"), m.widget("sm_box_s_c")
  t.eq({ a.x, a.x + a.w, b.x + b.w, c.x + c.w }, { 190, b.x + 1, c.x + 1, 290 })
end)

t.test("a wrapped text keeps its own lines and breaks a word that is too long", function()
  t.mudlet{}
  local parts = StickMUD.parts
  t.eq({ parts.wrap("one\n\ntwo <3\r\nthree\n", 400, 14) }, { "one<br><br>two &lt;3<br>three", 4 })
  t.eq({ parts.wrap("", 400, 14) }, { "", 1 })
  local long = "see https://www.stickmud.com/a/very/long/address/ÜÜÜÜÜÜÜÜÜÜÜÜÜÜÜÜÜÜ now"
  local lines, count = parts.wrap(long, 70, 14)
  local seen = 0
  for line in (lines .. "<br>"):gmatch("(.-)<br>") do
    seen = seen + 1
    t.ok(line ~= "" and parts.width(line, 14) <= 70, line)
  end
  t.eq(seen, count)
  t.eq((lines:gsub("<br>", ""):gsub(" ", "")), (long:gsub(" ", "")))
  t.eq(select(2, parts.wrap("WW", 1, 14)), 2, "a letter a line at least")
  -- Lua cannot hand so many values to a function at once.
  local huge = ("x"):rep(9000)
  t.eq((parts.wrap(huge, 700, 14):gsub("<br>", "")), huge)
end)

t.test("a word is cut by the letters that go in each line, not by those before them", function()
  local m = t.mudlet{}
  local parts, hint = StickMUD.parts, getLabelSizeHint
  -- The stub's letters are all as wide as each other.
  getLabelSizeHint = function(name)
    local wide, high = hint(name)
    return wide + 10 * select(2, m.widget(name).text:gsub("W", "")), high
  end
  local lines = parts.wrap(("i"):rep(20) .. ("W"):rep(20), 70, 14)
  for line in (lines .. "<br>"):gmatch("(.-)<br>") do
    t.ok(parts.width(line, 14) <= 70, line)
  end
  getLabelSizeHint = hint
end)

t.test("a letter that ends in the byte of a hard space stays whole, whatever the computer's language", function()
  t.mudlet{}
  local parts = StickMUD.parts
  t.inUtf8Locale(function()
    t.eq({ parts.wrap("voilà à la carte", 400, 14) }, { "voilà à la carte", 1 })
    t.eq({ parts.wrap("voilà\tà\r\nlà ", 400, 14) }, { "voilà à<br>là", 2 })
    -- The two bytes of "à" are cut off or kept together, also right before the ellipsis.
    for width = 20, 80 do
      t.ok(not parts.shorten("àààààààààà", width, 14):find("\195…", 1, true), width)
    end
  end)
end)

t.test("text in a frame is moved down a little, as it would sit too high", function()
  local m = window()
  m.receive("Char.Vitals", vitals())
  effects(1)
  m.advance(0)
  t.has(m.widget("sm_strip_effect1").style, "padding: 3px 0px 0px 21px")
  for _, kind in ipairs({ "button", "button_main", "choice", "choice_on", "chip" }) do
    t.has(StickMUD.theme.css(kind), "padding: 3px 0px 0px 0px")
  end
  -- A row's words and number stand on one line with those in its buttons.
  local list = listOf(m)
  list.set({ { key = "a", text = "A", right = "1" }, { key = "b", text = "B", note = "two lines" } })
  t.has(m.widget("sm_box_list_row1_text").style, "padding: 3px")
  t.has(m.widget("sm_box_list_row1_right").style, "padding: 3px")
  t.ok(not m.widget("sm_box_list_row2_text").style:find("padding: 3px", 1, true))
end)

t.test("a row that loses its note under the same key keeps nothing of it for the mouse", function()
  local m = t.mudlet{ width = 1440, height = 900 }
  local list = listOf(m, { rowHeight = 30, steady = true })
  local function click() end
  list.set({ { key = "a", text = "Rowena", note = "Hi", pointed = "88 elf mage", onClick = click } })
  m.hover("sm_box_list_row1")
  t.has(m.widget("sm_box_list_row1_text").text, "88 elf mage")
  list.set({ { key = "a", text = "Players", heading = true } })
  local text = m.widget("sm_box_list_row1_text").text
  t.has(text, "Players")
  m.hover()
  t.eq(m.widget("sm_box_list_row1_text").text, text)
end)

t.test("a row that loses its note under the same key shows neither tag nor heart", function()
  for _, after in ipairs({ { text = "Players", heading = true }, { html = "<b>Players</b>", note = "Hi" } }) do
    local m = t.mudlet{ width = 1440, height = 900 }
    local list = listOf(m, { rowHeight = 30 })
    list.set({ { key = "a", text = "Rowena", note = "Hi", tag = "LAN", heart = true } })
    t.eq({ m.widget("sm_box_list_row1_tag").visible, m.widget("sm_box_list_row1_heart").visible }, { true, true })
    list.set({ t.copy(after, { key = "a" }) })
    t.eq({ m.widget("sm_box_list_row1_tag").visible, m.widget("sm_box_list_row1_heart").visible }, { false, false })
  end
end)

t.test("a row whose heart or button has the mouse is pointed at until the mouse leaves", function()
  local function click() end
  local action = { { text = "Go", onClick = click } }
  local rests, on = "sm_box_list_row1", "QLabel{background-color: #"
  for _, one in ipairs({
    { part = "_action1", steady = true, item = { text = "A", actions = action } },
    { part = "", steady = true, item = { text = "A" } },
    { part = "_heart", item = { text = "A", note = "Hi", heart = true } },
    { part = "_heart", steady = true, item = { text = "A", note = "Hi", heart = true } },
  }) do
    local m = t.mudlet{ width = 1440, height = 900 }
    local list = listOf(m, { rowHeight = 30, steady = one.steady })
    local function set(right)
      list.set({ t.copy(one.item, { key = "a", right = right, onClick = click }) })
    end
    set("1")
    local rest = m.widget(rests).style
    m.hover(rests .. one.part)
    t.has(m.widget(rests).style, on, "while the mouse is there")
    set("2")
    t.has(m.widget(rests).style, on, "drawn again")
    m.hover()
    t.eq(m.widget(rests).style, rest, "after it")
  end
end)

t.test("long words are cut and long texts are broken to a width", function()
  t.mudlet{}
  local parts = StickMUD.parts
  t.eq(parts.shorten("short", 200, 14), "short")
  local cut = parts.shorten("Überaus lange Rüstung", 70, 14)
  t.has(cut, "…")
  t.ok(parts.width(parts.escape(cut), 14) <= 70)
  -- Never half of a letter that takes two bytes.
  for i = 1, 21 do
    t.ok(not parts.shorten("ÜÜÜÜÜÜÜÜÜÜ", i * 7, 14):find("\195…", 1, true), i)
  end
  -- Nor a part of what is drawn as one sign: an accent, a family, a heart in color, a thumb with a skin.
  for _, sign in ipairs({ "e\204\129", "👩\226\128\141👧", "❤\239\184\143", "👍🏽" }) do
    for i = 1, 60 do
      local text = sign:rep(8)
      local kept = parts.shorten(text, i * 7, 14):gsub("…$", "")
      t.eq(kept, sign:rep(#kept / #sign), sign .. " in " .. i * 7)
    end
  end
  local lines = parts.wrap("one two three four five six", 70, 14)
  t.has(lines, "<br>")
  for line in (lines .. "<br>"):gmatch("(.-)<br>") do
    t.ok(parts.width(line, 14) <= 70, line)
  end
end)

-- ---- Start, theme and stop ----------------------------------------------------------------------------------

t.test("the theme follows the window and the place, or what the player chose", function()
  local m = window()
  local theme = StickMUD.theme
  t.eq({ theme.mode, theme.accent }, { "night", "or" })
  setBackgroundColor("main", 247, 247, 244)
  m.advance(30)
  t.eq(theme.mode, "day")
  StickMUD.state.room.realm = "fire"
  StickMUD.bus.emit("room")
  t.eq(theme.accent, "fire")
  StickMUD.settings.set("theme", "night")
  StickMUD.settings.set("accent", "water")
  t.eq({ theme.mode, theme.accent }, { "night", "water" })
  t.has(m.widget("sm_rail_back").style, theme.color("raised"))
end)

t.test("a new theme reaches every widget, also a hidden one", function()
  local m = window()
  mode(m, "quiet")
  local night = StickMUD.theme.color("raised")
  local before = {}
  for _, widget in ipairs(sm(m)) do
    before[widget.name] = widget.style
  end
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  for _, widget in ipairs(sm(m)) do
    t.ok(not (widget.style or ""):lower():find(night, 1, true), widget.name)
  end
  t.has(m.profileStyle(), StickMUD.theme.color("sunk"))
end)

t.test("starting twice makes nothing twice, and stopping twice leaves nothing", function()
  local m = t.mudlet{}
  setBorderSizes(0, 12, 8, 0)
  local handlers, timers = m.handlerCount(), m.timerCount()
  stand("map", { build = function(_, box) StickMUD.parts.list(box, { rowHeight = 30 }) end })
  stand("sound")
  m.start()
  m.advance(0)
  local count, running, ticking = #sm(m), m.handlerCount(), m.timerCount()
  m.start()
  m.advance(0)
  t.eq({ #sm(m), m.handlerCount(), m.timerCount() }, { count, running, ticking })
  t.eq(table.size(m.commands), 3)
  m.receive("Char.Vitals", fixtures["Char.Vitals"])
  effects(2, 60)
  m.click("sm_rail_sound", "RightButton")
  m.click("sm_sideTop_menu")
  StickMUD.app.stop()
  StickMUD.app.stop()
  t.eq(sm(m), {})
  t.eq(m.widgets(), {})
  t.eq({ m.handlerCount(), m.timerCount(), table.size(m.commands) }, { handlers, timers, 0 })
  t.eq({ m.borders().right, m.borders().bottom }, { 12, 8 })
  t.eq(m.main().wrap, 100)
  t.eq(m.profileStyle(), "")
  m.enter("main", "gui layout quiet")
  StickMUD.bus.emit("vitals")
  m.resize(1200, 800)
  m.advance(60)
  t.eq(sm(m), {})
  m.start()
  m.advance(0)
  t.eq(#sm(m) > 5, true)
end)

t.test("Mudlet's own events start and stop it", function()
  local m = t.mudlet{}
  stand("map")
  m.raise("sysInstallPackage", "Other", "/x")
  t.eq(sm(m), {})
  m.raise("sysLoadEvent")
  t.ok(m.widget("sm_rail"))
  m.raise("sysUninstallPackage", "Other")
  t.ok(m.widget("sm_rail"))
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(sm(m), {})
  t.eq(m.handlerCount(), 0)
  -- Another package of this name, such as an older version of ours, starts by itself or not at all.
  m.raise("sysInstallPackage", "StickMUD", "/x")
  m.raise("sysLoadEvent")
  t.eq(sm(m), {})
end)

t.test("an update starts by itself: Mudlet runs the new scripts, then raises sysInstallPackage", function()
  local m = t.mudlet{}
  stand("map")
  m.raise("sysInstallPackage", "StickMUD", "/x")
  local running = m.handlerCount()
  m.raise("sysUninstallPackage", "StickMUD")
  m.loadScripts()
  t.eq(sm(m), {})
  m.raise("sysInstallPackage", "StickMUD", "/x")
  m.advance(0)
  t.ok(visible(m, "sm_rail") and visible(m, "sm_panel_map"))
  t.eq(m.handlerCount(), running)
end)

t.test("a choice reaches the file when the GUI stops", function()
  local m = window()
  m.click("sm_rail_mark")
  StickMUD.app.stop()
  local saved = {}
  table.load(StickMUD.settings.path(), saved)
  t.eq(saved.mode, "full")
end)

t.test("the version is written in one place", function()
  t.mudlet{}
  t.eq(StickMUD.app.version, "150")
end)

t.test("no global but one", function()
  local before = t.globals()
  window()
  local new = t.newGlobals(before)
  t.eq(new, { "StickMUD" })
end)

t.test("every moment has words and an icon that is there", function()
  t.mudlet{}
  local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."
  local count = 0
  for event, one in pairs(StickMUD.momentData.kinds) do
    count = count + 1
    t.ok(type(one[1]) == "string" and one[1] ~= "", event .. " has no words")
    local file = io.open(root .. "/src/resources/icons/" .. one[2] .. ".svg", "rb")
    t.ok(file, event .. " has no icon " .. one[2])
    file:close()
  end
  t.eq(count, 18)
end)
