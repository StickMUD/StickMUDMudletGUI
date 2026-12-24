-- How long the Bag takes to draw, in milliseconds: with nothing changed, and with everything new.
local bag = StickMUD.panels.defs.bag
local function time(work)
  local watch = createStopWatch()
  startStopWatch(watch)
  work()
  local took = stopStopWatch(watch)
  deleteStopWatch(watch)
  return math.floor(took * 1000 + 0.5)
end
local same = time(function() bag:draw() end)
bag.list.set({})
return { rows = #StickMUD.state.items.inv, same = same, new = time(function() bag:draw() end) }
