local t = require("harness")
local fixtures = require("fixtures")

-- ---- Where a popup stands ---------------------------------------------------------------------------------------

local function placed(anchor, w, h, side, margins)
  local popup = StickMUD.parts.popup(anchor, w, h, function() end, { side = side })
  popup.place(anchor, w, h, nil, nil, margins)
  local at = StickMUD.parts.popupAt()
  return { at.x, at.y }
end

t.test("a popup without margins stands where it always stood", function()
  t.mudlet{ width = 1000, height = 700 }
  for i, one in ipairs({
    { nil, 320, 200, false, 340, 166 }, { nil, 1200, 900, false, 0, 0 },
    { { 900, 20, 60, 30 }, 200, 300, false, 760, 50 }, { { 900, 600, 60, 30 }, 200, 300, false, 760, 300 },
    { { 900, 300, 60, 30 }, 200, 600, false, 700, 100 }, { { 20, 20, 60, 30 }, 200, 300, false, 0, 50 },
    { { 650, 30, 300, 620 }, 378, 400, true, 272, 30 }, { { 650, 30, 300, 620 }, 378, 654, true, 272, 0 },
    { { 650, 300, 300, 200 }, 378, 400, true, 272, 100 }, { { 300, 30, 300, 620 }, 378, 400, true, 600, 30 },
    { { 300, 30, 500, 620 }, 378, 400, true, 0, 30 }, { { 650, 30, 300, 620 }, 378, 900, true, 272, 0 },
  }) do
    local at, w, h, side, x, y = unpack(one, 1, 6)
    local anchor = at and { x = at[1], y = at[2], w = at[3], h = at[4] }
    t.eq(placed(anchor, w, h, side), { x, y }, i)
  end
end)

t.test("a popup with margins keeps clear of what it stands beside, of the top and of the floor, in this order",
  function()
    t.mudlet{ width = 1000, height = 700 }
    local list = { x = 650, y = 30, w = 300, h = 620 }
    local function at(h, margins, anchor)
      return placed(anchor or list, 378, h, true, margins)
    end
    t.eq(at(400, { 50, 125, 50, 42, 650 }), { 222, 125 })
    t.eq(at(400, { 0, 125, 0, 0, 650 }), { 272, 125 })
    t.eq(at(400, { 50, 65, 50, 42, 650 }), { 222, 65 })
    t.eq(at(500, { 50, 125, 50, 42, 650 }), { 222, 125 }, "the foot has less than it asks for")
    t.eq(at(600, { 50, 125, 50, 42, 650 }), { 222, 50 }, "and then the top")
    t.eq(at(650, { 50, 125, 50, 42, 650 }), { 222, 0 })
    t.eq(at(690, { 50, 125, 50, 42, 650 }), { 222, 0 }, "higher than all there is")
    t.eq(at(200, { 50, 65, 50, 42, 650 }, { x = 650, y = 300, w = 300, h = 350 }), { 222, 300 })
    t.eq(at(300, { 50, 65, 50, 42, 650 }, { x = 650, y = 350, w = 300, h = 300 }), { 222, 308 }, "a little higher")
    t.eq(at(200, { 50, 65, 50, 42, 650 }, { x = 400, y = 30, w = 250, h = 620 }), { 0, 65 }, "as far as there is room")
    t.eq(at(200, { 50, 65, 50, 42, 650 }, { x = 200, y = 30, w = 300, h = 620 }), { 550, 65 }, "at the other side")
    t.eq(at(200, { 50, 65, 50, 42, 650 }, { x = 200, y = 30, w = 400, h = 620 }), { 622, 65 })
  end)

-- ---- The card ---------------------------------------------------------------------------------------------------

-- Bob, who has chosen everything. few leaves out what makes his card high.
local function bob(looks, few, changes)
  return t.copy({ name = "bob", level = 88, race = "elf", guild = "mage", gender = "male", coder = 0, afk = 0,
    opt_in_pk = 0, exprate_hour = 0, tier = 9, words = "Hunting wraiths", clan_tag = "LAN",
    alignment = not few and "good" or nil, age = not few and "41d 6h" or nil, clan = not few and "lantern" or nil,
    clan_name = not few and "The Lanternwrights" or nil, deity = not few and "boccob" or nil,
    kingdom = not few and "Tristeza" or nil,
    top_rankings = few and {} or { cast = 2, ["1h axe"] = 5 },
    top_sailing = few and {} or { { route = "Tristeza to Chios", rank = 1, num = 4 } },
    flair = t.copy({ card = "fire", name = "gold", banner = "none", frame = "laurel", scene = "spirit",
      movement = "off", edge = "none", crest = "none", sweep = "none" }, looks) }, changes)
end

local function other(name, looks)
  return bob(looks, true, { name = name, race = "human" })
end

local function window(width, height, text)
  local m = t.mudlet{ width = width or 1440, height = height or 900 }
  m.start()
  m.enter("main", "gui layout balanced")
  m.connect()
  m.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { name = "Rowena", fullname = "Rowena", level = 60 }))
  if text then
    StickMUD.settings.set("textSize", { players = text })
  end
  if not StickMUD.panels.isVisible("players") then
    StickMUD.panels.open("players")
  end
  m.receive("Game.Players.List", { bob(), other("orin"), other("rowena") })
  m.advance(0)
  return m
end

local function tell(m, player)
  m.receive("Game.Players.Info", player)
  m.advance(0)
end

local function open(m, player)
  StickMUD.card.open(player.name)
  tell(m, player)
end

local function visible(m, name)
  local widget = m.widget(name)
  return widget and widget.visible and widget or nil
end

