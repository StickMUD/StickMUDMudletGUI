-- Every panel as a player gets to see it: nothing is too small, outside its panel, or on top of something else.
local t = require("harness")
local fixtures = require("fixtures")

local ids = { "map", "room", "bag", "chat", "character", "effects", "skills", "players", "party", "events", "help",
  "settings", "sound", "support", "flair" }

-- ---- What is on screen --------------------------------------------------------------------------------------

-- What hides all that lies under it.
local solid = { commandline = true, miniconsole = true, mapper = true, scrollbox = true }
-- Kinds of parts.style that are a picture, and the least width and height of one.
local pictures = { icon = { 8, 8 }, notch = { 6, 20 }, portrait = { 24, 24 } }
-- Kinds that are a ground for others.
local grounds = { raised = true, sunk = true, chip = true, badge = true, block = true, row = true }
local marks = { badge = true, damaged = true, news = true, notch = true, sign = true }
-- The narrowest button is a way out of one letter.
local leastControl = { 14, 14 }

local function number(text, pattern)
  return tonumber((text or ""):match(pattern)) or 0
end

-- Where the letters of a label are, and nil for a label without any.
local function lettersOf(one)
  local html = one.text or ""
  if html:gsub("<[^>]*>", "") == "" then
    return
  end
  local wide, high = getLabelSizeHint(one.name)
  local top, right, bottom, left = one.padding:match("^(%d+)px (%d+)px (%d+)px (%d+)px$")
  if not top then
    top, right = one.padding:match("^(%d+)px (%d+)px$")
    top = top or 0
    right = right or 0
    bottom, left = top, right
  end
  local x, y = one.x + left, one.y + top
  local roomWide, roomHigh = one.w - left - right, one.h - top - bottom
  local align = html:match('^<div align="(%a+)"')
  x = x + (align == "center" and (roomWide - wide) / 2 or align == "right" and roomWide - wide or 0)
  return { x = x, y = y + (roomHigh - high) / 2, w = wide, h = high, name = one.name, group = one.group,
    window = one.window },
    wide <= roomWide and high <= roomHigh + 1
end

