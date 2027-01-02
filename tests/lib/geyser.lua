-- A stand-in for Geyser, Mudlet's layout library, with the boxes, the hiding and the quirks of 5.1.2.
-- It draws through the functions in mudlet.lua, as the real one does, so a test may replace any of those.
--
-- To add a method: write it on its class below, as in src/mudlet-lua/lua/geyser/ at tag Mudlet-5.1.2.
-- A method that is missing here is nil, so calling it raises Lua's own error, which names it.
return function(world)
  local complain = world.complain

  Geyser = { Fixed = 0, Dynamic = 1, name = "Geyser Root Window", windowList = {}, windows = {}, defer_updates = false }
  Geyser.__index = Geyser
  function Geyser.get_x() return 0 end
  function Geyser.get_y() return 0 end
  function Geyser.get_width() return (getMainWindowSize()) end
  function Geyser.get_height() return (select(2, getMainWindowSize())) end

  -- ---- Colors -----------------------------------------------------------------------------------------------

  Geyser.Color = {}

  function Geyser.Color.parse(r, g, b, a)
    if g and b then
      return tonumber(r), tonumber(g), tonumber(b), tonumber(a) or 255
    elseif type(r) == "table" then
      return r.r or 127, r.g or 127, r.b or 127, r.a or 255
    elseif type(r) ~= "string" then
      complain("Geyser.Color: a color expected, got " .. type(r))
    end
    local parts = {}
    if r:find("^#%x%x%x%x%x%x$") or r:find("^#%x%x%x%x%x%x%x%x$") then
      for pair in r:gmatch("%x%x") do
        parts[#parts + 1] = tonumber(pair, 16)
      end
    elseif r:find("^<%d+,%d+,%d+,?%d*>$") then
      for number in r:gmatch("%d+") do
        parts[#parts + 1] = tonumber(number)
      end
    else
      parts = color_table[r:lower()] or complain("Geyser.Color: the stand-in does not know the color '" .. r .. "'")
    end
    return parts[1], parts[2], parts[3], parts[4] or 255
  end

  function Geyser.Color.hex(...)
    return string.format("#%02x%02x%02x", Geyser.Color.parse(...))
  end

  function Geyser.Color.hexa(...)
    return string.format("#%02x%02x%02x%02x", Geyser.Color.parse(...))
  end

  -- ---- Places and sizes -------------------------------------------------------------------------------------

  local sides = {
    x = { start = "get_x", size = "get_width", place = true }, y = { start = "get_y", size = "get_height", place = true },
    width = { start = "get_x", size = "get_width", from = "x" }, height = { start = "get_y", size = "get_height", from = "y" },
  }

  -- Makes window.get_x and the others from "50%", "-46", "100%-46", "10c", a number or a function.
  -- A number loses its fraction, and the field then holds text such as "100px".
  local function place(window, cons, container)
    local getters = {}
    for field, side in pairs(sides) do
      local value = cons[field]
      local function start()
        return side.place and container[side.start]() or 0
      end
      if type(value) == "number" then
        value = string.format("%dpx", value)
        cons[field] = value
      end
      local getter
      if type(value) == "function" then
        getter = function() return start() + value() end
      elseif type(value) ~= "string" then
        complain(string.format("Geyser: element '%s' has an invalid %s: %s", window.name, field, tostring(value)))
      elseif value:find("%", 1, true) then
        local scale, offset = value:match("^([%+%-]?[%d%.]+e?[%+%-]?%d*)%%(.*)$")
        local pixels = offset == "" and 0 or tonumber(offset and offset:match("^([%+%-]?[%d%.]+)p?x?$"))
        if not tonumber(scale) or not pixels then
          complain(string.format("Geyser: element '%s' has an invalid %s: '%s'", window.name, field, value))
        end
        local share = tonumber(scale) / 100 + (scale:find("^%-") and 1 or 0)
        getter = function() return start() + share * container[side.size]() + pixels end
      else
        local number, unit = value:match("^([%+%-]?[%d%.]+)(%a*)$")
        if not tonumber(number) or unit ~= "" and unit ~= "px" and unit ~= "c" then
          complain(string.format("Geyser: element '%s' has an invalid %s: '%s'", window.name, field, value))
        end
        local pixels = tonumber(number)
        if unit == "c" then
          local wide, high = calcFontSize(window.fontSize)
          pixels = pixels * ((field == "x" or field == "width") and wide or high)
        end
        if not number:find("^%-") then
          getter = function() return start() + pixels end
        elseif side.place then
          getter = function() return start() + container[side.size]() + pixels end
        else
          -- A negative size reaches to that many pixels from the container's far edge.
          getter = function() return container[side.start]() + container[side.size]() + pixels - getters[side.from]() end
        end
      end
      getters[field] = getter
      window["get_" .. field] = getter
    end
  end

  local function edge(value)
    return math.floor(value + 0.5 + 1e-6)
  end

  -- ---- Containers -------------------------------------------------------------------------------------------

  -- The parts every widget has. Geyser itself is the outermost container.
  function Geyser:base_add(window, cons)
    cons = cons or window
    if window.container then
      window.container:remove(window)
    end
    window.container = self
    if not self.windowList[window.name] then
      self.windows[#self.windows + 1] = window.name
    end
    self.windowList[window.name] = window
    window.windowname = window.windowname or self.windowname or "main"
    place(window, cons, self)
    if not self.defer_updates then
      window:reposition()
    end
  end

  function Geyser:add(window, cons)
    self:base_add(window, cons)
    if self.hidden or self.auto_hidden then
      window:hide(true)
    else
      window:show()
    end
  end

  -- Used by changeContainer. Unlike add, it does not show what was hidden.
  function Geyser:add2(window, cons)
    self:base_add(window, cons)
    if self.hidden or self.auto_hidden then
      window:hide(true)
    end
    if not (window.hidden or window.auto_hidden) then
      window:show()
    end
  end

  function Geyser:remove(window)
    self.windowList[window.name] = nil
    local index = table.index_of(self.windows, window.name)
    if index then
      table.remove(self.windows, index)
    end
  end

  function Geyser:begin_update()
    self.defer_updates = true
  end

  function Geyser:end_update()
    self.defer_updates = false
    self:reposition()
  end

  function Geyser:reposition()
    if not self.defer_updates then
      world.repositionAll()
    end
  end

  function world.repositionAll()
    local names = {}
    for name in pairs(Geyser.windowList) do
      names[#names + 1] = name
    end
    for _, name in ipairs(names) do
      if Geyser.windowList[name] then
        Geyser.windowList[name]:reposition()
      end
    end
  end

  -- What is in a scroll box is taken out of it with all the rest: Geyser does not see that the box is a window.
  local function moveToWindow(window, windowname)
    setWindow(windowname, window.name, 0, 0, not (window.hidden or window.auto_hidden))
    window.windowname = windowname
    for _, name in ipairs(window.windows) do
      moveToWindow(window.windowList[name], windowname)
    end
  end

  function Geyser:changeContainer(container)
    if container == "main" then
      container = Geyser
    end
    if type(container) ~= "table" or not container.windowList or container == self then
      complain("changeContainer: '" .. self.name .. "' did not get a valid container")
    end
    local above = container
    while above do
      if above == self then
        return nil, "can't move " .. self.name .. " into one of its own children"
      end
      above = above.container
    end
    if self.container == container then
      return nil, "nothing to change. " .. self.name .. " is already in this container"
    end
    local windowname = container.windowname or "main"
    self.container:remove(self)
    if self.windowname ~= windowname then
      moveToWindow(self, windowname)
    end
    container:add2(self, self)
  end

  Geyser.Container = setmetatable({
    x = "10px", y = "10px", width = "300px", height = "200px", fontSize = 8,
    h_policy = Geyser.Dynamic, v_policy = Geyser.Dynamic, h_stretch_factor = 1, v_stretch_factor = 1,
  }, Geyser)
  local Container = Geyser.Container
  Container.__index = Container

  local unsupported = { "nestable", "nestflyout", "nestParent", "useAdd2", "rightClickMenu" }

  -- Makes the object, puts it in its container, and only then lets its class draw it, as Geyser does.
  local function build(class, kind, cons, container)
    local me = {}
    for key, value in pairs(cons or {}) do
      me[key] = value
    end
    for _, option in ipairs(unsupported) do
      if me[option] then
        complain("Geyser: the stand-in does not have the option '" .. option .. "'")
      end
    end
    if container ~= nil and (type(container) ~= "table" or not container.get_width) then
      complain("Geyser: the container of '" .. tostring(me.name) .. "' is not a container")
    end
    me.type = me.type or kind
    if not me.name then
      world.lastId = world.lastId + 1
      me.name = "anon_window_" .. world.lastId
    end
    me.windowList, me.windows = {}, {}
    local hidden, autoHidden = me.hidden, me.auto_hidden
    me.hidden, me.auto_hidden = false, false
    local held = world.widgets[me.name]
    local passive = not class.draw
    if passive then
      if held and held.kind ~= "container" then
        complain(string.format("Geyser: a %s with the name '%s' already exists", held.kind, me.name))
      end
      world.widgets[me.name] = { name = me.name, kind = "container", type = me.type, window = "main", shown = true,
        text = "", echoes = {}, callbacks = {} }
    elseif held and held.kind == "container" then
      complain(string.format("Geyser: a container with the name '%s' already exists", me.name))
    end
    setmetatable(me, Container)
    ;(container or Geyser):add(me)
    me.hidden, me.auto_hidden = hidden or me.hidden, autoHidden or me.auto_hidden
    if passive then
      world.widgets[me.name].window = me.windowname
      world.widgets[me.name].shown = not (me.hidden or me.auto_hidden)
    end
    setmetatable(me, class)
    if class.draw then
      class.draw(me, cons or {}, container)
    end
    return me
  end

  local function newClass(name, parent, kind)
    local class = setmetatable({ parent = parent }, { __index = parent })
    class.__index = class
    Geyser[name] = class
    function class:new(cons, container)
      return build(self, kind, cons, container)
    end
    return class
  end

  function Container:new(cons, container)
    return build(self, "container", cons, container)
  end

  -- Whole pixels: both edges are rounded, so neighbors neither overlap nor leave a gap.
  function Container:pixel_geometry()
    local x, y = self:get_x(), self:get_y()
    local left, top = edge(x), edge(y)
    return left, top, edge(x + self:get_width()) - left, edge(y + self:get_height()) - top
  end

  function Container:reposition(skipChildren)
    local x, y, width, height = self:pixel_geometry()
    moveWindow(self.name, x, y)
    resizeWindow(self.name, width, height)
    if not skipChildren then
      for _, child in pairs(self.windowList) do
        child:reposition()
      end
    end
  end

  function Container:set_constraints(cons)
    place(self, cons or self, self.container)
    self:reposition(true)
    for _, child in pairs(self.windowList) do
      child:set_constraints(child)
    end
  end

  function Container:move(x, y)
    self.x, self.y = x or self.x, y or self.y
    self:set_constraints(self)
  end

  function Container:resize(width, height)
    self.width, self.height = width or self.width, height or self.height
    self:set_constraints(self)
  end

  function Container:setFontSize(size)
    if type(size) ~= "number" then
      complain("setFontSize: fontSize must be a number")
    end
    self.fontSize = size
    self:set_constraints()
  end

  function Container:hide(auto)
    if not (self.hidden or self.auto_hidden) then
      self:hide_impl()
    end
    if auto then
      self.auto_hidden = true
    else
      self.hidden = true
    end
    for _, child in pairs(self.windowList) do
      child:hide(true)
    end
  end

  function Container:hide_impl()
    hideWindow(self.name)
  end

  -- Inside a hidden container nothing shows. It is remembered, and shows when the container does.
  function Container:show(auto)
    if self.container.hidden or self.container.auto_hidden then
      if not auto then
        self.hidden = false
      end
      return false
    end
    if auto then
      self.auto_hidden = false
    else
      self.hidden = false
    end
    if not self.hidden and not self.auto_hidden then
      self:show_impl()
    end
    for _, child in pairs(self.windowList) do
      child:show(true)
    end
  end

  function Container:show_impl()
    showWindow(self.name)
  end

  local function reorder(self, last)
    local names = self.container.windows
    table.remove(names, table.index_of(names, self.name))
    table.insert(names, last and #names + 1 or 1, self.name)
  end

  -- Raising or lowering a plain container moves nothing on screen. Use raiseAll or lowerAll for that.
  function Container:raise(changeOrder)
    raiseWindow(self.name)
    if changeOrder ~= false then
      reorder(self, true)
    end
  end

  function Container:lower(changeOrder)
    lowerWindow(self.name)
    if changeOrder ~= false then
      reorder(self, false)
    end
  end

  function Container:raiseAll()
    local function raiseChildren(inside)
      for _, name in ipairs(inside.windows) do
        inside.windowList[name]:raise(false)
        raiseChildren(inside.windowList[name])
      end
    end
    self:raise()
    raiseChildren(self)
  end

  function Container:lowerAll()
    local all = {}
    local function collect(inside)
      for _, name in ipairs(inside.windows) do
        all[#all + 1] = inside.windowList[name]
        collect(inside.windowList[name])
      end
    end
    collect(self)
    for i = #all, 1, -1 do
      all[i]:lower(false)
    end
    self:lower()
  end

  function Container:delete()
    self.defer_updates = true
    local children = {}
    for _, child in pairs(self.windowList) do
      children[#children + 1] = child
    end
    for _, child in ipairs(children) do
      child:delete()
    end
    self.windowList, self.windows = {}, {}
    self.container:remove(self)
    if self.type_delete then
      self:type_delete()
    else
      world.widgets[self.name] = nil
    end
  end

  -- ---- Rows and columns -------------------------------------------------------------------------------------

  local function newBox(class, kind, along)
    local box = newClass(class, Container, kind)
    local across = along == "width" and "height" or "width"
    local policy = { width = "h_policy", height = "v_policy" }
    local stretch = { width = "h_stretch_factor", height = "v_stretch_factor" }

    function box:organize()
      local whole, other = self["get_" .. along](), self["get_" .. across]()
      local free, parts = whole, 0
      for _, child in pairs(self.windowList) do
        if child[policy[along]] == Geyser.Fixed then
          free = free - child["get_" .. along]()
        else
          parts = parts + child[stretch[along]]
        end
      end
      -- With one child or none, Geyser gives the whole length whatever the policy.
      local share = #self.windows <= 1 and whole or parts == 0 and 0 or free / parts
      share = share <= 0 and 1 or share
      whole = whole <= 0 and (#self.windows > 0 and #self.windows or 1) or whole
      other = other <= 0 and 0.9 or other
      self.contains_fixed = false
      local start = 0
      for _, name in ipairs(self.windows) do
        local child = self.windowList[name]
        if child.h_policy == Geyser.Fixed or child.v_policy == Geyser.Fixed then
          self.contains_fixed = true
        end
        local length = child["get_" .. along]() / whole * 100
        if along == "width" then
          child:move(start .. "%", "0%")
        else
          child:move("0%", start .. "%")
          -- A negative height depends on the place, and only the column measures it after the move.
          length = child:get_height() / whole * 100
        end
        for _, side in ipairs({ "width", "height" }) do
          if child[policy[side]] == Geyser.Dynamic then
            local size = 100
            if side == along then
              length = share / whole * 100 * child[stretch[along]]
              size = length
            end
            if child[side] ~= size .. "%" then
              child[side] = size .. "%"
              child:resize()
            end
          end
        end
        start = start + length
      end
    end

    local function organizeUnlessDeferred(self)
      if self.defer_updates then
        self.pending_organize = true
      else
        self:organize()
      end
    end

    function box:add(window, cons)
      Geyser.add(self, window, cons)
      organizeUnlessDeferred(self)
    end

    function box:add2(window, cons)
      Geyser.add2(self, window, cons)
      organizeUnlessDeferred(self)
    end

    function box:remove(window)
      Geyser.remove(self, window)
      organizeUnlessDeferred(self)
    end

    function box:reposition(skipChildren)
      Container.reposition(self, skipChildren)
      if self.contains_fixed or self.pending_organize and not self.defer_updates then
        self:organize()
        self.pending_organize = nil
      end
    end
  end
  newBox("HBox", "hbox", "width")
  newBox("VBox", "VBox", "height")

  -- ---- Windows: whatever has colors and text ----------------------------------------------------------------

  local Window = newClass("Window", Container, "window")
  Window.message, Window.fgColor, Window.bgColor, Window.color = "", "white", "black", "#202020"
  Window.new = nil

  function Window:setColor(r, g, b, a)
    setBackgroundColor(self.name, Geyser.Color.parse(r, g, b, a))
  end

  function Window:setFgColor(r, g, b)
    local red, green, blue = Geyser.Color.parse(r, g, b)
    setFgColor(self.name, red, green, blue)
  end

  function Window:setBgColor(r, g, b)
    local red, green, blue = Geyser.Color.parse(r, g, b)
    setBgColor(self.name, red, green, blue)
  end

  local function applyColors(self)
    self:setFgColor(self.fgColor)
    self:setBgColor(self.bgColor)
    self:setColor(self.color)
  end

  local function hideIfHidden(self)
    if self.hidden or self.auto_hidden then
      hideWindow(self.name)
    end
  end

  -- ---- Labels -----------------------------------------------------------------------------------------------

  local Label = newClass("Label", Window, "label")
  Label.format, Label.font, Label.fillBg = "", "", 1

  -- option, its arguments' option, the method that takes both
  local callbacks = {
    { "clickCallback", "clickArgs", "setClickCallback", "setLabelClickCallback" },
    { "doubleClickCallback", "doubleClickArgs", "setDoubleClickCallback", "setLabelDoubleClickCallback" },
    { "releaseCallback", "releaseArgs", "setReleaseCallback", "setLabelReleaseCallback" },
    { "moveCallback", "moveArgs", "setMoveCallback", "setLabelMoveCallback" },
    { "wheelCallback", "wheelArgs", "setWheelCallback", "setLabelWheelCallback" },
    { "onEnter", "onEnterArgs", "setOnEnter", "setLabelOnEnter" },
    { "onLeave", "onLeaveArgs", "setOnLeave", "setLabelOnLeave" },
  }

  for _, callback in ipairs(callbacks) do
    local option, argsOption, method, setter = unpack(callback)
    Label[method] = function(self, func, ...)
      _G[setter](self.name, func, ...)
      self[option], self[argsOption] = func, { ... }
    end
  end

  function Label:draw(cons)
    local x, y, width, height = self:pixel_geometry()
    createLabel(self.windowname, self.name, x, y, width, height, self.fillBg)
    hideIfHidden(self)
    self:processFormatString(self.format)
    self:setBgColor(self.bgColor)
    self:setColor(self.color)
    if cons.font then
      self:setFont(cons.font)
    else
      self:echo()
    end
    for _, callback in ipairs(callbacks) do
      local option, argsOption, method = unpack(callback)
      if self[option] then
        local args = self[argsOption]
        self[method](self, self[option], unpack(type(args) == "table" and args or { args }))
      end
    end
    if self.toolTip then
      self:setToolTip(self.toolTip, self.toolTipDuration)
    end
    if cons.accessibleName then
      self:setAccessibleName(cons.accessibleName)
    end
    if cons.accessibleRole then
      self:setAccessibleRole(cons.accessibleRole)
    end
    if cons.liveRegion then
      self:setLiveRegion(cons.liveRegion)
    end
  end

  function Label:processFormatString(format)
    if type(format) ~= "string" then
      complain("format as string expected, got " .. type(format))
    end
    self.format = format
    self.fontSize = tonumber(format:match("%d+")) or self.fontSize
    self.formatTable = {
      bold = format:find("b") ~= nil, italics = format:find("i") ~= nil, underline = format:find("u") ~= nil,
      strikethrough = format:find("s") ~= nil, fontSize = self.fontSize,
      alignment = format:find("c") and "center" or format:find("l") and "left" or format:find("r") and "right" or "",
    }
  end

  -- The text goes inside a <div> with a color and a size of its own. They win over the style sheet, so a label
  -- that takes its color from one needs the color "nocolor". world.widgets keeps the bare message as well.
  function Label:echo(message, color, format)
    message = message or self.message
    if type(message) ~= "string" and type(message) ~= "number" then
      complain("echo: text expected, got " .. type(message))
    end
    self.message = message
    self.fgColor = color or self.fgColor
    if format then
      self:processFormatString(format)
    end
    local look = self.formatTable
    local open, close = "", ""
    for _, tag in ipairs({ { "bold", "b" }, { "italics", "i" }, { "underline", "u" }, { "strikethrough", "s" } }) do
      if look[tag[1]] then
        open, close = "<" .. tag[2] .. ">" .. open, close .. "</" .. tag[2] .. ">"
      end
    end
    if self.font ~= "" then
      open, close = string.format('<font face ="%s">', self.font) .. open, close .. "</font>"
    end
    echo(self.name, string.format('<div %s style="%sfont-size: %spt; ">%s%s%s</div>',
      look.alignment ~= "" and string.format('align="%s"', look.alignment) or "",
      self.fgColor ~= "nocolor" and "color: " .. Geyser.Color.hex(self.fgColor) .. "; " or "",
      tostring(look.fontSize), open, message, close))
    world.widgets[self.name].message = message
  end

  function Label:rawEcho(message)
    echo(self.name, message)
    world.widgets[self.name].message = message
  end

  for _, method in ipairs({ "cecho", "decho", "hecho" }) do
    Label[method] = function()
      complain("Geyser.Label:" .. method .. " has no stand-in")
    end
  end

  function Label:clear()
    self.message = ""
    self:rawEcho("")
  end

  function Label:setFgColor(color)
    self:echo(nil, color)
  end

  function Label:setFormat(format)
    self:echo(nil, nil, format)
  end

  function Label:setFont(font)
    if type(font) ~= "string" then
      complain("setFont: font must be a string, got " .. type(font))
    end
    if font ~= "" then
      setFont(self.name, font)
    end
    self.font = font
    self:echo()
    return true
  end

  function Label:setFontSize(size)
    self.fontSize = tonumber(size) or complain("fontSize as number expected, got " .. type(size))
    self.formatTable.fontSize = self.fontSize
    self.format = self.format:gsub("%d", "") .. self.fontSize
    self:echo()
  end

  function Label:setAlignment(alignment)
    local letter = ({ c = "c", center = "c", l = "l", left = "l", r = "r", right = "r", [""] = "" })[alignment]
      or complain("invalid alignment '" .. tostring(alignment) .. "'")
    self:echo(nil, nil, self.format:gsub("[clr]", "") .. letter)
  end

  for method, letter in pairs({ setBold = "b", setItalics = "i", setUnderline = "u", setStrikethrough = "s" }) do
    Label[method] = function(self, on)
      self:echo(nil, nil, self.format:gsub(letter, "") .. (on and letter or ""))
    end
  end

  function Label:setStyleSheet(css)
    css = css or self.stylesheet
    setLabelStyleSheet(self.name, css)
    self.stylesheet = css
  end

  function Label:setToolTip(text, duration)
    duration = duration or 10
    setLabelToolTip(self.name, text, duration)
    self.toolTip, self.toolTipDuration = text, duration
  end

  function Label:resetToolTip()
    resetLabelToolTip(self.name)
    self.toolTip, self.toolTipDuration = nil, nil
  end

  function Label:setAccessibleName(name)
    self.accessibleName = name
    return setLabelAccessibleName(self.name, name)
  end

  function Label:setAccessibleRole(role)
    self.accessibleRole = role
    return setLabelAccessibleRole(self.name, role)
  end

  function Label:setLiveRegion(mode)
    self.liveRegion = mode
    return setLabelLiveRegion(self.name, mode)
  end

  function Label:setCursor(shape)
    self.cursorShape = shape
    return setLabelCursor(self.name, shape)
  end

  function Label:resetCursor()
    self.cursorShape = nil
    resetLabelCursor(self.name)
  end

  function Label:setMovie(path)
    return setMovie(self.name, path)
  end

  function Label:startMovie()
    return startMovie(self.name)
  end

  function Label:pauseMovie()
    return pauseMovie(self.name)
  end

  function Label:setBackgroundImage(path)
    return setBackgroundImage(self.name, path)
  end

  function Label:resetBackgroundImage()
    return resetBackgroundImage(self.name)
  end

  function Label:setSvgTint(r, g, b)
    local red, green, blue = Geyser.Color.parse(r, g, b)
    return setSvgTint(self.name, red, green, blue)
  end

  function Label:resetSvgTint()
    return resetSvgTint(self.name)
  end

  function Label:enableClickthrough()
    enableClickthrough(self.name)
  end

  function Label:disableClickthrough()
    disableClickthrough(self.name)
  end

  function Label:type_delete()
    deleteLabel(self.name)
  end

  -- ---- Gauges: a container with three labels ----------------------------------------------------------------

  local Gauge = newClass("Gauge", Container, "gauge")
  Gauge.value, Gauge.color, Gauge.strict, Gauge.orientation = 100, "#808080", false, "horizontal"

  -- How many pixels a style sheet's margin, border and padding take on each side.
  local function spacing(css)
    local total = { top = 0, right = 0, bottom = 0, left = 0 }
    css = ";" .. (css or ""):gsub("/%*.-%*/", ""):lower()
    local function read(property)
      return css:match("[;{%s]" .. property:gsub("%-", "%%-") .. "%s*:%s*([^;}]+)")
    end
    local function first(value)
      return value and tonumber(value:match("%f[%w%.]([%d%.]+)p?x?%f[^%w%.]"))
    end
    for _, property in ipairs({ "margin", "border", "padding" }) do
      local suffix = property == "border" and "-width" or ""
      local all = {}
      for number in (read(property .. suffix) or ""):gmatch("[%d%.]+") do
        all[#all + 1] = tonumber(number)
      end
      local base = property == "border" and first(read("border")) or 0
      local top = all[1] or base
      local right = all[2] or top
      local sizes = { top = top, right = right, bottom = all[3] or top, left = all[4] or right }
      for side in pairs(total) do
        total[side] = total[side] + (first(read(property .. "-" .. side)) or first(read(property .. "-" .. side .. suffix)) or sizes[side])
      end
    end
    return total
  end

  function Gauge:new(cons, container)
    local me = build(self, "gauge", cons, container)
    local function part(suffix, color, fill)
      local options = {}
      for key, value in pairs(cons or {}) do
        options[key] = value
      end
      options.name, options.type, options.message = me.name .. suffix, nil, nil
      options.x, options.y, options.width, options.height = 0, 0, "100%", "100%"
      options.hidden, options.auto_hidden, options.color, options.fillBg = nil, nil, color, fill
      return Label:new(options, me)
    end
    local r, g, b = Geyser.Color.parse(me.color)
    me.back = part("_back", Geyser.Color.hexa(r, g, b, 100))
    me.front = part("_front", me.color)
    me.text = part("_text", "#00000000", 0)
    if me.message then
      me:echo(me.message)
    end
    return me
  end

  function Gauge:setValue(now, most, text)
    if type(now) ~= "number" or most ~= nil and type(most) ~= "number" then
      complain("Geyser.Gauge:setValue: numbers expected, got " .. type(now) .. " and " .. type(most))
    end
    if most and most <= 0 then
      return nil, "Geyser.Gauge:setValue: maxValue must be a positive number - gauge '" .. self.name .. "' was left as it was"
    end
    self.value = math.max(now, 0) / (most or 100) * 100
    if self.strict then
      self.value = math.min(self.value, 100)
    end
    local gap, back, front = spacing(self.backCSS), self.back, self.front
    local part = self.value / 100
    local function wide() return back.get_width() - gap.left - gap.right end
    local function high() return back.get_height() - gap.top - gap.bottom end
    front.x = function() return gap.left + (self.orientation == "goofy" and wide() * (1 - part) or 0) end
    front.y = function() return gap.top + (self.orientation == "vertical" and high() * (1 - part) or 0) end
    local across = self.orientation == "horizontal" or self.orientation == "goofy"
    front.width = function() return wide() * (across and part or 1) end
    front.height = function() return high() * (across and 1 or part) end
    front:set_constraints(front)
    if text then
      self.text:echo(text)
    end
    return true
  end

  function Gauge:setStyleSheet(css, back, text)
    self.frontCSS, self.backCSS, self.textCSS = css, back or css, text
    self.back:setStyleSheet(self.backCSS)
    self.front:setStyleSheet(css and css:gsub("%s*%f[%w%-]margin[^;{}%*]*;?", "") or nil)
    if text then
      self.text:setStyleSheet(text)
    end
    self:setValue(self.value)
  end

  function Gauge:setColor(r, g, b, text)
    r, g, b = Geyser.Color.parse(r, g, b)
    self.front:setColor(r, g, b)
    self.back:setColor(r, g, b, 100)
    if text then
      self.text:echo(text)
    end
  end

  function Gauge:setText(text)
    if text then
      self.text:echo(text)
    end
  end

  function Gauge:echo(...)
    self.text:echo(...)
  end

  function Gauge:setToolTip(text, duration)
    self.text:setToolTip(text, duration or 0)
  end

  function Gauge:resetToolTip()
    self.text:resetToolTip()
  end

  for _, method in ipairs({ "setFormat", "setFontSize", "setAlignment", "setBold", "setFgColor" }) do
    Gauge[method] = function(self, value)
      self.text[method](self.text, value)
    end
  end

  for _, method in ipairs({ "enableClickthrough", "disableClickthrough" }) do
    Gauge[method] = function(self)
      for _, part in ipairs({ "back", "front", "text" }) do
        self[part][method](self[part])
      end
    end
  end

  -- ---- Windows of their own -----------------------------------------------------------------------------------

  -- Only floating ones, without the console that the real one has in it. As in Geyser, a container with "Container"
  -- after its name stands for the window's whole inside.
  Geyser.UserWindow = setmetatable({}, { __index = Container })
  Geyser.UserWindow.__index = Geyser.UserWindow

  function Geyser.UserWindow:new(cons)
    local name = cons.name
    openUserWindow(name, cons.restoreLayout or false, cons.autoDock ~= false, cons.docked and "right" or "floating")
    moveWindow(name, cons.x or 10, cons.y or 140)
    resizeWindow(name, cons.width or 435, cons.height or 375)
    setUserWindowTitle(name, cons.titleText or "")
    local root = { name = name .. "Container", type = "userwindow", windowname = name, windowList = {}, windows = {},
      container = Geyser, hidden = false, auto_hidden = false }
    function root.get_x() return 0 end
    function root.get_y() return 0 end
    function root.get_width() return (getUserWindowSize(name)) end
    function root.get_height() return (select(2, getUserWindowSize(name))) end
    setmetatable(root, Container)
    function root:reposition()
      for _, child in pairs(self.windowList) do
        child:reposition()
      end
    end
    Geyser.windowList[root.name] = root
    Geyser.windows[#Geyser.windows + 1] = root.name

    local me = setmetatable({ name = name, type = "userwindow", windowname = name, windowList = {}, windows = {},
      container = root, rootContainer = root, hidden = false, auto_hidden = false, titleText = cons.titleText },
      Geyser.UserWindow)
    me.get_x, me.get_y, me.get_width, me.get_height = root.get_x, root.get_y, root.get_width, root.get_height
    root.windowList[name], root.windows[1] = me, name
    return me
  end

  -- It stays where it is: only what is in it follows.
  function Geyser.UserWindow:reposition()
    for _, child in pairs(self.windowList) do
      child:reposition()
    end
  end

  function Geyser.UserWindow:setTitle(text)
    self.titleText = text
    return setUserWindowTitle(self.name, text)
  end

  function Geyser.UserWindow:type_delete()
    deleteMiniConsole(self.name)
    Geyser.remove(Geyser, self.rootContainer)
  end

  -- ---- Small consoles ---------------------------------------------------------------------------------------

  local MiniConsole = newClass("MiniConsole", Window, "miniConsole")
  MiniConsole.wrapAt, MiniConsole.scrolling = 300, true

  function MiniConsole:draw(cons, container)
    createMiniConsole(self.windowname, self.name, self:pixel_geometry())
    hideIfHidden(self)
    applyColors(self)
    self:setFontSize(cons.fontSize or container and container.fontSize or 8)
    self[cons.scrollBar and "enableScrollBar" or "disableScrollBar"](self)
    self[cons.horizontalScrollBar and "enableHorizontalScrollBar" or "disableHorizontalScrollBar"](self)
    if cons.font then
      self:setFont(cons.font)
    end
    if cons.wrapAt == "auto" or cons.autoWrap then
      self:enableAutoWrap()
    elseif cons.wrapAt then
      self:setWrap(cons.wrapAt)
    end
    self[self.commandLine and "enableCommandLine" or "disableCommandLine"](self)
    self[self.scrolling and "enableScrolling" or "disableScrolling"](self)
  end

  function MiniConsole:reposition(skipChildren)
    Container.reposition(self, skipChildren)
    if self.autoWrap then
      self:resetAutoWrap()
    end
  end

  for _, method in ipairs({ "echo", "cecho", "decho" }) do
    MiniConsole[method] = function(self, message)
      self.message = message or self.message
      _G[method](self.name, self.message)
    end
  end

  for _, method in ipairs({ "echoLink", "cechoLink", "dechoLink" }) do
    MiniConsole[method] = function(self, ...)
      _G[method](self.name, ...)
    end
  end

  for _, method in ipairs({ "enableScrolling", "disableScrolling", "enableCommandLine", "disableCommandLine",
    "enableHorizontalScrollBar", "disableHorizontalScrollBar" }) do
    MiniConsole[method] = function(self)
      _G[method](self.name)
    end
  end

  function MiniConsole:clear()
    clearWindow(self.name)
  end

  function MiniConsole:setFontSize(size)
    Container.setFontSize(self, size)
    setMiniConsoleFontSize(self.name, size)
    if self.autoWrap then
      self:resetAutoWrap()
    end
  end

  function MiniConsole:getFontSize()
    return getFontSize(self.name)
  end

  function MiniConsole:setFont(font)
    local done, problem = setFont(self.name, font)
    if not done then
      return nil, problem
    end
    self.font = font
    if self.autoWrap then
      self:resetAutoWrap()
    end
    return true
  end

  function MiniConsole:getFont()
    return getFont(self.name)
  end

  function MiniConsole:calcFontSize()
    return calcFontSize(self.name)
  end

  function MiniConsole:getColumnCount()
    return getColumnCount(self.name)
  end

  function MiniConsole:setBufferSize(lines, batch)
    setConsoleBufferSize(self.name, lines, batch)
  end

  function MiniConsole:setBackgroundImage(path)
    return setBackgroundImage(self.name, path)
  end

  function MiniConsole:enableScrollBar()
    enableScrollBar(self.name)
    self.scrollBar = true
    self:resetAutoWrap()
  end

  function MiniConsole:disableScrollBar()
    disableScrollBar(self.name)
    self.scrollBar = false
    self:resetAutoWrap()
  end

  function MiniConsole:setWrap(columns)
    if self.autoWrap then
      return nil, "autoWrap is enabled in this MiniConsole and that overrides manual wrapping"
    end
    self.wrapAt = columns or self.wrapAt
    return setWindowWrap(self.name, self.wrapAt)
  end

  function MiniConsole:enableAutoWrap()
    self.autoWrap = true
    self:resetAutoWrap()
  end

  function MiniConsole:disableAutoWrap()
    self.autoWrap = false
  end

  function MiniConsole:resetAutoWrap()
    if not self.autoWrap then
      return nil, "Autowrap is not enabled for " .. self.name
    end
    local width = self.get_width() - (self.scrollBar and 15 or 0)
    self.wrapAt = math.max(1, math.floor(width / (calcFontSize(self.name))))
    setWindowWrap(self.name, self.wrapAt)
  end

  function MiniConsole:type_delete()
    deleteMiniConsole(self.name)
  end

  -- ---- The rest ---------------------------------------------------------------------------------------------

  -- What is inside a scroll box counts from the box's own corner, not the window's.
  local ScrollBox = newClass("ScrollBox", Window, "scrollBox")

  local function frame(self)
    local get_x, get_y, get_width, get_height = self.get_x, self.get_y, self.get_width, self.get_height
    self.get_x = function() return 0 end
    self.get_y = function() return 0 end
    self.get_width = function() return edge(get_x() + get_width()) - edge(get_x()) end
    self.get_height = function() return edge(get_y() + get_height()) - edge(get_y()) end
  end

  function ScrollBox:draw()
    createScrollBox(self.windowname, self.name, self:pixel_geometry())
    hideIfHidden(self)
    self.windowname = self.name
    frame(self)
  end

  function ScrollBox:reposition(skipChildren)
    place(self, self, self.container)
    local x, y, width, height = self:pixel_geometry()
    moveWindow(self.name, x, y)
    resizeWindow(self.name, width, height)
    frame(self)
    if not skipChildren then
      for _, child in pairs(self.windowList) do
        child:reposition()
      end
    end
  end

  function ScrollBox:type_delete()
    deleteScrollBox(self.name)
  end

  local CommandLine = newClass("CommandLine", Window, "commandLine")

  function CommandLine:draw()
    createCommandLine(self.windowname, self.name, self:pixel_geometry())
    if self.stylesheet then
      self:setStyleSheet()
    end
    hideIfHidden(self)
  end

  function CommandLine:clear()
    clearCmdLine(self.name)
  end

  function CommandLine:print(text)
    printCmdLine(self.name, text)
  end

  function CommandLine:append(text)
    appendCmdLine(self.name, text)
  end

  function CommandLine:getText()
    return getCmdLine(self.name)
  end

  function CommandLine:setStyleSheet(css)
    self.stylesheet = css or self.stylesheet
    setCmdLineStyleSheet(self.name, self.stylesheet)
  end

  function CommandLine:setAction(func, ...)
    setCmdLineAction(self.name, func, ...)
  end

  function CommandLine:resetAction()
    resetCmdLineAction(self.name)
  end

  function CommandLine:type_delete()
    deleteCommandLine(self.name)
  end

  -- The map inside the main window. While it is hidden, move, resize and reposition do nothing to it, and
  -- deleting it leaves the map on screen: hide it first.
  local Mapper = newClass("Mapper", Window, "mapper")

  function Mapper:draw()
    if self.embedded == false or self.dockPosition then
      complain("Geyser.Mapper: the stand-in has only the embedded map")
    end
    self.embedded = true
    createMapper(self.windowname, self:pixel_geometry())
    world.mapOwner = self.name
    if self.hidden or self.auto_hidden then
      self:hide_impl()
    end
    applyColors(self)
  end

  function Mapper:setFgColor() end
  function Mapper:setBgColor() end
  function Mapper:setColor() end

  function Mapper:reposition()
    if not (self.hidden or self.auto_hidden) then
      createMapper(self.windowname, self:pixel_geometry())
    end
  end

  function Mapper:move(x, y)
    if not (self.hidden or self.auto_hidden) then
      Container.move(self, x, y)
    end
  end

  function Mapper:resize(width, height)
    if not (self.hidden or self.auto_hidden) then
      Container.resize(self, width, height)
    end
  end

  function Mapper:hide_impl()
    createMapper(self.windowname, self:get_x(), self:get_y(), 0, 0)
  end

  function Mapper:show_impl()
    createMapper(self.windowname, self:pixel_geometry())
  end

  function Mapper:raise()
    raiseWindow("mapper")
  end

  function Mapper:lower()
    lowerWindow("mapper")
  end

  function Mapper:type_delete()
    closeMapWidget()
    world.mapOwner = nil
  end
end
