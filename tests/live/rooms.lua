-- A small map of a town, 101 to 120, for the pictures. The player starts in 111. Room 120 is up from 111.
if getRoomArea(101) and getRoomArea(101) > 0 then
  return "there already"
end
local area = addAreaName("City of Eidolon")
for i = 0, 18 do
  local id, column, row = 101 + i, i % 5, math.floor(i / 5)
  addRoom(id)
  setRoomArea(id, area)
  setRoomCoordinates(id, column * 2 - 4, row * 2 - 4, 0)
  setRoomName(id, "Myth Street " .. id)
  setRoomEnv(id, 257 + (column * 3 + row * 5) % 6)
end
addRoom(120)
setRoomArea(120, area)
setRoomCoordinates(120, -4, -4, 1)
local opposite = { east = "west", north = "south", up = "down" }
local function join(from, dir, to)
  if roomExists(from) and roomExists(to) and (to ~= 120 or dir == "up") then
    setExit(from, to, dir)
    setExit(to, from, opposite[dir])
  end
end
for i = 0, 18 do
  if i % 5 < 4 and i ~= 7 then
    join(101 + i, "east", 102 + i)
  end
  if i % 3 ~= 1 then
    join(101 + i, "north", 106 + i)
  end
end
join(111, "up", 120)
setRoomChar(108, "$")
setRoomChar(113, "I")
updateMap()
centerview(111)
return #getAreaRooms(area) + 1
