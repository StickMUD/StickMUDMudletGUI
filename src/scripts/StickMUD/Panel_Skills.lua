local bus, panels, parts, state = StickMUD.bus, StickMUD.panels, StickMUD.parts, StickMUD.state

-- The game's words for how well a skill is known, from the lowest.
local ranks = {}
for i, word in ipairs({
  "non-existent", "nearly non-existent", "pathetic", "terrible", "awful", "bad", "poor", "passable", "mediocre", "fair",
  "average", "decent", "modest", "good", "noteworthy", "impressive", "respectable", "outstanding", "great", "excellent",
  "superb", "masterly", "superior", "exceptional", "phenomenal", "extraordinary", "well-renowned", "fabled",
  "legendary", "mythical", "unearthly", "god-like", "godly", "ungodly",
}) do
  ranks[word] = i
end

local old = panels.defs.skills

-- open: the branches and the kinds of help that are open, by their path. reading: the page the player asked for, and
-- page its text once it came. They last as long as the connection.
local panel = { id = "skills", title = "Skills", icon = "skills", topics = { "training", "gains", "help" },
  open = old and old.open or {} }

-- ---- Training ---------------------------------------------------------------------------------------------------

-- The rank of an entry as a number. The game adds what a skill has lost or won for now: "Great (+2)".
local function rankOf(entry)
  return entry.rank and ranks[entry.rank:lower():gsub(" %([-+]%d+%)$", "")] or 0
end

local function better(a, b)
  if not (a and b) then
    return a or b
  elseif rankOf(a) ~= rankOf(b) then
    return rankOf(a) > rankOf(b) and a or b
  end
  return b.percent > a.percent and b or a
end

-- The skills as branches { key, name, entry, best, inside }, where only a branch has something inside.
local function tree()
  local root = { inside = {} }
  local byKey = {}
  for _, entry in ipairs(state.training) do
    local above, key = root, nil
    for i, part in ipairs(entry.path) do
      key = key and key .. "." .. part or part
      local node = byKey[key]
      if not node then
        node = { key = key, name = part:gsub("^[a-z]", string.upper), inside = {} }
        byKey[key] = node
        table.insert(above.inside, node)
      end
      if i == #entry.path then
        node.entry, node.name = entry, entry.name
      end
      node.best = better(node.best, entry)
      above = node
    end
  end
  return root.inside
end

local function how(entry)
  return string.format("%s%.2f%%%s", entry.rank and entry.rank .. ", " or "", entry.percent,
    entry.active and "" or ", not active")
end

local function toggle(key)
  return function()
    panel.open[key] = not panel.open[key] or nil
    panels.refresh("skills")
  end
end

-- A row that opens and closes what is inside.
local function branch(key, name, depth, best)
  local open = panel.open[key]
  return {
    key = key, text = name, note = best and "Best: " .. best or nil, wraps = true, indent = depth,
    icon = open and "down" or "right", iconToken = "ink", onClick = toggle(key),
    name = string.format("%s%s, %s", name, best and ", best: " .. best or "", open and "open" or "closed"),
  }
end

local function leaf(key, name, depth, entry)
  return { key = key, text = name, note = how(entry), wraps = true, indent = depth, dim = not entry.active }
end

