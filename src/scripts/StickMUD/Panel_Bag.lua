local panels, parts, state = StickMUD.panels, StickMUD.parts, StickMUD.state

local actions = {
  wielded = { "look", "unwield" }, worn = { "look", "remove" }, wearable = { "look", "wear", "drop" },
  plain = { "look" },
}
local others = { "look", "drop" }

local unknown = "What you carry shows here."

local panel = { id = "bag", title = "Bag", icon = "bag", topics = { "items", "status" } }

local function carried()
  return state.items.inv or {}
end

-- "%d" cannot hold a large fortune on Windows.
local function amount(number)
  return string.format("%.0f", number)
end

local function deposit()
  parts.confirm(string.format("Deposit all your gold, %s? This works only in a bank.", amount(state.status.gold or 0)),
    "Deposit all", function() StickMUD.typing.press("deposit all") end)
end

local function moneyRows()
  local rows, gold, bank = {}, state.status.gold, state.status.bank
  if gold then
    rows[#rows + 1] = { key = "gold", text = "Gold", right = amount(gold), actions = gold > 0 and {
      { text = "Deposit all", tip = "Put all your gold in the bank you are in", onClick = deposit },
    } or nil }
  end
  if bank then
    rows[#rows + 1] = { key = "bank", text = "Bank", right = amount(bank), actions = {
      { text = "Balance", tip = "Ask what is in your accounts",
        onClick = function() StickMUD.typing.press("balance") end },
    } }
  end
  return rows
end

-- ---- Containers -----------------------------------------------------------------------------------------------

-- self.opened holds "asked" for an open container until its contents came, then "listed".
local function toggle(self, id)
  if self.opened[id] then
    self.opened[id] = nil
  else
    for _, item in ipairs(carried()) do
      if item.id == id then
        self.opened[id] = "asked"
        state.openContainer(id)
      end
    end
  end
  panels.refresh("bag")
end

-- The state forgets what was in a container that left the bag. One that comes back is closed.
local function closeGone(self)
  local there = {}
  for _, item in ipairs(carried()) do
    there[item.id] = true
  end
  for id, how in pairs(self.opened) do
    if not there[id] or how == "listed" and not state.items.inside[id] then
      self.opened[id] = nil
    elseif state.items.inside[id] then
      self.opened[id] = "listed"
    end
  end
  for id in pairs(self.orders) do
    if not there[id] then
      self.orders[id] = nil
    end
  end
end

local function addInside(self, rows, id)
  local function inside()
    return state.items.inside[id] or {}
  end
  self.orders[id] = self.orders[id] or {}
  for _, group in ipairs(parts.things(inside(), self.orders[id])) do
    local row = parts.thingRow(group, group.kind == "plain" and {} or { "get" }, inside, id)
    row.key, row.indent = id .. " " .. group.key, 1
    rows[#rows + 1] = row
  end
  if not inside()[1] then
    rows[#rows + 1] = { key = id .. " none", indent = 1, dim = true,
      text = state.items.inside[id] and "It is empty." or "What is inside shows here." }
  end
end

-- ---- The panel ------------------------------------------------------------------------------------------------

local function addThing(self, rows, group)
  local row, id = parts.thingRow(group, actions[group.kind] or others, carried), group.ids[1]
  rows[#rows + 1] = row
  -- The heading above it says this already. More than that, as in "(wielded in left hand)", stays.
  if group.kind == "worn" or group.kind == "wielded" then
    row.text = row.text:gsub(" %(" .. group.kind .. "%)$", "")
  end
  if group.kind == "container" and id then
    local open = self.opened[id] ~= nil
    row.icon = open and "down" or "right"
    row.name = (open and "Close " or "Open ") .. parts.within(group.name)
    row.onClick = function() toggle(self, id) end
    if open then
      addInside(self, rows, id)
    end
  end
end

local function rows(self)
  if not state.status.name then
    return {}
  end
  local all, sections = moneyRows(), { wielded = {}, worn = {}, carried = {} }
  for _, group in ipairs(parts.things(carried(), self.order)) do
    table.insert(sections[group.kind] or sections.carried, group)
  end
  for _, section in ipairs({ { "wielded", "Wielded" }, { "worn", "Worn" }, { "carried", "Carried" } }) do
    local groups = sections[section[1]]
    if groups[1] then
      all[#all + 1] = { key = section[1], text = section[2], heading = true }
    end
    for _, group in ipairs(groups) do
      addThing(self, all, group)
    end
  end
  if not carried()[1] then
    all[#all + 1] = { key = "none", text = state.items.inv and "You carry nothing." or unknown, dim = true, last = true }
  end
  return all
end

function panel:build(box)
  self.opened, self.order, self.orders = {}, {}, {}
  self.list = parts.list(box, { rowHeight = 34, empty = unknown })
end

function panel:draw()
  closeGone(self)
  self.list.size = self.textSize
  self.list.set(rows(self))
end

panels.register(panel)
