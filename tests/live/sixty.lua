-- 60 players with full flair: how long the first drawing takes, one that changes nothing, and on average 200 lists in
-- each of which one player's words are new, each made when the one before is drawn. In milliseconds. Decoding the
-- message and painting the window are not in it, as in vitals.lua. liveSixty() hands over what came out, or nil before
-- the end.
local races = { "elf", "dwarf", "human", "deep gnome", "half-orc", "tiefling" }
local realms = { "fire", "water", "earth", "wind", "spirit" }
local names = { "gold", "fire", "water", "earth", "spirit" }
local frames = { "line", "laurel", "thorns", "flames", "stars" }

local function players(changed)
  local list = {}
  for i = 1, 60 do
    local n = i % 5 + 1
    list[i] = { name = string.char(97 + i % 26, 97 + i % 7, 97 + math.floor(i / 26)) .. "ander", level = 301 - i,
      race = races[i % 6 + 1], guild = "mage", gender = i % 2 == 0 and "female" or "male",
      coder = i % 30 == 0 and 100 or 0, afk = i % 7 == 0 and 1 or 0, opt_in_pk = i % 9 == 0 and 1 or 0, tier = 5,
      words = "Words of number " .. i .. (changed and changed % 60 + 1 == i and " for " .. changed or ""),
      clan_tag = "CLAN" .. n,
      flair = { card = realms[n], name = names[n], banner = realms[n], frame = frames[n], scene = "fire",
        movement = "on" } }
  end
  return list
end

local function round(value)
  return math.floor(value * 100 + 0.5) / 100
end

local panel, made = StickMUD.panels.defs.players, {}
local draw = panel.draw
local drawn = 0
function panel:draw()
  drawn = drawn + 1
  return draw(self)
end

local function set(list)
  gmcp.Game.Players.List = list
  raiseEvent("gmcp.Game.Players.List", "gmcp.Game.Players.List")
end

local watch = createStopWatch()
local function took(work)
  resetStopWatch(watch)
  startStopWatch(watch)
  work()
  return round(stopStopWatch(watch) * 1000)
end

function liveSixty() end

made.first = took(function() set(players()) panel:draw() end)
made.same = took(function() panel:draw() end)

local times, i, inAll, slowest = 200, 0, 0, 0
local function update()
  i = i + 1
  local list = players(i)
  resetStopWatch(watch)
  startStopWatch(watch)
  set(list)
  tempTimer(0, function()
    local one = stopStopWatch(watch) * 1000
    inAll, slowest = inAll + one, math.max(slowest, one)
    if i < times then
      return update()
    end
    deleteStopWatch(watch)
    panel.draw = draw
    assert(drawn >= times, "drawn only " .. drawn .. " times")
    made.average, made.slowest = round(inAll / times), round(slowest)
    function liveSixty() return made end
  end)
end
tempTimer(0.5, function()
  drawn = 0
  update()
end)
