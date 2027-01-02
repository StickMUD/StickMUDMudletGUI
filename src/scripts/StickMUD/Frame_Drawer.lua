StickMUD.drawer = StickMUD.drawer or {}

local drawer = StickMUD.drawer
local layout, panels = StickMUD.layout, StickMUD.panels

local function pick(id)
  local guest = panels.guest
  if panels.isGuest(id) then
    -- Arranging puts it here, and keeps what was here for later.
    panels.guest = id
  else
    if guest and not panels.place(guest) then
      panels.guest = nil
    end
    drawer.id = id
  end
  panels.arrange()
end

-- One panel at a time, over the game beside the rail. It never changes the borders, so the text keeps its wrap.
function drawer.toggle(id)
  if not panels.there(id) then
    return
  end
  pick(drawer.id ~= id and id or nil)
end

function drawer.close()
  if drawer.id then
    pick(nil)
  end
end

-- The X of the drawer. A panel may have something to put away with it.
local function closed()
  local def = panels.defs[panels.hosts.drawer.id]
  drawer.close()
  if def and def.closed then
    def.closed()
  end
end

-- For panels.arrange: draws the frame for drawer.id. The other panels of its slot are a tab away when that slot is
-- not on screen, because some of them have no icon on the rail.
function drawer.arrange()
  local host, id = panels.hosts.drawer, drawer.id
  if not id then
    if host then
      host.hide()
    end
    return
  end
  if not host then
    host = panels.host("drawer", pick, closed)
    panels.hosts.drawer = host
  end
  local slot = panels.slotOf(id)
  local ids = slot and not layout.r.slots[slot] and panels.inSlot(slot) or {}
  if not table.contains(ids, id) then
    ids = { id }
  end
  host.set(layout.r.drawer, ids, id)
end
