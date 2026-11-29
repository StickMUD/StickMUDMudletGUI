if not GUI.mobile then return end

-- Tell Mudlet for Android this package's interface fits a phone
setPackageInfo("StickMUD", "mobile", "yes")
if setAdaptiveLayout then setAdaptiveLayout("StickMUD", true) end

-- An auto-update from a version without the phone layout leaves that
-- version's desktop panels and resize handler in this session
for _, panel in ipairs({ "Top", "Bottom", "Middle", "Right" }) do
    if GUI[panel] then GUI[panel]:hide() end
end
function updateBorders() end
updateLayoutPanels = nil

local function getMobileBarHeight()
    if getMainWindowInfo then
        return math.floor(28 * getMainWindowInfo().pixelScale + 0.5)
    end
    local _, h = getMainWindowSize()
    return math.max(24, math.floor(h / 20))
end

local mobileGauges = {
    { name = "HitPoints",     fill = "#e74c3c", back = "#4a1a15" },
    { name = "SpellPoints",   fill = "#3498db", back = "#1a3a4d" },
    { name = "FatiguePoints", fill = "#f39c12", back = "#4d3205" },
    { name = "EnemyHealth",   fill = "#9b59b6", back = "#3d2347" }
}

local height = getMobileBarHeight()
GUI.MobileBar = Geyser.HBox:new({
    name = "GUI.MobileBar",
    x = 0, y = "-" .. height .. "px",
    width = "100%", height = height .. "px"
})

for _, g in ipairs(mobileGauges) do
    GUI[g.name] = Geyser.Gauge:new({ name = "GUI.Mobile" .. g.name }, GUI.MobileBar)
    GUI[g.name].back:setStyleSheet(string.format([[
      background-color: %s;
      border: 1px solid %s;
      border-radius: 4px;
      margin: 2px;
    ]], g.back, g.back))
    GUI[g.name].front:setStyleSheet(string.format([[
      background-color: %s;
      border: none;
      border-radius: 4px;
      margin: 2px;
    ]], g.fill))
end

function updateMobileLayout()
    local barHeight = getMobileBarHeight()
    setBorderLeft(0)
    setBorderTop(0)
    setBorderRight(0)
    setBorderBottom(barHeight)
    GUI.MobileBar:move(0, "-" .. barHeight .. "px")
    GUI.MobileBar:resize("100%", barHeight .. "px")
end

updateMobileLayout()

if mobileResizeHandlerId then
    killAnonymousEventHandler(mobileResizeHandlerId)
end
mobileResizeHandlerId = registerAnonymousEventHandler("sysWindowResizeEvent", updateMobileLayout)
