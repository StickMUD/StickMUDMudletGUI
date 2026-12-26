StickMUD.panels = StickMUD.panels or { defs = {} }

local panels = StickMUD.panels
local bus, layout, parts = StickMUD.bus, StickMUD.layout, StickMUD.parts
local settings, timers = StickMUD.settings, StickMUD.timers

local slotNames = { "sideTop", "sideBottom", "secondTop", "secondBottom" }
local slotWords = {
  balanced = { sideTop = "Move to top", sideBottom = "Move to bottom" },
  full = {
    sideTop = "Move to left top", sideBottom = "Move to left bottom", secondTop = "Move to right top",
    secondBottom = "Move to right bottom",
  },
}

panels.running = panels.running or false
panels.level = panels.level or 0
panels.hosts = panels.hosts or {}
-- What waits for the next drawing, by panel: the arguments of its draw.
panels.due = panels.due or {}
-- What the frame knows of each panel. It is not in the panel's own table, where it could meet a field of the panel's.
panels.kept = panels.kept or {}
-- panels.guest is the guest that is in front now, and panels.under what the drawer showed before that guest took it.

local function kept(id)
  panels.kept[id] = panels.kept[id] or {}
  return panels.kept[id]
end

-- What the frame can use of what a panel answers.
local usable = {
  tabs = function(list)
    for _, tab in ipairs(list) do
      assert(tab.id ~= nil and type(tab.title) == "string", "a tab needs an id and a title")
      assert(type(tab.badge or 0) == "number", "a tab's badge is a number")
    end
  end,
  options = function(list)
    for _, item in ipairs(list) do
      assert(type(item.text) == "string" and type(item.onClick) == "function", "an option needs a text and an onClick")
    end
  end,
  note = function(note)
    assert(type(note) == "string", "a note is a text")
  end,
}

-- Runs one of a panel's own functions. An error in it, or an answer that cannot be used, costs that panel only: it
-- is reported once, and the first result is false.
local function call(self, name, ...)
  local own = kept(self.id)
  local done, first, second = pcall(function(...)
    local answer, more = self[name](self, ...)
    if usable[name] and answer then
      usable[name](answer)
    end
    return answer, more
  end, ...)
  if done then
    return true, first, second
  end
  own.reported = own.reported or {}
  if own.reported[name] ~= first then
    own.reported[name] = first
    debugc(string.format("StickMUD: %s of the panel %s failed: %s", name, tostring(self.id), tostring(first)))
  end
  return false
end

local function there(id)
  local def = panels.defs[id]
  if not (def and def.available) then
    return def ~= nil
  end
  local done, available = call(def, "available")
  return done and available == true
end
panels.there = there

-- What the panels say about themselves changed: which are open, which hold something new.
local function announce()
  bus.emit("panels")
end

-- ---- Drawing --------------------------------------------------------------------------------------------------

-- A build that failed is not tried again before the panel is put away and shown again.
local function draw(self, ...)
  local own = kept(self.id)
  if own.failed then
    return
  end
  if not own.built then
    own.built = call(self, "build", self.box)
    own.failed = not own.built
  end
  local done = own.built and call(self, "draw", ...)
  if not done and not own.problem then
    own.problem = parts.label(self.box, "problem", { 0, 0, "100%", "100%" }, "page")
    parts.write(own.problem, "This panel hit a problem.", 14, "center")
  end
  if own.problem then
    parts.shown(own.problem, not done)
    if not done then
      own.problem:raise()
      parts.raisePopup()
      if own.built and self.away then
        call(self, "away")
      end
    end
  end
end

local function drawDue()
  panels.timer = nil
  local due = panels.due
  panels.due = {}
  for id, what in pairs(due) do
    if panels.isVisible(id) then
      draw(panels.defs[id], unpack(what, 1, what.count))
    end
  end
end

