StickMUD.strip = StickMUD.strip or {}

local strip = StickMUD.strip
local bus, layout, panels, parts, state, timers = StickMUD.bus, StickMUD.layout, StickMUD.panels, StickMUD.parts,
  StickMUD.state, StickMUD.timers

local edge, gap, between = 14, 14, 6
local leastGauge, mostGauge, leastEnemy, mostEnemy = 96, 250, 120, 330
local gaugeHeight, chipHeight, size = 30, 26, 13

local gauges = {
  { id = "health", word = "Health", now = "hp", max = "maxhp", token = "fire_fill" },
  { id = "spell", word = "Spell", now = "sp", max = "maxsp", token = "water_fill" },
  { id = "fatigue", word = "Fatigue", now = "fp", max = "maxfp", token = "earth_fill" },
}

local kindWords = {
  affliction = "affliction", buff = "blessing", defense = "defense", ability = "ability in use",
  cooldown = "ready again soon",
}

local kindEdges = {
  affliction = "fire_fill", buff = "earth_fill", defense = "water_fill", ability = "or_fill", cooldown = "dim",
}

local function open(id)
  return function(which)
    if which == "LeftButton" and panels.there(id) then
      panels.open(id)
    end
  end
end

-- ---- Effects ----------------------------------------------------------------------------------------------------

-- The time left, or nil for an effect without an end, or one that is past it but that the game still names.
local function timeLeft(effect)
  local left = effect.ends and effect.ends - timers.now()
  return left and left > 0 and timers.text(left) or nil
end

local function chipHtml(effect)
  local time = timeLeft(effect)
  local name = parts.escape(parts.shorten(effect.name, 120, size))
  if not time then
    return name, 0
  end
  return string.format('%s&nbsp; <span style="font-family: \'%s\';"><b>%s</b></span>', name,
    StickMUD.theme.font("mono"), time), #time
end

local function chipWidth(effect)
  local time = timeLeft(effect)
  local wide = parts.width(parts.escape(parts.shorten(effect.name, 120, size)), size) + 22 + 10
  return wide + (time and parts.width("&nbsp; ", size) + parts.width("<b>" .. time .. "</b>", size, "mono") + 2 or 0)
end

local function makeChip(i)
  local chip = parts.label(strip.box, "effect" .. i, { 0, 0, 10, chipHeight }, "chip")
  chip.good = parts.label(strip.box, "effect" .. i .. "_sign", { 0, 0, 8, 8 }, "block", "earth_tint")
  chip.good:enableClickthrough()
  parts.click(chip, open("effects"))
  strip.chips[i] = chip
  return chip
end

local function sign(chip, kind, inRow)
  parts.style(chip, inRow and "chip_edge" or "chip", inRow and (kindEdges[kind] or "dim") or nil, "3px 0px 0px 21px")
  if kind == "affliction" then
    parts.style(chip.good, "icon", function() return parts.tinted("bad", "fire_tint") end)
  elseif kind == "cooldown" then
    parts.style(chip.good, "icon", function() return parts.tinted("soon", "dim") end)
  else
    parts.style(chip.good, "block", "earth_tint")
  end
end

-- Once a second, for effects on screen that have an end. The places change only when a time gets shorter to write.
local function tick()
  for i = 1, strip.shownChips do
    -- The chip's own effect: the state may have dropped one in this same second, before the strip draws.
    local chip = strip.chips[i]
    local html, digits = chipHtml(chip.effect)
    if digits ~= chip.digits then
      return strip.draw()
    end
    parts.write(chip, html, size)
  end
end

