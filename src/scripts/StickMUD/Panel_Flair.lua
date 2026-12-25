local bus, card, panels, parts, state = StickMUD.bus, StickMUD.card, StickMUD.panels, StickMUD.parts, StickMUD.state
local settings, support, tiles = StickMUD.settings, StickMUD.support, StickMUD.flairTiles
local timers, typing = StickMUD.timers, StickMUD.typing
local lower, capital = state.lower, state.capital
-- Kept from here, as another script may put a panel of its own in the place of that one.
local rowOf = panels.defs.players.row

local inset, gap, scrollBar, rowHeight = 14, 7, 12, 52
-- How many lines of the text at least stay free for the choices.
local leastLines = 9
-- The least height of the choices and of the preview of the card, and of that one without the row above it.
local leastHigh, leastAlone = 60, 40
-- For how many seconds the game may still answer what was sent. It does not answer what it refuses.
local patience = 5
local switchTitle = "Show that I support StickMUD"

local panel = { id = "flair", title = "Your flair", icon = "heart", topics = { "flair", "players", "player" },
  picks = {}, text = "", base = "" }

local onOff = { { id = "on", text = "On" }, { id = "off", text = "Off" } }

-- The parts in their order, each with its values. "called" is its name in a sentence, and "least" how wide a choice has
-- to be for its picture.
local sections = {
  { part = "card", title = "Card color", called = "the card color", note = "the band behind your portrait",
    values = { "gold", "fire", "water", "earth", "wind", "spirit" } },
  { part = "name", title = "Name", called = "the name color",
    values = { "plain", "gold", "fire", "water", "earth", "spirit" } },
  { part = "banner", title = "Banner in the list", called = "the banner", least = 76,
    values = { "none", "fire", "water", "earth", "wind", "spirit" } },
  { part = "frame", title = "Portrait frame", called = "the frame", least = 50,
    values = { "none", "line", "laurel", "thorns", "flames", "stars" } },
  { part = "scene", title = "Scene on your card", called = "the scene", least = 76,
    values = { "none", "fire", "water", "earth", "wind", "spirit" } },
  { part = "movement", title = "Movement", called = "movement",
    note = "in your scene and frame, and a light over your name",
    values = { "off", "on" }, words = { off = "Still", on = "Moving" } },
}

-- ---- What is worn and what is tried on --------------------------------------------------------------------------

local function trim(text)
  return text:match("^ *(.-) *$")
end

-- The tier that a value needs, or nil when the game does not have it.
local function need(part, value)
  return state.flair.parts[part][value]
end

function panel.wanted(part)
  return panel.picks[part] or state.flair.choices[part]
end

function panel.pick(part, value)
  panel.picks[part] = value
  panels.refresh("flair")
end

-- What the player wrote and did not send yet, or nil.
local function newWords()
  local words = trim(panel.text)
  return not state.flair.blocked and words ~= panel.base and words or nil
end

local function wordsProblem()
  local words = newWords()
  if not words then
    return nil
  end
  local letters, separator = select(2, words:gsub("[^\128-\191]", "")), typing.splits("flair words " .. words)
  if letters > state.longestWords then
    return string.format("Words can be %d characters long at most. Yours are %d.", state.longestWords, letters)
  elseif lower(words) == "off" then
    return string.format("“%s” alone would remove your words.", words)
  elseif separator then
    return string.format("Your words can't have “%s” in them, because Mudlet splits a line there.", separator)
  end
end

-- Whether others see now what the player wears of this part.
local function isSeen(part)
  local flair = state.flair
  local tier = need(part, flair.choices[part]) or 0
  return tier == 0 or flair.shown and tier <= flair.tier
end

