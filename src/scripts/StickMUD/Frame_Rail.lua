StickMUD.rail = StickMUD.rail or {}

local rail = StickMUD.rail
local bus, layout, panels, parts, settings, sound = StickMUD.bus, StickMUD.layout, StickMUD.panels, StickMUD.parts,
  StickMUD.settings, StickMUD.sound

local above = { "map", "room", "chat", "character", "effects", "bag", "players", "party", "skills", "events" }
local below = { "sound", "help", "support", "settings" }

local markHeight, boxWidth, boxHeight, gap, side = 40, 36, 35, 3, 21
-- The five realms around the player's own: up, right, down, left, middle. The first is the file's unused line.
local markTokens = { "ink", "fire_fill", "earth_fill", "water_fill", "wind_fill", "spirit_fill" }

rail.modeWords = { quiet = "Quiet", balanced = "Balanced", full = "Full" }
local nextWords = { quiet = "Balanced", balanced = "Full", full = "Quiet" }

-- The chosen mode when the window has no room for it, in words, or nil.
function rail.tooSmall()
  local chosen = settings.get("mode")
  if layout.r and layout.r.mode ~= chosen then
    return string.format("The window is too small for %s.", rail.modeWords[chosen])
  end
end

local function make(id, high)
  local spot = parts.label(rail.box, id, { 5, 0, boxWidth, high }, "spot")
  rail.spots[id] = spot
  return spot
end

local function makeIcon(id, icon, token)
  local spot = make(id, boxHeight)
  spot.icon = parts.icon(icon, rail.box, { 0, 0, side, side }, token, id .. "_icon")
  spot.on = parts.label(rail.box, id .. "_on", { 43, 0, 3, 10 }, "block", "tint")
  spot.news = parts.label(rail.box, id .. "_news", { 0, 0, 7, 7 }, "block", "fire_tint")
  spot.news:enableClickthrough()
  return spot
end

local function press(id)
  return function(which)
    if id == "sound" and which == "LeftButton" then
      sound.toggle()
    elseif which == "LeftButton" or id == "sound" and which == "RightButton" then
      panels.open(id)
    end
  end
end

local function drawSpeaker(spot)
  local more = panels.there("sound") and " Right-click for more." or ""
  local off = sound.known == "off"
  spot.icon.setIcon(off and "sound_off" or "sound")
  spot.icon.setToken("dim")
  parts.tip(spot, (off and "Turn sound on." or "Turn sound off.") .. more)
end

-- Party is a tab beside other panels. It needs an icon only with Players and Events hidden, and no other icon there.
local function partyNeedsIcon()
  if not (panels.isHidden("players") and panels.isHidden("events")) then
    return false
  end
  local slot = panels.slotOf("party")
  for _, other in ipairs(slot and panels.inSlot(slot) or {}) do
    if other ~= "party" and (table.contains(above, other) or table.contains(below, other)) then
      return false
    end
  end
  return true
end

local function drawIcon(id, spot)
  local def = panels.defs[id]
  local shown, fresh = panels.isVisible(id), panels.isNew(id)
  parts.shown(spot.on, shown)
  parts.shown(spot.news, fresh and not shown)
  if id == "sound" then
    return drawSpeaker(spot)
  end
  spot.icon.setToken(id == "support" and "or_tint" or shown and "ink" or "dim")
  parts.tip(spot, def.title .. (fresh and not shown and ": something new" or ""))
end

local function drawMark()
  local small = rail.tooSmall()
  local chosen = settings.get("mode")
  parts.tip(rail.spots.mark, string.format("%s layout.%s Click for %s.", rail.modeWords[layout.r.mode],
    small and " " .. small or "", nextWords[chosen]))
end

function rail.draw()
  local r = layout.r and layout.r.rail
  if not (rail.box and r) then
    return
  end
  parts.place(rail.box, r.x, r.y, r.w, r.h)
  drawMark()

  local function wanted(ids)
    local list = {}
    for _, id in ipairs(ids) do
      if id == "sound" or panels.there(id) and not panels.isHidden(id) and (id ~= "party" or partyNeedsIcon()) then
        list[#list + 1] = id
        if not rail.spots[id] then
          local spot = makeIcon(id, id == "sound" and "sound" or panels.defs[id].icon, "dim")
          parts.click(spot, press(id))
        end
      elseif rail.spots[id] then
        local spot = rail.spots[id]
        for _, part in ipairs({ spot, spot.icon, spot.on, spot.news }) do
          parts.shown(part, false)
        end
      end
    end
    return list
  end
  local top, bottom = wanted(above), wanted(below)

  -- In a low window the icons move together rather than leave it.
  local room = r.h - 7 - markHeight - gap - 7
  local step = math.min(boxHeight + gap, math.floor(room / math.max(#top + #bottom, 1)))
  local high = math.max(math.min(boxHeight, step), 1)
  local function put(id, y)
    local spot = rail.spots[id]
    local small = math.max(math.min(side, high - 2), 1)
    parts.shown(spot, true)
    parts.shown(spot.icon, true)
    parts.place(spot, 5, y, boxWidth, high)
    parts.place(spot.icon, 5 + math.floor((boxWidth - small) / 2), y + math.floor((high - small) / 2), small, small)
    parts.place(spot.on, 43, y + 4, 3, math.max(high - 8, 1))
    parts.place(spot.news, 29, y + 5, 7, 7)
    drawIcon(id, spot)
  end
  for i, id in ipairs(top) do
    put(id, 7 + markHeight + gap + (i - 1) * step)
  end
  for i, id in ipairs(bottom) do
    put(id, r.h - 7 - (#bottom - i + 1) * step + (step - high))
  end
end

function rail.start(onMark)
  rail.spots = {}
  rail.box = parts.container("sm_rail", Geyser, { 0, 0, 10, 10 })
  parts.label(rail.box, "back", { 0, 0, "100%", "100%" }, "rail")
  local mark = make("mark", markHeight)
  parts.place(mark, 5, 7, boxWidth, markHeight)
  parts.icon("mark", rail.box, { 9, 13, 28, 28 }, markTokens, "mark_icon")
  parts.click(mark, function(which)
    if which == "LeftButton" then
      onMark()
    end
  end)
  for _, topic in ipairs({ "layout", "panels", "sound", "settings" }) do
    bus.on(topic, "rail", rail.draw)
  end
  rail.draw()
end

function rail.stop()
  bus.off("rail")
  rail.box, rail.spots = nil, nil
end