-- However much happens at once, a panel draws once: with the topic and what came with it for one event, with the
-- topic alone for several of one kind, and with nothing for more, which means draw everything.
local function ask(id, ...)
  local old = panels.due[id]
  if not old then
    panels.due[id] = { count = select("#", ...), ... }
  elseif old[1] == nil or old[1] ~= (...) then
    panels.due[id] = { count = 0 }
  else
    panels.due[id] = { count = 1, old[1] }
  end
  panels.timer = panels.timer or tempTimer(0, drawDue)
end

function panels.refresh(id)
  if panels.isVisible(id) then
    ask(id)
  end
end

-- For words that grow old, such as "2 min ago". It ends when the panel is put away.
function panels.refreshIn(id, seconds)
  local due = timers.now() + seconds
  timers.every("panel." .. id, function()
    if timers.now() >= due then
      timers.stop("panel." .. id)
      panels.refresh(id)
    end
  end)
end

-- ---- Places ---------------------------------------------------------------------------------------------------

-- A guest comes and goes by itself, as a video does. So its turn at the front is never saved, and it has no "Hide".
local function isGuest(id)
  return id ~= nil and panels.defs[id] ~= nil and panels.defs[id].guest == true
end
panels.isGuest = isGuest

-- The rail always has these.
local always = { settings = true, sound = true, support = true }

local function isHidden(id)
  return not isGuest(id) and not always[id] and settings.get("hidden")[id] == true
end
panels.isHidden = isHidden

