-- For sweep.txt. A picture takes too long to come at a moment that passes, so liveClock(rate, seconds) lets the
-- package's clock run slower or, with 0, stand still, from the moment when a sweep has gone on for that long. Without a
-- rate it is Mudlet's clock again. liveSweep() says where the sweep is, or "no sweep", and fails when it does not lie
-- on the card. liveSteps() tells what the steps of the last sweep took. liveTwenty() opens a card twenty times.
-- liveCount() counts.
local finery, timers = StickMUD.finery, StickMUD.timers
liveReal = liveReal or { now = timers.now, sweep = finery.sweep, tempTimer = tempTimer }
local real = liveReal
local began, steps = 0, nil

function liveClock(rate, seconds)
  if not rate then
    timers.now = real.now
    return "Mudlet's clock"
  end
  local from, at = real.now(), seconds and began + seconds or timers.now()
  timers.now = function() return at + (real.now() - from) * rate end
  if seconds and windowType("sm_over_finery_sparks") then
    local frame = math.min(28, math.floor(seconds / 0.08))
    pauseMovie("sm_over_finery_sparks")
    setMovieFrame("sm_over_finery_sparks", frame)
  end
  return string.format("the clock at %g of its speed, %.2f s after the start", rate, at - began)
end

function finery.sweep(...)
  began = timers.now()
  steps = { count = 0, took = 0, gap = 0, last = real.now(), cpu = os.clock(), first = real.now() }
  return real.sweep(...)
end

function tempTimer(seconds, work, again)
  if seconds ~= 0.033 then
    return real.tempTimer(seconds, work, again or false)
  end
  local mine = steps
  return real.tempTimer(seconds, function()
    local now, before = real.now(), os.clock()
    work()
    mine.count, mine.took = mine.count + 1, mine.took + os.clock() - before
    mine.gap, mine.last, mine.used = math.max(mine.gap, now - mine.last), now, os.clock() - mine.cpu
  end, again or false)
end

function liveSteps()
  return string.format("%d steps in %.2f s, %.2f ms each without painting, %.0f ms between two at most, and all of "
    .. "Mudlet worked for %.2f s", steps.count, steps.last - steps.first, steps.took * 1000 / steps.count,
    steps.gap * 1000, steps.used)
end

local function box(widget)
  return { x = widget:get_x(), y = widget:get_y(), w = widget:get_width(), h = widget:get_height() }
end

function liveSweep()
  local over = Geyser.windowList.sm_over
  local band = over and over.windowList.sm_over_finery_sweep
  local sparks = over and over.windowList.sm_over_finery_sparks
  assert(not band == not sparks, "one of the two labels is there without the other")
  if not band then
    assert(not windowType("sm_over_finery_sweep") and not windowType("sm_over_finery_sparks"), "a label is left")
    return "no sweep"
  end
  local at, card, lights = box(band), StickMUD.parts.popupAt(), box(sparks)
  local place = string.format("%d,%d %dx%d", at.x, at.y, at.w, at.h)
  assert(place == string.format("%d,%d %dx%d", card.x, card.y, card.w, card.h), "the sweep is at " .. place)
  assert(lights.x >= at.x and lights.y >= at.y and lights.x + lights.w <= at.x + at.w
    and lights.y + lights.h <= at.y + at.h, "the sparks reach out of the card")
  local above = false
  for _, name in ipairs(over.windows) do
    local id = name:match("^sm_over_finery_(.*)$")
    if id == "sweep" then
      above = true
    elseif id ~= "sparks" and not over.windowList[name].hidden then
      assert((id ~= nil) == above, name .. " is on the wrong side of the sweep")
    end
  end
  local theme, top, right = band.css:match('/art/themes/(%l+)%-sweep%.png"%) (%d+) (%d+) ')
  return string.format("%s, %.0f%% of its way, on the card at %s, sparks %dx%d", theme,
    theme == "riptide" and top / 4.44 or right / 5.52, place, lights.w, lights.h)
end

function liveCount()
  local made = 0
  local function look(inside)
    for _, widget in pairs(inside.windowList) do
      made = made + 1
      look(widget)
    end
  end
  look(Geyser)
  return string.format("%d widgets, %d timers", made, getProfileStats().timers.total)
end

function liveTwenty(name, other)
  local left = 20
  local function open()
    StickMUD.card.close()
    StickMUD.card.open(left % 2 == 0 and name or other)
    left = left - 1
    if left > 0 then
      real.tempTimer(0.15, open)
    end
  end
  open()
end