local function drawChips(right, count, y, inRow)
  local x, ticking = right, false
  for i = count, 1, -1 do
    local effect = state.effects[i]
    local chip = strip.chips[i] or makeChip(i)
    chip.effect = effect
    local wide = chipWidth(effect)
    x = x - wide
    parts.shown(chip, true)
    parts.shown(chip.good, true)
    parts.place(chip, x, y, wide, chipHeight)
    parts.place(chip.good, x + 8, y + 9, 8, 8)
    sign(chip, effect.kind, inRow)
    local html, digits = chipHtml(effect)
    chip.digits = digits
    parts.write(chip, html, size)
    local about = effect.desc or effect.cure
    parts.tip(chip, effect.name .. ", " .. (kindWords[effect.kind] or effect.kind) .. (about and ". " .. about or ""))
    ticking = ticking or digits > 0
    x = x - between
  end
  for i = count + 1, #strip.chips do
    parts.shown(strip.chips[i], false)
    parts.shown(strip.chips[i].good, false)
  end
  strip.shownChips = count
  if ticking then
    timers.every("strip", tick)
  else
    timers.stop("strip")
  end
  return x
end

-- The least width for the enemy: ten letters of the name or all of a shorter one, beside what the health is.
local function enemyWidth(enemy)
  local ten = enemy.name:match("^" .. ("[%z\1-\127\194-\244][\128-\191]*"):rep(10))
  local name = parts.width(parts.escape(enemy.name), size)
  if ten then
    name = math.min(name, (parts.width(parts.escape(ten) .. "…", size)))
  end
  local health = parts.width("<b>" .. parts.escape(enemy.phrase or "") .. "</b>", size)
  return math.max(leastEnemy, math.min(mostEnemy, name + 6 + health))
end

-- ---- The whole ----------------------------------------------------------------------------------------------------

local function hideAll()
  for _, gauge in ipairs(gauges) do
    parts.shown(strip.gauges[gauge.id], false)
  end
  parts.shown(strip.enemy, false)
  parts.shown(strip.portrait, false)
  parts.shown(strip.face, false)
  parts.shown(strip.more, false)
  drawChips(0, 0, 0)
end

local function drawPortrait(h)
  local tall = h - 11
  local wide = math.floor(tall * 208 / 232 + 0.5)
  parts.shown(strip.portrait, true)
  parts.shown(strip.face, true)
  parts.place(strip.portrait, edge, 6, wide, tall)
  parts.place(strip.face, edge, 6, wide, tall)
  strip.face.set(parts.portraitPath(state.status.race, state.status.gender))
  parts.tip(strip.portrait, state.status.name or "Your character")
  return edge + wide + gap
end

