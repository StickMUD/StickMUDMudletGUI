StickMUD.map = StickMUD.map or {}

local map = StickMUD.map
local panels, parts, realms, state = StickMUD.panels, StickMUD.parts, StickMUD.realms, StickMUD.state
local theme, timers = StickMUD.theme, StickMUD.timers

local lineHeight, edge = 34, 12

-- The game's short word, its long one, what the compass shows, and whether it shows also when there is no way.
local ways = {
  { "n", "north", "N", true }, { "ne", "northeast", "NE" }, { "e", "east", "E", true }, { "se", "southeast", "SE" },
  { "s", "south", "S", true }, { "sw", "southwest", "SW" }, { "w", "west", "W", true }, { "nw", "northwest", "NW" },
  { "u", "up", "Up", true }, { "d", "down", "Down", true }, { "in", "in", "In" }, { "out", "out", "Out" },
}
local longWords = {}
for _, way in ipairs(ways) do
  longWords[way[1]] = way[2]
end

local panel = { id = "map", title = "Map", icon = "map", topics = { "room" } }

-- ---- The colors of the map ------------------------------------------------------------------------------------

local function coloredAs(ground, lines)
  local r, g, b, a = getMapBackgroundColor()
  local r2, g2, b2 = getMapRoomExitsColor()
  return a == 255 and string.format("#%02x%02x%02x", r, g, b) == ground
    and string.format("#%02x%02x%02x", r2, g2, b2) == lines
end

-- Mudlet saves these with the profile. Only the two that Mudlet itself gives a map, or ours of the other theme, are
-- replaced, never any that the player chose. So there is nothing to remember: ours always give way to Mudlet's.
local function paint(ground, lines)
  if coloredAs(ground, lines) then
    return
  end
  local free = coloredAs(theme.mudletMap.ground, theme.mudletMap.lines)
  for _, mode in ipairs({ "day", "night" }) do
    free = free or coloredAs(theme.color("sunk", mode), theme.color("dim", mode))
  end
  if free then
    setMapBackgroundColor(theme.numbers(ground))
    setMapRoomExitsColor(theme.numbers(lines))
  end
end

-- ---- The map --------------------------------------------------------------------------------------------------

local function onMap(room)
  return room.num ~= nil and roomExists(room.num)
end

-- A mapper's own call is lost while there is no map, and for a room that comes with a map that is loaded later.
local function center()
  if map.widget and onMap(state.room) then
    centerview(state.room.num)
  end
end

-- The button on Mudlet's toolbar opens a window that no script can see or close, and Mudlet has one live map. So a map
-- that is neither in the main window nor in the usual window for it is taken only when the player says so.
local function inToolbarWindow()
  if map.wanted or not getMapSelection() or getMapWidgetGeometry() or raiseWindow("mapper") then
    return false
  end
  local _, why = closeMapWidget()
  return why ~= "map widget already closed"
end

-- Mudlet refuses the map while its usual window for it is open, and Geyser does not tell.
local function take(self)
  map.lost = not map.widget and inToolbarWindow()
  if map.widget or map.lost then
    return
  end
  local x, y = self.box:get_x(), self.box:get_y()
  if createMapper(x, y, self.w, math.max(self.h - lineHeight, 1)) then
    map.widget = Geyser.Mapper:new({ name = "sm_map", x = 0, y = 0, width = "100%", height = "100%-" .. lineHeight },
      self.box)
    parts.styleProfile()
    parts.raisePopup()
    center()
  end
end

local function drawApart(self)
  local apart = map.widget == nil
  if apart and not self.apart then
    self.apart = parts.label(self.box, "apart", { 0, 0, 10, 10 }, "dim")
    self.bring = parts.button(self.box, { 0, 0, 10, 30 }, { id = "bring", text = "Bring it here", main = true,
      surface = "sunk", onClick = function()
        closeMapWidget()
        map.wanted = true
        self:draw()
      end })
  end
  if self.apart then
    parts.shown(self.apart, apart)
    parts.shown(self.bring, apart)
    local text = "The map is open in its own window." .. (map.lost and " Close that window, then bring it here." or "")
    local words, lines = parts.wrap(text, self.w - 2 * edge, 14)
    local high = lines * 21
    local top = math.max(math.floor((self.h - lineHeight - high - 42) / 2), 0)
    parts.place(self.apart, edge, top, self.w - 2 * edge, high)
    parts.write(self.apart, words, 14, "center")
    parts.place(self.bring, math.floor(self.w / 2) - 65, top + high + 12, 130, 30)
  end
end

-- ---- The line under it ----------------------------------------------------------------------------------------

local function walk(way)
  return function(which)
    if which == nil or which == "LeftButton" then
      StickMUD.typing.press(way, true)
    end
  end