-- The commands that make what is worn into what is tried on, each { command, part, value }, as far as the player's tier
-- goes and without those that wait for an answer. Then the highest tier that one of these needs, whether others see any
-- of it change, whether there are some that wait, and the parts above the player's tier, each { called, tier }.
local function changes()
  local commands, highest, seen, waiting, above = {}, 0, false, false, {}
  local function add(command, part, value)
    if panel.sent and panel.sent[part] == value then
      waiting = true
      return
    end
    local tier = part ~= "words" and need(part, value) or 0
    commands[#commands + 1] = { command, part, value }
    highest, seen = math.max(highest, tier), seen or part == "words" or isSeen(part)
  end
  local words = newWords()
  if words then
    add("flair words " .. (words == "" and "off" or words), "words", words)
  end
  for _, section in ipairs(sections) do
    local value = panel.picks[section.part]
    local tier = value and need(section.part, value)
    if tier and tier > state.flair.tier then
      above[#above + 1] = { section.called, tier }
    elseif value then
      add(string.format("flair %s %s", section.part, value), section.part, value)
    end
  end
  return commands, highest, seen, waiting, above
end

-- The highest tier that a part needs of those the player has chosen, and has kept when a tier ended.
local function wornTier()
  local highest = 0
  for part, value in pairs(state.flair.choices) do
    highest = math.max(highest, need(part, value) or 0)
  end
  return highest
end

-- Takes over what is in the field and what the game has said since the last drawing. Only what the player has not
-- touched goes along with the game.
local function settle(self)
  local flair = state.flair
  if self.input then
    self.text = self.input.typed()
  end
  local worn = flair.words or ""
  if self.owner ~= state.chatOwner then
    self.owner, self.picks, self.text, self.base, self.sent = state.chatOwner, {}, worn, worn, nil
  end
  if self.sent and timers.now() - self.sent.at >= patience then
    self.sent = nil
  end
  local words, sent = trim(self.text), self.sent or {}
  if words ~= sent.words then
    sent.words = nil
  end
  if flair ~= self.seen then
    -- With an answer to words still to come, the old words are ones the player went back to.
    if worn ~= self.base and (words == self.base and not sent.wrote or words == sent.words) then
      self.text = worn
    end
    -- Words are sent first, so the first answer is the one to them.
    self.seen, self.base, sent.words, sent.wrote = flair, worn, nil, nil
  end
  for part, value in pairs(self.picks) do
    local goneBack = sent[part] and sent[part] ~= value
    if value == flair.choices[part] and not goneBack or not need(part, value) then
      self.picks[part], sent[part] = nil, nil
    end
  end
end

-- The player as others would see them with all of it: as the list has them, or before it does as the status has them.
local function madeUp()
  local flair, status = state.flair, state.status
  local name = status.name or ""
  local made = { name = name, race = status.race, gender = status.gender, guild = status.guild, level = status.level }
  for _, one in ipairs(state.players) do
    if lower(one.name) == lower(name) then
      made = { name = one.name, race = one.race, gender = one.gender, guild = one.guild, level = one.level,
        tag = one.tag, staff = one.staff, away = one.away, pk = one.pk }
    end
  end
  made.tier, made.flair = flair.shown and flair.tier or 0, {}
  made.words = state.wordsOf(flair.blocked and flair.words or not flair.blocked and trim(panel.text) or nil)
  for _, section in ipairs(sections) do
    made.flair[section.part] = panel.wanted(section.part)
  end
  return made
end

-- ---- The choices ------------------------------------------------------------------------------------------------

local function fillWords(self, form)
  local flair = state.flair
  form.own(function(sheet, page, x, y, wide)
    return tiles.title(self, sheet, page, "words", "Your words", "beside your portrait and under your name", nil, x, y,
      wide)
  end)
  if flair.blocked then
    -- A page that is made anew takes the field with it.
    self.input = nil
    form.words("words_blocked", "An admin has stopped you from setting words.")
    if flair.words then
      form.buttons({ { id = "words_remove", text = "Remove my words", onClick = function()
        typing.press("flair words off", true)
      end } })
    end
    return
  end
  form.own(function(sheet, page, x, y, wide)
    local high = math.floor(self.textSize * 1.4) + 14
    self.input = sheet.take("words", function()
      return parts.input(page, "words", { x, y, wide, high }, { size = self.textSize,
        hint = string.format("Up to %d characters", state.longestWords),
        name = string.format("Your words, up to %d characters", state.longestWords),
        onEnter = function() panels.refresh("flair") end })
    end)
    parts.place(self.input, x, y, wide, high)
    if self.input.typed() ~= self.text then
      self.input:print(self.text)
    end
    return high
  end)
end

local function fill(form)
  local self, flair = panel, state.flair
  fillWords(self, form)
  for _, section in ipairs(sections) do
    local values, lowest = {}, nil
    for _, value in ipairs(section.values) do
      local tier = need(section.part, value)
      if tier then
        values[#values + 1] = value
        lowest = tier > 0 and math.min(tier, lowest or tier) or lowest
      end
    end
    if #values > 1 then
      form.gap(10)
      local tier = need(section.part, panel.wanted(section.part)) or 0
      local covered = section.part == "card" and panel.wanted("scene") ~= "none"
      form.own(function(sheet, page, x, y, wide)
        local high = tiles.title(self, sheet, page, section.part, section.title,
          covered and "your scene is in front of it" or section.note, tier > 0 and tier or lowest, x, y, wide)
        return high + tiles.draw(self, sheet, page, section, values, x, y + high, wide)
      end)
      if section.part == "movement" and panel.wanted("movement") == "on" and not settings.get("movement") then
        form.words("movement_still", "Movement is off in Settings, so nothing moves for you.", "dim")
      end
    end
  end
  if flair.tier > 0 then
    form.gap(10)
    form.switch("shown", switchTitle, onOff, flair.shown and "on" or "off", function(value)
      typing.press("flair show " .. value, true)
      -- The switch shows what the game says, not what was pressed.
      panels.refresh("flair")
    end)
    form.words("shown_says", flair.shown and "Others see your tier and what comes with it."
      or "Other players don't see your tier or what comes with it until you turn this on.", "dim")
  end
  form.gap(6)
end

-- ---- What stays in sight ----------------------------------------------------------------------------------------

-- Which part comes with which tier. Of more than two tiers only the highest is named, as it includes the others.
local function comesWith(above)
  local tiers, names, all = {}, {}, {}
  for i, one in ipairs(above) do
    local called, tier = unpack(one)
    if not names[tier] then
      names[tier], tiers[#tiers + 1] = {}, tier
    end
    all[i] = called:gsub("^the ", "")
    table.insert(names[tier], called)
  end
  table.sort(tiers)
  local low, high = tiers[1], tiers[#tiers]
  if #tiers > 2 then
    return string.format("With %s you get the %s.", support.tiers[high].name, card.together(all))
  end
  return string.format("%s %s with %s%s.", capital(card.together(names[low])),
    names[low][2] and "come" or "comes", support.tiers[low].name,
    high > low and string.format(", and %s with %s", card.together(names[high]), support.tiers[high].name) or "")
end

-- What there is to say of all that is not above the player's tier.
local function aboutRest(commands, waiting, above)
  if commands[1] then
    return "You can wear the rest now."
  elseif waiting then
    return "The rest is sent to the game."
  end
  local flair = state.flair
  local worn, kept = flair.words ~= nil, false
  for _, section in ipairs(sections) do
    local value = flair.choices[section.part]
    if not panel.picks[section.part] and value ~= section.values[1] then
      worn, kept = true, kept or (need(section.part, value) or 0) > flair.tier
    end
  end
  return string.format("You're trying %s on%s.", above[2] and "them" or "it",
    worn and not kept and ", and wearing the rest" or "")
end

-- The ids of the buttons, or none when there is nothing to do, and the sentence beside them.
local function verdict()
  local flair, problem = state.flair, wordsProblem()
  local commands, highest, seen, waiting, above = changes()
  local kept = wornTier()
  local unseen = string.format("Others see this once you turn on “%s”.", switchTitle)
  if problem then
    return {}, problem
  elseif above[1] then
    return commands[1] and { "wear", "patreon_too" } or { "patreon" },
      comesWith(above) .. " " .. aboutRest(commands, waiting, above)
  elseif commands[1] then
    return { "wear" }, highest > 0 and (flair.shown and "You can wear everything you have picked." or unseen)
      or seen and "Everyone sees this once you wear it."
      or "Others can't see this now, so nothing changes for them."
  elseif waiting then
    return {}, "Sent to the game."
  elseif kept > flair.tier then
    local name = support.tiers[kept].name
    return { "patreon" }, flair.shown
      and string.format("This is kept for you. Others see it again when you have %s.", name)
      or string.format("This is kept for you. Others see it when you have %s and turn on “%s”.", name, switchTitle)
  end
  return {}, kept > 0 and not flair.shown and unseen or "You're wearing this."
end

local function wear()
  -- The words may have changed since the button was drawn.
  settle(panel)
  if not wordsProblem() then
    for _, one in ipairs((changes())) do
      local command, part, value = unpack(one)
      if not typing.press(command, true) then
        break
      end
      panel.sent = panel.sent or {}
      panel.sent[part], panel.sent.at = value, timers.now()
      panel.sent.wrote = panel.sent.wrote or part == "words"
    end
  end
  panels.refresh("flair")
end

local buttons = {
  wear = { text = "Wear this", main = true, onClick = wear },
  patreon = { text = "See it on Patreon", main = true, tip = "Opens " .. support.address, onClick = support.open },
  -- Beside "Wear this", which is then the main one.
  patreon_too = { text = "See it on Patreon", tip = "Opens " .. support.address, onClick = support.open },
}

-- Returns how high it is.
local function drawEnd(self)
  local size, sheet, box = self.textSize, self.ending, self.endBox
  local ids, says = verdict()
  local wide, high = self.w - 2 * inset, math.floor(size * 1.9) + 2
  local x, y = inset, 10
  for _, id in ipairs(ids) do
    local what = buttons[id]
    local buttonWide = math.min(parts.width("<b>" .. what.text .. "</b>", size) + 24
      + (what.main and parts.notchWidth(high) or 0), wide)
    if x > inset and x + buttonWide > inset + wide then
      x, y = inset, y + high + 4
    end
    -- A button keeps the text size it was made with.
    local own = id .. size
    parts.place(sheet.take(own, function()
      return parts.button(box, { x, y, buttonWide, high }, { id = own, text = what.text, tip = what.tip,
        main = what.main, size = size, surface = "field", onClick = what.onClick })
    end), x, y, buttonWide, high)
    x = x + buttonWide + gap
  end
  -- The words are beside the buttons when there is room, unless all of it is lower with them below.
  local room = ids[1] and inset + wide - x - gap or wide
  local html, lines = parts.wrap(says, math.max(room, size), size)
  local below, fewer = parts.wrap(says, wide, size)
  local lineHigh = size * 1.45
  if ids[1] and (y > 10 or room < size * 10 or lines * lineHigh > high + 4 + fewer * lineHigh) then
    x, y, room, html, lines = inset, y + high + 4, wide, below, fewer
  elseif ids[1] then
    x = x + gap
  end
  local tall = math.max(math.ceil(lines * lineHigh), y == 10 and high or 0)
  sheet.take("says", function()
    local new = parts.label(box, "says", { 0, 0, 10, 10 }, "dim")
    new:setLiveRegion("polite")
    return new
  end)
  parts.tip(sheet.label("says", "dim", x, y, room, tall, html, size), nil, says)
  sheet.block("line", "line", 0, 0, self.w, 1)
  sheet.finish()
  return y + tall + 10
end

-- The card's top in at most this height, as far as it can be made that low. Returns how high it is.
local function drawCard(self, player, wide, room)
  local look, edge = self.look, card.edge(player.tier)
  local line = edge or 0
  look.player, look.size = player, self.textSize
  look.name = capital(player.name)
  look.key, look.valid = lower(player.name), true
  local high = card.preview(look, wide - 2 * line, room - 2 * line) + 2 * line
  parts.shown(self.edge, edge ~= nil)
  if edge then
    parts.style(self.edge, "popup_gold", edge)
    parts.place(self.edge, 0, 0, wide, high)
  end
  parts.place(look.box, line, line, wide - 2 * line, high - 2 * line)
  return high
end

-- ---- The panel --------------------------------------------------------------------------------------------------

function panel.available()
  return state.flair ~= nil
end

function panel:note()
  local flair = state.flair
  return flair and flair.tier > 0 and support.tiers[flair.tier].name .. ", thank you" or nil
end

function panel:build(box)
  self.input = nil
  self.row = parts.list(box, { id = "row", rowHeight = rowHeight, steady = true })
  self.view = parts.scroll(box, "look", { 0, 0, 10, 10 })
  self.edge = parts.label(self.view, "edge", { 0, 0, 10, 10 }, "text")
  local inside = parts.container(self.view.name .. "_card", self.view, { 0, 0, 10, 10 })
  self.look = { box = inside, sheet = parts.sheet(inside) }
  self.line = parts.label(box, "line", { 0, 0, 10, 1 }, "block", "line")
  self.form = parts.form(box, "form", { 0, 0, 10, 10 })
  self.endBox = parts.container(box.name .. "_end", box, { 0, 0, 10, 10 })
  self.ending = parts.sheet(self.endBox)
end

function panel:draw(topic, name)
  if topic == "player" and name and name ~= lower(state.status.name or "") then
    return
  end
  settle(self)
  -- Only the answer about a player has the honors that a card shows. Once it is there it is not asked for again.
  local own = lower(state.status.name or "")
  if not state.details[own] then
    state.player(own)
  end
  local size, player = self.textSize, madeUp()
  local one = rowOf(player)
  one.onClick = nil
  for _, mark in ipairs(one.actions) do
    mark.onClick = nil
  end
  local rowHigh, endHigh = math.floor(rowHeight * size / 14 + 0.5), drawEnd(self)
  -- With large text in a low window the choices need the room of the row.
  local fits = self.h - rowHigh - endHigh - 1 >= 2 * leastHigh
  parts.shown(self.row, fits)
  if fits then
    self.row.size = size
    parts.place(self.row, 0, 0, self.w, rowHigh)
    self.row.set({ one })
  else
    rowHigh = 0
  end

  local room = math.max(self.h - rowHigh - endHigh - leastLines * size, fits and leastHigh or leastAlone)
  local high = drawCard(self, player, self.w, room)
  if high > room then
    drawCard(self, player, self.w - scrollBar, room)
    high = room
  end
  parts.place(self.view, 0, rowHigh, self.w, high)
  local top = rowHigh + high
  parts.place(self.line, 0, top, self.w, 1)
  parts.place(self.form, 0, top + 1, self.w, math.max(self.h - top - 1 - endHigh, 1))
  self.form.draw(size, fill)
  parts.place(self.endBox, 0, self.h - endHigh, self.w, endHigh)
  panels.tabs("flair")
  -- Mudlet does not tell when somebody types into a command line of ours.
  timers.every("panel.flair", function()
    if self.input and self.input.typed() ~= self.text or self.sent and timers.now() - self.sent.at >= patience then
      panels.refresh("flair")
    end
  end)
end

function panel:away()
  card.rest(self.look)
end

bus.on("flair", "flair panel", function()
  local there = panel.available()
  if there ~= panel.known then
    panel.known = there
    panels.arrange()
  end
end)

bus.on("settings", "flair panel", function(key)
  if key == "movement" then
    panels.refresh("flair")
  end
end)

-- The status comes with every change of condition, and of all that is in it the preview shows only this.
bus.on("status", "flair panel", function()
  local status, now = state.status, {}
  for i, key in ipairs({ "name", "race", "gender", "guild", "level" }) do
    now[i] = tostring(status[key])
  end
  now = table.concat(now, "\n")
  if now ~= panel.about then
    panel.about = now
    panels.refresh("flair")
  end
end)

panels.register(panel)
