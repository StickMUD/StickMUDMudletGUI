local t = require("harness")
local fixtures = require("fixtures")

-- An id as the game makes them: forty hex digits.
local function id(number)
  return string.format("%040x", number)
end

local function item(number, name, attrib)
  return { id = id(number), name = name, icon = 0, attrib = attrib or "t" }
end

local function items(m, location, ...)
  m.receive("Char.Items.List", { location = location, items = select("#", ...) > 0 and { ... } or "" })
end

local function person(name, fullname)
  return { name = name, fullname = fullname or name:gsub("^%l", string.upper) .. " is here" }
end

-- A character in a room, with one of the two panels in front.
local function window(front, options, guild)
  local m = t.mudlet(options)
  m.start()
  m.receive("Char.Name", { name = "Tamarindo", fullname = "Tamarindo the Wary" })
  m.receive("Char.Status", t.copy(fixtures["Char.Status"],
    { name = "Tamarindo", class = guild or "ninja", gold = 1204, bank = 35000 }))
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { details = "" }))
  m.receive("Room.Players", "")
  StickMUD.panels.open(front)
  m.advance(0)
  return m
end

local function plain(text)
  return (text:gsub("<br/?>", " / "):gsub("<[^>]*>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"')
    :gsub("&#39;", "'"):gsub("&amp;", "&"))
end

local function visible(m, name)
  local widget = m.widget(name)
  return widget ~= nil and widget.visible
end

local function words(m, name)
  return visible(m, name) and plain(m.widget(name).text) or nil
end

-- The rows a player sees, from the top: { name, text, right, buttons, y }.
local function rows(m, panel)
  local list, made = "sm_panel_" .. panel .. "_list_", {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.name:find("^" .. list .. "row%d+$") then
      local row = { name = widget.name, y = widget.y, text = words(m, widget.name .. "_text"),
        right = words(m, widget.name .. "_right"), buttons = {} }
      while visible(m, widget.name .. "_action" .. #row.buttons + 1) do
        row.buttons[#row.buttons + 1] = words(m, widget.name .. "_action" .. #row.buttons + 1)
      end
      made[#made + 1] = row
    end
  end
  table.sort(made, function(a, b) return a.y < b.y end)
  return made
end

local function texts(m, panel)
  local made = {}
  for i, row in ipairs(rows(m, panel)) do
    made[i] = row.text
  end
  return made
end

local function find(m, panel, text)
  for _, row in ipairs(rows(m, panel)) do
    if row.text == text then
      return row
    end
  end
  error("no row says " .. text .. ", only: " .. table.concat(texts(m, panel), ", "), 2)
end

local function has(m, panel, text)
  return table.contains(texts(m, panel), text)
end

local function button(m, panel, text, word)
  local row = find(m, panel, text)
  for i, said in ipairs(row.buttons) do
    if said == word then
      return row.name .. "_action" .. i
    end
  end
  error(text .. " has no " .. word .. ", only: " .. table.concat(row.buttons, ", "), 2)
end

local function press(m, panel, text, word)
  m.click(button(m, panel, text, word))
end

local function requests(m)
  local made = {}
  for _, message in ipairs(m.gmcpSent) do
    made[#made + 1] = message:match("^Char%.Items%.Contents .*")
  end
  return made
end

local function asked(m)
  local made = {}
  for _, message in ipairs(m.gmcpSent) do
    if message == "Char.Items.Inv" or message == "Char.Items.Room" then
      made[#made + 1] = message
    end
  end
  return made
end

local function question(m)
  local said = words(m, "sm_popup_question")
  return said and said:gsub(" / ", " ")
end

local function carry(m, ...)
  items(m, "inv", ...)
  m.advance(0)
end

-- ---- Room -----------------------------------------------------------------------------------------------------

t.test("the room lists people, creatures and things, and a click on a player opens the card", function()
  local m = window("room")
  local opened = {}
  m.receive("Room.Players", { person("rowena"), person("orin", " Orin the Bold is here") })
  items(m, "room", item(1, "A pale wraith", "m"), item(2, "A brass lantern"))
  m.advance(0)
  t.eq(texts(m, "room"), { "People", "Rowena", "Orin", "Creatures", "A pale wraith", "Things", "A brass lantern" })
  t.eq(find(m, "room", "Rowena").buttons, {}, "nobody gets a person")
  -- The card is looked up at each click, as the real one comes later.
  StickMUD.card.open = function(name) opened[#opened + 1] = name end
  m.click(find(m, "room", "Orin").name)
  t.eq(opened, { "Orin" })
  t.eq(m.sent, {})
  local row = m.widget(find(m, "room", "Orin").name)
  t.eq({ row.accessibleName, row.accessibleRole, row.tooltip }, { "About Orin", "button", "Orin the Bold is here" })
end)

t.test("somebody who comes or goes is seen at once", function()
  local m = window("room")
  m.receive("Room.AddPlayer", person("rowena"))
  m.advance(0)
  t.eq(texts(m, "room"), { "People", "Rowena", "Things", "You see nothing here." })
  m.receive("Room.RemovePlayer", "rowena")
  m.advance(0)
  t.eq(texts(m, "room"), { "People", "You see nobody else here.", "Things", "You see nothing here." })
end)

t.test("each thing in the room has the actions of its kind", function()
  local m = window("room")
  items(m, "room", item(1, "A pale wraith", "m"), item(2, "A torch", "t"), item(3, "Corpse of a rat", "d"),
    item(4, "A stone fountain", ""), item(5, "A kite shield", "W"), item(6, "A leather bag", "c"))
  m.advance(0)
  local function buttons(text)
    return find(m, "room", text).buttons
  end
  t.eq(buttons("A pale wraith"), { "Look" })
  t.eq(buttons("A torch"), { "Look", "Get" })
  t.eq(buttons("Corpse of a rat"), { "Look", "Get" })
  t.eq(buttons("A stone fountain"), { "Look" })
  t.eq(buttons("A kite shield"), { "Look", "Get" })
  t.eq(buttons("A leather bag"), { "Look", "Get" })
  press(m, "room", "A pale wraith", "Look")
  press(m, "room", "A torch", "Get")
  press(m, "room", "Corpse of a rat", "Get")
  t.eq(m.sent, { "\\look at " .. id(1), "\\get " .. id(2), "\\get " .. id(3) })
  t.eq(m.widget(button(m, "room", "A torch", "Get")).accessibleName, "Get a torch")
end)

t.test("nobody is offered Consider, also not a thief: the game's command knows no ids", function()
  local m = window("room", nil, "thief")
  items(m, "room", item(1, "A pale wraith", "m"))
  m.advance(0)
  t.eq(find(m, "room", "A pale wraith").buttons, { "Look" })
end)

t.test("a room with nobody and nothing says so", function()
  local m = window("room")
  t.eq(texts(m, "room"), { "People", "You see nobody else here.", "Things", "You see nothing here." })
  t.has(m.widget(find(m, "room", "You see nobody else here.").name .. "_text").style, StickMUD.theme.color("dim"))
  items(m, "room", item(1, "A pale wraith", "m"))
  m.advance(0)
  t.eq(texts(m, "room"),
    { "People", "You see nobody else here.", "Creatures", "A pale wraith", "Things", "You see nothing here." })
end)

t.test("before a room is known the panel says what will be there", function()
  local m = t.mudlet{ connected = false }
  m.start()
  StickMUD.panels.open("room")
  m.advance(0)
  t.eq(texts(m, "room"), {})
  t.eq(words(m, "sm_panel_room_list_empty"), "Who and what is in the room with you shows here.")
end)

t.test("what the place offers stands along the top, each with its icon and its word", function()
  local m = window("room")
  local top = m.widget("sm_panel_room_list").y
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { num = 20, details = { "bank", "shop", "something new" } }))
  m.advance(0)
  t.eq(words(m, "sm_panel_room_place_shop"), "Shop")
  t.eq(words(m, "sm_panel_room_place_bank"), "Bank")
  t.has(m.widget("sm_panel_room_place_bank_icon").style, "icons/bank-")
  t.ok(visible(m, "sm_panel_room_place_bank_icon"))
  local band, list = m.widget("sm_panel_room_places"), m.widget("sm_panel_room_list")
  t.eq(list.y, band.y + band.h)
  t.eq(list.y + list.h, m.widget("sm_panel_room").y + m.widget("sm_panel_room").h)
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { num = 21, details = "" }))
  m.advance(0)
  t.ok(not visible(m, "sm_panel_room_place_shop") and not visible(m, "sm_panel_room_place_bank_icon"))
  t.ok(not visible(m, "sm_panel_room_places"))
  t.eq(m.widget("sm_panel_room_list").y, top)
end)

t.test("a place that offers everything keeps every word in the panel", function()
  local m = window("room", { width = 1000, height = 700 })
  StickMUD.settings.set("textSize", { room = 20 })
  m.receive("Room.Info", t.copy(fixtures["Room.Info"],
    { num = 20, details = { "guild", "shop", "pub", "post", "bank", "trainer", "quest" } }))
  m.advance(0)
  local band, seen = m.widget("sm_panel_room_places"), {}
  for _, place in ipairs({ "shop", "bank", "trainer", "quest", "pub", "post", "guild" }) do
    local label = m.widget("sm_panel_room_place_" .. place)
    t.ok(label.visible, place)
    t.ok(label.x + label.w <= band.x + band.w and label.y + label.h <= band.y + band.h, place .. " is inside")
    t.ok(not seen[label.x .. " " .. label.y], place .. " has a spot of its own")
    seen[label.x .. " " .. label.y] = true
  end
end)

t.test("a new room without a word about it does not show the old one's people, creatures or things", function()
  local m = window("room")
  m.receive("Room.Players", { person("rowena") })
  items(m, "room", item(1, "A pale wraith", "m"), item(2, "A torch"))
  m.advance(0)
  -- What the game sends when one walks into the dark: the room, an empty list of players, no items.
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { num = 20, name = "A dark cave" }))
  m.receive("Room.Players", "")
  m.advance(0)
  t.eq(texts(m, "room"), { "People", "You see nobody else here.", "Things", "You see nothing here." })
end)

t.test("when light returns, the room shows what the game answers", function()
  local m = window("room")
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { num = 20, name = "A dark cave" }))
  m.receive("Room.Players", "")
  m.advance(3)
  t.eq(asked(m), {}, "walking into the dark asks nothing")
  m.receive("Room.Players", { person("rowena") })
  m.advance(1)
  t.eq(asked(m), { "Char.Items.Inv", "Char.Items.Room" })
  items(m, "inv", item(1, "A torch"))
  items(m, "room", item(2, "A pale wraith", "m"))
  m.advance(0)
  t.eq(texts(m, "room"),
    { "People", "Rowena", "Creatures", "A pale wraith", "Things", "You see nothing here." })
end)

