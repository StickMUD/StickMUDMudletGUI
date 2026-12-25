StickMUD.sound = StickMUD.sound or { playing = {}, handlers = {} }

local sound = StickMUD.sound
local bus = StickMUD.bus

-- The game does not tell whether sound is on. This is what the last command and the last sound say, or nil.
local function know(what)
  if sound.known ~= what then
    sound.known = what
    bus.emit("sound")
  end
end

-- What it sends comes by sent() below, like the same command from the player.
function sound.toggle()
  local turn = sound.known == "off" and "on" or "off"
  StickMUD.typing.choose("media " .. turn)
end

-- Music asked for again keeps its player in Mudlet and takes the new key without an event, so its key tells nothing.
local function at(path, kind, key)
  for i, one in ipairs(sound.playing) do
    if one.path == path and one.type == kind and (kind == "music" or one.key == key) then
      return i
    end
  end
end

local function started(_, name, path, kind, key)
  if kind ~= "sound" and kind ~= "music" then
    return
  end
  if not at(path, kind, key) then
    sound.playing[#sound.playing + 1] = { key = key, name = name, path = path, type = kind }
  end
  sound.known = "on"
  bus.emit("sound")
end

local function finished(_, _, path, kind, key)
  local i = at(path, kind, key)
  if i then
    table.remove(sound.playing, i)
    bus.emit("sound")
  end
end

local function sent(_, command)
  local turn = tostring(command):lower():match("^%s*\\?media%s+(%a+)%s*$")
  -- Mudlet tells of a command also when there is no game to hear it, or only one that asks for a name.
  if not StickMUD.state.notSignedIn() and (turn == "on" or turn == "off") then
    know(turn)
    StickMUD.typing.note("all sound", "Turned " .. turn)
  end
end

local function forget()
  sound.known, sound.playing = nil, {}
  bus.emit("sound")
end

function sound.stop()
  for event, id in pairs(sound.handlers) do
    killAnonymousEventHandler(id)
    sound.handlers[event] = nil
  end
  bus.off("sound")
end

function sound.start()
  sound.stop()
  forget()
  -- A paused sound is not playing, and Mudlet says it started again when it goes on.
  for event, fn in pairs({ sysMediaStarted = started, sysMediaPaused = finished, sysMediaFinished = finished,
    sysDataSendRequest = sent }) do
    sound.handlers[event] = registerAnonymousEventHandler(event, fn)
  end
  bus.on("connected", "sound", forget)
end
