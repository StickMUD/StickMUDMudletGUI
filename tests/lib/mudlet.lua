-- Stand-ins for the Mudlet functions the GUI uses, with the behavior of Mudlet 5.1.2.
--
-- To add one: write `function api.name(...)` below. Give it the arguments, results and quirks of the real
-- function (src/TLuaInterpreter*.cpp and src/mudlet-lua/lua at tag Mudlet-5.1.2). It becomes a global, and
-- calls to it are counted in m.calls.name. List it in `changesWidget` if it changes something on screen.
-- A function that is missing here is nil, so calling it raises Lua's own error, which names it.
local json = require("json")

local stdTime, stdDate, stdOpen, stdRename, stdRemove = os.time, os.date, io.open, os.rename, os.remove

local colorTable = {
  black = { 0, 0, 0 }, white = { 255, 255, 255 }, red = { 255, 0, 0 }, green = { 0, 255, 0 },
  blue = { 0, 0, 255 }, yellow = { 255, 255, 0 }, cyan = { 0, 255, 255 }, magenta = { 255, 0, 255 },
  gray = { 190, 190, 190 }, grey = { 190, 190, 190 }, orange = { 255, 165, 0 },
}

local cursors = {
  Reset = -1, Arrow = 0, UpArrow = 1, Cross = 2, Wait = 3, IBeam = 4, ResizeVertical = 5, ResizeHorizontal = 6,
  ResizeTopRight = 7, ResizeTopLeft = 8, ResizeAll = 9, Blank = 10, VerticalSplit = 11, HorizontalSplit = 12,
  PointingHand = 13, Forbidden = 14, WhatsThis = 15, Busy = 16, OpenHand = 17, ClosedHand = 18, DragCopy = 19,
  DragMove = 20, DragLink = 21,
}

local changesWidget = {
  "clearCmdLine", "clearWindow", "cecho", "cechoLink", "createCommandLine", "createLabel", "createMapper",
  "createMiniConsole", "createScrollBox", "decho", "dechoLink", "deleteCommandLine", "deleteLabel",
  "deleteMiniConsole", "deleteScrollBox", "echo", "echoLink", "hideWindow", "lowerWindow", "moveWindow",
  "pauseMovie", "startMovie",
  "printCmdLine", "appendCmdLine", "raiseWindow", "resetBackgroundImage", "resetSvgTint", "resizeWindow",
  "setBackgroundColor", "setBackgroundImage", "setBgColor", "setBold", "setCmdLineStyleSheet", "setFgColor", "setFont",
  "setFontSize", "setLabelAccessibleName", "setLabelStyleSheet", "setLabelToolTip", "setMiniConsoleFontSize", "setMovie",
  "setSvgTint", "setWindow", "setWindowWrap", "setWindowWrapHangingIndent", "showWindow", "scrollTo", "openUserWindow", "setUserWindowTitle",
}

