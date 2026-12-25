StickMUD.card = StickMUD.card or {}

local card = StickMUD.card
local bus, layout, panels, parts = StickMUD.bus, StickMUD.layout, StickMUD.panels, StickMUD.parts
local settings, state = StickMUD.settings, StickMUD.state
local lower, capital = state.lower, state.capital

local width, inset, bandHeight, side, scrollBar = 366, 18, 52, 30, 12
local portraitWidth, portraitHeight = 104, 116
-- A frame's picture is wider than the portrait by this at each side, and the usual gap below that is less.
local frameEdge, gap = 16, 10
-- A scene's greatest height, and how much lower the portrait then stands.
local sceneHeight, sceneDrop = 132, 46
-- The size of its picture, and which part shows of what is too high for the band: 0 is the top, 1 the bottom.
local pictureWidth, pictureHeight = 860, 422
local sights = { fire = 0.15, water = 0.5, earth = 0.1, wind = 0.1, spirit = 0.4 }
-- A point of each scene, and how much of the picture that moves there is left of it and below it on the card. The scene
-- grows with the card and that picture does not: tools/flair_art.py draws it for this point. Then how far down the scene
-- has to be in sight for it.
card.origins = {
  fire = { 503, 72, 150, 40, 0 }, water = { 525, 331, 72, 18, 377 }, earth = { 620, 112, 6, 4, 0 },
  wind = { 640, 110, 84, 24, 0 }, spirit = { 591, 229, 68, 14, 270 },
}
local goldEdge = 7
local plain = { card = "gold", name = "plain", frame = "none", scene = "none" }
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
-- own for level, race and guild, so for these an answer is right. The state takes over a newer list's flair into the
-- answer.
local function present(key)
  local row, told = listed(key), state.details[key]
  if told and told.missing then
    return nil
  elseif not (row and told) then
    return row or told
  end
  return { gender = row.gender, staff = row.staff, away = row.away, pk = row.pk, level = told.level, race = told.race,
    guild = told.guild, tier = told.tier, words = told.words, tag = told.tag, flair = told.flair }
end

-- "a, b and c".
function card.together(names)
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
    return state.waiting(self.key) and "Asking the game about " .. name .. "."
      or "The game has not answered about " .. name .. "."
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

