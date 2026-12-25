local t = require("harness")
local fixtures = require("fixtures")

local patreon = "https://www.patreon.com/stickmud"
local page, card, ending = "sm_panel_flair_form_page_", "sm_panel_flair_look_card_", "sm_panel_flair_end_"
local field = page .. "words"
local theme

-- What the game says of a player who has chosen nothing and gives nothing.
local function flair(changes, choices)
  return t.copy(fixtures["Char.Flair"], t.copy({ tier = 0, tier_name = "", shown = 0, words = "",
    choices = t.copy({ card = "gold", name = "plain", banner = "none", frame = "none", scene = "none",
      movement = "off" }, choices) }, changes))
end

local function row(name, changes)
  return t.copy({ name = name, level = 88, race = "elf", guild = "mage", gender = "female", coder = 0, afk = 0,
    opt_in_pk = 0, exprate_hour = 0 }, changes)
end

local function signIn(m, name)
  m.receive("Char.Name", { name = name, fullname = name })
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { name = name, fullname = name, race = "elf",
    gender = "female", level = 88, class = "Mage" }))
end

local function tell(m, ...)
  m.receive("Char.Flair", flair(...))
  m.advance(0)
end

-- Rowena is signed in and "Your flair" is open.
local function window(told, options, textSize)
  local m = t.mudlet(options or { width = 1440, height = 900 })
  theme = StickMUD.theme
  m.start()
  if textSize then
    StickMUD.settings.set("textSize", { flair = textSize })
  end
  m.connect()
  signIn(m, "Rowena")
  m.receive("Char.Flair", told or flair())
  m.receive("Game.Players.List", { row("rowena", { clan_tag = "LAN" }), row("bob") })
  m.advance(0)
  StickMUD.panels.open("flair")
  m.advance(0)
  return m
end

