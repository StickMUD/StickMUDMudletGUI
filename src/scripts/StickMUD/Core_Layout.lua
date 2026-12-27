StickMUD.layout = StickMUD.layout or { handlers = {} }

local layout = StickMUD.layout
local bus, settings, timers = StickMUD.bus, StickMUD.settings, StickMUD.timers

local leastColumns = 80
-- The main window's scroll bar and the gap beside it.
local scrollBar = 16
local railWidth, tabRow, mapLine, momentHeight = 46, 32, 34, 64
local quietStrip, strip, effectsRow = 46, 54, 34

-- Percent of the window, least and most.
local sides = { narrow = { 22, 260, 340 }, normal = { 27, 300, 430 }, wide = { 32, 340, 520 } }
local fullSide, fullSecond = { 24, 300, 430 }, { 21, 260, 380 }

local function share(w, column)
  return math.max(column[2], math.min(column[3], math.floor(w * column[1] / 100)))
end

-- What is drawn, wrapped and told to the game goes by whole pixels to a character. getColumnCount does not.
local function columns(w, left, right, charWidth)
  return math.floor((w - left - right - scrollBar) / charWidth)
end

function layout.compute(w, h, o)
  w, h = math.max(w, 0), math.max(h, 0)
  local left, top = math.max(0, math.min(o.left, w)), math.max(0, math.min(o.top, h))
  -- However small the window, half of it stays the game's.
  local rail = math.min(railWidth, math.floor((w - left) / 2))
  local mode, side, second = "quiet", share(w, sides[o.width]), 0
  local bigSide, bigSecond = share(w, fullSide), share(w, fullSecond)
  if o.mode == "full" and columns(w, left, rail + bigSide + bigSecond, o.charWidth) >= leastColumns then
    mode, side, second = "full", bigSide, bigSecond
  elseif o.mode ~= "quiet" and columns(w, left, rail + side, o.charWidth) >= leastColumns then
    mode = "balanced"
  end

  local tall, half = mode == "quiet" and quietStrip or strip, math.floor((h - top) / 2)
  local row = o.effectsRow and tall + effectsRow <= half and effectsRow or nil
  tall = math.min(tall + (row or 0), half)
  local railX, bottom = w - rail, h - tall
  local height = bottom - top
  local secondX = railX - second
  local sideX = mode == "quiet" and secondX or secondX - side
  local drawer = math.min(side, sideX - left)
  local moment = math.min(momentHeight, height)

  local slots = {}
  if mode ~= "quiet" then
    local sideTop = math.min(tabRow + math.floor(side * 10 / 16) + mapLine, math.floor(height * 55 / 100))
    slots.sideTop = { x = sideX, y = top, w = side, h = sideTop }
    slots.sideBottom = { x = sideX, y = top + sideTop, w = side, h = height - sideTop }
  end
  if mode == "full" then
    local secondTop = math.floor(height * 55 / 100)
    slots.secondTop = { x = secondX, y = top, w = second, h = secondTop }
    slots.secondBottom = { x = secondX, y = top + secondTop, w = second, h = height - secondTop }
  end

  return {
    mode = mode,
    borders = { right = w - sideX, bottom = tall },
    rail = { x = railX, y = top, w = rail, h = height },
    strip = { x = left, y = bottom, w = w - left, h = tall, row = row },
    drawer = { x = sideX - drawer, y = top, w = drawer, h = height },
    moment = mode == "quiet" and { x = sideX - drawer, y = bottom - moment, w = drawer, h = moment }
      or { x = sideX, y = top, w = side, h = moment },
    slots = slots,
  }
end

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end
  for key, item in pairs(a) do
    if not same(item, b[key]) then
      return false
    end
  end
  for key in pairs(b) do
    if a[key] == nil then
      return false
    end
  end
  return true
end

-- The key holds all that a layout depends on.
local function measure()
  local w, h = getMainWindowSize()
  if not w then
    w, h = 0, 0
  end
  local borders = getBorderSizes()
  local o = {
    mode = settings.get("mode"), width = settings.get("width"), charWidth = calcFontSize("main"), left = borders.left,
    top = borders.top, effectsRow = settings.get("effectsRow"),
  }
  return table.concat({ w, h, o.mode, o.width, o.charWidth, o.left, o.top, tostring(o.effectsRow) }, " "), w, h, o, borders
end

-- Whether we have set these, at any size of the window.
local function areOurs(borders)
  if borders.bottom == quietStrip or borders.bottom == quietStrip + effectsRow then
    return borders.right == railWidth
  end
  return (borders.bottom == strip or borders.bottom == strip + effectsRow) and borders.right >= railWidth + sides.narrow[2]
    and borders.right <= railWidth + fullSide[3] + fullSecond[3]
end

-- 134 set the top border to a 20th of the height, the bottom one to a 10th and the left one to 0. Its file stays until
-- our settings are on the disk.
local function areFrom134(borders)
  return borders.left == 0 and borders.right ~= 0 and borders.top ~= 0
    and math.floor(borders.bottom / 2) == borders.top and io.exists(getMudletHomeDir() .. "/Layout_Settings.lua")
end