end

-- What the compass has to show, in its order: { way =, text =, there = }.
local function compass()
  local there, shown, others = {}, {}, {}
  for _, exit in ipairs(state.room.exits) do
    local way = longWords[exit.dir] or exit.dir
    there[way] = true
    others[#others + 1] = way
  end
  for _, way in ipairs(ways) do
    if there[way[2]] or way[4] then
      shown[#shown + 1] = { way = way[2], text = way[3], there = there[way[2]] == true }
    end
    there[way[2]] = nil
  end
  for _, way in ipairs(others) do
    if there[way] then
      shown[#shown + 1] = { way = way, text = way:gsub("^[a-z]", string.upper), there = true }
    end
  end
  return shown
end

local function measure(exits, size)
  local all = 0
  for _, exit in ipairs(exits) do
    exit.text = parts.shorten(exit.text, 80, size, "way")
    exit.wide = parts.width(parts.escape(exit.text), size, "way") + 8
    all = all + exit.wide
  end
  return all
end

-- Draws the exits against the right edge, in at most this much room. Returns where they begin.
local function drawExits(self, room, size)
  local y = self.h - lineHeight
  local exits = compass()
  local all = measure(exits, size)
  if all > room then
    for i = #exits, 1, -1 do
      if not exits[i].there then
        all = all - table.remove(exits, i).wide
      end
    end
  end
  local rest = {}
  if all > room then
    local moreWide = parts.width("+" .. #exits, size, "way") + 8
    while #exits > 0 and all + moreWide > room do
      local last = table.remove(exits)
      table.insert(rest, 1, last)
      all = all - last.wide
    end
    all = all + moreWide
  end

  local start = self.w - edge + 4 - all
  local x, used = start, {}
  for _, exit in ipairs(exits) do
    local label = self.exits[exit.way]
    if not label then
      label = parts.label(self.box, "exit_" .. exit.way, { 0, 0, 10, lineHeight }, "way_off")
      self.exits[exit.way] = label
    end
    used[exit.way] = true
    parts.shown(label, true)
    parts.place(label, x, y + 5, exit.wide, lineHeight - 10)
    parts.style(label, exit.there and "way" or "way_off")
    parts.write(label, parts.escape(exit.text), size, "center")
    parts.tip(label, exit.there and "Go " .. exit.way or nil, exit.there and "Go " .. exit.way or "No way " .. exit.way)
    parts.click(label, exit.there and walk(exit.way) or nil)
    x = x + exit.wide
  end
  for way, label in pairs(self.exits) do
    if not used[way] then
      parts.shown(label, false)
    end
  end

  parts.shown(self.more, #rest > 0)
  if #rest > 0 then
    parts.place(self.more, x, y + 5, self.w - edge + 4 - x, lineHeight - 10)
    parts.write(self.more, "+" .. #rest, size, "center")
  end
  local items, ways = {}, ""
  for i, exit in ipairs(rest) do
    items[i] = { text = "Go " .. exit.way, onClick = walk(exit.way) }
    ways = ways .. exit.way .. "\n"
  end
  if ways ~= self.restWays then
    parts.endPopup(self.menu)
  end
  self.rest, self.restWays = items, ways
  return start
end

local function drawPlace(self)
  local room, y = state.room, self.h - lineHeight
  -- The line keeps its height, so the letters stop growing before the panel's do.
  local size = math.min(self.textSize, 16)
  if not room.name then
    for _, label in pairs(self.exits) do
      parts.shown(label, false)
    end
    for _, label in ipairs({ self.sign, self.area, self.more }) do
      parts.shown(label, false)
    end
    parts.shown(self.room, true)
    parts.place(self.room, edge, y, self.w - 2 * edge, lineHeight)
    parts.write(self.room, "The room you are in shows here.", size)
    parts.tip(self.room, nil)
    return
  end

  local left = edge
  parts.shown(self.sign, room.realm ~= nil)
  if room.realm then
    self.sign.setIcon(room.realm)
    self.sign.setToken(room.realm .. "_tint")
    parts.place(self.sign, edge, y + 8, 18, 18)
    left = edge + 18 + 9
  end

  local mapped = onMap(room)
  local name = room.area and realms.town(room.area) or room.name
  local detail = not mapped and "Not on the map" or room.area and room.name or ""
  local nameWide = parts.width(parts.escape(name), size + 6, "heading") + 2
  local detailWide = parts.width(parts.escape(detail), size) + 2
  -- A name of usual length keeps its place, and so does the word that a room is not mapped.
  local least = math.min(nameWide, math.floor(self.w * 0.4)) + 8 + (mapped and 0 or detailWide + 8)
  local right = drawExits(self, self.w - edge - left - least, size - 1) - 8

  local free = right - left - (mapped and 0 or detailWide + 8)
  name = parts.shorten(name, free, size + 6, "heading")
  nameWide = math.min(nameWide, free)
  parts.shown(self.area, true)
  -- The heading font stands lower in its line than the text's.
  parts.place(self.area, left, y - 2, nameWide, lineHeight)
  parts.write(self.area, parts.escape(name), size + 6)
  local x = left + nameWide + 8
  local fits = right - x >= math.min(detailWide, 50) and detail ~= ""
  parts.shown(self.room, fits)
  if fits then
    parts.place(self.room, x, y, right - x, lineHeight)
    parts.write(self.room, parts.escape(parts.shorten(detail, right - x, size)), size)
    parts.tip(self.room, room.name .. (mapped and "" or ". Your map does not have this room."))
  end
  local where = room.area and room.area .. (fits and "" or ", " .. room.name) or room.name
  parts.tip(self.area, where .. ". Click for a list of the area's rooms.")
end

-- ---- The panel ------------------------------------------------------------------------------------------------

-- Nothing tells of a map window that was closed, or of a room that a new map has.
local function check()
  if not panels.isVisible("map") then
    timers.stop("map")
  elseif not map.widget or state.room.name and onMap(state.room) then
    panel:draw()
    center()
  end
end

function panel:build(box)
  parts.label(box, "ground", { 0, 0, "100%", "100%-" .. lineHeight }, "sunk")
  parts.label(box, "line", { 0, "100%-" .. lineHeight, "100%", lineHeight }, "raised")
  self.exits, self.apart, self.bring = {}, nil, nil
  self.sign = parts.icon("spirit", box, { edge, 0, 18, 18 }, "dim", "sign")
  self.area = parts.label(box, "area", { 0, 0, 10, lineHeight }, "heading_link")
  parts.click(self.area, function(which)
    if which == "LeftButton" then
      StickMUD.typing.press("area", true)
    end
  end)
  self.room = parts.label(box, "room", { 0, 0, 10, lineHeight }, "dim")
  self.more = parts.label(box, "more", { 0, 0, 10, 10 }, "way")
  parts.tip(self.more, "More ways out")
  parts.click(self.more, function(which)
    if which == "LeftButton" then
      local more = self.more
      self.menu = panels.menu("map",
        { x = more:get_x(), y = more:get_y(), w = more:get_width(), h = more:get_height() }, self.rest)
    end
  end)
end

function panel:draw()
  take(self)
  if map.widget then
    paint(theme.color("sunk"), theme.color("dim"))
  end
  drawApart(self)
  drawPlace(self)
  if map.widget and (not state.room.name or onMap(state.room)) then
    timers.stop("map")
  else
    timers.every("map", check)
  end
end

-- Mudlet's own answer to its Map button would hide the map in our panel, or open a second one that takes it away. It
-- forgets this choice with the session. After a profile reset it still has ours, but no handler is left for it. The
-- same choice by another package cannot be told from ours then, and is taken over.
function map.start(afterReset)
  map.stop()
  -- Mudlet's map outlives an update, but our fonts do not: they go with the old package and come back with the new one.
  -- Its list of areas looks for its font again only when it is told to use another.
  setProfileStyleSheet("dlgMapper QComboBox{font-size: 1px;}")
  parts.styleProfile()
  local button = getConfig("mapperButton")
  if button == "scripted" and afterReset or button == "default" and setConfig("mapperButton", "scripted") then
    map.handler = registerAnonymousEventHandler("sysMapperButtonAction", function() panels.open("map") end)
  end
end

-- Nothing can delete Mudlet's map, and without the GUI Mudlet's Map button only shows and hides it. So it is left
-- hidden at a size that can be used: Geyser would make it 0 by 0, but what gets another parent is hidden as it is.
local function leave()
  map.widget:hide()
  map.widget = nil
  local wide, high = getMainWindowSize()
  local x, y = math.floor(wide * 0.6), math.floor(high * 0.05)
  if createMapper("main", x, y, math.floor(wide * 0.35), math.floor(high * 0.45)) then
    createScrollBox("main", "sm_map_away", 0, 0, 10, 10)
    setWindow("sm_map_away", "mapper", 0, 0, false)
    setWindow("main", "mapper", x, y, false)
    deleteScrollBox("sm_map_away")
  end
end

function map.stop()
  timers.stop("map")
  if map.handler then
    killAnonymousEventHandler(map.handler)
    map.handler = nil
    if getConfig("mapperButton") == "scripted" then
      setConfig("mapperButton", "default")
    end
  end
  map.wanted, map.lost = nil, nil
  if map.widget then
    leave()
    paint(theme.mudletMap.ground, theme.mudletMap.lines)
  end
end

panels.register(panel)
