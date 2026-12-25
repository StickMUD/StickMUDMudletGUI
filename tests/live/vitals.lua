-- 200 updates of Char.Vitals, each made when all that the one before asked for is done. It measures the package's
-- scripts and their calls to Mudlet: the table is set here, so receiving the message and decoding its JSON are not in
-- it, nor is painting the window. liveVitals() hands over what came out, in milliseconds, or nil before the end.
-- Mudlet's clocks count whole ones, so the average is that of the whole time. The processor's time has also what Mudlet
-- does beside it.
local times, i, slowest, drawn = 200, 0, 0, 0
local whole, one = createStopWatch(), createStopWatch()

local function round(value)
  return math.floor(value * 100 + 0.5) / 100
end

function liveVitals() end

local draw = StickMUD.strip.draw
function StickMUD.strip.draw()
  drawn = drawn + 1
  return draw()
end

local began
local function update()
  i = i + 1
  resetStopWatch(one)
  startStopWatch(one)
  gmcp.Char.Vitals = { hp = 400 - i, maxhp = 400, sp = 260 - i, maxsp = 260, fp = 190 - i % 7, maxfp = 190,
    nl = 1202 - i, enemy = "Wraith", enemyhealth = i % 20 < 10 and "slightly hurt" or "in bad shape" }
  raiseEvent("gmcp.Char.Vitals", "gmcp.Char.Vitals")
  -- This timer is younger than those of the strip and the panels, so it comes after them.
  tempTimer(0, function()
    slowest = math.max(slowest, stopStopWatch(one) * 1000)
    if i < times then
      return update()
    end
    local made = { average = round(stopStopWatch(whole) * 1000 / times), slowest = round(slowest),
      processor = round((os.clock() - began) * 1000 / times) }
    deleteStopWatch(whole)
    deleteStopWatch(one)
    local shown = Geyser.windowList.sm_strip.windowList.sm_strip_health.windowList.sm_strip_health_value.html
    assert(shown:find("200", 1, true), "the last update is not on the strip: " .. shown)
    assert(drawn == times, "drawn only " .. drawn .. " times")
    StickMUD.strip.draw = draw
    function liveVitals() return made end
  end)
end

startStopWatch(whole)
began = os.clock()
update()