function strip.draw()
  local r = layout.r and layout.r.strip
  if not (strip.box and r) then
    return
  end
  parts.place(strip.box, r.x, r.y, r.w, r.h)
  local vitals = state.vitals
  local ready = state.connected and vitals.hp ~= nil
  parts.shown(strip.note, not ready)
  if not ready then
    parts.place(strip.note, edge, 1, math.max(r.w - 2 * edge, 1), r.h - 1)
    parts.write(strip.note, state.standing(), 14)
    return hideAll()
  end

  local left = edge
  if r.w >= 700 then
    left = drawPortrait(r.h)
  else
    parts.shown(strip.portrait, false)
    parts.shown(strip.face, false)
  end

  -- The gauges and the enemy keep their least width. The effects get what is left.
  local enemy = vitals.enemy
  local enemyLeast = enemy and enemyWidth(enemy) or 0
  local least = 3 * leastGauge + 2 * gap + (enemy and enemyLeast + gap or 0)
  -- Each width below ends with a gap, and the last thing in a row needs none.
  local room = r.w - left - edge - (r.row and -between or least + gap)
  local all = #state.effects
  local count, used = 0, 0
  local function more(n)
    return n < all and parts.width("<b>+" .. all - n .. "</b>", size, "mono") + 4 + between or 0
  end
  while count < all and (r.row or count < 3 or r.w >= 1250) do
    local wide = chipWidth(state.effects[count + 1]) + between
    if used + wide + more(count + 1) > room then
      break
    end
    count, used = count + 1, used + wide
  end
  local tall = gaugeHeight + (r.row or 0)
  local y = math.floor((r.h + 1 - tall) / 2)
  local chipY = r.row and y + tall - chipHeight or math.floor((r.h + 1 - chipHeight) / 2)
  -- In a row of their own the effects begin at the left, and the gauges get the whole width above them.
  local right = r.row and left + used + more(count) - between or r.w - edge
  local rest = all - count
  parts.shown(strip.more, rest > 0)
  if rest > 0 then
    local wide = more(count) - between
    right = right - wide
    if r.row then
      parts.place(strip.more, right, chipY, wide, chipHeight)
    else
      parts.place(strip.more, right, 1, wide, r.h - 1)
    end
    parts.write(strip.more, "<b>+" .. rest .. "</b>", size, "right")
    local names = {}
    for i = count + 1, all do
      names[#names + 1] = state.effects[i].name
    end
    parts.tip(strip.more, "Also " .. table.concat(names, ", "))
    right = right - between
  end
  right = drawChips(right, count, chipY, r.row)
  if r.row then
    right = r.w - edge
  elseif all > 0 then
    right = right + between - gap
  end

  local free = right - left - 2 * gap - (enemy and gap or 0)
  local wide = math.floor(math.min(free / (enemy and 4.5 or 3), (free - enemyLeast) / 3))
  wide = math.max(leastGauge, math.min(mostGauge, wide))
  -- "312 / 400" on all three, or "312" on all three when one of them has no room.
  local short = false
  for _, gauge in ipairs(gauges) do
    local says = string.format("<b>%d / %d</b>", vitals[gauge.now] or 0, vitals[gauge.max] or 0)
    short = short or parts.width(gauge.word, size) + parts.width(says, size, "mono") + 8 > wide
  end
  for i, gauge in ipairs(gauges) do
    local now, max = vitals[gauge.now], vitals[gauge.max]
    parts.shown(strip.gauges[gauge.id], true)
    parts.place(strip.gauges[gauge.id], left + (i - 1) * (wide + gap), y, wide, gaugeHeight)
    strip.gauges[gauge.id].set(now, max, short and now and tostring(now) or nil)
  end
  parts.shown(strip.enemy, enemy ~= nil)
  if enemy then
    local x = left + 3 * (wide + gap)
    parts.place(strip.enemy, x, y, math.max(leastEnemy, math.min(mostEnemy, right - x)), gaugeHeight)
    strip.enemy.set(enemy.percent, 100, enemy.phrase or "", enemy.name)
  end
end

-- What comes in one message leads to one drawing.
local function later()
  strip.timer = strip.timer or tempTimer(0, function()
    strip.timer = nil
    strip.draw()
  end)
end

function strip.start()
  strip.box = parts.container("sm_strip", Geyser, { 0, 0, 10, 10 })
  parts.label(strip.box, "back", { 0, 0, "100%", "100%" }, "strip")
  strip.note = parts.label(strip.box, "note", { edge, 0, 10, 10 }, "dim")
  strip.portrait = parts.label(strip.box, "portrait", { 0, 0, 10, 10 }, "text")
  parts.click(strip.portrait, open("character"))
  strip.face = parts.portrait(strip.box, { 0, 0, 10, 10 }, "face")
  strip.gauges = {}
  for _, gauge in ipairs(gauges) do
    strip.gauges[gauge.id] = parts.gauge(strip.box, { 0, 0, leastGauge, gaugeHeight },
      { id = gauge.id, token = gauge.token, label = gauge.word, size = size })
  end
  strip.enemy = parts.gauge(strip.box, { 0, 0, leastEnemy, gaugeHeight },
    { id = "enemy", token = "spirit_tint", wordy = true, size = size })
  strip.more = parts.label(strip.box, "more", { 0, 0, 10, 10 }, "mono")
  parts.click(strip.more, open("effects"))
  strip.chips, strip.shownChips = {}, 0
  bus.on("layout", "strip", strip.draw)
  for _, topic in ipairs({ "connected", "vitals", "enemy", "status", "effects", "theme" }) do
    bus.on(topic, "strip", later)
  end
  strip.draw()
end

function strip.stop()
  bus.off("strip")
  timers.stop("strip")
  if strip.timer then
    killTimer(strip.timer)
  end
  strip.box, strip.timer = nil, nil
end