-- What the player has earned, and in gold how they support the game: { id, icon, tip, style, color of the icon }.
local function marks(player, details)
  local made = {}
  local function add(id, icon, tip, gold)
    if tip then
      made[#made + 1] = { id, icon, tip, gold and "chip_gold" or "chip", gold and "or_on" or "ink" }
    end
  end
  if details then
    local kingdoms, ranked, clan = details.kingdoms, ranks(details), details.clanName or details.clan
    add("noble", "noble", details.nobleTitle and kingdoms[1] and details.nobleTitle .. " of " .. card.together(kingdoms)
      or details.nobleTitle)
    add("leader", "clan_leader", details.clanLeader and clan and "Leads " .. clan)
    add("ranking", "ranking", ranked[1] and table.concat(ranked, ", "))
    add("deity", "god", details.deity and "Follows " .. capital(details.deity))
  end
  local tier = player and player.tier or 0
  add("support", "heart_full", tier >= 1 and "Supports StickMUD", true)
  add("statue", "statue", tier >= 6 and "Has a statue in the game", true)
  return made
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
  local function add(id, text, tip, command, press)
    made[#made + 1] = { id = id, text = text, tip = tip, command = command, press = press or StickMUD.typing.press }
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
  if self.own and state.flair and panels.there("flair") then
    add("flair", "Your flair", "Choose how others see you", nil, function()
      card.close()
      -- What is open already would close.
      if not panels.isVisible("flair") then
        panels.open("flair")
      end
    end)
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

-- Returns how high they are, 0 for none.
local function drawSigns(self, x, y, high, kind)
  local size, any = self.size - 1, false
  for _, sign in ipairs({
    { "staff", self.player.staff, "Staff", "Helps to run the game" },
    { "away", self.player.away, "Away", "Idle for more than five minutes" },
    { "pk", self.player.pk, "PK", "Takes part in player killing" },
  }) do
    if sign[2] then
      local wide = parts.width(sign[3], size) + 16
      parts.tip(self.sheet.label(sign[1], kind, x, y, wide, high, sign[3], size, "center"), sign[4],
        sign[3] .. ". " .. sign[4])
      x, any = x + wide + 6, true
    end
  end
  return any and high or 0
end

-- The part of a scene that a place of this size shows, for the style "picture_cut".
function card.scene(name, wide, high)
  local shown = math.min(math.floor(pictureWidth * high / wide + 0.5), pictureHeight)
  local cut = pictureHeight - shown
  local top = math.max(math.floor(cut * sights[name] + 0.5), card.origins[name][5] - shown)
  return { path = parts.scenePath(name), top = top, bottom = cut - top }
end

-- The player chose it, and whoever looks at it lets it.
function card.moves(flair)
  return flair.movement == "on" and settings.get("movement")
end

-- The moving picture of the player's "scene" or "frame", or nil.
local function moving(flair, kind)
  return card.moves(flair) and parts.movingPath(kind, flair[kind]) or nil
end

-- The color the player chose, or a scene.
local function drawBand(self, flair, wide, high)
  local movie = moving(flair, "scene")
  if flair.scene == "none" then
    self.band = self.sheet.block("band", (flair.card == "gold" and "or" or flair.card) .. "_fill", 0, 0, wide, high)
  else
    local shown = card.scene(flair.scene, wide, high)
    if movie then
      local x, y, left, below = unpack(card.origins[flair.scene])
      local scale = wide / pictureWidth
      shown.movie = { math.max(math.floor(x * scale - left + 0.5), 0),
        math.max(math.floor(high - (y - shown.top) * scale - below + 0.5), 0) }
    end
    self.band = self.sheet.picture("band", "picture_cut", shown, 0, 0, wide, high)
  end
  parts.movie(self.band, movie)
end

local function drawPortrait(self, flair, x, y, wide, high)
  local player = self.player
  local portrait = self.sheet.take("portrait", function()
    -- A look can change while the card is open, and what is made last lies on top. So all are made here, in order.
    local function add(id)
      local new = parts.label(self.box, id, { 0, 0, 10, 10 }, "text")
      new:enableClickthrough()
      return new
    end
    self.bandLine, self.mat = add("band_line"), add("mat")
    local new = parts.portrait(self.box, { x, y, portraitWidth, portraitHeight })
    self.frame = add("frame")
    return new
  end)
  parts.place(portrait, x, y, portraitWidth, portraitHeight)
  portrait.set(parts.portraitPath(player and player.race, player and player.gender))
  local scene, frame = flair.scene ~= "none", parts.framePath(flair.frame)
  parts.shown(self.bandLine, scene)
  parts.shown(self.mat, scene and not frame)
  parts.shown(self.frame, frame ~= nil)
  if scene then
    parts.style(self.bandLine, "block", "line")
    parts.place(self.bandLine, 0, high - 1, wide, 1)
    -- The scenes are ink on paper too, and without this the portrait would have no edge on them.
    parts.style(self.mat, "block", "field")
    parts.place(self.mat, x - 4, y - 4, portraitWidth + 8, portraitHeight + 8)
  end
  local burns = parts.movie(self.frame, moving(flair, "frame"))
  if frame then
    parts.style(self.frame, burns and "text" or "icon", not burns and frame or nil)
    parts.place(self.frame, x - frameEdge, y - frameEdge, portraitWidth + 2 * frameEdge, portraitHeight + 2 * frameEdge)
  end
end

-- On a slip of paper with its tip toward the portrait, in as many lines as fit above the end. Large words are written
-- smaller before they are cut.
local function drawWords(self, x, y, wide, bottom)
  local words, size, room = self.player.words, self.size, wide - 22
  local html, lines, most
  local function write(some)
    html, lines = parts.wrap({ { text = some, style = "i" } }, room, size)
    most = math.max(math.floor((bottom - y - 8) / (size * 1.45)), 1)
    -- One letter can be wider than a line: accents and joined emoji are not cut apart.
    return lines <= most and parts.width(html, size) <= room
  end
  while not write(words) and size > 14 do
    size = size - 1
  end
  local shown, limit = words, most * room
  while not write(shown) and shown ~= "…" do
    shown = parts.shorten(words, limit, size)
    limit = limit - size
  end
  local label = self.sheet.label("words", "words", x, y, parts.width(html, size) + 22,
    math.ceil(lines * size * 1.45) + 8, html, size)
  parts.tip(label, shown ~= words and words or nil, self.name .. "'s words: " .. words)
  parts.place(self.sheet.take("words_tip", function()
    return parts.icon("words_tip", self.box, { 0, 0, 10, 10 }, { "paper_line", "paper" }, "words_tip")
  end), x - 7, y + 8, 8, 12)
end

-- A scene is as high as it can be with this end of the head at the lowest.
local function drawHead(self, wide, lowest)
  local sheet, player, size = self.sheet, self.player, self.size
  local flair = player and player.flair or plain
  local scene, below = flair.scene ~= "none", flair.frame ~= "none" and frameEdge or gap

  -- A long name is written smaller before it is cut.
  local whole, big = wide - 2 * inset, math.floor(size * 2.55)
  local tag = player and player.tag and "<b>" .. parts.escape(player.tag) .. "</b>"
  local tagWide = tag and parts.width(tag, size - 2, "mono") + 12
  local room = tag and whole - tagWide - gap or whole
  while big > size * 1.3 and parts.width(parts.escape(self.name), big, "heading") > room do
    big = big - 1
  end
  local shown = parts.shorten(self.name, room, big, "heading")
  local nameHigh = select(2, parts.width("Rowena", big, "heading"))
  local html, lines = parts.wrap(who(self), whole, size)
  local whoHigh = math.ceil(lines * size * 1.45)

  local x, y = inset + 6, bandHeight - 24
  local after = portraitHeight + below + nameHigh + whoHigh + 12
  local drop = scene and math.max(math.min(lowest - y - after, sceneDrop), 0) or 0
  local high = bandHeight + math.floor(drop * (sceneHeight - bandHeight) / sceneDrop + 0.5)
  y = y + drop
  drawBand(self, flair, wide, high)
  drawPortrait(self, flair, x, y, wide, high)
  local nameAt = y + portraitHeight + below
  if player then
    drawPresence(self, x + portraitWidth - 14, y + portraitHeight - 14, player.away)
    -- Beside the portrait, clear of a frame, and in line with the words.
    local right, chip = x + portraitWidth + 8 + below, math.floor((size - 1) * 1.75)
    local top = high + (player.words and 9 or 14)
    -- With a ground of their own the signs can stand on a scene, and leave the words the room below it.
    local signs = drawSigns(self, right, scene and high - chip - 8 or top, chip, scene and "chip_solid" or "chip")
    if player.words then
      drawWords(self, right, not scene and signs > 0 and top + signs + 6 or top, wide - inset - right, nameAt - 2)
    end
  end

  local token, name = parts.nameToken(flair.name), parts.escape(shown)
  local nameWide = tag and parts.width(name, big, "heading") or room
  if token then
    name = string.format('<span style="color: %s;">%s</span>', StickMUD.theme.color(token), name)
  end
  self.nameLabel = sheet.label("name", "heading", inset, nameAt, nameWide, nameHigh, name, big)
  parts.tip(self.nameLabel, shown ~= self.name and self.name or nil, self.name)
  if card.moves(flair) then
    parts.gleam(self.nameLabel, shown, token, big, function(html) return html end)
  else
    parts.still(self.nameLabel)
  end
  if tag then
    local tall = math.floor((size - 1) * 1.4)
    local label = sheet.label("tag", "tag", inset + nameWide + gap, nameAt + math.floor((nameHigh - tall) / 2), tagWide,
      tall, tag, size - 2, "center")
    parts.tip(label, nil, "Clan " .. player.tag)
  end
  sheet.label("who", "dim", inset, nameAt + nameHigh, whole, whoHigh, html, size)
  return y + after
end

local function drawMarks(self, list, y)
  for i, mark in ipairs(list) do
    local id, icon, tip, kind, token = "mark_" .. mark[1], unpack(mark, 2, 5)
    local x = inset + (i - 1) * (side + 8)
    parts.tip(self.sheet.label(id, kind, x, y, side, side), tip)
    parts.place(self.sheet.take(id .. "_icon", function()
      return parts.icon(icon, self.box, { 0, 0, 10, 10 }, token, id .. "_icon")
    end), x + 5, y + 5, side - 10, side - 10)
  end
end

-- The top of a card with its marks, for a look at what a player tries on. Returns how high it is. self is as the head
-- needs it: box, sheet, size, name, key, valid and player, who can be made up.
function card.preview(self, wide, lowest)
  local details = state.details[self.key]
  local list = marks(self.player, details and not details.missing and details or nil)
  local signsHigh = list[1] and side + 14 or 0
  local y = drawHead(self, wide, lowest - signsHigh)
  drawMarks(self, list, y)
  self.sheet.finish()
  return y + signsHigh
end

-- Holds what moves on a preview, and ends the light over its name, until it is drawn again.
function card.rest(self)
  if self.nameLabel then
    parts.still(self.nameLabel)
  end
  parts.restMovie(self.band)
  parts.restMovie(self.frame)
end

-- How wide the gold line around a card is at this tier, or nil.
function card.edge(tier)
  return tier >= 6 and goldEdge or nil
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
        one.press(one.command)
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
  local edge = self.player and card.edge(self.player.tier)
  local edges = 2 * (edge or 1)
  local whole = math.min(width - 2 + edges + math.max(self.size - 14, 0) * 12, Geyser:get_width())
  local wide = whole - edges
  local details = self.player and state.details[self.key]
  local list, signs = details and facts(details) or {}, marks(self.player, details)
  -- The box stays once it is there. Without it the rest of a tell would go to the game as a command.
  local writes = self.input or self.player and self.valid and not self.own and not tellWords[self.key]
  local buttons = actions(self, wide)
  local above = list[1] and 14 or 0
  local tellHigh = writes and above + drawTell(self, nil, wide) or 0
  local buttonsHigh = buttons[1] and math.floor(self.size * 1.4) + 18 or 0
  local signsHigh = signs[1] and side + 14 or 0
  local lowest = layout.r.strip.y - edges - 1 - signsHigh - tellHigh - buttonsHigh
  local factsHigh = arrange(self, list, wide)

  local y = drawHead(self, wide, lowest - factsHigh)
  drawMarks(self, signs, y)
  local room = lowest - y
  y = y + signsHigh
  -- The rows scroll when the window has no room for all of them.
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
  self.popup.place(to, whole, y + edges, free, edge)
end

-- ---- Opening and closing ----------------------------------------------------------------------------------------

local topics = { "status", "people", "party", "theme", "settings", "flair" }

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
  -- Nothing tells of an answer that does not come.
  if self.valid and state.waiting(key) then
    StickMUD.timers.every("card", function()
      if not state.waiting(key) then
        StickMUD.timers.stop("card")
        self.soon()
      end
    end)
  end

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
      parts.still(self.nameLabel)
      StickMUD.timers.stop("card")
      bus.off("card")
    end
  end)
end
