StickMUD.video = StickMUD.video or { handlers = {} }

-- StickMUD's own videos, played as a script's: Mudlet lets a script pause and stop only those that a script started.
-- The game says which one, and the panel and the window show what is here. "video" on the bus says that something
-- changed, and "videoTime" comes four times a second while a video is open.
local video = StickMUD.video
local bus = StickMUD.bus

video.folder = "https://raw.githubusercontent.com/StickMUD/StickMUDSounds/master/videos/"
video.page = "https://www.stickmud.com/index.php/videos/"
-- The name of the label that it plays in.
video.key = "sm_screen"
video.volume = 100

-- How many seconds a video has to begin, and to say that it ended after its last one. And how many of its last ones no
-- skip goes past.
local patience, rest = 15, 1
-- After so many seconds without a look at the clock the computer slept, and the video with it.
local nap = 5
-- So many seconds after a start or a skip the picture is there. A pause before that would leave it black.
local settling = 1.5

-- Mudlet Web draws a video of a script over the whole game, and our own web client has a player of its own. Mudlet Web
-- says what its Lua runs on.
function video.can()
  local system = { getOS() }
  return not StickMUDSite and system[1] ~= "android" and system[1] ~= "ios"
    and not tostring(system[#system]):find("wasm", 1, true)
end

local function isFile(name)
  return type(name) == "string" and name:find("^[%w%-_]+%.mp4$") ~= nil
end

local function isId(id)
  return type(id) == "string" and id:find("^[%w%-]+$") ~= nil
end

-- The time. What a sleep or a clock that was set changed is taken out of the video's own times first.
local function clock()
  local now = getEpoch()
  local missed = now - (video.beat or now)
  video.beat = now
  if missed > nap or missed < 0 then
    video.asked, video.since = video.asked + missed, video.since and video.since + missed
  end
  return now
end

-- ---- The list -------------------------------------------------------------------------------------------------

local function placeOf(id)
  for i, one in ipairs(video.list or {}) do
    if one.id == id then
      return i
    end
  end
end

local function describe()
  local one = video.current and (video.list or {})[placeOf(video.current.id) or 0]
  if one then
    video.current.title, video.current.seconds = one.title, one.seconds
  end
end

local function askForList()
  video.askAgain = nil
  if not video.asking then
    video.asking = video.folder .. "videos.json"
    if not getHTTP(video.asking) then
      video.asking = nil
    end
  end
end

local function listCame(_, address, body)
  if address ~= video.asking then
    return
  end
  video.asking = nil
  local read, data = pcall(yajl.to_value, body)
  local videos = read and type(data) == "table" and data.videos
  local list = {}
  for _, one in ipairs(type(videos) == "table" and videos or {}) do
    if type(one) == "table" and isId(one.id) and isFile(one.file) and type(one.title) == "string" and one.title ~= ""
        and type(one.seconds) == "number" and one.seconds > 0 then
      list[#list + 1] = { id = one.id, file = one.file, title = one.title, seconds = one.seconds }
    end
  end
  video.list = list
  describe()
  bus.emit("video")
end

local function listFailed(_, _, address)
  if address == video.asking then
    video.asking, video.askAgain = nil, clock() + patience
  end
end

-- The one after this in the list, as { id, file, title, seconds }, or nil.
function video.following()
  local place = video.current and placeOf(video.current.id)
  return place and video.list[place + 1] or nil
end

-- ---- The clock ------------------------------------------------------------------------------------------------

-- Mudlet has no function for where a video is, so this counts from the event that it plays.
local function counted()
  local now = clock()
  return (video.at or 0) + (video.mode == "playing" and now - video.since or 0)
end

function video.time()
  local at = counted()
  local seconds = video.current and video.current.seconds
  return seconds and math.min(at, seconds) or at
end

-- ---- Playing --------------------------------------------------------------------------------------------------

local function active()
  return video.mode == "starting" or video.mode == "playing" or video.mode == "paused"
end

local function become(mode)
  video.mode = mode
  bus.emit("video")
end

-- Mudlet raises the same event for a stop and for the end. So each stop is counted, and that many ends are not the end.
local function halt()
  if active() then
    video.stopped = video.stopped + 1
    stopVideos({ key = video.key })
  end
end

local function fail()
  halt()
  become("failed")
end

local function hold()
  video.at = video.time()
  video.mode, video.waiting = "paused", false
  pauseVideos({ key = video.key })
  bus.emit("video")
end

local function hasPicture()
  local now = clock()
  return not video.fresh or now - video.since >= settling
end

local function pulse()
  local now = clock()
  if video.askAgain and now >= video.askAgain then
    askForList()
  end
  -- When the connection is lost, the picture stands still and Mudlet never says that it ended.
  local seconds = video.current.seconds
  if video.mode == "starting" and now - video.asked >= patience
    or video.mode == "playing" and seconds and counted() >= seconds + patience then
    fail()
  elseif video.mode == "playing" and video.waiting and hasPicture() then
    hold()
  end
  bus.emit("videoTime")
end

local function film()
  return { name = video.current.file, url = video.folder, key = video.key, stream = true, volume = video.volume }
end

-- The panel makes room before Mudlet is asked, as the video plays where its label is then.
local function playFrom(at)
  halt()
  video.at, video.asked, video.waiting, video.fresh = at, clock(), false, true
  if not video.pulse then
    video.pulse = tempTimer(0.25, pulse, true)
  end
  become("starting")
  local one = film()
  one.start = math.floor(at * 1000)
  playVideoFile(one)
  -- Mudlet has just shown the label, wherever it is.
  bus.emit("video")
end

function video.play(id, file)
  video.current, video.began = { id = id, file = file }, false
  describe()
  if not video.current.title then
    askForList()
  end
  playFrom(0)
end

function video.again()
  if video.current then
    playFrom(0)
  end
end

function video.seek(at)
  if video.current then
    local seconds = video.current.seconds
    playFrom(math.max(seconds and math.min(at, seconds - rest) or at, 0))
  end
end

function video.skip(by)
  video.seek(video.time() + by)
end

-- Mudlet forgets a pause that comes before the video plays, so that one waits too.
function video.pause()
  if video.mode == "playing" and hasPicture() then
    hold()
  elseif (video.mode == "starting" or video.mode == "playing") and not video.waiting then
    video.waiting = true
    bus.emit("video")
  end
end

function video.toggle()
  if video.mode == "paused" then
    -- Without a start it goes on where it was.
    video.asked, video.waiting, video.fresh = clock(), false, false
    become("starting")
    playVideoFile(film())
    bus.emit("video")
  elseif video.waiting then
    video.waiting = false
    bus.emit("video")
  else
    video.pause()
  end
end

function video.close()
  if video.pulse then
    killTimer(video.pulse)
    video.pulse = nil
  end
  if video.current then
    halt()
    video.current, video.at, video.waiting = nil, nil, false
    become(nil)
  end
end

function video.website()
  if video.current then
    video.pause()
    openUrl(video.page .. "#" .. video.current.id)
  end
end

local function started(_, _, _, kind, key)
  if kind == "video" and key == video.key and video.mode == "starting" then
    video.stopped, video.since, video.began = 0, clock(), true
    video.mode = "playing"
    bus.emit("video")
  end
end

local function finished(_, _, _, kind, key)
  if kind ~= "video" or key ~= video.key then
    return
  elseif video.stopped > 0 then
    video.stopped = video.stopped - 1
  elseif video.mode == "starting" then
    become("failed")
  elseif active() then
    video.at = video.time()
    become("ended")
  end
end

-- As in our web client: a stop or a pause counts when it is for videos or for everything. A stop that names a sound
-- comes at each walk out of its place, and one that names another video is not for ours.
local function fromGame(action, message)
  message = type(message) == "table" and message or {}
  if action == "play" then
    if message.type == "video" and message.url == video.folder and isId(message.key) and isFile(message.name) then
      video.play(message.key, message.name)
    end
  elseif message.type == "video" and (message.key == nil or video.current and message.key == video.current.id)
      or next(message) == nil then
    video[action == "stop" and "close" or "pause"]()
  end
end

-- Without this the game would go on sending videos that nothing shows.
function video.withdraw()
  if video.can() then
    sendGMCP('Core.Supports.Remove ["Game.Video"]')
  end
end

function video.stop()
  video.close()
  for event, id in pairs(video.handlers) do
    killAnonymousEventHandler(id)
    video.handlers[event] = nil
  end
  bus.off("player")
  video.asking, video.askAgain = nil, nil
end

function video.start()
  video.stop()
  video.stopped = 0
  if not video.can() then
    return
  end
  for event, fn in pairs({ sysMediaStarted = started, sysMediaFinished = finished, sysGetHttpDone = listCame,
    sysGetHttpError = listFailed }) do
    video.handlers[event] = registerAnonymousEventHandler(event, fn)
  end
  bus.on("media", "player", fromGame)
end

video.stopped = video.stopped or 0
