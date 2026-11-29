if GUI.mobile then return end
nextContentBox = "BoxMap";

-- Content items data structure
local content_items = {
    { section = "BoxWieldedWeapons", icon = "044-swords.png", tooltip = "Weapon", console = "WieldedWeaponsConsole" },
    { section = "BoxWornArmour", icon = "045-knight-1.png", tooltip = "Armour", console = "WornArmourConsole" },
    { section = "BoxInventory", icon = "040-school-bag.png", tooltip = "Carry", console = "InventoryConsole" },
    { section = "BoxRoomInv", icon = "041-location.png", tooltip = "Room", console = "RoomConsole" },
    { section = "BoxMap", icon = "042-treasure-map.png", tooltip = "Map", console = "MapperConsole" },
    { section = "BoxInfo", icon = "043-informative.png", tooltip = "Info", console = "InfoScrollBox" },
    { section = "BoxVideo", icon = "072-footage.png", tooltip = "Video", console = "VideoScrollBox" }
}

-- Function to send GMCP for selected sections
local function sendGMCPForSection(section)
    local itemSections = { BoxWieldedWeapons = true, BoxWornArmour = true, BoxInventory = true }
    if itemSections[section] then
        sendGMCP("Char.Items.Inv")
    elseif section == "BoxRoomInv" then
        sendGMCP("Char.Items.Room")
    end
end

function on_content_box_press(section)
    for _, item in ipairs(content_items) do
        if item.section == section then
            GUI[item.console]:show()
            sendGMCPForSection(section)
            nextContentBox = section
        else
            GUI[item.console]:hide()
        end
    end
end

-- CSS for content buttons
GUI.BoxContentButtonCSS = CSSMan.new([[
  background-color: rgba(0,0,0,0);
  border: none;
]])

GUI.BoxContentButtonHoverCSS = CSSMan.new([[
  background-color: rgba(255,255,255,15);
  border: none;
]])

-- Hover effect handlers for content icons
function ContentIconEnter(label, enterMessage)
    label:setStyleSheet(GUI.BoxContentButtonHoverCSS:getCSS())
    enable_tooltip(label, enterMessage)
end

function ContentIconLeave(label, leaveMessage)
    label:setStyleSheet(GUI.BoxContentButtonCSS:getCSS())
    disable_tooltip(label, leaveMessage)
end

-- Card container for content buttons
GUI.ContentCard = Geyser.Label:new({
    name = "GUI.ContentCard",
    x = 0, y = "45%",
    width = "50%", height = "7%"
}, GUI.Right)
GUI.ContentCard:setStyleSheet([[
  background-color: #1a1c22;
  border: 1px solid #2a2c30;
  border-radius: 6px;
]])

-- Main container for content buttons
GUI.HBoxContent = Geyser.HBox:new({
    name = "GUI.HBoxContent",
    x = 0,
    y = 0,
    width = "100%",
    height = "100%"
}, GUI.ContentCard)

-- Function to create labels for content items
local function createLabel(item)
    local icon_path = getMudletHomeDir() .. "/StickMUD/" .. item.icon
    GUI[item.section] = Geyser.Label:new({
        name = "GUI." .. item.section,
        message = "<center><img src=\"" .. icon_path .. "\">"
    }, GUI.HBoxContent)
    
    GUI[item.section]:setStyleSheet(GUI.BoxContentButtonCSS:getCSS())
    GUI[item.section]:setClickCallback("on_content_box_press", item.section)
    GUI[item.section]:setOnEnter("ContentIconEnter", GUI[item.section], "<center><img src=\"" .. icon_path .. "\" width=\"24\" height=\"24\"><br>" .. item.tooltip)
    GUI[item.section]:setOnLeave("ContentIconLeave", GUI[item.section], "<center><img src=\"" .. icon_path .. "\">")
end

-- Create labels for each content item
for _, item in ipairs(content_items) do
    createLabel(item)
end

-- Main content display box
GUI.ContentBox = Geyser.Label:new({
    name = "GUI.ContentBox",
    x = 0,
    y = "52%",
    width = "50%",
    height = "37%"
}, GUI.Right)
GUI.ContentBox:setStyleSheet(GUI.BoxRightCSS:getCSS())

-- Function to initialize consoles
local function initializeConsole(item)
    local console_type = item.console:find("Console") and "MiniConsole" or item.console:find("Container") and "Container" or "ScrollBox"
    local console_settings = {
        name = "GUI." .. item.console,
        x = 0,
        y = 0,
        height = "100%",
        width = "100%"
    }

    GUI[item.console] = Geyser[console_type]:new(console_settings, GUI.ContentBox)
    setBackgroundColor("GUI." .. item.console, 0, 0, 0, 255)

    if console_type == "MiniConsole" then
        setFont("GUI." .. item.console, getFont())
        setMiniConsoleFontSize("GUI." .. item.console, content_preferences["GUI." .. item.console].fontSize)
        setFgColor("GUI." .. item.console, 192, 192, 192)
        setBgColor("GUI." .. item.console, 0, 0, 0)
        GUI[item.console]:enableAutoWrap()

        -- Create '+' and '-' labels
        createControlLabel(item.console, "Plus", "-50px", "+")
        createControlLabel(item.console, "Minus", "-25px", "-")

        -- Connect labels to font adjustment functions
        GUI[item.console .. "PlusLabel"]:setClickCallback(increaseFontSize, GUI[item.console])
        GUI[item.console .. "MinusLabel"]:setClickCallback(decreaseFontSize, GUI[item.console])
    elseif console_type == "ScrollBox" then
        -- Derive label name from console name (e.g., "InfoScrollBox" -> "GameInfoLabel")
        local scrollBoxType = item.console:gsub("ScrollBox", "")
        local labelKey = "Game" .. scrollBoxType .. "Label"
        local labelFullName = "GUI." .. labelKey
        
        GUI[labelKey] = Geyser.Label:new({
            name = labelFullName,
            x = 0, y = 0, width = "100%", height = "100%"
        }, GUI[item.console])
        setBackgroundColor(labelFullName, 0, 0, 0)
    end
    GUI[item.console]:hide()
end

-- Initialize all consoles except the Mapper
for _, item in ipairs(content_items) do
    if item.console ~= "MapperConsole" then
        initializeConsole(item)
    end
end

-- Video playback event handlers
local previousContentBox = nil

function onVideoStarted(event, fileName, filePath, mediaType, key, tag)
    if mediaType == "video" and key == "GUI.GameVideoLabel" then
        if nextContentBox ~= "BoxVideo" then
            previousContentBox = nextContentBox
            on_content_box_press("BoxVideo")
        end
    end
end

function onVideoFinished(event, fileName, filePath, mediaType, key, tag)
    if mediaType == "video" and key == "GUI.GameVideoLabel" then
        if nextContentBox == "BoxVideo" and previousContentBox then
            on_content_box_press(previousContentBox)
            previousContentBox = nil
        end
    end
end


-- Unregister previous handlers to prevent duplicates on reload
if sysMediaStartedHandlerId then
    killAnonymousEventHandler(sysMediaStartedHandlerId)
end

if sysMediaFinishedHandlerId then
    killAnonymousEventHandler(sysMediaFinishedHandlerId)
end

-- Register event handlers and store IDs
sysMediaStartedHandlerId = registerAnonymousEventHandler("sysMediaStarted", onVideoStarted)
sysMediaFinishedHandlerId = registerAnonymousEventHandler("sysMediaFinished", onVideoFinished)