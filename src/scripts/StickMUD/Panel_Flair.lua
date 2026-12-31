local bus, card, panels, parts, state = StickMUD.bus, StickMUD.card, StickMUD.panels, StickMUD.parts, StickMUD.state
local finery, looks, settings, support = StickMUD.finery, StickMUD.looks, StickMUD.settings, StickMUD.support
local tiles = StickMUD.flairTiles
local timers, typing = StickMUD.timers, StickMUD.typing
local lower, capital = state.lower, state.capital
-- Kept from here, as another script may put a panel of its own in the place of that one.
local rowOf = panels.defs.players.row

local inset, gap, scrollBar, rowHeight = 14, 7, 12, 52
-- With less height than this left for the preview the row above it goes. If that does not give it as much, it scrolls
-- and is as high as the second.
local wholePreview, scrolledPreview = 120, 150
-- The preview's card gets this width before its edge has more than the least room at each side, up to all of it.
local leastCard, leastSide, edgeSide = 256, 14, 50
-- How wide a card is in the window: the crest stays as large against the preview's card as against that one.
local usualCard = 380
-- With less of an edge above the card, or less room for a line of words, its head is drawn in the small way.
local leastTop, leastWords = 65, 4.6
-- For how many seconds the game may still answer what was sent. It does not answer what it refuses.
local patience = 5
local switchTitle = "Show that I support StickMUD"
local unseen = string.format("Others see this once you turn on “%s”.", switchTitle)
-- For when some of what the player has on stays unseen after that, too.
local unseenChanges = string.format("Others see your changes once you turn on “%s”.", switchTitle)
-- For when some of them are seen at once.
local unseenSome = string.format("Others see some of your changes only once you turn on “%s”.", switchTitle)
local othersGo = "You can make other changes now."
-- Of what is kept beside something that others see with the switch alone.
local keptBeside = "Some of this is kept until you have %s. Others see all the rest once you turn on “%s”."
local tooLong = "Words can be %d characters long at most. Yours are %d."
local splitsLine = "Your words can't have “%s” in them, because Mudlet splits a line there."
local howToLink = "Do you support StickMUD already? Type “link discord” in the game, and then “link share yes”. Your "
  .. "tier can take some hours to show."

local panel = { id = "flair", title = "Your flair", icon = "heart", topics = { "flair", "players", "player" },
  picks = {}, text = "", base = "" }

local onOff = { { id = "on", text = "On" }, { id = "off", text = "Off" } }

-- The parts in the order of their tiers. "called" is a part's name in a sentence, "least" how wide a choice has to be
-- for its picture, and "wider" the note in a game that has edges.
local sections = {
  { part = "card", title = "Card color", called = "the card color", note = "the band behind your portrait" },
  { part = "name", title = "Name", called = "the name color" },
  { part = "banner", title = "Banner in the list", called = "the banner", least = 76 },
  { part = "frame", title = "Portrait frame", called = "the frame", least = 50 },
  { part = "scene", title = "Scene on your card", called = "the scene", least = 76 },
  { part = "movement", title = "Movement", called = "movement",
    note = "in your scene and frame, and a light over your name",
    wider = "in scene, frame and edge, and a light on your name", words = { off = "Still", on = "Moving" } },
  { part = "edge", title = "Edge around your card", called = "the edge", least = 76, note = "moves with movement on" },
  { part = "crest", title = "Crest on your card", called = "the crest", least = 76, note = "at its top" },
  { part = "sweep", title = "Sweep across your card", called = "the sweep", least = 76, note = "when it opens" },
}

-- ---- What is worn and what is tried on --------------------------------------------------------------------------

-- Two systems give the player's flair. With flair.service it comes from the supporter service, which gets all changes
-- in one request and says how that went. Without, the game has it. It gets a command for each change, and tells of no
-- refusal.

-- Whether the service has not answered a save yet.
local function isSaving()
  return state.saving ~= nil and state.saving.doing == "saving"