-- ---- Bag ------------------------------------------------------------------------------------------------------

t.test("gold and bank are on top, and what is carried is in three groups", function()
  local m = window("bag")
  carry(m, item(1, "A torch"), item(2, "A kite shield (worn)", "w"), item(3, "A jewelled dagger (wielded)", "l"),
    item(4, "A horned helmet", "W"), item(5, "A guild mark", ""))
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Wielded", "A jewelled dagger", "Worn", "A kite shield", "Carried",
    "A torch", "A horned helmet", "A guild mark" })
  t.eq(find(m, "bag", "Gold").right, "1204")
  t.eq(find(m, "bag", "Bank").right, "35000")
end)

t.test("each thing in the bag has the actions of its kind, and nothing offers Wield", function()
  local m = window("bag")
  carry(m, item(1, "A torch"), item(2, "A kite shield (worn)", "w"), item(3, "A jewelled dagger (wielded)", "l"),
    item(4, "A horned helmet", "W"), item(5, "A guild mark", ""), item(6, "A leather bag", "c"),
    item(7, "Corpse of a rat", "d"), item(8, "A tame mouse", "m"))
  t.eq(find(m, "bag", "A kite shield").buttons, { "Look", "Remove" })
  t.eq(find(m, "bag", "A horned helmet").buttons, { "Look", "Wear", "Drop" })
  t.eq(find(m, "bag", "A jewelled dagger").buttons, { "Look", "Unwield" })
  t.eq(find(m, "bag", "A torch").buttons, { "Look", "Drop" })
  t.eq(find(m, "bag", "A leather bag").buttons, { "Look", "Drop" })
  t.eq(find(m, "bag", "A guild mark").buttons, { "Look" })
  for _, widget in ipairs(m.widgets()) do
    for _, said in ipairs({ widget.text or "", widget.tooltip or "", widget.accessibleName or "" }) do
      t.ok(not said:find("Wield%f[%W]"), widget.name .. " says " .. said)
    end
  end
  press(m, "bag", "A kite shield", "Remove")
  press(m, "bag", "A horned helmet", "Wear")
  press(m, "bag", "A torch", "Look")
  t.eq(m.sent, { "\\remove " .. id(2), "\\wear " .. id(4), "\\look at " .. id(1) })
end)

