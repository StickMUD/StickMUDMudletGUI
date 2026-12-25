-- What version 134 leaves in a running Mudlet: its widgets, globals, handlers and timers, as read by script from a
-- signed-in 134 in Mudlet 5.1.2, with the handlers and timers of its code. Labels have no kind here. The parts of a
-- gauge come with it.
local tree = [[
GUI.Bottom
  GUI.Footer VBox
    GUI.FooterBottom HBox
      GUI.BoxArea
      GUI.BoxExits
      GUI.BoxLayout
      GUI.BoxRoom
    GUI.FooterTop Container
      GUI.BoxFatigue
      GUI.BoxHealth
      GUI.BoxMana
      GUI.EnemyHealth Gauge
      GUI.FatiguePoints Gauge
      GUI.HitPoints Gauge
      GUI.SpellPoints Gauge
      GUI.Target
GUI.Middle
  GUI.AbilitiesListContainer
    GUI.AbilityGauge1 Gauge
    GUI.AbilityGauge2 Gauge
    GUI.AbilityGauge3 Gauge
  GUI.AbilitiesTitle
  GUI.IncentiveContainer
    GUI.IncentiveGauge_base Gauge
    GUI.IncentiveGauge_m1 Gauge
    GUI.IncentiveGauge_m2 Gauge
    GUI.IncentiveGauge_m3 Gauge
    GUI.IncentiveTimeLabel
  GUI.IncentiveTitle
GUI.Right
  GUI.CharacterCard
    GUI.HBoxCharacter HBox
      GUI.BoxBrave
      GUI.BoxConfused
      GUI.BoxDrunk
      GUI.BoxFrog
      GUI.BoxHallucinating
      GUI.BoxHunger
      GUI.BoxInvis
      GUI.BoxPkable
      GUI.BoxPoisoned
      GUI.BoxRest
      GUI.BoxSummonable
      GUI.BoxThirst
  GUI.ChatBox
    GUI.ChatAllConsole MiniConsole
      ChatAllConsoleDoublespaceButton
      ChatAllConsoleTimestampButton
      GUI.ChatAllConsoleMinusLabel
      GUI.ChatAllConsolePlusLabel
    GUI.ChatClanConsole MiniConsole
      ChatClanConsoleDoublespaceButton
      ChatClanConsoleTimestampButton
      GUI.ChatClanConsoleMinusLabel
      GUI.ChatClanConsolePlusLabel
    GUI.ChatGuildConsole MiniConsole
      ChatGuildConsoleDoublespaceButton
      ChatGuildConsoleTimestampButton
      GUI.ChatGuildConsoleMinusLabel
      GUI.ChatGuildConsolePlusLabel
    GUI.ChatLocalConsole MiniConsole
      ChatLocalConsoleDoublespaceButton
      ChatLocalConsoleTimestampButton
      GUI.ChatLocalConsoleMinusLabel
      GUI.ChatLocalConsolePlusLabel
    GUI.ChatTellsConsole MiniConsole
      ChatTellsConsoleDoublespaceButton
      ChatTellsConsoleTimestampButton
      GUI.ChatTellsConsoleMinusLabel
      GUI.ChatTellsConsolePlusLabel
  GUI.ChatCard
    GUI.HBoxChat HBox
      GUI.BoxChatAll
      GUI.BoxChatClan
      GUI.BoxChatClear
      GUI.BoxChatGuild
      GUI.BoxChatLocal
      GUI.BoxChatTells
  GUI.ContentBox
    GUI.InfoScrollBox ScrollBox
      GUI.GameInfoLabel
    GUI.InventoryConsole MiniConsole
      GUI.InventoryConsoleMinusLabel
      GUI.InventoryConsolePlusLabel
    GUI.MapperConsole Mapper
    GUI.RoomConsole MiniConsole
      GUI.RoomConsoleMinusLabel
      GUI.RoomConsolePlusLabel
    GUI.VideoScrollBox ScrollBox
      GUI.GameVideoLabel
    GUI.WieldedWeaponsConsole MiniConsole
      GUI.WieldedWeaponsConsoleMinusLabel
      GUI.WieldedWeaponsConsolePlusLabel
    GUI.WornArmourConsole MiniConsole
      GUI.WornArmourConsoleMinusLabel
      GUI.WornArmourConsolePlusLabel
  GUI.ContentCard
    GUI.HBoxContent HBox
      GUI.BoxInfo
      GUI.BoxInventory
      GUI.BoxMap
      GUI.BoxRoomInv
      GUI.BoxVideo
      GUI.BoxWieldedWeapons
      GUI.BoxWornArmour
  GUI.HBoxMoney HBox
    GUI.BoxBank
    GUI.BoxGold
  GUI.MenuBox
    GUI.AbilitiesConsole MiniConsole
      GUI.AbilitiesConsoleMinusLabel
      GUI.AbilitiesConsolePlusLabel
    GUI.EventsScrollBox ScrollBox
      GUI.CharEventsListLabel
      GUI.EventsBackgroundLabel
        GUI.EventsMinusLabel
        GUI.EventsPlusLabel
        GUI.EventsTitleLabel
    GUI.GroupScrollBox ScrollBox
      GUI.GroupFontAdjustmentBackgroundLabel
        GUI.GroupFontAdjustmentHBox
          GUI.GroupLeftFillerLabel
          GUI.GroupMinusLabel
          GUI.GroupPlusLabel
      GUI.GroupListLabel
    GUI.HelpContainer Container
      GUI.HelpCategory_communication
      GUI.HelpCategory_guilds
      GUI.HelpTopicsScrollBox ScrollBox
        GUI.HelpTopicsVBox VBox
          GUI.HelpTopicRow_1 HBox
            GUI.HelpTopicLabel_1_1
            GUI.HelpTopicLabel_1_2
            GUI.HelpTopicLabel_1_3
    GUI.PlayersScrollBox ScrollBox
      GUI.PlayersListContainer
        GUI.GamePlayersRow_1
        GUI.GamePlayersRow_2
        GUI.GamePlayersRow_3
        GUI.GamePlayersRow_4
        GUI.GamePlayersRow_5
    GUI.SessionScrollBox ScrollBox
      GUI.CharSessionTrainingLabel
      GUI.SessionTrainingBackgroundLabel
        GUI.SessionTrainingHBox
          GUI.SessionMinusLabel
          GUI.SessionPlusLabel
          GUI.SessionTrainingLeftFillerLabel
          GUI.SessionTrainingRightFillerLabel
    GUI.TrainingScrollBox ScrollBox
      GUI.CharTrainingListLabel
      GUI.TrainingBackgroundLabel
        GUI.TrainingHBox
          GUI.ActiveSelect
          GUI.AllSelect
          GUI.MinusLabel
          GUI.PlusLabel
          GUI.TrainingLeftFillerLabel
  GUI.MenuCard
    GUI.HBoxMenu HBox
      GUI.BoxAbilities
      GUI.BoxEvents
      GUI.BoxGroup
      GUI.BoxHelp
      GUI.BoxPlayers
      GUI.BoxSession
      GUI.BoxTraining
  GUI.PlayerDetailPopup
    GUI.PlayerDetailPopupRow1
    GUI.PlayerDetailPopupRow2
    GUI.PlayerDetailPopupRow3
    GUI.PlayerDetailPopupRow4
GUI.Top
  GUI.HeaderCard
    GUI.HBoxCharacter HBox
      GUI.BoxAmulet
      GUI.BoxArmour
      GUI.BoxBelt
      GUI.BoxBoots
      GUI.BoxBracers
      GUI.BoxCloak
      GUI.BoxGloves
      GUI.BoxHelmet
      GUI.BoxLeggings
      GUI.BoxMask
      GUI.BoxNecklace
      GUI.BoxRing
      GUI.BoxRing2
      GUI.BoxShield
      GUI.BoxShoulders
      GUI.BoxStickMUD]]

