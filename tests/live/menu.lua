-- The menu of the slot, or of the drawer where the window has room for no slot.
if StickMUD.drawer.id ~= "room" then
  StickMUD.panels.open("room")
end
local frame = Geyser.windowList[StickMUD.drawer.id and "sm_drawer" or "sm_sideTop"]
frame.windowList[frame.name .. "_menu"].pressed("LeftButton")
return frame.name