end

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
  looks.heard()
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
    return tooLong:format(state.longestWords, letters)
  elseif state.flair.service then
    return nil
  elseif lower(words) == "off" then
    return string.format("“%s” alone would remove your words.", words)
  elseif separator then
    return splitsLine:format(separator)
  end
end

-- Whether others see now what the player wears of this part.
local function isSeen(part)
  local flair = state.flair
  local tier = need(part, flair.choices[part]) or 0
  return tier == 0 or flair.shown and tier <= flair.tier
end

-- What makes what is worn into what is tried on, each { part, value } and the words first, as far as the player's tier
-- goes and without what waits for an answer. Then the highest tier that one of these needs, whether others see any of
-- it change, whether there are some that wait, the parts above the player's tier, each { called, tier }, and whether
-- others see some of it change with the switch off too. While the service saves, all waits.
local function changes()
  local made, highest, seen, waiting, above, free = {}, 0, false, isSaving(), {}, false
  local function add(part, value)
    if isSaving() or panel.sent and panel.sent[part] == value then
      waiting = true
      return
    end
    local tier = part ~= "words" and need(part, value) or 0
    made[#made + 1] = { part, value }
    highest, seen = math.max(highest, tier), seen or part == "words" or isSeen(part)
    free = free or part == "words" or tier == 0 and need(part, state.flair.choices[part]) == 0
  end
  local words = newWords()
  if words then
    add("words", words)
  end
  for _, section in ipairs(sections) do
    local value = panel.picks[section.part]
    local tier = value and need(section.part, value)
    if tier and tier > state.flair.tier then
      above[#above + 1] = { section.called, tier }
    elseif value then
      add(section.part, value)
    end
  end
  return made, highest, seen, waiting, above, free
end

-- The highest tier that a part needs of those the player has chosen, and has kept when a tier ended.
local function wornTier()
  local highest = 0
  for part, value in pairs(state.flair.choices) do
    highest = math.max(highest, need(part, value) or 0)
  end
  return highest
end

-- Whether the game has had its time to answer. The service always says how a save ended.
local function isOver(sent)
  return sent ~= nil and not sent.service and timers.now() - sent.at >= patience
end

-- Takes over what is in the field and what the game or the service has said since the last drawing. Only what the
-- player has not touched goes along with them.
local function settle(self)
  local flair = state.flair
  if self.input then
    self.text = self.input.typed()
  end
  local worn = flair.words or ""
  if self.owner ~= state.chatOwner then
    self.owner, self.picks, self.text, self.base, self.sent = state.chatOwner, {}, worn, worn, nil
  end
  -- What was sent in the other system has no answer to wait for.
  if isOver(self.sent) or self.sent and self.sent.service ~= flair.service then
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
  if self.sent and self.sent.service and not isSaving() then
    self.sent = nil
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
  local tier = flair.shown and flair.tier or 0
  made.heart, made.line, made.flair = tier >= flair.marks.heart, tier >= flair.marks.line, {}
  made.words = state.wordsOf(flair.blocked and flair.words or not flair.blocked and trim(panel.text) or nil)
  for _, section in ipairs(sections) do
    made.flair[section.part] = panel.wanted(section.part)
  end
  return made
end

-- ---- The choices ------------------------------------------------------------------------------------------------

-- What a short end's sentence can be: with a tier's name, or without.
local shorter = {
  comes = "With %s you can wear all of it.", rest = "Some of it comes with %s. You can wear the rest now.",
  others = "Some of it comes with %s. You can make other changes now.",
  again = "Others see this again when you have %s.",
  both = "Others see this when you have %s and show that you support StickMUD.",
  againAll = "Others see all of this again when you have %s.",
  bothAll = "Others see all of this when you have %s and show your support.",
  beside = "Show your support, and others see all but what needs %s.",
  some = "Others see some of your changes only when you show your support.",
}

-- Draws the sentence on the page or at the end: at is { x, y, wide, high, html }. Mudlet announces a live region's new
-- text, so a label that takes over a sentence gets its text before it is one. So does any label with self.quiet, for a
-- sentence that nobody has to hear of.
local function drawSays(self, sheet, parent, at, tip, whole)
  local label = sheet.take("says", function()
    return parts.label(parent, "says", { 0, 0, 10, 10 }, "dim")
  end)
  local x, y, wide, high, html = unpack(at)
  local other = self.saysLabel ~= label or self.quiet
  if other then
    label:setLiveRegion((self.quiet or self.said == whole) and "off" or "polite")
  end
  parts.tip(sheet.label("says", "dim", x, y, wide, high, html, self.textSize), tip, whole)
  if other then
    label:setLiveRegion("polite")
  end
  self.saysLabel, self.said, self.quiet = label, whole, nil
end

-- How many lines the sentence of a short end can have in this width. As many are always kept for it.
local function mostLines(self, wide)
  local size, most, tiers = self.textSize, 1, support.list()
  if self.lines and self.lines.wide == wide and self.lines.size == size and self.lines.tiers == tiers then
    return self.lines.most
  end
  local function count(says)
    most = math.max(most, (select(2, parts.wrap(says, wide, size))))
  end
  for _, tier in ipairs(tiers) do
    for _, one in pairs(shorter) do
      count(one:format(tier.name))
    end
  end
  for _, one in ipairs(state.flair.service and looks.sentences or {}) do
    count(one)
  end
  count(unseen)
  count(unseenChanges)
  count(splitsLine:format(";;"))
  count(tooLong:format(state.longestWords, 999))
  self.lines = { wide = wide, size = size, tiers = tiers, most = most }
  return most
end

-- The sentence of a short end. Its tip and its spoken name have the longer one, but the short one is announced.
local function fillSays(self, form, says, whole)
  form.own(function(sheet, page, x, y, wide)
    local html, lines = parts.wrap(says, wide, self.textSize)
    local lineHigh = self.textSize * 1.45
    drawSays(self, sheet, page, { x, y, wide, math.ceil(lines * lineHigh), html },
      says ~= whole and whole or nil, whole)
    return math.ceil(math.max(lines, mostLines(self, wide)) * lineHigh) + 4
  end)
end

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
        -- A click can come before the panel is drawn without the look.
        if not state.flair then
          return
        elseif state.flair.service then
          looks.save({ words = "" })
        else
          typing.press("flair words off", true)
        end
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

local function play()
  local flair = panel.look.player.flair
  if card.moves(flair) then
    panel.finery.sweep(panel.at, flair.sweep)
  end
end

local function fillPlay(form)
  local worn = panel.wanted("sweep") ~= "none"
  local says, why = "It goes over your card once, each time somebody opens it.", nil
  if panel.wanted("movement") ~= "on" then
    why = "It plays only with movement on. Choose “Moving” under Movement."
  elseif not settings.get("movement") then
    why = "Movement is off in Settings, so it doesn't play for you. Turn it on there to see it."
  end
  form.own(function(sheet, page, x, y)
    local high = math.floor(panel.textSize * 1.9) + 2
    local button = sheet[worn and "take" or "ready"]("sweep_play", function()
      return parts.button(page, { x, y, 10, high }, { id = "sweep_play", text = "Play", size = panel.textSize,
        onClick = play })
    end)
    if not worn then
      return 0
    end
    button.setText("Play", why or "Play it on the card above", why and "Play. " .. why)
    parts.place(button, x, y, parts.width("Play", panel.textSize) + 24, high)
    return high + 6
  end)
  if worn then
    form.words("sweep_says", why or says, "dim")
  end
end

local function fill(form)
  local self, flair = panel, state.flair
  if self.plan.short then
    fillSays(self, form, self.plan.shown, self.plan.says)
  end
  if flair.service and flair.tier == 0 then
    form.words("link", howToLink, "dim")
    form.gap(6)
  end
  fillWords(self, form)
  for _, section in ipairs(sections) do
    local values, lowest, tiers = {}, nil, {}
    for _, value in ipairs(state.looks[section.part]) do
      local tier = need(section.part, value)
      if tier then
        values[#values + 1] = value
        if tier > 0 then
          lowest, tiers[tier] = math.min(tier, lowest or tier), true
        end
      end
    end
    if #values > 1 then
      form.gap(10)
      local tier = need(section.part, panel.wanted(section.part)) or 0
      local covered = section.part == "card" and panel.wanted("scene") ~= "none"
      local note = covered and "your scene is in front of it" or need("edge", "none") and section.wider or section.note
      form.own(function(sheet, page, x, y, wide)
        local high = tiles.title(self, sheet, page, section.part, section.title, note,
          tier > 0 and tier or lowest, x, y, wide, tiers)
        return high + tiles.draw(self, sheet, page, section, values, x, y + high, wide)
      end)
      if section.part == "movement" and panel.wanted("movement") == "on" and not settings.get("movement") then
        form.words("movement_still", "Movement is off in Settings, so nothing moves for you.", "dim")
      elseif section.part == "movement" and panel.wanted("movement") == "on" and panel.wanted("frame") ~= "none"
        and panel.plan.small then
        form.words("frame_still", "Your frame moves on your card. The preview is too small for that.", "dim")
      elseif section.part == "edge" and panel.wanted("edge") ~= "none" and panel.wanted("movement") ~= "on" then
        form.words("edge_still", "It stands still until you choose “Moving” under Movement.", "dim")
      elseif section.part == "sweep" then
        fillPlay(form)
      end
    end
  end
  if flair.tier > 0 then
    form.gap(10)
    form.switch("shown", switchTitle, onOff, flair.shown and "on" or "off", function(value)
      if not state.flair then
        return
      elseif state.flair.service then
        looks.save({ shown = value == "on" })
      else
        typing.press("flair show " .. value, true)
      end
      -- The switch shows what the game or the service says, not what was pressed.
      panels.refresh("flair")
    end)
    form.words("shown_says", flair.shown and "Others see your tier and what comes with it."
      or "Other players don't see your tier or what comes with it until you turn this on.", "dim")
  end
  form.gap(6)
end

-- ---- What stays in sight ----------------------------------------------------------------------------------------

local allWith = "With %s you get the %s."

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
    return allWith:format(support.list()[high].name, card.together(all))
  end
  return string.format("%s %s with %s%s.", capital(card.together(names[low])),
    names[low][2] and "come" or "comes", support.list()[low].name,
    high > low and string.format(", and %s with %s", card.together(names[high]), support.list()[high].name) or "")
end

-- What there is to say beside the parts that need a higher tier. lapsed is whether some of these are kept from a tier
-- that ended.
local function aboutRest(made, waiting, above, lapsed)
  if made[1] then
    return lapsed and othersGo or "You can wear the rest now."
  elseif isSaving() then
    return "Saving."
  elseif waiting then
    return lapsed and "Your other changes are sent." or "The rest is sent to the game."
  elseif lapsed then
    return "Some of it is kept for you."
  end
  local worn = state.flair.words ~= nil
  for _, section in ipairs(sections) do
    worn = worn or not panel.picks[section.part]
      and state.flair.choices[section.part] ~= state.looks[section.part][1]
  end
  return worn and "You're wearing the rest." or above[2] and "You're trying them on." or "You're trying it on."
end

-- What there is to say of what is kept when nothing is tried on, and the shorter sentence.
local function keptSays(name)
  local flair = state.flair
  -- Whether something else is on, and whether that needs the switch.
  local beside, switched = flair.words ~= nil, false
  for _, section in ipairs(sections) do
    local value = flair.choices[section.part]
    local tier = need(section.part, value) or 0
    if value ~= state.looks[section.part][1] and tier <= flair.tier then
      beside, switched = true, switched or tier > 0
    end
  end
  local some, it = beside and "Some of this" or "This", beside and "that" or "it"
  if flair.shown then
    return string.format("%s is kept for you. Others see %s again when you have %s.", some, it, name),
      shorter[beside and "againAll" or "again"]:format(name)
  elseif switched then
    return keptBeside:format(name, switchTitle), shorter.beside:format(name)
  end
  return string.format("%s is kept for you. Others see %s when you have %s and turn on “%s”.", some, it, name,
    switchTitle), shorter[beside and "bothAll" or "both"]:format(name)
end

-- The ids of the buttons, or none when there is nothing to do, the sentence beside them, and a shorter one if there is.
local function judged()
  local flair, problem = state.flair, wordsProblem()
  local made, highest, seen, waiting, above, free = changes()
  local kept = wornTier()
  -- All on the preview that needs a higher tier, picked or kept from one that ended. Then the highest of these tiers,
  -- whether some of it is kept, and whether others see all that no pick replaces.
  local locked, needed, lapsed, open = {}, 0, false, true
  for _, section in ipairs(sections) do
    local tier, picked = need(section.part, panel.wanted(section.part)) or 0, panel.picks[section.part]
    if tier > flair.tier then
      locked[#locked + 1] = { section.called, tier }
      needed, lapsed = math.max(needed, tier), lapsed or not picked
    end
    open = open and (picked ~= nil or isSeen(section.part))
  end
  if problem then
    return {}, isSaving() and "Saving. " .. problem or problem
  elseif above[1] then
    return made[1] and { "wear", "patreon_too" } or { "patreon" },
      comesWith(locked) .. " " .. aboutRest(made, waiting, above, lapsed),
      shorter[not made[1] and "comes" or lapsed and "others" or "rest"]:format(support.list()[needed].name)
  elseif made[1] then
    if highest > 0 and free and not flair.shown then
      return { "wear" }, unseenSome, shorter.some
    end
    return { "wear" }, highest > 0 and (flair.shown and "You can wear everything you have picked."
      or lapsed and unseenChanges or unseen)
      or seen and (open and "Everyone sees this once you wear it." or "Everyone sees your changes once you wear them.")
      or "Others can't see this now, so nothing changes for them."
  elseif waiting then
    return {}, isSaving() and "Saving." or "Sent to the game."
  elseif kept > flair.tier then
    return { "patreon" }, keptSays(support.list()[kept].name)
  end
  return {}, kept > 0 and not flair.shown and unseen or "You're wearing this."
end

-- The same, with how a save ended in place of the sentence until the player goes on.
local function verdict()
  local ids, says, less = judged()
  local said, problem = state.saving and state.saving.said, wordsProblem()
  if said then
    return ids, problem and said .. " " .. problem or said
  end
  return ids, says, less
end

-- All of it goes to the service at once.
local function save(made)
  local change, sent = { choices = {} }, { service = true }
  for _, one in ipairs(made) do
    local part, value = unpack(one)
    sent[part] = value
    if part == "words" then
      change.words, sent.wrote = value, true
    else
      change.choices[part] = value
    end
  end
  if looks.save(change) then
    panel.sent = sent
  end
end

local function wear()
  if not state.flair then
    return
  end
  -- The words may have changed since the button was drawn.
  settle(panel)
  local made = changes()
  if wordsProblem() then
    made = {}
  end
  if state.flair.service then
    save(made)
  else
    for _, one in ipairs(made) do
      local part, value = unpack(one)
      local command = string.format("flair %s %s", part, part == "words" and value == "" and "off" or value)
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

-- With more than one place to support the game, "Support StickMUD" has them all.
local function hasPlaces()
  local sent = looks.tiers()
  return sent ~= nil and #sent.links > 1
end

local function seeTiers()
  if hasPlaces() then
    panels.open("support")
  else
    support.open()
  end
end

local buttons = {
  wear = { text = "Wear this", main = true, onClick = wear },
  patreon = { main = true, onClick = seeTiers },
  -- Beside "Wear this", which is then the main one.
  patreon_too = { onClick = seeTiers },
}

local bothButtons = { "wear", "patreon_too" }

local function textOf(id, short)
  if buttons[id].text then
    return buttons[id].text
  elseif hasPlaces() then
    return short and id == "patreon_too" and "Tiers" or "See the tiers"
  end
  return short and id == "patreon_too" and "Patreon" or "See it on Patreon"
end

local function tipOf(id)
  if buttons[id].text then
    return nil
  end
  return "Opens " .. (hasPlaces() and "“Support StickMUD”" or support.address)
end

-- The places of these buttons, how high one is, and where the next one would stand.
local function layButtons(self, ids, size, short)
  local wide, high = self.w - 2 * inset, math.floor(size * 1.9) + 2
  local x, y, places = inset, 10, {}
  for i, id in ipairs(ids) do
    local buttonWide = math.min(parts.width("<b>" .. textOf(id, short) .. "</b>", size) + 24
      + (buttons[id].main and parts.notchWidth(high) or 0), wide)
    if x > inset and x + buttonWide > inset + wide then
      x, y = inset, y + high + 4
    end
    places[i] = { x, y, buttonWide, high }
    x = x + buttonWide + gap
  end
  return places, high, x, y
end

-- Where the buttons and the sentence stand: the buttons' places, the sentence's, and how high all of it is.
local function layEnd(self, ids, says)
  local size, wide = self.textSize, self.w - 2 * inset
  local places, high, x, y = layButtons(self, ids, size)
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
  return places, { x, y, room, tall, html }, y + tall + 10
end

-- How high the end is at most, and when that is too much of the panel, the text size of a short end: one that has only
-- the buttons, side by side, and is always as high. Its sentence is then at the top of the choices.
local function plannedEnd(self)
  local size, all, tiers = self.textSize, {}, support.list()
  for _, section in ipairs(sections) do
    -- Each card color is free.
    if section.part ~= "card" then
      all[#all + 1] = section.called:gsub("^the ", "")
    end
  end
  local name = tiers[#tiers].name
  -- The last name of the package's own list is not its longest. For that list the end stays as high as it always was.
  for _, tier in ipairs(state.flair.tiers or {}) do
    if parts.width(parts.escape(tier.name), size) > parts.width(parts.escape(name), size) then
      name = tier.name
    end
  end
  local says = allWith:format(name, card.together(all))
  local _, _, high = layEnd(self, bothButtons, says .. " " .. othersGo)
  -- Up to the usual text size the sentence may take more, as the choices still have enough beside it.
  if high <= self.h * (size <= 14 and 0.4 or 0.25) then
    return high
  end
  local _, tall, _, y = layButtons(self, bothButtons, size, true)
  while y > 10 and size > 10 do
    size = size - 1
    _, tall, _, y = layButtons(self, bothButtons, size, true)
  end
  return y + tall + 10, size
end

-- Returns how high it is.
local function drawEnd(self, plan, ids, says)
  local short, sheet, box = plan.short, self.ending, self.endBox
  local size = short or self.textSize
  local places, words, high
  if short then
    places, high = layButtons(self, ids, size, true), plan.endHigh
  else
    places, words, high = layEnd(self, ids, says)
  end
  for i, id in ipairs(ids) do
    local what, tip, x, y, wide, tall = buttons[id], tipOf(id), unpack(places[i])
    -- A button keeps the text size it was made with.
    local own = id .. size
    local button = sheet.take(own, function()
      return parts.button(box, { x, y, wide, tall }, { id = own, text = textOf(id), tip = tip,
        main = what.main, size = size, surface = "field", onClick = what.onClick })
    end)
    button.setText(textOf(id, short), tip or short and says, short and textOf(id) .. ". " .. (tip or says))
    parts.place(button, x, y, wide, tall)
  end
  if words then
    drawSays(self, sheet, box, words, nil, says)
  end
  sheet.block("line", "line", 0, 0, self.w, 1)
  sheet.finish()
  return high
end

-- ---- The preview of the card ------------------------------------------------------------------------------------

-- How the preview is laid out in a panel of this size. It goes by all that can be tried on, not by what is: the choices
-- would else move away under the mouse. They get half of what is above the end when that is at its highest.
local function planned(self)
  local size, crest = self.textSize, parts.themeSizes.crest
  local endHigh, short = plannedEnd(self)
  local rowHigh = math.floor(rowHeight * size / 14 + 0.5)
  local half = math.floor((self.h - endHigh) / 2) - 1
  if half - rowHigh < wholePreview then
    rowHigh = 0
  end
  local high = math.max(half - rowHigh, 1)
  local whole = high < wholePreview and scrolledPreview or high
  local wide = self.w - (whole > high and scrollBar or 0)
  -- In a narrow panel the edge's outer ends are cut off at the sides.
  local side = math.min(edgeSide, math.floor(wide * 0.11), math.max(math.floor((wide - leastCard) / 2), leastSide))
  -- With room for the gold line of the higher tiers.
  local across, head = wide - 2 * side, card.briefHigh(size) + card.edge(true)
  local widest = math.floor(crest.line * math.min(across / usualCard, 1))
  local top, small = math.min(whole - head, widest), nil
  -- More would only be empty.
  local most = head + card.sceneDrop
  if top < leastTop or across - card.besideWords < leastWords * size then
    top = math.min(math.floor(whole * 0.4), widest)
    small, most = card.smallPart(across, whole - top)
  end
  whole = math.min(whole, top + most)
  high = math.min(high, whole)
  return { rowHigh = rowHigh, high = high, whole = whole, wide = wide, side = side, top = top, crest = top / crest.line,
    small = small, short = short, endHigh = endHigh }
end

-- The card's top, with its edge and its crest. Returns the card's box as far as it is in sight.
local function drawCard(self, player, plan)
  local look, edge = self.look, card.edge(player.line)
  local line = edge or 0
  local side, top = finery.margins(player.flair, plan.crest)
  side, top = math.min(side, plan.side), math.min(top, plan.top)
  -- The card goes on below what is in sight, so its edge has no lower side here.
  local at = { x = side, y = top, w = plan.wide - 2 * side, h = plan.whole - top, more = 60 }
  look.player, look.size = player, self.textSize
  look.name = capital(player.name)
  look.key, look.valid = lower(player.name), true
  if plan.small then
    card.small(look, at.w - 2 * line, at.h - line, plan.small, plan.rowHigh == 0)
  else
    card.preview(look, at.w - 2 * line, at.h - line)
  end
  parts.shown(self.edge, edge ~= nil)
  if edge then
    parts.style(self.edge, "popup_gold_open", edge)
    parts.place(self.edge, at.x, at.y, at.w, at.h)
  end
  parts.place(look.box, at.x + line, at.y + line, at.w - 2 * line, at.h - line)
  return at
end

-- ---- The panel --------------------------------------------------------------------------------------------------

-- With the service it is there before the look is.
function panel.available()
  return state.look ~= nil or state.flair ~= nil
end

function panel:note()
  local flair = state.flair
  return flair and flair.tier > 0 and support.list()[flair.tier].name .. ", thank you" or nil
end

function panel:build(box)
  self.input, self.said, self.saysLabel, self.waits = nil, nil, nil, nil
  self.row = parts.list(box, { id = "row", rowHeight = rowHeight, steady = true })
  self.view = parts.scroll(box, "look", { 0, 0, 10, 10 })
  self.edge = parts.label(self.view, "edge", { 0, 0, 10, 10 }, "text")
  local inside = parts.container(self.view.name .. "_card", self.view, { 0, 0, 10, 10 })
  self.look = { box = inside, sheet = parts.sheet(inside) }
  self.finery = finery.on(self.view)
  self.line = parts.label(box, "line", { 0, 0, 10, 1 }, "block", "line")
  self.form = parts.form(box, "form", { 0, 0, 10, 10 })
  self.endBox = parts.container(box.name .. "_end", box, { 0, 0, 10, 10 })
  self.ending = parts.sheet(self.endBox)
end

-- While there is no look yet, the page has only a sentence, and after a failure a button.
local function fillWait(form)
  local saving = state.saving or {}
  form.own(function(sheet, page, x, y, wide)
    local says = saving.said or "Getting your flair."
    local html, lines = parts.wrap(says, wide, panel.textSize)
    local high = math.ceil(lines * panel.textSize * 1.45)
    drawSays(panel, sheet, page, { x, y, wide, high, html }, nil, says)
    return high + 8
  end)
  if saving.failed then
    form.buttons({ { id = "again", text = "Try again", main = true, onClick = looks.edit } })
  end
end

-- Puts all but the page away, or back.
local function wait(self, on)
  if on == (self.waits or false) then
    return
  end
  self.waits = on
  for _, one in ipairs({ self.row, self.view, self.line, self.endBox }) do
    parts.shown(one, not on)
  end
  if on then
    card.rest(self.look)
    self.finery.undress()
    timers.stop("panel.flair")
    -- The page can be made anew before the field is needed again.
    self.text, self.input = self.input and self.input.typed() or self.text, nil
  end
end

function panel:draw(topic, name)
  if topic == "player" and name and name ~= lower(state.status.name or "") then
    return
  end
  -- Only the answer about a player has the honors that a card shows. Once it is there it is not asked for again.
  local own = lower(state.status.name or "")
  if not state.details[own] then
    state.player(own)
  end
  -- Each opening asks for the look, and so does a service that has just been turned on.
  if not self.begun or not (state.flair or state.saving) then
    self.begun = true
    looks.edit()
  end
  wait(self, state.flair == nil)
  if self.waits then
    parts.place(self.form, 0, 0, self.w, self.h)
    self.form.draw(self.textSize, fillWait)
    panels.tabs("flair")
    return
  end
  -- What a save ended with is over once the player types on.
  if self.input and self.input.typed() ~= self.text then
    looks.heard()
  end
  settle(self)
  local size, player = self.textSize, madeUp()
  local one = rowOf(player)
  one.onClick = nil
  for _, mark in ipairs(one.actions) do
    mark.onClick = nil
  end
  local plan = planned(self)
  local ids, says, less = verdict()
  local endHigh = drawEnd(self, plan, ids, says)
  plan.shown, plan.says = less or says, says
  self.plan = plan
  parts.shown(self.row, plan.rowHigh > 0)
  if plan.rowHigh > 0 then
    self.row.size = size
    parts.place(self.row, 0, 0, self.w, plan.rowHigh)
    self.row.set({ one })
  end

  local before = #self.look.box.windows
  self.at = drawCard(self, player, plan)
  self.finery.dress(self.at, player.flair, card.moves(player.flair), { w = plan.wide, h = plan.whole }, nil, plan.crest)
  -- Mudlet puts what the card has just got over the edge and the crest.
  if #self.look.box.windows > before then
    self.finery.raise()
  end
  parts.place(self.view, 0, plan.rowHigh, self.w, plan.high)
  local top = plan.rowHigh + plan.high
  parts.place(self.line, 0, top, self.w, 1)
  parts.place(self.form, 0, top + 1, self.w, math.max(self.h - top - 1 - endHigh, 1))
  self.form.draw(size, fill)
  parts.place(self.endBox, 0, self.h - endHigh, self.w, endHigh)
  panels.tabs("flair")
  -- Mudlet does not tell when somebody types into a command line of ours.
  timers.every("panel.flair", function()
    if looks.endSaved() then
      self.quiet = true
      panels.refresh("flair")
    elseif self.input and self.input.typed() ~= self.text or isOver(self.sent) then
      panels.refresh("flair")
    end
  end)
end

function panel:away()
  card.rest(self.look)
  self.finery.undress()
  self.begun, self.quiet = false, nil
  looks.needTiers("flair", false)
  looks.heard()
end

bus.on("flair", "flair panel", function()
  -- How a save ended counts at once, also while the panel is away.
  if panel.sent and panel.sent.service then
    if state.flair then
      settle(panel)
      if panel.input and panel.input.typed() ~= panel.text then
        panel.input:print(panel.text)
      end
    else
      panel.sent = nil
    end
  end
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

bus.on("pictures", "flair panel", function() panels.refresh("flair") end)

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
