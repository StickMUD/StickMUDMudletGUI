-- How long Bag, Effects, Skills and Events take to draw, in milliseconds, whichever are on screen: with nothing
-- changed, with everything new, and what a passing second costs.
local function time(work)
  local watch = createStopWatch()
  startStopWatch(watch)
  work()
  local took = stopStopWatch(watch)
  deleteStopWatch(watch)
  return math.floor(took * 1000 + 0.5)
end

local made = {}
for _, id in ipairs({ "bag", "effects", "skills", "events" }) do
  local panel = StickMUD.panels.defs[id]
  if StickMUD.panels.isVisible(id) then
    local same = time(function() panel:draw() end)
    local second = StickMUD.timers.listeners["panel." .. id]
    for _, effect in ipairs(StickMUD.state.effects) do
      effect.ends = effect.ends and effect.ends - 1
    end
    second = second and time(second)
    panel.list.set({})
    made[id] = { same = same, second = second, new = time(function() panel:draw() end) }
  end
end
return made
