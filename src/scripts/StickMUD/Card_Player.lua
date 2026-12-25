StickMUD.card = StickMUD.card or {}

local card = StickMUD.card
local bus, layout, panels, parts = StickMUD.bus, StickMUD.layout, StickMUD.panels, StickMUD.parts
local settings, state = StickMUD.settings, StickMUD.state
local lower, capital = state.lower, state.capital

local width, inset, bandHeight, side, scrollBar = 366, 18, 52, 30, 12
local portraitWidth, portraitHeight = 104, 116
-- The game takes 20,480 bytes in a line. Nobody reads that much in one go.
local longestTell = 1000

-- After "tell" these words are orders of the command itself, so whoever is called so gets no tell from it.
local tellWords = { last = true, lock = true, conv = true }
-- The gods that the game's help has a page about.
local godPages = { boccob = true, caine = true, ellayrin = true, seth = true }

-- Whether a name can be a player's: the game's login takes 2 to 11 letters from a to z.
function card.takes(name)
  local key = lower(name)
  return key:find("^[a-z]+$") ~= nil and #key >= 2 and #key <= 11
end

local function listed(key)
  for _, player in ipairs(state.players) do
    if lower(player.name) == key then
      return player
    end
  end
end

-- The player as the list has them, or an answer about somebody it does not have yet. The list goes by a record of its
-- own for level, race and guild, so for these an answer is right.
local function present(key)
  local row, told = listed(key), state.details[key]
  if told and told.missing then
    return nil
  elseif not (row and told) then
    return row or told
  end
  return { gender = row.gender, staff = row.staff, away = row.away, pk = row.pk, level = told.level, race = told.race,
    guild = told.guild }
end

local function together(names)
  if #names < 2 then
    return names[1]
  end
  return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- ---- What the card says -----------------------------------------------------------------------------------------

