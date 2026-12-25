StickMUD.match = StickMUD.match or {}

local match = StickMUD.match
local bus, settings, theme = StickMUD.bus, StickMUD.settings, StickMUD.theme

-- match.last is the color that the window has through us while it matches, and nil while it does not. match.ink is the
-- text color read last, and match.state what the player should know: "waiting" for text, "faint" text, "locked" and
-- "unsaved" while the player's own color cannot be saved, or nil.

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

local function recorded()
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

-- Mudlet writes the window's color to the disk only with the profile. So the player's own stays in the settings after
-- it was given back: a Mudlet that ends without saving comes back with ours.
local function record(own, back)
  settings.set("gameColors", { own = own, back = back })
  settings.flush()
end

-- No script can ask Mudlet for the profile's text color, but it tells whether a letter has it. A script that changes
-- the layout may be at work in the window, so its cursor and its selection come back.
local function readInk()
  local x, y = getColumnNumber("main"), getLineNumber("main")
  local text, from, count = getSelection("main")
  local last = getLineCount("main")
  for line = last, math.max(last - linesBack, 0), -1 do
    if moveCursor("main", 0, line) and selectSection("main", 0, 1) and isAnsiFgColor(0) then
      match.ink = { getFgColor("main") }
      break
    end
  end
  deselect("main")
  if not moveCursor("main", x, y) then
    moveCursorEnd("main")
  end
  -- The line of a selection cannot be read. It is nearly always the cursor's, and the text shows whether it was.
  if (count or 0) > 0 and selectSection("main", from, count) and getSelection("main") ~= text then
    deselect("main")
  end
end

local function hex(color)
  return string.format("#%02x%02x%02x", color[1], color[2], color[3])
end

local function setState(state)
  if match.state ~= state then
    match.state = state
    bus.emit("match")
  end
end

-- While the window matches, any color in it but the one we left there is the player's new choice, and ends that. A
-- choice made while it does not match is recorded as well, or a start would bring the one before it back.
local function follow()
  if settings.locked then
    return
  end
  local now = window()
  if match.last and not same(now, match.last) then
    match.last = nil
    record(now, true)
    settings.set("matchGame", false)
  elseif not match.last and settings.get("matchGame") then
    match.last = now
    record(isOurs(now) and recorded() or now)
  elseif not match.last and recorded() and not same(now, recorded()) then
    record(now, true)
  end
end

local function giveBack()
  if match.last then
    match.last = nil
    local own = recorded()
    if not same(window(), own) then
      setBackgroundColor("main", unpack(own))
    end
    record(own, true)
  end
  setState(nil)
end

-- The background that the player chose, also while ours covers it.
function match.own()
  follow()
  return match.last and recorded() or window()
end

-- Gives the game's window the theme's background while the player wants that. Mudlet 5.1.2 has no function for the
-- text color, so where the player's own would be too faint on ours, theirs stays.
function match.apply()
  follow()
  if not settings.get("matchGame") then
    return giveBack()
  elseif settings.locked then
    return setState("locked")
  end
  readInk()
  local field = { theme.numbers(theme.color("field")) }
  if not match.ink then
    return setState(not same(match.last, field) and "waiting" or nil)
  end
  local own = recorded()
  local readable = theme.contrast(hex(match.ink), hex(field)) >= 4.5
  local wanted = readable and field or own
  if not same(match.last, wanted) then
    if readable and settings.unsaved then
      return setState("unsaved")
    end
    match.last = wanted
    setBackgroundColor("main", wanted[1], wanted[2], wanted[3], own[4])
  end
  setState(not readable and "faint" or nil)
end

-- At the end of a session whose choices are not on the disk. match.apply brings ours back once they are, should the
-- player stay.
function match.leave()
  follow()
  local own = recorded()
  if match.last and not same(match.last, own) then
    match.last = own
    setBackgroundColor("main", unpack(own))
  end
end

-- Before anything asks for the player's color.
function match.start()
  local own, now = recorded(), window()
  if not own then
    return
  elseif not settings.get("matchGame") then
    if isOurs(now) then
      setBackgroundColor("main", unpack(own))
    end
  elseif not settings.get("gameColors").back and not isOurs(now) and not same(now, own) then
    -- Picked just before Mudlet closed.
    record(now, true)
    settings.set("matchGame", false)
  end
end

function match.stop()
  -- After a start that failed early, ours can still be there from the session before.
  local own = recorded()
  if own and not match.last and isOurs(window()) then
    setBackgroundColor("main", unpack(own))
  end
  follow()
  giveBack()
  match.ink = nil
end