local function grow(rows, nodes, depth)
  for _, node in ipairs(nodes) do
    if node.inside[1] then
      rows[#rows + 1] = branch("skill " .. node.key, node.name, depth, node.best.rank)
      if panel.open["skill " .. node.key] then
        if node.entry then
          rows[#rows + 1] = leaf("own " .. node.key, "Overall", depth + 1, node.entry)
        end
        grow(rows, node.inside, depth + 1)
      end
    else
      rows[#rows + 1] = leaf("skill " .. node.key, node.name, depth, node.entry)
    end
  end
end

-- ---- The guild's pages ------------------------------------------------------------------------------------------

local function spaced(topic)
  return (topic:gsub("_", " "))
end

local function shown(topic)
  return (spaced(topic):gsub("^[a-z]", string.upper))
end

local function read(topic)
  panel.reading, panel.page = topic, nil
  state.guildPage(topic)
  panels.refresh("skills")
end

local function back()
  panel.reading, panel.page = nil, nil
  panels.refresh("skills")
end

-- The pages of the guild among those that a text names, each once. The game takes them with spaces or underscores.
local function known(names)
  local topics, made, seen = {}, {}, { [panel.reading] = true }
  for _, group in ipairs(state.guildHelp) do
    for _, topic in ipairs(group.pages) do
      topics[spaced(topic):lower()] = topic
    end
  end
  for _, name in ipairs(names) do
    local topic = topics[spaced(name):lower()]
    if topic and not seen[topic] then
      seen[topic] = true
      made[#made + 1] = { text = shown(topic), onClick = function() read(topic) end }
    end
  end
  return made
end

local function drawPage(self)
  if not self.back then
    self.bar = parts.label(self.box, "bar", { 0, 0, "100%", 10 }, "raised")
    self.back = parts.button(self.box, { 0, 0, 10, 10 }, { id = "back", text = "Back", tip = "Back to the skills",
      icon = "left", onClick = back })
    self.text = parts.page(self.box, { 0, 0, "100%", "100%" }, {})
  end
  local high = math.floor(self.textSize * 1.9)
  parts.place(self.bar, 0, 0, "100%", high + 12)
  parts.place(self.back, 12, 6, 84, high)
  local size = self.text.size ~= self.textSize
  self.text.size = self.textSize
  parts.place(self.text, 0, high + 12, "100%", self.h - high - 12)
  local what = self.page or self.reading
  if what ~= self.written then
    self.written = what
    if self.page then
      self.text.more("See also", known(self.text.set(self.page)))
    else
      self.text.wait("The guild's page about " .. spaced(self.reading) .. " is on its way.")
    end
  elseif size then
    self.text.fit()
  end
end

-- Not one of the topics: several events of one moment come to a panel without what they brought. A page that the
-- player did not wait for is let go.
bus.on("guildPage", "skills", function(page)
  if page.topic == panel.reading then
    panel.page = page.text
    panels.refresh("skills")
  end
end)

bus.on("connected", "skills", function()
  if not state.connected then
    panel.open, panel.reading, panel.page = {}, nil, nil
  end
end)

-- ---- The panel --------------------------------------------------------------------------------------------------

local function rows()
  local all = {}
  local function heading(text)
    all[#all + 1] = { key = "heading " .. text, text = text, heading = true }
  end
  if state.told.gains then
    heading("This session")
    for i, gain in ipairs(state.gains) do
      all[#all + 1] = { key = "gain " .. i, text = gain.name, right = string.format("%+.2f%%", gain.percent) }
    end
    if not state.gains[1] then
      all[#all + 1] = { key = "no gain", text = "No gains yet this session.", dim = true, last = true }
    end
  end
  if state.training[1] then
    heading("Training")
    grow(all, tree(), 0)
  end
  if state.guildHelp[1] then
    heading("Guild help")
  end
  for _, group in ipairs(state.guildHelp) do
    local key = "help " .. group.category
    all[#all + 1] = branch(key, shown(group.category), 0)
    for _, topic in ipairs(panel.open[key] and group.pages or {}) do
      all[#all + 1] = { key = key .. " " .. topic, text = shown(topic), indent = 1,
        tip = "Read about " .. spaced(topic), onClick = function() read(topic) end }
    end
  end
  return all
end

function panel:build(box)
  self.back, self.written = nil, nil
  self.list = parts.list(box, { rowHeight = 34, empty = "What you learn shows here." })
end

function panel:draw()
  if self.reading and not state.guildHelp[1] then
    self.reading, self.page = nil, nil
  end
  local reading = self.reading ~= nil
  parts.shown(self.list, not reading)
  if self.back then
    for _, part in ipairs({ self.bar, self.back, self.text }) do
      parts.shown(part, reading)
    end
  end
  if reading then
    drawPage(self)
  else
    self.written = nil
    self.list.size = self.textSize
    self.list.set(rows())
  end
end

panels.register(panel)