t.test("Unwield sends the command that knows ids", function()
  local m = window("bag")
  carry(m, item(3, "A jewelled dagger (wielded in left hand)", "l"))
  local row = rows(m, "bag")[4]
  t.has(m.widget(row.name).tooltip, "A jewelled dagger (wielded in left hand)")
  press(m, "bag", row.text, "Unwield")
  t.eq(m.sent, { "\\remove " .. id(3) })
end)

t.test("Drop asks first, by name, and Cancel drops nothing", function()
  local m = window("bag")
  carry(m, item(1, "A torch"), item(2, "Tinkly, the fairy of enlightenment"))
  press(m, "bag", "A torch", "Drop")
  t.eq(m.sent, {})
  t.eq(question(m), "Drop a torch?")
  m.click("sm_popup_no")
  t.eq(m.sent, {})
  press(m, "bag", "Tinkly, the fairy of enlightenment", "Drop")
  t.eq(question(m), "Drop Tinkly, the fairy of enlightenment?")
  m.click("sm_popup_yes")
  t.eq(m.sent, { "\\drop " .. id(2) })
  t.eq(question(m), nil)
end)

t.test("Deposit all asks first, and Balance does not", function()
  local m = window("bag")
  press(m, "bag", "Bank", "Balance")
  t.eq(m.sent, { "\\balance" })
  press(m, "bag", "Gold", "Deposit all")
  t.eq(m.sent, { "\\balance" })
  t.has(question(m), "Deposit all your gold, 1204?")
  m.click("sm_popup_yes")
  t.eq(m.sent, { "\\balance", "\\deposit all" })
end)

