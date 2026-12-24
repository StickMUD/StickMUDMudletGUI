StickMUD.watch = StickMUD.watch or { handlers = {} }

local watch = StickMUD.watch
local bus, drawer, panels, parts = StickMUD.bus, StickMUD.drawer, StickMUD.panels, StickMUD.parts

-- Mudlet looks for a label with the name that the game sends as the video's key.
local key = "GUI.GameVideoLabel"
-- Above the video, so that a moment lies over the tabs and this line, not over the video. Mudlet draws a video over
-- every other widget.
local lineHeight = 34

local panel = { id = "watch", title = "Watch", icon = "play" }

function watch.playing()
  return watch.name ~= nil
end

function panel.available()
  return watch.playing()
end

-- The panel to come back to: the one that was in front, else the first of the others in the same place.
local function before()
  local ids = panels.inSlot(panels.slotOf("watch"))
  if watch.before and table.contains(ids, watch.before) then
    return watch.before
  end
  for _, id in ipairs(ids) do
    if id ~= "watch" then
      return id
    end
  end
end

function panel:build(box)
  parts.label(box, "line", { 0, 0, "100%", lineHeight }, "raised")
  self.words = parts.label(box, "words", { 12, 0, 10, lineHeight }, "heading")
  self.stage = parts.label(box, "stage", { 0, lineHeight, 10, 10 }, "sunk")
  self.back = parts.button(box, { 0, 3, 100, 28 }, { id = "back", text = "Show the map", onClick = function()
    local id = before()
    if id then
      panels.open(id)
    end
  end })
end

local function stageHeight(self)
  return math.max(math.min(self.h - lineHeight, math.floor(self.w * 10 / 16)), 1)
end

function panel:draw()
  parts.place(self.stage, 0, lineHeight, self.w, stageHeight(self))
  local id = before()
  local right = self.w - 6
  parts.shown(self.back, id ~= nil)
  if id then
    local text = "Show the " .. panels.defs[id].title:lower()
    local wide = parts.width(parts.escape(text), 14) + 28
    right = right - wide
    parts.place(self.back, right, 3, wide, 28)
    self.back.setText(text, text .. ". The sound goes on until the video ends.")
  end
  local words = "Now playing"
  local fits = parts.width(words, 20, "heading") <= right - 20
  parts.shown(self.words, fits)
  if fits then
    parts.place(self.words, 12, 0, right - 20, lineHeight)
    parts.write(self.words, words, 20)
  end
end

local function covers(a, b)
  return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

-- Puts the video where its panel is. A popup would open behind it, so it hides for one; it plays on meanwhile.
local function follow()
  local label = watch.label
  if not label then
    return
  end
  local at
  if panels.isVisible("watch") and panel.box then
    at = { x = panel.box:get_x(), y = panel.box:get_y() + lineHeight, w = panel.w, h = stageHeight(panel) }
    local popup = parts.popupAt()
    at = not (popup and covers(at, popup)) and at or nil
  end
  if at then
    parts.place(label, at.x, at.y, at.w, at.h)
    if label.hidden then
      parts.shown(label, true)
      label:raise()
      parts.raisePopup()
    end
  else
    parts.shown(label, false)
  end
end

-- Mudlet shows the label when it is asked for a video, a moment before the video plays or fails. Until then it is a
-- dot outside the window.
local function rest()
  parts.shown(watch.label, false)
  hideWindow(key)
  parts.place(watch.label, "0%-10", 0, 1, 1)
end

local function stay()
  if watch.ending then
    killTimer(watch.ending)
    watch.ending = nil
  end
end

local function started(_, name, _, kind, forKey)
  if kind ~= "video" or forKey ~= key then
    return
  end
  stay()
  if watch.name == name then
    -- Mudlet shows the label when the game starts the same video over, and Geyser does not know.
    if watch.label.hidden then
      hideWindow(key)
    end
    return
  end
  if not watch.name then
    watch.drawer = drawer.id
  end
  local front = panels.front(panels.slotOf("watch"))
  if front ~= "watch" then
    watch.before = front
  end
  watch.name = name
  panels.show("watch")
  if not panels.place("watch") and drawer.id ~= "watch" then
    drawer.id = "watch"
  end
  panels.arrange()
end

local function over()
  watch.ending = nil
  local inFront, back = panels.front(panels.slotOf("watch")) == "watch", before()
  watch.name = nil
  if drawer.id == "watch" then
    drawer.id = watch.drawer
  end
  if inFront and back then
    panels.show(back)
  end
  panels.arrange()
  watch.before, watch.drawer = nil, nil
  rest()
end

-- A video that repeats, or gives way to the next, ends and starts again at once. The map would flash up between.
local function finished(_, name, _, kind, forKey)
  if kind ~= "video" or forKey ~= key then
    return
  end
  if not watch.name then
    rest()
  elseif name == watch.name then
    stay()
    watch.ending = tempTimer(0.4, over)
  end
end

function watch.start()
  watch.stop()
  watch.box = parts.container("sm_video", Geyser, { 0, 0, "100%", "100%" })
  watch.label = Geyser.Label:new({ name = key, x = 0, y = 0, width = 1, height = 1 }, watch.box)
  parts.style(watch.label, "sunk")
  rest()
  for event, fn in pairs({ sysMediaStarted = started, sysMediaFinished = finished }) do
    watch.handlers[event] = registerAnonymousEventHandler(event, fn)
  end
  bus.on("panels", "watch", follow)
  bus.on("popup", "watch", follow)
end

function watch.stop()
  stay()
  for event, id in pairs(watch.handlers) do
    killAnonymousEventHandler(id)
    watch.handlers[event] = nil
  end
  bus.off("watch")
  watch.name, watch.before, watch.drawer, watch.label = nil, nil, nil, nil
end

panels.register(panel)
