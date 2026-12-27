local t = require("harness")

local path = t.home .. "/StickMUD_Settings.lua"

local function options(mode, changes)
  return t.copy({ mode = mode, width = "normal", charWidth = 8, left = 0, top = 0 }, changes)
end

local function compute(w, h, mode, changes)
  if not StickMUD then
    t.mudlet()
  end
  return StickMUD.layout.compute(w, h, options(mode, changes))
end

local function columns(w, r, left, charWidth)
  return math.floor((w - (left or 0) - r.borders.right - 16) / (charWidth or 8))
end

-- A Mudlet with the settings loaded and the layout not yet started. `had` is what the profile holds.
local function ready(had, about)
  had = had or {}
  local m = t.mudlet(about)
  setWindowWrap("main", had.wrap or 100)
  setBorderSizes(had.top or 0, had.right or 0, had.bottom or 0, had.left or 0)
  StickMUD.settings.load()
  return m, StickMUD.layout
end

local function begin(had, about)
  local m, layout = ready(had, about)
  layout.start()
  return m, layout
end

-- Mudlet starts again with the wrap and the borders the last one had, which is what it saves with the profile.
local function again(m, width)
  local now = m.borders()
  return begin({ wrap = getWindowWrap("main"), top = now.top, right = now.right, bottom = now.bottom, left = now.left },
    { files = m.files, width = width })
end

