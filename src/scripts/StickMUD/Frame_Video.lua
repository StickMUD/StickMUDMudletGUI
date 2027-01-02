StickMUD.theater = StickMUD.theater or {}

-- A window of its own for StickMUD's videos, which the player can make larger than the panel. The video moves with its
-- label, so it goes on from the same second.
local theater = StickMUD.theater
local parts, video = StickMUD.parts, StickMUD.video

local name, width, height = "sm_theater", 960, 620

function theater.isOpen()
  return theater.label ~= nil
end

function theater.draw()
  local w, h = getUserWindowSize(name)
  local title = video.current and video.current.title or "Video"
  if title ~= theater.title then
    theater.title = title
    theater.window:setTitle(title)
  end
  theater.player.draw(w, h)
  local shows = video.current ~= nil and video.mode ~= "ended" and video.mode ~= "failed"
  if shows then
    local at = parts.playerStage(w, h, 0)
    parts.place(theater.label, at.x, at.y, at.w, at.h)
  end
  parts.shown(theater.label, shows)
  if not shows then
    -- Mudlet shows it for each video that is asked for, and Geyser does not know.
    hideWindow(theater.label.name)
  end
end

local function make(onSize)
  local w, h = getMainWindowSize()
  local wide, high = math.min(width, w), math.min(height, h)
  theater.window = Geyser.UserWindow:new({ name = name, titleText = "Video", x = math.floor((w - wide) / 2),
    y = math.floor((h - high) / 2), width = wide, height = high, docked = false, autoDock = false,
    restoreLayout = false })
  theater.player = parts.player(theater.window, { top = 0, large = true, onSize = onSize })
  theater.resized = registerAnonymousEventHandler("sysUserWindowResizeEvent", function(_, _, _, which)
    if which == name and theater.isOpen() then
      theater.draw()
    end
  end)
end

local function move(label, place)
  label:changeContainer(place)
  label.at = nil
end

-- home is where the label goes back to, and onSize() is for "Smaller". The window is made once. After that it is where
-- the player has put it.
function theater.open(label, onSize)
  theater.home = label.container
  if theater.window then
    -- Geyser does not know that the player closed it, and shows only what it has hidden.
    theater.window:hide()
    theater.window:show()
  else
    make(onSize)
  end
  theater.label = label
  move(label, theater.window)
  theater.draw()
end

function theater.shut()
  if theater.label then
    local label = theater.label
    theater.label = nil
    parts.shown(label, false)
    move(label, theater.home)
    theater.window:hide()
  end
end

-- Mudlet has no event for a window that the player closes, so this is asked four times a second. Somebody who closes a
-- video does not want to hear the rest of it.
function theater.tick()
  if windowVisible(name) == false then
    video.close()
  else
    theater.player.tick()
  end
end

function theater.stop()
  theater.shut()
  if theater.window then
    killAnonymousEventHandler(theater.resized)
    theater.window:delete()
  end
  theater.window, theater.player, theater.title, theater.resized = nil, nil, nil, nil
end