t.test("gold and bank show only what has arrived, and no gold cannot be deposited", function()
  local m = t.mudlet{}
  m.start()
  StickMUD.panels.open("bag")
  m.receive("Char.Name", { name = "Tamarindo", fullname = "Tamarindo" })
  m.advance(0)
  t.eq(texts(m, "bag"), { "What you carry shows here." })
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { gold = 0, bank = 3000000000 }))
  m.advance(0)
  t.eq(find(m, "bag", "Gold").right, "0")
  t.eq(find(m, "bag", "Gold").buttons, {})
  t.eq(find(m, "bag", "Bank").right, "3000000000")
  m.disconnect()
  m.raise("sysDisconnectionEvent")
  m.advance(0)
  t.eq(texts(m, "bag"), {})
  t.eq(words(m, "sm_panel_bag_list_empty"), "What you carry shows here.")
end)

t.test("until the game has listed what is carried, the bag claims nothing", function()
  local m = window("bag")
  t.eq(texts(m, "bag"), { "Gold", "Bank", "What you carry shows here." })
  t.has(m.widget(find(m, "bag", "What you carry shows here.").name .. "_text").style, StickMUD.theme.color("dim"))
  -- A login in the dark, then a torch: one thing is not all that is carried.
  m.receive("Char.Items.Add", { location = "inv", item = item(1, "A torch") })
  m.advance(1)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "What you carry shows here." })
  t.eq(asked(m), { "Char.Items.Inv", "Char.Items.Room" })
  carry(m, item(1, "A torch"), item(2, "A rope"))
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A torch", "A rope" })
  carry(m)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "You carry nothing." })
end)

t.test("a question that is open when the connection drops sends nothing", function()
  local m = window("bag")
  carry(m, item(1, "A torch"), item(6, "A leather bag", "c"))
  press(m, "bag", "A torch", "Drop")
  m.raise("sysDisconnectionEvent")
  if visible(m, "sm_popup_yes") then
    m.click("sm_popup_yes")
  end
  m.click(find(m, "bag", "A leather bag").name)
  t.eq(m.sent, {})
  t.eq(requests(m), {})
end)

