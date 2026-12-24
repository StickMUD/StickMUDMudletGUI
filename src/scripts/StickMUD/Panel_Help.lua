local bus, panels, parts, state, timers = StickMUD.bus, StickMUD.panels, StickMUD.parts, StickMUD.state, StickMUD.timers
local lower = state.lower

local inset, gap = 12, 8

-- What the game's help command takes for something else than a page.
local reserved = {
  all = true, search = true, results = true, categories = true, guild = true, gild = true, lord = true,
}

local old = panels.defs.help

-- open: the categories that are open. They last as long as the connection.
local panel = { id = "help", title = "Help", icon = "help", topics = { "help" }, open = old and old.open or {} }

local function spaced(name)
  return (name:gsub("_", " "))
end

local function shown(name)
  return state.capital(spaced(name))
end

-- In how many categories the game has a page of this name, those of the player's guild among them.
local function places(page)
  local count, wanted = 0, lower(spaced(page))
  for _, groups in ipairs({ state.help, state.guildHelp }) do
    for _, group in ipairs(groups) do
      for _, other in ipairs(group.pages) do
        count = count + (lower(spaced(other)) == wanted and 1 or 0)
      end
    end
  end
  return count
end

-- The category goes along where the page's name alone would make the game ask which one is meant. Nil for a name that
-- is not of the form that the game gives its pages.
local function commandFor(category, page)
  if not (category:find("^[A-Za-z][A-Za-z ]*$") and page:find("^[A-Za-z0-9][A-Za-z0-9 _'.-]*$")) then
    return
  end
  local alone = not reserved[lower(page)] and not page:find("^%d+$") and places(page) == 1
  return alone and "help " .. page or string.format("help %s %s", category, page)
end

local function toggle(category)
  return function()
    panel.open[category] = not panel.open[category] or nil
    panels.refresh("help")
  end
end

local function pageRow(category, page)
  local command = commandFor(category, page)
  return { key = category .. "/" .. page, text = shown(page), indent = 1, dim = not command,
    onClick = command and function() StickMUD.typing.press(command, true) end or nil }
end

-- Each word of the filter has to be somewhere in the page's name or its category's.
local function matches(category, page, filter)
  local all = lower(shown(category) .. "\n" .. spaced(page))
  for word in filter:gmatch("[^ ]+") do
    if not all:find(lower(spaced(word)), 1, true) then
      return false
    end
  end
  return true
end

local function rows(filter)
  local all = {}
  for _, group in ipairs(state.help) do
    local category = group.category
    local name, open = shown(category), panel.open[category]
    if filter == "" then
      all[#all + 1] = { key = category, text = name, icon = open and "down" or "right", iconToken = "ink",
        name = name .. (open and ", open" or ", closed"), onClick = toggle(category) }
      for _, page in ipairs(open and group.pages or {}) do
        all[#all + 1] = pageRow(category, page)
      end
    else
      local found = false
      for _, page in ipairs(group.pages) do
        if matches(category, page, filter) then
          if not found then
            found = true
            all[#all + 1] = { key = "found " .. category, text = name, heading = true }
          end
          all[#all + 1] = pageRow(category, page)
        end
      end
    end
  end
  return all
end

local function fill(self)
  local filter, any = self.filter, state.help[1] ~= nil
  local high = math.floor(self.textSize * 1.4) + 14
  local room = self.w - 2 * inset
  parts.shown(self.input, any)
  parts.shown(self.clear, any and filter ~= "")
  parts.place(self.input, inset, gap, room - (filter ~= "" and high + 6 or 0), high)
  parts.place(self.clear, inset + room - high, gap, high, high)
  self.list.size = self.textSize
  self.list.empty = any and string.format("Nothing matches “%s”.", filter) or "Help topics arrive when you sign in."
  local top = any and high + 2 * gap or 0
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

bus.on("connected", "help", function()
  if not state.connected then
    panel.open = {}
  end
end)

function panel:build(box)
  self.filter = ""
  self.input = parts.input(box, "filter", { inset, gap, 10, 10 }, { hint = "Find a topic",
    name = "Find a help topic by its name or category", onEnter = function(typed) apply(self, typed) end })
  self.clear = parts.button(box, { 0, gap, 10, 10 }, { id = "clear", icon = "close", tip = "Show every category",
    onClick = function()
      self.input:clear()
      apply(self, "")
    end })
  self.list = parts.list(box, { rowHeight = 34 })
end

function panel:draw()
  self.input.setSize(self.textSize)
  fill(self)
  -- Mudlet does not tell when somebody types into a command line of ours.
  timers.every("panel.help", function() apply(self, self.input.typed()) end)
end

panels.register(panel)
