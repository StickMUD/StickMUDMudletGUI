abilitiesTimers = {}

-- Initialize GUI elements to default state before GMCP data is available
tempTimer(
  0.5,
  function()
    -- Initialize vitals and status displays to default empty state
    if InitializeVitals then InitializeVitals() end
    if GUI.mobile then return end
    if InitializeStatus then InitializeStatus() end
    if InitializeRoomInfo then InitializeRoomInfo() end
    if InitializeInventoryConsoles then InitializeInventoryConsoles() end

    -- On a first connection this package installs after the login GMCP has
    -- arrived; draw what the server will not send again on request
    if gmcp.Room and gmcp.Room.Info then RoomInfo() end
    if gmcp.Room and gmcp.Room.Players then RoomPlayers() end
    if gmcp.Group then Group() end
    if gmcp.Game and gmcp.Game.Events and gmcp.Game.Events.Active then GameEventsActive() end
    if gmcp.Game and gmcp.Game.Events and gmcp.Game.Events.Upcoming then GameEventsUpcoming() end
    if gmcp.Char and gmcp.Char.Events and gmcp.Char.Events.Session then CharEventsSession() end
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

-- Request GMCP data from server (will update GUI when responses arrive)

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

-- Retry state for GMCP data refresh (preserved across reloads)
GUI.GMCPRetryState = GUI.GMCPRetryState or {
    Vitals = { count = 0, interval = 10 },
    Status = { count = 0, interval = 10 },
    Players = { count = 0, interval = 10 },
    Cooldowns = { count = 0, interval = 10 }
}
GUI.GMCPMaxRetries = 5  -- Stop after this many attempts
GUI.GMCPBaseInterval = 10  -- Base interval in seconds
GUI.GMCPTimers = GUI.GMCPTimers or {}

-- Function to reset retry state for a specific GMCP type
function ResetGMCPRetryState(gmcpType)
    if GUI.GMCPRetryState[gmcpType] then
        GUI.GMCPRetryState[gmcpType].count = 0
        GUI.GMCPRetryState[gmcpType].interval = GUI.GMCPBaseInterval
    end
end

-- Connection guard helper
function IsGMCPConnected()
    return (GUI and GUI.isConnected) or 
           (gmcp and gmcp.Char) or 
           (getNetworkLatency and getNetworkLatency() > 0)
end

-- Function to check and refresh Char.Vitals
-- Returns true if data exists or max retries reached (should stop checking)
function CheckVitalsAndRefresh()
    -- Check if Vitals data exists
    if gmcp and gmcp.Char and gmcp.Char.Vitals and gmcp.Char.Vitals.hp then
        ResetGMCPRetryState("Vitals")
        return true  -- Data received, stop checking
    end
    
    if not IsGMCPConnected() then return false end  -- Keep trying
    
    local state = GUI.GMCPRetryState.Vitals
    if state.count >= GUI.GMCPMaxRetries then return true end  -- Max retries, stop
    
    state.count = state.count + 1
    sendGMCP("Char.Vitals")
    state.interval = math.min(state.interval * 2, 300)
    return false  -- Keep trying
end

-- Function to check and refresh Char.Status
-- Returns true if data exists or max retries reached (should stop checking)
function CheckStatusAndRefresh()
    -- Check if Status data exists
    if gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.gold then
        ResetGMCPRetryState("Status")
        return true  -- Data received, stop checking
    end
    
    if not IsGMCPConnected() then return false end  -- Keep trying
    
    local state = GUI.GMCPRetryState.Status
    if state.count >= GUI.GMCPMaxRetries then return true end  -- Max retries, stop
    
    state.count = state.count + 1
    sendGMCP("Char.Status")
    state.interval = math.min(state.interval * 2, 300)
    return false  -- Keep trying
end

-- Function to check and refresh Game.Players.List
-- Returns true if data exists or max retries reached (should stop checking)
function CheckPlayersAndRefresh()
    -- Check if Players data exists (List is a table)
    if gmcp and gmcp.Game and gmcp.Game.Players and gmcp.Game.Players.List and next(gmcp.Game.Players.List) ~= nil then
        ResetGMCPRetryState("Players")
        return true  -- Data received, stop checking
    end
    
    if not IsGMCPConnected() then return false end  -- Keep trying
    
    local state = GUI.GMCPRetryState.Players
    if state.count >= GUI.GMCPMaxRetries then return true end  -- Max retries, stop
    
    state.count = state.count + 1
    sendGMCP("Game.Players.List")
    state.interval = math.min(state.interval * 2, 300)
    return false  -- Keep trying
end

-- Function to check and refresh Char.Cooldowns.List
-- Returns true if cooldowns are tracked or max retries reached (should stop checking)
-- Note: an empty cooldown list is a valid steady state (player may have no active
-- cooldowns), so we rely on the capped retry count to stop polling rather than
-- treating "empty" as a permanent failure.
function CheckCooldownsAndRefresh()
    -- Check if any cooldowns are being tracked
    if GUI and GUI.ActiveCooldowns and next(GUI.ActiveCooldowns) ~= nil then
        ResetGMCPRetryState("Cooldowns")
        return true  -- Data received, stop checking
    end
    
    if not IsGMCPConnected() then return false end  -- Keep trying
    
    local state = GUI.GMCPRetryState.Cooldowns
    if state.count >= GUI.GMCPMaxRetries then return true end  -- Max retries, stop
    
    state.count = state.count + 1
    sendGMCP("Char.Cooldowns.List")
    state.interval = math.min(state.interval * 2, 300)
    return false  -- Keep trying
end

-- Kill existing timers
for name, timerId in pairs(GUI.GMCPTimers) do
    if timerId then killTimer(timerId) end
end
GUI.GMCPTimers = {}

-- Schedule functions for each GMCP type
-- Stops rescheduling when checkFunc returns true (data received or max retries)
function ScheduleGMCPCheck(gmcpType, checkFunc)
    local timerName = "GMCP" .. gmcpType
    if GUI.GMCPTimers[timerName] then
        killTimer(GUI.GMCPTimers[timerName])
    end
    GUI.GMCPTimers[timerName] = tempTimer(GUI.GMCPRetryState[gmcpType].interval, function()
        local shouldStop = checkFunc()
        if shouldStop then
            -- Data received or max retries reached, stop the timer
            if GUI.GMCPTimers[timerName] then
                killTimer(GUI.GMCPTimers[timerName])
                GUI.GMCPTimers[timerName] = nil
            end
        else
            -- Keep checking
            ScheduleGMCPCheck(gmcpType, checkFunc)
        end
    end)
end

-- Initial requests (immediate)
sendGMCP("Char.Vitals")
ScheduleGMCPCheck("Vitals", CheckVitalsAndRefresh)
if GUI.mobile then return end
sendGMCP("Char.Status")
sendGMCP("Game.Players.List")

-- Repopulate in-progress ability cooldowns after a reconnect/reload
sendGMCP("Char.Cooldowns.List")

-- On a first connection the login data arrived before this package existed
sendGMCP("Char.Abilities.List")
sendGMCP("Char.Items.Inv")
sendGMCP("Char.Items.Room")

if mapDownloadHandlerId then
    killAnonymousEventHandler(mapDownloadHandlerId)
end
mapDownloadHandlerId = registerAnonymousEventHandler("sysMapDownloadEvent", CenterMapOnCurrentRoom)

-- Start periodic checks with backoff
ScheduleGMCPCheck("Status", CheckStatusAndRefresh)
ScheduleGMCPCheck("Players", CheckPlayersAndRefresh)
ScheduleGMCPCheck("Cooldowns", CheckCooldownsAndRefresh)