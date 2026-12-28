local panels, parts, state, timers = StickMUD.panels, StickMUD.parts, StickMUD.state, StickMUD.timers

-- The right side holds the scroll bar too.
local inset, mark = 14, 12
local portraitWidth, portraitHeight = 96, 107

local stats = { { "str", "Str" }, { "dex", "Dex" }, { "con", "Con" }, { "int", "Int" } }

-- In the order one wears them, from the head down.
local slots = {
  { "helmet", "Helmet" }, { "mask", "Mask" }, { "amulet", "Amulet" }, { "necklace", "Necklace" },
  { "shoulders", "Shoulders" }, { "cloak", "Cloak" }, { "armour", "Armor" }, { "bracers", "Bracers" },
  { "gloves", "Gloves" }, { "ring", "Ring" }, { "ring2", "Second ring" }, { "shield", "Shield" },
  { "belt", "Belt" }, { "girdle", "Girdle" }, { "leggings", "Leggings" }, { "boots", "Boots" },
}
-- What stands at the left of the rows that have a value there.
local rowWords = { "Title", "Alignment", "Clan", "Kingdom", "Quest points", "Time left", "Rooms walked", "Signed in",
  "Rank", "Post" }
local wornWords = { Yes = "worn", No = "none", Damaged = "damaged" }

-- "title" with a text after it is for lords of the sixth rank, and level 30 is the first.
local titleLevel, highest = 35, 300
-- The character's clan and kingdom seldom change, and the game says nothing when they do.
local askEvery = 300

local panel = { id = "character", title = "Character", icon = "character",
  topics = { "status", "stats", "vitals", "player", "guild" } }

local function command(words)
  return function(which)
    if which == "LeftButton" then
      StickMUD.typing.press(words)
    end
  end
end

