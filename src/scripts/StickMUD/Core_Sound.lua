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
  send("media " .. (sound.known == "off" and "on" or "off"))
end

local function started(_, name, _, kind, key)
  if kind ~= "sound" and kind ~= "music" then
    return
  end
  sound.playing[#sound.playing + 1] = { key = key, name = name, type = kind }
  sound.known = "on"
  bus.emit("sound")
end

local function finished(_, name, _, _, key)
  for i, one in ipairs(sound.playing) do
    if one.name == name and one.key == key then
      table.remove(sound.playing, i)
      bus.emit("sound")
      return
    end
  end
end

local function sent(_, command)
  local turn = tostring(command):lower():match("^%s*media%s+(%a+)%s*$")
  if turn == "on" or turn == "off" then
    know(turn)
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
  for event, fn in pairs({ sysMediaStarted = started, sysMediaFinished = finished, sysDataSendRequest = sent }) do
    sound.handlers[event] = registerAnonymousEventHandler(event, fn)
  end
  bus.on("connected", "sound", function()
    if not StickMUD.state.connected then
      forget()
    end
  end)
end