-- The labels of the edge and the crest, those below others first. Hidden ones too when all is true.
local function finery(m, all, from)
  local made = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.name:find("^" .. (from or "sm_over") .. "_finery_") and (all or widget.visible) then
      made[#made + 1] = widget
    end
  end
  table.sort(made, function(a, b) return a.z < b.z end)
  return made
end

local function picture(widget)
  return (widget.movie or widget.style:match('url%("([^"]*)"')):match("/art/themes/(.*)$")
end

-- Each piece as its picture, its place, and how much of the picture is left out at the left and at the top.
local function pieces(m, from)
  local made = {}
  for i, widget in ipairs(finery(m, false, from)) do
    local top, left = widget.style:match("padding: (%-?%d+)px 0px 0px (%-?%d+)px; "
      .. "qproperty%-alignment: 'AlignLeft | AlignTop';")
    if not top then
      local above, below = widget.style:match('url%("[^"]*"%) (%d+) 0 (%d+) 0 stretch')
      t.eq(above / 2 + widget.h + below / 2, 150, "the crest is drawn as large as it is")
      top = -above / 2
    end
    made[i] = string.format("%s at %d,%d %dx%d without %d,%d", picture(widget), widget.x, widget.y, widget.w, widget.h,
      left and -left or 0, -top)
  end
  table.sort(made)
  return made
end

-- What tools/theme_art.py says of how the pieces lie around a card, cut to the room there is.
local function should(at, edge, crest, room, crestDown)
  local made = {}
  local function put(piece, x, y, w, h)
    local left, top = math.max(-x, 0), math.max(-y, 0)
    local wide, high = math.min(x + w, room.w) - math.max(x, 0), math.min(y + h, room.h) - math.max(y, 0)
    if wide > 0 and high > 0 then
      made[#made + 1] = string.format("%s at %d,%d %dx%d without %d,%d", piece, x + left, y + top, wide, high, left,
        top)
    end
  end
  if edge then
    local step = StickMUD.parts.themes[edge].tile.step
    local wide, high = math.floor(at.w / step) * step, math.floor(at.h / step) * step
    local x, y = at.x + math.floor((at.w - wide) / 2), at.y + math.floor((at.h - high) / 2)
    for from = 0, wide - 1, 120 do
      put(edge .. "-edge-top@2x.gif", x + from, at.y - 65, math.min(120, wide - from), 65)
      put(edge .. "-edge-bottom@2x.gif", x + from, at.y + at.h, math.min(120, wide - from), 42)
    end
    for from = 0, high - 1, 120 do
      put(edge .. "-edge-left@2x.gif", at.x - 50, y + from, 50, math.min(120, high - from))
      put(edge .. "-edge-right@2x.gif", at.x + at.w, y + from, 50, math.min(120, high - from))
    end
    put(edge .. "-corner-top-left@2x.gif", at.x - 50, at.y - 65, 90, 105)
    put(edge .. "-corner-top-right@2x.gif", at.x + at.w - 40, at.y - 65, 90, 105)
    put(edge .. "-corner-bottom-left@2x.gif", at.x - 50, at.y + at.h - 40, 90, 82)
    put(edge .. "-corner-bottom-right@2x.gif", at.x + at.w - 40, at.y + at.h - 40, 90, 82)
  end
  if crest then
    put(crest .. "-crest@2x.png", at.x + math.floor(at.w / 2) - 160, at.y - 125 + (crestDown or 0), 320, 150)
  end
  table.sort(made)
  return made
end

local function room(m)
  return { w = (getMainWindowSize()), h = m.widget("sm_strip_back").y }
end

local function covers(a, b)
  return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

-- What holds for each card, however little room there is.
local function sound(m, note)
  local width, height = getMainWindowSize()
  local at = m.widget("sm_over_card")
  t.ok(at.x >= 0 and at.y >= 0 and at.x + at.w <= width and at.y + at.h <= height, note .. ": the card is outside")
  for _, widget in ipairs(finery(m)) do
    t.ok(widget.x >= 0 and widget.y >= 0 and widget.x + widget.w <= width and widget.y + widget.h <= room(m).h
      and widget.w > 0 and widget.h > 0, note .. ": " .. widget.name .. " is outside")
    t.ok(widget.clickthrough, widget.name)
    if picture(widget):find("crest") then
      for _, id in ipairs({ "portrait", "frame", "name", "staff", "away", "pk" }) do
        local below = visible(m, "sm_popup_" .. id)
        -- In its own place it lies over the outermost points of a frame, as it was drawn to.
        local own = id == "frame" and widget.y + widget.h == at.y + 25
        t.ok(not below or own or not covers(widget, below), note .. ": the crest lies over " .. id)
      end
    end
  end
  for _, id in ipairs({ "tell", "find", "invite", "more", "flair" }) do
    local widget = visible(m, "sm_popup_" .. id)
    t.ok(not widget or widget.x >= at.x and widget.y >= at.y and widget.x + widget.w <= at.x + at.w
      and widget.y + widget.h <= at.y + at.h and widget.y + widget.h <= height, note .. ": " .. id .. " is outside")
  end
end

local themes = { "wildfire", "riptide", "wildwood", "gale", "starfall", "winter", "warlord", "bones", "clockwork",
  "harlequin" }

t.test("the margins are those of the pieces, and none for a theme that is not known", function()
  t.mudlet()
  local function margins(flair)
    return { StickMUD.finery.margins(flair) }
  end
  for _, theme in ipairs(themes) do
    t.eq(margins{ edge = theme, crest = "none" }, { 50, 65, 50, 42 })
    t.eq(margins{ edge = "none", crest = theme }, { 0, 125, 0, 0 })
    t.eq(margins{ edge = theme, crest = "gale" }, { 50, 125, 50, 42 })
  end
  for _, flair in ipairs({ {}, { edge = "none", crest = "none" }, { edge = "plasma", crest = "plasma" } }) do
    t.eq(margins(flair), { 0, 0, 0, 0 })
  end
  t.eq(margins(nil), { 0, 0, 0, 0 })
end)

t.test("an edge of tiles and corners and a crest lie around the card, at these places", function()
  local m = window()
  open(m, bob({ edge = "gale", crest = "warlord" }, true))
  local at = m.widget("sm_over_card")
  t.eq({ at.x, at.y, at.w, at.h }, { 191, 125, 378, 431 })
  -- 375 of the 378 are whole steps of 15.
  t.eq(pieces(m), {
    "gale-corner-bottom-left@2x.gif at 141,516 90x82 without 0,0",
    "gale-corner-bottom-right@2x.gif at 529,516 90x82 without 0,0",
    "gale-corner-top-left@2x.gif at 141,60 90x105 without 0,0",
    "gale-corner-top-right@2x.gif at 529,60 90x105 without 0,0",
    "gale-edge-bottom@2x.gif at 192,556 120x42 without 0,0",
    "gale-edge-bottom@2x.gif at 312,556 120x42 without 0,0",
    "gale-edge-bottom@2x.gif at 432,556 120x42 without 0,0",
    "gale-edge-bottom@2x.gif at 552,556 15x42 without 0,0",
    "gale-edge-left@2x.gif at 141,130 50x120 without 0,0",
    "gale-edge-left@2x.gif at 141,250 50x120 without 0,0",
    "gale-edge-left@2x.gif at 141,370 50x120 without 0,0",
    "gale-edge-left@2x.gif at 141,490 50x60 without 0,0",
    "gale-edge-right@2x.gif at 569,130 50x120 without 0,0",
    "gale-edge-right@2x.gif at 569,250 50x120 without 0,0",
    "gale-edge-right@2x.gif at 569,370 50x120 without 0,0",
    "gale-edge-right@2x.gif at 569,490 50x60 without 0,0",
    "gale-edge-top@2x.gif at 192,60 120x65 without 0,0",
    "gale-edge-top@2x.gif at 312,60 120x65 without 0,0",
    "gale-edge-top@2x.gif at 432,60 120x65 without 0,0",
    "gale-edge-top@2x.gif at 552,60 15x65 without 0,0",
    "warlord-crest@2x.png at 220,0 320x150 without 0,0",
  })
  t.ok(at.style:find("double " .. StickMUD.theme.color("or_fill"), 1, true), "the gold line stays")
end)

t.test("each theme can be the edge and each the crest, one without the other too", function()
  local m = window()
  for i, theme in ipairs(themes) do
    local crest = themes[i % #themes + 1]
    for _, looks in ipairs({ { edge = theme, crest = crest }, { edge = theme }, { crest = crest } }) do
      open(m, bob(looks))
      local at = m.widget("sm_over_card")
      t.eq(pieces(m), should(at, looks.edge, looks.crest, room(m)), theme)
      sound(m, theme)
    end
  end
end)

t.test("a theme this package does not know, or none, draws nothing and leaves the card where it was", function()
  local m = window()
  open(m, bob())
  local before = m.widget("sm_over_card")
  t.eq(finery(m, true), {})
  open(m, bob{ edge = "plasma", crest = "disco" })
  t.eq(finery(m, true), {})
  t.eq({ m.widget("sm_over_card").x, m.widget("sm_over_card").y }, { before.x, before.y })
  -- As a preview's flair is while the panel has no such part.
  local popup = StickMUD.card.popup
  for _, flair in ipairs({ {}, { edge = "plasma", crest = "disco" }, { edge = "none" } }) do
    StickMUD.finery.dress(popup, flair, true)
  end
  StickMUD.finery.dress(popup, nil, true)
  t.eq(finery(m, true), {})
end)

-- What the card itself shows, by its place in it.
local function inside(m)
  local at, made = m.widget("sm_over_card"), {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.name:find("^sm_popup_") then
      made[#made + 1] = table.concat({ widget.name, widget.x - at.x, widget.y - at.y, widget.w, widget.h, widget.text },
        " ")
    end
  end
  return made
end

t.test("edge and crest change nothing on the card, in no window", function()
  for _, size in ipairs({ { 1440, 900 }, { 1000, 700 }, { 800, 600 } }) do
    local m = window(size[1], size[2])
    open(m, bob())
    local before = inside(m)
    tell(m, bob{ edge = "gale", crest = "gale" })
    t.eq(inside(m), before)
    tell(m, bob())
    t.eq({ inside(m), pieces(m) }, { before, {} })
  end
end)

t.test("your own card has them as others see it", function()
  local m = window()
  open(m, other("rowena", { edge = "bones", crest = "winter" }))
  t.eq(pieces(m), should(m.widget("sm_over_card"), "bones", "winter", room(m)))
end)

-- ---- One over the other, and clicks -----------------------------------------------------------------------------

local function inOrder(m, from)
  local rank, card = { sweep = 0, sparks = 0, edge = 1, corner = 2, crest = 3 }, 0
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and (widget.name:find("^sm_popup") or widget.name:find("^sm_over_card")
      or widget.name:find("^sm_over_outside")) and widget.z then
      card = math.max(card, widget.z)
    end
  end
  local last = 0
  for _, widget in ipairs(finery(m, false, from)) do
    local kind = rank[picture(widget):match("^%l+%-(%l+)")]
    t.ok(widget.z > card and kind >= last, widget.name)
    last = kind
  end
  t.eq(last, 3)
end

t.test("the corners lie over the tiles, the crest over all, and all over the card, also after it has grown", function()
  local m = window()
  open(m, bob({ edge = "starfall", crest = "starfall" }, true))
  inOrder(m)
  local before = #finery(m)
  tell(m, bob{ edge = "starfall", crest = "starfall" })
  t.ok(#finery(m) > before)
  inOrder(m)
  -- Something else is drawn anew and raised.
  m.receive("Game.Players.Info", bob({ edge = "starfall", crest = "starfall" }, false, { afk = 1, coder = 400 }))
  m.advance(1)
  inOrder(m)
end)

t.test("clicks go through edge and crest, to the card and to what closes it", function()
  local m = window()
  open(m, bob{ edge = "starfall", crest = "starfall" })
  m.click("sm_popup_tell")
  t.eq(m.keyboard(), "sm_popup_tell")
  m.click("sm_popup_more")
  t.has(table.concat(m.sent, "|"), "finger bob")
  m.click("sm_over_outside")
  t.eq({ m.widget("sm_over_card"), #finery(m, true) }, { nil, 0 })
end)

-- ---- Movement ---------------------------------------------------------------------------------------------------

-- Whether all of the edge moves, and at how many seconds. An error when its pieces are not in step.
local function step(m)
  local all, crest = {}, false
  for _, widget in ipairs(finery(m)) do
    if widget.movie then
      all[#all + 1] = widget
    else
      crest = true
    end
  end
  t.ok(all[1] or crest, "nothing is there")
  for _, widget in ipairs(all) do
    t.eq({ widget.moviePaused, widget.movieAt }, { all[1].moviePaused, all[1].movieAt }, widget.name)
  end
  return all[1] and not all[1].moviePaused, all[1] and all[1].movieAt
end

t.test("the edge moves for who chose movement, and stands at its first step for others", function()
  local m = window()
  open(m, bob{ edge = "riptide", crest = "riptide" })
  m.advance(1)
  t.eq({ step(m) }, { false, 0 })
  tell(m, bob{ edge = "riptide", crest = "riptide", movement = "on" })
  t.eq({ step(m) }, { true, 0 })
  m.advance(1)
  t.eq({ step(m) }, { true, 1 })
  tell(m, bob{ edge = "riptide", crest = "riptide" })
  t.eq({ step(m) }, { false, 0 }, "it stops at its first step")
  m.advance(1)
  t.eq({ step(m) }, { false, 0 })
end)

t.test("the setting Movement holds an open card's edge at once, and lets it go again", function()
  local m = window()
  open(m, bob{ edge = "riptide", crest = "none", movement = "on" })
  m.advance(1)
  StickMUD.settings.set("movement", false)
  m.advance(0)
  t.eq({ step(m) }, { false, 0 })
  m.advance(1)
  StickMUD.settings.set("movement", true)
  m.advance(0)
  t.eq({ step(m) }, { true, 0 })
end)

t.test("all pieces of an edge stay in step, whatever changes, and news does not start them again", function()
  local m = window()
  local looks = { edge = "wildfire", crest = "gale", movement = "on" }
  open(m, bob(looks, true))
  m.advance(0.5)
  m.receive("Game.Players.List", { bob(looks, true, { afk = 1, words = "Gone fishing" }), other("rowena") })
  m.advance(0)
  t.eq({ step(m) }, { true, 0.5 }, "after news")
  StickMUD.settings.set("theme", "day")
  m.advance(0)
  t.eq({ step(m) }, { true, 0.5 }, "after another look")
  tell(m, bob(looks))
  t.eq(step(m), true)
  m.advance(0.7)
  m.resize(1000, 700)
  m.advance(0)
  t.eq(step(m), true)
  m.advance(0.3)
  m.resize(1440, 900)
  m.advance(0)
  t.eq({ step(m) }, { true, 0 }, "tiles that were hidden came back")
  m.advance(0.3)
  tell(m, bob{ edge = "bones", movement = "on" })
  t.eq({ step(m) }, { true, 0 }, "another theme")
  m.advance(0.3)
  open(m, other("orin", { edge = "bones", movement = "on" }))
  t.eq(step(m), true)
end)

-- ---- Nothing is left behind -------------------------------------------------------------------------------------

local function resting(m, note)
  for _, widget in ipairs(finery(m, true)) do
    t.ok(widget.visible or not widget.movie or widget.moviePaused, (note or "") .. widget.name .. " plays unseen")
  end
end

t.test("pieces that are not needed are hidden and rest, and are used again", function()
  local m = window()
  local looks = { edge = "clockwork", crest = "clockwork", movement = "on" }
  open(m, bob(looks))
  local many = #finery(m, true)
  tell(m, bob(looks, true))
  t.ok(#finery(m) < many)
  t.eq(#finery(m, true), many)
  resting(m)
  tell(m, bob{ crest = "clockwork", movement = "on" })
  t.eq({ #finery(m), #finery(m, true) }, { 1, many })
  resting(m)
  tell(m, bob{ movement = "on" })
  t.eq(#finery(m), 0, "a flair that is taken back")
  resting(m)
  tell(m, bob(looks))
  t.eq({ #finery(m), #finery(m, true) }, { many, many })
  t.eq(pieces(m), should(m.widget("sm_over_card"), "clockwork", "clockwork", room(m)))
  step(m)
end)

t.test("nothing is left of edge and crest when the card closes, another opens, or the GUI goes", function()
  local m = window()
  local function widgets()
    local names = {}
    for i, widget in ipairs(m.widgets()) do
      names[i] = widget.name
    end
    return names
  end
  open(m, bob())
  StickMUD.card.close()
  m.advance(1)
  local before, timers = widgets(), m.timerCount()
  local looks = { edge = "clockwork", crest = "clockwork", movement = "on" }
  for _, ending in ipairs({ StickMUD.card.close, function() m.command("Escape") end,
    function() StickMUD.parts.menu(nil, { { text = "One", onClick = function() end } }) StickMUD.parts.closePopup() end,
    StickMUD.finery.undress }) do
    open(m, bob(looks))
    t.ok(#finery(m) > 20)
    ending()
    t.eq(#finery(m), 0)
    resting(m)
    StickMUD.card.close()
    local held = m.calls.pauseMovie
    StickMUD.finery.undress()
    t.eq(m.calls.pauseMovie, held, "it asks for labels that are gone")
    m.advance(1)
    t.eq({ widgets(), m.timerCount() }, { before, timers })
  end
  open(m, bob(looks))
  open(m, other("orin"))
  t.eq(finery(m, true), {})
  open(m, bob(looks))
  StickMUD.app.stop()
  t.eq(finery(m, true), {})
  t.eq(m.takeErrors(), {})
end)

t.test("news that says nothing new draws nothing on edge and crest, and undressing twice is no error", function()
  local m = window()
  local player = bob{ edge = "harlequin", crest = "gale", movement = "on", name = "plain" }
  open(m, player)
  StickMUD.settings.set("movement", false)
  m.advance(0)
  for _, mode in ipairs({ "night", "day" }) do
    StickMUD.settings.set("theme", mode)
    m.advance(0)
    local before = m.changes()
    StickMUD.bus.emit("status")
    tell(m, player)
    t.eq(m.changes(), before, mode)
    t.eq(pieces(m), should(m.widget("sm_over_card"), "harlequin", "gale", room(m)), mode)
  end
  StickMUD.finery.undress()
  StickMUD.finery.undress()
  t.eq(#finery(m), 0)
end)

-- ---- Little room ------------------------------------------------------------------------------------------------

-- The place of the card, then how much shows of the crest, and of the edge above, at the left, at the right and below.
local function numbers(m)
  local at, crest, top, left, right, bottom = m.widget("sm_over_card"), 0, 0, 0, 0, 0
  for _, widget in ipairs(finery(m)) do
    crest = picture(widget):find("crest") and widget.h or crest
    top = picture(widget):find("edge-top", 1, true) and widget.h or top
    left = picture(widget):find("edge-left", 1, true) and widget.w or left
    right = picture(widget):find("edge-right", 1, true) and widget.w or right
    bottom = picture(widget):find("edge-bottom", 1, true) and widget.h or bottom
  end
  return { at.x, at.y, at.w, at.h, crest, top, left, right, bottom }
end

t.test("in three sizes of the window the card, the crest and the edge have this room", function()
  for _, one in ipairs({
    -- The window, whether the card is low, and the frame. Then the numbers.
    { 1440, 900, true, "laurel", 191, 125, 378, 431, 150, 65, 50, 50, 42 },
    { 1440, 900, false, "laurel", 191, 125, 378, 662, 150, 65, 50, 50, 42 },
    { 1000, 700, true, "laurel", 227, 125, 378, 431, 150, 65, 50, 50, 42 },
    { 1000, 700, false, "laurel", 227, 0, 378, 654, 0, 0, 50, 50, 0 },
    { 1000, 700, false, "none", 227, 0, 378, 654, 75, 0, 50, 50, 0 },
    { 800, 600, true, "laurel", 27, 123, 378, 431, 150, 65, 27, 50, 0 },
    { 800, 600, true, "none", 27, 125, 378, 425, 150, 65, 27, 50, 4 },
    { 800, 600, false, "laurel", 27, 0, 378, 554, 0, 0, 27, 50, 0 },
  }) do
    local m = window(one[1], one[2])
    local note = table.concat({ one[1], tostring(one[3]), one[4] }, " ")
    open(m, bob({ edge = "gale", crest = "warlord", frame = one[4] }, one[3]))
    t.eq(numbers(m), { unpack(one, 5) }, note)
    sound(m, note)
    m.click("sm_popup_tell")
    m.click("sm_popup_more")
  end
end)

t.test("in any window, with any text size, nothing reaches past a side or hides what the card says", function()
  local crests, cards = 0, 0
  for _, size in ipairs({ { 1440, 900 }, { 1000, 700 }, { 800, 600 }, { 1200, 760 }, { 1000, 560 }, { 400, 800 },
    { 360, 700 } }) do
    for _, text in ipairs({ 10, 14, 20, 24 }) do
      local m = window(size[1], size[2], text)
      for i, looks in ipairs({ { frame = "laurel" }, { frame = "none" }, { scene = "none" },
        { scene = "none", frame = "none" } }) do
        for _, few in ipairs({ true, false }) do
          local edge, crest = themes[i], themes[i + 4]
          local note = table.concat({ size[1], size[2], text, i, tostring(few) }, " ")
          open(m, bob(t.copy(looks, { edge = edge, crest = crest }), few, { afk = 1, opt_in_pk = 1, coder = 400 }))
          sound(m, note)
          local at, now, shown = m.widget("sm_over_card"), pieces(m), nil
          for n, piece in ipairs(now) do
            shown = piece:find("crest") and table.remove(now, n) or shown
          end
          t.eq(now, should(at, edge, nil, room(m)), note)
          cards = cards + 1
          if shown then
            crests = crests + 1
            local down = tonumber(shown:match("^[^ ]+ at %d+,(%d+)")) - tonumber(shown:match(",(%d+)$")) - at.y + 125
            t.eq({ shown }, should(at, nil, crest, room(m), down), note)
            t.ok(down >= 0 and (down == 0 or at.y - 125 + down <= 0), note .. ": lower than it has to be")
          end
        end
      end
    end
  end
  t.ok(crests > cards / 4 and crests < cards, crests .. " of " .. cards)
end)

t.test("an open card that is dressed keeps up with a window that changes its size, step by step", function()
  local m = window()
  open(m, bob({ edge = "wildwood", crest = "riptide", movement = "on" }))
  for i = 0, 30 do
    m.resize(1440 - i * 22, 900 - i * 10)
    m.advance(0.05)
    local at, now = m.widget("sm_over_card"), {}
    for _, piece in ipairs(pieces(m)) do
      now[#now + 1] = not piece:find("crest") and piece or nil
    end
    t.eq(now, should(at, "wildwood", nil, room(m)), "step " .. i)
    sound(m, "step " .. i)
    step(m)
    resting(m)
  end
end)

-- ---- For the preview --------------------------------------------------------------------------------------------

t.test("a crest without room below is cut there, and hidden with less than 70 of its 150 points in sight", function()
  local m = window()
  local box = StickMUD.parts.container("sm_test", Geyser, { 0, 0, 500, 400 })
  local set = StickMUD.finery.on(box)
  for _, one in ipairs({
    { 125, 400, 0, "at 85,0 320x150 without 0,0" }, { 125, 100, 0, "at 85,0 320x100 without 0,0" },
    { 65, 80, 0, "at 85,0 320x80 without 0,60" }, { 45, 400, 0, "at 85,0 320x70 without 0,80" }, { 44, 400, 0 },
    { 44, 400, 26, "at 85,0 320x70 without 0,80" }, { 125, 70, 0, "at 85,0 320x70 without 0,0" }, { 125, 69, 0 },
  }) do
    local y, high, low, want = unpack(one, 1, 4)
    set.dress({ x = 50, y = y, w = 390, h = 300 }, { crest = "gale" }, false, { w = 500, h = high }, low)
    t.eq(pieces(m, "sm_test"), { want and "gale-crest@2x.png " .. want }, y .. " " .. high)
  end
end)

t.test("a second set on a panel has labels of its own beside those of the open card", function()
  local m = window()
  open(m, bob({ edge = "gale", crest = "gale" }, true))
  local before = pieces(m)
  local box = StickMUD.parts.container("sm_test", Geyser, { 0, 0, 500, 400 })
  local set = StickMUD.finery.on(box)
  local at, space = { x = 50, y = 90, w = 390, h = 250 }, { w = 470, h = 400 }
  set.dress(at, { edge = "bones", crest = "winter" }, true, space, 60)
  t.eq(pieces(m, "sm_test"), should(at, "bones", "winter", space, 35))
  t.eq(pieces(m), before)
  -- On a panel nothing puts what is made later in its order.
  at.h = 270
  set.dress(at, { edge = "bones", crest = "winter" }, true, space, 60)
  inOrder(m, "sm_test")
  set.dress(at, { edge = "bones", crest = "winter" }, true, space)
  t.eq(pieces(m, "sm_test"), should(at, "bones", "winter", space), "nothing says how far down it may come")
  StickMUD.finery.undress()
  t.ok(#finery(m, false, "sm_test") > 0)
  set.undress()
  t.eq(#finery(m, false, "sm_test"), 0)
  for _, widget in ipairs(finery(m, true, "sm_test")) do
    t.ok(not widget.movie or widget.moviePaused, widget.name)
  end
  set.dress(at, { edge = "bones" }, true, space)
  t.eq(pieces(m, "sm_test"), should(at, "bones", nil, space))
end)

t.test("a preview's crest can be smaller, and all of it goes over what the card got since", function()
  local m = window()
  local box = StickMUD.parts.container("sm_test", Geyser, { 0, 0, 500, 400 })
  local set = StickMUD.finery.on(box)
  local at, space = { x = 30, y = 70, w = 240, h = 250 }, { w = 300, h = 362 }
  t.eq({ StickMUD.finery.margins({ edge = "gale", crest = "bones" }, 0.6) }, { 50, 75, 50, 42 })
  t.eq({ StickMUD.finery.margins({ edge = "gale", crest = "bones" }, 0.4) }, { 50, 65, 50, 42 })
  t.eq({ StickMUD.finery.margins({ crest = "bones" }, 0.6) }, { 0, 75, 0, 0 })
  set.dress(at, { edge = "gale", crest = "bones" }, false, space, nil, 0.6)
  local crest = m.widget("sm_test_finery_crest")
  t.eq({ crest.x, crest.y, crest.w, crest.h }, { 54, 0, 192, 85 }, "five points are above the box")
  t.has(crest.style, "-crest@2x.png\") 17 0 0 0 stretch")
  at.y = 80
  set.dress(at, { edge = "gale", crest = "bones" }, false, space, nil, 0.6)
  crest = m.widget("sm_test_finery_crest")
  t.eq({ crest.x, crest.y, crest.w, crest.h }, { 54, 5, 192, 90 })
  t.has(crest.style, "-crest@2x.png\") 0 0 0 0 stretch")
  set.sweep(at, "gale")
  local late = StickMUD.parts.label(box, "late", { 0, 0, 10, 10 }, "text")
  set.raise()
  local z = m.widget(late.name).z
  local band, light = m.widget("sm_test_finery_sweep").z, m.widget("sm_test_finery_sparks").z
  t.ok(z < band and band < light)
  for _, widget in ipairs(finery(m, false, "sm_test")) do
    t.ok(widget.z >= band, widget.name)
  end
  t.eq(finery(m, false, "sm_test")[#finery(m, false, "sm_test")].name, "sm_test_finery_crest")
  set.undress()
end)

-- ---- The sweep --------------------------------------------------------------------------------------------------

local sweeper = { edge = "gale", crest = "gale", sweep = "gale", movement = "on" }

-- The picture over a card: its theme, its box, and how many of its pixels are left out before the part that shows.
local function sweep(m, from)
  local widget = m.widget((from or "sm_over") .. "_finery_sweep")
  if not (widget and widget.visible) then
    return nil
  end
  local theme, top, right, bottom, left =
    widget.style:match('/themes/(%l+)%-sweep%.png"%) (%d+) (%d+) (%d+) (%d+) stretch')
  local across = left + right > 0
  t.eq(across and { left + right, top + bottom } or { top + bottom, left + right }, { across and 552 or 444, 0 })
  return { theme = theme, across = across, at = tonumber(across and left or top), x = widget.x, y = widget.y,
    w = widget.w, h = widget.h, clickthrough = widget.clickthrough, z = widget.z }
end

local function sparks(m, from)
  local widget = m.widget((from or "sm_over") .. "_finery_sparks")
  return widget and widget.visible and widget or nil
end

local function over(m, from)
  return { sweep(m, from) ~= nil, sparks(m, from) ~= nil }
end

-- Bob's card, open for some seconds. Then how many timers there are without a sweep.
local function swept(m, looks, seconds, few)
  local idle = m.timerCount()
  tell(m, bob(t.copy(sweeper, looks), few))
  StickMUD.card.open("bob")
  -- The light over the name has a timer too.
  idle = idle + 1
  m.advance(seconds or 0)
  return idle
end

t.test("each theme goes over the card once when it opens, evenly by the time, and is gone after 2.32 s", function()
  for _, theme in ipairs(themes) do
    local m = window()
    local idle = swept(m, { sweep = theme })
    t.eq(m.timerCount(), idle + 1, "one timer")
    local all = theme == "riptide" and 444 or 552
    local last
    for i = 0, 22 do
      local now = sweep(m)
      t.eq({ now.theme, now.across }, { theme, theme ~= "riptide" }, theme)
      local part = now.across and 1 - now.at / all or now.at / all
      t.ok(math.abs(part - i * 0.1 / 2.32) <= 0.034 / 2.32 + 1 / all, theme .. " at step " .. i .. ": " .. part)
      t.ok(not last or part > last, "it stands still")
      last = part
      t.eq({ sparks(m).movie:match("/themes/(.*)$"), sparks(m).movies }, { theme .. "-sparks@2x.gif", 1 })
      m.advance(0.1)
    end
    t.ok(last > 0.93, last)
    m.advance(0.1)
    t.eq({ m.widget("sm_over_finery_sweep"), m.widget("sm_over_finery_sparks"), m.timerCount() }, { nil, nil, idle })
    m.advance(5)
    t.eq(over(m), { false, false })
  end
end)

t.test("a sweep whose steps come late skips some and is over in time", function()
  local m = window()
  local idle = swept(m, {}, 0.5)
  -- The time is one second further, and only then the next step comes.
  m.setClock(1)
  m.advance(0.04)
  t.ok(math.abs(1 - sweep(m).at / 552 - 1.54 / 2.32) < 0.02, sweep(m).at)
  m.setClock(1)
  m.advance(0.04)
  t.eq({ over(m), m.timerCount() }, { { false, false }, idle })
  -- A computer's clock that is put back.
  StickMUD.card.close()
  swept(m, {}, 0.5)
  m.setClock(-3600)
  m.advance(0.04)
  t.eq({ over(m), m.timerCount() }, { { false, false }, idle })
end)

t.test("a sweep that is over at its first step leaves nothing, and the card goes on", function()
  -- The clock is put back meanwhile, or making the labels took longer than the whole sweep.
  for _, by in ipairs({ -0.001, 3 }) do
    local m = window()
    tell(m, bob(sweeper))
    local movie = StickMUD.parts.movie
    function StickMUD.parts.movie(label, path, ...)
      if (path or ""):find("sparks", 1, true) then
        m.setClock(by)
      end
      return movie(label, path, ...)
    end
    local idle = m.timerCount()
    StickMUD.card.open("bob")
    t.eq({ m.widget("sm_over_finery_sweep"), m.widget("sm_over_finery_sparks") }, {}, by)
    m.advance(0)
    t.eq({ m.timerCount(), #finery(m) > 0 }, { idle + 1, true }, by)
    tell(m, bob(sweeper, false, { words = "Still here" }))
    t.has(m.widget("sm_popup_words").text, "<i>Still</i>")
    StickMUD.card.close()
    m.advance(1)
    t.eq({ m.takeErrors(), visible(m, "sm_over_card") }, { {} }, by)
  end
end)

t.test("a sweep fills the card, below the edge and above all else, and its sparks lie in the middle, cut to the card",
  function()
    for _, one in ipairs({
      -- The window, whether the card is low, then the sparks: x, y, width, height, left out at the left and the top.
      { 1440, 900, false, 196, 161, 368, 590, 0, 0 }, { 1440, 900, true, 196, 125, 368, 431, 0, 79 },
      { 1000, 700, false, 232, 32, 368, 590, 0, 0 }, { 360, 700, false, 0, 32, 360, 590, 4, 0 },
    }) do
      local m = window(one[1], one[2])
      local note = one[1] .. " " .. tostring(one[3])
      swept(m, {}, 0.5, one[3])
      local card, band, light = m.widget("sm_over_card"), sweep(m), sparks(m)
      t.eq({ band.x, band.y, band.w, band.h }, { card.x, card.y, card.w, card.h }, note)
      local top, left = light.style:match("padding: (%-?%d+)px 0px 0px (%-?%d+)px")
      t.eq({ light.x, light.y, light.w, light.h, -left, -top }, { unpack(one, 4) }, note)
      t.ok(band.clickthrough and light.clickthrough)
      local highest, lowest = 0, math.huge
      for _, widget in ipairs(m.widgets()) do
        if widget.visible and widget.z and (widget.name:find("^sm_popup") or widget.name == "sm_over_card") then
          highest = math.max(highest, widget.z)
        elseif widget.visible and widget.name:find("^sm_over_finery_") and widget.name ~= "sm_over_finery_sweep"
          and widget.name ~= "sm_over_finery_sparks" then
          lowest = math.min(lowest, widget.z)
        end
      end
      t.ok(highest < band.z and band.z < light.z and light.z < lowest, note .. ": one over the other")
      m.click("sm_popup_tell")
      m.click("sm_popup_more")
      t.eq(over(m), { true, true })
    end
  end)

t.test("a sweep comes once for each opening of a card, and not for anything that changes on it", function()
  local m = window()
  swept(m, {}, 2.4)
  for name, change in pairs({
    news = function() tell(m, bob(sweeper, false, { afk = 1, words = "Gone" })) end,
    list = function() m.receive("Game.Players.List", { bob(sweeper), other("orin"), other("rowena") }) end,
    size = function() m.resize(1000, 700) end,
    look = function() StickMUD.settings.set("theme", "day") end,
    same = function() StickMUD.card.open("bob") end,
    theme = function() tell(m, bob(t.copy(sweeper, { sweep = "bones" }))) end,
    stopped = function()
      StickMUD.settings.set("movement", false)
      m.advance(0)
      StickMUD.settings.set("movement", true)
    end,
    flair = function() tell(m, bob()) m.advance(0) tell(m, bob(sweeper)) end,
  }) do
    change()
    m.advance(0)
    t.eq(over(m), { false, false }, name)
    m.advance(0.1)
    t.eq(over(m), { false, false }, name)
  end
  tell(m, other("orin", t.copy(sweeper, { sweep = "warlord" })))
  StickMUD.card.open("orin")
  t.eq(sweep(m).theme, "warlord", "another player's card")
  m.advance(3)
  tell(m, bob(sweeper))
  StickMUD.card.open("bob")
  t.eq(sweep(m).theme, "gale", "the same one again")
  StickMUD.card.close()
  tell(m, other("rowena", t.copy(sweeper, { sweep = "winter" })))
  StickMUD.card.open("rowena")
  t.eq(sweep(m).theme, "winter", "the own card")
end)

t.test("without either movement, or with no sweep or one that is not known, none comes", function()
  for _, looks in ipairs({ { movement = "off" }, { sweep = "none" }, { sweep = "plasma" } }) do
    local m = window()
    local idle = swept(m, looks)
    t.eq({ over(m), finery(m)[1] ~= nil }, { { false, false }, true })
    t.eq(m.timerCount(), looks.movement and idle - 1 or idle)
  end
  local m = window()
  StickMUD.settings.set("movement", false)
  swept(m)
  t.eq(over(m), { false, false })
  -- Nobody checked these.
  for _, theme in ipairs({ "none", "plasma", 7 }) do
    StickMUD.finery.sweep(StickMUD.card.popup, theme)
  end
  StickMUD.finery.sweep(StickMUD.card.popup, nil)
  t.eq(over(m), { false, false })
end)

t.test("a sweep ends at once when a movement is turned off or the flair is taken back, and the card stays", function()
  for name, change in pairs({
    viewer = function() StickMUD.settings.set("movement", false) end,
    player = function(m) tell(m, bob(t.copy(sweeper, { movement = "off" }))) end,
    sweep = function(m) tell(m, bob(t.copy(sweeper, { sweep = "none" }))) end,
    other = function(m) tell(m, bob(t.copy(sweeper, { sweep = "bones" }))) end,
    all = function(m) tell(m, bob()) end,
  }) do
    local m = window()
    local idle = swept(m, {}, 1)
    t.eq(over(m), { true, true }, name)
    change(m)
    m.advance(0)
    t.eq({ m.widget("sm_over_finery_sweep"), m.widget("sm_over_finery_sparks") }, {}, name)
    t.ok(m.timerCount() <= idle and visible(m, "sm_over_card"), name)
  end
end)

t.test("a sweep follows the card that gets higher, another place or another look, and goes on", function()
  local m = window()
  m.receive("Game.Players.List", { bob(sweeper), other("orin"), other("rowena") })
  m.advance(0)
  StickMUD.card.open("bob")
  m.advance(0.5)
  local before = m.widget("sm_over_card")
  tell(m, bob(sweeper))
  local function follows(seconds, note)
    local card, band = m.widget("sm_over_card"), sweep(m)
    t.eq({ band.x, band.y, band.w, band.h }, { card.x, card.y, card.w, card.h }, note)
    t.ok(math.abs(1 - band.at / 552 - seconds / 2.32) < 0.02, note)
    local light = sparks(m)
    t.ok(light.y >= card.y and light.y + light.h <= card.y + card.h, note)
    t.eq({ light.movies, math.abs(light.movieAt - seconds) < 0.001 }, { 1, true }, note)
    return card
  end
  t.ok(follows(0.5, "answer").h > before.h)
  inOrder(m)
  m.advance(0.4)
  m.resize(1000, 700)
  m.advance(0)
  follows(0.9, "size")
  StickMUD.settings.set("theme", "day")
  m.advance(0.3)
  follows(1.2, "day")
  m.advance(1.2)
  t.eq(over(m), { false, false })
end)

t.test("a sweep that is cut short leaves no label, no timer and no error, however the card goes", function()
  local endings = {
    close = function() StickMUD.card.close() end,
    escape = function(m) m.command("Escape") end,
    outside = function(m) m.click("sm_over_outside") end,
    card = function(m) open(m, other("orin")) end,
    menu = function() StickMUD.parts.menu(nil, { { text = "One", onClick = function() end } }) end,
    question = function() StickMUD.parts.confirm("Sure?", "Yes", function() end) end,
    undress = function() StickMUD.finery.undress() end,
    connection = function(m) m.receive("Char.Name", { name = "Zed", fullname = "Zed" }) end,
    stop = function() StickMUD.app.stop() end,
    uninstall = function(m) m.raise("sysUninstallPackage", "StickMUD") end,
  }
  for name, ending in pairs(endings) do
    local m = window()
    StickMUD.card.open("orin")
    m.advance(1)
    StickMUD.card.close()
    m.advance(0)
    local idle = swept(m, {}, 1)
    t.eq({ over(m), m.timerCount() }, { { true, true }, idle + 1 }, name)
    ending(m)
    t.eq({ m.widget("sm_over_finery_sweep"), m.widget("sm_over_finery_sparks") }, {}, name)
    m.advance(0)
    t.ok(m.timerCount() <= idle, name .. " leaves a timer")
    local steps = m.calls.setLabelStyleSheet
    m.advance(3)
    t.ok(name == "connection" or m.calls.setLabelStyleSheet == steps, name .. ": it goes on")
    t.eq(m.takeErrors(), {}, name)
  end
end)

t.test("twenty openings, some cut short, leave no more labels and timers than one", function()
  local m = window()
  local function there()
    m.advance(3)
    StickMUD.card.close()
    m.advance(0)
    return { #m.widgets(), m.timerCount() }
  end
  swept(m, {})
  local one = there()
  for i = 1, 20 do
    if i % 3 == 0 then
      StickMUD.card.open("orin")
    end
    StickMUD.card.open("bob")
    t.eq(over(m), { true, true }, i)
    m.advance(i % 4 * 0.7)
    t.eq({ over(m), sweep(m).theme }, { { true, true }, "gale" }, i)
    t.ok(m.timerCount() <= one[2] + 3, i)
    StickMUD.card.close()
  end
  StickMUD.card.open("bob")
  t.eq(over(m), { true, true })
  t.eq(there(), one)
end)

t.test("a sweep leaves the keyboard and what is typed in the box for a tell", function()
  local m = window()
  swept(m, {}, 0.3)
  t.eq(m.keyboard(), "main")
  m.click("sm_popup_tell")
  m.type("sm_popup_tell", "wait for")
  m.advance(0.5)
  t.eq({ over(m), m.keyboard(), getCmdLine("sm_popup_tell") }, { { true, true }, "sm_popup_tell", "wait for" })
  tell(m, bob(sweeper, false, { afk = 1 }))
  m.advance(3)
  t.eq({ over(m), m.keyboard(), getCmdLine("sm_popup_tell") }, { { false, false }, "sm_popup_tell", "wait for" })
end)

t.test("a preview's set sweeps by itself, also again while it does, beside an open card", function()
  local m = window()
  local idle = swept(m, {}, 0.5)
  local box = StickMUD.parts.container("sm_test", Geyser, { 0, 0, 500, 400 })
  local set = StickMUD.finery.on(box)
  local at, space = { x = 50, y = 90, w = 390, h = 250 }, { w = 470, h = 400 }
  local looks = { edge = "bones", crest = "winter", sweep = "riptide" }
  set.dress(at, looks, true, space, 60)
  t.eq(over(m, "sm_test"), { false, false })
  set.sweep(at, "riptide")
  m.advance(0)
  t.eq({ sweep(m, "sm_test").at, m.timerCount() }, { 0, idle + 2 })
  local light = 0
  for _, widget in ipairs(finery(m, false, "sm_test")) do
    if widget.name:find("_s%l+$") then
      light = math.max(light, widget.z)
    else
      t.ok(widget.z > light and light > 0, widget.name .. " lies below the sweep")
    end
  end
  m.advance(1)
  t.ok(sweep(m, "sm_test").at > 180)
  set.sweep(at, "riptide")
  m.advance(0)
  t.eq({ sweep(m, "sm_test").at, sparks(m, "sm_test").movieAt, m.timerCount() }, { 0, 0, idle + 2 })
  StickMUD.card.close()
  m.advance(0.5)
  t.eq(over(m, "sm_test"), { true, true })
  at.h = 270
  set.dress(at, looks, true, space, 60)
  t.eq(sweep(m, "sm_test").h, 270)
  set.undress()
  t.eq(over(m, "sm_test"), { false, false })
  set.sweep(at, "riptide")
  set.dress(at, looks, false, space, 60)
  t.eq(over(m, "sm_test"), { false, false }, "it does not move now")
  -- Without an edge and before anything was drawn.
  StickMUD.finery.on(box).sweep(at, "gale")
  m.advance(3)
  t.eq({ over(m, "sm_test"), m.timerCount() }, { { false, false }, idle - 1 })
end)
