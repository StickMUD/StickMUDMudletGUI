StickMUD.match = StickMUD.match or {}

local match = StickMUD.match
local bus, settings, theme = StickMUD.bus, StickMUD.settings, StickMUD.theme

-- How far up the game's window is searched for a line in the plain text color.
local linesBack = 200

local function same(a, b)
  return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
end

local function window()
  return { getBackgroundColor("main") }
end

local function isOurs(color)
  return same(color, { theme.numbers(theme.color("field", "day")) })
    or same(color, { theme.numbers(theme.color("field", "night")) })
end

local function savedColor()
  local own = (settings.get("gameColors") or {}).own
  if type(own) ~= "table" then
    return
  end
  for i = 1, 4 do
    if type(own[i]) ~= "number" or own[i] % 1 ~= 0 or own[i] < 0 or own[i] > 255 then
      return
    end
  end
  return own
end

-- No script can ask Mudlet for the profile's text color, but it tells whether a letter has it.
local function textColor()
  local color
  local last = getLineCount("main")
  for line = last, math.max(last - linesBack, 0), -1 do
    if moveCursor("main", 0, line) and selectSection("main", 0, 1) and isAnsiFgColor(0) then
      color = { getFgColor("main") }
      break
    end
  end
  deselect("main")
  moveCursorEnd("main")
  return color
end

local function hex(color)
  return string.format("#%02x%02x%02x", color[1], color[2], color[3])
end

local function forget()
  settings.set("gameColors", nil)
  settings.flush()
end

local function setFaint(faint)
  if match.faint ~= faint then
    match.faint = faint
    bus.emit("match")
  end
end

-- A background that is neither ours nor the saved one is the player's new choice, and ends the matching.
local function noteChoice()
  local own, now = savedColor(), window()
  if own and not isOurs(now) and not same(now, own) then
    forget()
    settings.set("matchGame", false)
  end
end

-- The background that the player chose, also while ours covers it.
function match.own()
  local now = window()
  return isOurs(now) and savedColor() or now
end

function match.restore()
  local own = savedColor()
  if own and isOurs(window()) then
    setBackgroundColor("main", unpack(own))
  end
  if settings.get("gameColors") ~= nil then
    forget()
  end
  setFaint(false)
end

-- Gives the game's window the theme's background while the player wants that. Mudlet 5.1.2 has no function for the
-- text color, so where the player's own would be too faint on ours, theirs stays.
function match.apply()
  noteChoice()
  if not settings.get("matchGame") then
    return match.restore()
  end
  local own = savedColor() or window()
  local field = { theme.numbers(theme.color("field")) }
  if same(window(), field) and savedColor() then
    return setFaint(false)
  end
  local ink = textColor()
  if not ink then
    return
  end
  local readable = theme.contrast(hex(ink), hex(field)) >= 4.5
  local wanted = readable and field or own
  settings.set("gameColors", { own = own })
  settings.flush()
  if not same(window(), wanted) then
    setBackgroundColor("main", wanted[1], wanted[2], wanted[3], own[4])
  end
  setFaint(not readable)
end

function match.stop()
  noteChoice()
  match.restore()
end