t.test("a container opens and closes, and asks for its contents once per opening", function()
  local m = window("bag")
  carry(m, item(6, "A leather bag", "c"), item(1, "A torch"))
  m.advance(5)
  t.eq(requests(m), {})
  t.eq(m.widget(find(m, "bag", "A leather bag").name).accessibleName, "Open a leather bag")
  t.has(m.widget(find(m, "bag", "A leather bag").name .. "_icon").style, "icons/right-")
  m.click(find(m, "bag", "A leather bag").name)
  m.advance(0)
  t.eq(requests(m), { "Char.Items.Contents " .. id(6) })
  t.ok(has(m, "bag", "What is inside shows here."))
  items(m, id(6), item(10, "A ruby"), item(11, "A silk glove", "W"))
  m.advance(0)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A leather bag", "A ruby", "A silk glove", "A torch" })
  t.eq(find(m, "bag", "A ruby").buttons, { "Get" })
  t.eq(find(m, "bag", "A silk glove").buttons, { "Get" })
  t.ok(m.widget(find(m, "bag", "A ruby").name .. "_text").x > m.widget(find(m, "bag", "A torch").name .. "_text").x)
  press(m, "bag", "A ruby", "Get")
  t.eq(m.sent, { "\\get " .. id(10) .. " from " .. id(6) })
  t.eq(m.widget(find(m, "bag", "A leather bag").name).accessibleName, "Close a leather bag")
  t.has(m.widget(find(m, "bag", "A leather bag").name .. "_icon").style, "icons/down-")
  StickMUD.panels.refresh("bag")
  m.advance(5)
  t.eq(#requests(m), 1, "a redraw does not ask")
  m.click(find(m, "bag", "A leather bag").name)
  m.advance(0)
  t.ok(not has(m, "bag", "A ruby"))
  t.eq(#requests(m), 1, "closing does not ask")
  m.click(find(m, "bag", "A leather bag").name)
  m.advance(0)
  t.eq(#requests(m), 2, "opening again asks again")
  t.ok(has(m, "bag", "A ruby"), "what was in it shows until the answer")
  items(m, id(6))
  m.advance(0)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A leather bag", "It is empty.", "A torch" })
end)

t.test("a thing inside is taken out by both ids, unless it cannot be taken or has a strange id", function()
  local m = window("bag")
  carry(m, item(6, "A leather bag", "c"))
  m.click(find(m, "bag", "A leather bag").name)
  items(m, id(6), item(10, "A torch"), item(11, "A torch"), item(12, "A lining", ""),
    { id = id(1) .. ";;quit", name = "A trap", icon = 0, attrib = "t" })
  m.advance(0)
  t.eq(find(m, "bag", "A lining").buttons, {})
  t.eq(find(m, "bag", "A trap").buttons, {})
  -- As the game tells it: out of the container, then into the inventory.
  press(m, "bag", "A torch", "Get")
  m.receive("Char.Items.Remove", { location = id(6), item = item(10, "A torch") })
  m.receive("Char.Items.Add", { location = "inv", item = item(10, "A torch") })
  m.advance(0)
  t.eq(texts(m, "bag"),
    { "Gold", "Bank", "Carried", "A leather bag", "A torch", "A lining", "A trap", "A torch" })
  m.click(button(m, "bag", "A torch", "Get"))
  t.eq(m.sent, { "\\get " .. id(10) .. " from " .. id(6), "\\get " .. id(11) .. " from " .. id(6) })
end)

t.test("an open container follows what goes in and out, and two of one name open one by one", function()
  local m = window("bag")
  carry(m, item(6, "A leather bag", "c"), item(7, "A leather bag", "c"))
  local first = rows(m, "bag")[4]
  t.eq(first.text, "A leather bag")
  m.click(first.name)
  items(m, id(6), item(10, "A ruby"))
  m.advance(0)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A leather bag", "A ruby", "A leather bag" })
  items(m, id(6), item(11, "A pearl"), item(10, "A ruby"))
  m.advance(0)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A leather bag", "A ruby", "A pearl", "A leather bag" })
  m.receive("Char.Items.Remove", { location = id(6), item = item(10, "A ruby") })
  m.advance(0)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A leather bag", "A pearl", "A leather bag" })
end)

t.test("a container that leaves while it is open is closed when it comes back", function()
  local m = window("bag")
  local bag = item(6, "A leather bag", "c")
  carry(m, bag)
  m.click(find(m, "bag", "A leather bag").name)
  items(m, id(6), item(10, "A ruby"))
  m.advance(0)
  m.receive("Char.Items.Remove", { location = "inv", item = bag })
  m.advance(0)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "You carry nothing." })
  m.receive("Char.Items.Add", { location = "inv", item = bag })
  m.advance(0)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A leather bag" })
  m.click(find(m, "bag", "A leather bag").name)
  items(m, id(6), item(10, "A ruby"))
  m.advance(0)
  t.eq(#requests(m), 2)
  -- Closed, opened and gone before the answer.
  m.click(find(m, "bag", "A leather bag").name)
  m.click(find(m, "bag", "A leather bag").name)
  m.receive("Char.Items.Remove", { location = "inv", item = bag })
  m.advance(0)
  m.receive("Char.Items.Add", { location = "inv", item = bag })
  m.advance(0)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A leather bag" })
  m.click(find(m, "bag", "A leather bag").name)
  items(m, id(6), item(10, "A ruby"))
  m.advance(0)
  -- Gone and back between two drawings.
  m.receive("Char.Items.Remove", { location = "inv", item = bag })
  m.receive("Char.Items.Add", { location = "inv", item = bag })
  m.advance(0)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A leather bag" })
end)

t.test("a container that left while it was closed comes back without its old order", function()
  local m = window("bag")
  local bag = item(6, "A leather bag", "c")
  carry(m, bag)
  m.click(find(m, "bag", "A leather bag").name)
  items(m, id(6), item(10, "A ruby"), item(11, "A pearl"))
  m.advance(0)
  m.click(find(m, "bag", "A leather bag").name)
  m.advance(0)
  m.receive("Char.Items.Remove", { location = "inv", item = bag })
  m.advance(0)
  m.receive("Char.Items.Add", { location = "inv", item = bag })
  m.advance(0)
  m.click(find(m, "bag", "A leather bag").name)
  items(m, id(6), item(11, "A pearl"), item(10, "A ruby"))
  m.advance(0)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A leather bag", "A pearl", "A ruby" })
end)

t.test("blind, with no messages, the last list stays", function()
  local m = window("bag")
  carry(m, item(1, "A torch"))
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { name = "Tamarindo", gold = 3, bank = 4 }))
  m.advance(60)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A torch" })
end)