local function heard()
  local list = {}
  StickMUD.bus.on("layout", "test", function(r)
    list[#list + 1] = r
  end)
  return list
end

t.test("balanced has a side column of 27% and a strip of 54", function()
  local r = compute(1440, 900, "balanced")
  t.eq(r.mode, "balanced")
  t.eq(r.borders, { right = 434, bottom = 54 })
  t.eq(r.rail, { x = 1394, y = 0, w = 46, h = 846 })
  t.eq(r.strip, { x = 0, y = 846, w = 1440, h = 54 })
  t.eq(r.slots, {
    sideTop = { x = 1006, y = 0, w = 388, h = 308 }, sideBottom = { x = 1006, y = 308, w = 388, h = 538 },
  })
  t.eq(r.drawer, { x = 618, y = 0, w = 388, h = 846 })
  t.eq(r.moment, { x = 1006, y = 0, w = 388, h = 64 })
end)

t.test("a row for the effects makes the strip taller, unless it would take more than half of the window", function()
  local function strip(mode, h)
    return compute(1440, h, mode, { effectsRow = true })
  end
  local r = strip("balanced", 900)
  t.eq({ r.borders.bottom, r.strip }, { 88, { x = 0, y = 812, w = 1440, h = 88, row = 34 } })
  t.eq(r.rail.h, 812)
  t.eq(strip("quiet", 900).strip, { x = 0, y = 820, w = 1440, h = 80, row = 34 })
  t.eq(strip("balanced", 176).strip.h, 88)
  t.eq(strip("balanced", 175).strip, { x = 0, y = 121, w = 1440, h = 54 })
end)

t.test("the row for the effects comes and goes with its setting", function()
  local m = ready()
  local list = heard()
  StickMUD.layout.start()
  StickMUD.settings.set("effectsRow", true)
  t.eq({ m.borders().bottom, list[#list].strip.row }, { 88, 34 })
  StickMUD.settings.set("effectsRow", false)
  t.eq({ m.borders().bottom, list[#list].strip.row }, { 54, nil })
end)

t.test("a border with the row for the effects is known as ours without the settings", function()
  for _, ours in ipairs({ { right = 434, bottom = 88 }, { right = 46, bottom = 80 } }) do
    local m, layout = begin(ours)
    layout.stop()
    t.eq(m.borders(), { top = 0, right = 0, bottom = 0, left = 0 })
  end
end)

t.test("quiet has only the rail and a strip of 46", function()
  local r = compute(1440, 900, "quiet")
  t.eq(r.mode, "quiet")
  t.eq(r.borders, { right = 46, bottom = 46 })
  t.eq(r.slots, {})
  t.eq(r.strip.h, 46)
  t.eq(r.drawer, { x = 1006, y = 0, w = 388, h = 854 })
  t.eq(r.moment, { x = 1006, y = 790, w = 388, h = 64 })
end)

t.test("full puts the second column between the side column and the rail", function()
  local r = compute(1280, 720, "full")
  t.eq(r.mode, "full")
  t.eq(r.borders, { right = 621, bottom = 54 })
  t.eq(columns(1280, r), 80)
  t.eq(r.slots, {
    sideTop = { x = 659, y = 0, w = 307, h = 257 }, sideBottom = { x = 659, y = 257, w = 307, h = 409 },
    secondTop = { x = 966, y = 0, w = 268, h = 366 }, secondBottom = { x = 966, y = 366, w = 268, h = 300 },
  })
  t.eq(r.drawer, { x = 352, y = 0, w = 307, h = 666 })
  t.eq(r.moment, { x = 659, y = 0, w = 307, h = 64 })
end)

t.test("a mode that leaves the game under 80 columns steps down", function()
  t.eq(compute(1280, 720, "full", { charWidth = 9 }).mode, "balanced")
  t.eq(compute(1279, 720, "full").mode, "full")
  t.eq(compute(1270, 720, "full").mode, "balanced")
  t.eq(compute(800, 600, "full").mode, "quiet")
  t.eq(compute(800, 600, "balanced").mode, "quiet")
end)

t.test("each width keeps to its share and its limits", function()
  for width, want in pairs({ narrow = { 260, 316, 340 }, normal = { 300, 388, 430 }, wide = { 340, 460, 520 } }) do
    for i, w in ipairs({ 1050, 1440, 1920 }) do
      local r = compute(w, 900, "balanced", { width = width, charWidth = 7 })
      t.eq(r.borders.right, want[i] + 46, width .. " at " .. w)
    end
  end
  t.eq(compute(1920, 1080, "balanced").borders.right, 476)
  t.eq(compute(2400, 1080, "full").borders.right, 430 + 380 + 46)
end)

t.test("the side's top slot is at most 55% of the column", function()
  t.eq(compute(1440, 454, "balanced").slots.sideTop.h, 220)
end)

local function checkBoxes(r, w, h, left, top, note)
  local boxes = { rail = r.rail, strip = r.strip, drawer = r.drawer, moment = r.moment }
  local slots = {}
  for name, box in pairs(r.slots) do
    boxes[name] = box
    slots[#slots + 1] = box
  end
  for name, box in pairs(boxes) do
    local at = note .. " " .. name
    for _, side in ipairs({ "x", "y", "w", "h" }) do
      t.ok(box[side] >= 0 and box[side] % 1 == 0, at .. " " .. side .. "=" .. box[side])
    end
    t.ok(box.x >= left and box.x + box.w <= w and box.y >= top and box.y + box.h <= h, at .. " is outside")
  end
  for i, a in ipairs(slots) do
    for j = i + 1, #slots do
      local b = slots[j]
      t.ok(a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y, note .. " slots overlap")
    end
    t.ok(a.x + a.w <= r.rail.x and a.y + a.h <= r.strip.y, note .. " a slot lies on the frame")
  end
  t.ok(r.mode == "quiet" or columns(w, r, left) >= 80, note .. " under 80 columns")
end

t.test("every box is sane at every size", function()
  for w = 300, 2000, 50 do
    for h = 200, 1200, 100 do
      for _, mode in ipairs({ "quiet", "balanced", "full" }) do
        checkBoxes(compute(w, h, mode), w, h, 0, 0, w .. "x" .. h .. " " .. mode)
        local pushed = compute(w, h, mode, { left = 120, top = 30, width = "wide" })
        checkBoxes(pushed, w, h, 120, 30, w .. "x" .. h .. " " .. mode .. " pushed in")
      end
    end
  end
end)

t.test("with hardly any window, or none, no box is negative and half the room stays the game's", function()
  for _, size in ipairs({ { 0, 0 }, { 1, 1 }, { 50, 3 }, { 60, 40 }, { 130, 200 }, { -5, -40 } }) do
    for _, mode in ipairs({ "quiet", "balanced", "full" }) do
      local w, h = math.max(size[1], 0), math.max(size[2], 0)
      local r = compute(size[1], size[2], mode)
      checkBoxes(r, w, h, 0, 0, size[1] .. "x" .. size[2] .. " " .. mode)
      t.ok(r.borders.right <= w / 2 and r.borders.bottom <= h / 2, size[1] .. "x" .. size[2])
    end
  end
  checkBoxes(compute(100, 100, "full", { left = 300, top = 200 }), 100, 100, 100, 100, "borders wider than the window")
  checkBoxes(compute(1000, 700, "full", { left = -50, top = -20 }), 1000, 700, 0, 0, "negative borders")
end)

t.test("the player's own left and top borders push the boxes in", function()
  local r = compute(1440, 900, "balanced", { left = 120, top = 30 })
  t.eq(r.strip, { x = 120, y = 846, w = 1320, h = 54 })
  t.eq(r.rail, { x = 1394, y = 30, w = 46, h = 816 })
  t.eq(r.slots.sideTop.y, 30)
  t.eq(compute(1280, 720, "full", { left = 120 }).mode, "balanced")
end)

t.test("compute calls nothing of Mudlet and leaves its options alone", function()
  local m = t.mudlet()
  local given, calls = options("full"), t.copy(m.calls)
  t.eq(StickMUD.layout.compute(1280, 720, given), StickMUD.layout.compute(1280, 720, given))
  t.eq(given, options("full"))
  t.eq(m.calls, calls)
end)

t.test("a mode that does not fit is kept as the choice and comes back with the room", function()
  local m, layout = begin()
  layout.setMode("full")
  m.resize(800, 600)
  t.eq(layout.r.mode, "quiet")
  t.eq(StickMUD.settings.get("mode"), "full")
  m.resize(1920, 1080)
  t.eq(layout.r.mode, "full")
end)

t.test("nextMode goes from quiet to balanced to full to quiet", function()
  local m, layout = begin()
  local modes = {}
  for i = 1, 3 do
    layout.nextMode()
    modes[i] = layout.r.mode
  end
  t.eq(modes, { "full", "quiet", "balanced" })
  t.eq(StickMUD.settings.get("mode"), "balanced")
  t.ok(not pcall(layout.setMode, "loud"))
end)

t.test("the player's own left and top borders stay as they are, and count against the 80 columns", function()
  local m, layout = begin({ left = 120, top = 30 }, { width = 1280, height = 720 })
  local function own()
    t.eq({ m.borders().left, m.borders().top }, { 120, 30 })
  end
  own()
  layout.setMode("full")
  t.eq(layout.r.mode, "balanced")
  m.resize(1000, 700)
  own()
  layout.restore()
  own()
end)

t.test("a left border changed while we run moves the layout", function()
  local m, layout = begin()
  local list = heard()
  setBorderLeft(100)
  t.eq(#list, 1)
  t.eq(layout.r.strip.x, 100)
  t.eq(m.borders(), { top = 0, right = 434, bottom = 54, left = 100 })
end)

t.test("a wrap of 70 stays 70", function()
  local m, layout = begin({ wrap = 70 })
  t.eq(getWindowWrap("main"), 70)
  m.resize(800, 600)
  t.eq(getWindowWrap("main"), 70)
  layout.restore()
  t.eq(getWindowWrap("main"), 70)
end)

t.test("a wrap of 200 is lowered to the columns that fit, and given back", function()
  local m, layout = begin({ wrap = 200 })
  t.eq(getWindowWrap("main"), math.floor((1440 - 434 - 16) / 8))
  m.resize(1920, 1080)
  t.eq(getWindowWrap("main"), math.floor((1920 - 476 - 16) / 8))
  layout.setMode("quiet")
  t.eq(getWindowWrap("main"), 200)
  layout.setMode("full")
  t.ok(getWindowWrap("main") < 200)
  layout.restore()
  t.eq(getWindowWrap("main"), 200)
end)

t.test("a wrap set so high that nothing wraps comes back as it was", function()
  local m, layout = begin({ wrap = 99999999 })
  t.eq(getWindowWrap("main"), 123)
  m, layout = again(m)
  layout.restore()
  t.eq(getWindowWrap("main"), 99999999)
end)

t.test("a wrap the player changes while we run is the new own value", function()
  local m, layout = begin({ wrap = 200 })
  setWindowWrap("main", 90)
  m.resize(1500, 900)
  t.eq(getWindowWrap("main"), 90)
  setWindowWrap("main", 300)
  m.resize(1440, 900)
  t.eq(getWindowWrap("main"), 123)
  layout.restore()
  t.eq(getWindowWrap("main"), 300)
end)

t.test("a wrap changed just before restore stays", function()
  local m, layout = begin({ wrap = 200 })
  setWindowWrap("main", 90)
  layout.restore()
  t.eq(getWindowWrap("main"), 90)
end)

t.test("restore gives back the right and bottom borders, and may run twice", function()
  local m, layout = begin({ right = 30, bottom = 20, left = 5, top = 6 })
  m.resize(1000, 700)
  layout.restore()
  t.eq(m.borders(), { top = 6, right = 30, bottom = 20, left = 5 })
  setBorderRight(77)
  setWindowWrap("main", 55)
  layout.restore()
  t.eq(m.borders().right, 77)
  t.eq(getWindowWrap("main"), 55)
end)

t.test("after restore a resize or a choice changes nothing until apply", function()
  local m, layout = begin({ right = 30 })
  layout.restore()
  local list = heard()
  m.resize(1000, 700)
  layout.setMode("full")
  t.eq(m.borders(), { top = 0, right = 30, bottom = 0, left = 0 })
  t.eq(list, {})
  layout.apply()
  t.eq(#list, 1)
  t.eq(m.borders().bottom, 46)
end)

t.test("apply twice at one size sets the borders once and announces once", function()
  local m, layout = ready()
  local list, before = heard(), m.calls.setBorderSizes
  layout.apply()
  layout.apply()
  t.eq(m.calls.setBorderSizes, before + 1)
  t.eq(list, { layout.r })
end)

t.test("the resize that our own borders raise starts nothing", function()
  local m, layout = begin()
  local list, resizes, before = heard(), 0, m.calls.setBorderSizes
  registerAnonymousEventHandler("sysWindowResizeEvent", function() resizes = resizes + 1 end)
  m.resize(1000, 700)
  t.eq(m.calls.setBorderSizes, before + 1)
  t.eq(resizes, 2)
  t.eq(#list, 1)
end)

t.test("a script that fights over the right border does not make a loop", function()
  local m = begin()
  local list = heard()
  registerAnonymousEventHandler("sysWindowResizeEvent", function() setBorderRight(300) end)
  local before = m.calls.setBorderSizes
  m.resize(1000, 700)
  t.eq(m.calls.setBorderSizes, before + 1)
  t.eq(m.borders(), { top = 0, right = 300, bottom = 46, left = 0 })
  t.eq(#list, 1)
  m.advance(3)
  t.eq(m.calls.setBorderSizes, before + 4, "one try a second")
  t.eq(m.borders(), { top = 0, right = 300, bottom = 46, left = 0 })
  t.eq(#list, 1)
end)

t.test("a wrap set too wide is lowered within a second, and given back", function()
  local m, layout = begin()
  local list = heard()
  setWindowWrap("main", 300)
  m.advance(1)
  t.eq(getWindowWrap("main"), 123)
  t.eq(list, {})
  layout.restore()
  t.eq(getWindowWrap("main"), 300)
end)

t.test("a right or bottom border changed by something else is put right within a second", function()
  local m, layout = begin({ right = 30, bottom = 20 })
  local list, before = heard(), m.calls.setBorderSizes
  setBorderRight(0)
  setBorderBottom(200)
  t.eq(m.calls.setBorderSizes, before)
  m.advance(1)
  t.eq(m.borders(), { top = 0, right = 434, bottom = 54, left = 0 })
  t.eq(m.calls.setBorderSizes, before + 1)
  t.eq(list, {})
  layout.restore()
  t.eq(m.borders(), { top = 0, right = 30, bottom = 20, left = 0 })
end)

t.test("a second in which nothing changed writes, sets and announces nothing", function()
  local m = begin({ wrap = 200, right = 30 })
  m.advance(2)
  local list, topics, writes, open = heard(), 0, 0, io.open
  StickMUD.bus.on("settings", "test", function() topics = topics + 1 end)
  io.open = function(...)
    writes = writes + 1
    return open(...)
  end
  local widgets, wraps, borders = m.changes(), m.calls.setWindowWrap, m.calls.setBorderSizes
  m.advance(5)
  t.eq({ m.changes(), m.calls.setWindowWrap, m.calls.setBorderSizes }, { widgets, wraps, borders })
  t.eq({ topics, writes, #list }, { 0, 0, 0 })
end)

t.test("the check each second ends with restore and stop", function()
  local m, layout = begin({ right = 30 })
  layout.restore()
  m.advance(3)
  t.eq(m.borders().right, 30)
  layout.apply()
  t.eq(m.timerCount(), 1)
  layout.stop()
  t.eq(m.timerCount(), 0)
end)

t.test("a listener that changes the left border in the middle is answered last, once", function()
  local m, layout = begin()
  local list = heard()
  registerAnonymousEventHandler("sysWindowResizeEvent", function()
    if m.borders().right == 46 then
      setBorderLeft(80)
    end
  end)
  m.resize(700, 700)
  t.eq(#list, 1)
  t.eq(list[1].strip.x, 80)
  t.eq(m.borders(), { top = 0, right = 46, bottom = 46, left = 80 })
end)

t.test("layout is announced only when a box changed", function()
  local m, layout = begin()
  local list = heard()
  m.raise("sysWindowResizeEvent", 1, 1, "main")
  StickMUD.settings.set("theme", "day")
  t.eq(list, {})
  m.resize(1000, 700)
  t.eq(list, { layout.r })
  layout.setMode("full")
  t.eq(#list, 1, "quiet is still all that fits")
  StickMUD.settings.set("width", "narrow")
  t.eq(#list, 2)
end)

t.test("a bigger font counts at once", function()
  local m, layout = begin({}, { width = 1280, height = 720 })
  layout.setMode("full")
  t.eq(layout.r.mode, "full")
  function calcFontSize() return 9, 18 end
  m.raise("sysSettingChanged", "main window font", "Bitstream Vera Sans Mono", 16)
  t.eq(layout.r.mode, "balanced")
end)

t.test("start and stop leave no handler or timer, and may run twice", function()
  local m, layout = ready({ wrap = 200, right = 30 })
  local before = m.handlerCount()
  layout.start()
  local running = m.handlerCount()
  layout.start()
  t.eq(m.handlerCount(), running)
  m.loadScripts()
  StickMUD.layout.start()
  t.eq(m.handlerCount(), running)
  layout.stop()
  layout.stop()
  t.eq(m.handlerCount(), before)
  t.eq(m.timerCount(), 0)
  t.eq(getWindowWrap("main"), 200)
  t.eq(m.borders().right, 30)
  StickMUD.settings.set("mode", "full")
  t.eq(m.borders().right, 30)
end)

t.test("Mudlet may start again on what we left in the profile, and the own values are still known", function()
  local m, layout = begin({ wrap = 200, right = 30, bottom = 20 })
  for _, width in ipairs({ 1000, 1920, 1200 }) do
    m, layout = again(m, width)
    t.ok(getWindowWrap("main") < 200)
  end
  layout.restore()
  t.eq(getWindowWrap("main"), 200)
  t.eq(m.borders(), { top = 0, right = 30, bottom = 20, left = 0 })
end)

t.test("the own values are on disk before the window is touched", function()
  local m, layout = ready({ wrap = 200, right = 30 })
  local real, atChange = setBorderSizes, nil
  function setBorderSizes(...)
    atChange = atChange or m.files[path]
    return real(...)
  end
  layout.start()
  t.has(atChange, '["wrap"] = 200')
  t.has(atChange, '["right"] = 30')
end)

t.test("a profile save older than the last one brings no wrong own wrap", function()
  local m = begin({ wrap = 200 })
  m.resize(1000, 700)
  m.resize(1920, 1080)
  StickMUD.settings.flush()
  local layout
  m, layout = begin({ wrap = 117, right = 46, bottom = 46 }, { files = m.files, width = 1920 })
  layout.restore()
  t.eq(getWindowWrap("main"), 200)
end)

t.test("a wrap we set is ours at the next start, even above a new own wrap", function()
  local m, layout = begin({ wrap = 200 })
  t.eq(getWindowWrap("main"), 123)
  setWindowWrap("main", 90)
  m.raise("sysExitEvent")
  m, layout = begin({ wrap = 123, right = 434, bottom = 54 }, { files = m.files })
  t.eq(getWindowWrap("main"), 90)
  layout.restore()
  t.eq(getWindowWrap("main"), 90)
end)

t.test("a wrap we never set is the player's at the next start", function()
  for had, wraps in pairs({ [100] = { 90, 150 }, [200] = { 70, 122, 124, 150, 250 } }) do
    for _, wrap in ipairs(wraps) do
      local m = begin({ wrap = had })
      local layout
      m, layout = begin({ wrap = wrap, right = 434, bottom = 54 }, { files = m.files })
      layout.restore()
      t.eq(getWindowWrap("main"), wrap)
    end
  end
end)

t.test("a wrap the player changes just before Mudlet closes is kept", function()
  local m, layout = begin({ wrap = 200 })
  m.resize(1000, 700)
  setWindowWrap("main", 118)
  m.raise("sysExitEvent")
  t.has(m.files[path], '["wrap"] = 118')
  m, layout = again(m, 1920)
  t.eq(getWindowWrap("main"), 118)
  layout.restore()
  t.eq(getWindowWrap("main"), 118)
end)

t.test("restore forgets the own values, so a later install reads new ones", function()
  local m, layout = begin({ wrap = 200, right = 30 })
  layout.stop()
  m, layout = begin({ wrap = 100, right = 10 }, { files = m.files })
  t.eq(StickMUD.settings.get("own").right, 10)
  layout.restore()
  t.eq(getWindowWrap("main"), 100)
  t.eq(m.borders().right, 10)
end)

t.test("restore works from the file alone", function()
  local m, layout = begin({ wrap = 200, right = 30 })
  m, layout = ready({ wrap = getWindowWrap("main"), right = 434, bottom = 54 }, { files = m.files })
  layout.restore()
  t.eq(getWindowWrap("main"), 200)
  t.eq(m.borders(), { top = 0, right = 30, bottom = 0, left = 0 })
end)

t.test("the borders 134 saved are not the player's", function()
  local preset = { [t.home .. "/Layout_Settings.lua"] = { preset = "Normal" } }
  local m, layout = begin({ top = 45, right = 662, bottom = 90 }, { files = preset })
  t.eq(m.borders().top, 0)
  t.eq(layout.r.rail.y, 0)
  layout.restore()
  t.eq(m.borders(), { top = 0, right = 0, bottom = 0, left = 0 })
end)

t.test("134's borders are not recorded either while its own handler still sets them", function()
  local m, layout = ready({ top = 45, right = 662, bottom = 90 },
    { files = { [t.home .. "/Layout_Settings.lua"] = { preset = "Normal" } } })
  local id = registerAnonymousEventHandler("sysWindowResizeEvent", function() setBorderSizes(45, 662, 90, 0) end)
  layout.start()
  killAnonymousEventHandler(id)
  layout.stop()
  t.eq({ m.borders().right, m.borders().bottom }, { 0, 0 })
end)

t.test("borders that do not look like 134's, or without its file, are the player's", function()
  local preset = { [t.home .. "/Layout_Settings.lua"] = { preset = "Normal" } }
  for _, case in ipairs({
    { { top = 45, right = 662, bottom = 90, left = 0 } },
    { { top = 45, right = 662, bottom = 60, left = 0 }, preset },
    { { top = 45, right = 662, bottom = 90, left = 10 }, preset },
    { { top = 0, right = 30, bottom = 0, left = 0 }, preset },
  }) do
    local m, layout = begin(case[1], { files = case[2] })
    layout.restore()
    t.eq(m.borders(), case[1])
  end
end)

-- What the file held is gone, and Mudlet has saved our borders with the profile.
t.test("without the settings our own borders are not taken for the player's, in any mode, width and window", function()
  for _, mode in ipairs({ "quiet", "balanced", "full" }) do
    for _, width in ipairs({ "narrow", "normal", "wide" }) do
      for _, wide in ipairs({ 1000, 1440, 1920, 2560 }) do
        for _, lost in ipairs({ "return {{{", false }) do
          local m, layout = ready({ top = 12, left = 8 }, { width = wide })
          StickMUD.settings.set("mode", mode)
          StickMUD.settings.set("width", width)
          layout.start()
          m.advance(2)
          local now, note = m.borders(), table.concat({ mode, width, wide, tostring(lost) }, " ")
          t.ok(now.right > 0 and now.bottom > 0, note)
          m, layout = begin(now, { width = 1280, files = { [path] = lost or nil } })
          layout.stop()
          t.eq(m.borders(), { top = 12, right = 0, bottom = 0, left = 8 }, note)
        end
      end
    end
  end
end)

t.test("borders that we never set are the player's, also without the settings", function()
  for _, had in ipairs({
    { right = 434, bottom = 53 }, { right = 434, bottom = 46 }, { right = 46, bottom = 54 }, { right = 0, bottom = 54 },
    { right = 0, bottom = 46 }, { right = 305, bottom = 54 }, { right = 857, bottom = 54 }, { right = 47, bottom = 46 },
  }) do
    local m, layout = begin(had)
    layout.stop()
    t.eq(m.borders(), { top = 0, right = had.right, bottom = had.bottom, left = 0 })
  end
end)

t.test("a file of another version still gives the player's wrap and borders back", function()
  local m, layout = begin({ wrap = 200, right = 30, bottom = 20 })
  m.files[path] = m.files[path]:gsub('%["version"%] = 1', '["version"] = 99')
  m, layout = again(m)
  layout.stop()
  t.eq({ getWindowWrap("main"), m.borders() }, { 200, { top = 0, right = 30, bottom = 20, left = 0 } })
end)

-- One run of Mudlet: it opens the profile as it was saved, and saves it when it ends.
local function run(profile, files, about, act)
  local m = t.mudlet{ width = about.width or 1440, bg = profile.background, files = files }
  setWindowWrap("main", profile.wrap)
  setBorderSizes(profile.borders.top, profile.borders.right, profile.borders.bottom, profile.borders.left)
  m.unreadable[path] = about.locked
  if about.before then
    about.before(m)
  end
  m.raise("sysLoadEvent", true)
  if act then
    act(m)
  end
  -- The colors are looked at each half minute.
  m.advance(31)
  t.eq(not StickMUD.settings.locked, not about.locked)
  m.raise("sysExitEvent")
  return { wrap = getWindowWrap("main"), borders = m.borders(), background = { unpack(m.main().background, 1, 3) } }, m
end

t.test("nothing of ours is taken for the player's after a session that could not read the settings", function()
  local own = { wrap = 100, borders = { top = 0, right = 120, bottom = 10, left = 0 }, background = { 10, 20, 30 } }
  local function set(changes)
    return function()
      for key, value in pairs(changes) do
        StickMUD.settings.set(key, value)
      end
    end
  end
  for _, case in ipairs({
    { "Full picked in that session", {}, {}, set{ mode = "full" } },
    { "only a smaller window", {}, { width = 1100 } },
    { "matching turned on in that session", {}, {}, set{ matchGame = true } },
    { "all of it", {}, { width = 1100 }, set{ mode = "full", matchGame = true, theme = "day" } },
    { "the profile holds ours already", { width = 1100 }, {}, set{ mode = "full" }, set{ matchGame = true } },
    { "and it is another look", { width = 1100 }, {}, set{ theme = "day", matchGame = true }, set{ matchGame = true } },
  }) do
    local name, first, locked, act, before = unpack(case)
    local profile, m = run(own, nil, first, before)
    local had = profile
    locked.locked = true
    profile, m = run(profile, m.files, locked, act)
    t.eq({ profile.wrap, profile.background }, { had.wrap, had.background }, name .. ": left alone")
    profile, m = run(profile, m.files, {})
    StickMUD.app.stop()
    local back = { wrap = getWindowWrap("main"), borders = m.borders(),
      background = { unpack(m.main().background, 1, 3) } }
    t.eq(back, own, name)
  end
end)

t.test("a wrap or a background that the player picks while the settings cannot be read is kept", function()
  local own = { wrap = 100, borders = { top = 0, right = 0, bottom = 0, left = 0 }, background = { 10, 20, 30 } }
  local profile, m = run(own, nil, { width = 1100 })
  profile, m = run(profile, m.files, { locked = true }, function()
    setWindowWrap("main", 110)
    setBackgroundColor("main", 0, 60, 0)
  end)
  profile, m = run(profile, m.files, {})
  StickMUD.app.stop()
  t.eq({ getWindowWrap("main"), { unpack(m.main().background, 1, 3) } }, { 110, { 0, 60, 0 } })
end)

-- Opening a file for writing empties it, and then nothing fits.
local function fullDisk(m)
  local save = table.save
  table.save = function(file)
    m.files[file] = ""
    return nil, "No space left on device"
  end
  return function()
    table.save = save
  end
end

-- Another program holds the file.
local function noRename()
  os.rename = function(from)
    return nil, from .. ": Permission denied"
  end
end

t.test("nothing of ours is taken for the player's after a session that could not save", function()
  local own = { wrap = 100, borders = { top = 0, right = 30, bottom = 10, left = 0 }, background = { 10, 20, 30 } }
  local function pick()
    StickMUD.settings.set("mode", "full")
    StickMUD.settings.set("matchGame", true)
  end
  local free
  local function full(m)
    free = fullDisk(m)
  end
  -- What an earlier session was, if there was one, and then the one in which the saving fails.
  for _, case in ipairs({
    { "full at the start only", nil, { width = 1100, before = full }, function() free() end },
    { "full at the start only, and then choices", nil, { width = 1100, before = full }, function() free() pick() end },
    { "full all session", nil, { width = 1100, before = full }, nil, true },
    { "full all session, and choices", nil, { width = 1100, before = full }, pick, true },
    { "full from the middle on", nil, { width = 1100 }, function(m) pick() full(m) m.resize(900, 700) end },
    { "full in the second session", { width = 1100 }, { width = 900, before = full }, pick },
    { "full in the second session, and matching off", { width = 1100 }, { width = 900, before = full },
      function() StickMUD.settings.set("matchGame", false) end },
    { "no rename works", nil, { width = 1100, before = noRename }, pick },
    { "no rename works in the second session", { width = 1100 }, { width = 900, before = noRename }, pick },
    { "no rename works, and then the disk is full", nil, { width = 1100, before = noRename }, function(m)
      pick()
      m.advance(31)
      full(m)
      StickMUD.settings.set("width", "wide")
    end, true },
  }) do
    local name, earlier, failing, act, untouched = unpack(case, 1, 5)
    local profile, m = own, nil
    if earlier then
      profile, m = run(profile, nil, earlier, pick)
    end
    profile, m = run(profile, m and m.files, failing, act)
    if untouched then
      t.eq(profile, own, name .. ": the profile")
    end
    profile, m = run(profile, m.files, {})
    StickMUD.app.stop()
    t.eq({ wrap = getWindowWrap("main"), borders = m.borders(), background = { unpack(m.main().background, 1, 3) } },
      own, name)
  end
end)

t.test("once a save works the wrap and the background are ours as usual", function()
  local free
  local own = { wrap = 200, borders = { top = 0, right = 30, bottom = 10, left = 0 }, background = { 10, 20, 30 } }
  local _, m = run(own, nil, { before = function(m) free = fullDisk(m) end }, function(m)
    StickMUD.settings.set("matchGame", true)
    m.advance(65)
    t.eq({ getWindowWrap("main"), { unpack(m.main().background, 1, 3) } }, { 200, { 10, 20, 30 } })
    free()
    m.advance(30)
  end)
  t.eq(getWindowWrap("main"), 123)
  t.eq({ unpack(m.main().background, 1, 3) }, { StickMUD.theme.numbers(StickMUD.theme.color("field", "night")) })
  t.has(m.files[path], '["wrap"] = 200')
end)

t.test("a wrap that would widen what is on the disk is recorded first, or left", function()
  local m, layout = begin({ wrap = 200 })
  StickMUD.settings.set("width", "wide")
  t.has(m.files[path], '["lowered"] = ' .. getWindowWrap("main"))
  fullDisk(m)
  m.resize(1000, 700)
  t.eq(getWindowWrap("main"), 117, "within what the disk knows")
  m.resize(900, 700)
  t.eq(getWindowWrap("main"), 117)
end)

t.test("Mudlet's question at the end finds the player's borders while they cannot be saved", function()
  for _, how in ipairs({ "full", "locked" }) do
    local m, layout = ready({ right = 30, bottom = 10 }, { files = { [path] = { version = 1 } } })
    if how == "full" then
      fullDisk(m)
    else
      m.unreadable[path] = true
      StickMUD.settings.load()
    end
    layout.start()
    t.eq(m.borders().right, 434)
    m.raise("sysExitEvent")
    -- The timers run on while Mudlet asks whether to save the profile.
    m.advance(20)
    t.eq({ m.borders().right, m.borders().bottom }, { 30, 10 }, how)
    -- The player chose Cancel.
    m.advance(45)
    t.eq({ m.borders().right, m.borders().bottom }, { 434, 54 }, how)
  end
end)

t.test("a wrap and a background that were ours go back at the end too, and return once they are saved", function()
  local own = { wrap = 200, borders = { top = 0, right = 30, bottom = 10, left = 0 }, background = { 10, 20, 30 } }
  local free
  local profile, m = run(own, nil, { before = noRename }, function(m)
    StickMUD.settings.set("matchGame", true)
    m.advance(31)
    t.eq(getWindowWrap("main"), 123)
    free = fullDisk(m)
    StickMUD.settings.set("width", "wide")
  end)
  t.eq(profile, own)
  -- The player chose Cancel, and the disk is full still.
  m.advance(65)
  t.eq({ getWindowWrap("main"), { unpack(m.main().background, 1, 3) } }, { 200, own.background })
  t.eq({ StickMUD.match.state, StickMUD.settings.get("matchGame") }, { "unsaved", true })
  free()
  m.advance(61)
  t.ok(getWindowWrap("main") < 200)
  t.eq({ unpack(m.main().background, 1, 3) }, { StickMUD.theme.numbers(StickMUD.theme.color("field", "night")) })
  StickMUD.app.stop()
  t.eq({ getWindowWrap("main"), { unpack(m.main().background, 1, 3) } }, { 200, own.background })
end)

t.test("without a window there is a layout to draw on, and nothing of the player's is touched", function()
  local m, layout = ready({ wrap = 200, right = 30 })
  local real = getMainWindowSize
  local list = heard()
  function getMainWindowSize() return nil, "no main window" end
  layout.start()
  t.eq(#list, 1)
  t.eq(list[1].strip, { x = 0, y = 0, w = 0, h = 0 })
  t.eq(m.borders().right, 30)
  t.eq(getWindowWrap("main"), 200)
  getMainWindowSize = real
  m.raise("sysWindowResizeEvent", 1440, 900, "main")
  t.eq(m.borders().right, 434)
  t.eq(getWindowWrap("main"), 123)
end)

t.test("a hidden tab that reports little or nothing ends with the right layout", function()
  local m, layout = begin({ wrap = 200 })
  local r, wrap = layout.r, getWindowWrap("main")
  for _, size in ipairs({ { 0, 0 }, { 60, -30 }, { 60, 20 } }) do
    m.resize(size[1], size[2])
    t.ok(getWindowWrap("main") >= 10)
    m.resize(1440, 900)
    t.eq(layout.r, r)
    t.eq(m.borders(), { top = 0, right = 434, bottom = 54, left = 0 })
    t.eq(getWindowWrap("main"), wrap)
  end
  layout.restore()
  t.eq(getWindowWrap("main"), 200)
end)

t.test("the smallest window works, and all comes back when it grows", function()
  local m, layout = begin({ wrap = 200 })
  local r = layout.r
  m.resize(300, 200)
  t.eq(layout.r.borders, { right = 46, bottom = 46 })
  t.eq(getWindowWrap("main"), 29)
  m.resize(1440, 900)
  t.eq(layout.r, r)
  t.eq(getWindowWrap("main"), 123)
end)
