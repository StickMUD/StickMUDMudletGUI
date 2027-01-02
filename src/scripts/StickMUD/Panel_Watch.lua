StickMUD.watch = StickMUD.watch or { handlers = {} }

local watch = StickMUD.watch
local bus, panels, parts, settings = StickMUD.bus, StickMUD.panels, StickMUD.parts, StickMUD.settings
local theater, video = StickMUD.theater, StickMUD.video

-- Two kinds of videos play here. One of StickMUD's own, of Core Video, has controls. Any other that the game asks for is
-- Mudlet's to play, and no script can pause it. Mudlet looks for a label with the name that the game sends as the video's key.
local key = "GUI.GameVideoLabel"
-- Above the video, so that a moment lies over the tabs and this line, not over the video. Mudlet draws a video over
-- every other widget.
local lineHeight = 34

local panel = { id = "watch", title = "Watch", icon = "play", guest = true }

function watch.playing()
  return watch.name ~= nil or video.current ~= nil and not theater.isOpen()
end

function panel.available()
  return watch.playing()
end

-- The panel to come back to.
local function before()
  return panels.chosen(panels.slotOf("watch"))
end

-- The button that shows the other panel, or nil.
local function wayBack()
  local id = before()
  if id then
    local text = "Show the " .. panels.defs[id].title:lower()
    return text, text .. ". The sound goes on until the video ends."
  end
end

local function goBack()
  local id = before()
  if id then
    panels.open(id)
  end
end

local function smaller()
  settings.set("largeVideo", false)
  theater.shut()
  panels.show("watch")
end

local function larger()
  settings.set("largeVideo", true)
  theater.open(watch.screen, smaller)
  panels.leave("watch")
end

-- The X on it stops our own video, as the X of its window does. Any other goes on, as no script can stop only that.
function panel.closed()
  if video.current and not theater.isOpen() then
    video.close()
  end
end

function panel:build(box)
  self.line = parts.label(box, "line", { 0, 0, "100%", lineHeight }, "raised")
  self.words = parts.label(box, "words", { 12, 0, 10, lineHeight }, "heading")
  self.stage = parts.label(box, "stage", { 0, lineHeight, 10, 10 }, "sunk")
  self.back = parts.button(box, { 0, 3, 100, 28 }, { id = "back", text = "Show the map", onClick = goBack })
  self.player = parts.player(box, { top = lineHeight, back = wayBack, onBack = goBack, onSize = larger })
end

local function stageHeight(self)
  return math.max(math.min(self.h - lineHeight, math.floor(self.w * 10 / 16)), 1)
end

function panel:draw()
  local ours = video.current ~= nil
  parts.shown(self.player, ours)
  parts.shown(self.line, not ours)
  parts.shown(self.stage, not ours)
  if ours then
    parts.shown(self.back, false)
    parts.shown(self.words, false)
    self.player.draw(self.w, self.h)
    return
  end
  parts.place(self.stage, 0, lineHeight, self.w, stageHeight(self))
  local text, tip = wayBack()
  local right = self.w - 6
  parts.shown(self.back, text ~= nil)
  if text then
    local wide = parts.width(parts.escape(text), 14) + 28
    right = right - wide
    parts.place(self.back, right, 3, wide, 28)
    self.back.setText(text, tip)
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

-- Puts a video's label where the picture is, or hides it with nil. A popup would open behind it, so it hides for one; it
-- plays on meanwhile.
local function follow(label, at)
  if at then
    at = { x = panel.box:get_x() + at.x, y = panel.box:get_y() + at.y, w = at.w, h = at.h }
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

-- Where the picture of our own video is in the panel, or nil while there is none.
local function pictureAt(w, h)
  return video.current and video.mode ~= "ended" and video.mode ~= "failed" and parts.playerStage(w, h, lineHeight) or nil
end

local function followBoth()
  if not watch.label then
    return
  end
  local seen = panels.isVisible("watch") and panel.box ~= nil
  follow(watch.label, seen and not video.current and { x = 0, y = lineHeight, w = panel.w, h = stageHeight(panel) } or nil)
  if not theater.isOpen() then
    follow(watch.screen, seen and pictureAt(panel.w, panel.h) or nil)
  end