-- ---- Both -----------------------------------------------------------------------------------------------------

t.test("markup in a name is shown as it is", function()
  local m = window("bag")
  carry(m, item(1, "<i>rope"), item(2, 'A "b" & &lt;c>'))
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "<i>rope", 'A "b" & &lt;c>' })
  t.has(m.widget(find(m, "bag", "<i>rope").name .. "_text").html, "&lt;i&gt;rope")
  press(m, "bag", "<i>rope", "Drop")
  t.eq(question(m), "Drop <i>rope?")
  m.click("sm_popup_no")
  m.receive("Room.Players", { person("<b>mira") })
  items(m, "room", item(3, "<u>lamp"))
  StickMUD.panels.open("room")
  m.advance(0)
  t.eq(texts(m, "room"), { "People", "<b>mira", "Things", "<u>lamp" })
end)

t.test("an id that is not the game's gets into no command", function()
  local m = window("bag")
  local bad = { id(1) .. ";;quit", id(1):sub(2), id(1):sub(2) .. "\n", ("G"):rep(40), "quit" }
  local list = {}
  for i, one in ipairs(bad) do
    list[i] = { id = one, name = "Thing " .. i, icon = 0, attrib = i % 2 == 0 and "c" or "t" }
  end
  carry(m, unpack(list))
  items(m, "room", unpack(list))
  for i in ipairs(bad) do
    local row = find(m, "bag", "Thing " .. i)
    t.eq(row.buttons, {})
    t.ok(m.widget(row.name).accessibleRole ~= "button")
  end
  StickMUD.panels.open("room")
  m.advance(0)
  for i in ipairs(bad) do
    t.eq(find(m, "room", "Thing " .. i).buttons, {})
  end
end)

t.test("the same thing several times is one row with its number, and an action takes one of them", function()
  local m = window("bag")
  local torches = {}
  for i = 1, 12 do
    torches[i] = item(i, "A torch")
  end
  torches[13] = item(20, "A rope")
  carry(m, unpack(torches))
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A torch", "A rope" })
  t.eq(find(m, "bag", "A torch").right, "×12")
  t.eq(find(m, "bag", "A rope").right, nil)
  t.eq(m.widget(find(m, "bag", "A torch").name).accessibleName, "A torch, 12 of them")
  press(m, "bag", "A torch", "Drop")
  t.eq(question(m), "Drop a torch? You have 12, and one of them is dropped.")
  -- The first one burns out while the question is open.
  m.receive("Char.Items.Remove", { location = "inv", item = item(1, "A torch") })
  m.advance(0)
  t.eq(find(m, "bag", "A torch").right, "×11")
  t.ok(question(m), "the question is still there")
  m.click("sm_popup_yes")
  t.eq(m.sent, { "\\drop " .. id(2) })
end)