-- Mudlet saves our wrap and borders with the profile as if they were the player's. What the player had is kept
-- in the settings, on disk before anything changes, and counts for more than what the window has at a start.
local function takeOwn()
  local own = settings.get("own") or {}
  local wrap, borders = getWindowWrap("main"), getBorderSizes()
  -- Only a wrap within what we have set is ours. The own one says nothing: the player may have changed it since
  -- the profile was saved.
  local ours = own.lowered and own.raised and wrap >= own.lowered and wrap <= own.raised
  if not own.wrap or not ours then
    own.wrap = wrap
  end
  if not (own.right and own.bottom) then
    own.right, own.bottom = borders.right, borders.bottom
    if areOurs(borders) then
      own.right, own.bottom = 0, 0
    elseif areFrom134(borders) then
      -- Not read back: a handler of 134 that is still there sets them again at once.
      own.right, own.bottom = 0, 0
      setBorderSizes(0)
    end
  end
  layout.own, layout.wrap = own, wrap
  settings.set("own", own)
  settings.flush()
end

-- Mudlet has no event for a changed wrap. One that is not what we left there is the player's choice.
local function noteWrap()
  local wrap = getWindowWrap("main")
  if wrap ~= layout.wrap then
    layout.wrap, layout.own.wrap = wrap, wrap
    settings.set("own", layout.own)
  end
end

local function fitWrap(fit)
  noteWrap()
  -- So little is a window on its way to its real size, and text that arrives now would stay wrapped to it.
  if fit < 10 or settings.locked or settings.unsaved then
    return
  end
  local own = layout.own
  local wrap = math.min(own.wrap, fit)
  if wrap ~= layout.wrap then
    if wrap < own.wrap then
      own.lowered, own.raised = math.min(own.lowered or wrap, wrap), math.max(own.raised or wrap, wrap)
      settings.set("own", own)
      settings.flush()
      if settings.unsaved then
        return
      end
    end
    layout.wrap = wrap
    setWindowWrap("main", wrap)
  end
end

function layout.apply()
  if not layout.own then
    takeOwn()
  end
  local key, w, h, o, borders = measure()
  layout.on, layout.key = true, key
  local real = w > 0 and h > 0
  if not real and layout.r then
    return
  end
  local r = layout.compute(w, h, o)
  if real then
    if borders.right ~= r.borders.right or borders.bottom ~= r.borders.bottom then
      setBorderSizes(borders.top, r.borders.right, r.borders.bottom, borders.left)
      -- The resize this raised has run by now, and a script that answered it may have led to a newer layout.
      if layout.key ~= key or not layout.on then
        return
      end
    end
    fitWrap(columns(w, borders.left, r.borders.right, o.charWidth))
  end
  if not same(r, layout.r) then
    layout.r = r
    bus.emit("layout", r)
  end
end

function layout.restore()
  if not layout.own then
    if not settings.get("own") then
      return
    end
    takeOwn()
  end
  noteWrap()
  local own, borders = layout.own, getBorderSizes()
  layout.on, layout.own, layout.wrap, layout.key, layout.r = false, nil, nil, nil, nil
  setBorderSizes(borders.top, own.right, own.bottom, borders.left)
  setWindowWrap("main", own.wrap)
  settings.set("own", nil)
  settings.flush()
end

function layout.setMode(mode)
  settings.set("mode", mode)
end

function layout.nextMode()
  layout.setMode(({ quiet = "balanced", balanced = "full", full = "quiet" })[settings.get("mode")])
end

-- Our own borders raise a resize too, with nothing in it that a layout depends on.
local function changed()
  if layout.on and measure() ~= layout.key then
    layout.apply()
  end
end

-- Nothing tells of a changed wrap, and a border that something else changed is not answered in its own resize:
-- two scripts that each want theirs would never end. It also runs while Mudlet asks at the end whether to save the
-- profile, which must not get our borders then. After a minute the player must have chosen Cancel.
local function check()
  if layout.on and not (layout.leftAt and timers.now() - layout.leftAt < 60) then
    layout.apply()
  end
end

local function leaving()
  if layout.on then
    noteWrap()
  end
  settings.flush()
  -- Mudlet saves the profile next, and the next start could not tell what is ours in it from what is the player's.
  if layout.on and (settings.locked or settings.unsaved) then
    local own, borders = layout.own, getBorderSizes()
    layout.leftAt = timers.now()
    setBorderSizes(borders.top, own.right, own.bottom, borders.left)
    layout.wrap = own.wrap
    setWindowWrap("main", own.wrap)
    bus.emit("leaving")
  end
end

local function deafen()
  for event, id in pairs(layout.handlers) do
    killAnonymousEventHandler(id)
    layout.handlers[event] = nil
  end
end

function layout.start()
  deafen()
  -- Mudlet reports a new font for the main window as a changed setting.
  for event, fn in pairs({ sysWindowResizeEvent = changed, sysSettingChanged = changed, sysExitEvent = leaving }) do
    layout.handlers[event] = registerAnonymousEventHandler(event, fn)
  end
  bus.on("settings", "layout", changed)
  timers.every("layout", check)
  layout.apply()
end

function layout.stop()
  deafen()
  bus.off("layout")
  timers.stop("layout")
  layout.restore()
end