-- On a phone the four gauges have names of their own.
local phoneTree = [[
GUI.MobileBar HBox
  GUI.MobileHitPoints Gauge
  GUI.MobileSpellPoints Gauge
  GUI.MobileFatiguePoints Gauge
  GUI.MobileEnemyHealth Gauge
]]

-- Consoles that became lists, and the first version without each.
local olderNames = {
  ["GUI.GroupScrollBox"] = { "GUI.GroupConsole", 78 }, ["GUI.InfoScrollBox"] = { "GUI.InfoConsole", 74 },
  ["GUI.SessionScrollBox"] = { "GUI.SessionConsole", 60 }, ["GUI.TrainingScrollBox"] = { "GUI.TrainingConsole", 60 },
}

-- The tables that hold widgets which have no key of their own in GUI.
local rows = {
  AbilityRows = "^GUI%.AbilityGauge%d", IncentiveGauges = "^GUI%.IncentiveGauge_",
  HelpTopicRows = "^GUI%.HelpTopicRow_", HelpTopicLabels = "^GUI%.HelpTopicLabel_",
  HelpCategoryLabels = "^GUI%.HelpCategory_",
  GamePlayersListRows = "^GUI%.GamePlayersRow_", PlayerDetailPopupLabels = "^GUI%.PlayerDetailPopupRow",
}

