if GUI.mobile then
    function RoomRemovePlayer() end
    return
end
function RoomRemovePlayer()
  playerKey = gmcp.Room.RemovePlayer
  roomPlayersTable["" .. playerKey] = nil
  UpdateRoomConsole()
end