-- All that shows of ours, with the box of the container that each is in.
local function onScreen(m)
  local all = {}
  local function walk(inside, group, around)
    for name, widget in pairs(inside.windowList) do
      local one = m.widget(name)
      if one and name:find("^sm_") and not name:find("^sm_ruler_") then
        local own = group or name:match("^sm_popup") or name:match("^sm_over") or name:match("^sm_moment")
          or name:match("^sm_drawer") or "window"
        if one.visible and one.kind ~= "container" then
          one.group, one.around, one.css = own, around, widget.kind
          one.padding = widget.padding or widget.kind and ({ button = 1, button_main = 1, chip = 1, choice = 1,
            choice_on = 1 })[widget.kind] and "3px 0px 0px 0px" or "0px 0px 0px 0px"
          one.solid = solid[one.kind]
          one.control = one.solid or widget.pressed ~= nil
          all[#all + 1] = one
        end
        walk(widget, own, one)
      end
    end
  end
  walk(Geyser)
  return all
end

-- ---- The checks --------------------------------------------------------------------------------------------

-- Neighbors in a switch share a pixel, the heading font stands 2 pixels lower than the others, and heights are rounded.
local slack = 2

local function holds(a, b, scrolls)
  return b.x >= a.x - slack and b.y >= a.y - slack and b.x + b.w <= a.x + a.w + slack
    and (scrolls or b.y + b.h <= a.y + a.h + slack)
end

local function meet(a, b)
  return a.x + slack < b.x + b.w and b.x + slack < a.x + a.w and a.y + slack < b.y + b.h and b.y + slack < a.y + a.h
end

local function said(one)
  return string.format("%s (%d, %d, %d by %d)", one.name, one.x, one.y, one.w, one.h)
end

-- A clan's tag and a heart stand behind the name in their row, and the line below that can be longer.
local function besideName(sign, text)
  local row = sign.name:match("^(.*)_heart$") or sign.name:match("^(.*)_tag$")
  return row and text.name == row .. "_text"
end

-- The preview of a card has its parts over each other, as the card has: test_players.lua looks at those.
local function overlaid(a, b)
  local look = "^sm_panel_flair_look_card_"
  return a.name:find(look) and b.name:find(look) or besideName(a, b) or besideName(b, a)
end

-- Whether one may lie on the other: within it, not as large if they are of a kind, and not where it would be hidden.
local function mayLieOn(below, one)
  return holds(below, one) and not below.solid and not (below.css == one.css and holds(one, below))
end

local function faults(m)
  local wrong, inks, areas, byName = {}, {}, {}, {}
  local function report(one, words, other)
    wrong[#wrong + 1] = said(one) .. " " .. words .. (other and " " .. said(other) or "")
  end
  local all = onScreen(m)
  for _, one in ipairs(all) do
    byName[one.name] = one
  end
  for _, one in ipairs(all) do
    local picture = pictures[one.css]
    local letters, fits = nil, true
    if one.kind == "label" then
      letters, fits = lettersOf(one)
    end
    local least = one.control and leastControl or picture or { 1, 1 }
    if one.w < least[1] or one.h < least[2] then
      report(one, "is too small")
    elseif not fits and letters then
      report(one, "has no room for its text", letters)
    end
    local box = one.around
    -- What is lower than a scroll box can be scrolled to.
    if box and not holds(box, one, box.kind == "scrollbox") then
      report(one, "is outside", box)
    end
    -- "sm_rail_chat_news" is a mark on "sm_rail_chat".
    local whole, part = one.name:match("^(.*)_([^_]*)$")
    whole = marks[part] and byName[whole]
    if whole and not holds(whole, one) then
      report(one, "is not on", whole)
    end
    if picture or letters then
      inks[#inks + 1] = picture and one or letters
    end
    if one.control or grounds[one.css] then
      areas[#areas + 1] = one
    end
  end
  local function pairsOf(list, others, fn)
    for i, a in ipairs(list) do
      for j = list == others and i + 1 or 1, #others do
        local b = others[j]
        if a.window == b.window and a.group == b.group and a.name ~= b.name and meet(a, b) and not overlaid(a, b) then
          fn(a, b)
        end
      end
    end
  end
  pairsOf(inks, inks, function(a, b) report(a, "lies on", b) end)
  -- Two overlap on purpose: a mark for something new the corner of its icon, and the card's portrait the band above it.
  pairsOf(inks, areas, function(a, b)
    if (b.solid or not holds(b, a)) and not (b.name:find("_news$") or a.name == "sm_popup_portrait") then
      report(a, "is half on", b)
    end
  end)
  pairsOf(areas, areas, function(a, b)
    if not mayLieOn(a, b) and not mayLieOn(b, a) then
      report(a, "crosses", b)
    end
  end)
  return wrong[1] and wrong or nil
end

-- ---- The game ----------------------------------------------------------------------------------------------

local vitals = { hp = 312, maxhp = 400, sp = 205, maxsp = 260, fp = 18, maxfp = 190, nl = 1202,
  enemy = "A large troll", enemyhealth = "slightly hurt" }

-- Some of them with a clan's tag and a heart in their row, and some of these with words.
local people = {}
for i, one in ipairs(fixtures.players60) do
  people[i] = i % 2 == 0 and t.copy(one, { clan_tag = "LAN", tier = 1, words = i % 4 == 0 and "Off to sea" or nil })
    or one
end

local function signIn(m)
  m.connect()
  m.receive("Char.Name", fixtures["Char.Name"])
  for name, body in pairs(fixtures) do
    if name:find("%.") and not name:find("^Client") and name ~= "Core.Goodbye" and name ~= "Char.Name" then
      m.receive(name, body)
    end
  end
  m.receive("Group", fixtures["Group"])
  m.receive("Game.Players.List", people)
  m.receive("Char.Items.List", fixtures.carried50)
  m.receive("Char.Items.List", fixtures.room50)
  for _, effect in ipairs(fixtures.effects20) do
    m.receive("Char.Abilities.Add", effect)
  end
  m.receive("Char.Vitals", vitals)
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { exits = { north = 1, southeast = 2, up = 3, portal = 4 },
    details = { "shop", "bank", "trainer", "quest", "pub", "post", "guild" } }))
  for _, channel in ipairs({ "chat", "guild", "clan", "Tell", "party" }) do
    m.receive("Comm.Channel.Text", { channel = channel, talker = "orin", text = "[" .. channel .. " Orin] hello all" })
  end
  m.advance(5)
end

local function named(m, words)
  for _, one in ipairs(m.widgets()) do
    if one.visible and (one.accessibleName or ""):find("^" .. words) then
      return one.name
    end
  end
  error("nothing on screen is called " .. words, 2)
end

-- What shows in the rail and the strip, which stay for as long as the GUI runs.
local function frame(m)
  local names = {}
  for _, one in ipairs(onScreen(m)) do
    if one.name:find("^sm_rail") or one.name:find("^sm_strip") then
      names[one.name] = true
    end
  end
  return names
end

-- Goes through the whole GUI and calls look(what) wherever there is something else to see.
local function tour(m, mode, look)
  local panels, settings = StickMUD.panels, StickMUD.settings
  local function show(id)
    if panels.place(id) then
      panels.show(id)
    elseif StickMUD.drawer.id ~= id then
      panels.open(id)
    end
    m.advance(0.4)
    t.ok(panels.isVisible(id), id)
  end
  local function each(note)
    for _, id in ipairs(ids) do
      if panels.there(id) then
        show(id)
        look(id .. note)
      end
    end
  end

  m.start()
  m.connect()
  settings.set("mode", mode)
  m.useMapWindow()
  each(", before the sign-in")
  m.useMapWindow(false)
  signIn(m)
  each("")

  for _, page in ipairs({ "channels", "sound", "about" }) do
    show("settings")
    m.click(named(m, page:gsub("^.", string.upper) .. "$"))
    look("settings, " .. page)
  end
  for _, id in ipairs({ "players", "help" }) do
    show(id)
    m.enter("sm_panel_" .. id .. "_filter", "al")
    look(id .. " with a filter")
  end
  show("skills")
  m.click(named(m, "Commands"))
  m.advance(0)
  m.click(named(m, "Read about bard"))
  look("skills, waiting for a page")
  m.receive("Char.Guild.Help.Info", { topic = "bard", info = fixtures["Char.Guild.Help.Info"].info })
  look("skills, a page")
  m.play({ type = "video", key = "GUI.GameVideoLabel", name = "intro.mp4" })
  look("watch")
  m.finish({ type = "video", key = "GUI.GameVideoLabel", name = "intro.mp4" })
  m.advance(1)

  show("chat")
  m.click(named(m, "More choices"))
  look("a menu")
  StickMUD.card.open("Aldan")
  look("a card")
  StickMUD.parts.confirm("Drop the sword?", "Drop it", function() end)
  look("a question")
  m.command("Escape")
  m.receive("Game.Info", { event = "clover4" })
  look("a moment")
  m.advance(5)

  -- Two panels with something new, neither of them on screen.
  settings.set("mode", "quiet")
  StickMUD.drawer.close()
  m.advance(0.4)
  m.receive("Comm.Channel.Text", { channel = "chat", talker = "orin", text = "{CHAT} Orin: are you there?" })
  m.receive("Game.Events.Start", { type = 2, end_time = 1797833827, name = "Turkey Apocalypse", id = "TURKEYAPOC" })
  look("the rail")
  t.ok(m.widget("sm_rail_chat_news").visible and m.widget("sm_rail_events_news").visible)

  signIn(m)
  local before = frame(m)
  settings.set("hidden", { map = true, bag = true, chat = true, events = true })
  m.receive("Char.Vitals", t.copy(vitals, { enemy = "None" }))
  m.disconnect()
  m.advance(1)
  look("the rail with less, and no game")
  settings.set("hidden", {})
  signIn(m)
  t.eq(frame(m), before, "all of it comes back")
end

for _, window in ipairs({ { 1440, 900, "full" }, { 1000, 700, "quiet" } }) do
  local wide, high, mode = unpack(window)
  t.test(string.format("everything has its place in a window of %d by %d", wide, high), function()
    local m = t.mudlet{ width = wide, height = high }
    local wrong = {}
    tour(m, mode, function(what)
      m.advance(0.4)
      wrong[what] = faults(m)
    end)
    t.eq(wrong, {})
  end)
end

-- A screen reader gets only the row's own name where the label with the words is silent.
t.test("a row whose words are silent has all of its second line in its own name", function()
  local m = t.mudlet{ width = 1440, height = 900 }
  local lists, make, found, wrong = {}, StickMUD.parts.list, {}, {}
  StickMUD.parts.list = function(...)
    local list = make(...)
    local set = list.set
    list.set = function(items)
      lists[list.name] = items
      return set(items)
    end
    return list
  end
  tour(m, "full", function(what)
    for name, items in pairs(lists) do
      local rows = {}
      for _, one in ipairs(m.widgets()) do
        if one.visible and one.name:find(name .. "_row", 1, true) == 1 and one.name:find("_row%d+$") then
          rows[#rows + 1] = one
        end
      end
      table.sort(rows, function(a, b) return a.y < b.y end)
      t.ok(#rows == 0 or #rows == #items, what .. ": " .. name)
      for i, row in ipairs(rows) do
        local item, own = items[i], (row.accessibleName or ""):lower()
        if (m.widget(row.name .. "_text").accessibleName or ""):find("^%s+$") then
          found[name] = true
          for _, line in ipairs({ item.text, item.note or "", item.pointed or "" }) do
            if not own:find(line:lower(), 1, true) then
              wrong[name .. ": " .. item.text] = line
            end
          end
        end
      end
    end
  end)
  t.eq(wrong, {})
  for _, id in ipairs({ "effects", "skills", "players" }) do
    t.ok(found["sm_panel_" .. id .. "_list"], id .. " has no such row, so this test does not look at it")
  end
end)

t.test("letters of the game that HTML has a use for are shown as they are", function()
  local m = t.mudlet{ width = 1440, height = 900 }
  local odd, escaped = "Q<b>&", "Q&lt;b&gt;&amp;"
  local raw, write = {}, echo
  -- The rulers that measure a text get it this way too, and a wrong one gives it too little room.
  echo = function(name, html)
    if type(html) == "string" and html:find(odd, 1, true) then
      raw[name] = html
    end
    return write(name, html)
  end
  m.start()
  m.connect()
  StickMUD.settings.set("mode", "full")
  m.receive("Char.Name", fixtures["Char.Name"])
  m.receive("Char.Vitals", t.copy(vitals, { enemy = odd, enemyhealth = odd }))
  m.receive("Char.Abilities.Add", { name = odd, monitor = { id = "1", expires = 300, warn = 0 } })
  m.receive("Char.Resistances.List", { { name = odd, desc = odd } })
  m.mapRooms(1)
  m.receive("Room.Info", { num = 1, name = odd, area = "By " .. odd, exits = { [odd] = 2 } })
  StickMUD.panels.show("map")
  StickMUD.panels.show("effects")
  local list = StickMUD.parts.list(StickMUD.parts.container("sm_test", Geyser, { 0, 0, 300, 100 }), { rowHeight = 34 })
  list.set({ { key = "a", text = "Time", right = "12345" } })
  list.values({ a = odd })
  m.advance(1)
  t.eq(raw, {})
  for _, name in ipairs({ "sm_strip_effect1", "sm_strip_enemy_label", "sm_strip_enemy_value", "sm_panel_map_area",
    "sm_panel_map_room", "sm_panel_map_exit_" .. odd, "sm_panel_effects_list_row2_text",
    "sm_panel_effects_list_row4_text", "sm_panel_effects_list_row4_right", "sm_test_list_row1_right" }) do
    t.ok(m.widget(name).visible, name)
    t.has(m.widget(name).text, escaped)
  end
end)