t.test("a yes drops one that is still what the question named", function()
  local m = window("bag")
  carry(m, item(1, "A silver ring", "W"), item(2, "A silver ring", "W"), item(3, "A torch"))
  press(m, "bag", "A silver ring", "Drop")
  m.receive("Char.Items.Update", { location = "inv", item = item(1, "A silver ring (worn)", "w") })
  m.click("sm_popup_yes")
  t.eq(m.sent, { "\\drop " .. id(2) })
  carry(m, item(3, "A torch"))
  press(m, "bag", "A torch", "Drop")
  m.receive("Char.Items.Update", { location = "inv", item = item(3, "A torch (lit)") })
  m.click("sm_popup_yes")
  t.eq(#m.sent, 1, "another name")
  carry(m, item(4, "A ring", "W"))
  press(m, "bag", "A ring", "Drop")
  m.receive("Char.Items.Update", { location = "inv", item = item(4, "A ring", "w") })
  m.click("sm_popup_yes")
  t.eq(#m.sent, 1, "another kind")
end)

t.test("a question with an endless name keeps its buttons in the window", function()
  for _, name in ipairs({ ("long name "):rep(300), ("W"):rep(3000), ("é"):rep(3000) }) do
    local m = window("bag", { width = 1000, height = 700 })
    carry(m, item(1, name))
    m.click(rows(m, "bag")[4].name .. "_action2")
    local yes, said = m.widget("sm_popup_yes"), m.widget("sm_popup_question")
    t.ok(yes.visible and yes.y + yes.h < 700 and said.y >= 0, "yes ends at " .. yes.y + yes.h)
    t.has(said.text, "…")
    m.click("sm_popup_yes")
    t.eq(m.sent, { "\\drop " .. id(1) })
  end
end)

t.test("things of one name that differ in kind stay apart", function()
  local m = window("bag")
  carry(m, item(1, "A silver ring", "W"), item(2, "A silver ring", "w"), item(3, "A silver ring", "W"))
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Worn", "A silver ring", "Carried", "A silver ring" })
  t.eq(rows(m, "bag")[6].right, "×2")
end)

t.test("a larger text size reaches the rows and the places", function()
  local m = window("bag")
  carry(m, item(1, "A torch"))
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { num = 20 }))
  items(m, "room", item(2, "A lamp"))
  StickMUD.settings.set("textSize", { room = 20, bag = 18 })
  m.advance(0)
  t.has(m.widget(find(m, "bag", "A torch").name .. "_text").html, "font-size: 18px")
  StickMUD.panels.open("room")
  m.advance(0)
  t.has(m.widget(find(m, "room", "A lamp").name .. "_text").html, "font-size: 20px")
  t.has(m.widget("sm_panel_room_place_shop").html, "font-size: 20px")
end)

t.test("a long name is cut, with the whole of it in the tooltip, and its actions stay in the panel", function()
  local name = "A very old and heavily tarnished ceremonial breastplate of the forgotten kings of the north"
  local m = window("bag", { width = 1000, height = 700 })
  carry(m, item(1, name, "W"))
  local row = rows(m, "bag")[4]
  t.has(row.text, "…")
  t.eq(m.widget(row.name).tooltip:gsub("</?qt>", ""), name)
  t.eq(row.buttons, { "Look", "Wear", "Drop" })
  local text, first = m.widget(row.name .. "_text"), m.widget(row.name .. "_action1")
  local last, list = m.widget(row.name .. "_action3"), m.widget("sm_panel_bag_list")
  t.ok(text.w > 60, "some of the name is there: " .. text.w)
  t.ok(text.x + text.w <= first.x and last.x + last.w <= list.x + list.w)
end)

