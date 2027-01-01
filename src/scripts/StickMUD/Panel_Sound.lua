local bus, choices, panels, parts, sound, state, typing = StickMUD.bus, StickMUD.choices, StickMUD.panels,
  StickMUD.parts, StickMUD.sound, StickMUD.state, StickMUD.typing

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

-- A row for each of these, with its buttons.
function sound.rows(form, rows)
  for _, row in ipairs(rows) do
    local buttons = {}
    for i, pick in ipairs(row.picks) do
      buttons[i] = { id = pick.id, text = pick.text, tip = pick.tip, onClick = function() choices.press(row, pick) end }
    end
    form.row(row.id, row.title, row.note, buttons)
  end
end

-- The page itself, for this panel and for the one in Settings.
function sound.fill(form)
  form.words("playing", playing())
  form.gap(6)
  if not state.status.name then
    form.words("none", "You can change the game's sound when you are signed in.", "dim")
    return
  end
  sound.rows(form, choices.sounds())
  form.buttons({ { id = "commands", text = "All the sound commands",
    onClick = function() typing.choose("media") end } })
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
