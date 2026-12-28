local panels, parts, state, timers = StickMUD.panels, StickMUD.parts, StickMUD.state, StickMUD.timers
local looks, lower = StickMUD.looks, state.lower

local inset, gap = 12, 8

-- What the game calls somebody without a guild.
local none = "adventurer"

local panel = { id = "players", title = "Players", icon = "players", topics = { "players" } }

-- "88 elf mage"
local function standing(player)
  local words = {}
  for _, word in ipairs({ player.level or "", player.race or "", player.guild or none }) do
    words[#words + 1] = word ~= "" and word or nil
  end
  return table.concat(words, " ")
end

-- Each word of the filter has to be somewhere in the name, the race or the guild.
local function matches(player, filter)
  local all = lower(table.concat({ player.name, player.race or "", player.guild or none }, "\n"))
  for word in filter:gmatch("[^ ]+") do
    if not all:find(lower(word), 1, true) then
      return false
    end
  end
  return true
end

function panel.row(player)
  local name, what = state.capital(player.name), standing(player)
  local function open()
    StickMUD.card.open(name)
  end
  local words, tag, heart = player.words, player.tag, player.heart
  local marks = {}
  local said = name .. (tag and ", clan " .. tag or "") .. (heart and ", Supports StickMUD" or "")
    .. (words and ", " .. words or "") .. ", " .. what
  if player.away then
    marks[1] = { text = "Away", tip = "Idle for more than five minutes", onClick = open, mark = true }
    said = said .. ", away"
  end
  if player.pk then
    marks[#marks + 1] = { text = "PK", tip = "Takes part in player killing", onClick = open, mark = true }
    said = said .. ", takes part in player killing"
  end
  return { key = player.name, portrait = parts.portraitPath(player.race, player.gender), text = name,
    note = words or what, pointed = words and what, actions = marks, name = said, onClick = open,
    tip = (words or tag) and string.format("%s%s, %s%s", name, tag and " (" .. tag .. ")" or "", what,
      words and ", “" .. words .. "”" or ""),
    banner = parts.bannerPath(player.flair.banner), textToken = parts.nameToken(player.flair.name),
    moves = StickMUD.card.moves(player.flair), framed = player.flair.frame ~= "none", tag = tag, heart = heart }
end

local function rows(filter)
  local staff, others = {}, {}
  for _, player in ipairs(state.players) do
    if matches(player, filter) then
      local list = player.staff and staff or others
      list[#list + 1] = panel.row(player)
    end
  end
  if not staff[1] then
    return others
  end
  local all = { { key = "Staff", text = "Staff", heading = true }, unpack(staff) }
  if others[1] then
    all[#all + 1] = { key = "Players", text = "Players", heading = true }
    for _, one in ipairs(others) do
      all[#all + 1] = one
    end
  end
  return all
end

local function fill(self)
  local filter = self.filter
  local high = math.floor(self.textSize * 1.4) + 14
  local room = self.w - 2 * inset
  parts.shown(self.clear, filter ~= "")
  parts.place(self.input, inset, gap, room - (filter ~= "" and high + 6 or 0), high)
  parts.place(self.clear, inset + room - high, gap, high, high)
  self.list.size = self.textSize
  self.list.empty = not state.told.players and "Who is signed in shows here."
    or filter ~= "" and string.format("Nobody matches “%s”.", filter) or "Nobody is signed in."
  local top = high + 2 * gap
  parts.place(self.list, 0, top, "100%", "100%-" .. top)
  self.list.set(rows(filter))
end

local function apply(self, typed)
  local filter = typed:match("^ *(.-) *$")
  if filter ~= self.filter then
    self.filter = filter
    fill(self)
  end
end

function panel:build(box)
  self.filter = ""
  self.input = parts.input(box, "filter", { inset, gap, 10, 10 }, { hint = "Find a player",
    name = "Find a player by name, race or guild", onEnter = function(typed) apply(self, typed) end })
  self.clear = parts.button(box, { 0, gap, 10, 10 }, { id = "clear", icon = "close", tip = "Show everybody",
    onClick = function()
      self.input:clear()
      apply(self, "")
    end })
  self.list = parts.list(box, { rowHeight = 52, steady = true })
end

function panel:draw()
  self.input.setSize(self.textSize)
  fill(self)
  local ids = {}
  for _, player in ipairs(state.players) do
    ids[#ids + 1] = player.id
  end
  looks.show("players", ids)
  panels.tabs("players")
  -- Mudlet does not tell when somebody types into a command line of ours.
  timers.every("panel.players", function() apply(self, self.input.typed()) end)
end

function panel:away()
  looks.show("players")
end

function panel:note()
  return state.told.players and #state.players .. " on" or nil
end

StickMUD.bus.on("settings", "players panel", function(key)
  if key == "movement" then
    panels.refresh("players")
  end
end)

panels.register(panel)