-- 1202 as "1,202".
local function grouped(number)
  local text = string.format("%.0f", number)
  return (text:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

-- ---- Levels -----------------------------------------------------------------------------------------------------

-- The experience at which a level begins, by the game's table. It rises by a fortieth a level at the end.
local function begins(level)
  if level < 200 then
    local n = level - 1
    return 1.2 * n ^ 5 + 1.2 * n ^ 4 + 1200 * n
  end
  return begins(199) * 1.025 ^ (level - 199)
end

-- What the bar says and how full it is, and what its tooltip says.
local function progress(status)
  -- The vitals come only with a change of points or enemy, so what they say of this may be old.
  local level, left = status.level, status.nl or state.vitals.nl
  if not (level and left) then
    return
  elseif level >= highest then
    return string.format("Level %d, the highest", level)
  elseif left <= 0 then
    -- For some levels the game also asks for quest points, and does not say how many.
    return "Enough experience for level " .. level + 1, 1
  end
  local togo, goal = grouped(left) .. " experience", begins(level + 1)
  -- The game may get another table one day.
  local known = status.xp and status.nl and math.abs(status.xp + status.nl - goal) <= math.max(goal * 1e-6, 2)
  if not known then
    return togo .. " to level " .. level + 1
  end
  local part = math.max(1 - left / (goal - begins(level)), 0)
  return string.format("%d%% to level %d", math.floor(part * 100), level + 1), part, togo .. " to go"
end

-- ---- The sections -----------------------------------------------------------------------------------------------

-- A widget of the page, made when it is first needed. What a drawing does not ask for is hidden at its end.
local function take(self, id, make)
  self.made[id] = self.made[id] or make()
  self.used[id] = true
  parts.shown(self.made[id], true)
  return self.made[id]
end

local function label(self, id, kind, x, y, w, h, html, size, align)
  local made = take(self, id, function() return parts.label(self.page, id, { 0, 0, 10, 10 }, kind) end)
  parts.style(made, kind)
  parts.place(made, x, y, w, h)
  parts.write(made, html, size, align)
  return made
end

local function heading(self, id, text, y, words, tip)
  local size = math.floor(self.textSize * 1.35)
  local high = math.floor(self.textSize * 2.2)
  local made = label(self, id, words and "heading_link" or "heading", inset, y + 6, self.inner, high, text, size)
  parts.tip(made, tip, tip and text .. ". " .. tip or text)
  parts.click(made, words and command(words))
  return y + 6 + high
end

-- A row with a word at its left and a value, which may need several lines. A timed one leaves the value out of its
-- name. The word of a row that has a value must be in rowWords too, or it is not counted for the width.
local function row(self, id, word, value, y, tip, onClick, timed)
  local size, wide = self.textSize, self.wordWidth
  local html, lines = parts.wrap(value, self.inner - wide, size)
  local one = math.floor(size * 2)
  local high = math.max(one, math.floor(lines * size * 1.45) + 8)
  local base = label(self, id, onClick and "row_link" or "row", inset, y, self.inner, high, "", size)
  local name = label(self, id .. "_word", "dim", inset, y, value == "" and self.inner or wide, one,
    parts.escape(word), size)
  local text = label(self, id .. "_value", "text", inset + wide, y, self.inner - wide, high, html, size)
  if not base.ready then
    base.ready = true
    name:enableClickthrough()
    text:enableClickthrough()
  end
  parts.tip(base, tip, (timed or value == "") and word or word .. ": " .. value)
  parts.click(base, onClick)
  return y + high
end

local function drawHead(self, status, y)
  local x, size = inset, self.textSize
  if status.race then
    local portrait = take(self, "portrait", function()
      return parts.portrait(self.page, { 0, 0, 10, 10 })
    end)
    portrait.set(parts.portraitPath(status.race, status.gender))
    parts.place(portrait, inset, y, portraitWidth, portraitHeight)
    x = inset + portraitWidth + 14
  end
  local room = inset + self.inner - x
  -- A long name is written smaller before it is cut.
  local big = math.floor(size * 2.1)
  while big > size * 1.3 and parts.width(parts.escape(status.name), big, "heading") > room do
    big = big - 1
  end
  local high = math.ceil(big * 1.5)
  local shown = parts.shorten(status.name, room, big, "heading")
  local name = label(self, "name", "heading", x, y, room, high, parts.escape(shown), big)
  parts.tip(name, shown ~= status.name and status.name or nil, status.name)
  local below = y + high
  if status.level and status.race then
    local words = string.format("Level %d %s %s", status.level, status.race, status.guild or "adventurer")
    local html, lines = parts.wrap(words, room, size)
    local tall = math.floor(lines * size * 1.45)
    label(self, "who", "text", x, below + 2, room, tall, html, size)
    below = below + 2 + tall
  end
  return math.max(below, status.race and y + portraitHeight or 0) + 12
end

local function drawLevel(self)
  local words, part, tip = progress(state.status)
  if not words then
    return 0
  end
  local level = take(self, "level", function()
    return parts.gauge(self.page, { 0, 0, 10, 40 }, { id = "level", token = "or_fill", size = self.textSize })
  end)
  level.set(part, part and 1, "", words)
  level.tip(tip or words)
  return math.floor(self.textSize * 1.5) + 11
end

local function drawStats(self, y)
  local size = self.textSize
  local big = math.floor(size * 1.2)
  local cells, widest, marked = {}, 0, false
  for _, stat in ipairs(stats) do
    local id, word = stat[1], stat[2]
    local now, max = state.stats[id].now, state.stats[id].max
    if now then
      local cell = { id = id, word = word, number = max and now .. "/" .. max or tostring(now),
        mark = max and (now < max and "low" or now > max and "raised") or nil }
      cells[#cells + 1] = cell
      marked = marked or cell.mark ~= nil
      widest = math.max(widest, parts.width("<b>" .. cell.number .. "</b>", big, "mono"))
    end
  end
  if not cells[1] then
    return y
  end
  local columns = widest + 8 <= self.inner / 4 and 4 or 2
  local wide = math.floor(self.inner / columns)
  local wordHigh, numberHigh = math.floor(size * 1.4), math.floor(big * 1.4)
  local high = wordHigh + numberHigh + (marked and wordHigh or 0)
  for i, cell in ipairs(cells) do
    local x = inset + (i - 1) % columns * wide
    local top = y + math.floor((i - 1) / columns) * (high + 8)
    local base = label(self, cell.id, "text", x, top, wide, high, "", size)
    parts.tip(base, nil, string.format("%s %s%s", cell.word, cell.number, cell.mark and ", " .. cell.mark or ""))
    label(self, cell.id .. "_word", "dim", x, top, wide, wordHigh, cell.word, size)
    label(self, cell.id .. "_number", "mono", x, top + wordHigh, wide, numberHigh, "<b>" .. cell.number .. "</b>", big)
    if cell.mark then
      label(self, cell.id .. "_mark", "text", x, top + wordHigh + numberHigh, wide, wordHigh, cell.mark, size)
    end
  end
  return y + math.ceil(#cells / columns) * (high + 8) + 4
end

local function bar(self, id, word, value, part, y, tip)
  local gauge = take(self, id, function()
    return parts.gauge(self.page, { 0, 0, 10, 40 }, { id = id, token = "or_fill", size = self.textSize, wordy = true })
  end)
  local high = math.floor(self.textSize * 1.5) + 11
  parts.place(gauge, inset, y, self.inner, high)
  gauge.set(part, part and 1, value, word)
  gauge.tip(tip)
  return y + high + 6
end

local function powerName(power)
  return power.note and power.name .. " (" .. power.note .. ")" or power.name
end

-- The guild's level, and what the guild itself gives. A game that does not tell of it shows no section.
local function drawGuild(self, guild, y)
  if not guild then
    return y
  end
  y = heading(self, "guild", "Guild", y, "score guild", "See more about it") + 2
  if guild.level then
    local percent = guild.percent and string.format("%.2f%%", guild.percent)
    y = bar(self, "guild_level", "Guild level " .. guild.level, percent or "", percent and guild.percent / 100, y,
      percent and percent .. " to guild level " .. guild.level + 1)
  end
  if guild.rank then
    y = row(self, "rank", "Rank", guild.rank, y)
  end
  if guild.post then
    y = row(self, "post", "Post", guild.post, y)
  end
  for i, power in ipairs(guild.powers) do
    local name = powerName(power)
    if power.share then
      local tip = string.format("%s: %s, step %d of %d", name, power.value, power.step, power.steps)
        .. (power.percent and string.format(", %d%% to the next", power.percent) or "")
      -- The line under a row needs some air before the words of a bar.
      y = bar(self, "power_bar_" .. i, name, power.value, power.share, y + 6, tip)
    else
      y = row(self, "power_" .. i, parts.shorten(name, self.wordWidth - 16, self.textSize), power.value, y)
    end
  end
  return y
end

local function standing(details)
  local clan, kingdom = details.clanName or details.clan, table.concat(details.kingdoms or {}, ", ")
  return clan and clan .. (details.clanLeader and ", leader" or ""),
    kingdom ~= "" and kingdom .. (details.nobleTitle and ", " .. details.nobleTitle or "") or nil
end

local function drawFacts(self, status, y)
  local clan, kingdom = standing(status.name and state.details[state.lower(status.name)] or {})
  if status.title then
    local may = (status.level or 0) >= titleLevel
    y = row(self, "title", "Title", status.title, y, may and "Write a new title" or nil, may and function(which)
      if which == "LeftButton" then
        StickMUD.typing.lead("title")
      end
    end or nil)
  end
  if status.align then
    y = row(self, "align", "Alignment", status.align, y)
  end
  if clan then
    y = row(self, "clan", "Clan", clan, y)
  end
  if kingdom then
    y = row(self, "kingdom", "Kingdom", kingdom, y)
  end
  if status.qp then
    y = row(self, "quests", "Quest points", grouped(status.qp), y, "List your quests", command("quests"))
  end
  return y
end

local function drawConditions(self, status, y)
  if not status.conditions[1] then
    return y
  end
  y = heading(self, "conditions", "Conditions", y, "conditions", "See more about them") + 2
  local size = self.textSize
  local high, x = math.floor(size * 2), inset
  for _, condition in ipairs(status.conditions) do
    local id = "condition_" .. condition.id
    local chip = take(self, id, function()
      return parts.button(self.page, { 0, 0, 10, 10 }, { id = id, text = condition.word, icon = condition.id,
        size = size, onClick = function() StickMUD.typing.press("conditions") end })
    end)
    local wide = parts.width(condition.word, size) + 18 + 6 + 20
    if x > inset and x + wide > inset + self.inner then
      x, y = inset, y + high + 6
    end
    parts.place(chip, x, y, wide, high)
    x = x + wide + 6
  end
  return y + high + 6
end

local function drawEquipment(self, status, y)
  if not next(status.equipment) then
    return y
  end
  y = heading(self, "equipment", "Equipment", y, "equipment", "See what you wear and wield") + 2
  local gap = 4
  local columns = (self.inner + gap) / 8 - gap >= 28 and 8 or 6
  local side = math.min(math.floor((self.inner + gap) / columns) - gap, 40)
  local at = 0
  for _, slot in ipairs(slots) do
    local worn = status.equipment[slot[1]]
    if worn then
      local id = "slot_" .. slot[1]
      local x, top = inset + at % columns * (side + gap), y + math.floor(at / columns) * (side + gap)
      local has = worn ~= "No"
      local tile = label(self, id, has and "button" or "spot", x, top, side, side, "", self.textSize)
      parts.tip(tile, slot[2] .. ": " .. wornWords[worn])
      parts.click(tile, command("equipment"))
      local pad = math.floor(side * 0.18)
      local icon = take(self, id .. "_icon", function()
        return parts.icon(slot[1], self.page, { 0, 0, 10, 10 }, "ink", id .. "_icon")
      end)
      icon.setToken(has and "ink" or "dim")
      parts.place(icon, x + pad, top + pad, side - 2 * pad, side - 2 * pad)
      if worn == "Damaged" then
        local damaged = take(self, id .. "_damaged", function()
          return parts.icon("bad", self.page, { 0, 0, mark, mark }, "fire_tint", id .. "_damaged")
        end)
        parts.place(damaged, x + side - mark - 1, top + 1, mark, mark)
      end
      at = at + 1
    end
  end
  return y + math.ceil(at / columns) * (side + gap) + 4
end

local function step(self, id, word, what, y)
  local part = what.complete and 100 or what.progress or 0
  return bar(self, id, word, what.complete and "done" or string.format("%d%%", part), part / 100, y)
end

local function timeLeft()
  local ends = state.status.incentive and state.status.incentive.ends
  local left = ends and ends - timers.now() or 0
  return left > 0 and timers.text(left) or nil
end

local function timeSince()
  return state.signedIn and timers.text(math.floor(timers.now() - state.signedIn)) or nil
end

local function drawIncentive(self, incentive, y)
  if not incentive then
    return y
  end
  y = heading(self, "incentive", "Daily incentive", y) + 2
  if not incentive.active then
    return row(self, "left", "Not begun yet", "", y)
  end
  y = step(self, "base", "Reward", incentive.base, y)
  for i, milestone in ipairs(incentive.milestones) do
    y = step(self, "m" .. i, "Milestone " .. i, milestone, y)
  end
  local left = timeLeft()
  return left and row(self, "left", "Time left", left, y, nil, nil, true) or y
end

local function drawSession(self, status, y)
  local since = timeSince()
  if not (status.rooms or since) then
    return y
  end
  y = heading(self, "session", "This session", y, "session status", "See more about it")
  if status.rooms then
    y = row(self, "rooms", "Rooms walked", grouped(status.rooms), y)
  end
  return since and row(self, "since", "Signed in", since, y, nil, nil, true) or y
end

-- ---- The panel --------------------------------------------------------------------------------------------------

-- Only the times change with the seconds. One that is over goes with its row.
local function tick(self)
  for id, value in pairs({ left = timeLeft() or false, since = timeSince() or false }) do
    if self.used[id] and state.connected then
      if value then
        parts.write(self.made[id .. "_value"], value, self.textSize)
      elseif id == "since" or state.status.incentive.active then
        panels.refresh("character")
      end
    end
  end
end

local function askDetails(self, name)
  local now = timers.now()
  if name and state.connected and (self.askedFor ~= name or now - self.askedAt >= askEvery) then
    self.askedFor, self.askedAt = name, now
    state.player(name)
  end
end

function panel:build(box)
  self.made, self.used, self.madeFor = {}, {}, self.textSize
  self.page = parts.scroll(box, "page", { 0, 0, "100%", "100%" })
end

function panel:draw(topic, who)
  local status = state.status
  if topic == "vitals" and self.used.level and state.vitals.nl then
    drawLevel(self)
    return
  elseif topic == "player" and who and who ~= state.lower(status.name or "") then
    return
  end
  -- A gauge and a button keep the text size they were made with.
  if self.madeFor ~= self.textSize then
    self.page:delete()
    self:build(self.box)
  end
  self.used = {}
  self.inner = self.w - 2 * inset
  self.wordWidth = 0
  for _, word in ipairs(rowWords) do
    self.wordWidth = math.max(self.wordWidth, parts.width(word, self.textSize) + 16)
  end
  -- The name of a guild's power comes from the game, so it never takes more than its half.
  for _, power in ipairs(state.guild and state.guild.powers or {}) do
    if not power.share then
      local wide = parts.width(parts.escape(powerName(power)), self.textSize) + 16
      self.wordWidth = math.max(self.wordWidth, math.min(wide, math.floor(self.inner / 2)))
    end
  end
  local y = 14
  if status.name then
    askDetails(self, status.name)
    y = drawHead(self, status, y)
    local high = drawLevel(self)
    if high > 0 then
      parts.place(self.made.level, inset, y, self.inner, high)
      y = y + high + 14
    end
    y = drawStats(self, y)
    y = drawGuild(self, state.guild, y)
    y = drawFacts(self, status, y)
    y = drawConditions(self, status, y)
    y = drawEquipment(self, status, y)
    y = drawIncentive(self, status.incentive, y)
    drawSession(self, status, y)
  else
    local html, lines = parts.wrap("Who you are shows here.", self.inner, self.textSize)
    label(self, "empty", "dim", inset, y, self.inner, math.floor(lines * self.textSize * 1.5), html, self.textSize)
  end
  for id, widget in pairs(self.made) do
    parts.shown(widget, self.used[id] == true)
  end
  if self.used.left or self.used.since then
    timers.every("panel.character", function() tick(self) end)
  else
    timers.stop("panel.character")
  end
end

-- A new connection has none of the answers, so they are asked for again.
StickMUD.bus.on("connected", "character page", function()
  if not state.connected then
    panel.askedFor = nil
  end
end)

panels.register(panel)