t.test("sixty things fit in a list that scrolls, and a second drawing changes nothing", function()
  local m = window("bag")
  local list = {}
  for i = 1, 60 do
    list[i] = item(i, "Thing " .. i, i % 3 == 0 and "W" or "t")
  end
  carry(m, unpack(list))
  t.eq(#rows(m, "bag"), 63)
  t.eq(find(m, "bag", "Thing 60").buttons, { "Look", "Wear", "Drop" })
  local before = m.changes()
  StickMUD.panels.refresh("bag")
  m.advance(0)
  t.eq(m.changes(), before)
end)

t.test("a new thing at the front of the game's list comes last, so that no row moves away", function()
  local m = window("room")
  local rat, wolf, owl = item(1, "A rat", "m"), item(2, "A wolf", "m"), item(3, "An owl", "m")
  items(m, "room", rat, wolf)
  m.advance(0)
  items(m, "room", owl, rat, wolf)
  m.advance(0)
  t.eq(texts(m, "room"),
    { "People", "You see nobody else here.", "Creatures", "A rat", "A wolf", "An owl", "Things", "You see nothing here." })
  items(m, "room", owl, wolf)
  m.advance(0)
  items(m, "room", rat, owl, wolf)
  m.advance(0)
  t.eq({ unpack(texts(m, "room"), 4, 6) }, { "A wolf", "An owl", "A rat" }, "one that comes back is new")
end)

t.test("a thing that is put on moves to Worn with other actions", function()
  local m = window("bag")
  carry(m, item(1, "A horned helmet", "W"), item(2, "A torch"))
  m.receive("Char.Items.Update", { location = "inv", item = item(1, "A horned helmet (worn)", "w") })
  m.advance(0)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Worn", "A horned helmet", "Carried", "A torch" })
  t.eq(find(m, "bag", "A horned helmet").buttons, { "Look", "Remove" })
end)

t.test("a click on something that has just gone sends nothing", function()
  local m = window("room")
  items(m, "room", item(2, "A torch"))
  m.advance(0)
  m.receive("Char.Items.Remove", { location = "room", item = item(2, "A torch") })
  press(m, "room", "A torch", "Get")
  t.eq(m.sent, {})

  StickMUD.panels.open("bag")
  carry(m, item(1, "A rope"), item(6, "A leather bag", "c"))
  press(m, "bag", "A rope", "Drop")
  items(m, "inv")
  m.click("sm_popup_yes")
  t.eq(m.sent, {}, "gone while the question was open")
  m.click(find(m, "bag", "A leather bag").name)
  t.eq(requests(m), {}, "a container that has gone is not asked for")
end)

t.test("a question and a menu stay open, and on top, when the list changes", function()
  local m = window("bag")
  carry(m, item(1, "A torch"))
  press(m, "bag", "A torch", "Drop")
  carry(m, item(1, "A torch"), item(2, "A rope"), item(3, "A lamp"))
  t.eq(question(m), "Drop a torch?")
  local over = m.widget("sm_popup_question").z
  for _, widget in ipairs(m.widgets()) do
    t.ok(not (widget.z and widget.name:find("^sm_panel_bag")) or widget.z < over, widget.name .. " is below the question")
  end
  m.click("sm_popup_yes")
  t.eq(m.sent, { "\\drop " .. id(1) })
  m.click("sm_sideTop_menu")
  t.ok(visible(m, "sm_popup_item1"))
  carry(m, item(1, "A torch"))
  t.ok(visible(m, "sm_popup_item1"))
end)

t.test("a hidden panel draws nothing, and shows all changes when it is back", function()
  local m = window("bag")
  carry(m, item(1, "A torch"), item(6, "A leather bag", "c"))
  m.click(find(m, "bag", "A leather bag").name)
  items(m, id(6), item(10, "A ruby"))
  m.advance(0)
  StickMUD.panels.open("map")
  m.advance(0)
  local before = m.changes()
  items(m, "inv", item(6, "A leather bag", "c"), item(2, "A rope"))
  m.receive("Char.Items.Add", { location = id(6), item = item(11, "A pearl") })
  items(m, "room", item(3, "A lamp"))
  m.advance(0)
  t.eq(m.changes(), before)
  StickMUD.panels.open("bag")
  m.advance(0)
  t.eq(texts(m, "bag"), { "Gold", "Bank", "Carried", "A leather bag", "A ruby", "A pearl", "A rope" })
  t.eq(#requests(m), 1, "it was open all the time")
end)

t.test("day and night both reach every row", function()
  local m = window("room")
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { num = 20, details = { "shop" } }))
  m.receive("Room.Players", { person("rowena") })
  items(m, "room", item(1, "A pale wraith", "m"), item(2, "A torch"))
  m.advance(0)
  for _, mode in ipairs({ "day", "night" }) do
    StickMUD.settings.set("theme", mode)
    m.advance(0)
    for _, text in ipairs({ "Rowena", "A pale wraith", "A torch" }) do
      t.has(m.widget(find(m, "room", text).name .. "_text").style, StickMUD.theme.color("ink", mode), mode)
    end
    t.has(m.widget(button(m, "room", "A torch", "Get")).style, StickMUD.theme.color("raised", mode))
    t.has(m.widget("sm_panel_room_place_shop").style, StickMUD.theme.color("ink", mode))
    t.has(m.widget("sm_panel_room_place_shop_icon").style, StickMUD.theme.color("tint"):sub(2))
  end
end)

t.test("both panels have an icon on the rail", function()
  local m = window("map")
  for id, title in pairs({ room = "Room", bag = "Bag" }) do
    t.eq(m.widget("sm_rail_" .. id).accessibleName, title)
    m.click("sm_rail_" .. id)
    m.advance(0)
    t.ok(StickMUD.panels.isVisible(id), id)
  end
end)

-- ---- What the list learned ------------------------------------------------------------------------------------

t.test("a list row can be set in, and can be dim", function()
  local m = t.mudlet{}
  local box = Geyser.Container:new({ name = "sm_box", x = 0, y = 0, width = 300, height = 400 })
  local list = StickMUD.parts.list(box, { rowHeight = 30 })
  list.set({ { key = "a", icon = "down", text = "A bag" }, { key = "b", text = "Empty.", indent = 1, dim = true } })
  local head, inner = m.widget("sm_box_list_row1_text"), m.widget("sm_box_list_row2_text")
  t.eq(inner.x, head.x, "one step is as wide as an icon")
  t.eq(inner.x + inner.w, head.x + head.w)
  t.has(inner.style, StickMUD.theme.color("dim"))
  list.set({ { key = "b", text = "Full.", indent = 0 } })
  t.has(m.widget("sm_box_list_row2_text").style, StickMUD.theme.color("ink"))
end)