local function plain(text)
  return (text:gsub("<br/?>", " "):gsub("<[^>]*>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"')
    :gsub("&#39;", "'"):gsub("&amp;", "&"))
end

local function piece(m, name)
  local widget = m.widget(name)
  return widget and widget.visible and widget or nil
end

local function says(m, name)
  local widget = piece(m, name)
  return widget and plain(widget.text) or nil
end

local function sent(m)
  local made = {}
  while m.sent[1] do
    made[#made + 1] = table.remove(m.sent, 1)
  end
  return made
end

-- What went to the game. What a player sees of it is sent without the backslash, and stopped.
local function commands(m)
  local made = {}
  for _, one in ipairs(sent(m)) do
    made[#made + 1] = one:match("^\\(.*)$") or error("sent without the backslash: " .. one)
  end
  return made
end

local function pick(m, part, value)
  m.click(page .. part .. "_" .. value)
  m.advance(0)
end

local function write(m, words)
  m.type(field, words)
  m.advance(1)
end

local function chosen(m, part)
  local made = {}
  for _, widget in ipairs(m.widgets()) do
    local value = widget.visible and widget.name:match("^" .. page .. part .. "_(%l+)$")
    if value and (widget.accessibleName or ""):find(", chosen", 1, true) then
      made[#made + 1] = value
    end
  end
  return made
end

-- The two buttons and the sentence beside them.
local function finish(m)
  return { wear = says(m, ending .. "wear14"), says = says(m, ending .. "says"),
    patreon = says(m, ending .. "patreon14") or says(m, ending .. "patreon_too14") }
end

local worn = { says = "You're wearing this." }
local free = { wear = "Wear this", says = "Everyone sees this once you wear it." }

-- "rest" is what the panel says after the sentence about the tier. With it to wear, both buttons are there.
local function trying(comes, rest)
  local both = rest == "You can wear the rest now."
  return { patreon = "See it on Patreon", wear = both and "Wear this" or nil,
    says = comes .. " " .. (rest or "You're trying it on.") }
end

local wearRest = "You can wear the rest now."

-- ---- Whether it is there ----------------------------------------------------------------------------------------

t.test("on today's game there is neither the panel nor a way to it", function()
  local m = t.mudlet{ width = 1440, height = 900 }
  m.start()
  m.connect()
  signIn(m, "Rowena")
  m.receive("Game.Players.List", { row("rowena") })
  m.advance(0)
  t.eq(StickMUD.panels.there("flair"), false)
  StickMUD.panels.open("flair")
  m.advance(0)
  t.eq({ StickMUD.drawer.id, m.widget("sm_panel_flair") }, {})
  StickMUD.card.open("Rowena")
  m.advance(0)
  t.eq(piece(m, "sm_popup_flair"), nil)
  m.command("Escape")
  StickMUD.panels.open("support")
  m.advance(0)
  for _, widget in ipairs(m.widgets()) do
    local all = table.concat({ widget.text or "", widget.tooltip or "", widget.accessibleName or "" }, " "):lower()
    t.ok(not (widget.visible and (all:find("flair", 1, true) or all:find("fabled", 1, true))), widget.name)
  end
end)

t.test("your own card opens it once the game tells of your flair", function()
  local m = t.mudlet{ width = 1440, height = 900 }
  m.start()
  m.connect()
  signIn(m, "Rowena")
  m.receive("Game.Players.List", { row("rowena"), row("bob") })
  StickMUD.card.open("Rowena")
  m.advance(0)
  tell(m)
  m.click("sm_popup_flair")
  m.advance(0)
  t.eq({ StickMUD.panels.isVisible("flair"), m.widget("sm_popup") }, { true })
  t.eq(says(m, "sm_drawer_tab_flair"), "Your flair")
  t.eq(sent(m), {})
end)

t.test("it goes with the sign-in, and comes back with the next one", function()
  local m = window()
  m.disconnect()
  m.connect()
  m.advance(0)
  t.eq({ StickMUD.panels.there("flair"), StickMUD.panels.isVisible("flair") }, { false, false })
  signIn(m, "Rowena")
  tell(m)
  StickMUD.panels.open("flair")
  m.advance(0)
  t.eq(finish(m), worn)
end)

-- ---- Trying on --------------------------------------------------------------------------------------------------

t.test("it shows the row and the card as they are now, with what is worn chosen in each part", function()
  local m = window(flair({ tier = 5, tier_name = "Fabled", shown = 1, words = "Hunting wraiths" },
    { name = "gold", frame = "laurel", banner = "fire" }))
  t.eq(says(m, "sm_panel_flair_row_row1_text"), "Rowena Hunting wraiths")
  t.has(m.widget("sm_panel_flair_row_row1_banner").style, "art/banners/fire-")
  local heart = piece(m, "sm_panel_flair_row_row1_heart")
  t.eq({ heart.tooltip, heart.cursor }, { "Supports StickMUD" })
  m.hover("sm_panel_flair_row_row1_heart")
  t.eq(says(m, "sm_panel_flair_row_row1_text"), "Rowena 88 elf mage", "pointed at, as in the list")
  m.hover()
  t.ok(piece(m, "sm_panel_flair_row_row1").accessibleRole ~= "button", "there is nothing to click")
  t.eq(says(m, "sm_panel_flair_row_row1_tag"), "LAN")
  t.eq({ says(m, card .. "name"), says(m, card .. "who"), says(m, card .. "words"), says(m, card .. "tag") },
    { "Rowena", "Level 88 elf mage", "Hunting wraiths", "LAN" })
  t.has(m.widget(card .. "frame").style, "art/frames/laurel.png")
  t.ok(piece(m, card .. "mark_support"))
  for part, value in pairs({ card = "gold", name = "gold", banner = "fire", frame = "laurel", scene = "none",
    movement = "off" }) do
    t.eq(chosen(m, part), { value }, part)
  end
  t.eq(getCmdLine(field), "Hunting wraiths")
  t.eq(says(m, "sm_drawer_note"), "Fabled, thank you")
  t.eq(finish(m), worn)
end)

t.test("the parts stand in their order, each with its values and its tier", function()
  local m = window(flair({ tier = 3, tier_name = "Extraordinary" }))
  local y = 0
  for _, id in ipairs({ "words_title", "card_title", "name_title", "banner_title", "frame_title", "scene_title",
    "movement_title", "shown" }) do
    local one = piece(m, page .. id)
    t.ok(one and one.y > y, id)
    y = one.y
  end
  local tags = {}
  for _, part in ipairs({ "card", "name", "banner", "frame", "scene", "movement" }) do
    local tag = piece(m, page .. part .. "_tag")
    tags[part] = tag and { plain(tag.text), tag.accessibleName, tag.style:find(theme.color("or_fill"), 1, true) ~= nil }
  end
  t.eq(tags, {
    name = { "Exceptional", "Comes with Exceptional, which you have", true },
    banner = { "Phenomenal", "Comes with Phenomenal, which you have", true },
    frame = { "Extraordinary", "Comes with Extraordinary, which you have", true },
    scene = { "Well-renowned", "Comes with Well-renowned", false },
    movement = { "Fabled", "Comes with Fabled", false },
  })
  local values = {}
  for _, widget in ipairs(m.widgets()) do
    local part, value = widget.name:match("^" .. page .. "(%l+)_(%l+)$")
    if widget.accessibleRole == "button" and widget.visible and StickMUD.state.flair.parts[part] then
      values[part] = (values[part] or 0) + 1
      t.ok(widget.accessibleName:find(": ", 1, true), value .. ": " .. tostring(widget.accessibleName))
    end
  end
  t.eq(values, { card = 6, name = 6, banner = 6, frame = 6, scene = 6, movement = 2 })
  pick(m, "name", "fire")
  t.eq(says(m, page .. "name_tag"), "Well-renowned")
  t.eq(m.widget(page .. "name_fire").accessibleName, "Name: Fire, chosen. Comes with Well-renowned")
  t.eq(m.widget(page .. "card_fire").accessibleName, "Card color: Fire")
end)

t.test("trying something on changes only the preview, and sends nothing", function()
  local m = window(flair({ tier = 5, shown = 1 }))
  local list = piece(m, "sm_panel_players_list_row1") and says(m, "sm_panel_players_list_row1_text")
  pick(m, "card", "fire")
  t.has(m.widget(card .. "band").style, "background-color: " .. theme.color("fire_fill"))
  pick(m, "name", "water")
  t.has(m.widget(card .. "name").text, "color: " .. theme.color("water_tint"))
  t.has(m.widget("sm_panel_flair_row_row1_text").text, "color: " .. theme.color("water_tint"))
  pick(m, "banner", "spirit")
  t.has(m.widget("sm_panel_flair_row_row1_banner").style, "art/banners/spirit-")
  pick(m, "frame", "stars")
  t.has(m.widget(card .. "frame").style, "art/frames/stars.png")
  pick(m, "scene", "wind")
  t.has(m.widget(card .. "band").style, "art/scenes/wind.jpg")
  pick(m, "movement", "on")
  write(m, "New here!")
  t.eq({ says(m, card .. "words"), says(m, "sm_panel_flair_row_row1_text") }, { "New here!", "Rowena New here!" })
  t.eq({ m.sent, m.printed }, { {}, {} })
  t.eq(StickMUD.state.flair.choices, flair().choices)
  t.eq(piece(m, "sm_panel_players_list_row1") and says(m, "sm_panel_players_list_row1_text"), list)
  t.eq(finish(m), { wear = "Wear this", says = "You can wear everything you have picked." })
end)

t.test("the preview moves when movement is picked, and stands still without it", function()
  local m = window()
  local function moving()
    return { (m.widget(card .. "band").movie or "still"):match("[^/]*$"),
      (m.widget(card .. "frame").movie or "still"):match("[^/]*$") }
  end
  pick(m, "scene", "fire")
  pick(m, "frame", "flames")
  t.eq(moving(), { "still", "still" })
  pick(m, "movement", "on")
  t.eq(moving(), { "scene-fire@2x.gif", "frame-flames@2x.gif" })
  pick(m, "movement", "off")
  t.eq(moving(), { "still", "still" })
  t.eq(m.sent, {})
end)

t.test("nothing moves in the preview while its panel is put away, and it goes on when the panel is back", function()
  local m = window()
  local function paused()
    local made = {}
    for _, id in ipairs({ "band", "frame" }) do
      local widget = m.widget(card .. id)
      made[id] = widget.movie and { widget.moviePaused, widget.movies }
    end
    return made
  end
  pick(m, "scene", "fire")
  StickMUD.panels.open("sound")
  m.advance(0)
  t.eq(paused(), {})
  StickMUD.panels.defs.flair:away()
  StickMUD.panels.open("flair")
  pick(m, "frame", "flames")
  pick(m, "movement", "on")
  t.eq(paused(), { band = { false, 1 }, frame = { false, 1 } })
  StickMUD.panels.open("sound")
  m.advance(5)
  t.eq(piece(m, card .. "band"), nil)
  t.eq(paused(), { band = { true, 1 }, frame = { true, 1 } })
  StickMUD.panels.open("flair")
  m.advance(0)
  t.eq(paused(), { band = { false, 1 }, frame = { false, 1 } })
  StickMUD.panels.open("sound")
  m.receive("Char.Flair", flair({ tier = 5 }))
  StickMUD.panels.open("flair")
  pick(m, "movement", "off")
  t.eq(paused(), {})
end)

t.test("a panel that is opened and at once covered by another has nothing to hold", function()
  local m = t.mudlet({ width = 1440, height = 900 })
  m.start()
  m.connect()
  signIn(m, "Rowena")
  m.receive("Char.Flair", flair())
  m.advance(0)
  StickMUD.panels.open("flair")
  StickMUD.panels.open("sound")
  m.advance(0)
  t.eq({ m.takeErrors(), m.debug }, { {}, {} })
  StickMUD.panels.open("flair")
  m.advance(0)
  t.ok(piece(m, card .. "band"))
end)

t.test("a movie that ended while it was held plays when it is chosen again, and is held again", function()
  local m = window()
  local function band()
    local widget = m.widget(card .. "band")
    return { (widget.movie or "still"):match("[^/]*$"), widget.moviePaused }
  end
  pick(m, "scene", "fire")
  pick(m, "movement", "on")
  StickMUD.panels.open("sound")
  m.advance(0)
  t.eq(band(), { "scene-fire@2x.gif", true })
  StickMUD.settings.set("movement", false)
  StickMUD.panels.open("flair")
  m.advance(0)
  t.eq(band(), { "still" })
  StickMUD.settings.set("movement", true)
  m.advance(0)
  t.eq(band(), { "scene-fire@2x.gif", false })
  StickMUD.panels.open("sound")
  m.advance(0)
  t.eq(band(), { "scene-fire@2x.gif", true })
end)

t.test("the setting Movement stills the preview and the light over its name at once, and the panel says so", function()
  local m = window(flair({ tier = 5 }, { scene = "water", frame = "laurel", name = "gold", movement = "on" }))
  local why = "Movement is off in Settings, so nothing moves for you."
  local function state()
    m.advance(0.1)
    local first = says(m, card .. "name")
    local before = piece(m, card .. "name").text
    m.advance(0.1)
    return { m.widget(card .. "band").movie ~= nil, m.widget(card .. "frame").movie ~= nil,
      piece(m, card .. "name").text ~= before, says(m, page .. "movement_still") == why, (first:gsub("\226\128\140", "")) }
  end
  t.eq(state(), { true, true, true, false, "Rowena" })
  StickMUD.settings.set("movement", false)
  m.advance(0)
  t.eq(state(), { false, false, false, true, "Rowena" })
  pick(m, "movement", "off")
  t.eq(says(m, page .. "movement_still"), nil, "nothing would move anyway")
  pick(m, "movement", "on")
  StickMUD.settings.set("movement", true)
  m.advance(0)
  t.eq(state(), { true, true, true, false, "Rowena" })
  StickMUD.panels.open("sound")
  m.advance(0.1)
  t.eq(next(StickMUD.parts.gleaming), nil, "the light goes on behind another panel")
  t.eq(m.sent, {})
end)

t.test("no light goes on behind a preview that could not be drawn, and it comes back with the preview", function()
  local m = window(flair({ tier = 5 }, { scene = "water", movement = "on" }))
  local parts, preview = StickMUD.parts, StickMUD.card.preview
  m.advance(0.1)
  t.ok(next(parts.gleaming))
  StickMUD.card.preview = function() error("no preview") end
  StickMUD.panels.refresh("flair")
  m.advance(0.1)
  t.eq(says(m, "sm_panel_flair_problem"), "This panel hit a problem.")
  t.ok(not next(parts.gleaming) and not parts.gleamTimer, "it goes on behind the problem")
  StickMUD.card.preview = preview
  StickMUD.panels.refresh("flair")
  m.advance(0.1)
  t.ok(next(parts.gleaming))
  StickMUD.card.rest({})
  t.ok(next(parts.gleaming), "a card without a name has no light to end")
end)

t.test("anyone can try anything on, and the way to wear it is on Patreon", function()
  local m = window()
  local them = "You're trying them on."
  for _, one in ipairs({ { "name", "gold", "The name color comes with Exceptional." },
    { "banner", "fire", "The name color comes with Exceptional, and the banner with Phenomenal.", them },
    { "frame", "line", "With Extraordinary you get the name color, banner and frame.", them },
    { "scene", "water", "With Well-renowned you get the name color, banner, frame and scene.", them },
    { "movement", "on", "With Fabled you get the name color, banner, frame, scene and movement.", them } }) do
    pick(m, one[1], one[2])
    t.eq(chosen(m, one[1]), { one[2] })
    t.eq(finish(m), trying(one[3], one[4]))
  end
  for _, one in ipairs({ { "movement", "off" }, { "frame", "none" }, { "banner", "none" } }) do
    pick(m, one[1], one[2])
  end
  t.eq(finish(m), trying("The name color comes with Exceptional, and the scene with Well-renowned.", them))
  pick(m, "name", "fire")
  t.eq(finish(m), trying("The name color and the scene come with Well-renowned.", them), "one tier has both")
  t.eq(m.opened, {})
  m.click(ending .. "patreon14")
  t.eq({ m.opened, m.sent }, { { patreon }, {} })
end)

t.test("what is picked back to what is worn has nothing to send", function()
  local m = window(flair({ words = "Hi" }, { card = "fire" }))
  pick(m, "card", "water")
  t.eq(finish(m), free)
  pick(m, "card", "fire")
  t.eq(finish(m), worn)
  write(m, "Hi there")
  t.eq(finish(m), free)
  write(m, " Hi ")
  t.eq(finish(m), worn, "spaces around the words do not count")
  t.eq(getCmdLine(field), " Hi ", "and nobody takes them away while the player types")
end)

-- ---- Wearing ----------------------------------------------------------------------------------------------------

t.test("Wear this sends only what differs, as the game's commands, and lets the player see them", function()
  local m = window(flair({ tier = 6, shown = 1, words = "Hi" }, { name = "gold", frame = "line" }))
  pick(m, "name", "spirit")
  pick(m, "scene", "earth")
  pick(m, "frame", "none")
  pick(m, "movement", "on")
  write(m, "Off to sea")
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair words Off to sea", "flair name spirit", "flair frame none", "flair scene earth",
    "flair movement on" })
  t.eq(m.printed, { "flair words Off to sea", "flair name spirit", "flair frame none", "flair scene earth",
    "flair movement on" })
  tell(m, { tier = 6, shown = 1, words = "Off to sea" }, { name = "spirit", scene = "earth", movement = "on" })
  t.eq(finish(m), worn)
end)

t.test("Wear this takes the words as they are at that moment", function()
  local m = window()
  pick(m, "card", "fire")
  m.type(field, "Just typed")
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair words Just typed", "flair card fire" })
  m.type(field, "Hi;;quit")
  m.click(ending .. "wear14")
  t.eq(commands(m), {}, "also when they cannot go")
  m.advance(0)
  t.eq(finish(m).wear, nil)
end)

t.test("a button that is out of date sends nothing", function()
  for note, change in pairs({
    off = function(m) m.type(field, "off") end,
    ["33 letters"] = function(m) m.type(field, ("x"):rep(33)) end,
  }) do
    local m = window(flair({ words = "Hi" }))
    pick(m, "card", "fire")
    change(m)
    t.eq(finish(m).wear, "Wear this", note)
    m.click(ending .. "wear14")
    t.eq(m.sent, {}, note)
    m.advance(0)
    t.eq({ finish(m).wear, chosen(m, "card") }, { nil, { "fire" } }, note)
  end
end)

t.test("what is free or within the tier can be worn while something above the tier is tried on", function()
  local scene = "The scene comes with Well-renowned."
  local m = window()
  pick(m, "scene", "wind")
  t.eq(finish(m), trying(scene), "alone it leaves nothing to wear")
  pick(m, "card", "fire")
  t.eq(finish(m), trying(scene, wearRest))
  write(m, "Off to sea")
  t.eq(finish(m), trying(scene, wearRest))
  m.click(ending .. "patreon_too14")
  t.eq({ m.opened, m.sent }, { { patreon }, {} })
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair words Off to sea", "flair card fire" })
  m.advance(0)
  t.eq(finish(m), trying(scene, "The rest is sent to the game."))
  tell(m, { words = "Off to sea" }, { card = "fire" })
  t.eq(finish(m), trying(scene, "You're trying it on, and wearing the rest."))
  t.eq({ chosen(m, "scene"), chosen(m, "card"), says(m, card .. "words") }, { { "wind" }, { "fire" }, "Off to sea" })
  t.has(m.widget(card .. "band").style, "art/scenes/wind.jpg", "it stays tried on")
  write(m, "")
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair words off" })

  m = window(flair({ tier = 3, shown = 1 }, { frame = "line" }))
  pick(m, "name", "gold")
  pick(m, "scene", "earth")
  pick(m, "movement", "on")
  t.eq(finish(m), trying("The scene comes with Well-renowned, and movement with Fabled.", wearRest))
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair name gold" })
  tell(m, { tier = 3, shown = 1 }, { frame = "line", name = "gold" })
  pick(m, "scene", "none")
  t.eq(finish(m), trying("Movement comes with Fabled.", "You're trying it on, and wearing the rest."))
end)

t.test("a part picked above the tier since the button was drawn is not sent, and the others are", function()
  local m = window(flair({ words = "Hi" }))
  pick(m, "card", "fire")
  m.click(page .. "frame_stars")
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair card fire" })
  m = window(flair({ tier = 5, shown = 1 }))
  pick(m, "frame", "stars")
  pick(m, "card", "fire")
  m.receive("Char.Flair", flair({ tier = 1, shown = 1 }))
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair card fire" }, "nor what a tier had that has just ended")
end)

t.test("words that cannot go are said first, also beside something above the tier", function()
  local m = window()
  pick(m, "scene", "wind")
  pick(m, "card", "fire")
  write(m, "off")
  t.eq(finish(m), { says = "“off” alone would remove your words." })
end)

t.test("what is kept from a tier that ended is not said to be worn beside something tried on", function()
  local m = window(flair({ tier = 1, shown = 1, words = "Hi" }, { frame = "flames" }))
  pick(m, "scene", "wind")
  t.eq(finish(m), trying("The scene comes with Well-renowned."))
  pick(m, "frame", "none")
  t.eq(finish(m), trying("The scene comes with Well-renowned.", wearRest))
  m = window(flair({ tier = 1, shown = 1 }, { name = "gold" }))
  pick(m, "name", "fire")
  t.eq(finish(m), trying("The name color comes with Well-renowned."), "nor what is tried on in its place")
end)

t.test("both buttons say what they do, and the sentence beside them is told to a screen reader", function()
  local m = window()
  pick(m, "scene", "wind")
  pick(m, "card", "fire")
  local seen = {}
  for i, id in ipairs({ "wear14", "patreon_too14" }) do
    local one = piece(m, ending .. id)
    seen[i] = { one.accessibleRole, one.accessibleName, one.y }
  end
  t.eq(seen[1], { "button", "Wear this", seen[1][3] })
  t.eq(seen[2], { "button", "Opens " .. patreon, seen[1][3] })
  local line = piece(m, ending .. "says")
  t.eq({ line.liveRegion, line.accessibleName }, { "polite", plain(line.text) })
end)

t.test("an empty field takes the words away", function()
  local m = window(flair({ words = "Hi" }))
  write(m, "  ")
  t.eq({ says(m, card .. "words"), finish(m) }, { nil, free })
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair words off" })
end)

t.test("Enter in the field shows the words at once and sends nothing", function()
  local m = window()
  m.click(field)
  m.enter(field, "Hello all")
  m.advance(0)
  t.eq({ says(m, card .. "words"), m.sent, m.keyboard() }, { "Hello all", {}, field })
end)

t.test("a donor who does not show it is told that others will not see it", function()
  local m = window(flair({ tier = 5, shown = 0 }))
  t.eq(finish(m), worn)
  t.eq({ piece(m, card .. "mark_support"), piece(m, "sm_panel_flair_row_row1_heart") }, {})
  local hidden = "Others see this once you turn on “Show that I support StickMUD”."
  pick(m, "card", "wind")
  t.eq(finish(m), free, "the card is free")
  pick(m, "name", "gold")
  t.eq(finish(m), { wear = "Wear this", says = hidden })
  tell(m, { tier = 5, shown = 0 }, { card = "wind", name = "gold" })
  t.eq(finish(m), { says = hidden }, "when it is worn too")
  tell(m, { tier = 5, shown = 1 }, { card = "wind", name = "gold" })
  t.eq(finish(m), worn)
  t.ok(piece(m, card .. "mark_support") and piece(m, "sm_panel_flair_row_row1_heart"))
end)

t.test("when a command cannot go the reason shows once, and what was tried on stays", function()
  -- Mudlet would split each of our commands at the backslash in front of it.
  local m = window(flair({ tier = 1, shown = 1 }), { width = 1440, height = 900, separator = "\\" })
  pick(m, "card", "earth")
  pick(m, "name", "gold")
  local before = #m.main().echoes
  m.click(ending .. "wear14")
  m.advance(0)
  local said = m.main().echoes
  t.eq({ #said - before, said[#said].plain, m.sent }, { 1, "\nNot sent. Mudlet splits a line at “\\”.\n", {} })
  t.eq({ chosen(m, "card"), chosen(m, "name"), finish(m).wear }, { { "earth" }, { "gold" }, "Wear this" })
end)

t.test("a second click before the game answers sends nothing again", function()
  local m = window(flair({ tier = 1, shown = 1 }))
  pick(m, "card", "fire")
  pick(m, "name", "gold")
  write(m, "Hello")
  m.click(ending .. "wear14")
  t.eq(#commands(m), 3)
  m.click(ending .. "wear14")
  t.eq(commands(m), {})
  m.advance(0)
  t.eq(finish(m), { says = "Sent to the game." })
  pick(m, "card", "water")
  t.eq(finish(m), free, "something else can go at once")
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair card water" })
  tell(m, { tier = 1, shown = 1, words = "Hello" })
  t.eq(finish(m), { says = "Sent to the game." }, "the game answers each command by itself")
  tell(m, { tier = 1, shown = 1, words = "Hello" }, { card = "water", name = "gold" })
  t.eq(finish(m), worn)
  pick(m, "card", "gold")
  m.click(ending .. "wear14")
  tell(m, { tier = 1, shown = 1, words = "Hello" }, { card = "gold", name = "gold" })
  tell(m, { tier = 1, shown = 1, words = "Hello" }, { card = "wind", name = "gold" })
  pick(m, "card", "gold")
  t.eq(finish(m), free, "what was answered can be sent once more")
end)

t.test("going back to what is worn while the game still answers is kept, and can be sent", function()
  local m = window(flair({ tier = 1, shown = 1, words = "Hi" }, { card = "wind" }))
  pick(m, "card", "fire")
  write(m, "Hello")
  m.click(ending .. "wear14")
  t.eq(#commands(m), 2)
  pick(m, "card", "wind")
  write(m, "Hi")
  tell(m, { tier = 1, shown = 1, words = "Hello" }, { card = "wind" })
  t.eq({ getCmdLine(field), chosen(m, "card") }, { "Hi", { "wind" } }, "after the first answer")
  tell(m, { tier = 1, shown = 1, words = "Hello" }, { card = "fire" })
  t.eq({ getCmdLine(field), chosen(m, "card") }, { "Hi", { "wind" } }, "after both")
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair words Hi", "flair card wind" })
  tell(m, { tier = 1, shown = 1, words = "Hi" }, { card = "wind" })
  t.eq(finish(m), worn)
  tell(m, { tier = 1, shown = 1, words = "New" }, { card = "earth" })
  t.eq({ getCmdLine(field), chosen(m, "card") }, { "New", { "earth" } }, "what is not touched goes with the game")
end)

t.test("when no answer comes the button is back after a few seconds", function()
  local m = window()
  pick(m, "card", "fire")
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair card fire" })
  m.advance(3)
  t.eq(finish(m).wear, nil)
  m.advance(4)
  t.eq(finish(m), free)
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair card fire" })
end)

t.test("taking off what others do not see is not said to be seen", function()
  local unseen = { wear = "Wear this", says = "Others can't see this now, so nothing changes for them." }
  local m = window(flair({ tier = 5, shown = 0 }, { frame = "stars", movement = "on" }))
  pick(m, "frame", "none")
  t.eq(finish(m), unseen, "the switch is off")
  pick(m, "card", "fire")
  t.eq(finish(m), free, "the card color is seen")
  m = window(flair({ tier = 5, shown = 1 }, { frame = "stars" }))
  pick(m, "frame", "none")
  t.eq(finish(m), free, "it is seen, so all see it go")
  m = window(flair({ tier = 1, shown = 1 }, { frame = "stars" }))
  pick(m, "frame", "none")
  t.eq(finish(m), unseen, "the tier is not enough")
  write(m, "Hello")
  t.eq(finish(m), free, "words are seen")
end)

-- ---- Words ------------------------------------------------------------------------------------------------------

t.test("quotes, percent signs and what HTML has a use for go to the game as typed, and are drawn as typed", function()
  for _, odd in ipairs({ [[Say "hi" & 'bye']], "100% %s %1 %", "a < b & c > d", "\\o/ {x}; ok", "\195\169\195\160 龍" }) do
    local m = window()
    write(m, odd)
    t.eq({ says(m, card .. "words"), says(m, "sm_panel_flair_row_row1_text") }, { odd, "Rowena " .. odd })
    m.click(ending .. "wear14")
    t.eq(commands(m), { "flair words " .. odd })
    m.receive("Char.Flair", flair({ words = odd }))
    m.advance(0)
    t.eq({ finish(m), getCmdLine(field) }, { worn, odd })
  end
end)

t.test("a new line in the words is a space, and never a second command", function()
  local m = window()
  write(m, "Hello\nquit\r\nnow")
  t.eq(says(m, card .. "words"), "Hello quit now")
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair words Hello quit now" })
end)

t.test("words that cannot go are not sent, nor anything else, and the panel says why", function()
  for typed, why in pairs({
    ["Hi;;quit"] = "Your words can't have “;;” in them, because Mudlet splits a line there.",
    [("x"):rep(33)] = "Words can be 32 characters long at most. Yours are 33.",
    [("\195\169"):rep(40)] = "Words can be 32 characters long at most. Yours are 40.",
    ["off"] = "“off” alone would remove your words.", [" OFF "] = "“OFF” alone would remove your words.",
  }) do
    local m = window(flair({ words = "Hi" }))
    pick(m, "card", "fire")
    write(m, typed)
    t.eq(finish(m), { says = why }, typed)
    t.eq(m.widget(ending .. "says").liveRegion, "polite")
    write(m, "Hi")
    t.eq(finish(m), free, "after it is put right")
    t.eq(m.sent, {})
  end
  local m = window(nil, { width = 1440, height = 900, separator = "|" })
  write(m, "Hi;;you")
  t.eq(finish(m), free, "the player's own separator counts")
  write(m, "a|b")
  t.eq(finish(m), { says = "Your words can't have “|” in them, because Mudlet splits a line there." })
end)

t.test("32 characters are fine in any alphabet, and longer words show as far as they would", function()
  local m = window()
  for _, letter in ipairs({ "x", "\195\169", "龍", "\240\159\144\137" }) do
    write(m, letter:rep(32))
    t.eq(finish(m), free, letter)
  end
  write(m, ("x"):rep(500))
  t.eq(m.widget(card .. "words").accessibleName, "Rowena's words: " .. ("x"):rep(32))
end)

t.test("a player who may not set words is told so instead of offered the field", function()
  local m = window(flair({ blocked = 1 }))
  t.eq(piece(m, field), nil)
  t.eq(says(m, page .. "words_blocked"), "An admin has stopped you from setting words.")
  t.eq(piece(m, page .. "words_remove"), nil)
  pick(m, "card", "fire")
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair card fire" })
  tell(m, { blocked = 1, words = "Hi" })
  t.eq(says(m, card .. "words"), "Hi", "the words stay until somebody removes them")
  m.click(page .. "words_remove")
  t.eq(commands(m), { "flair words off" })
  tell(m, { blocked = 0, words = "" })
  t.eq({ piece(m, page .. "words_blocked"), piece(m, field) ~= nil, getCmdLine(field) }, { nil, true, "" })
end)

t.test("a block that comes while the player types takes the field away, and the words typed are not sent", function()
  local m = window(flair({ words = "Hi" }))
  m.click(field)
  write(m, "Something rude")
  tell(m, { words = "", blocked = 1 })
  t.eq({ piece(m, field), says(m, card .. "words"), finish(m), m.keyboard() }, { nil, nil, worn, "main" })
  StickMUD.settings.set("textSize", { flair = 18 })
  m.advance(2)
  tell(m, { words = "", blocked = 0 })
  t.eq(getCmdLine(field), "Something rude", "it is still there when the block ends")
end)

-- ---- News while it is open --------------------------------------------------------------------------------------

t.test("what is tried on stays through all that has nothing to do with it", function()
  local m = window(flair({ tier = 1, words = "Hi" }))
  pick(m, "card", "fire")
  pick(m, "scene", "wind")
  m.click(field)
  write(m, "Half a sen")
  local function still(note)
    m.advance(1)
    t.eq({ chosen(m, "card"), chosen(m, "scene"), getCmdLine(field), m.keyboard() },
      { { "fire" }, { "wind" }, "Half a sen", field }, note)
  end
  m.receive("Game.Players.List", { row("rowena", { level = 89 }), row("bob") })
  still("a new list")
  t.eq(says(m, card .. "who"), "Level 89 elf mage")
  tell(m, { tier = 1, words = "Hi", shown = 1 })
  still("the switch")
  tell(m, { tier = 1, words = "Hi", shown = 1 }, { frame = "none", name = "gold" })
  still("another part, by typing")
  t.eq(chosen(m, "name"), { "gold" })
  tell(m, { tier = 0, words = "Hi" })
  still("a tier that ended")
  tell(m, { tier = 0, words = "Typed in the game" })
  still("other words, by typing")
  StickMUD.settings.set("theme", "day")
  still("the theme")
  m.click("sm_rail_help")
  m.advance(1)
  StickMUD.panels.open("flair")
  m.advance(0)
  t.eq({ chosen(m, "card"), chosen(m, "scene"), getCmdLine(field) }, { { "fire" }, { "wind" }, "Half a sen" },
    "another panel in between")
  m.click(field)
  t.eq(m.keyboard(), field)
  StickMUD.settings.set("textSize", { flair = 20 })
  m.advance(0)
  t.eq({ chosen(m, "card"), getCmdLine(field) }, { { "fire" }, "Half a sen" }, "larger text")
  t.eq(m.keyboard(), "main", "the keyboard is not lost with the old field")
end)

t.test("what the player typed in the game shows, and is no longer something to wear", function()
  local m = window()
  pick(m, "card", "fire")
  tell(m, { words = "Hello" }, { card = "fire", name = "plain" })
  t.eq({ finish(m), getCmdLine(field), says(m, card .. "words") }, { worn, "Hello", "Hello" })
  tell(m, { words = "Hello" }, { card = "water" })
  t.eq({ chosen(m, "card"), finish(m) }, { { "water" }, worn })
end)

t.test("the game's own form of the words takes the place of what was sent", function()
  local m = window()
  write(m, "\194\160Hello")
  m.click(ending .. "wear14")
  tell(m, { words = "Hello" })
  t.eq({ getCmdLine(field), finish(m) }, { "Hello", worn })
end)

t.test("words that the game refused stay in the field", function()
  local m = window(flair({ words = "Hi" }))
  write(m, "<b>bold</b>")
  pick(m, "card", "fire")
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair words <b>bold</b>", "flair card fire" })
  -- The game says why in the main window. Of refused words the client hears nothing, only of the card.
  tell(m, { words = "Hi" }, { card = "fire" })
  t.eq({ getCmdLine(field), says(m, card .. "words"), finish(m) }, { "<b>bold</b>", "<b>bold</b>", free })
  tell(m, { words = "Something else" }, { card = "fire" })
  t.eq(getCmdLine(field), "<b>bold</b>")
end)

t.test("other words that come later leave a draft alone that the game refused", function()
  local m = window(flair({ words = "Hi" }))
  write(m, "**bold**")
  m.click(ending .. "wear14")
  m.advance(2)
  t.eq({ getCmdLine(field), finish(m) }, { "**bold**", { says = "Sent to the game." } })
  m.advance(5)
  t.eq({ getCmdLine(field), says(m, card .. "words"), finish(m) }, { "**bold**", "**bold**", free })
  tell(m, { words = "Something else" })
  t.eq(getCmdLine(field), "**bold**", "after a few seconds")
  write(m, "*new*")
  m.click(ending .. "wear14")
  write(m, "*newer*")
  write(m, "*new*")
  tell(m, { words = "Something new" })
  t.eq(getCmdLine(field), "*new*", "after the player went on typing")
end)

t.test("a tier that ends keeps the choices, and says with which one they show again", function()
  local m = window(flair({ tier = 5, shown = 1 }, { frame = "flames", scene = "fire" }))
  tell(m, { tier = 1, shown = 1 }, { frame = "flames", scene = "fire" })
  t.eq(finish(m), { patreon = "See it on Patreon",
    says = "This is kept for you. Others see it again when you have Well-renowned." })
  pick(m, "card", "water")
  t.eq(finish(m), free, "what is free can still be worn")
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair card water" })
  pick(m, "frame", "none")
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair frame none" })
  m.advance(6)
  tell(m, { tier = 4, shown = 1 }, { frame = "flames", scene = "fire" })
  t.eq(finish(m).wear, "Wear this", "the tier is back")
end)

t.test("what is kept is only said to show again when the switch is on", function()
  local m = window(flair({ tier = 1, shown = 0 }, { frame = "flames" }))
  t.eq(finish(m), { patreon = "See it on Patreon", says = "This is kept for you. Others see it when you have "
    .. "Extraordinary and turn on “Show that I support StickMUD”." })
end)

t.test("a tier that comes makes what is tried on wearable", function()
  local m = window()
  pick(m, "banner", "earth")
  t.eq(finish(m), trying("The banner comes with Phenomenal."))
  tell(m, { tier = 2, tier_name = "Phenomenal", shown = 1 })
  t.eq(finish(m), { wear = "Wear this", says = "You can wear everything you have picked." })
  t.eq(says(m, "sm_drawer_note"), "Phenomenal, thank you")
end)

t.test("another character starts with their own flair", function()
  local m = window(flair({ words = "Hi" }))
  pick(m, "card", "fire")
  write(m, "Rowena was here")
  m.disconnect()
  m.connect()
  signIn(m, "Tamsin")
  m.receive("Game.Players.List", { row("tamsin") })
  tell(m, { words = "Tam" })
  StickMUD.panels.open("flair")
  m.advance(0)
  t.eq({ chosen(m, "card"), getCmdLine(field), says(m, card .. "name"), finish(m) }, { { "gold" }, "Tam", "Tamsin", worn })
end)

t.test("without a row of their own the player's level, race and guild come from the status, when they change", function()
  local m = window()
  m.receive("Game.Players.List", { row("bob") })
  m.advance(0)
  local panel, drawn = StickMUD.panels.defs.flair, 0
  local draw = panel.draw
  function panel.draw(...)
    drawn = drawn + 1
    return draw(...)
  end
  local function status(changes)
    m.receive("Char.Status", t.copy(fixtures["Char.Status"], t.copy({ name = "Rowena", fullname = "Rowena",
      race = "elf", gender = "female", level = 88, class = "Mage" }, changes)))
    m.advance(0)
  end
  status({ poisoned = 1 })
  status({ poisoned = 0, hunger = 1 })
  t.eq(drawn, 0, "that has nothing to do with it")
  for _, one in ipairs({ { { level = 89 }, "Level 89 elf" }, { { level = 89, race = "gnome" }, "Level 89 gnome" } }) do
    status(one[1])
    t.has(says(m, card .. "who"), one[2])
    t.has(says(m, "sm_panel_flair_row_row1_text"), one[2]:match("%d.*"))
  end
  t.eq(drawn, 2)
end)

t.test("the preview has the signs that others see on the player", function()
  local m = window()
  local signs = { "sm_panel_flair_look_card_staff", "sm_panel_flair_look_card_away", "sm_panel_flair_look_card_pk" }
  for _, sign in ipairs(signs) do
    t.eq(piece(m, sign), nil, sign)
  end
  m.receive("Game.Players.List", { row("rowena", { coder = 400, afk = 1, opt_in_pk = 1 }) })
  m.advance(0)
  for _, sign in ipairs(signs) do
    t.ok(piece(m, sign), sign)
  end
  for i, word in ipairs({ "Away", "PK" }) do
    local mark = piece(m, "sm_panel_flair_row_row1_action" .. i)
    t.eq({ plain(mark.text), mark.accessibleRole ~= "button" }, { word, true }, "there is nothing to click")
  end
end)

t.test("the preview has the player's own honors, which it asks the game for once", function()
  local m = window()
  local honors = { "noble", "leader", "ranking", "deity" }
  local function asked()
    local count = 0
    for _, one in ipairs(m.gmcpSent) do
      count = count + (one:lower() == 'game.players.info "rowena"' and 1 or 0)
    end
    return count
  end
  local function there()
    local made = {}
    for _, id in ipairs(honors) do
      made[#made + 1] = piece(m, card .. "mark_" .. id) and id or nil
    end
    return made
  end
  t.eq({ there(), asked() }, { {}, 1 })
  local told = { noble_title = "Baroness", kingdom = "Eidolon", clan = "ember", clan_name = "The Ember Forge",
    clan_leader = 1, top_rankings = { swimming = 2 }, deity = "boccob", clan_tag = "LAN" }
  -- Every answer has another age, so each is news.
  for age = 1, 5 do
    m.receive("Game.Players.Info", row("rowena", t.copy(told, { age = age .. "d" })))
    m.advance(15)
    pick(m, "card", age % 2 == 0 and "fire" or "water")
  end
  t.eq({ there(), asked() }, { honors, 1 })
end)

t.test("without an answer the panel asks only when it is drawn, and not again within 10 seconds", function()
  local m = window()
  while m.gmcpSent[1] do
    table.remove(m.gmcpSent)
  end
  local function asked()
    local count = 0
    for _, one in ipairs(m.gmcpSent) do
      count = count + (one:find("Game.Players.Info", 1, true) and 1 or 0)
    end
    return count
  end
  for i = 1, 8 do
    pick(m, "card", i % 2 == 0 and "fire" or "water")
    m.advance(1)
  end
  t.eq(asked(), 0)
  m.advance(600)
  t.eq(asked(), 0, "nothing was drawn")
  pick(m, "card", "wind")
  t.eq(asked(), 1)
  m.receive("Game.Players.Info", {})
  m.advance(20)
  pick(m, "card", "fire")
  t.eq({ asked(), says(m, "sm_panel_flair_problem") }, { 1 }, "the game knows nobody of that name")
end)

t.test("news that says nothing new draws nothing", function()
  local m = window(flair({ tier = 5, shown = 1, words = "Hi" }, { scene = "fire", frame = "stars", banner = "wind" }))
  m.advance(1)
  local before = m.changes()
  m.receive("Game.Players.List", { row("rowena", { clan_tag = "LAN" }), row("bob", { level = 90 }) })
  m.receive("Game.Players.Info", row("bob"))
  StickMUD.panels.refresh("flair")
  m.advance(5)
  t.eq(m.changes(), before)
end)

-- ---- A newer or an older game -----------------------------------------------------------------------------------

t.test("parts and values that only one of the two knows raise no error and are not offered", function()
  local newer = flair({ tier = 5 }, { frame = "wreath", halo = "bright" })
  newer.parts.halo = { none = 0, bright = 3 }
  newer.parts.frame.wreath = 3
  newer.parts.frame.stars = nil
  newer.parts.name.fire = 9
  newer.parts.scene = nil
  local m = window(newer)
  t.eq(chosen(m, "frame"), { "none" })
  t.eq({ piece(m, page .. "frame_wreath"), piece(m, page .. "frame_stars"), piece(m, page .. "name_fire"),
    piece(m, page .. "scene_title"), piece(m, page .. "scene_fire"), piece(m, page .. "halo_title") }, {})
  t.ok(piece(m, page .. "frame_line") and piece(m, page .. "name_water") and piece(m, page .. "movement_on"))
  for _, parts in ipairs({ {}, "" }) do
    m = window(flair({ parts = parts }))
    m.receive("Char.Flair", { tier = 2, words = "Hi" })
    m.receive("Char.Flair", t.copy(flair(), { parts = false }))
    m.advance(0)
    t.ok(piece(m, field), "the words are still there")
    t.eq({ piece(m, page .. "card_title"), finish(m) }, { nil, worn })
  end
end)

t.test("what the game no longer has cannot stay tried on", function()
  local m = window()
  pick(m, "frame", "stars")
  local less = flair()
  less.parts.frame.stars = nil
  m.receive("Char.Flair", less)
  m.advance(0)
  t.eq({ chosen(m, "frame"), piece(m, card .. "frame"), finish(m) }, { { "none" }, nil, worn })
end)

-- ---- Show that I support StickMUD -------------------------------------------------------------------------------

t.test("the switch is there only with a tier, sends its command, and shows what the game says", function()
  local m = window()
  t.eq({ piece(m, page .. "shown"), piece(m, page .. "shown_says"), piece(m, page .. "shown_switch_on") }, {})
  tell(m, { tier = 1, tier_name = "Exceptional" })
  t.eq(says(m, page .. "shown"), "Show that I support StickMUD")
  t.eq(says(m, page .. "shown_says"), "Other players don't see your tier or what comes with it until you turn this on.")
  local on, off = page .. "shown_switch_on", page .. "shown_switch_off"
  t.eq(m.widget(off).accessibleName, "Show that I support StickMUD: Off, chosen")
  pick(m, "card", "fire")
  m.click(on)
  m.advance(0)
  t.eq({ commands(m), m.printed }, { { "flair show on" }, { "flair show on" } })
  t.eq(m.widget(off).accessibleName, "Show that I support StickMUD: Off, chosen", "the game has not said so yet")
  tell(m, { tier = 1, shown = 1 })
  t.eq(m.widget(on).accessibleName, "Show that I support StickMUD: On, chosen")
  t.eq(says(m, page .. "shown_says"), "Others see your tier and what comes with it.")
  t.eq(chosen(m, "card"), { "fire" })
  m.click(off)
  t.eq(commands(m), { "flair show off" })
end)

t.test("the gold edge and the statue are on the preview at the sixth tier, once it is shown", function()
  for tier, shown in pairs({ [5] = 1, [6] = 0 }) do
    local m = window(flair({ tier = tier, shown = shown }))
    t.eq({ piece(m, card .. "mark_statue"), piece(m, "sm_panel_flair_look_edge") }, {})
  end
  local m = window(flair({ tier = 6, shown = 1 }))
  local edge, band = piece(m, "sm_panel_flair_look_edge"), piece(m, card .. "band")
  t.has(edge.style, "double " .. theme.color("or_fill"))
  t.eq({ band.x - edge.x, band.y - edge.y, edge.w - band.w }, { 7, 7, 14 })
  t.ok(piece(m, card .. "mark_statue"))
end)

-- ---- Room for it all --------------------------------------------------------------------------------------------

t.test("a tier's name stands on the line of the title beside it", function()
  for _, size in ipairs({ 10, 14, 18 }) do
    local m = window(nil, nil, size)
    local title, tag = piece(m, page .. "name_title"), piece(m, page .. "name_tag")
    t.ok(tag.x > title.x + title.w, "it is below the title")
    -- The letters of this font stand about a seventh of their size above the middle of their line.
    local lower = tag.y + tag.h / 2 - title.y - title.h / 2
    t.ok(math.abs(lower + size / 7) <= 1, size .. ": " .. lower)
  end
end)

t.test("both buttons and the longest sentence fit in every window and text size", function()
  local stacked, beside, rows = false, false, {}
  for _, size in ipairs({ { 1920, 1080 }, { 1440, 900 }, { 1000, 700 }, { 800, 600 }, { 640, 480 } }) do
    for _, text in ipairs({ 10, 14, 18, 24 }) do
      for _, picks in ipairs({ { scene = "fire" }, { scene = "fire", movement = "on" },
        { name = "gold", banner = "wind", frame = "stars", scene = "fire", movement = "on" } }) do
        local m = window(nil, { width = size[1], height = size[2] }, text)
        pick(m, "card", "fire")
        for part, value in pairs(picks) do
          pick(m, part, value)
        end
        local note = table.concat({ size[1], size[2], text, says(m, ending .. "says") }, " ")
        local whole, form = m.widget("sm_drawer_back"), m.widget("sm_panel_flair_form_page")
        local wear, more, line = piece(m, ending .. "wear" .. text), piece(m, ending .. "patreon_too" .. text),
          piece(m, ending .. "says")
        t.ok(form.h >= 60, note .. ": only " .. form.h .. " for the choices")
        t.ok(form.y + form.h <= wear.y, note)
        for _, one in ipairs({ wear, more, line }) do
          t.ok(one.x >= whole.x and one.x + one.w <= whole.x + whole.w, note)
          t.ok(one.y + one.h <= whole.y + whole.h, note .. ": out of sight")
        end
        t.ok(more.x >= wear.x + wear.w or more.y >= wear.y + wear.h, note .. ": the buttons lie on each other")
        t.ok(line.y >= more.y + more.h or line.x >= more.x + more.w, note .. ": the words lie on a button")
        for _, one in ipairs({ wear, more }) do
          t.ok(getLabelSizeHint(one.name) <= one.w, note .. ": " .. one.name .. " is cut")
        end
        rows[size[1] .. " " .. text] = piece(m, "sm_panel_flair_row_row1") ~= nil
        stacked, beside = stacked or more.y > wear.y, beside or more.y == wear.y
      end
    end
  end
  t.eq({ stacked, beside }, { true, true })
  t.eq({ rows["640 24"], rows["640 18"], rows["800 24"] }, { false, true, true }, "the row goes only where it must")
end)

local windows = { { 1920, 1080 }, { 1440, 900 }, { 1000, 700 }, { 800, 600 }, { 640, 480 } }

t.test("the preview and the button stay in sight in every window and text size, and nothing leaves the panel", function()
  for _, size in ipairs(windows) do
    for _, text in ipairs({ 10, 14, 24 }) do
      local m = window(flair({ tier = 6, shown = 1, words = ("W"):rep(32) }, { scene = "fire", frame = "stars",
        banner = "wind", name = "gold" }), { width = size[1], height = size[2] }, text)
      pick(m, "movement", "on")
      local note = table.concat({ size[1], size[2], text }, " ")
      local panel = m.widget("sm_panel_flair_form_page")
      local look, wear, whole = piece(m, "sm_panel_flair_look"), piece(m, ending .. "wear" .. text), m.widget("sm_drawer_back")
      t.ok(look.h >= 40 and panel.h >= 60, note .. ": " .. look.h .. " and " .. panel.h)
      t.ok(look.y + look.h <= panel.y and panel.y + panel.h <= wear.y, note)
      t.ok(wear.y + wear.h <= whole.y + whole.h, note .. ": the button is out of sight")
      for _, widget in ipairs(m.widgets()) do
        if widget.visible and widget.name:find("^sm_panel_flair") then
          t.ok(widget.x >= whole.x and widget.x + widget.w <= whole.x + whole.w, note .. ": " .. widget.name)
        end
      end
      for _, box in ipairs({ "sm_panel_flair_look", "sm_panel_flair_form_page", "sm_panel_flair_row" }) do
        local _, sideways = m.scrolls(box)
        t.eq(sideways, false, note .. ": " .. box .. " moves sideways")
      end
      t.eq((m.scrolls("sm_panel_flair_row")), false, note)
      t.ok(size[2] < 900 or text > 14 or not m.scrolls("sm_panel_flair_look"), note .. ": the preview scrolls")
    end
  end
end)

t.test("a scene gives way before the preview has to scroll", function()
  for height = 500, 900, 40 do
    local m = window(flair({ tier = 4, shown = 1 }, { scene = "spirit" }), { width = 1000, height = height })
    local tall = piece(m, card .. "band").h
    t.ok(tall == 52 or not m.scrolls("sm_panel_flair_look"), height .. ": it scrolls below a scene of " .. tall)
  end
end)

t.test("each tile shows its picture whole in width, and what is chosen has a wider line", function()
  local m = window(nil, { width = 1440, height = 900 })
  for _, scene in ipairs({ "fire", "water", "earth", "wind", "spirit" }) do
    local art = piece(m, page .. "scene_" .. scene .. "_art")
    local top, bottom = art.style:match("art/scenes/" .. scene .. '%.jpg"%) (%d+) 0 (%d+) 0 stretch')
    t.ok(math.abs((422 - top - bottom) / 860 - art.h / art.w) < 0.01, scene .. " is squeezed")
    t.ok(art.clickthrough)
    art = piece(m, page .. "banner_" .. scene .. "_art")
    local left = art.style:match("art/banners/" .. scene .. '%-%l+%.png"%) 0 0 0 (%d+) stretch')
    t.ok(math.abs((480 - left) / 102 - art.w / art.h) < 0.05, scene .. "'s banner is squeezed")
  end
  t.has(m.widget(page .. "frame_none").style, "border: 2px solid " .. theme.color("ink"))
  t.has(m.widget(page .. "frame_line").style, "border: 1px solid " .. theme.color("line"))
end)

t.test("all that is written there reads at 4.5:1 by day and night", function()
  for _, mode in ipairs({ "day", "night" }) do
    local m = window(flair({ tier = 2 }))
    StickMUD.settings.set("theme", mode)
    m.advance(0)
    local looked = 0
    for _, widget in ipairs(m.widgets()) do
      local id = widget.visible and widget.kind == "label" and widget.name:match("^" .. page .. "(.*)$")
      if id and plain(widget.text) ~= "" then
        local ground = widget.style:match("background%-color: (#?%w+)")
        local under = m.widget((widget.name:gsub("_art$", "")))
        if ground == "transparent" and under.name ~= widget.name then
          ground = under.style:match("background%-color: (#?%w+)")
        end
        ground = ground == "transparent" and theme.color("field") or ground
        local ink = widget.text:match('color: (#%x+)') or widget.style:match("[^-]color: (#%x+)")
        t.ok(theme.contrast(ground, ink) >= 4.5, table.concat({ id, mode, ink, ground }, " "))
        looked = looked + 1
      end
    end
    t.ok(looked > 30, "only " .. looked)
  end
end)

t.test("it goes with the GUI, and works after the next start", function()
  local m = window()
  pick(m, "card", "fire")
  write(m, "Hello")
  StickMUD.app.stop()
  for _, widget in ipairs(m.widgets()) do
    t.ok(not widget.name:find("^sm_panel"), widget.name)
  end
  m.start()
  m.connect()
  signIn(m, "Rowena")
  tell(m)
  StickMUD.panels.open("flair")
  m.advance(0)
  t.eq({ getCmdLine(field), chosen(m, "card") }, { "Hello", { "fire" } })
end)

-- ---- Support ----------------------------------------------------------------------------------------------------

local function supportWords(m)
  local made = {}
  for _, widget in ipairs(m.widgets()) do
    if widget.visible and widget.kind == "label" and widget.name:find("^sm_panel_support_")
      and plain(widget.text) ~= "" then
      made[#made + 1] = widget
    end
  end
  table.sort(made, function(a, b) return a.y < b.y or a.y == b.y and a.x < b.x end)
  for i, widget in ipairs(made) do
    made[i] = plain(widget.text)
  end
  return made
end

t.test("Support lists the six tiers and what each adds, and thanks a donor by the tier's name", function()
  local m = window()
  StickMUD.panels.open("support")
  m.advance(0)
  local why = "StickMUD is free, and has been since 1991. Patrons pay for the server and the work that keeps the world "
    .. "growing."
  local all = {
    why, "Support on Patreon", patreon, "What each tier adds",
    "Exceptional", "A gold name, and a heart beside it.",
    "Phenomenal", "A banner on your row in the player list.",
    "Extraordinary", "A frame around your portrait.",
    "Well-renowned", "Four more colors for your name, and a scene on your card.",
    "Fabled", "Movement on your card, and a light that goes over your name.",
    "God-like", "A gold edge around your card, and a mark for your statue in the game.",
    "Each tier includes the ones before it. Flair changes how you look to others and nothing else.",
    "Try it on",
  }
  t.eq(supportWords(m), all)
  tell(m, { tier = 5, tier_name = "Fabled" })
  table.insert(all, 1, "Thank you for supporting StickMUD. Your tier is Fabled.")
  t.eq(supportWords(m), all)
  m.click("sm_panel_support_form_page_flair")
  m.advance(0)
  t.ok(StickMUD.panels.isVisible("flair"))
  t.eq({ m.sent, m.opened }, { {}, {} })
end)

t.test("Support goes back to what it was when the game no longer tells of flair", function()
  local m = window(flair({ tier = 5 }))
  StickMUD.panels.open("support")
  m.advance(0)
  m.disconnect()
  m.connect()
  m.advance(0)
  t.eq(#supportWords(m), 3)
end)
