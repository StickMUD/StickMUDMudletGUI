abilitiesTimers = {}

-- Initialize GUI elements to default state before GMCP data is available
tempTimer(
  0.5,
  function()
    -- Initialize vitals and status displays to default empty state
    -- unless the server has already sent the data, which its handler drew
    if InitializeVitals and not (gmcp.Char and gmcp.Char.Vitals) then InitializeVitals() end
    if GUI.mobile then return end
    if InitializeStatus and not (gmcp.Char and gmcp.Char.Status) then InitializeStatus() end
    if InitializeRoomInfo and not (gmcp.Room and gmcp.Room.Info) then InitializeRoomInfo() end
    if InitializeInventoryConsoles and not (gmcp.Char and gmcp.Char.Items) then InitializeInventoryConsoles() end
  end
)

-- A map loaded after Room.Info arrived has no player room until the next move
function CenterMapOnCurrentRoom()
    local num = gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.num
    if num and not getPlayerRoom() and roomExists(num) then
        centerview(num)
    end
end

tempTimer(
  1.0,
  function()
    if GUI.mobile then return end
    GUI.MapperConsole =
      GUI.MapperConsole or
      Geyser.Mapper:new(
        {name = "GUI.MapperConsole", x = 0, y = 0, height = "100%", width = "100%"}, GUI.ContentBox
      )
    on_content_box_press("BoxMap")
    CenterMapOnCurrentRoom()
  end
)

-- Declare supported GMCP packages to the server
local packages = {
    -- Core
    "Core 1",

    -- Character
    "Char 1",
    "Char.Vitals 1",          -- CharVitals.lua
    "Char.Status 1",          -- CharStatus.lua
    "Char.Items 1",           -- Inventory and Room item handlers
    "Char.Abilities 1",       -- AbilitiesButtons handlers
    "Char.Cooldowns 1",       -- AbilitiesButtons/CharCooldownsAdd.lua
    "Char.Help 1",            -- HelpContainer/CharHelpList.lua
    "Char.Guild.Help 1",      -- AbilitiesConsole/CharGuildHelpList.lua
    "Char.Training 1",        -- TrainingScrollBox handlers
    "Char.Session 1",         -- SessionScrollBox handlers
    "Char.Events 1",          -- EventsScrollBox/CharEventsList.lua
    "Char.Resistances 1",     -- Resistances handlers

    -- Room
    "Room 1",                 -- RoomInfo.lua, Room.Players handlers

    -- Communication
    "Comm 1",
    "Comm.Channel 1",         -- CommChannelText.lua

    -- Group
    "Group 1",                -- GroupScrollBox/Group.lua

    -- Game
    "Game 1",
    "Game.Players 1",         -- PlayersScrollBox handlers
    "Game.Events 1",          -- EventsScrollBox/GameEvents handlers
    "Game.Info 1",            -- InfoScrollBox/GameInfo.lua
}
if GUI.mobile then
    packages = { "Core 1", "Char 1", "Char.Vitals 1" }
end
-- Mudlet drops GMCP sent before the game has negotiated it, and re-sends its
-- own Core.Supports.Set on every connection, so declare again each time
function DeclareGMCPSupport()
    sendGMCP("Core.Supports.Add " .. yajl.to_string(packages))
    -- Mudlet's built-in list declares Char.Items, which the phone layout does not draw
    if GUI.mobile then
        sendGMCP("Core.Supports.Remove " .. yajl.to_string({ "Char.Items" }))
    end
end
DeclareGMCPSupport()

if gmcpProtocolHandlerId then
    killAnonymousEventHandler(gmcpProtocolHandlerId)
end
gmcpProtocolHandlerId = registerAnonymousEventHandler("sysProtocolEnabled", function(_, protocol)
    if protocol == "GMCP" then DeclareGMCPSupport() end
end)

-- Release 133 and earlier left retry timers pending, which an upgrade within
-- the session would otherwise leave requesting
if GUI.GMCPTimers then
    for _, timerId in pairs(GUI.GMCPTimers) do
        killTimer(timerId)
    end
    GUI.GMCPTimers = nil
end

if GUI.mobile then return end

if mapDownloadHandlerId then
    killAnonymousEventHandler(mapDownloadHandlerId)
end
mapDownloadHandlerId = registerAnonymousEventHandler("sysMapDownloadEvent", CenterMapOnCurrentRoom)
