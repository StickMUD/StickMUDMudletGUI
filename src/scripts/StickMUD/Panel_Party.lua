local panels, parts, state = StickMUD.panels, StickMUD.parts, StickMUD.state

local inset, gap, scrollBar = 14, 5, 12
local portraitWidth, portraitHeight = 36, 40

local kinds = {
  { id = "health", word = "Health", now = "hp", max = "maxhp", token = "fire_fill" },
  { id = "spell", word = "Spell", now = "sp", max = "maxsp", token = "water_fill" },
  { id = "fatigue", word = "Fatigue", now = "fp", max = "maxfp", token = "earth_fill" },
}

local panel = { id = "party", title = "Party", icon = "players", topics = { "party", "players" } }

local function isLow(member, kind)
  local now, max = member[kind.now], member[kind.max]
  return now ~= nil and max ~= nil and now < max / 4
end

local function wordOf(member, kind)
  return isLow(member, kind) and kind.word .. ", low" or kind.word
end

local function inWords(member, leads)
  local words = { state.capital(member.name) }
  words[#words + 1] = leads and "leader" or nil
  words[#words + 1] = member.level and "level " .. member.level or nil
  words[#words + 1] = not member.here and "not here" or nil
  for _, kind in ipairs(kinds) do
    local now, max = member[kind.now], member[kind.max]
    if now and max then
      words[#words + 1] = string.format("%s %d of %d%s", kind.word:lower(), now, max,
        isLow(member, kind) and ", low" or "")
    end
  end
  return table.concat(words, ", ")
end

local function drawGauge(self, id, member, kind, x, y, w, h)
  local gauge = self.sheet.take(id .. "_" .. kind.id, function()
    local made = parts.gauge(self.page, { x, y, w, h }, { id = id .. "_" .. kind.id, token = kind.token,
      size = self.textSize - 1 })
    for _, label in pairs(made.windowList) do
      label:enableClickthrough()
    end
    return made
  end)
  parts.place(gauge, x, y, w, h)
  gauge.set(member[kind.now], member[kind.max], nil, wordOf(member, kind))
end

-- How high a line of text is, a gauge, the head of a member, and all of one.
local function heights(self)
  local line, gauge = math.floor(self.textSize * 1.5), math.floor((self.textSize - 1) * 1.5) + 11
  local head = math.max(portraitHeight, 2 * line)
  return line, gauge, head, 10 + head + 8 + #kinds * (gauge + gap) - gap + 12
end

local function drawMember(self, i, member, y)
  local id, size, sheet = "m" .. i, self.textSize, self.sheet
  local leads = state.party.leader == member.name
  local inner = self.wide - 2 * inset
  local line, gaugeHigh, headHigh, high = heights(self)

  local base = sheet.label(id, "row_link", 0, y, self.wide, high)
  parts.tip(base, nil, inWords(member, leads))
  parts.click(base, function(which)
    if which == "LeftButton" then
      StickMUD.card.open(member.name)
    end
  end)

  local known
  for _, player in ipairs(state.players) do
    known = player.name == member.name and player or known
  end
  local portrait = sheet.take(id .. "_portrait", function()
    return parts.portrait(self.page, { 0, 0, 10, 10 }, id .. "_portrait")
  end)
  portrait.set(parts.portraitPath(known and known.race, known and known.gender))
  local top = y + 10
  parts.place(portrait, inset, top, portraitWidth, portraitHeight)

  local x, right = inset + portraitWidth + 10, inset + inner
  if not member.here then
    local wide, tall = parts.width("Not here", size - 1) + 16, math.floor((size - 1) * 1.75)
    right = right - wide
    -- It ends with the name's line, so the whole width is free for the line below.
    sheet.label(id .. "_away", "chip", right, top + line - tall, wide, tall, "Not here", size - 1, "center")
      :enableClickthrough()
    right = right - 8
  end
  local name = state.capital(member.name)
  sheet.label(id .. "_name", "text", x, top, right - x, line, "<b>" .. parts.escape(parts.shorten(name, right - x, size,
    "text", true)) .. "</b>", size):enableClickthrough()
  local what = member.level and "level " .. member.level or ""
  what = leads and (what ~= "" and "Leader, " .. what or "Leader") or what:gsub("^l", "L")
  sheet.label(id .. "_what", "dim", x, top + line, inset + inner - x, line, what, size):enableClickthrough()

  for at, kind in ipairs(kinds) do
    drawGauge(self, id, member, kind, inset, top + headHigh + 8 + (at - 1) * (gaugeHigh + gap), inner, gaugeHigh)
  end
  return y + high
end

function panel:build(box)
  self.madeFor = self.textSize
  self.page = parts.scroll(box, "page", { 0, 0, "100%", "100%" })
  self.sheet = parts.sheet(self.page)
end

function panel:draw()
  -- A gauge keeps the text size it was made with.
  if self.madeFor ~= self.textSize then
    self.page:delete()
    self:build(self.box)
  end
  local size, party = self.textSize, state.party
  if party then
    local top, y = party.name and 6 + math.floor(size * 2.2) or 0, 0
    -- What is wider than the room beside the scroll bar would bring a second bar below.
    local scrolls = top + #party.members * select(4, heights(self)) > self.h
    self.wide = self.w - (scrolls and scrollBar or 0)
    if party.name then
      local big, room = math.floor(size * 1.35), self.wide - 2 * inset
      local shown = parts.shorten(party.name, room, big, "heading")
      parts.tip(self.sheet.label("title", "heading", inset, 6, room, math.floor(size * 2.2), parts.escape(shown), big),
        shown ~= party.name and party.name or nil, party.name)
      y = top
    end
    for i, member in ipairs(party.members) do
      y = drawMember(self, i, member, y)
    end
  else
    local html, lines = parts.wrap("You are not in a party.", self.w - 2 * inset, size)
    local high = math.floor(lines * size * 1.5)
    self.sheet.label("none", "dim", inset, 14, self.w - 2 * inset, high, html, size)
    local help = self.sheet.take("help", function()
      return parts.button(self.page, { 0, 0, 10, 10 }, { id = "help", text = "Party help", size = size,
        onClick = function() StickMUD.typing.press("party help") end })
    end)
    parts.place(help, inset, 14 + high + 10, parts.width("Party help", size) + 28, math.floor(size * 2.1))
  end
  self.sheet.finish()
end

panels.register(panel)
