-- The buttons for the channels and the sounds: what they say, and which command each sends. MudForge's interface has a
-- copy of this script, so it uses only what both clients have. The page that shows them is each client's own.
StickMUD.choices = StickMUD.choices or {}

local bus, choices, state, timers, typing = StickMUD.bus, StickMUD.choices, StickMUD.state, StickMUD.timers,
  StickMUD.typing

-- ---- What was pressed last --------------------------------------------------------------------------------------

function typing.note(about, word)
  typing.chosen[about] = { word = word, at = timers.now() }
  bus.emit("chosen")
end

-- For what the game does not tell the state of: remembers which button was pressed last, by what it is about. The word
-- says what the press asked for, such as "Muted".
function typing.choose(command, about, word)
  if typing.press(command, true) then
    typing.last = command
    if about then
      typing.note(about, word)
    else
      bus.emit("chosen")
    end
  end
end

-- "Muted just now", or nil before the first press.
function typing.said(about)
  local press = typing.chosen[about]
  if press then
    local minutes = math.floor((timers.now() - press.at) / 60)
    return press.word .. (minutes < 1 and " just now" or minutes < 60 and string.format(" %d min ago", minutes)
      or " over an hour ago")
  end
end

-- ---- The rows ---------------------------------------------------------------------------------------------------

-- The game's own kinds of sounds. Ambience is one too, and has buttons of its own.
local kinds = {
  { "comm", "Talk" }, { "combat", "Combat" }, { "fishing", "Fishing" }, { "status", "Your condition" },
  { "event", "Events" }, { "ui", "Interface" }, { "world", "World" },
}

local function pick(id, text, tip, command, word)
  return { id = id, text = text, tip = tip, command = command, word = word }
end

local function row(id, title, about, picks)
  return { id = id, title = title, note = typing.said(about), about = about, picks = picks }
end

function choices.sounds()
  local rows = {
    row("all", "All sound", "all sound", {
      pick("on", "Sound on", "Turn all sound on", "media on", "Turned on"),
      pick("off", "Sound off", "Turn all sound off", "media off", "Turned off"),
    }),
    row("ambience", "Ambience", "ambience", {
      pick("ambience_on", "Ambience on", "Turn ambience on", "media ambience on", "Turned on"),
      pick("ambience_off", "Ambience off", "Turn ambience off", "media ambience off", "Turned off"),
    }),
  }
  for _, kind in ipairs(kinds) do
    local id, title = unpack(kind)
    rows[#rows + 1] = row(id, title, "sound " .. id, {
      pick(id .. "_mute", "Mute", title .. ": mute", "media mute " .. id, "Muted"),
      pick(id .. "_unmute", "Unmute", title .. ": unmute", "media unmute " .. id, "Unmuted"),
    })
  end
  return rows
end

function choices.channels()
  local rows = {}
  for _, channel in ipairs(state.channels) do
    local name = channel.name
    -- Only a name of the form that the game gives its channels goes into a command.
    if name:find("^[A-Za-z0-9_-]+$") then
      local function turn(way)
        return pick(name .. "_" .. way, state.capital(way), string.format("Turn the %s channel %s", name, way),
          string.format("channel %s %s", name, way), "Turned " .. way)
      end
      -- The game says so of a channel that it does not let a player turn off.
      local fixed = channel.caption:find("always on", 1, true)
      local one = row(name, state.capital(name), "channel " .. name, fixed and {} or { turn("on"), turn("off") })
      if channel.caption ~= name then
        one.note = channel.caption .. (one.note and ". " .. one.note or "")
      end
      rows[#rows + 1] = one
    end
  end
  return rows
end

function choices.press(one, chosen)
  typing.choose(chosen.command, one.about, chosen.word)
end

-- ---- Supporting the game ----------------------------------------------------------------------------------------

choices.support = {
  why = "StickMUD is free, and has been since 1991. Patrons pay for the server and the work that keeps the "
    .. "world growing.",
  include = "Each tier includes the ones before it. Flair changes how you look to others and nothing else. Edges move "
    .. "and sweeps play only with Movement set to “Moving” in “Your flair”.",
}