end

-- Mudlet shows the label when it is asked for a video, a moment before the video plays or fails. Until then it is a
-- dot outside the window.
local function rest()
  parts.shown(watch.label, false)
  parts.place(watch.label, "0%-10", 0, 1, 1)
end

local function stay()
  if watch.ending then
    killTimer(watch.ending)
    watch.ending = nil
  end
end

-- Mudlet shows the label whenever a video is asked for, also for one that fails, and Geyser does not know.
local function keepHidden(label)
  if label.hidden then
    hideWindow(label.name)
  end
end

-- What one of StickMUD's own videos did, or what the player did to it.
local function changed()
  if not watch.screen then
    return
  elseif video.current ~= watch.ours then
    watch.ours = video.current
    if not video.current then
      theater.shut()
      panels.leave("watch")
    else
      -- The newer of two videos wins.
      if watch.name then
        stay()
        watch.name = nil
        watch.silence()
      end
      if theater.isOpen() then
        panels.leave("watch")
      elseif settings.get("largeVideo") then
        theater.open(watch.screen, smaller)
        panels.leave("watch")
      else
        panels.show("watch")
      end
    end
  elseif video.mode == "ended" and not theater.isOpen() and not panels.isVisible("watch") then
    video.close()
    return
  end
  if theater.isOpen() then
    theater.draw()
    return
  end
  followBoth()
  keepHidden(watch.screen)
  panels.refresh("watch")
end

local function tick()
  if theater.isOpen() then
    theater.tick()
  elseif panels.isVisible("watch") and panel.player and video.current then
    panel.player.tick()
  end
end

local function started(_, name, _, kind, forKey)
  if kind ~= "video" or forKey ~= key then
    return
  end
  stay()
  video.close()
  if watch.name ~= name then
    watch.name = name
    panels.show("watch")
  end
  keepHidden(watch.label)
end

local function over()
  watch.ending = nil
  watch.name = nil
  if not video.current then
    panels.leave("watch")
  end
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
  keepHidden(watch.label)
end

-- Mudlet 5.1.2 has one way to end a video that the game started: it ends all sounds as well, and deletes the files that
-- the game's media were loaded into. So the files step aside for it. Where they cannot, the video plays on unseen.
function watch.silence()
  local media = getMudletHomeDir() .. "/media"
  local aside = io.exists(media) and media .. ".kept"
  if aside and not os.rename(media, aside) then
    return
  end
  purgeMediaCache()
  if aside then
    os.remove(media)
    os.rename(aside, media)
  end
end

function watch.start()
  watch.stop()
  -- Mudlet may have ended while the media folder was aside.
  local media = getMudletHomeDir() .. "/media"
  if not io.exists(media) then
    os.rename(media .. ".kept", media)
  end
  watch.box = parts.container("sm_video", Geyser, { 0, 0, "100%", "100%" })
  watch.label = Geyser.Label:new({ name = key, x = 0, y = 0, width = 1, height = 1 }, watch.box)
  parts.style(watch.label, "sunk")
  watch.screen = Geyser.Label:new({ name = StickMUD.video.key, x = 0, y = 0, width = 1, height = 1, hidden = true },
    watch.box)
  parts.style(watch.screen, "sunk")
  rest()
  for event, fn in pairs({ sysMediaStarted = started, sysMediaFinished = finished }) do
    watch.handlers[event] = registerAnonymousEventHandler(event, fn)
  end
  bus.on("panels", "watch", followBoth)
  bus.on("popup", "watch", followBoth)
  bus.on("video", "watch", changed)
  bus.on("videoTime", "watch", tick)
end

function watch.stop()
  stay()
  for event, id in pairs(watch.handlers) do
    killAnonymousEventHandler(id)
    watch.handlers[event] = nil
  end
  bus.off("watch")
  theater.stop()
  if watch.name then
    watch.silence()
  end
  watch.name, watch.label, watch.screen, watch.ours = nil, nil, nil, nil
end

panels.register(panel)