local data = [[
AbilityColorPalette AbilityColors AbilityGaugeBackCSS AbilityGaugeFrontCSS ActiveAbilities ActiveCooldowns BoxCSS
BoxCharacterCSS BoxCharacterHoverCSS BoxChatButtonCSS BoxChatButtonHoverCSS BoxContentButtonCSS
BoxContentButtonHoverCSS BoxFooterCSS BoxHeaderCSS BoxHeaderHoverCSS BoxLeftCSS BoxMenuButtonCSS
BoxMenuButtonHoverCSS BoxRightCSS BoxamuletCSS BoxarmourCSS BoxbeltCSS BoxbootsCSS BoxbracersCSS BoxbraveCSS
BoxcloakCSS BoxconfusedCSS BoxdrunkCSS BoxfrogCSS BoxglovesCSS BoxhallucinatingCSS BoxhelmetCSS BoxhungerCSS
BoxinvisCSS BoxleggingsCSS BoxmaskCSS BoxnecklaceCSS BoxpkableCSS BoxpoisonedCSS BoxrestCSS Boxring2CSS BoxringCSS
BoxshieldCSS BoxshouldersCSS BoxsummonableCSS BoxthirstCSS FooterLabelCSS FooterPillCSS GameInfoCSS
GamePlayersListRowYPos GaugeBackCSS GaugeFrontCSS IconBackgrounds IconCardCSS IncentiveColors IncentiveData
IncentiveGaugeBackCSS IncentiveGaugeFrontCSS LayoutPresets MoneyPillCSS PlayerDetailPopupWidth SelectedPlayerData
SelectedPlayerRowIndex
]]

