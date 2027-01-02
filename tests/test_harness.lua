local t = require("harness")

local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."

t.test("scripts load in order and add one global", function()
  local before = t.globals()
  local m = t.mudlet{}
  t.eq(t.newGlobals(before), {"StickMUD"})
end)

t.test("one bad listener does not stop the others", function()
  t.mudlet{}
  local got = 0
  StickMUD.bus.on("x", "a", function() error("bad") end)
  StickMUD.bus.on("x", "b", function(n) got = n end)
  StickMUD.bus.emit("x", 7)
  t.eq(got, 7)
  StickMUD.bus.off("b"); StickMUD.bus.emit("x", 9)
  t.eq(got, 7)
end)

-- ---- The bus ------------------------------------------------------------------------------------------------

t.test("a listener that keeps failing is reported once", function()
  local m = t.mudlet{}
  StickMUD.bus.on("x", "a", function() error("bad") end)
  StickMUD.bus.emit("x")
  StickMUD.bus.emit("x")
  t.eq(#m.debug, 1)
  t.has(m.debug[1], "bad")
end)

t.test("an owner has one listener to a topic, and off removes it from them all", function()
  t.mudlet{}
  local got = {}
  StickMUD.bus.on("x", "a", function() got[#got + 1] = "old" end)
  StickMUD.bus.on("x", "a", function() got[#got + 1] = "new" end)
  StickMUD.bus.on("y", "a", function() got[#got + 1] = "y" end)
  StickMUD.bus.emit("x")
  StickMUD.bus.emit("y")
  t.eq(got, { "new", "y" })
  StickMUD.bus.off("a")
  StickMUD.bus.emit("x")
  StickMUD.bus.emit("y")
  t.eq(got, { "new", "y" })
end)

t.test("a listener removed by another one before its turn does not run", function()
  t.mudlet{}
  local got = {}
  StickMUD.bus.on("x", "a", function() got[#got + 1] = "a"; StickMUD.bus.off("b") end)
  StickMUD.bus.on("x", "b", function() got[#got + 1] = "b" end)
  StickMUD.bus.on("x", "c", function() got[#got + 1] = "c" end)
  StickMUD.bus.emit("x")
  t.eq(got, { "a", "c" })
end)

t.test("a listener that removes itself does not make the next one miss its turn", function()
  t.mudlet{}
  local got = {}
  StickMUD.bus.on("x", "a", function() got[#got + 1] = "a"; StickMUD.bus.off("a") end)
  StickMUD.bus.on("x", "b", function() got[#got + 1] = "b" end)
  StickMUD.bus.emit("x")
  t.eq(got, { "a", "b" })
end)

t.test("loading the scripts again keeps the listeners", function()
  local m = t.mudlet{}
  local got = 0
  StickMUD.bus.on("x", "a", function() got = got + 1 end)
  m.loadScripts()
  StickMUD.bus.emit("x")
  t.eq(got, 1)
end)

-- ---- The harness: boxes -------------------------------------------------------------------------------------

local function box(m, name)
  local w = m.widget(name)
  return { w.x, w.y, w.w, w.h }
end

t.test("boxes from percent, pixels, negatives and both together, nested", function()
  local m = t.mudlet{ width = 1000, height = 800 }
  local outer = Geyser.Container:new({ name = "outer", x = "50%", y = 100, width = "50%", height = "100%-100" })
  t.eq(box(m, "outer"), { 500, 100, 500, 700 })
  Geyser.Label:new({ name = "a", x = "50%", y = "-46", width = "50%", height = 46 }, outer)
  t.eq(box(m, "a"), { 750, 754, 250, 46 })
  Geyser.Label:new({ name = "b", x = 10, y = "10%", width = "-10", height = "100%-46" }, outer)
  t.eq(box(m, "b"), { 510, 170, 480, 654 })
  Geyser.Label:new({ name = "c", x = "-20%", y = 0, width = "20%", height = 10 }, outer)
  t.eq(box(m, "c"), { 900, 100, 100, 10 })
  outer:move(0)
  outer:resize(200, 300)
  t.eq(box(m, "a"), { 100, 354, 100, 46 })
  t.eq(box(m, "b"), { 10, 130, 180, 254 })
  m.resize(1000, 600)
  t.eq(box(m, "a"), { 100, 354, 100, 46 })
  outer:resize("50%", "50%")
  m.resize(600, 500)
  t.eq(box(m, "a"), { 150, 304, 150, 46 })
end)

t.test("a place that cannot be read is an error", function()
  local m = t.mudlet{}
  for _, x in ipairs({ "100% - 46", "wide", "10 px", true }) do
    pcall(function() Geyser.Label:new({ name = "a", x = x, y = 0, width = 10, height = 10 }) end)
    t.has(m.takeErrors()[1], "invalid x")
  end
end)

t.test("rows and columns share their length", function()
  local m = t.mudlet{ width = 1000, height = 800 }
  local row = Geyser.HBox:new({ name = "row", x = 0, y = 0, width = 400, height = 50 })
  Geyser.Label:new({ name = "fixed", width = 100, height = 50, h_policy = Geyser.Fixed }, row)
  Geyser.Label:new({ name = "one" }, row)
  Geyser.Label:new({ name = "two", h_stretch_factor = 2 }, row)
  t.eq(box(m, "fixed"), { 0, 0, 100, 50 })
  t.eq(box(m, "one"), { 100, 0, 100, 50 })
  t.eq(box(m, "two"), { 200, 0, 200, 50 })
  local column = Geyser.VBox:new({ name = "column", x = 500, y = 0, width = 100, height = 300 })
  for i = 1, 3 do
    Geyser.Label:new({ name = "c" .. i }, column)
  end
  t.eq(box(m, "c3"), { 500, 200, 100, 100 })
end)

t.test("what is in a scroll box counts from its corner and hides with it", function()
  local m = t.mudlet{ width = 1000, height = 800 }
  local scroll = Geyser.ScrollBox:new({ name = "scroll", x = 100, y = 200, width = 300, height = 400 })
  local inside = Geyser.Label:new({ name = "inside", x = 10, y = 20, width = "50%", height = 30 }, scroll)
  t.eq({ inside:get_x(), inside:get_y() }, { 10, 20 })
  t.eq(box(m, "inside"), { 110, 220, 150, 30 })
  local again = Geyser.Label:new({ name = "again", x = 30, y = 40, width = 250, height = 360 }, scroll)
  t.eq(m.widget("scroll").content, { w = 290, h = 420 }, "10 and 20 are free at the left and the top, and again")
  t.eq({ m.scrolls("scroll") }, { true, true })
  inside:hide()
  again:resize(240, 300)
  t.eq(m.widget("scroll").content, { w = 300, h = 380 }, "what is hidden does not count")
  t.eq({ m.scrolls("scroll") }, { false, false })
  inside:show()
  scroll:hide()
  t.eq(m.widget("inside").visible, false)
end)

t.test("hiding a container hides what is in it, and showing it leaves out what was hidden itself", function()
  local m = t.mudlet{}
  local outer = Geyser.Container:new({ name = "outer" })
  local a = Geyser.Label:new({ name = "a" }, outer)
  local b = Geyser.Label:new({ name = "b" }, outer)
  b:hide()
  outer:hide()
  a:show()
  t.eq({ m.widget("outer").visible, m.widget("a").visible, m.widget("b").visible }, { false, false, false })
  t.eq(Geyser.Label:new({ name = "late" }, outer).auto_hidden, true)
  t.eq(m.widget("late").visible, false)
  outer:show()
  t.eq({ m.widget("a").visible, m.widget("b").visible, m.widget("late").visible }, { true, false, true })
end)

t.test("showing a container inside a hidden one shows nothing yet", function()
  local m = t.mudlet{}
  local outer = Geyser.Container:new({ name = "outer" })
  local inner = Geyser.Container:new({ name = "inner" }, outer)
  Geyser.Label:new({ name = "a" }, inner)
  inner:hide()
  outer:hide()
  inner:show()
  t.eq(m.widget("a").visible, false)
  outer:show()
  t.eq(m.widget("a").visible, true)
end)

t.test("raise and lower change the order, delete leaves nothing", function()
  local m = t.mudlet{}
  local outer = Geyser.Container:new({ name = "outer" })
  local a = Geyser.Label:new({ name = "a" }, outer)
  Geyser.Label:new({ name = "b" }, outer)
  t.ok(m.widget("a").z < m.widget("b").z)
  a:raise()
  t.ok(m.widget("a").z > m.widget("b").z)
  a:lower()
  t.ok(m.widget("a").z < m.widget("b").z)
  outer:delete()
  t.eq(m.widgets(), {})
end)

-- ---- The harness: widgets -----------------------------------------------------------------------------------

t.test("a label keeps its text, style, tooltip and accessible name", function()
  local m = t.mudlet{}
  local label = Geyser.Label:new({ name = "a", message = "first" })
  t.eq(m.widget("a").text, "first")
  label:echo("<b>Hits</b>", "nocolor", "c12")
  label:setStyleSheet("color: red;")
  label:setToolTip("Hit points")
  label:setAccessibleName("Hits")
  local w = m.widget("a")
  t.eq({ w.kind, w.text, w.style, w.tooltip, w.accessibleName, w.visible },
    { "label", "<b>Hits</b>", "color: red;", "Hit points", "Hits", true })
  t.has(w.html, 'align="center"')
  t.has(w.html, "font-size: 12pt")
end)

t.test("a click hands over the stored arguments, then the event", function()
  local m = t.mudlet{}
  local got = {}
  local label = Geyser.Label:new({ name = "a", x = 100, y = 50, width = 20, height = 10 })
  label:setClickCallback(function(what, event) got[#got + 1] = { "press", what, event.button, event.globalX } end, "bag")
  label:setReleaseCallback(function(event) got[#got + 1] = { "release", event.button } end)
  m.click("a")
  m.click("a", "RightButton")
  t.eq(got, { { "press", "bag", "LeftButton", 110 }, { "release", "LeftButton" },
    { "press", "bag", "RightButton", 110 }, { "release", "RightButton" } })
end)

t.test("a click on what is hidden, gone or without a callback is an error", function()
  local m = t.mudlet{}
  local label = Geyser.Label:new({ name = "a" })
  t.ok(not pcall(m.click, "a"), "no callback")
  label:setClickCallback(function() end)
  t.ok(pcall(m.click, "a"), "a callback")
  label:enableClickthrough()
  t.ok(not pcall(m.click, "a"), "click-through")
  label:disableClickthrough()
  label:hide()
  t.ok(not pcall(m.click, "a"), "hidden")
  label:delete()
  t.ok(not pcall(m.click, "a"), "gone")
end)

t.test("a click on what the mouse cannot reach is an error that says why", function()
  local m = t.mudlet{ width = 400, height = 300 }
  local clicks = 0
  local function label(name, x, y, w, h, parent)
    local made = Geyser.Label:new({ name = name, x = x, y = y, width = w, height = h }, parent)
    made:setClickCallback(function() clicks = clicks + 1 end)
    return made
  end
  local function why(name)
    local done, problem = pcall(m.click, name)
    return not done and problem:match("'" .. name .. "' (.*)$") or nil
  end
  local a = label("a", 100, 100, 40, 40)
  t.eq({ why("a"), clicks }, { nil, 1 })
  a:resize(1, 40)
  t.eq(why("a"), "has no size")
  a:resize(40, 40)
  a:move(390, 100)
  t.eq(why("a"), "is outside the window")
  a:move(100, 100)
  local over = label("over", 119, 119, 40, 40)
  t.eq(why("a"), "is covered by 'over'")
  over:move(121, 119)
  t.eq(why("a"), nil, "the middle is free")
  over:move(119, 119)
  over:enableClickthrough()
  t.eq(why("a"), nil, "the mouse goes through")
  over:disableClickthrough()
  over:hide()
  t.eq(why("a"), nil, "hidden")
  over:show()
  a:raise()
  t.eq({ why("a"), why("over") }, { nil, "is covered by 'a'" })
  a:delete()
  over:delete()

  local box = Geyser.ScrollBox:new({ name = "box", x = 50, y = 50, width = 100, height = 100 })
  label("first", 0, 0, 100, 40, box)
  label("last", 0, 500, 100, 40, box)
  t.eq({ why("first"), why("last") }, { nil, nil }, "a player can scroll")
  over = label("over", 50, 50, 100, 100)
  t.eq({ why("first"), why("last") }, { "is covered by 'over'", nil })
  box:raise()
  t.eq({ why("first"), why("over") }, { nil, "is covered by 'box'" })
  label("beside", 0, 500, 100, 40, box)
  t.eq(why("last"), "is covered by 'beside'")
  Geyser.CommandLine:new({ name = "line", x = 0, y = 50, width = 100, height = 20 })
  t.eq(m.keyboard(), "main")
  t.eq({ why("line"), m.keyboard() }, { nil, "line" })
  m.click("first")
end)

t.test("the mouse leaves one label before it enters the next", function()
  local m = t.mudlet{}
  local got = {}
  for _, name in ipairs({ "a", "b" }) do
    local label = Geyser.Label:new({ name = name })
    label:setOnEnter(function(event) got[#got + 1] = "in " .. name .. " " .. type(event) end)
    label:setOnLeave(function(event) got[#got + 1] = "out " .. name .. " " .. type(event) end)
  end
  m.hover("a")
  m.hover("b")
  m.hover()
  t.eq(got, { "in a table", "out a nil", "in b table", "out b nil" })
end)

t.test("a label that hides or shows under the resting mouse is left or entered at once", function()
  local m = t.mudlet{}
  local got, labels = {}, {}
  local box = Geyser.ScrollBox:new({ name = "box", x = 100, y = 100, width = 200, height = 200 })
  for i, name in ipairs({ "low", "high", "far", "through" }) do
    local label = Geyser.Label:new({ name = name, x = i == 3 and 100 or 0, y = 0, width = 50, height = 50 }, box)
    label:setOnEnter(function() got[#got + 1] = "in " .. name end)
    label:setOnLeave(function() got[#got + 1] = "out " .. name end)
    labels[name] = label
  end
  labels.through:enableClickthrough()
  local function since()
    local all = got
    got = {}
    return all
  end
  labels.high:hide()
  t.eq(since(), {}, "the mouse is nowhere yet")
  m.hover("low")
  t.eq(since(), { "in low" })
  labels.high:show()
  t.eq(since(), { "out low", "in high" })
  labels.high:show()
  labels.far:hide()
  labels.far:show()
  labels.through:hide()
  labels.through:show()
  t.eq(since(), {}, "nothing changed under the mouse")
  labels.high:move(100, 0)
  labels.far:move(0, 0)
  t.eq(since(), {}, "moves")
  labels.high:hide()
  t.eq(since(), { "out high", "in far" })
  hideWindow("box")
  t.eq(since(), { "out far" })
  showWindow("box")
  t.eq(since(), { "in far" })
  m.hover()
  labels.far:hide()
  t.eq(since(), { "out far" })
end)

t.test("a console shows its text without the color tags and keeps each part and link", function()
  local m = t.mudlet{}
  local got
  local console = Geyser.MiniConsole:new({ name = "a", fontSize = 11 })
  console:decho("<255,0,0>red<r> <3 plain ")
  console:cecho("<red>cecho<reset> ")
  console:echo("<b>as typed</b>\n")
  console:dechoLink("<0,0,255>click", function() got = "clicked" end, "A hint", true)
  local w = m.widget("a")
  t.eq(w.text, "red <3 plain cecho <b>as typed</b>\nclick")
  t.eq({ #w.echoes, w.echoes[1].how, w.echoes[1].text, w.echoes[4].hint },
    { 4, "decho", "<255,0,0>red<r> <3 plain ", "A hint" })
  w.echoes[4].command()
  t.eq({ got, w.fontSize }, { "clicked", 11 })
  console:clear()
  t.eq({ m.widget("a").text, #m.widget("a").echoes }, { "", 0 })
end)

-- The numbers of these two were read from Mudlet 5.1.2.
t.test("the main window's columns leave out the scroll bar and count by the exact character width", function()
  t.mudlet{ width = 1000, charWidth = 8.43 }
  t.eq({ calcFontSize("main") }, { 8, 16 })
  t.eq(getColumnCount("main"), 117)
  setBorderSizes(10, 300, 54, 46)
  t.eq(getColumnCount("main"), 76)
  setBorderSizes(10, 303, 54, 46)
  t.eq(getColumnCount("main"), 75)
  setBorderSizes(0)
  disableScrollBar("main")
  t.eq(getColumnCount("main"), 119)
end)

t.test("a small console counts its columns one way and Geyser wraps it by another", function()
  t.mudlet{}
  local console = Geyser.MiniConsole:new({
    name = "a", width = 320, height = 100, fontSize = 8, scrollBar = true, autoWrap = true,
  })
  t.eq((calcFontSize("a")), 5)
  t.eq({ console:getColumnCount(), getWindowWrap("a") }, { 63, 61 })
  console:resize(319)
  t.eq({ console:getColumnCount(), getWindowWrap("a") }, { 63, 60 })
  console:disableScrollBar()
  t.eq({ console:getColumnCount(), getWindowWrap("a") }, { 66, 63 })
end)

t.test("a gauge's front follows its value", function()
  local m = t.mudlet{}
  local gauge = Geyser.Gauge:new({ name = "g", x = 0, y = 0, width = 200, height = 10 })
  t.eq(m.widget("g_front").w, 200)
  gauge:setValue(30, 120, "30/120")
  t.eq({ m.widget("g_front").w, m.widget("g_back").w, m.widget("g_text").text }, { 50, 200, "30/120" })
  t.eq(m.widget("g").kind, "gauge")
  gauge:delete()
  t.eq(m.widgets(), {})
end)

t.test("a command line runs its action with the text", function()
  local m = t.mudlet{}
  local got
  Geyser.CommandLine:new({ name = "a" }):setAction(function(who, text) got = who .. ": " .. text end, "me")
  m.enter("a", "hello")
  t.eq(got, "me: hello")
end)

t.test("a command line runs its action for each line, with all of the text still in it", function()
  local m = t.mudlet{}
  local line, got = Geyser.CommandLine:new({ name = "a" }), {}
  line:setAction(function(text) got[#got + 1] = text .. " of " .. line:getText() end)
  m.enter("a", "one\ntwo")
  t.eq(got, { "one of one\ntwo", "two of one\ntwo" })
  t.eq(line:getText(), "one\ntwo")
  m = t.mudlet{ autoClear = true }
  line = Geyser.CommandLine:new({ name = "a" })
  line:setAction(function() end)
  m.click("a")
  m.enter("a", "one")
  t.eq({ line:getText(), m.keyboard() }, { "", "main" })
  m.click("a")
  line:setAction(function() setConfig("autoClearInputLine", false) end)
  m.enter("a", "one")
  t.eq({ line:getText(), m.keyboard(), getConfig("autoClearInputLine") }, { "one", "a", false })
  m = t.mudlet{ autoClear = true, os = "windows" }
  Geyser.CommandLine:new({ name = "a" }):setAction(function() end)
  m.click("a")
  m.enter("a", "one")
  t.eq({ getCmdLine("a"), m.keyboard() }, { "", "a" })
end)

t.test("a command line has the keyboard after a click, and gives it back when it hides but not when it is deleted",
  function()
    local m = t.mudlet{}
    local line = Geyser.CommandLine:new({ name = "a" })
    t.eq(m.keyboard(), "main")
    m.click("a")
    t.eq(m.keyboard(), "a")
    line:hide()
    t.eq(m.keyboard(), "main")
    line:show()
    m.click("a")
    line:delete()
    t.eq(m.keyboard(), nil)
  end)

t.test("the map hides by size and refuses to work beside a map window", function()
  local m = t.mudlet{}
  local map = Geyser.Mapper:new({ name = "map", x = 0, y = 0, width = 100, height = 80 })
  t.eq(box(m, "map"), { 0, 0, 100, 80 })
  map:hide()
  t.eq(m.widget("map").visible, false)
  map:delete()
  t.eq(m.widgets(), {})
  m.useMapWindow()
  local made, problem = createMapper(0, 0, 10, 10)
  t.eq(made, false)
  t.has(problem, "map window")
end)

-- ---- The harness: the game, the clock and the files ---------------------------------------------------------

t.test("a message lands in gmcp and raises an event for each part of its name", function()
  local m = t.mudlet{}
  local got = {}
  for _, event in ipairs({ "gmcp.Char", "gmcp.Char.Vitals" }) do
    registerAnonymousEventHandler(event, function(...) got[#got + 1] = { ... } end)
  end
  m.receive("Char.Vitals", { hp = 10 })
  t.eq(got, { { "gmcp.Char", "gmcp.Char.Vitals" }, { "gmcp.Char.Vitals", "gmcp.Char.Vitals" } })
  m.receive("Char.Vitals", { sp = 5 })
  t.eq(gmcp.Char.Vitals, { sp = 5 })
  m.receive("Char.Status", { level = 1, sit = "No" })
  m.receive("Char.Status", { sit = "Yes" })
  t.eq(gmcp.Char.Status, { level = 1, sit = "Yes" })
end)

t.test("the clock fires timers in order, with those made on the way", function()
  local m = t.mudlet{}
  local got, start = {}, getEpoch()
  local function note(what) got[#got + 1] = what .. "@" .. (getEpoch() - start) end
  tempTimer(3, function() note("three") end)
  tempTimer(1, function() note("one"); tempTimer(1, function() note("two") end) end)
  local every = tempTimer(2, function() note("every") end, true)
  m.advance(4)
  t.eq(got, { "one@1", "every@2", "two@2", "three@3", "every@4" })
  t.eq({ m.timerCount(), os.time() }, { 1, start + 4 })
  killTimer(every)
  t.eq(m.timerCount(), 0)
end)

t.test("borders raise a resize with what is left, and a killed handler stays quiet", function()
  local m = t.mudlet{ width = 1000, height = 800 }
  local got, before = {}, m.handlerCount()
  local id = registerAnonymousEventHandler("sysWindowResizeEvent", function(_, w, h, name) got[#got + 1] = { w, h, name } end)
  t.eq(m.handlerCount(), before + 1)
  setBorderSizes(10, 300, 54, 46)
  setBorderSizes(10, 300, 54, 46)
  t.eq(m.borders(), { top = 10, right = 300, bottom = 54, left = 46 })
  t.eq(got, { { 654, 736, "main" } })
  t.eq(getColumnCount("main"), 80)
  killAnonymousEventHandler(id)
  m.resize(500, 500)
  t.eq({ #got, m.handlerCount() }, { 1, before })
end)

t.test("send, sendGMCP and openUrl are kept, and nothing goes out when not connected", function()
  local m = t.mudlet{}
  send("look")
  sendGMCP("Char.Items.Inv")
  sendGMCP('Core.Supports.Add ["Room 1"]')
  openUrl("https://www.stickmud.com")
  t.eq({ m.sent, m.gmcpSent, m.opened }, { { "look" }, { "Char.Items.Inv", 'Core.Supports.Add ["Room 1"]' }, { "https://www.stickmud.com" } })
  m.disconnect()
  t.eq(sendGMCP("Char.Items.Inv"), nil)
  t.eq(#m.gmcpSent, 2)
  m.connect()
  t.eq(sendGMCP("Char.Items.Inv"), true)
end)

t.test("a request is kept with its address, and its answer or error comes with that address back", function()
  local m, got = t.mudlet{}, {}
  for _, event in ipairs({ "sysGetHttpDone", "sysGetHttpError", "sysPutHttpDone", "sysPutHttpError" }) do
    registerAnonymousEventHandler(event, function(...)
      local all = { ... }
      t.eq(table.remove(all), { headers = {}, cookies = {} })
      got[#got + 1] = all
    end)
  end
  local headers = { Authorization = "Bearer x" }
  t.eq({ getHTTP("https://example.net/a?b=1,2#17") }, { true, "https://example.net/a?b=1,2#17" })
  t.eq({ putHTTP("{}", "https://example.net/b#18", headers) }, { true, "https://example.net/b#18" })
  headers.Authorization = nil
  t.eq(m.http, { { method = "GET", url = "https://example.net/a?b=1,2#17", headers = {} },
    { method = "PUT", url = "https://example.net/b#18", headers = { Authorization = "Bearer x" }, body = "{}" } })
  getHTTP("https://example.net/c#19")
  putHTTP("{}", "https://example.net/d#20")
  t.eq(got, {}, "nothing comes by itself")
  m.answer(2, "two")
  m.answer(1, "one")
  m.fail(3, "Connection refused")
  m.fail(4, "Host requires authentication")
  t.eq(got, { { "sysPutHttpDone", "https://example.net/b#18", "two" },
    { "sysGetHttpDone", "https://example.net/a?b=1,2#17", "one" },
    { "sysGetHttpError", "Connection refused", "https://example.net/c#19" },
    { "sysPutHttpError", "Host requires authentication", "https://example.net/d#20" } })
  t.ok(not pcall(m.answer, 1, "again"), "a request ends once")
  t.ok(not pcall(m.fail, 5, "there is none"))
end)

t.test("a request that Mudlet refuses is no request, and a wrong type is an error", function()
  local m = t.mudlet{}
  for _, address in ipairs({ "http://127.0.0.1:99999/a", "ftp://example.net/a" }) do
    local taken, why = getHTTP(address)
    t.eq(taken, nil)
    t.has(why, "getHTTP: url is invalid")
    t.eq((putHTTP("", address)), nil)
  end
  for problem, call in pairs({
    ["getHTTP: bad argument #1 type"] = function() getHTTP(nil) end,
    ["getHTTP: bad argument #2 type (headers as a table"] = function() getHTTP("http://localhost:1/", "x") end,
    ['getHTTP: bad argument #2 type (custom header "a" must'] = function()
      getHTTP("http://localhost:1/", { a = 1 })
    end,
    ["getHTTP: bad argument #2 type (custom header names"] = function() getHTTP("http://localhost:1/", { "a" }) end,
    ["putHTTP: bad argument #1 type"] = function() putHTTP({}, "http://localhost:1/") end,
    ["putHTTP: bad argument #2 type"] = function() putHTTP("", nil) end,
    ["putHTTP: bad argument #3 type"] = function() putHTTP("", "http://localhost:1/", 5) end,
  }) do
    local done, why = pcall(call)
    t.eq(done, false, problem)
    t.has(why, problem)
  end
  t.eq({ m.http, #m.takeErrors() }, { {}, 7 })
end)

t.test("with GMCP off nothing goes out and nothing comes, and a change counts from the next connection", function()
  local m = t.mudlet{ gmcp = false }
  t.eq({ getConfig("enableGMCP"), { sendGMCP("Core.Ping") } }, { false, { nil, "GMCP is not currently enabled" } })
  t.ok(not pcall(m.receive, "Char.Name", { name = "Rowena" }))
  m.setGmcp(true)
  t.eq({ getConfig("enableGMCP"), (sendGMCP("Core.Ping")) }, { true })
  m.disconnect()
  m.connect()
  m.setGmcp(false)
  t.eq({ getConfig("enableGMCP"), sendGMCP("Core.Ping") }, { false, true })
  t.eq(m.gmcpSent, { "Core.Ping" })
end)

t.test("a sent line is printed whole, then split, and each piece may be turned down", function()
  local m = t.mudlet{ separator = ";", showSentText = "script" }
  registerAnonymousEventHandler("sysDataSendRequest", function(_, piece)
    if piece == "b" then
      denyCurrentSend()
    end
  end)
  send("a;;b;c")
  send("quiet", false)
  t.eq({ m.sent, m.printed }, { { "a", "c", "quiet" }, { "a;;b;c" } })
  setConfig("showSentText", "always")
  send("quiet", false)
  setConfig("showSentText", "never")
  send("a")
  t.eq({ m.printed, getConfig("showSentText") }, { { "a;;b;c", "quiet" }, false })
end)

t.test("a clock that is put right fires no timer and holds none back", function()
  for _, by in ipairs({ -3600, 3600 }) do
    local m, fired = t.mudlet{}, 0
    tempTimer(2, function() fired = fired + 1 end)
    m.setClock(by)
    m.advance(1)
    t.eq({ fired, getEpoch() }, { 0, 1700000001 + by })
    m.advance(1)
    t.eq(fired, 1)
  end
end)

t.test("a timer takes no nil for whether it comes again, as in Mudlet", function()
  local m = t.mudlet{}
  local function work() end
  local done, problem = pcall(tempTimer, 1, work, nil)
  t.eq(done, false)
  t.has(problem, "bad argument #3 type (boolean expected, got nil)")
  t.eq({ #m.takeErrors(), m.timerCount() }, { 1, 0 })
  tempTimer(1, work)
  tempTimer(1, work, false)
  tempTimer(1, work, true)
  m.advance(1)
  t.eq(m.timerCount(), 1)
end)

t.test("yajl writes an empty table as a list, as Mudlet's does", function()
  t.mudlet{}
  t.eq(yajl.to_string({ a = {}, b = { 1.5, "x\"y", true } }), '{"a":[],"b":[1.5,"x\\"y",true]}')
  t.eq(yajl.to_value('{"a": [1, {"b": "\\u0041\\n"}], "c": ""}'), { a = { 1, { b = "A\n" } }, c = "" })
end)

t.test("files stay in m.files", function()
  local path = t.home .. "/settings.lua"
  local m = t.mudlet{ files = { [path] = { layout = "quiet", hidden = { "bag" } }, [t.home .. "/bad.lua"] = "not lua {{" } }
  local into = {}
  table.load(path, into)
  t.eq(into, { layout = "quiet", hidden = { "bag" } })
  t.ok(not pcall(table.load, t.home .. "/bad.lua", {}), "a broken file")
  table.save(path, { layout = "full" })
  os.rename(path, path .. ".old")
  t.eq({ io.exists(path), io.exists(path .. ".old") }, { false, true })
  t.has(m.files[path .. ".old"], "full")
end)

t.test("a file can be there and open for nobody, and stays so under another name", function()
  local path = t.home .. "/settings.lua"
  local m = t.mudlet{ files = { [path] = "return {}" } }
  m.unreadable[path] = true
  t.eq({ io.exists(path), (pcall(table.load, path, {})) }, { true, false })
  t.eq({ (io.open(path)), (io.open(path, "w")) }, {})
  os.rename(path, path .. ".old")
  t.eq({ (io.open(path .. ".old")) }, {})
  os.remove(path .. ".old")
  t.ok(io.open(path .. ".old", "w"), "a new file")
end)

-- ---- The harness: nothing passes silently -------------------------------------------------------------------

t.test("a function or method the stand-in lacks is an error that names it", function()
  t.mudlet{}
  local _, problem = pcall(function() feedTriggers("x") end)
  t.has(problem, "feedTriggers")
  _, problem = pcall(function() Geyser.Label:new({ name = "a" }):setMovieFrame(1) end)
  t.has(problem, "setMovieFrame")
end)

t.test("a label shows a moving picture until it gets words, and only one that is there", function()
  local m = t.mudlet{}
  local label = Geyser.Label:new({ name = "a" })
  local path = getMudletHomeDir() .. "/StickMUD/art/movement/frame-flames@2x.gif"
  t.eq({ label:setMovie("nowhere.gif") }, { nil, "no valid movie found at 'nowhere.gif'" })
  t.eq((select(2, label:setMovie(StickMUD.parts.framePath("flames")))):match("^no valid movie"), "no valid movie")
  t.eq({ label:setMovie(path), m.widget("a").movie }, { true, path })
  label:setStyleSheet("QLabel{border: none;}")
  label:hide()
  t.eq({ m.widget("a").movie, m.widget("a").movies }, { path, 1 })
  -- As in Mudlet 5.1.2: the text is empty already, so this changes nothing.
  label:rawEcho("")
  t.eq({ m.widget("a").movie, label:startMovie() }, { path, true })
  m.advance(2)
  label:pauseMovie()
  m.advance(5)
  label:pauseMovie()
  t.eq({ m.widget("a").moviePaused, m.widget("a").movieAt }, { true, 2 })
  label:startMovie()
  m.advance(1)
  t.eq({ m.widget("a").moviePaused, m.widget("a").movieAt }, { false, 3 })
  label:setMovie(path)
  t.eq(m.widget("a").movieAt, 0)
  label:rawEcho(" ")
  t.eq({ m.widget("a").movie, m.widget("a").movieAt }, {})
  t.eq({ label:startMovie() }, { nil, "no movie found at label 'a'" })
end)

t.test("an error in a handler, a timer or a listener fails the test", function()
  local m = t.mudlet{}
  registerAnonymousEventHandler("a", function() error("in the handler") end)
  registerAnonymousEventHandler("a", function() noSuchFunction() end)
  tempTimer(1, function() error("in the timer") end)
  StickMUD.bus.on("x", "a", function() setLabelStyleSheet("nowhere", "") end)
  m.raise("a")
  m.advance(1)
  StickMUD.bus.emit("x")
  local errors = m.takeErrors()
  t.eq(#errors, 4)
  t.has(errors[1], "in the handler")
  t.has(errors[2], "noSuchFunction")
  t.has(errors[3], "in the timer")
  t.has(errors[4], "nowhere")
  t.eq(m.takeErrors(), {})
end)

t.test("a test fails for an error no one took, also one that a pcall caught", function()
  local problems = t.problems(function()
    local m = t.mudlet{}
    registerAnonymousEventHandler("a", function() error("in the handler") end)
    m.raise("a")
    pcall(moveWindow, "a", "left", 0)
    t.eq(1, 2)
  end)
  t.eq(#problems, 3)
  t.has(problems[1], "got 1, want 2")
  t.has(problems[2], "in the handler")
  t.has(problems[3], "moveWindow: bad argument #2")
end)

t.test("an error in the first of two Mudlets fails the test, unless the test took it", function()
  local function restart(take)
    return function()
      local first = t.mudlet{}
      tempTimer(1, function() error("in the first") end)
      first.advance(1)
      if take then
        t.eq(#first.takeErrors(), 1)
      end
      t.mudlet{ files = first.files }
    end
  end
  local problems = t.problems(restart(false))
  t.eq(#problems, 1)
  t.has(problems[1], "in the first")
  t.eq(t.problems(restart(true)), {})
end)

t.test("one test's changes do not reach the next", function()
  aGlobal = 1
  string.extra = 1
end)
t.test("one test's changes did not reach this one", function()
  t.eq({ aGlobal, string.extra, StickMUD, Geyser }, {})
end)

-- ---- The fixtures -------------------------------------------------------------------------------------------

t.test("the fixtures hold each message the panels read, and Mudlet takes them all", function()
  local fixtures = require("fixtures")
  local m = t.mudlet{}
  local names = {}
  for name, payload in pairs(fixtures) do
    if name:find("%.") or name == "Group" then
      names[#names + 1] = name
      m.receive(name, payload)
    end
  end
  t.eq(#names, 56)
  t.eq(gmcp.Char.Vitals, { hp = 60, maxhp = 60, sp = 0, maxsp = 60, fp = 0, maxfp = 60, nl = 1202, enemy = "None", enemyhealth = "0" })
  t.eq(gmcp.Room.Info.exits, { east = 18, south = 20 })
  t.eq({ table.size(gmcp.Char.Status), table.size(gmcp.Char.StatusVars) }, { 63, 63 })
end)

t.test("sixty players and twenty effects, all different", function()
  local fixtures = require("fixtures")
  t.mudlet{}
  local names, ids = {}, {}
  for _, player in ipairs(fixtures.players60) do
    names[player.name] = true
  end
  for _, effect in ipairs(fixtures.effects20) do
    ids[effect.monitor.id] = true
  end
  t.eq({ #fixtures.players60, table.size(names), #fixtures.effects20, table.size(ids) }, { 60, 60, 20, 20 })
end)

t.test("table.save hands back a failed write or close, as Mudlet's does", function()
  t.mudlet{}
  local function ok()
    return true
  end
  local function full()
    return nil, "disk full"
  end
  for _, file in ipairs({ { write = full, close = ok }, { write = ok, close = full } }) do
    io.open = function()
      return file
    end
    t.eq({ table.save(t.home .. "/kept.lua", {}) }, { nil, "disk full" })
  end
end)

t.test("a live region's new text is announced, not its name, and only while it is to be seen", function()
  local m = t.mudlet{}
  createLabel("words", 0, 0, 100, 20, 1)
  echo("words", "not live yet")
  setLabelLiveRegion("words", "polite")
  setLabelAccessibleName("words", "a longer name")
  echo("words", "<b>not</b> live<br>yet")
  t.eq(m.announced, {})
  echo("words", "a &amp; b")
  hideWindow("words")
  echo("words", "unseen")
  showWindow("words")
  echo("words", "")
  t.eq(m.announced, { "a & b" })
end)

t.test("patterns match as Perl's do", function()
  local match = require("regex").match
  local layout = "^gui layout(?: (quiet|balanced|full))?$"
  t.eq(match(layout, "gui layout"), { "gui layout", "" })
  t.eq(match(layout, "gui layout full"), { "gui layout full", "full" })
  t.eq(match(layout, "gui layout fuller"), nil)
  t.eq(match(layout, "say gui layout"), nil)
  t.eq(match("(a+)(b*)c", "xaabbc"), { "aabbc", "aa", "bb" })
  t.eq(match("^(\\w+) (\\d+)\\.$", "gold 12."), { "gold 12.", "gold", "12" })
  t.eq(match("[^a-c]+$", "abcxyz"), { "xyz" })
  t.eq(match("^(a|ab)c$", "abc"), { "abc", "ab" })
  t.ok(not pcall(match, "a{2}", "aa"), "what the stand-in does not know must not pass for a mismatch")
end)

t.test("what is typed goes through the aliases, and what an alias does not take goes to the game", function()
  local m = t.mudlet{}
  local seen = {}
  StickMUD.app.setMode = function(mode) seen[#seen + 1] = mode or "next" end
  m.enter("main", "gui layout full")
  expandAlias("gui layout")
  m.enter("main", "north")
  send("gui layout")
  t.eq(seen, { "full", "next" })
  t.eq(m.sent, { "north", "gui layout" })
end)

t.test("a label's size grows with its text, a command is picked by its name or shortcut", function()
  local m = t.mudlet{}
  local label = Geyser.Label:new({ name = "a", x = 0, y = 0, width = 10, height = 10 })
  label:rawEcho('<div style="font-size: 20px;"><b>four</b><br>&lt;</div>')
  t.eq({ getLabelSizeHint("a") }, { 48, 56 })
  label:rawEcho('<div style="font-size: 20px;"><b>f\226\128\140our\226\128\140</b></div>')
  t.eq({ getLabelSizeHint("a") }, { 48, 28 }, "what keeps two letters apart has no width")
  local heard
  registerAnonymousEventHandler("sysCommandClicked", function(_, id) heard = id end)
  local id = addCommand({ name = "Close", shortcut = "Escape" })
  m.command("Escape")
  t.eq(heard, id)
  heard = nil
  m.command("Close")
  t.eq(heard, id)
end)

t.test("the map as Mudlet has it: made on demand, and one button that a script may answer", function()
  local m = t.mudlet{}
  m.mapRooms(7)
  t.eq({ getMapSelection() }, { nil, "getMapSelection: no map present or loaded" })
  t.eq({ centerview(7) }, { nil, "you haven't opened a map yet" })
  t.eq({ closeMapWidget() }, { nil, "no map widget found to close" })
  openMapWidget()
  t.ok(getMapWidgetGeometry() and getMapSelection())
  t.ok(closeMapWidget() and not getMapWidgetGeometry())
  t.eq({ closeMapWidget() }, { nil, "map widget already closed" })
  t.ok(centerview(7) and not centerview(8))
  t.eq(m.centered(), 7)
  local heard = 0
  registerAnonymousEventHandler("sysMapperButtonAction", function() heard = heard + 1 end)
  setConfig("mapperButton", "scripted")
  m.pressMapButton()
  t.eq({ heard, m.toolbarMap() }, { 1, false })
  setConfig("mapperButton", "default")
  m.pressMapButton()
  t.eq({ heard, m.toolbarMap() }, { 1, true })
end)

t.test("a console counts its rows, keeps the place of who scrolled up, and lets go of the oldest", function()
  t.mudlet{}
  createMiniConsole("a", 0, 0, 200, 200)
  setWindowWrap("a", 10)
  echo("a", "one\n" .. ("x"):rep(15) .. "\n")
  t.eq({ getLineCount("a"), getScroll("a") }, { 3, 3 })
  setConsoleBufferSize("a", 100, 20)
  echo("a", ("row\n"):rep(90))
  scrollTo("a", 50)
  echo("a", ("row\n"):rep(6))
  t.eq({ getLineCount("a"), getScroll("a") }, { 99, 50 })
  echo("a", "row\n")
  t.eq({ getLineCount("a"), getScroll("a") }, { 80, 30 })
  clearWindow("a")
  t.eq({ getLineCount("a"), getScroll("a") }, { 0, 0 })
end)

t.test("a console drops a text that asks for Mudlet's own examples", function()
  local m = t.mudlet{}
  createMiniConsole("a", 0, 0, 200, 200)
  echo("a", "before ")
  echo("a", "see !osc8-docs here")
  t.eq(m.widget("a").text, "before ")
end)

t.test("a sent command stays on the command line, and a link in a console can be pressed", function()
  local m = t.mudlet{}
  m.enter("main", "north")
  t.eq({ getCmdLine(), command }, { "north", "north" })
  createMiniConsole("a", 0, 0, 200, 200)
  local pressed
  echoLink("a", "here", function() pressed = true end, "", true)
  m.link("a", "here")
  t.ok(pressed)
  t.ok(not pcall(m.link, "a", "there"))
end)

-- ---- The live scripts ---------------------------------------------------------------------------------------------

t.test("a live script loads each helper before it calls it", function()
  local folder, missing, calls = root .. "/tests/live/", {}, 0
  local function learn(text, known)
    for name in text:gmatch("function (live%w+)") do
      known[name] = true
    end
  end
  local listing = io.popen('ls "' .. folder .. '"')
  for script in listing:read("*a"):gmatch("[%w_]+%.txt") do
    -- The profile brings probe.lua along.
    local known, number = {}, 0
    learn(io.open(folder .. "probe.lua"):read("*a"), known)
    for line in io.lines(folder .. script) do
      number = number + 1
      local loads = line:match("^lua (%S+)")
      learn(loads and io.open(folder .. loads):read("*a") or line, known)
      for name in line:gmatch("(live%w+)%(") do
        calls = calls + 1
        if not known[name] then
          missing[#missing + 1] = string.format("%s:%d: %s", script, number, name)
        end
      end
    end
  end
  listing:close()
  t.eq(missing, {})
  t.ok(calls > 50, "only " .. calls)
end)

t.test("a console that fills up with one line that has no end still counts its rows", function()
  t.mudlet{}
  Geyser.MiniConsole:new({ name = "a", x = 0, y = 0, width = 100, height = 100 })
  setWindowWrap("a", 10)
  setConsoleBufferSize("a", 100, 20)
  echo("a", ("x"):rep(1001))
end)

t.test("a control character in a string of JSON has to be escaped, as in a real reader", function()
  local json = require("json")
  t.eq(json.decode('"one\\ntwo"'), "one\ntwo")
  local worked, problem = pcall(json.decode, '"one\ntwo"')
  t.eq(worked, false)
  t.has(problem, "a control character that is not escaped")
end)

-- ---- Videos that a script plays, and windows of their own ------------------------------------------------------

local function heardVideos(m)
  local heard = {}
  for _, event in ipairs({ "Started", "Paused", "Finished" }) do
    registerAnonymousEventHandler("sysMedia" .. event, function(_, name, _, kind, key)
      heard[#heard + 1] = table.concat({ event, name, kind, key }, " ")
    end)
  end
  Geyser.Label:new({ name = "screen", x = 0, y = 0, width = 100, height = 50 })
  return heard
end

local film = { name = "a.mp4", url = "http://127.0.0.1/", key = "screen", stream = true, start = 5000 }

t.test("a script's video starts a while after it is asked for, and a pause before that is lost", function()
  local m = t.mudlet()
  local heard = heardVideos(m)
  playVideoFile(film)
  pauseVideos({ key = "screen" })
  t.eq(heard, {})
  m.begin("screen")
  pauseVideos({ key = "screen" })
  t.eq(heard, { "Started a.mp4 video screen", "Paused a.mp4 video screen" })
  t.eq(m.videos, { { "play", "screen", "a.mp4", 5000 }, { "pause", "screen" }, { "pause", "screen" } })
end)

t.test("a paused video goes on when it is asked for without a start", function()
  local m = t.mudlet()
  local heard = heardVideos(m)
  playVideoFile(film)
  m.begin("screen")
  pauseVideos({ key = "screen" })
  playVideoFile({ name = "a.mp4", url = "http://127.0.0.1/", key = "screen", stream = true })
  t.eq(heard[3], "Started a.mp4 video screen")
  t.eq(#heard, 3)
end)

t.test("a script's video goes on when it is asked for again, also with another start, until a stop", function()
  local m = t.mudlet()
  local heard = heardVideos(m)
  playVideoFile(film)
  m.begin("screen")
  t.eq(m.film("screen").at, 5000)
  playVideoFile(t.copy(film, { start = 9000 }))
  t.eq({ #heard, m.film("screen").state, m.film("screen").at }, { 1, "playing", 5000 })
  pauseVideos({ key = "screen" })
  playVideoFile(t.copy(film, { start = 9000 }))
  t.eq({ heard[3], m.film("screen").at }, { "Started a.mp4 video screen", 5000 })
  stopVideos({ key = "screen" })
  playVideoFile(t.copy(film, { start = 9000 }))
  m.begin("screen")
  t.eq(m.film("screen").at, 9000)
end)

t.test("a pause in the event of the start keeps a script's video from going to its place", function()
  local m = t.mudlet()
  local id = registerAnonymousEventHandler("sysMediaStarted", function() pauseVideos({ key = "screen" }) end)
  Geyser.Label:new({ name = "screen", x = 0, y = 0, width = 100, height = 50 })
  playVideoFile(film)
  m.begin("screen")
  t.eq({ m.film("screen").state, m.film("screen").at }, { "paused", 0 })
  killAnonymousEventHandler(id)
end)

t.test("a stop ends a script's video at once, and another key's goes on", function()
  local m = t.mudlet()
  local heard = heardVideos(m)
  playVideoFile(film)
  m.begin("screen")
  stopVideos({ key = "other" })
  t.eq(#heard, 1)
  stopVideos({ key = "screen" })
  t.eq(heard[2], "Finished a.mp4 video screen")
  stopVideos({ key = "screen" })
  t.eq(#heard, 2)
end)

t.test("a script's video that can't be played ends without a start", function()
  local m = t.mudlet()
  local heard = heardVideos(m)
  playVideoFile(film)
  m.endVideo("screen")
  t.eq(heard, { "Finished a.mp4 video screen" })
end)

t.test("a label can move to a window of its own, which the player can close without a word to Geyser", function()
  local m = t.mudlet()
  local label = Geyser.Label:new({ name = "screen", x = 10, y = 20, width = 100, height = 50 })
  local window = Geyser.UserWindow:new({ name = "big", titleText = "A film", x = 30, y = 40, width = 600, height = 400,
    docked = false, autoDock = false, restoreLayout = false })
  t.eq({ getUserWindowSize("big") }, { 600, 400 })
  label:changeContainer(window)
  label:resize("100%", "50%")
  local at = m.widget("screen")
  t.eq({ at.window, at.w, at.h, at.visible }, { "big", 600, 200, true })
  m.resizeWindow("big", 800, 500)
  t.eq(m.widget("screen").w, 800)
  m.closeWindow("big")
  t.eq({ windowVisible("big"), m.widget("screen").visible, window.hidden }, { false, false, false })
  window:hide()
  window:show()
  t.eq({ windowVisible("big"), m.widget("screen").visible }, { true, true })
  label:changeContainer(Geyser)
  t.eq(m.widget("screen").window, "main")
  window:delete()
  t.eq({ m.widget("big"), Geyser.windowList.bigContainer }, {})
end)

t.test("Mudlet Web says what its Lua runs on", function()
  t.mudlet()
  t.eq({ getOS() }, { "mac", "1.0", "arm64" })
  t.mudlet{ web = true }
  t.eq({ getOS() }, { "mac", "1.0", "wasm (32-bit)" })
end)