-- What the player is, or why there is nothing to tell.
local function who(self)
  local player, name = self.player, self.name
  if player then
    local words = { player.level and "Level " .. player.level or nil }
    words[#words + 1] = player.race
    words[#words + 1] = player.guild or "adventurer"
    return table.concat(words, " ")
  elseif not self.valid then
    return "This is not the name of a player."
  elseif self.key == "guest" then
    return "The game tells nothing about guests."
  elseif state.met[self.key] then
    return name .. " is not here any more."
  elseif state.asked[self.key] and not state.details[self.key] then
    return "Asking the game about " .. name .. "."
  elseif state.told.players or state.details[self.key] then
    return "No player called " .. name .. " is signed in."
  end
  return state.notSignedIn() or "Asking the game about " .. name .. "."
end

-- Rankings at sea come as the first three, those in skills as the first five.
local function ranks(details)
  local words = {}
  for _, one in ipairs(details.rankings) do
    if one.rank <= 5 then
      words[#words + 1] = parts.nth(one.rank) .. " in " .. one.skill
    end
  end
  for _, one in ipairs(details.sailing) do
    if one.rank and one.rank <= 5 then
      words[#words + 1] = parts.nth(one.rank) .. " in sailing " .. one.route
    end
  end
  return words
end

local function marks(details)
  local kingdoms, ranked, clan = details.kingdoms, ranks(details), details.clanName or details.clan
  return {
    { "noble", "noble", details.nobleTitle and kingdoms[1] and details.nobleTitle .. " of " .. together(kingdoms)
      or details.nobleTitle },
    { "leader", "clan_leader", details.clanLeader and clan and "Leads " .. clan or nil },
    { "ranking", "ranking", ranked[1] and table.concat(ranked, ", ") or nil },
    { "deity", "god", details.deity and "Follows " .. capital(details.deity) or nil },
  }
end

-- What stands in the rows: { id, word, a name, more words, the command that shows it, a tip }. The command is left out
-- when the name does not have the form that the command takes.
local function facts(details)
  local rows = {}
  local function add(...)
    rows[#rows + 1] = { ... }
  end
  local kingdoms, title = details.kingdoms, details.nobleTitle
  for i, kingdom in ipairs(kingdoms) do
    add("kingdom" .. i, i > 1 and "" or #kingdoms > 1 and "Kingdoms" or "Kingdom", kingdom,
      #kingdoms == 1 and title and ", " .. lower(title) or "",
      kingdom:find("^[A-Za-z-]+$") and "kingdoms " .. kingdom or nil, "See who holds " .. kingdom)
  end
  if title and #kingdoms ~= 1 then
    add("title", "Title", title, "")
  end
  if details.clanName or details.clan then
    local id = details.clan or ""
    add("clan", "Clan", details.clanName or id, details.clanLeader and ", leader" or "",
      id:find("^[a-z_]+$") and "clan members " .. id or nil, "See its members")
  end
  for i, one in ipairs(details.rankings) do
    add("rank" .. i, i == 1 and "Ranked" or "", parts.nth(one.rank) .. " in " .. one.skill, "",
      one.skill:find("^[a-z0-9 ]+$") and "best " .. one.skill or nil, "See the best in " .. one.skill)
  end
  for i, one in ipairs(details.sailing) do
    add("sail" .. i, i == 1 and "Sailing" or "", (one.rank and parts.nth(one.rank) .. ", " or "") .. one.route, "",
      one.num and string.format("shiptop %d", one.num) or nil, "See the fastest on this route")
  end
  if details.deity then
    local god = lower(details.deity)
    add("deity", "Follows", capital(details.deity), "", godPages[god] and "help " .. god or nil,
      "Read about " .. capital(details.deity))
  end
  if details.alignment then
    add("align", "Alignment", details.alignment, "")
  end
  if details.age then
    add("age", "Age", details.age, "")
  end
  return rows
end

-- What finding this player takes in spell points, or nil when the game would say that it cannot find them.
local function price(player)
  local own, level = state.status.level, player.level
  local mine = listed(lower(state.status.name or ""))
  if not (own and level) or player.race == "deep gnome" then
    return nil
  elseif mine and mine.staff then
    return 0
  elseif player.staff or own < 55 and (own >= 30 and level > own or own < 30 and level + 10 > own) then
    return nil
  end
  return own < 100 and math.max(level - own, 0) or 0
end

local function inParty(key)
  for _, member in ipairs(state.party and state.party.members or {}) do
    if lower(member.name) == key then
      return true
    end
  end
  return false
end

-- Somebody can be invited only from the same room.
local function mayInvite(key)
  for _, person in ipairs(state.people) do
    if lower(person.name) == key then
      return not inParty(key)
    end
  end
  return false
end

local function actions(self, wide)
  local made, key = {}, self.key
  local function add(id, text, tip, command)
    made[#made + 1] = { id = id, text = text, tip = tip, command = command }
  end
  if self.player and self.valid and not self.own then
    local cost = price(self.player)
    if cost then
      add("find", "Find", cost == 0 and "Find (free)" or string.format("Find (costs %d spell point%s)", cost,
        cost == 1 and "" or "s"), "where " .. key)
      made[1].price = cost > 0 and string.format("Find (%d sp)", cost) or nil
    end
    if mayInvite(key) then
      add("invite", "Invite", "Ask " .. self.name .. " to join your party", "party invite " .. key)
    end
  end
  if self.valid and (self.player or state.met[key]) then
    add("more", "More", "See all that the game tells about " .. self.name, "finger " .. key)
  end
  local find = made[1]
  if find and find.price and parts.width("<b>" .. find.price .. "</b>", self.size) + 8 <= math.floor(wide / #made) then
    find.text = find.price
  end
  return made
end

-- ---- Tells ------------------------------------------------------------------------------------------------------

-- Sends what was typed as one tell, or gives the reason why not.
local function tell(self, typed)
  local words = typed:match("^ *(.-) *$")
  if words == "" then
    return nil
  end
  if not self.player then
    return "Not sent. " .. who(self)
  elseif select(2, words:gsub("[^\128-\191]", "")) > longestTell then
    return "Not sent. This is longer than 1,000 letters."
  end
  return StickMUD.typing.send(string.format("tell %s %s", self.key, words))
end

-- ---- Drawing ----------------------------------------------------------------------------------------------------

-- A square at the portrait's corner, full or hollow. The word for it stands beside the portrait.
local function drawPresence(self, x, y, away)
  self.sheet.block("presence", "field", x, y, 19, 19)
  self.sheet.block("presence_square", away and "dim" or "earth_tint", x + 4, y + 4, 11, 11)
  if away then
    self.sheet.block("presence_hole", "field", x + 6, y + 6, 7, 7)
  end
end

local function drawSigns(self, x, y)
  local size = self.size - 1
  local high = math.floor(size * 1.75)
  for _, sign in ipairs({
    { "staff", self.player.staff, "Staff", "Helps to run the game" },
    { "away", self.player.away, "Away", "Idle for more than five minutes" },
    { "pk", self.player.pk, "PK", "Takes part in player killing" },
  }) do
    if sign[2] then
      local wide = parts.width(sign[3], size) + 16
      parts.tip(self.sheet.label(sign[1], "chip", x, y, wide, high, sign[3], size, "center"), sign[4],
        sign[3] .. ". " .. sign[4])
      x = x + wide + 6
    end
  end
end

local function drawHead(self, wide)
  local sheet, player, size = self.sheet, self.player, self.size
  sheet.block("band", "or_fill", 0, 0, wide, bandHeight)
  local x, y = inset + 6, bandHeight - 24
  local portrait = sheet.take("portrait", function()
    return parts.portrait(self.box, { x, y, portraitWidth, portraitHeight })
  end)
  portrait.set(parts.portraitPath(player and player.race, player and player.gender))
  if player then
    drawPresence(self, x + portraitWidth - 14, y + portraitHeight - 14, player.away)
    drawSigns(self, x + portraitWidth + 18, bandHeight + 14)
  end
  y = y + portraitHeight + 10

  -- A long name is written smaller before it is cut.
  local room, big = wide - 2 * inset, math.floor(size * 2.55)
  while big > size * 1.3 and parts.width(parts.escape(self.name), big, "heading") > room do
    big = big - 1
  end
  local shown = parts.shorten(self.name, room, big, "heading")
  local high = select(2, parts.width("Rowena", big, "heading"))
  parts.tip(sheet.label("name", "heading", inset, y, room, high, parts.escape(shown), big),
    shown ~= self.name and self.name or nil, self.name)
  y = y + high
  local html, lines = parts.wrap(who(self), room, size)
  high = math.ceil(lines * size * 1.45)
  sheet.label("who", "dim", inset, y, room, high, html, size)
  return y + high + 12
end

local function drawMarks(self, details, y)
  local x = inset
  for _, mark in ipairs(marks(details)) do
    local id, icon, tip = "mark_" .. mark[1], mark[2], mark[3]
    if tip then
      parts.tip(self.sheet.label(id, "chip", x, y, side, side), tip)
      parts.place(self.sheet.take(id .. "_icon", function()
        return parts.icon(icon, self.box, { 0, 0, 10, 10 }, "ink", id .. "_icon")
      end), x + 5, y + 5, side - 10, side - 10)
      x = x + side + 8
    end
  end
  return x > inset and y + side + 14 or y
end

-- Breaks what stands in the rows into lines, and says how high all of them are.
local function arrange(self, list, wide)
  local size, all = self.size, 8
  local left = math.max(88, parts.width("Alignment", size) + 12)
  local room = wide - 2 * inset - left
  for _, fact in ipairs(list) do
    local _, _, name, more, command = unpack(fact, 1, 5)
    local html, lines = (command and parts.link or parts.escape)(name) .. parts.escape(more), 1
    if parts.width(html, size) > room then
      html, lines = parts.wrap({ { text = name, style = command and "link" or nil }, { text = more } }, room, size)
    end
    fact.html, fact.left, fact.room, fact.wide = html, left, room, wide
    fact.high = math.floor(size * 1.8) + math.ceil((lines - 1) * size * 1.45)
    all = all + fact.high
  end
  return list[1] and all + 8 or 0
end

local function drawFacts(self, list)
  local sheet, size, y = self.factSheet, self.size, 8
  for _, fact in ipairs(list) do
    local id, word, name, more, command, tip = unpack(fact, 1, 6)
    local base = sheet.label(id, command and "spot" or "text", 0, y, fact.wide, fact.high)
    local label = sheet.label(id .. "_word", "dim", inset, y, fact.left, math.floor(size * 1.8), word, size)
    local value = sheet.label(id .. "_value", "text", inset + fact.left, y, fact.room, fact.high, fact.html, size)
    label:enableClickthrough()
    value:enableClickthrough()
    parts.tip(base, command and tip or nil, (word ~= "" and word .. ": " or "") .. name .. more)
    parts.click(base, command and function(which)
      if which == "LeftButton" then
        StickMUD.typing.press(command)
      end
    end or nil)
    y = y + fact.high
  end
  sheet.finish()
end

-- The box, and below it why the last tell was not sent. With no place it only says how high they are.
local function drawTell(self, y, wide)
  local room, size = wide - 2 * inset, self.size
  local high = math.floor(size * 1.4) + 15
  local why, lines
  if self.problem then
    why, lines = parts.wrap(self.problem, room, size)
  end
  local whyHigh = why and math.ceil(lines * size * 1.45) or 0
  if y then
    self.input = self.sheet.take("tell", function()
      return parts.input(self.box, "tell", { inset, y, room, high }, { hint = "Tell " .. self.name,
        onEnter = function(typed)
          self.problem = tell(self, typed)
          if not self.problem then
            self.input:clear()
          end
          self.soon()
        end })
    end)
    self.input.setSize(size)
    parts.place(self.input, inset, y, room, high)
    if why then
      -- A screen reader says it at once, as the keyboard stays in the box.
      self.sheet.take("problem", function()
        local new = parts.label(self.box, "problem", { 0, 0, 10, 10 }, "text")
        new:setLiveRegion("assertive")
        return new
      end)
      self.sheet.label("problem", "text", inset, y + high + 6, room, whyHigh, why, size)
    end
  end
  return high + (why and 6 + whyHigh or 0) + 14
end

local function drawActions(self, list, y, wide, high)
  self.sheet.block("action_line", "line", 0, y, wide, 1)
  for i, one in ipairs(list) do
    local from, to = math.floor(wide * (i - 1) / #list), math.floor(wide * i / #list)
    local label = self.sheet.label(one.id, "spot", from, y + 1, to - from, high - 1, "<b>" .. one.text .. "</b>",
      self.size, "center")
    parts.tip(label, one.tip)
    parts.click(label, function(which)
      if which == "LeftButton" then
        StickMUD.typing.press(one.command)
      end
    end)
    if i > 1 then
      self.sheet.block("between" .. i, "line", from, y + 1, 1, high - 1)
    end
  end
end

-- Beside the list when that is on screen, and the list stays free for another click. Else beside all that stands at the
-- window's right.
local function anchor()
  local box = panels.isVisible("players") and panels.defs.players.box
  if box then
    local at = { x = box:get_x(), y = box:get_y(), w = box:get_width(), h = box:get_height() }
    return at, at
  end
  local r = layout.r
  local left = StickMUD.drawer.id and r.drawer.x or r.rail.x + r.rail.w - r.borders.right
  return { x = left, y = r.rail.y, w = r.rail.x + r.rail.w - left, h = r.rail.h }
end

local function draw(self)
  self.size = settings.get("textSize").players or 14
  self.own = self.key == lower(state.status.name or "")
  local whole = math.min(width + math.max(self.size - 14, 0) * 12, Geyser:get_width())
  local wide = whole - 2
  local details = self.player and state.details[self.key]
  local list = details and facts(details) or {}

  local y = drawHead(self, wide)
  if details then
    y = drawMarks(self, details, y)
  end
  -- The box stays once it is there. Without it the rest of a tell would go to the game as a command.
  local writes = self.input or self.player and self.valid and not self.own and not tellWords[self.key]
  local buttons = actions(self, wide)
  local above = list[1] and 14 or 0
  local tellHigh = writes and above + drawTell(self, nil, wide) or 0
  local buttonsHigh = buttons[1] and math.floor(self.size * 1.4) + 18 or 0
  local room = layout.r.strip.y - 2 - y - 1 - tellHigh - buttonsHigh
  -- The rows scroll when the window has no room for all of them.
  local factsHigh = arrange(self, list, wide)
  if factsHigh > room then
    factsHigh = math.max(room, 0)
    arrange(self, list, wide - scrollBar)
  end
  drawFacts(self, list)
  parts.shown(self.facts, factsHigh > 0)
  if factsHigh > 0 then
    self.sheet.block("line", "line", 0, y, wide, 1)
    parts.place(self.facts, 0, y + 1, wide, factsHigh)
    y = y + 1 + factsHigh
  end
  if writes then
    drawTell(self, y + above, wide)
  end
  y = y + tellHigh
  if buttons[1] then
    drawActions(self, buttons, y, wide, buttonsHigh)
  end
  y = y + buttonsHigh
  self.sheet.finish()
  local to, free = anchor()
  self.popup.place(to, whole, y + 2, free)
end

-- ---- Opening and closing ----------------------------------------------------------------------------------------

local topics = { "status", "people", "party", "theme", "settings" }

function card.close()
  parts.endPopup(card.popup)
end

-- Any name the game has shown may come here, also that of a creature or of somebody who has left.
function card.open(name)
  local key = lower(name)
  if card.key == key and card.popup and not card.popup.closed then
    return
  end
  local self = { key = key, name = capital(name), valid = card.takes(key) }

  local timer
  function self.soon()
    timer = timer or tempTimer(0, function()
      timer = nil
      if not self.popup.closed then
        draw(self)
      end
    end)
  end

  local popup = parts.popup(anchor(), width, 100, function(box, popup)
    self.box, self.popup = box, popup
    parts.label(box, "back", { 0, 0, "100%", "100%" }, "page")
    self.sheet = parts.sheet(box)
    self.facts = parts.scroll(box, "facts", { 0, 0, 10, 10 })
    self.factSheet = parts.sheet(self.facts)
  end, { side = true, moved = self.soon })
  card.popup, card.key = popup, key

  if self.valid then
    state.player(key)
  end
  self.player = present(key)
  draw(self)

  for _, topic in ipairs(topics) do
    bus.on(topic, "card", self.soon)
  end
  local function look()
    if self.valid and listed(key) and not state.details[key] then
      state.player(key)
    end
    local before = self.player
    self.player = present(key)
    if self.player and not before then
      self.problem = nil
    end
    self.soon()
  end
  bus.on("players", "card", look)
  bus.on("player", "card", function(name)
    if name == key then
      look()
    end
  end)
  -- A card for another connection starts anew, unless the player may be typing on it.
  bus.on("connected", "card", function()
    if self.input then
      self.soon()
    else
      card.close()
    end
  end)
  -- The whole chat goes when another character signs in. What one has begun to tell stays, but not an empty box.
  bus.on("chat", "card", function(tab)
    if not tab and not (self.input and self.input.typed():find("[^ ]")) then
      card.close()
    end
  end)
  bus.on("popup", "card", function()
    if popup.closed then
      bus.off("card")
    end
  end)
end