-- The panels of a slot that a player can see there, in their order.
local function inSlot(slot)
  local ids = {}
  for _, id in ipairs(settings.get("slots")[slot]) do
    if there(id) and not isHidden(id) then
      ids[#ids + 1] = id
    end
  end
  return ids
end

panels.inSlot = inSlot

local function slotOf(id)
  for slot, ids in pairs(settings.get("slots")) do
    if table.contains(ids, id) then
      return slot
    end
  end
end
panels.slotOf = slotOf

-- The slot a panel has on screen now, or nil.
local function place(id)
  local slot = slotOf(id)
  if slot and there(id) and layout.r and layout.r.slots[slot] and not isHidden(id) then
    return slot
  end
end
panels.place = place

-- The panel that the player has in front in a slot, whatever guest covers it: the saved one, else the first.
function panels.chosen(slot)
  local ids, saved = inSlot(slot), settings.get("front")[slot]
  if table.contains(ids, saved) and not isGuest(saved) then
    return saved
  end
  for _, id in ipairs(ids) do
    if not isGuest(id) then
      return id
    end
  end
end

function panels.front(slot)
  local ids = inSlot(slot)
  return table.contains(ids, panels.guest) and panels.guest or panels.chosen(slot) or ids[1]
end

function panels.isVisible(id)
  return panels.running and kept(id).shown == true
end

-- Whether a panel got something new while it was not on screen. One with a badge says so by its badge.
function panels.isNew(id)
  local def = panels.defs[id]
  return def ~= nil and (kept(id).fresh == true or (tonumber(def.badge) or 0) > 0)
end

local function putAway(self)
  if kept(self.id).shown then
    kept(self.id).shown = false
    parts.shown(self.box, false)
    parts.endPopup(kept(self.id).menu)
    timers.stop("panel." .. self.id)
    if self.away and kept(self.id).built then
      call(self, "away")
    end
  end
end

-- Lets a panel that is on screen end what it has running before its widgets are deleted.
local function rest(self)
  if self.away and kept(self.id).shown and kept(self.id).built then
    call(self, "away")
  end
end

-- Puts a panel's box on the window. It draws when it was not there, and when its size is new.
local function put(self, x, y, w, h)
  local own = kept(self.id)
  self.textSize = settings.get("textSize")[self.id] or 14
  if own.failed and not own.shown then
    self.box:delete()
    self.box = nil
    own.failed, own.problem, own.level = nil, nil, nil
  end
  if not self.box then
    self.box = parts.container("sm_panel_" .. self.id, Geyser, { x, y, w, h })
  end
  local again = not own.shown or self.w ~= w or self.h ~= h
  self.w, self.h = w, h
  parts.place(self.box, x, y, w, h)
  if not own.shown then
    own.shown, own.fresh = true, nil
    parts.shown(self.box, true)
  end
  -- A frame that was made after the panel lies over it.
  if (own.level or 0) < panels.level then
    self.box:raiseAll()
    parts.raisePopup()
    own.level = panels.level
  end
  if again then
    ask(self.id)
  end
end

-- A menu that closes when its panel leaves the screen.
function panels.menu(id, anchor, items)
  kept(id).menu = parts.menu(anchor, items)
  return kept(id).menu
end

-- The items are those of the tabs that had no room. The panel's own come after them.
local function menuOf(id, anchor, items)
  local self = panels.defs[id]
  if self and self.options then
    local done, own = call(self, "options")
    for _, item in ipairs(done and own or {}) do
      items[#items + 1] = item
    end
  end
  if self then
    local own = slotOf(id)
    if isHidden(id) then
      items[#items + 1] = { text = "Put back", onClick = function() panels.show(id) end }
    elseif own then
      for _, slot in ipairs(slotNames) do
        local words = (slotWords[layout.r.mode] or {})[slot]
        if words and slot ~= own then
          items[#items + 1] = { text = words, onClick = function() panels.move(id, slot) end }
        end
      end
    end
    local function size(by)
      return function()
        local sizes = settings.get("textSize")
        sizes[id] = math.max(10, math.min(24, (sizes[id] or 14) + by))
        settings.set("textSize", sizes)
      end
    end
    items[#items + 1] = { text = "Smaller text", onClick = size(-1) }
    items[#items + 1] = { text = "Larger text", onClick = size(1) }
    if place(id) and not isGuest(id) then
      items[#items + 1] = { text = "Hide", onClick = function()
        panels.hide(id)
        echo("main", "\nHidden. Settings shows it again.\n")
      end }
    end
  end
  if #items == 0 then
    return
  elseif self then
    panels.menu(id, anchor, items)
  else
    parts.menu(anchor, items)
  end
end

-- A panel's own tabs, and which of them is open.
local function tabsOf(self)
  if self and self.tabs then
    local done, list, front = call(self, "tabs")
    if done and list then
      return list, front
    end
  end
  return {}
end

-- A frame with a row of tabs over one panel: a slot, or the drawer. pick(id) chooses among its panels.
function panels.host(name, pick, closes)
  local host = { ids = {}, box = parts.container("sm_" .. name, Geyser, { 0, 0, 10, 10 }) }
  panels.level = panels.level + 1
  parts.label(host.box, "back", { 0, 0, "100%", "100%" }, "slot")
  local empty = parts.label(host.box, "empty", { 14, 0, "100%-28", "100%" }, "dim")

  local function pickOwn(tab)
    local self = panels.defs[host.id]
    if self and self.pickTab then
      call(self, "pickTab", tab)
      host.tabs()
      ask(host.id)
    end
  end

  -- Whether the panel has the frame to itself, and whether its own tabs are in the first row then.
  local alone, ownFirst = false, false
  local own = parts.tabs(host.box, { id = "own", second = true, x = 1, y = parts.tabHeight, onPick = pickOwn })
  local top
  top = parts.tabs(host.box, { x = 1, closes = closes, onPick = function(id)
    (ownFirst and pickOwn or pick)(id)
  end, onMenu = function(anchor)
    local items = top.hiddenItems()
    for _, item in ipairs(own.hiddenItems()) do
      items[#items + 1] = item
    end
    menuOf(host.id, anchor, items)
  end })

  -- Writes the tabs again, for a new count or a new front tab.
  function host.tabs()
    local self = panels.defs[host.id]
    local done, note = false, nil
    if self and self.note then
      done, note = call(self, "note")
    end
    note = done and note or nil
    local ownTabs, ownFront = tabsOf(self)
    ownFirst = alone and #ownTabs > 0
    if ownFirst then
      top.set(ownTabs, ownFront, note)
    else
      local list = {}
      for _, id in ipairs(host.ids) do
        list[#list + 1] = { id = id, title = panels.defs[id].title, badge = tonumber(panels.defs[id].badge) }
      end
      top.set(list, host.id, note)
    end
    own.set(alone and {} or ownTabs, ownFront)
  end

  -- ids are the panels to choose from, and id the one to show, or nil for an empty frame.
  function host.set(r, ids, id)
    host.ids, host.id = ids, id
    parts.place(host.box, r.x, r.y, r.w, r.h)
    parts.shown(host.box, true)
    local self = panels.defs[id]
    local hasOwn = self ~= nil and self.tabs ~= nil
    alone = hasOwn and #ids == 1 and not closes
    local second = hasOwn and not alone
    parts.shown(empty, id == nil)
    if not id then
      parts.write(empty, (parts.wrap("No panel is here. Settings shows a hidden one, and a panel's menu can move it here.",
        r.w - 28)), 14)
    end
    host.tabs()
    if self then
      local down = parts.tabHeight * (second and 2 or 1)
      put(self, r.x + 1, r.y + down, r.w - 1, r.h - down)
    end
  end

  function host.hide()
    host.ids, host.id = {}, nil
    parts.shown(host.box, false)
  end

  return host
end

-- ---- What a player and the rest of the GUI can do ---------------------------------------------------------------

-- Puts every panel where the layout and the player's choices say.
function panels.arrange()
  local r = layout.r
  if not (panels.running and r) then
    return
  end
  -- A drawer's panel that has a place now goes to the front there.
  local drawer, guest = StickMUD.drawer, panels.guest
  -- A guest that has no place is in the drawer, also when it lost its place just now.
  if there(guest) and not place(guest) and drawer.id ~= guest then
    drawer.id, panels.under = guest, drawer.id
  end
  local wanted, opened = {}, drawer.id
  if opened and place(opened) then
    -- A guest that goes to its place leaves the drawer to what it had covered there.
    local covered = isGuest(opened) and panels.under
    drawer.id = covered and there(covered) and not place(covered) and covered or nil
    panels.show(opened)
  elseif opened and not there(opened) then
    drawer.id = nil
  end
  if drawer.id then
    wanted[drawer.id] = true
  end
  for _, slot in ipairs(slotNames) do
    local at, host = r.slots[slot], panels.hosts[slot]
    if at then
      local ids, front = inSlot(slot), panels.front(slot)
      if not host then
        host = panels.host(slot, panels.show)
        panels.hosts[slot] = host
      end
      if front then
        wanted[front] = true
      end
      host.want = { at, ids, front }
    elseif host then
      host.hide()
      host.want = nil
    end
  end
  for id, def in pairs(panels.defs) do
    if not wanted[id] then
      putAway(def)
    end
  end
  for _, slot in ipairs(slotNames) do
    local host = panels.hosts[slot]
    if host and host.want then
      host.set(unpack(host.want, 1, 3))
    end
  end
  drawer.arrange()
  announce()
end

-- id, title, icon, topics (a list); build(self, box) once; draw(self, topic, ...) with no topic for everything.
-- Optional: options(self) -> menu items; available(self) -> boolean; tabs(self) -> list, front, with pickTab(self, id);
-- note(self) -> a word for the tab row; badge, the number of new things, on its tab; news(self, topic, ...), for every
-- event while the panel is hidden -> true when it has something new, which a badge tells by itself; guest, true for a
-- panel that comes and goes by itself; away(self), when it is put away, fails to draw or goes with the GUI. A panel's
-- timer has the owner "panel." and its id, and ends when it is put away.
function panels.register(def)
  local old = panels.defs[def.id]
  if old and old.box then
    rest(old)
    parts.still()
    old.box:delete()
    panels.kept[def.id] = nil
  end
  panels.defs[def.id] = def
  if panels.running then
    panels.listen(def)
    panels.arrange()
  end
end

function panels.listen(def)
  bus.off("panel." .. def.id)
  for _, topic in ipairs(def.topics or {}) do
    bus.on(topic, "panel." .. def.id, function(...)
      if panels.isVisible(def.id) then
        ask(def.id, topic, ...)
      elseif def.news then
        local before = panels.isNew(def.id)
        local done, new = call(def, "news", topic, ...)
        if done and new then
          kept(def.id).fresh = true
        end
        if panels.isNew(def.id) ~= before then
          announce()
        end
      end
    end)
  end
end

-- Writes the tab row that has a panel in it, also behind another tab, after a count or a note of it changed.
function panels.tabs(id)
  for _, host in pairs(panels.hosts) do
    if table.contains(host.ids, id) then
      host.tabs()
    end
  end
end

local function bring(id, slot)
  if isGuest(id) then
    panels.guest = id
    panels.arrange()
    return
  end
  local covered = panels.guest and slotOf(panels.guest) == slot
  if covered then
    panels.guest = nil
  end
  local front = settings.get("front")
  front[slot] = id
  settings.set("front", front)
  if covered then
    panels.arrange()
  end
end

-- Brings a panel to the front of its slot, and back when it was hidden.
function panels.show(id)
  local slot, hidden = slotOf(id), settings.get("hidden")
  hidden[id] = nil
  settings.set("hidden", hidden)
  if slot and there(id) then
    bring(id, slot)
  end
end

-- For a guest that goes: what the player had in front, or in the drawer, comes back.
function panels.leave(id)
  local drawer = StickMUD.drawer
  if panels.guest == id then
    panels.guest = nil
  end
  if drawer.id == id then
    drawer.id = panels.under
  end
  panels.under = nil
  panels.arrange()
end

function panels.hide(id)
  if isGuest(id) then
    return
  end
  local hidden = settings.get("hidden")
  hidden[id] = true
  settings.set("hidden", hidden)
end

function panels.move(id, slot)
  local slots = settings.get("slots")
  for _, ids in pairs(slots) do
    local at = table.index_of(ids, id)
    if at then
      table.remove(ids, at)
    end
  end
  table.insert(slots[slot], id)
  settings.set("slots", slots)
  bring(id, slot)
end

-- What a click on a panel's icon does: to the front where it has a place, else in and out as a drawer.
function panels.open(id)
  if place(id) then
    StickMUD.drawer.id = nil
    panels.show(id)
    panels.arrange()
  else
    StickMUD.drawer.toggle(id)
  end
end

function panels.start()
  panels.running = true
  for _, def in pairs(panels.defs) do
    panels.listen(def)
  end
  bus.on("layout", "panels", panels.arrange)
  bus.on("theme", "panels", function()
    for id in pairs(panels.defs) do
      panels.refresh(id)
    end
  end)
  bus.on("settings", "panels", function(key)
    if key == "slots" or key == "front" or key == "hidden" then
      panels.arrange()
    elseif key == "textSize" then
      for id, def in pairs(panels.defs) do
        local size = settings.get("textSize")[id] or 14
        if size ~= def.textSize then
          def.textSize = size
          panels.refresh(id)
        end
      end
    end
  end)
  panels.arrange()
end

function panels.stop()
  panels.running = false
  bus.off("panels")
  if panels.timer then
    killTimer(panels.timer)
    panels.timer = nil
  end
  parts.still()
  for _, def in pairs(panels.defs) do
    rest(def)
  end
  panels.due, panels.hosts, panels.kept, panels.level = {}, {}, {}, 0
  panels.guest, panels.under = nil, nil
  for id, def in pairs(panels.defs) do
    bus.off("panel." .. id)
    timers.stop("panel." .. id)
    def.box, def.w, def.h = nil, nil, nil
  end
end