-- m is the pretend Mudlet. Answers what the test needs to see: ran, the names of 134's functions that were called.
-- options: phone, fresh (134 was loaded just now, so the timers of its start are still to come), and version, for an
-- older one: before 119 there was no layout file, before 98 the consoles and lists lay over their panels and not in them,
-- before 66 there were no preferences, and only 113 had a panel on the left.
return function(m, options)
  options = options or {}
  local version = options.version or 134
  local ran = {}
  local function note(name)
    return function() ran[#ran + 1] = name end
  end

  GUI = { mobile = options.phone == true }
  if version >= 66 then
    content_preferences_file = getMudletHomeDir() .. "/Content_Preferences.lua"
  end
  local all, above = {}, {}
  for indent, name, kind in (options.phone and phoneTree or tree):gmatch("( *)(%S+) ?(%S*)\n") do
    local depth = #indent / 2 + 1
    local older = olderNames[name]
    name = older and version < older[2] and older[1] or name
    -- The video came after 98.
    local alone = version < 98 and depth == 3 and above[1].name == "GUI.Right" and name ~= "GUI.VideoScrollBox"
      and (kind == "MiniConsole" or kind == "ScrollBox" or kind == "Container")
    local widget = Geyser[kind == "" and "Label" or kind]:new(
      { name = name, x = 0, y = 0, width = "50%", height = "50%" }, not alone and above[depth - 1] or nil)
    above[depth], all[name] = widget, widget
    local free = true
    for key, pattern in pairs(rows) do
      if name:find(pattern) then
        GUI[key] = GUI[key] or {}
        table.insert(GUI[key], widget)
        free = false
      end
    end
    if free then
      GUI[(name:gsub("^GUI%.", ""):gsub("^Mobile(%u%l+%u)", "%1"))] = widget
    end
  end

  if version >= 119 then
    m.files[getMudletHomeDir() .. "/Layout_Settings.lua"] = "return {{[\"preset\"]=\"Normal\",}}"
  end

  local function handler(event, fn)
    return registerAnonymousEventHandler(event, fn)
  end
  DeclareGMCPSupport = note("DeclareGMCPSupport")
  gmcpProtocolHandlerId = handler("sysProtocolEnabled", function() DeclareGMCPSupport() end)
  if options.phone then
    function updateMobileLayout()
      setBorderLeft(0)
      setBorderTop(0)
      setBorderRight(0)
      setBorderBottom(45)
      GUI.MobileBar:move(0, "-45px")
    end
    updateMobileLayout()
    mobileResizeHandlerId = handler("sysWindowResizeEvent", updateMobileLayout)
    return { ran = ran, all = all }
  end

  GUI.HBoxEquipment = all["GUI.HeaderCard"].windowList["GUI.HBoxCharacter"]
  for key in data:gmatch("%S+") do
    GUI[key] = {}
  end
  GUI.PlayerDetailPopupWidth, GUI.SelectedPlayerRowIndex, GUI.FooterPillCSS = 250, 2, "border: none;"
  GUI.ScrollStyle = 1

  local left = version == 113 and 144 or 0
  if left > 0 then
    GUI.Left = Geyser.Label:new({ name = "GUI.Left", x = 0, y = 0, width = left, height = "100%" })
    all["GUI.Left"] = GUI.Left
  end
  function updateBorders()
    local width, height = getMainWindowSize()
    setBorderLeft(left)
    setBorderTop(height / 20)
    setBorderBottom(height / 10)
    setBorderRight(width * 0.46)
  end
  updateBorders()
  handler("sysWindowResizeEvent", "updateBorders")
  for event, name in pairs({ ["Char.Events.Session"] = "CharEventsSession", ["Game.Events.Active"] = "GameEventsActive",
    ["Game.Events.Upcoming"] = "GameEventsUpcoming", ["Game.Events.Start"] = "GameEventsStart",
    ["Game.Events.End"] = "GameEventsEnd" }) do
    _G[name] = note(name)
    handler("gmcp." .. event, name)
  end
  CenterMapOnCurrentRoom = note("CenterMapOnCurrentRoom")
  mapDownloadHandlerId = handler("sysMapDownloadEvent", CenterMapOnCurrentRoom)
  sysMediaStartedHandlerId = handler("sysMediaStarted", note("onVideoStarted"))
  sysMediaFinishedHandlerId = handler("sysMediaFinished", note("onVideoFinished"))
  HandleGlobalClickForPopup = note("HandleGlobalClickForPopup")
  GUI.PlayerPopupClickHandler = handler("sysWindowMousePressEvent", "HandleGlobalClickForPopup")

  UpdateAbilityTimer, UpdateCooldownTimer, CharEventsList = note("ability"), note("cooldown"), note("countdown")
  GUI.AbilityTimers = { bless = tempTimer(1, function() UpdateAbilityTimer() end, true) }
  GUI.CooldownTimers = { heal = tempTimer(1, function() UpdateCooldownTimer() end, true) }
  GUI.AbilitiesCheckTimer = tempTimer(5, note("check"), true)
  GUI.GMCPTimers = { tempTimer(2, note("request")) }
  eventsCountdownTimer = tempTimer(1, function() CharEventsList() end, true)

  local contents = {}
  for box, console in pairs({ BoxWieldedWeapons = "WieldedWeaponsConsole", BoxWornArmour = "WornArmourConsole",
    BoxInventory = "InventoryConsole", BoxRoomInv = "RoomConsole", BoxMap = "MapperConsole", BoxInfo = "InfoScrollBox",
    BoxVideo = "VideoScrollBox" }) do
    contents[box] = GUI[console] and console
  end
  function on_content_box_press(box)
    note("on_content_box_press")()
    for each, console in pairs(contents) do
      if each == box then
        GUI[console]:show()
      else
        GUI[console]:hide()
      end
    end
    nextContentBox = box
  end
  nextContentBox = "BoxMap"
  -- GameInfo goes back to the panel before after three seconds.
  tempTimer(3, function() on_content_box_press("BoxMap") end)
  for _, name in ipairs({ "InitializeVitals", "InitializeStatus", "InitializeRoomInfo",
    "InitializeInventoryConsoles" }) do
    _G[name] = note(name)
  end
  if options.fresh then
    all["GUI.MapperConsole"]:hide()
    all["GUI.MapperConsole"]:delete()
    GUI.MapperConsole = nil
    tempTimer(0.5, function()
      InitializeVitals()
      if GUI.mobile then return end
      InitializeStatus()
      InitializeRoomInfo()
      InitializeInventoryConsoles()
    end)
    tempTimer(1, function()
      if GUI.mobile then return end
      GUI.MapperConsole = GUI.MapperConsole or Geyser.Mapper:new(
        { name = "GUI.MapperConsole", x = 0, y = 0, height = "100%", width = "100%" }, GUI.ContentBox)
      on_content_box_press("BoxMap")
      CenterMapOnCurrentRoom()
    end)
  end
  return { ran = ran, all = all }
end
