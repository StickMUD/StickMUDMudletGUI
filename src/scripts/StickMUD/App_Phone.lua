StickMUD.phone = StickMUD.phone or { handlers = {} }

local phone = StickMUD.phone
local bus, parts, settings, state, theme = StickMUD.bus, StickMUD.parts, StickMUD.settings, StickMUD.state,
  StickMUD.theme

local barHeight, edge, gap, size = 38, 8, 8, 13

local gauges = {
  { id = "health", word = "Health", now = "hp", max = "maxhp", token = "fire_fill" },
  { id = "spell", word = "Spell", now = "sp", max = "maxsp", token = "water_fill" },
  { id = "fatigue", word = "Fatigue", now = "fp", max = "maxfp", token = "earth_fill" },
}

function phone.here()
  local system = getOS()
  return system == "android" or system == "ios"
end

-- How many of the window's pixels make one of a phone's. Mudlet 5.1.2 does not tell, so there it goes by the height.
local function scale()
  if type(getMainWindowInfo) == "function" then
    return getMainWindowInfo().pixelScale
  end
  local _, h = getMainWindowSize()
  return math.max(h / 20 / barHeight, 1)
end

local function chooseTheme()
  theme.set{ mode = theme.resolve(settings.get("theme"), { getBackgroundColor("main") }) }
end

-- "312 / 400" on all three, or "312" on all three when one of them has no room, as in the desktop's strip.
local function isShort(wide, text)
  for _, gauge in ipairs(gauges) do
    local says = string.format("<b>%d / %d</b>", state.vitals[gauge.now] or 0, state.vitals[gauge.max] or 0)
    if parts.width(gauge.word, text) + parts.width(says, text, "mono") + 8 > wide then
      return true
    end
  end
  return false
end

function phone.draw()
  local pixels, w, h = scale(), getMainWindowSize()
  local tall, text = math.floor(barHeight * pixels + 0.5), math.floor(size * pixels + 0.5)
  if text ~= phone.text then
    phone.build(text)
  end
  local borders = getBorderSizes()
  if borders.bottom ~= tall then
    setBorderSizes(borders.top, borders.right, tall, borders.left)
  end
  parts.place(phone.box, 0, h - tall, w, tall)

  local vitals = state.vitals
  local ready = state.connected and vitals.hp ~= nil
  local enemy = ready and vitals.enemy or nil
  local count = enemy and 4 or 3
  local side, between = math.floor(edge * pixels), math.floor(gap * pixels)
  local wide = math.floor((w - 2 * side - (count - 1) * between) / count)
  local high = math.floor(text * 1.5) + 11
  local y = math.floor((tall + 1 - high) / 2)

  parts.shown(phone.note, not ready)
  if not ready then
    parts.place(phone.note, side, 1, math.max(w - 2 * side, 1), tall - 1)
    parts.write(phone.note, state.standing(), text)
  end
  local short = ready and isShort(wide, text)
  for i, gauge in ipairs(gauges) do
    local made, now = phone.gauges[gauge.id], vitals[gauge.now]
    parts.shown(made, ready)
    if ready then
      parts.place(made, side + (i - 1) * (wide + between), y, wide, high)
      made.set(now, vitals[gauge.max], short and now and tostring(now) or nil)
    end
  end
  parts.shown(phone.enemy, enemy ~= nil)
  if enemy then
    parts.place(phone.enemy, side + 3 * (wide + between), y, wide, high)
    local says = enemy.phrase or ""
    -- The bar tells the same as the words, so without room for both the name stays.
    if enemy.percent and parts.width(parts.escape(enemy.name), text) + 6
        + parts.width("<b>" .. parts.escape(says) .. "</b>", text) > wide then
      says = ""
    end
    phone.enemy.set(enemy.percent, 100, says, enemy.name)
  end
end

-- A gauge keeps the size of its text, so a new size needs new ones.
function phone.build(text)
  if phone.box then
    phone.box:delete()
  end
  phone.text = text
  phone.box = parts.container("sm_phone", Geyser, { 0, 0, 10, 10 })
  parts.label(phone.box, "back", { 0, 0, "100%", "100%" }, "strip")
  phone.note = parts.label(phone.box, "note", { 0, 0, 10, 10 }, "dim")
  phone.gauges = {}
  for _, gauge in ipairs(gauges) do
    phone.gauges[gauge.id] = parts.gauge(phone.box, { 0, 0, 10, 10 },
      { id = gauge.id, token = gauge.token, label = gauge.word, size = text })
  end
  phone.enemy = parts.gauge(phone.box, { 0, 0, 10, 10 },
    { id = "enemy", token = "spirit_tint", wordy = true, size = text })
end

function phone.start()
  phone.running = true
  -- What the player had is kept as on a desktop. 134 had a bar in the same place, and its file tells of it.
  if not settings.get("own") then
    local had134 = io.exists(getMudletHomeDir() .. "/Layout_Settings.lua")
    settings.set("own", { bottom = had134 and 0 or getBorderSizes().bottom })
    settings.flush()
  end
  -- Mudlet for phones asks a package whether it fits one, or hides all that it draws.
  if type(setPackageInfo) == "function" then
    setPackageInfo("StickMUD", "mobile", "yes")
  end
  if type(setAdaptiveLayout) == "function" then
    setAdaptiveLayout("StickMUD", true)
  end
  chooseTheme()
  state.start({ "Core 1", "Char 1" }, { "Char.Items" })
  phone.draw()
  for _, topic in ipairs({ "connected", "vitals", "enemy" }) do
    bus.on(topic, "phone", phone.draw)
  end
  bus.on("theme", "phone", parts.redress)
  phone.handlers[1] = registerAnonymousEventHandler("sysWindowResizeEvent", function()
    chooseTheme()
    phone.draw()
  end)
end

function phone.stop()
  phone.running = false
  for i, id in ipairs(phone.handlers) do
    killAnonymousEventHandler(id)
    phone.handlers[i] = nil
  end
  bus.off("phone")
  phone.box, phone.text = nil, nil
  local borders, own = getBorderSizes(), settings.get("own")
  -- A start that failed early does not know it.
  if own then
    setBorderSizes(borders.top, borders.right, own.bottom or 0, borders.left)
    settings.set("own", nil)
    settings.flush()
  end
end
