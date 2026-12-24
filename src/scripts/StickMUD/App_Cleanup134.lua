StickMUD.cleanup134 = StickMUD.cleanup134 or {}

local cleanup134 = StickMUD.cleanup134

-- What had nothing of ours around it. Up to 97 the consoles and lists stood on their own.
local roots = {}
for name in ([[
  Top Bottom Middle Right MobileBar
  AbilitiesConsole ChatAllConsole ChatClanConsole ChatGuildConsole ChatLocalConsole ChatTellsConsole EventsScrollBox
  GroupScrollBox HelpContainer InfoScrollBox InventoryConsole PlayersScrollBox RoomConsole SessionScrollBox
  TrainingScrollBox WieldedWeaponsConsole WornArmourConsole
]]):gmatch("%S+") do
  roots["GUI." .. name] = true
end

-- Only versions before 119 had these, and they had no layout file. In a later one they are the player's own.
local before119 = { "GUI.Left", "GUI.GroupConsole", "GUI.InfoConsole", "GUI.SessionConsole", "GUI.TrainingConsole" }

-- What 134 keeps in GUI beside its widgets. A player's own scripts may use GUI too, so only these names go.
local data = [[
  AbilitiesCheckTimer AbilityColorPalette AbilityColors AbilityGaugeBackCSS AbilityGaugeFrontCSS AbilityRows
  AbilityTimers ActiveAbilities ActiveCooldowns BoxCSS BoxCharacterCSS BoxCharacterHoverCSS BoxChatButtonCSS
  BoxChatButtonHoverCSS BoxContentButtonCSS BoxContentButtonHoverCSS BoxFooterCSS BoxHeaderCSS BoxHeaderHoverCSS
  BoxLeftCSS BoxMenuButtonCSS BoxMenuButtonHoverCSS BoxRightCSS BoxamuletCSS BoxarmourCSS BoxbeltCSS BoxbootsCSS
  BoxbracersCSS BoxbraveCSS BoxcloakCSS BoxconfusedCSS BoxdrunkCSS BoxfrogCSS BoxglovesCSS BoxhallucinatingCSS
  BoxhelmetCSS BoxhungerCSS BoxinvisCSS BoxleggingsCSS BoxmaskCSS BoxnecklaceCSS BoxpkableCSS BoxpoisonedCSS
  BoxrestCSS Boxring2CSS BoxringCSS BoxshieldCSS BoxshouldersCSS BoxsummonableCSS BoxthirstCSS CooldownTimers
  FooterLabelCSS FooterPillCSS GMCPTimers GameInfoCSS GamePlayersListRowYPos GamePlayersListRows GaugeBackCSS
  GaugeFrontCSS HelpCategoryLabels HelpTopicLabels HelpTopicRows IconBackgrounds IconCardCSS IncentiveColors
  IncentiveData IncentiveGaugeBackCSS IncentiveGaugeFrontCSS IncentiveGauges LayoutPresets MoneyPillCSS
  PlayerDetailPopupLabels PlayerDetailPopupWidth PlayerPopupClickHandler ScrollStyle SelectedPlayerData
  SelectedPlayerRowIndex
]]

local handlerIds = {
  "gmcpProtocolHandlerId", "mapDownloadHandlerId", "mobileResizeHandlerId", "sysMediaStartedHandlerId",
  "sysMediaFinishedHandlerId",
}

-- The first six answer events, and 134 kept no id for them. The rest are called by timers that it kept no id for.
local functions = {
  "updateBorders", "GameEventsActive", "GameEventsUpcoming", "GameEventsStart", "GameEventsEnd", "CharEventsSession",
  "InitializeVitals", "InitializeStatus", "InitializeRoomInfo", "InitializeInventoryConsoles", "on_content_box_press",
}

local function isWidget(value)
  return type(value) == "table" and type(value.name) == "string" and type(value.delete) == "function"
end

-- By where it is, not by its name. In a session that began with a version before 134 some hang on panels that Geyser
-- itself no longer knows.
local function is134(widget)
  while isWidget(widget.container) and widget.container ~= Geyser do
    widget = widget.container
  end
  return roots[widget.name] == true
end

local function there(widget)
  return widget.container ~= nil and widget.container.windowList[widget.name] == widget
end

-- The panels first: what is in them goes with them.
local function widgets()
  local list = {}
  for name in pairs(roots) do
    list[#list + 1] = Geyser.windowList[name]
  end
  local function collect(value, depth)
    if isWidget(value) then
      if is134(value) then
        list[#list + 1] = value
      end
    elseif type(value) == "table" and depth < 3 then
      for _, item in pairs(value) do
        collect(item, depth + 1)
      end
    end
  end
  collect(GUI, 0)
  return list
end

local function kill(timer)
  if type(timer) == "table" then
    for _, id in pairs(timer) do
      kill(id)
    end
  elseif timer then
    killTimer(timer)
  end
end

local function silence()
  for _, name in ipairs(handlerIds) do
    if _G[name] then
      killAnonymousEventHandler(_G[name])
      _G[name] = nil
    end
  end
  if GUI.PlayerPopupClickHandler then
    killAnonymousEventHandler(GUI.PlayerPopupClickHandler)
  end
  for _, name in ipairs(functions) do
    if type(_G[name]) == "function" then
      _G[name] = function() end
    end
  end
  for _, name in ipairs({ "AbilityTimers", "CooldownTimers", "AbilitiesCheckTimer", "GMCPTimers" }) do
    kill(GUI[name])
  end
  kill(eventsCountdownTimer)
  eventsCountdownTimer = nil
  -- A second after its start 134 makes its map, unless it is on a phone.
  GUI.mobile = true
  tempTimer(1, function()
    if GUI then
      GUI.mobile = nil
    end
  end)
end

-- A player's own GUI may have a Right too, as in Mudlet's guide, or the ScrollStyle from its forum. The first global is
-- only ours but came with 66, so for a version before that both of the others must be there.
local function ran()
  return type(GUI) == "table" and (type(content_preferences_file) == "string"
    or GUI.ScrollStyle ~= nil and type(on_content_box_press) == "function")
end

-- Takes a version up to 134 off the screen when it ran in this session, and answers how many widgets would not go.
function cleanup134.run()
  if not ran() then
    return 0
  end
  content_preferences_file = nil
  local old = not io.exists(getMudletHomeDir() .. "/Layout_Settings.lua")
  for _, name in ipairs(before119) do
    roots[name] = old or nil
  end

  silence()
  -- Every version set all four borders at its start, so none of them is the player's.
  setBorderSizes(0)
  if nextContentBox == "BoxVideo" then
    StickMUD.watch.silence()
    nextContentBox = nil
  end
  -- Nothing can delete Mudlet's map, so it has to be hidden before its panel is deleted.
  if isWidget(GUI.MapperConsole) then
    GUI.MapperConsole:hide()
  end
  -- 134 also set a style for all of Mudlet's scroll bars. It stays until a restart: to take it back would take the
  -- player's own along.
  local left = 0
  for _, widget in ipairs(widgets()) do
    if there(widget) then
      local done, problem = pcall(widget.delete, widget)
      if not done then
        debugc(string.format("StickMUD: %s: %s", widget.name, tostring(problem)))
        left = left + 1
        pcall(widget.hide, widget)
      end
    end
  end
  for key, value in pairs(GUI) do
    if isWidget(value) and is134(value) then
      GUI[key] = nil
    end
  end
  for key in data:gmatch("%S+") do
    GUI[key] = nil
  end
  if left > 0 then
    echo("main", "\nThe old StickMUD GUI left something on the screen. Restart Mudlet once to clear it.\n")
  end
  return left
end
