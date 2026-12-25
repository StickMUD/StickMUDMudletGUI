-- What a refresh of 100 players costs, in milliseconds: the first drawing, one that changes nothing, one where a player
-- went idle, one where the first player left, and the filter. The list is left scrolled down with all of them in it.
local races = { "elf", "dwarf", "human", "deep gnome", "half-orc", "tiefling" }
local guilds = { "mage", "fighter", "necromancer", "none", "psionicist" }

local function players(changes, without)
  local list = {}
  for i = 1, 100 do
    if i ~= without then
      list[#list + 1] = { name = string.char(97 + i % 26, 97 + i % 7, 97 + math.floor(i / 26)) .. "ander",
        level = 301 - i, race = races[i % 6 + 1], guild = guilds[i % 5 + 1], gender = i % 2 == 0 and "female" or "male",
        coder = i % 33 == 0 and 100 or 0, afk = (i % 7 == 0 or i == changes) and 1 or 0,
        opt_in_pk = i % 9 == 0 and 1 or 0 }
    end
  end
  return list
end

local panel, took = StickMUD.panels.defs.players, {}
local function measure(what, list)
  gmcp.Game.Players.List = list
  local clock = createStopWatch(true)
  raiseEvent("gmcp.Game.Players.List", "gmcp.Game.Players.List")
  panel:draw()
  took[#took + 1] = string.format("%s: %.1f ms", what, getStopWatchTime(clock) * 1000)
  deleteStopWatch(clock)
end
measure("first", players())
measure("the same", players())
measure("one idle", players(40))
measure("one left", players(40, 1))
measure("back", players(40))
return took