-- `world` holds everything the pretend Mudlet knows; harness.lua makes it and reads it.
return function(world)
  local api = {}

  -- ---- Errors -----------------------------------------------------------------------------------------------

  -- Raises an error that names the line of the script or test at fault, not a line in here.
  local function complain(message)
    local level = 2
    while true do
      local info = debug.getinfo(level, "Sl")
      if not info then
        break
      end
      if info.what ~= "C" and info.currentline > 0 and not info.source:find("tests/lib/", 1, true) then
        message = info.source:gsub("^@", "") .. ":" .. info.currentline .. ": " .. message
        break
      end
      level = level + 1
    end
    world.complaints[#world.complaints + 1] = message
    error(message, 0)
  end
  world.complain = complain

  local function needString(caller, position, value)
    if type(value) ~= "string" and type(value) ~= "number" then
      complain(string.format("%s: bad argument #%d type (string expected, got %s)", caller, position, type(value)))
    end
    return tostring(value)
  end

  local function needNumber(caller, position, value)
    if not tonumber(value) then
      complain(string.format("%s: bad argument #%d type (number expected, got %s)", caller, position, type(value)))
    end
    return tonumber(value)
  end

  local function whole(number)
    return number >= 0 and math.floor(number) or math.ceil(number)
  end

  -- Mudlet answers nil or false for a widget that is not there, and scripts seldom look. Here it is an error.
  local function need(caller, name, ...)
    local widget = world.widgets[needString(caller, 1, name)]
    if not widget then
      complain(string.format("%s: there is no widget '%s'", caller, name))
    end
    local kinds = { ... }
    for _, kind in ipairs(kinds) do
      if widget.kind == kind then
        return widget
      end
    end
    if #kinds > 0 then
      complain(string.format("%s: '%s' is a %s", caller, name, widget.kind))
    end
    return widget
  end

  -- ---- Widgets ----------------------------------------------------------------------------------------------

  local function onTop()
    world.top = world.top + 1
    return world.top
  end

  -- A scroll box, or a window of its own.
  local function holds(name)
    local kind = world.widgets[name] and world.widgets[name].kind
    return kind == "scrollbox" or kind == "userwindow"
  end

  local function create(caller, kind, args, count)
    local at = type(args[2]) == "number" and 1 or 2
    local parent = at == 2 and needString(caller, 1, args[1]) or "main"
    local name = needString(caller, at, args[at])
    local x, y = needNumber(caller, at + 1, args[at + 1]), needNumber(caller, at + 2, args[at + 2])
    local w, h = needNumber(caller, at + 3, args[at + 3]), needNumber(caller, at + 4, args[at + 4])
    if parent ~= "main" and not holds(parent) then
      complain(string.format("%s: window '%s' not found", caller, parent))
    end
    if world.widgets[name] then
      if world.widgets[name].kind ~= kind then
        complain(string.format("%s: a %s with the name '%s' already exists", caller, world.widgets[name].kind, name))
      end
      return false, string.format("%s '%s' already exists", kind, name)
    end
    world.widgets[name] = {
      name = name, kind = kind, window = parent, x = whole(x), y = whole(y), w = whole(w), h = whole(h),
      shown = true, z = onTop(), text = "", echoes = {}, background = { 32, 32, 32, 255 },
      callbacks = {}, clickthrough = count > at + 5 and args[at + 6] or false,
    }
    return true
  end

  function api.createLabel(...)
    local fill = select(type((select(2, ...))) == "number" and 6 or 7, ...)
    if type(fill) ~= "number" and type(fill) ~= "boolean" then
      complain("createLabel: bad fillBackground (boolean or number expected, got " .. type(fill) .. ")")
    end
    return create("createLabel", "label", { ... }, select("#", ...))
  end

  function api.createMiniConsole(...)
    local made, problem = create("createMiniConsole", "miniconsole", { ... }, 0)
    if made then
      local widget = world.widgets[type((select(2, ...))) == "number" and (...) or (select(2, ...))]
      widget.fontSize, widget.font, widget.wrap = 14, "Bitstream Vera Sans Mono", 100
      widget.background = { 0, 0, 0, 255 }
    end
    return made, problem
  end

  function api.createScrollBox(...)
    return create("createScrollBox", "scrollbox", { ... }, 0)
  end

  function api.createCommandLine(...)
    return create("createCommandLine", "commandline", { ... }, 0)
  end

  -- One map to a profile, and nothing can delete it. This always shows it, if only 0 by 0.
  function api.createMapper(...)
    local args = { ... }
    local parent = "main"
    if #args > 4 then
      parent = needString("createMapper", 1, table.remove(args, 1))
    end
    for i = 1, 4 do
      args[i] = whole(needNumber("createMapper", i, args[i]))
    end
    if parent ~= "main" then
      return false, string.format("window '%s' not found", parent)
    end
    if world.mapWindow then
      return false, "cannot create mapper. Do you already use a map window?"
    end
    local map = world.widgets.mapper
    if not map then
      map = { name = "mapper", kind = "mapper", window = "main", z = onTop(), text = "", echoes = {}, callbacks = {} }
      world.widgets.mapper = map
    end
    map.x, map.y, map.w, map.h = args[1], args[2], args[3], args[4]
    map.shown = true
    return true
  end

  -- The profile's own colors for the map: its ground, and the lines between the rooms. Mudlet saves them.
  function api.getMapBackgroundColor() return unpack(world.mapColors.ground, 1, 4) end
  function api.getMapRoomExitsColor() return unpack(world.mapColors.lines, 1, 3) end

  function api.setMapBackgroundColor(r, g, b, a)
    for i, part in ipairs({ r, g, b, a or 255 }) do
      whole(needNumber("setMapBackgroundColor", i, part))
    end
    world.mapColors.ground = { r, g, b, a or 255 }
    return true
  end

  function api.setMapRoomExitsColor(r, g, b)
    for i, part in ipairs({ r, g, b }) do
      whole(needNumber("setMapRoomExitsColor", i, part))
    end
    world.mapColors.lines = { r, g, b }
    return true
  end

  function api.roomExists(id)
    return world.rooms[needNumber("roomExists", 1, id)] == true
  end

  -- A map is somewhere, open or not: in the main window, in the window for it, or in the one of the toolbar's button.
  local function mapMade()
    return world.widgets.mapper ~= nil or world.mapWindow ~= nil or world.toolbarMap
  end

  function api.getMapSelection()
    if not mapMade() then
      return nil, "getMapSelection: no map present or loaded"
    end
    return {}
  end

  function api.centerview(id)
    needNumber("centerview", 1, id)
    if not world.rooms[id] then
      return nil, "number " .. id .. " is not a valid room id"
    end
    if not mapMade() then
      return nil, "you haven't opened a map yet"
    end
    world.centered = id
    return true
  end

  function api.openMapWidget()
    world.mapWindow = true
    return true
  end

  function api.getMapWidgetGeometry()
    if not world.mapWindow then
      return nil, "no floating/dockable type map window found"
    end
    return 100, 100, 400, 300
  end

  function api.closeMapWidget()
    if world.mapWindow == nil then
      return nil, "no map widget found to close"
    elseif not world.mapWindow then
      return nil, "map widget already closed"
    end
    world.mapWindow = false
    return true
  end

  -- Only what the GUI uses: whether a command line empties itself after Enter, what Mudlet's own buttons for the map
  -- do, which Mudlet forgets with the session, and whether GMCP is on, which the GUI only reads.
  local function needKnownKey(caller, key)
    if key ~= "mapperButton" and key ~= "autoClearInputLine" and key ~= "showSentText"
      and not (key == "enableGMCP" and caller == "getConfig") then
      error(caller .. ": the stand-in does not know '" .. tostring(key) .. "'", 3)
    end
  end

  function api.getConfig(key, inWords)
    needKnownKey("getConfig", key)
    if key == "autoClearInputLine" then
      return world.autoClear
    elseif key == "showSentText" then
      return inWords and world.showSentText or not inWords and world.showSentText ~= "never"
    elseif key == "enableGMCP" then
      return world.gmcpWanted
    end
    return world.mapperButton
  end

  function api.setConfig(key, value)
    needKnownKey("setConfig", key)
    if key == "autoClearInputLine" then
      if type(value) ~= "boolean" then
        error("setConfig: bad argument #2 type (value as boolean expected)", 2)
      end
      world.autoClear = value
      return true
    elseif key == "showSentText" then
      if value ~= "never" and value ~= "always" and value ~= "script" then
        return nil, "invalid showSentText"
      end
      world.showSentText = value
      return true
    elseif value ~= "default" and value ~= "scripted" and value ~= "disabled" then
      return nil, "invalid mapperButton"
    end
    world.mapperButton = value
    return true
  end

  local function remover(caller, kind)
    api[caller] = function(name)
      local widget = world.widgets[needString(caller, 1, name)]
      -- Mudlet deletes a window of its own with the function for a console.
      if not widget or widget.kind ~= kind and not (kind == "miniconsole" and widget.kind == "userwindow") then
        return false, string.format("%s '%s' does not exist", kind, name)
      end
      world.widgets[name] = nil
      if world.keyboard == name then
        world.keyboard = nil
      end
      for child, other in pairs(world.widgets) do
        if other.window == name then
          world.widgets[child] = nil
        end
      end
      return true
    end
  end
  remover("deleteLabel", "label")
  remover("deleteMiniConsole", "miniconsole")
  remover("deleteScrollBox", "scrollbox")
  remover("deleteCommandLine", "commandline")

  -- A window of its own. One that is there already is shown again. Its place counts from nowhere a script could know.
  function api.openUserWindow(name, loadLayout, autoDock, area)
    needString("openUserWindow", 1, name)
    if loadLayout or autoDock ~= false or area ~= "floating" then
      complain("openUserWindow: the stand-in has only floating windows that do not dock")
    end
    world.widgets[name] = world.widgets[name] or { name = name, kind = "userwindow", window = "desktop", x = 0, y = 0,
      w = 640, h = 480, z = onTop(), text = "", echoes = {}, callbacks = {} }
    world.widgets[name].shown = true
    return true
  end

  function api.setUserWindowTitle(name, title)
    need("setUserWindowTitle", name, "userwindow").title = needString("setUserWindowTitle", 2, title)
    return true
  end

  function api.getUserWindowSize(name)
    local widget = need("getUserWindowSize", name, "userwindow")
    return widget.w, widget.h
  end

  function api.windowVisible(name)
    local widget = world.widgets[needString("windowVisible", 1, name)]
    if not widget then
      return nil, string.format("window '%s' not found", name)
    end
    local around = world.widgets[widget.window]
    return widget.shown and (not around or around.kind ~= "userwindow" or around.shown)
  end

  function api.moveWindow(name, x, y)
    x, y = needNumber("moveWindow", 2, x), needNumber("moveWindow", 3, y)
    local widget = world.widgets[needString("moveWindow", 1, name)]
    if not widget then
      return nil, string.format("window '%s' not found", name)
    end
    widget.x, widget.y = whole(x), whole(y)
    return true
  end

  function api.resizeWindow(name, w, h)
    w, h = needNumber("resizeWindow", 2, w), needNumber("resizeWindow", 3, h)
    local widget = world.widgets[needString("resizeWindow", 1, name)]
    if not widget then
      return nil, string.format("window '%s' not found", name)
    end
    widget.w, widget.h = whole(w), whole(h)
    return true
  end

  local function setShown(caller, shown)
    api[caller] = function(name)
      local widget = world.widgets[needString(caller, 1, name)]
      if not widget then
        return nil, string.format("window '%s' not found", name)
      end
      local changed = widget.shown ~= shown
      widget.shown = shown
      -- One that hides hands the keyboard back.
      if not shown and world.keyboard == name then
        world.keyboard = "main"
      end
      if changed then
        world.settle(widget)
      end
      return true
    end
  end
  setShown("showWindow", true)
  setShown("hideWindow", false)

  function api.raiseWindow(name)
    local widget = world.widgets[needString("raiseWindow", 1, name)]
    if not widget or not widget.z then
      return false
    end
    widget.z = onTop()
    return true
  end

  function api.lowerWindow(name)
    local widget = world.widgets[needString("lowerWindow", 1, name)]
    if not widget or not widget.z then
      return false
    end
    world.bottom = world.bottom - 1
    widget.z = world.bottom
    return true
  end

  function api.setWindow(window, name, x, y, show)
    if window ~= "main" and not holds(window) then
      return nil, string.format("window '%s' not found", tostring(window))
    end
    local widget = world.widgets[needString("setWindow", 2, name)]
    if not widget or widget.kind == "container" then
      return nil, string.format("element '%s' not found", name)
    end
    -- Qt hides what gets another parent.
    widget.shown = show ~= false or widget.shown and widget.window == window
    widget.window, widget.x, widget.y, widget.z = window, x or 0, y or 0, onTop()
    return true
  end

  function api.windowType(name)
    local widget = world.widgets[needString("windowType", 1, name)]
    if not widget or widget.kind == "container" or widget.kind == "mapper" then
      return nil, string.format("'%s' is not a known label, any type of console, command line, text edit, nor scroll box", name)
    end
    return widget.kind
  end

  -- ---- Labels -----------------------------------------------------------------------------------------------

  function api.setLabelStyleSheet(name, css)
    need("setLabelStyleSheet", name, "label").style = needString("setLabelStyleSheet", 2, css)
    return true
  end

  -- A hidden label can be measured too. Real widths depend on the font; here a character is half as wide as high,
  -- and a fifth wider in bold. Mudlet would draw a sign of its own for half a letter.
  function api.getLabelSizeHint(name)
    local text = need("getLabelSizeHint", name, "label").text
    local size = tonumber(text:match("font%-size: (%d+)px")) or 13
    local widest, lines = 0, 0
    for line in (text:gsub("<br/?>", "\n") .. "\n"):gmatch("(.-)\n") do
      if (line .. " "):find("[\194-\244][%z\1-\127\194-\244]") then
        complain("getLabelSizeHint: the text of '" .. name .. "' is cut within a letter")
      end
      local function letters(html)
        return #html:gsub("<[^>]*>", ""):gsub("\226\128\140", ""):gsub("&#?%w+;", "x"):gsub("[\128-\191]", "")
      end
      local bold = 0
      for part in line:gmatch("<b>(.-)</b>") do
        bold = bold + letters(part)
      end
      widest, lines = math.max(widest, letters(line) + bold / 5), lines + 1
    end
    return math.ceil(widest * size / 2), math.ceil(lines * size * 1.4)
  end

  -- It begins anew each time, also with the same file. A new style sheet, another size and hiding do nothing to it. A
  -- picture that was held goes on where it was.
  function api.setMovie(name, path)
    local widget = world.widgets[needString("setMovie", 1, name)]
    path = needString("setMovie", 2, path)
    if not widget or widget.kind ~= "label" then
      return nil, string.format("label '%s' does not exist", name)
    end
    local file = io.open(path)
    local first = file and file:read("*a"):sub(1, 6)
    if file then
      file:close()
    end
    if first ~= "GIF89a" then
      return nil, string.format("no valid movie found at '%s'", path)
    end
    widget.movie, widget.movies, widget.text, widget.moviePaused = path, (widget.movies or 0) + 1, "", false
    widget.movieBegan = world.now
    return true
  end

  for caller, paused in pairs({ startMovie = false, pauseMovie = true }) do
    api[caller] = function(name)
      local widget = world.widgets[needString(caller, 1, name)]
      if not widget or widget.kind ~= "label" then
        return nil, string.format("label '%s' does not exist", name)
      elseif not widget.movie then
        return nil, string.format("no movie found at label '%s'", name)
      end
      if paused ~= widget.moviePaused then
        widget.movieBegan = world.now - widget.movieBegan
      end
      widget.moviePaused = paused
      return true
    end
  end

  function api.setLabelToolTip(name, text, duration)
    if duration ~= nil then
      needNumber("setLabelToolTip", 3, duration)
    end
    need("setLabelToolTip", name, "label").tooltip = needString("setLabelToolTip", 2, text)
    return true
  end

  function api.resetLabelToolTip(name)
    need("resetLabelToolTip", name, "label").tooltip = nil
    return true
  end

  function api.setLabelAccessibleName(name, text)
    need("setLabelAccessibleName", name, "label").accessibleName = needString("setLabelAccessibleName", 2, text)
    return true
  end

  local function setWord(caller, field, words)
    api[caller] = function(name, word)
      local widget = need(caller, name, "label")
      if not words[needString(caller, 2, word)] then
        complain(string.format("%s: '%s' is not a valid value", caller, word))
      end
      widget[field] = word
      return true
    end
  end
  setWord("setLabelAccessibleRole", "accessibleRole", { button = true, text = true, [""] = true })
  setWord("setLabelLiveRegion", "liveRegion", { polite = true, assertive = true, off = true })

  function api.setLabelCursor(name, shape)
    local widget = need("setLabelCursor", name, "label")
    if type(shape) == "string" and not cursors[shape] then
      complain(string.format("setLabelCursor: cursor shape '%s' not found", shape))
    end
    widget.cursor = cursors[shape] or needNumber("setLabelCursor", 2, shape)
    return true
  end

  function api.resetLabelCursor(name)
    need("resetLabelCursor", name, "label").cursor = nil
    return true
  end

  -- Turns a callback's name or function and its arguments into one function that takes the event last.
  local function callback(caller, func, ...)
    if type(func) == "string" then
      local source = func
      func = loadstring("return " .. source .. "(...)", source)
        or complain(string.format("%s: '%s' is not a function name", caller, source))
    elseif type(func) ~= "function" then
      complain(string.format("%s: bad argument #2 type (function expected, got %s)", caller, type(func)))
    end
    local args, count = { ... }, select("#", ...)
    return function(event)
      local last = count
      if event ~= nil then
        last = count + 1
        args[last] = event
      end
      return func(unpack(args, 1, last))
    end
  end

  for caller, event in pairs({
    setLabelClickCallback = "click", setLabelDoubleClickCallback = "doubleClick", setLabelReleaseCallback = "release",
    setLabelMoveCallback = "move", setLabelWheelCallback = "wheel", setLabelOnEnter = "enter", setLabelOnLeave = "leave",
  }) do
    api[caller] = function(name, func, ...)
      need(caller, name, "label").callbacks[event] = func ~= nil and callback(caller, func, ...) or nil
      return true
    end
  end

  function api.setBackgroundImage(name, path)
    local widget = need("setBackgroundImage", name, "label", "miniconsole")
    if not world.exists(needString("setBackgroundImage", 2, path)) then
      return nil, string.format("console or label '%s' not found, or '%s' could not be loaded as an image", name, path)
    end
    widget.image = path
    return true
  end

  function api.resetBackgroundImage(name)
    need("resetBackgroundImage", name, "label", "miniconsole").image = nil
    return true
  end

  function api.setSvgTint(name, r, g, b)
    local widget = need("setSvgTint", name, "label")
    if type(r) == "string" then
      widget.tint = r
    else
      widget.tint = string.format("#%02x%02x%02x", needNumber("setSvgTint", 2, r), needNumber("setSvgTint", 3, g),
        needNumber("setSvgTint", 4, b))
    end
    return true
  end

  function api.resetSvgTint(name)
    need("resetSvgTint", name, "label").tint = nil
    return true
  end

  function api.enableClickthrough(name)
    need("enableClickthrough", name, "label").clickthrough = true
  end

  function api.disableClickthrough(name)
    need("disableClickthrough", name, "label").clickthrough = false
  end

  -- ---- Consoles and text ------------------------------------------------------------------------------------

  local formats = { b = true, i = true, u = true, s = true, o = true, r = true }

  local function decimalColor(part, withAlpha)
    return part == "" or part:match("^%d%d?%d?,%d%d?%d?,%d%d?%d?$") ~= nil
      or withAlpha and part:match("^%d%d?%d?,%d%d?%d?,%d%d?%d?,%d%d?%d?$") ~= nil
  end

  -- What is left on screen of text written by decho. A tag it cannot read stays as it was typed.
  local function plainDecho(text)
    return (text:gsub("<([%w,:/]+)>", function(tag)
      if formats[tag:match("^/?(%a)$")] then
        return ""
      end
      local fore, back = tag:match("^([%d,]*):?([%d,]*)$")
      if fore and fore .. back ~= "" and decimalColor(fore) and decimalColor(back, true) then
        return ""
      end
    end))
  end

  local function plainCecho(text)
    return (text:gsub("<(/?[%w_,:]+)>", function(tag)
      if tag == "reset" or formats[tag:gsub("^/", "")] and tag ~= "/r" then
        return ""
      end
      for color in tag:gmatch("[%w_]+") do
        if not colorTable[color] then
          complain(string.format("cecho: '<%s>' holds a color the stand-in's color_table does not know", tag))
        end
      end
      return ""
    end))
  end

  local plain = {
    echo = function(text) return text end, echoLink = function(text) return text end,
    decho = plainDecho, dechoLink = plainDecho, cecho = plainCecho, cechoLink = plainCecho,
  }

  local function lettersIn(text)
    return select(2, text:gsub("[^\128-\191]", ""))
  end

  local function rowsOf(widget, letters)
    return math.max(math.ceil(letters / widget.wrap), 1)
  end

  -- The number of the last row, from 0. The stand-in wraps at letters, not at words.
  local function lastRow(widget)
    return (widget.rows or 0) + rowsOf(widget, widget.letters or 0) - 1
  end

  -- Counts rows, and lets go of the oldest ones as TBuffer::shrinkBuffer does. Who has scrolled up keeps the place.
  local function fill(widget, text)
    for part, ended in text:gmatch("([^\n]*)(\n?)") do
      widget.letters = (widget.letters or 0) + lettersIn(part)
      if ended ~= "" then
        widget.rows, widget.letters = (widget.rows or 0) + rowsOf(widget, widget.letters), 0
      end
    end
    if widget.bufferSize and lastRow(widget) + 1 > widget.bufferSize then
      widget.rows = (widget.rows or 0) - widget.batch
      widget.scroll = widget.scroll and widget.scroll - widget.batch
    end
  end

  -- What a screen reader says of a label's text.
  local function spoken(text)
    return (text:gsub("<br/?>", " "):gsub("<[^>]*>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"')
      :gsub("&#39;", "'"):gsub("&amp;", "&"):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
  end

  -- Mudlet tells it of a live region's new text, not of its accessible name, and only while the label is to be seen.
  local function announce(widget, before)
    local says, one = spoken(widget.text), widget
    while one and one.shown and one.kind ~= "main" do
      one = world.widgets[one.window or "main"]
    end
    if (widget.liveRegion or "off") ~= "off" and one and one.shown and says ~= "" and says ~= spoken(before) then
      world.announced[#world.announced + 1] = says
    end
  end

  local function write(caller, name, text, command, hint)
    local widget = need(caller, name or "main")
    text = needString(caller, 2, text)
    -- Mudlet 5.1.2 shows its own examples in the game window in place of such a text.
    if widget.kind ~= "label" and text:find("!osc8-docs", 1, true) then
      return true
    end
    if widget.kind == "miniconsole" then
      fill(widget, plain[caller](text))
    end
    if widget.kind == "label" and caller == "echo" then
      -- Another text takes a moving picture's place, also an empty one. Qt takes no notice of the text that is there.
      if text ~= widget.text then
        local before = widget.text
        widget.text, widget.movie, widget.moviePaused = text, nil, nil
        announce(widget, before or "")
      end
    elseif widget.kind == "miniconsole" or widget.kind == "main" then
      widget.text = widget.text .. plain[caller](text)
    else
      complain(string.format("%s: '%s' is a %s", caller, widget.name, widget.kind))
    end
    widget.echoes[#widget.echoes + 1] =
      { how = caller, text = text, plain = plain[caller](text), command = command, hint = hint,
        color = widget.fgColor, bold = widget.bold }
    return true
  end

  for _, caller in ipairs({ "echo", "cecho", "decho" }) do
    api[caller] = function(name, text)
      if text == nil then
        name, text = "main", name
      end
      return write(caller, name, text)
    end
  end

  for _, caller in ipairs({ "echoLink", "cechoLink", "dechoLink" }) do
    api[caller] = function(...)
      local args, count = { ... }, select("#", ...)
      if count < 4 or count == 4 and type(args[4]) == "boolean" then
        table.insert(args, 1, "main")
      end
      local name, text, command, hint = unpack(args, 1, 4)
      if type(command) ~= "function" and type(command) ~= "string" then
        complain(string.format("%s: bad command type (function or string expected, got %s)", caller, type(command)))
      end
      return write(caller, name, text, command, needString(caller, 4, hint))
    end
  end

  function api.clearWindow(name)
    local widget = need("clearWindow", name or "main", "miniconsole", "main")
    widget.text, widget.echoes = "", {}
    widget.rows, widget.letters, widget.scroll = nil, nil, nil
    return true
  end

  function api.getLineCount(name)
    if name == "main" then
      return math.max(#world.gameLines - 1, 0)
    end
    return lastRow(need("getLineCount", name, "miniconsole"))
  end

  -- Of the main window's text the GUI asks only for the color of a line's first letter. gameLines says for each line
  -- whether that is the profile's text color. Marked is what a script selected, in Mudlet's way: the text, where it
  -- begins and how long it is can be read, its line cannot.
  local marked
  local cursor = { x = 0, line = #world.gameLines - 1 }

  function api.moveCursor(name, x, line)
    need("moveCursor", name, "main")
    if line < 0 or line >= #world.gameLines then
      return false
    end
    cursor = { x = x, line = line }
    return true
  end

  function api.moveCursorEnd(name)
    need("moveCursorEnd", name, "main")
    cursor = { x = 0, line = #world.gameLines - 1 }
  end

  function api.getLineNumber(name)
    need("getLineNumber", name, "main")
    return cursor.line
  end

  function api.getColumnNumber(name)
    need("getColumnNumber", name, "main")
    return cursor.x
  end

  function api.selectSection(name, from, count)
    need("selectSection", name, "main")
    if cursor.line < 0 then
      return false
    end
    marked = { line = cursor.line, from = from, count = count }
    return true
  end

  function api.getSelection(name)
    need("getSelection", name, "main")
    if not marked then
      return "", 0, 0
    end
    return string.format("%d letters of line %d", marked.count, marked.line), marked.from, marked.count
  end

  function api.deselect(name)
    need("deselect", name, "main")
    marked = nil
    return true
  end

  function api.isAnsiFgColor(color)
    if color ~= 0 then
      complain("isAnsiFgColor: the stand-in knows only 0, the profile's text color")
    elseif not marked then
      return nil, "current selection invalid in window 'main'"
    end
    return world.gameLines[marked.line + 1]
  end

  -- Nothing at all without a selection.
  function api.getFgColor(name)
    need("getFgColor", name, "main")
    if marked then
      return unpack(world.gameLines[marked.line + 1] and world.ink or { 255, 0, 0 })
    end
  end

  -- The row below the last one in view. At the end, where new text is followed, it is the last row there is.
  function api.getScroll(name)
    local widget = need("getScroll", name, "miniconsole")
    return math.max(math.min(widget.scroll or lastRow(widget), lastRow(widget)), 0)
  end

  function api.scrollTo(name, line)
    local widget = need("scrollTo", name, "miniconsole")
    local last = lastRow(widget)
    if line == nil or needNumber("scrollTo", 2, line) >= last then
      widget.scroll = nil
    else
      widget.scroll = line < 0 and math.max(last + line, 0) or line
    end
  end

  function api.setBold(name, on)
    if type(on) ~= "boolean" then
      complain("setBold: bad argument #2 type (boolean expected, got " .. type(on) .. ")")
    end
    need("setBold", name, "miniconsole", "main").bold = on
    return true
  end

  local function rgb(caller, first, r, g, b, a)
    local color = { needNumber(caller, first, r), needNumber(caller, first + 1, g), needNumber(caller, first + 2, b), a or 255 }
    for _, part in ipairs(color) do
      if part < 0 or part > 255 then
        complain(string.format("%s: %s is not a value from 0 to 255", caller, tostring(part)))
      end
    end
    return color
  end

  function api.setBackgroundColor(name, r, g, b, a)
    if type(name) ~= "string" then
      name, r, g, b, a = "main", name, r, g, b
    end
    need("setBackgroundColor", name, "label", "miniconsole", "main").background = rgb("setBackgroundColor", 2, r, g, b, a)
    return true
  end

  function api.getBackgroundColor(name)
    return unpack(need("getBackgroundColor", name or "main", "label", "miniconsole", "main").background)
  end

  -- A label has neither of these colors, and Mudlet only answers that it found no such window.
  for caller, field in pairs({ setFgColor = "fgColor", setBgColor = "bgColor" }) do
    api[caller] = function(name, r, g, b)
      if b == nil then
        name, r, g, b = "main", name, r, g
      end
      local widget = need(caller, name)
      if widget.kind ~= "miniconsole" and widget.kind ~= "main" then
        return nil, string.format("window '%s' not found", name)
      end
      widget[field] = rgb(caller, 2, r, g, b)
      return true
    end
  end

  for _, caller in ipairs({ "setFontSize", "setMiniConsoleFontSize" }) do
    api[caller] = function(name, size)
      if size == nil then
        name, size = "main", name
      end
      need(caller, name, "miniconsole", "main").fontSize = whole(needNumber(caller, 2, size))
      return true
    end
  end

  function api.getFontSize(name)
    return need("getFontSize", name or "main", "miniconsole", "main").fontSize
  end

  function api.setFont(name, font)
    if font == nil then
      name, font = "main", name
    end
    local widget = need("setFont", name, "label", "miniconsole", "main")
    if not world.fonts[needString("setFont", 2, font)] then
      return nil, string.format("font '%s' is not available", font)
    end
    widget.font = font
    return true
  end

  function api.getFont(name)
    return need("getFont", name or "main", "label", "miniconsole", "main").font
  end

  function api.getAvailableFonts()
    local copy = {}
    for name in pairs(world.fonts) do
      copy[name] = true
    end
    return copy
  end

  -- The main window's characters have the width the test asked for; elsewhere they are 0.602 of the size.
  -- Mudlet hands out whole pixels, but counts columns by the exact width.
  local function exactWidth(widget)
    return widget.kind == "main" and world.charWidth or widget.fontSize * world.dpi / 72 * 0.602
  end

  function api.calcFontSize(what)
    if what == nil or type(what) == "boolean" then
      what = "main"
    end
    if type(what) == "string" and not tonumber(what) then
      local widget = need("calcFontSize", what, "miniconsole", "main")
      if widget.kind == "main" then
        local width = math.floor(world.charWidth + 0.5)
        return width, width * 2
      end
      what = widget.fontSize
    end
    local pixels = what * world.dpi / 72
    return math.floor(pixels * 0.602 + 0.5), math.floor(pixels * 1.2 + 0.5)
  end

  -- A scroll bar is 15 pixels wide and stands 1 away from the text.
  function api.getColumnCount(name)
    local widget = need("getColumnCount", name or "main", "miniconsole", "main")
    local width = widget.kind == "main" and world.width - world.borders.left - world.borders.right or widget.w
    if widget.scrollBar then
      width = width - 16
    end
    return math.floor(width / exactWidth(widget) + 0.5)
  end

  function api.setWindowWrap(name, columns)
    if columns == nil then
      name, columns = "main", name
    end
    local widget = need("setWindowWrap", name, "miniconsole", "main")
    if needNumber("setWindowWrap", 2, columns) < 1 then
      return nil, "wrapAt must be greater than zero, got " .. columns
    end
    widget.wrap = whole(columns)
    return true
  end

  function api.setWindowWrapHangingIndent(name, columns)
    need("setWindowWrapHangingIndent", name, "miniconsole", "main").indent =
      needNumber("setWindowWrapHangingIndent", 2, columns)
    return true
  end

  function api.getWindowWrap(name)
    return need("getWindowWrap", name or "main", "miniconsole", "main").wrap
  end

  for caller, change in pairs({
    enableScrollBar = { "scrollBar", true }, disableScrollBar = { "scrollBar", false },
    enableHorizontalScrollBar = { "horizontalScrollBar", true }, disableHorizontalScrollBar = { "horizontalScrollBar", false },
    enableScrolling = { "scrolling", true }, disableScrolling = { "scrolling", false },
    enableCommandLine = { "hasCommandLine", true }, disableCommandLine = { "hasCommandLine", false },
  }) do
    api[caller] = function(name)
      need(caller, name or "main", "miniconsole", "main")[change[1]] = change[2]
    end
  end

  function api.setConsoleBufferSize(name, lines, batch)
    if batch == nil then
      name, lines, batch = "main", name, lines
    end
    needNumber("setConsoleBufferSize", 3, batch)
    local widget = need("setConsoleBufferSize", name, "miniconsole", "main")
    widget.bufferSize, widget.batch = math.max(needNumber("setConsoleBufferSize", 2, lines), 100), batch
    return true
  end

  -- ---- Command lines ----------------------------------------------------------------------------------------

  -- "main" is the game's own command line; its text is kept beside the main window's.
  local function commandLine(caller, name, change)
    local widget = need(caller, name or "main", "commandline", "main")
    local field = widget.kind == "main" and "commandLine" or "text"
    if change then
      widget[field] = change(widget[field] or "")
    end
    return widget[field] or ""
  end

  function api.getCmdLine(name)
    return commandLine("getCmdLine", name)
  end

  function api.clearCmdLine(name)
    commandLine("clearCmdLine", name, function() return "" end)
  end

  function api.printCmdLine(name, text)
    if text == nil then
      name, text = "main", name
    end
    text = needString("printCmdLine", 2, text)
    commandLine("printCmdLine", name, function() return text end)
  end

  function api.appendCmdLine(name, text)
    if text == nil then
      name, text = "main", name
    end
    text = needString("appendCmdLine", 2, text)
    commandLine("appendCmdLine", name, function(old) return old .. text end)
  end

  function api.setCmdLineStyleSheet(name, css)
    need("setCmdLineStyleSheet", name, "commandline").style = needString("setCmdLineStyleSheet", 2, css)
    return true
  end

  function api.setSaveCommandHistory(name, saves)
    need("setSaveCommandHistory", name, "commandline").forgets = not saves
    return true
  end

  function api.setCmdLineAction(name, func, ...)
    need("setCmdLineAction", name, "commandline").callbacks.enter = callback("setCmdLineAction", func, ...)
    return true
  end

  function api.resetCmdLineAction(name)
    need("resetCmdLineAction", name, "commandline").callbacks.enter = nil
    return true
  end

  -- ---- The main window --------------------------------------------------------------------------------------

  function api.getMainWindowSize()
    return world.width, world.height
  end

  local function setBorders(top, right, bottom, left)
    local old = world.borders
    world.borders = { top = whole(top), right = whole(right), bottom = whole(bottom), left = whole(left) }
    local new = world.borders
    if old.top ~= new.top or old.right ~= new.right or old.bottom ~= new.bottom or old.left ~= new.left then
      world.raiseResize()
    end
    return true
  end

  function api.setBorderSizes(...)
    local a, b, c, d = ...
    for i = 1, select("#", ...) do
      needNumber("setBorderSizes", i, (select(i, ...)))
    end
    if a == nil then
      return true
    elseif b == nil then
      return setBorders(a, a, a, a)
    elseif c == nil then
      return setBorders(a, b, a, b)
    elseif d == nil then
      return setBorders(a, b, c, b)
    end
    return setBorders(a, b, c, d)
  end

  function api.getBorderSizes()
    local now = world.borders
    return { top = now.top, right = now.right, bottom = now.bottom, left = now.left }
  end

  for _, side in ipairs({ "Top", "Right", "Bottom", "Left" }) do
    api["setBorder" .. side] = function(size)
      local new = api.getBorderSizes()
      new[side:lower()] = needNumber("setBorder" .. side, 1, size)
      return setBorders(new.top, new.right, new.bottom, new.left)
    end
    api["getBorder" .. side] = function()
      return world.borders[side:lower()]
    end
  end

  function api.setBorderColor(r, g, b)
    world.borderColor = rgb("setBorderColor", 1, r, g, b)
    return true
  end

  function api.setProfileStyleSheet(css)
    world.profileStyle = needString("setProfileStyleSheet", 1, css)
    return true
  end

  function api.addCommand(command)
    if type(command) ~= "table" or type(command.name) ~= "string" or command.name == "" then
      complain("addCommand: needs a table with a name")
    end
    world.lastId = world.lastId + 1
    world.commands[world.lastId] = command
    return world.lastId
  end

  function api.removeCommand(id)
    local there = world.commands[needNumber("removeCommand", 1, id)] ~= nil
    world.commands[id] = nil
    return there
  end

  -- ---- Events and timers ------------------------------------------------------------------------------------

  function api.registerAnonymousEventHandler(event, func, oneShot)
    needString("registerAnonymousEventHandler", 1, event)
    local source
    if type(func) == "string" then
      source = func
      for _, handler in ipairs(world.handlers) do
        if handler.event == event and handler.source == source then
          return handler.id
        end
      end
    end
    world.lastId = world.lastId + 1
    world.handlers[#world.handlers + 1] = {
      id = world.lastId, event = event, source = source, oneShot = oneShot,
      fn = source and loadstring("return " .. source .. "(...)", source) or type(func) == "function" and func
        or complain("registerAnonymousEventHandler: bad argument #2 type (function or its name expected, got " .. type(func) .. ")"),
    }
    return world.lastId
  end

  function api.killAnonymousEventHandler(id)
    if type(id) ~= "number" then
      complain("killAnonymousEventHandler: bad argument #1 type (handler ID as number expected, got " .. type(id) .. ")")
    end
    for i, handler in ipairs(world.handlers) do
      if handler.id == id then
        handler.killed = true
        table.remove(world.handlers, i)
        return true
      end
    end
    return nil, string.format("Handler with ID '%s' not found.", id)
  end

  function api.raiseEvent(event, ...)
    world.raise(needString("raiseEvent", 1, event), ...)
    return true
  end

  function api.tempTimer(delay, code, ...)
    needNumber("tempTimer", 1, delay)
    if delay < 0 or delay >= 86400 then
      complain("tempTimer: time in seconds must be at least 0 and less than 86400, got " .. delay)
    end
    if type(code) == "string" then
      code = loadstring(code) or complain("tempTimer: this code does not compile: " .. code)
    elseif type(code) ~= "function" then
      complain("tempTimer: bad argument #2 type (function or code expected, got " .. type(code) .. ")")
    end
    -- Mudlet counts the arguments, so it also refuses a nil that is written out.
    local repeating = ...
    if select("#", ...) > 0 and type(repeating) ~= "boolean" then
      complain("tempTimer: bad argument #3 type (boolean expected, got " .. type(repeating) .. ")")
    end
    world.lastId = world.lastId + 1
    world.timers[world.lastId] = { id = world.lastId, due = world.now + delay, fn = code, every = repeating and delay }
    return world.lastId
  end

  function api.tempAlias(pattern, fn)
    world.lastId = world.lastId + 1
    world.aliases[#world.aliases + 1] = { regex = needString("tempAlias", 1, pattern), fn = fn }
    return world.lastId
  end

  function api.killTimer(id)
    needString("killTimer", 1, id)
    local there = world.timers[tonumber(id)] ~= nil
    world.timers[tonumber(id) or 0] = nil
    return there
  end

  function api.remainingTime(id)
    local timer = world.timers[tonumber(id)]
    if not timer then
      return nil, "timer not found"
    end
    return timer.due - world.now
  end

  function api.getEpoch()
    return world.now
  end

  -- ---- The game and the outside world -----------------------------------------------------------------------

  function api.getCommandSeparator()
    return world.separator
  end

  -- Host::send: Mudlet prints the line, splits it, and only then asks the handlers about each piece.
  function api.send(command, show)
    command = needString("send", 1, command)
    if world.showSentText == "always" or world.showSentText == "script" and show ~= false then
      world.printed[#world.printed + 1] = command
    end
    for _, piece in ipairs(world.pieces(command)) do
      local outer = world.denied
      world.denied = false
      world.raise("sysDataSendRequest", piece)
      if not world.denied then
        world.sent[#world.sent + 1] = piece
      end
      world.denied = outer
    end
    return true
  end

  function api.expandAlias(command)
    world.typed(needString("expandAlias", 1, command))
    return true
  end

  -- How many of that name are on.
  function api.isActive(name, kind)
    name, kind = needString("isActive", 1, name), needString("isActive", 2, kind)
    if kind ~= "alias" then
      complain("isActive: the harness knows only aliases")
    end
    local count = 0
    for _, alias in ipairs(world.aliases) do
      count = count + (alias.name == name and not alias.off and 1 or 0)
    end
    return count
  end

  function api.denyCurrentSend()
    world.denied = true
  end

  function api.sendGMCP(message, body)
    message = needString("sendGMCP", 1, message)
    if body ~= nil then
      message = message .. " " .. needString("sendGMCP", 2, body)
    end
    if not world.connected then
      return nil, "not connected to game server - connect first before sending GMCP"
    elseif not world.gmcpAgreed then
      return nil, "GMCP is not currently enabled"
    end
    world.gmcpSent[#world.gmcpSent + 1] = message
    return true
  end

  function api.getConnectionInfo()
    return "www.stickmud.com", 7680, world.connected
  end

  function api.openUrl(url)
    world.opened[#world.opened + 1] = needString("openUrl", 1, url)
  end

  function api.openWebPage(url)
    world.opened[#world.opened + 1] = needString("openWebPage", 1, url)
    return true
  end

  local function checkHeaders(caller, position, headers)
    if headers ~= nil and type(headers) ~= "table" then
      complain(string.format("%s: bad argument #%d type (headers as a table expected, got %s!)", caller, position,
        type(headers)))
    end
    for name, value in pairs(headers or {}) do
      if type(name) ~= "string" then
        complain(string.format("%s: bad argument #%d type (custom header names must be strings, got %s)", caller,
          position, type(name)))
      elseif type(value) ~= "string" then
        complain(string.format('%s: bad argument #%d type (custom header "%s" must have a string value, got %s)',
          caller, position, name, type(value)))
      end
    end
  end

  -- Its answer or its error comes when the test says so, with m.answer or m.fail.
  local function request(caller, method, url, headers, body)
    if not url:find("^https?://") or (tonumber(url:match("^%a+://[^/?#]*:(%d+)")) or 0) > 65535 then
      return nil, caller .. ": url is invalid, reason: it is no address of the web"
    end
    local kept = {}
    for name, value in pairs(headers or {}) do
      kept[name] = value
    end
    world.http[#world.http + 1] = { method = method, url = url, headers = kept, body = body }
    return true, url
  end

  function api.getHTTP(url, headers)
    url = needString("getHTTP", 1, url)
    checkHeaders("getHTTP", 2, headers)
    return request("getHTTP", "GET", url, headers)
  end

  -- It ends when the test says so, with m.download.
  function api.downloadFile(path, url)
    path, url = needString("downloadFile", 1, path), needString("downloadFile", 2, url)
    if not url:find("^https?://") then
      return nil, "downloadFile: url is invalid, reason: it is no address of the web"
    elseif path:find("/StickMUD/art/", 1, true) and not world.folders[path:match("^(.*)/")] then
      complain("downloadFile: there is no folder for " .. path)
    end
    world.downloads[#world.downloads + 1] = { path = path, url = url }
    return true, url
  end

  function api.putHTTP(data, url, headers)
    data, url = needString("putHTTP", 1, data), needString("putHTTP", 2, url)
    checkHeaders("putHTTP", 3, headers)
    return request("putHTTP", "PUT", url, headers, data)
  end

  function api.debugc(...)
    local parts = {}
    for i = 1, select("#", ...) do
      parts[i] = tostring((select(i, ...)))
    end
    world.debug[#world.debug + 1] = table.concat(parts, " ")
  end

  function api.getOS()
    return world.os, "1.0", world.web and "wasm (32-bit)" or "arm64"
  end

  function api.getMudletVersion(style)
    if style == nil then
      return { major = 5, minor = 1, revision = 2, build = "" }
    elseif style == "string" then
      return "5.1.2"
    elseif style == "table" then
      return 5, 1, 2, nil
    end
    return ({ major = 5, minor = 1, revision = 2 })[style] or complain("getMudletVersion: '" .. tostring(style) .. "' is not a style")
  end

  function api.getMudletHomeDir()
    return world.home
  end

  function api.getProfileName()
    return "Test"
  end

  -- ---- Videos that a script plays (TMedia::play, pauseMedia and stopMedia) ------------------------------------

  local function tell(event, key, film)
    world.raise(event, film.name, "/media/" .. film.name, "video", key, "")
  end

  local function endFilm(key)
    local film = world.films[key]
    if film then
      world.films[key] = nil
      tell("sysMediaFinished", key, film)
    end
  end
  world.endFilm = endFilm

  -- It plays once the test says so, with m.begin. Mudlet shows the label at once.
  function api.playVideoFile(film)
    local name, key = needString("playVideoFile", 1, film.name), film.key or ""
    if film.start ~= nil then
      needNumber("playVideoFile", 1, film.start)
    end
    world.videos[#world.videos + 1] = { "play", key, name, film.start }
    if not world.widgets[key] or world.widgets[key].kind ~= "label" then
      return true
    end
    world.widgets[key].shown = true
    local old = world.films[key]
    -- The same file goes on, whatever start it is asked for with. Only a stop makes it begin anew.
    if old and old.state ~= "loading" and old.name == name then
      if old.state == "paused" then
        old.state = "playing"
        tell("sysMediaStarted", key, old)
      end
      return true
    end
    endFilm(key)
    world.films[key] = { name = name, url = film.url, stream = film.stream, volume = film.volume, state = "loading",
      at = 0, start = film.start or 0 }
    return true
  end

  function api.pauseVideos(which)
    world.videos[#world.videos + 1] = { "pause", which.key }
    for key, film in pairs(table.deepcopy(world.films)) do
      if film.state == "playing" and (which.key or key) == key then
        world.films[key].state = "paused"
        tell("sysMediaPaused", key, film)
      end
    end
    return true
  end

  function api.stopVideos(which)
    world.videos[#world.videos + 1] = { "stop", which.key }
    for key in pairs(table.deepcopy(world.films)) do
      if (which.key or key) == key then
        endFilm(key)
      end
    end
    return true
  end

  -- Stops all that plays, and deletes the folder that the game's media were loaded into.
  function api.purgeMediaCache()
    for key in pairs(table.deepcopy(world.films)) do
      endFilm(key)
    end
    world.files[world.home .. "/media"] = nil
    return true
  end

  -- ---- Put it all in place ----------------------------------------------------------------------------------

  for name, fn in pairs(api) do
    world.calls[name] = 0
    _G[name] = function(...)
      world.calls[name] = world.calls[name] + 1
      return fn(...)
    end
  end

  function world.changes()
    local total = 0
    for _, name in ipairs(changesWidget) do
      total = total + world.calls[name]
    end
    return total
  end

  color_table = colorTable
  gmcp = {}
  mudlet = { cursor = cursors }
  lfs = { mkdir = function(path)
    world.folders[needString("lfs.mkdir", 1, path)] = true
    return true
  end,
  -- Only what the scripts wrote and downloaded.
  dir = function(path)
    path = needString("lfs.dir", 1, path):gsub("/$", "")
    local names, seen = { ".", ".." }, {}
    for file in pairs(world.files) do
      local name = file:sub(1, #path + 1) == path .. "/" and file:sub(#path + 2):match("^[^/]+")
      if name and not seen[name] then
        names[#names + 1], seen[name] = name, true
      end
    end
    local at = 0
    return function()
      at = at + 1
      return names[at]
    end
  end }
  yajl = { to_string = json.encode, null = json.null,
    to_value = function(text) return json.decode(text, json.null) end }

  os.time = function(when)
    return when and stdTime(when) or math.floor(world.now)
  end
  os.date = function(format, when)
    return stdDate(format, when or math.floor(world.now))
  end

  -- ---- Files: the profile folder is a table, and nothing else can be written --------------------------------

  -- The package's own files are read from src/resources, where the packer takes them from.
  local function onDisk(path)
    local inPackage = path:match("^" .. world.home:gsub("%p", "%%%0") .. "/StickMUD/(.+)$")
    if world.site and inPackage and inPackage:find("^art/") then
      return path
    end
    return inPackage and world.root .. "/src/resources/" .. inPackage or path
  end

  local function inProfile(path)
    return path:sub(1, #world.home + 1) == world.home .. "/"
  end

  function world.exists(path)
    if world.files[path] then
      return true
    end
    local file = stdOpen(onDisk(path), "rb")
    if file then
      file:close()
    end
    return file ~= nil
  end

  local function openText(path, text, saves)
    local at = 1
    local file = {}
    function file:read(what)
      what = tostring(what or "*l"):gsub("^%*", ""):sub(1, 1)
      if what == "a" then
        local rest = text:sub(at)
        at = #text + 1
        return rest
      elseif what ~= "l" then
        complain("io: this stand-in reads only '*a' and '*l'")
      elseif at > #text then
        return nil
      end
      local stop = text:find("\n", at, true) or #text + 1
      local line = text:sub(at, stop - 1)
      at = stop + 1
      return line
    end
    function file:lines()
      return function() return self:read("*l") end
    end
    function file:write(...)
      if not saves then
        complain("io: '" .. path .. "' is open for reading")
      end
      text = text .. table.concat({ ... })
      world.files[path] = text
      return true
    end
    function file:close()
      return true
    end
    return file
  end

  io.open = function(path, mode)
    mode = (mode or "r"):sub(1, 1)
    if world.files[path] and world.unreadable[path] then
      return nil, path .. ": Permission denied"
    elseif mode == "r" then
      if world.files[path] then
        return openText(path, world.files[path], false)
      end
      return stdOpen(onDisk(path), "rb")
    elseif not inProfile(path) then
      complain("io.open: a test may not write '" .. path .. "'")
    end
    if mode == "w" or not world.files[path] then
      world.files[path] = ""
    end
    return openText(path, world.files[path], true)
  end

  io.exists = function(path)
    return world.exists(path)
  end

  os.rename = function(from, to)
    if not inProfile(from) then
      complain("os.rename: a test may not move '" .. from .. "'")
    elseif not world.files[from] then
      return nil, from .. ": No such file or directory"
    end
    world.files[to], world.files[from] = world.files[from], nil
    world.unreadable[to], world.unreadable[from] = world.unreadable[from], nil
    return true
  end

  os.remove = function(path)
    if not inProfile(path) then
      complain("os.remove: a test may not remove '" .. path .. "'")
    elseif not world.files[path] then
      return nil, path .. ": No such file or directory"
    end
    world.files[path], world.unreadable[path] = nil, nil
    return true
  end

  -- ---- What Mudlet adds to Lua's own libraries --------------------------------------------------------------

  -- The same file format as Mudlet's: a list of tables, in which {n} stands for the nth.
  function table.save(path, data)
    assert(type(path) == "string", "table.save requires a file path to save to")
    assert(type(data) == "table", "table.save requires a table to save")
    local list, number, chunks = { data }, { [data] = 1 }, {}
    local function write(value, asKey)
      local kind = type(value)
      if kind == "table" then
        if not number[value] then
          list[#list + 1] = value
          number[value] = #list
        end
        return "{" .. number[value] .. "}"
      elseif kind == "string" then
        return string.format("%q", value)
      elseif kind == "number" then
        return string.format("%.17g", value)
      elseif kind == "boolean" then
        return tostring(value)
      end
    end
    local at = 1
    while list[at] do
      local parts = {}
      for key, value in pairs(list[at]) do
        local left, right = write(key), write(value)
        if left and right then
          parts[#parts + 1] = "[" .. left .. "] = " .. right .. ","
        end
      end
      table.sort(parts)
      chunks[at] = "{" .. table.concat(parts) .. "},\n"
      at = at + 1
    end
    local file, problem = io.open(path, "w")
    if not file then
      return nil, problem
    end
    local written, writeProblem = file:write("return {" .. table.concat(chunks) .. "}")
    local closed, closeProblem = file:close()
    if not written then
      return nil, writeProblem
    elseif not closed then
      return nil, closeProblem
    end
    return true
  end

  -- Raises an error if the file is missing or is not Lua. With no table to load into, it fills in globals.
  function table.load(path, into)
    assert(type(path) == "string", "table.load requires a file path to load")
    local file = io.open(path, "r")
    if not file then
      error("cannot open " .. path, 0)
    end
    local list = assert(loadstring(file:read("*a"), "@" .. path))()
    file:close()
    if not list then
      return
    end
    local made = { [list[1]] = into or _G }
    local function read(value)
      if type(value) ~= "table" then
        return value
      end
      local from = list[value[1]]
      if not made[from] then
        made[from] = {}
        for key, item in pairs(from) do
          made[from][read(key)] = read(item)
        end
      end
      return made[from]
    end
    for key, item in pairs(list[1]) do
      made[list[1]][read(key)] = read(item)
    end
  end

  -- Looks through keys, values and the tables inside.
  function table.contains(where, ...)
    local seen = {}
    local function holds(inside, what)
      if seen[inside] then
        return false
      end
      seen[inside] = true
      for key, value in pairs(inside) do
        if key == what or value == what or type(value) == "table" and holds(value, what) then
          return true
        end
      end
      return false
    end
    for _, what in ipairs({ ... }) do
      seen = {}
      if holds(where, what) then
        return true
      end
    end
    return false
  end

  function table.index_of(list, what)
    for i, value in ipairs(list) do
      if value == what then
        return i
      end
    end
    return nil
  end

  function table.size(what)
    local count = 0
    for _ in pairs(what or {}) do
      count = count + 1
    end
    return count
  end

  function table.is_empty(what)
    return next(what) == nil
  end

  function table.keys(what)
    local keys = {}
    for key in pairs(what) do
      keys[#keys + 1] = key
    end
    return keys
  end

  function table.deepcopy(what)
    local copies = {}
    local function copy(value)
      if type(value) ~= "table" then
        return value
      elseif not copies[value] then
        copies[value] = {}
        for key, item in pairs(value) do
          copies[value][copy(key)] = copy(item)
        end
        setmetatable(copies[value], getmetatable(value))
      end
      return copies[value]
    end
    return copy(what)
  end

  function string.trim(text)
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
  end

  function string.starts(text, prefix)
    return text:sub(1, #prefix) == prefix
  end

  function string.ends(text, suffix)
    return suffix == "" or text:sub(-#suffix) == suffix
  end

  function string.split(text, delimiter)
    delimiter = delimiter or " "
    local parts, from = {}, 1
    local first, last = text:find(delimiter, from)
    while first do
      parts[#parts + 1] = text:sub(from, first - 1)
      from = last + 1
      first, last = text:find(delimiter, from)
    end
    parts[#parts + 1] = text:sub(from)
    return parts
  end

  function string.title(text)
    return (text:gsub("^%l", string.upper))
  end
end
