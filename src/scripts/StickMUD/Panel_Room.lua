local panels, parts, state = StickMUD.panels, StickMUD.parts, StickMUD.state

local edge, iconSide = 12, 18

-- What a place can offer. The game's words are also the names of the icons.
local places = {
  { "shop", "Shop" }, { "bank", "Bank" }, { "trainer", "Trainer" }, { "quest", "Quest" }, { "pub", "Pub" },
  { "post", "Post office" }, { "guild", "Guild" },
}

local icons = { corpse = "dead", container = "bag", wearable = "armour" }

local panel = { id = "room", title = "Room", icon = "room", topics = { "room", "people", "items", "status" } }

-- Draws what the place offers, in as many lines as it needs. Returns how high that is.
local function drawPlaces(self)
  local size = self.textSize
  local line = math.floor(size * 2.3)
  local x, y, any = edge, 0, false
  for _, place in ipairs(places) do
    local id, word = place[1], place[2]
    local there = table.contains(state.room.details, id)
    local label = self.places[id]
    if there and not label then
      label = parts.label(self.box, "place_" .. id, { 0, 0, 10, 10 }, "text")
      label.sign = parts.icon(id, self.box, { 0, 0, iconSide, iconSide }, "tint", "place_" .. id .. "_icon")
      parts.tip(label, nil, word)
      self.places[id] = label
    end
    if label then
      parts.shown(label, there)
      parts.shown(label.sign, there)
    end
    if there then
      local wide = parts.width(word, size) + 2
      if any and x + iconSide + 7 + wide > self.w - edge then
        x, y = edge, y + line
      end
      any = true
      parts.place(label.sign, x, y + math.floor((line - iconSide) / 2), iconSide, iconSide)
      parts.place(label, x + iconSide + 7, y, wide, line)
      parts.write(label, word, size)
      x = x + iconSide + 7 + wide + 16
    end
  end
  local high = any and y + line or 0
  parts.shown(self.band, any)
  if any then
    parts.place(self.band, 0, 0, "100%", high)
  end
  return high
end

local function here()
  return state.items.room
end

local function namesFor(kind)
  if kind == "monster" then
    -- "consider" is a command of the Thief guild.
    return state.status.guild == "thief" and { "look", "consider" } or { "look" }
  end
  return kind == "plain" and { "look" } or { "look", "get" }
end

local function personRow(person)
  local name = person.name:gsub("^[a-z]", string.upper)
  return {
    key = "person " .. person.name, icon = "person", iconToken = "ink", text = name, name = "About " .. name,
    tip = person.fullname ~= name and person.fullname or nil,
    onClick = function() StickMUD.card.open(name) end,
  }
end

local function rows(self)
  local people, creatures, things = {}, {}, {}
  for _, person in ipairs(state.people) do
    people[#people + 1] = personRow(person)
  end
  for _, group in ipairs(parts.things(here(), self.order)) do
    local row, creature = parts.thingRow(group, namesFor(group.kind), here), group.kind == "monster"
    row.icon = creature and "creature" or icons[group.kind] or "parcel"
    table.insert(creature and creatures or things, row)
  end
  if not (state.room.name or people[1] or creatures[1] or things[1]) then
    return {}
  end

  local all = {}
  local function section(title, list, none)
    if list[1] or none then
      all[#all + 1] = { key = title, text = title, heading = true }
    end
    for _, row in ipairs(list) do
      all[#all + 1] = row
    end
    if not list[1] and none then
      all[#all + 1] = { key = title .. " none", text = none, dim = true, last = true }
    end
  end
  section("People", people, "Nobody else is here.")
  section("Creatures", creatures)
  section("Things", things, "Nothing is lying here.")
  return all
end

function panel:build(box)
  self.places, self.order = {}, {}
  self.band = parts.label(box, "places", { 0, 0, "100%", 10 }, "raised")
  self.list = parts.list(box, { rowHeight = 34, empty = "Who and what is in the room with you shows here." })
end

function panel:draw()
  local top = drawPlaces(self)
  self.list.size = self.textSize
  parts.place(self.list, 0, top, "100%", self.h - top)
  self.list.set(rows(self))
end

panels.register(panel)
