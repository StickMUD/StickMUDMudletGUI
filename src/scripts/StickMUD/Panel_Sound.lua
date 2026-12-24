local bus, panels, parts, sound, state, typing = StickMUD.bus, StickMUD.panels, StickMUD.parts, StickMUD.sound,
  StickMUD.state, StickMUD.typing

-- The game's own kinds of sounds. Ambience is one too, and has buttons of its own.
local kinds = {
  { "comm", "Talk" }, { "combat", "Combat" }, { "fishing", "Fishing" }, { "status", "Your condition" },
  { "event", "Events" }, { "ui", "Interface" }, { "world", "World" },
}

local panel = { id = "sound", title = "Sound", icon = "sound", topics = { "sound", "chosen" } }

local function playing()
  local names, seen = {}, {}
  for _, one in ipairs(sound.playing) do
    local name = one.name:match("[^/\\]*$"):gsub("%.[^.]*$", ""):gsub("_", " ")
    if name ~= "" and not seen[name] then
      seen[name] = true
      names[#names + 1] = name
    end
  end
  return names[1] and "Playing: " .. table.concat(names, ", ") or "Nothing is playing."
end

local function choice(id, text, tip, command, about, word)
  return { id = id, text = text, tip = tip, onClick = function() typing.choose(command, about, word) end }
end

-- The page itself, for this panel and for the one in Settings.
function sound.fill(form)
  form.words("playing", playing())
  form.gap(6)
  if not state.status.name then
    form.words("none", "You can change the game's sound when you are signed in.", "dim")
    return
  end
  form.row("all", "All sound", typing.said("all sound"), {
    choice("on", "Sound on", "Turn all sound on", "media on", "all sound", "Turned on"),
    choice("off", "Sound off", "Turn all sound off", "media off", "all sound", "Turned off"),
  })
  form.row("ambience", "Ambience", typing.said("ambience"), {
    choice("ambience_on", "Ambience on", "Turn ambience on", "media ambience on", "ambience", "Turned on"),
    choice("ambience_off", "Ambience off", "Turn ambience off", "media ambience off", "ambience", "Turned off"),
  })
  for _, kind in ipairs(kinds) do
    local id, title = unpack(kind)
    form.row(id, title, typing.said("sound " .. id), {
      choice(id .. "_mute", "Mute", title .. ": mute", "media mute " .. id, "sound " .. id, "Muted"),
      choice(id .. "_unmute", "Unmute", title .. ": unmute", "media unmute " .. id, "sound " .. id, "Unmuted"),
    })
  end
  form.buttons({ choice("commands", "All the sound commands", nil, "media") })
end

-- The status changes often, and only the sign-in in it matters here.
bus.on("status", "sound page", function()
  local signedIn = state.status.name ~= nil
  if signedIn ~= sound.signedIn then
    sound.signedIn = signedIn
    bus.emit("sound")
  end
end)

function panel:build(box)
  self.form = parts.form(box, "form", { 0, 0, "100%", "100%" })
end

function panel:draw()
  self.form.draw(self.textSize, sound.fill)
  if next(typing.chosen) then
    panels.refreshIn("sound", 30)
  end
end

panels.register(panel)
