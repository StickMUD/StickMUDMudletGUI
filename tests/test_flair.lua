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
      movement = "off", edge = "none", crest = "none", sweep = "none" }, choices) }, changes))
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
-- The same beside something worn that others do not see.
local freeOnly = { wear = "Wear this", says = "Everyone sees your changes once you wear them." }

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
    "movement_title", "edge_title", "crest_title", "sweep_title", "shown" }) do
    local one = piece(m, page .. id)
    t.ok(one and one.y > y, id)
    y = one.y
  end
  local tags = {}
  for _, part in ipairs({ "card", "name", "banner", "frame", "scene", "movement", "edge", "crest", "sweep" }) do
    local tag = piece(m, page .. part .. "_tag")
    tags[part] = tag and { plain(tag.text), tag.accessibleName, tag.style:find(theme.color("or_fill"), 1, true) ~= nil }
  end
  t.eq(tags, {
    name = { "Exceptional", "Comes with Exceptional, which you have", true },
    banner = { "Phenomenal", "Comes with Phenomenal, which you have", true },
    frame = { "Extraordinary", "Comes with Extraordinary, which you have", true },
    scene = { "Well-renowned", "Comes with Well-renowned", false },
    movement = { "Fabled", "Comes with Fabled", false },
    edge = { "Mythical", "Comes with Mythical", false },
    crest = { "Unearthly", "Comes with Unearthly", false },
    sweep = { "God-like", "Comes with God-like", false },
  })
  local values = {}
  for _, widget in ipairs(m.widgets()) do
    local part, value = widget.name:match("^" .. page .. "(%l+)_(%l+)$")
    if widget.accessibleRole == "button" and widget.visible and StickMUD.state.flair.parts[part] then
      values[part] = (values[part] or 0) + 1
      t.ok(widget.accessibleName:find(": ", 1, true), value .. ": " .. tostring(widget.accessibleName))
    end
  end
  t.eq(values, { card = 6, name = 16, banner = 6, frame = 6, scene = 6, movement = 2, edge = 11, crest = 11,
    sweep = 11 })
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
    { "movement", "on", "With Fabled you get the name color, banner, frame, scene and movement.", them },
    { "sweep", "gale", "With God-like you get the name color, banner, frame, scene, movement and sweep.", them } }) do
    pick(m, one[1], one[2])
    t.eq(chosen(m, one[1]), { one[2] })
    t.eq(finish(m), trying(one[3], one[4]))
  end
  for _, one in ipairs({ { "sweep", "none" }, { "movement", "off" }, { "frame", "none" }, { "banner", "none" } }) do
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

-- ---- The edge, the crest and the sweep --------------------------------------------------------------------------

local themes = { "wildfire", "riptide", "wildwood", "gale", "starfall", "winter", "warlord", "bones", "clockwork",
  "harlequin" }
local titles = { winter = "Deep Winter", bones = "Old Bones" }
local fineryName = "^sm_panel_flair_look_finery_(.*)$"
local play = page .. "sweep_play"

local function titleOf(value)
  return titles[value] or value:sub(1, 1):upper() .. value:sub(2)
end

-- The labels around the card and over it, by id. Hidden ones too when all is true.
local function around(m, all)
  local made = {}
  for _, widget in ipairs(m.widgets()) do
    local id = widget.name:match(fineryName)
    if id and (all or widget.visible) then
      made[id] = widget
    end
  end
  return made
end

-- What the preview wears: the edge, whether that moves, and the crest.
local function wears(m)
  local edge, moves, crest
  for id, widget in pairs(around(m)) do
    local theme, piece = (widget.movie or widget.style:match('url%("([^"]*)"')):match("/art/themes/(%l+)%-(.*)@2x")
    if id == "crest" then
      crest = theme
    elseif id ~= "sweep" and id ~= "sparks" then
      t.ok(not edge or edge == theme and moves == not widget.moviePaused, piece .. " is not like the others")
      edge, moves = theme, not widget.moviePaused
    end
  end
  return { edge = edge, moves = moves, crest = crest }
end

-- The theme that goes over the preview, and the part of its way that is behind it. nil without one.
local function sweeps(m)
  local band = around(m).sweep
  if not band then
    t.eq(around(m).sparks, nil)
    return nil
  end
  t.ok(around(m).sparks, "a sweep without its sparks")
  local value, top, right = band.style:match('/themes/(%l+)%-sweep%.png"%) (%d+) (%d+) %d+ %d+ stretch')
  return { value, tonumber(value == "riptide" and top / 444 or right / 552) }
end

-- The preview's card with its line: its background's place, which the band at its top begins.
local function cardBox(m)
  local edge, band = piece(m, "sm_panel_flair_look_edge"), piece(m, card .. "band")
  local line = edge and band.x - edge.x or 0
  return edge or { x = band.x - line, y = band.y - line, w = band.w + 2 * line }
end

t.test("the themes are chosen by their titles, and sent by their values", function()
  local m = window(flair({ tier = 9, shown = 1 }))
  t.eq(table.size(StickMUD.parts.themes), #themes)
  local shown = {}
  for _, value in ipairs(StickMUD.state.looks.edge) do
    shown[#shown + 1] = value ~= "none" and piece(m, page .. "edge_" .. value) and value or nil
  end
  t.eq(shown, themes, "the panel has the state's list, in its order")
  for part, title in pairs({ edge = "Edge around your card", crest = "Crest on your card",
    sweep = "Sweep across your card", name = "Name" }) do
    local comes = ". Comes with " .. (part == "edge" and "Mythical" or part == "sweep" and "God-like" or "Unearthly")
    for _, value in ipairs(themes) do
      local tile = piece(m, page .. part .. "_" .. value)
      t.eq({ tile.accessibleRole, tile.accessibleName, tile.tooltip },
        { "button", title .. ": " .. titleOf(value) .. comes, titleOf(value) .. comes })
    end
  end
  for part, value in pairs({ edge = "winter", crest = "bones", sweep = "clockwork", name = "harlequin" }) do
    pick(m, part, value)
    t.eq(chosen(m, part), { value })
  end
  t.eq(m.widget(page .. "edge_winter").accessibleName,
    "Edge around your card: Deep Winter, chosen. Comes with Mythical")
  t.eq(m.sent, {})
  t.eq(finish(m), { wear = "Wear this", says = "You can wear everything you have picked." })
  m.click(ending .. "wear14")
  t.eq(commands(m), { "flair name harlequin", "flair edge winter", "flair crest bones", "flair sweep clockwork" })
  tell(m, { tier = 9, shown = 1 }, { edge = "winter", crest = "bones", sweep = "clockwork", name = "harlequin" })
  t.eq(finish(m), worn)
end)

t.test("a part above the tier is said as for the others, and also that nobody sees it without the switch", function()
  local m = window(flair({ tier = 7 }))
  pick(m, "edge", "gale")
  t.eq(finish(m), { wear = "Wear this", says = "Others see this once you turn on “Show that I support StickMUD”." })
  pick(m, "crest", "gale")
  t.eq(finish(m), trying("The crest comes with Unearthly.", wearRest))
  pick(m, "sweep", "gale")
  t.eq(finish(m), trying("The crest comes with Unearthly, and the sweep with God-like.", wearRest))
  pick(m, "edge", "none")
  pick(m, "name", "gale")
  pick(m, "sweep", "none")
  t.eq(finish(m), trying("The name color and the crest come with Unearthly.", "You're trying them on."))
  t.eq(m.sent, {})
  m = window(flair({ tier = 7, shown = 1 }, { sweep = "gale" }))
  t.eq(finish(m).says, "This is kept for you. Others see it again when you have God-like.")
end)

t.test("the names in several colors stand after the others, each as its title in its colors", function()
  for _, size in ipairs({ { 1440, 900 }, { 1000, 700 } }) do
    local m = window(nil, { width = size[1], height = size[2] })
    local last = { y = 0, x = 0 }
    for _, value in ipairs({ "plain", "gold", "fire", "water", "earth", "spirit", unpack(themes) }) do
      local tile = piece(m, page .. "name_" .. value)
      t.ok(tile.y > last.y or tile.y == last.y and tile.x > last.x, value)
      last = tile
    end
    t.ok(piece(m, page .. "name_wildfire").y > piece(m, page .. "name_spirit").y, "they begin a line")
    local before = {}
    for i, value in ipairs({ "plain", "gold", "fire", "water", "earth", "spirit" }) do
      before[i] = piece(m, page .. "name_" .. value)
    end
    tell(m, { parts = fixtures.sixTiers })
    for i, value in ipairs({ "plain", "gold", "fire", "water", "earth", "spirit" }) do
      local tile = piece(m, page .. "name_" .. value)
      t.eq({ tile.x, tile.y, tile.w }, { before[i].x, before[i].y, before[i].w }, "the others stand as without them")
    end
    tell(m)
    for _, value in ipairs(themes) do
      t.has(m.widget(page .. "name_" .. value .. "_art").text, StickMUD.parts.manyColors(titleOf(value), value))
    end
  end
end)

t.test("each tile of a theme shows a still piece of it, by day and night", function()
  for _, mode in ipairs({ "day", "night" }) do
    for _, text in ipairs({ 10, 14, 24 }) do
      local m = window(flair(nil, { movement = "on", edge = "gale", crest = "gale", sweep = "gale" }), nil, text)
      StickMUD.settings.set("theme", mode)
      m.advance(0)
      for _, value in ipairs(themes) do
        local art = piece(m, page .. "edge_" .. value .. "_art")
        local path, top, right, bottom, left =
          art.style:match('url%("([^"]*)"%) (%d+) (%d+) (%d+) (%d+) stretch')
        t.eq(path, StickMUD.parts.themePath(value, "edge-top"))
        t.eq({ bottom, left }, { "0", "0" }, "it stands on the tile's end")
        local wide, high = (240 - right) / 2, (130 - top) / 2
        t.ok(wide > 0 and high > 0 and wide <= 120 and high <= 65)
        t.ok(math.abs(wide / high - art.w / art.h) < 0.05, value .. " is squeezed at " .. text)
        t.ok(high >= 28, "only " .. high .. " of it")
        art = piece(m, page .. "crest_" .. value .. "_art")
        t.has(art.style, 'image: url("' .. StickMUD.parts.themePath(value, "crest") .. '")')
        art = piece(m, page .. "sweep_" .. value .. "_art")
        for _, color in ipairs(theme.nameColors[value].night) do
          t.has(art.style, color)
        end
        t.has(art.style, theme.color("raised"))
      end
      for _, widget in ipairs(m.widgets()) do
        t.ok(not (widget.name:find(page, 1, true) and widget.movie), widget.name .. " moves")
      end
      for _, part in ipairs({ "edge", "crest", "sweep" }) do
        t.eq(says(m, page .. part .. "_none_art"), "None")
      end
    end
  end
end)

t.test("no word on a tile is cut, in any text size", function()
  for _, width in ipairs({ 1440, 1000 }) do
    for _, text in ipairs({ 10, 14, 18, 24 }) do
      local m = window(nil, { width = width, height = 700 }, text)
      for _, widget in ipairs(m.widgets()) do
        if widget.visible and widget.name:find("^" .. page .. ".*_art$") and plain(widget.text) ~= "" then
          t.ok(getLabelSizeHint(widget.name) <= widget.w, widget.name .. " at " .. text .. " in " .. widget.w)
        end
      end
    end
  end
end)

t.test("an older game has neither the parts nor the names, and no title without a choice", function()
  local only = flair()
  for _, part in ipairs({ "edge", "crest", "sweep" }) do
    only.parts[part] = { none = 0 }
  end
  for note, told in pairs({ six = flair({ parts = fixtures.sixTiers }), none = only }) do
    local m = window(told)
    for _, widget in ipairs(m.widgets()) do
      local id = widget.name:match("^" .. page .. "(.*)$") or ""
      t.ok(not (id:find("^edge") or id:find("^crest") or id:find("^sweep")), note .. ": " .. id)
      t.ok(note == "none" or not StickMUD.parts.themes[id:match("^name_(%l+)") or ""], note .. ": " .. id)
    end
    t.eq({ wears(m), sweeps(m) }, { {} })
    t.ok(piece(m, page .. "movement_on") and piece(m, page .. "name_spirit"))
  end
end)

t.test("the preview wears the edge and the crest that are tried on, over all of the card", function()
  local m = window()
  t.eq({ wears(m), cardBox(m).w }, { {}, m.widget("sm_panel_flair_look").w })
  pick(m, "crest", "winter")
  t.eq(wears(m), { crest = "winter" })
  pick(m, "edge", "bones")
  t.eq(wears(m), { edge = "bones", moves = false, crest = "winter" })
  pick(m, "movement", "on")
  t.eq(wears(m), { edge = "bones", moves = true, crest = "winter" })
  local function above(note)
    local highest, lowest = 0, math.huge
    for _, widget in ipairs(m.widgets()) do
      if widget.visible and widget.z and widget.window == "sm_panel_flair_look" then
        if widget.name:match(fineryName) then
          lowest = math.min(lowest, widget.z)
        else
          highest = math.max(highest, widget.z)
        end
      end
    end
    t.ok(highest < lowest, note .. " lies over it")
  end
  above("the card")
  -- These make labels on the card that were not there.
  pick(m, "scene", "fire")
  above("a scene")
  pick(m, "sweep", "gale")
  m.click(play)
  write(m, "New words")
  t.ok(sweeps(m))
  above("a slip of words")
  local now = around(m)
  for id, widget in pairs(now) do
    t.ok(id == "sweep" or widget.z > now.sweep.z, id .. " lies below the sweep")
  end
  pick(m, "edge", "none")
  pick(m, "crest", "none")
  t.eq({ wears(m), m.sent }, { {}, {} })
end)

local shapes = {
  { edge = "wildfire", crest = "wildfire", sweep = "gale", scene = "fire", frame = "laurel" },
  { edge = "gale", crest = "none" }, { edge = "none", crest = "bones", frame = "stars" },
}

t.test("edge and crest stay within the preview in every window, width and text size, and it scrolls as one", function()
  for _, size in ipairs({ { 1920, 1080 }, { 1440, 900 }, { 1000, 700 }, { 800, 600 }, { 640, 480 }, { 480, 480 },
    { 640, 360 } }) do
    for _, width in ipairs({ "narrow", "normal", "wide" }) do
      for _, text in ipairs({ 10, 14, 24 }) do
        for i, looks in ipairs(shapes) do
          local m = window(flair({ tier = 9, shown = 1, words = "Ask me about ships" }, looks),
            { width = size[1], height = size[2] }, text)
          StickMUD.settings.set("width", width)
          m.advance(0)
          local note = table.concat({ size[1], size[2], width, text, i }, " ")
          local view, box, now = m.widget("sm_panel_flair_look"), cardBox(m), around(m)
          local down, sideways = m.scrolls("sm_panel_flair_look")
          local wide = view.w - (down and 12 or 0)
          t.eq(sideways, false, note .. ": it moves sideways")
          local left, right = box.x - view.x, view.x + wide - box.x - box.w
          t.ok(math.abs(left - right) <= 1, note .. ": it is not in the middle")
          t.ok(looks.edge == "none" and left == 0 or left >= 14 and left <= 50, note .. ": " .. left .. " at the side")
          t.ok(box.w >= math.min(wide, 219), note .. ": the card is " .. box.w)
          for id, one in pairs(now) do
            t.eq(one.window, "sm_panel_flair_look")
            t.ok(one.x >= view.x and one.x + one.w <= view.x + wide and one.y >= view.y and one.w > 0 and one.h > 0,
              note .. ": " .. id)
            t.ok(one.y + one.h <= view.y + math.max(view.content.h, view.h), note .. ": " .. id .. " is out of reach")
          end
          for _, id in ipairs(looks.edge ~= "none" and { "top_left", "top_right", "top1", "left1", "right1" } or {}) do
            t.ok(now[id], note .. ": no " .. id)
          end
          t.eq({ now.bottom1, now.bottom_left, now.bottom_right }, {}, note .. ": the card goes on below")
          t.eq(now.crest ~= nil, looks.crest ~= "none", note)
          if now.crest then
            local top, bottom = now.crest.style:match("%) (%d+) 0 (%d+) 0 stretch")
            t.eq({ top, bottom }, { "0", "0" }, note .. ": it is cut")
            t.ok(math.abs(now.crest.w / now.crest.h - 320 / 150) < 0.04, note .. ": it is squeezed")
            t.ok(now.crest.w <= box.w and now.crest.w >= 100, note .. ": " .. now.crest.w)
            t.ok(math.abs(now.crest.x + now.crest.w / 2 - box.x - box.w / 2) <= 1, note .. ": it is not in the middle")
            t.ok(math.abs(now.crest.y + now.crest.h * 125 / 150 - box.y) <= 1, note .. ": it is not on the card's line")
          end
          t.ok(size[2] < 600 or text > 14 or not down, note .. ": the preview scrolls")
        end
      end
    end
  end
end)

local everything = { edge = "gale", crest = "bones", frame = "laurel", scene = "fire", sweep = "winter",
  name = "harlequin", banner = "wind", movement = "on", card = "fire" }

-- The room between the panel's head and what stands at its end, and what of it the choices have.
local function rooms(m)
  local row, look, form = piece(m, "sm_panel_flair_row"), m.widget("sm_panel_flair_look"), m.widget(page:sub(1, -2))
  return m.widget(ending .. "line").y - (row or look).y, form.h, look.h
end

-- Calls check(m, note, text, size) for "Your flair" in each of these windows, or four usual ones, in each width of the
-- panel and with three text sizes.
local function everywhere(told, check, sizes)
  for _, size in ipairs(sizes or { { 1440, 900 }, { 1280, 720 }, { 1000, 700 }, { 800, 600 } }) do
    for _, width in ipairs({ "narrow", "normal", "wide" }) do
      for _, text in ipairs({ 14, 18, 24 }) do
        local m = window(told, { width = size[1], height = size[2] }, text)
        StickMUD.settings.set("width", width)
        m.advance(0)
        check(m, table.concat({ size[1], size[2], width, text }, " "), text, size)
      end
    end
  end
end

local low = { { 640, 480 }, { 640, 360 }, { 800, 330 } }

t.test("the choices have at least half of the room, whatever is tried on, in every width of the panel", function()
  for _, tier in ipairs({ 0, 9 }) do
    for i, looks in ipairs({ { edge = "gale", crest = "gale", frame = "laurel" }, everything }) do
      for _, sizes in ipairs({ false, low }) do
        everywhere(flair({ tier = tier, shown = 1, words = "Ask me about ships" }), function(m, note)
          for part, value in pairs(looks) do
            pick(m, part, value)
          end
          local all, choices = rooms(m)
          t.ok(choices >= all / 2, table.concat({ note, tier, i }, " ") .. ": " .. choices .. " of " .. all)
        end, sizes or nil)
      end
    end
  end
end)

t.test("with large text the end keeps only its buttons, and the sentence is at the top of the choices", function()
  local short = {}
  everywhere(nil, function(m, note, text, size)
    local whole, first = m.widget("sm_drawer_back"), nil
    local bottom, top = whole.y + whole.h, (piece(m, "sm_panel_flair_row") or m.widget("sm_panel_flair_look")).y
    local function look(what, sentence)
      local line, above = piece(m, ending .. "says"), piece(m, page .. "says")
      local high = bottom - m.widget(ending .. "line").y
      what = note .. ", " .. what
      t.ok((line == nil) ~= (above == nil), what .. ": the sentence is there twice or not at all")
      t.has((line or above).accessibleName, sentence, what)
      t.eq((line or above).liveRegion, "polite", what)
      if line then
        t.ok(text == 14 or high <= (bottom - top) / 4, what .. ": the end has " .. high .. " of " .. bottom - top)
        return
      end
      local title = m.widget(page .. "words_title")
      first = first or { high, title.y }
      t.eq({ high, title.y }, first, what .. ": the end or the choices move")
      t.ok(high <= (bottom - top) / 4, what .. ": the end has " .. high .. " of " .. bottom - top)
      t.ok(above.y < title.y and above.y + above.h <= title.y, what .. ": the sentence lies on the choices")
      for _, id in ipairs({ "wear", "patreon", "patreon_too" }) do
        for own = 10, 24 do
          local one = piece(m, ending .. id .. own)
          t.ok(not one or one.y + one.h <= bottom and getLabelSizeHint(one.name) <= one.w,
            what .. ": " .. id .. " is cut")
        end
      end
    end
    look("nothing", "You're wearing this.")
    pick(m, "scene", "fire")
    look("a scene", "The scene comes with Well-renowned.")
    pick(m, "card", "fire")
    look("a card color", "You can wear the rest now.")
    for part, value in pairs(everything) do
      pick(m, part, value)
    end
    look("everything", "With God-like you get the")
    write(m, ("W"):rep(40))
    look("long words", "Yours are 40.")
    write(m, "")
    tell(m, { tier = 9, shown = 0 }, everything)
    look("not shown", "Others see this once you turn on")
    tell(m, { tier = 0, shown = 0 }, everything)
    look("kept", "Some of this is kept for you. Others see that when you have God-like and turn on")
    short[size[1] .. " " .. text] = first ~= nil
  end)
  t.eq(short, { ["1440 14"] = false, ["1280 14"] = false, ["1000 14"] = false, ["800 14"] = false, ["1440 18"] = false,
    ["1280 18"] = true, ["1000 18"] = true, ["800 18"] = true, ["1440 24"] = true, ["1280 24"] = true,
    ["1000 24"] = true, ["800 24"] = true }, "in a wide panel")
end)

t.test("a sentence that just fits stays at the end, as it is measured with the last tier's name", function()
  window(flair(), { width = 1440, height = 1080 }, 22)
  local plan = StickMUD.panels.defs.flair.plan
  t.eq({ plan.short, plan.endHigh }, { nil, 242 })
end)

t.test("the buttons of a short end say what they are for", function()
  local m = window(nil, { width = 800, height = 600 }, 24)
  local function button(id)
    for own = 10, 24 do
      local one = piece(m, ending .. id .. own)
      if one then
        return { plain(one.text), plain(one.tooltip), one.accessibleName, one.y }
      end
    end
  end
  pick(m, "scene", "fire")
  local at = button("patreon")[4]
  t.eq(button("patreon"), { "See it on Patreon", "Opens " .. patreon, "See it on Patreon. Opens " .. patreon, at })
  pick(m, "card", "fire")
  local rest = "The scene comes with Well-renowned. You can wear the rest now."
  t.eq({ button("wear"), button("patreon_too") }, { { "Wear this", rest, "Wear this. " .. rest, at },
    { "Patreon", "Opens " .. patreon, "See it on Patreon. Opens " .. patreon, at } })
  t.eq({ says(m, page .. "says"), plain(m.widget(page .. "says").tooltip) },
    { "Some of it comes with Well-renowned. You can wear the rest now.", rest })
end)

-- What the game says, what the player has chosen and what is tried on, then the sentence with large text, and the one
-- with usual text where that is another. "send" is tried on and sent before the rest, and has no answer yet. "words"
-- are written.
local sweepKept, bothKept = { sweep = "gale" }, { edge = "gale", sweep = "gale" }
local turnOn = "once you turn on “Show that I support StickMUD”."
local sentences = {
  { {}, {}, {}, "You're wearing this." },
  { {}, {}, { card = "fire" }, "Everyone sees this once you wear it." },
  { { tier = 5, shown = 1 }, {}, { scene = "fire" }, "You can wear everything you have picked." },
  { { tier = 5 }, {}, { scene = "fire" }, "Others see this " .. turnOn },
  { { tier = 5 }, { scene = "fire" }, {}, "Others see this " .. turnOn },
  { { tier = 5 }, { scene = "fire" }, { scene = "none" }, "Others can't see this now, so nothing changes for them." },
  { {}, {}, {}, "Sent to the game.", send = { card = "fire" } },
  -- Above the tier only. The name stands before the scene and needs the higher tier.
  { {}, {}, { scene = "fire" }, "With Well-renowned you can wear all of it.",
    "The scene comes with Well-renowned. You're trying it on." },
  { {}, {}, { name = "gale", scene = "fire" }, "With Unearthly you can wear all of it.",
    "The scene comes with Well-renowned, and the name color with Unearthly. You're trying them on." },
  { { tier = 5, shown = 1 }, { scene = "fire" }, { crest = "gale" }, "With Unearthly you can wear all of it.",
    "The crest comes with Unearthly. You're wearing the rest." },
  { { tier = 5, shown = 1 }, {}, { name = "gale", scene = "fire" },
    "Some of it comes with Unearthly. You can wear the rest now.",
    "The name color comes with Unearthly. You can wear the rest now." },
  { {}, {}, { crest = "gale", card = "fire" }, "Some of it comes with Unearthly. You can wear the rest now.",
    "The crest comes with Unearthly. You can wear the rest now." },
  { {}, {}, { crest = "gale" }, "With Unearthly you can wear all of it.",
    "The crest comes with Unearthly. The rest is sent to the game.", send = { card = "fire" } },
  -- Kept only.
  { { shown = 1 }, bothKept, {}, "Others see this again when you have God-like.",
    "This is kept for you. Others see it again when you have God-like." },
  { { shown = 0 }, bothKept, {}, "Others see this when you have God-like and show that you support StickMUD.",
    "This is kept for you. Others see it when you have God-like and turn on “Show that I support StickMUD”." },
  -- Kept, beside something that others see now, or see with the switch alone.
  { { tier = 5, shown = 1 }, { scene = "fire", frame = "stars", sweep = "gale" }, {},
    "Others see all of this again when you have God-like.",
    "Some of this is kept for you. Others see that again when you have God-like." },
  { { tier = 5 }, { scene = "fire", frame = "stars", sweep = "gale" }, {},
    "Show your support, and others see all but what needs God-like.",
    "Some of this is kept until you have God-like. Others see all the rest " .. turnOn },
  { { shown = 1, words = "Hello" }, sweepKept, {}, "Others see all of this again when you have God-like.",
    "Some of this is kept for you. Others see that again when you have God-like." },
  { {}, { card = "fire", sweep = "gale" }, {},
    "Others see all of this when you have God-like and show your support.",
    "Some of this is kept for you. Others see that when you have God-like and "
      .. "turn on “Show that I support StickMUD”." },
  { { tier = 5, shown = 1 }, sweepKept, {}, "Others see this again when you have God-like.",
    "This is kept for you. Others see it again when you have God-like." },
  -- Kept, and something that can go now.
  { { shown = 1 }, bothKept, { card = "fire" }, "Everyone sees your changes once you wear them." },
  { { tier = 5, shown = 1 }, sweepKept, { scene = "fire" }, "You can wear everything you have picked." },
  { { tier = 5 }, sweepKept, { scene = "fire" }, "Others see your changes " .. turnOn },
  -- What is free is seen at once, also with the switch off. A color taken off that nobody saw is no such change.
  { { tier = 5 }, {}, { scene = "fire" }, "Others see some of your changes only when you show your support.",
    "Others see some of your changes only " .. turnOn, words = "Hello" },
  { { tier = 5 }, sweepKept, { scene = "fire", card = "fire" },
    "Others see some of your changes only when you show your support.",
    "Others see some of your changes only " .. turnOn },
  { { tier = 5 }, { name = "gold" }, { scene = "fire", name = "plain" }, "Others see this " .. turnOn },
  { { shown = 1 }, bothKept, { edge = "none", sweep = "none", card = "fire" }, "Everyone sees this once you wear it." },
  -- Within the tier, but not shown: the scene stays unseen beside the color.
  { { tier = 5 }, { frame = "stars" }, { card = "fire" }, "Everyone sees your changes once you wear them." },
  -- Above the tier and kept: what is kept needs the higher tier, or the lower one, or is replaced.
  { { shown = 1 }, bothKept, { scene = "fire" }, "With God-like you can wear all of it.",
    "With God-like you get the scene, edge and sweep. Some of it is kept for you." },
  { { tier = 1 }, sweepKept, { scene = "fire" }, "With God-like you can wear all of it.",
    "The scene comes with Well-renowned, and the sweep with God-like. Some of it is kept for you." },
  { { shown = 1 }, { scene = "fire" }, { crest = "gale" }, "With Unearthly you can wear all of it.",
    "The scene comes with Well-renowned, and the crest with Unearthly. Some of it is kept for you." },
  { { tier = 5, shown = 1 }, sweepKept, { edge = "gale", crest = "gale", card = "fire" },
    "Some of it comes with God-like. You can make other changes now.",
    "With God-like you get the edge, crest and sweep. You can make other changes now." },
  { { tier = 5, shown = 1 }, sweepKept, { edge = "gale" }, "With God-like you can wear all of it.",
    "The edge comes with Mythical, and the sweep with God-like. Your other changes are sent.",
    send = { card = "fire" } },
  { { shown = 1 }, bothKept, { scene = "fire", edge = "none", sweep = "none" },
    "Some of it comes with Well-renowned. You can wear the rest now.",
    "The scene comes with Well-renowned. You can wear the rest now." },
  { { shown = 1 }, { name = "gale" }, { name = "fire" }, "With Well-renowned you can wear all of it.",
    "The name color comes with Well-renowned. You're trying it on." },
  -- What is within the tier is not kept, and takes no part.
  { { tier = 7, shown = 1 }, { edge = "gale" }, { crest = "gale", card = "fire" },
    "Some of it comes with Unearthly. You can wear the rest now.",
    "The crest comes with Unearthly. You can wear the rest now." },
  -- All that can be kept, beside a change: the longest there is.
  { {}, { name = "gale", banner = "fire", frame = "stars", scene = "fire", movement = "on", edge = "gale",
    crest = "gale" }, { sweep = "gale", card = "fire" },
    "Some of it comes with God-like. You can make other changes now.", "With God-like you get the name color, "
      .. "banner, frame, scene, movement, edge, crest and sweep. You can make other changes now." },
  { { words = "Hello" }, {}, { name = "gale", banner = "fire", frame = "stars", scene = "fire", movement = "on",
    edge = "gale", crest = "gale", sweep = "gale" }, "With God-like you can wear all of it.", "With God-like you get "
      .. "the name color, banner, frame, scene, movement, edge, crest and sweep. You're wearing the rest." },
  { {}, { name = "gale", banner = "fire", frame = "stars", scene = "fire", movement = "on", edge = "gale",
    crest = "gale" }, { sweep = "gale" }, "With God-like you can wear all of it.", "With God-like you get the name "
      .. "color, banner, frame, scene, movement, edge, crest and sweep. Your other changes are sent.",
    send = { card = "fire" } },
}

-- Opens "Your flair" with one of them.
local function wearing(one, size, text)
  local m = window(flair(one[1], one[2]), { width = size[1], height = size[2] }, text)
  if one.send then
    for part, value in pairs(one.send) do
      pick(m, part, value)
    end
    m.click(ending .. "wear" .. (StickMUD.panels.defs.flair.plan.short or text))
    m.advance(0)
  end
  for part, value in pairs(one[3]) do
    pick(m, part, value)
  end
  if one.words then
    write(m, one.words)
  end
  return m
end

-- The highest tier that a sentence names, or 0.
local function tierIn(sentence)
  local highest = 0
  for i, tier in ipairs(StickMUD.support.tiers) do
    highest = sentence:find(tier.name, 1, true) and i or highest
  end
  return highest
end

t.test("the sentence is true of all that the player has on, and names the same tier in each text size", function()
  for i, one in ipairs(sentences) do
    local short = says(wearing(one, { 800, 600 }, 24), page .. "says")
    local long = says(wearing(one, { 800, 600 }, 14), ending .. "says")
    t.eq({ short, long }, { one[4], one[5] or one[4] }, "case " .. i)
    t.eq(tierIn(short), tierIn(long), "case " .. i)
  end
end)

t.test("every sentence has room at the end, or in the lines that are kept for it", function()
  for _, size in ipairs({ { 1440, 900 }, { 1280, 720 }, { 1000, 700 }, { 800, 600 } }) do
    for _, text in ipairs({ 14, 16, 24 }) do
      local top
      for i, one in ipairs(sentences) do
        local note = table.concat({ size[1], size[2], text, i }, " ")
        local m = wearing(one, size, text)
        local whole, title = m.widget("sm_drawer_back"), m.widget(page .. "words_title").y
        local line, plan = piece(m, ending .. "says"), StickMUD.panels.defs.flair.plan
        local high = whole.y + whole.h - m.widget(ending .. "line").y
        t.ok(high <= plan.endHigh, note .. ": the end has " .. high .. ", planned are " .. plan.endHigh)
        top = top or title
        t.eq(title, top, note .. ": the choices move")
        if line then
          t.ok(line.y + line.h <= whole.y + whole.h, note)
        else
          line = piece(m, page .. "says")
          t.ok(line.y + line.h <= title, note .. ": the sentence lies on the choices")
        end
      end
    end
  end
end)

t.test("a screen reader is told a new sentence, and not the same one again in another text size", function()
  local m = window(flair({ tier = 5, shown = 1 }), { width = 1000, height = 700 })
  local function told()
    local made = {}
    while m.announced[1] do
      made[#made + 1] = table.remove(m.announced, 1)
    end
    return made
  end
  local function size(text)
    StickMUD.settings.set("textSize", { flair = text })
    m.advance(0)
  end
  t.eq(told(), { "You're wearing this." })
  pick(m, "crest", "gale")
  t.eq(told(), { "The crest comes with Unearthly. You're trying it on." })
  local short = {}
  for i, text in ipairs({ 24, 23, 14, 18, 24 }) do
    size(text)
    short[i] = piece(m, page .. "says") ~= nil
    t.eq(told(), {}, "at " .. text)
  end
  t.eq(short, { true, true, false, true, true })
  pick(m, "card", "fire")
  t.eq(told(), { "Some of it comes with Unearthly. You can wear the rest now." })
  size(23)
  t.eq(told(), {})
  pick(m, "sweep", "gale")
  t.eq(told(), { "Some of it comes with God-like. You can wear the rest now." })
  size(14)
  pick(m, "card", "gold")
  t.eq(told(), { "The crest comes with Unearthly, and the sweep with God-like. You're trying them on." })
end)

t.test("whatever is tried on, the preview keeps its height and the choices stay under the mouse", function()
  for _, size in ipairs({ { 1440, 900 }, { 1280, 720 }, { 1000, 700 }, { 800, 600 }, { 640, 360 } }) do
    for _, width in ipairs({ "narrow", "normal", "wide" }) do
      for _, text in ipairs({ 14, 18, 24 }) do
        local m = window(nil, { width = size[1], height = size[2] }, text)
        StickMUD.settings.set("width", width)
        m.advance(0)
        local note = table.concat({ size[1], size[2], width, text }, " ")
        local top, high, row = m.widget(page:sub(1, -2)).y, select(3, rooms(m)), piece(m, "sm_panel_flair_row") ~= nil
        local function stays(what)
          t.eq({ m.widget(page:sub(1, -2)).y, select(3, rooms(m)), piece(m, "sm_panel_flair_row") ~= nil },
            { top, high, row }, note .. ": " .. what)
        end
        local function try(part, value)
          local tile = page .. part .. "_" .. value
          local before = m.widget(tile).y
          pick(m, part, value)
          t.eq(m.widget(tile).y, before, note .. ": the tile moves away, " .. part .. " " .. value)
          stays(part .. " " .. value)
        end
        for _, one in ipairs({ { "edge", "gale" }, { "edge", "none" }, { "crest", "bones" }, { "crest", "none" } }) do
          try(one[1], one[2])
        end
        for part, value in pairs(everything) do
          try(part, value)
        end
        write(m, "Ask me about the old lighthouses")
        stays("words")
        try("edge", "none")
        try("crest", "none")
        tell(m, { tier = 9, shown = 1 }, everything)
        stays("a tier")
      end
    end
  end
end)

t.test("what can be tried on is in sight without scrolling the preview, and the sweep goes over all of it", function()
  everywhere(flair({ tier = 9, shown = 1, words = "Ships" }, everything), function(m, note, text, size)
    local view, now, box = piece(m, "sm_panel_flair_look"), around(m), cardBox(m)
    t.eq(m.scrolls("sm_panel_flair_look"), false, note)
    local function seen(id, one)
      t.ok(one, note .. ": no " .. id)
      t.ok(one.x >= view.x and one.x + one.w <= view.x + view.w and one.y >= view.y
        and one.y + one.h <= view.y + view.h, note .. ": " .. id .. " is out of sight")
      return one
    end
    for _, id in ipairs({ "top1", "top_left", "top_right", "left1", "right1", "crest" }) do
      seen(id, now[id])
    end
    local band, portrait = seen("band", piece(m, card .. "band")), seen("portrait", piece(m, card .. "portrait"))
    local frame, name = seen("frame", piece(m, card .. "frame")), seen("name", piece(m, card .. "name"))
    t.ok(band.h >= 20, note .. ": the scene is only " .. band.h)
    t.ok(math.abs(portrait.w / portrait.h - 104 / 116) < 0.03 and math.abs(frame.w / frame.h - 136 / 148) < 0.03,
      note .. ": the portrait is squeezed")
    t.ok(portrait.w >= 40 and frame.x < portrait.x and frame.y < portrait.y and frame.x > box.x, note)
    t.ok(getLabelSizeHint(name.name) <= name.w, note .. ": the name is cut")
    t.ok(name.x >= frame.x + frame.w or name.y >= frame.y + frame.h, note .. ": the name lies on the frame")
    local words = piece(m, card .. "words")
    t.ok(words or size[2] == 600 or text > 14, note .. ": no words")
    t.ok(piece(m, "sm_panel_flair_row_row1_banner"), note .. ": no banner")
    if words then
      seen("words", words)
      t.ok(words.x >= frame.x + frame.w and (words.y >= name.y + name.h - 2 or words.y + words.h <= name.y), note)
    end
    m.click(play)
    local sweep = seen("sweep", around(m).sweep)
    t.eq({ sweep.x, sweep.y, sweep.w, sweep.y + sweep.h }, { box.x, box.y, box.w, view.y + view.h }, note)
    seen("sparks", around(m).sparks)
    t.eq(m.scrolls("sm_panel_flair_look"), false, note .. ": the sweep makes it scroll")
  end)
end)

t.test("where the row makes room for the preview, a scene or a color stays in sight beside the words", function()
  local hidden = 0
  for _, looks in ipairs({ everything, { card = "fire" }, { scene = "fire", edge = "gale", crest = "bones" } }) do
    for _, words in ipairs({ "Ships", "Ask me about the old lighthouses" }) do
      everywhere(flair({ tier = 9, shown = 1, words = words }, looks), function(m, note, _, size)
        local view, band, slip = piece(m, "sm_panel_flair_look"), piece(m, card .. "band"), piece(m, card .. "words")
        local name, plan = piece(m, card .. "name"), StickMUD.panels.defs.flair.plan
        t.eq(m.scrolls("sm_panel_flair_look"), plan.whole > plan.high, note .. ": it scrolls otherwise than planned")
        if not piece(m, "sm_panel_flair_row") then
          hidden = hidden + 1
          t.ok(view.h < 100 or math.min(band.y + band.h, view.y + view.h) - band.y >= 20, note .. ": of the band "
            .. band.h)
          t.ok(slip and slip.y >= name.y + name.h - 2 and slip.y + slip.h <= view.y + plan.whole, note .. ": the words")
          t.ok(says(m, card .. "words"):gsub("…", ""):len() >= 5, note)
        end
      end, low)
    end
  end
  t.ok(hidden > 0)
end)

t.test("words that the row has too leave the small preview before they make its band or its name smaller", function()
  local without = 0
  for _, size in ipairs({ { 1000, 700 }, { 800, 620 }, { 800, 600 } }) do
    for text = 10, 24 do
      local names = {}
      for i, words in ipairs({ "Ships", "" }) do
        local m = window(flair({ tier = 9, shown = 1, words = words }, everything), { width = size[1],
          height = size[2] }, text)
        StickMUD.settings.set("width", "narrow")
        m.advance(0)
        local note = table.concat({ size[1], size[2], text }, " ")
        t.ok(piece(m, "sm_panel_flair_row"), note .. ": no row")
        t.ok(piece(m, card .. "band").h >= 20, note .. ": the band has " .. piece(m, card .. "band").h)
        names[i] = m.widget(card .. "name").text
        without = without + (i == 1 and not piece(m, card .. "words") and 1 or 0)
      end
      t.eq(names[1], names[2], size[2] .. " " .. text)
    end
  end
  t.ok(without > 0)
end)

t.test("a high window with a narrow panel has the small preview too, with the name and the words beside the portrait",
  function()
    for _, edge in ipairs({ "none", "gale" }) do
      local m = window(flair({ words = "Hunting wraiths" }, { edge = edge, scene = "fire" }),
        { width = 1000, height = 1080 })
      StickMUD.settings.set("width", "narrow")
      m.advance(0)
      local portrait, name, words = piece(m, card .. "portrait"), piece(m, card .. "name"), piece(m, card .. "words")
      t.ok(name.x >= portrait.x + portrait.w and name.y >= portrait.y - 10, edge .. ": the name is somewhere else")
      local view = piece(m, "sm_panel_flair_look")
      t.ok(words.y > name.y and words.y < portrait.y + portrait.h and words.y + words.h <= view.y + view.h,
        edge .. ": the words are")
      t.eq(says(m, card .. "words"), "Hunting wraiths", edge)
    end
  end)

t.test("a high window leaves the preview the room that a scene takes on the card", function()
  local m = window(flair({ tier = 5, shown = 1 }, { scene = "fire", edge = "gale" }),
    { width = 1920, height = 1080 }, 18)
  local band = piece(m, card .. "band").h
  t.ok(band >= 110, "the scene is only " .. band)
  t.eq(says(m, card .. "who"), "Level 88 elf mage")
end)

t.test("a small preview says that a frame moves on the card, as its own stands still", function()
  local says_so = "Your frame moves on your card. The preview is too small for that."
  for _, one in ipairs({ { 1440, 900 }, { 1000, 700, says_so } }) do
    local m = window(nil, { width = one[1], height = one[2] })
    pick(m, "movement", "on")
    t.eq(says(m, page .. "frame_still"), nil, "there is no frame")
    pick(m, "frame", "flames")
    t.eq({ says(m, page .. "frame_still"), m.widget(card .. "frame").movie == nil }, { one[3], one[3] ~= nil })
    pick(m, "movement", "off")
    t.eq(says(m, page .. "frame_still"), nil)
  end
end)

t.test("a card that opens for others keeps its portrait and its frame at their size", function()
  local m = window(flair({ tier = 9, shown = 1, words = "Ships" }, everything), { width = 1000, height = 700 })
  m.receive("Game.Players.List", { row("rowena", { tier = 9, words = "Ships", flair = everything }) })
  StickMUD.card.open("Rowena")
  m.advance(0)
  local portrait, frame = piece(m, "sm_popup_portrait"), piece(m, "sm_popup_frame")
  t.eq({ portrait.w, portrait.h, frame.w, frame.h }, { 104, 116, 136, 148 })
  t.ok(m.widget("sm_popup_frame").movie)
end)

t.test("a card that opens for others keeps its line of level, race and guild in a low window", function()
  for _, size in ipairs({ { 640, 480 }, { 640, 360 } }) do
    for _, text in ipairs({ 14, 24 }) do
      local m = window(flair({ tier = 9, shown = 1 }, everything), { width = size[1], height = size[2] })
      StickMUD.settings.set("textSize", { players = text })
      m.receive("Game.Players.List", { row("rowena", { tier = 9, words = "Ships", flair = everything }) })
      StickMUD.card.open("Rowena")
      m.advance(0)
      t.eq(says(m, "sm_popup_who"), "Level 88 elf mage", table.concat({ size[1], size[2], text }, " "))
    end
  end
end)

t.test("the preview's gold line has no lower side, as the card goes on below it", function()
  for _, size in ipairs({ { 1440, 900 }, { 800, 600 } }) do
    local m = window(flair({ tier = 9, shown = 1 }), { width = size[1], height = size[2] })
    t.has(piece(m, "sm_panel_flair_look_edge").style, "border-bottom: none")
  end
end)

t.test("the preview's edge begins its movement once, however often a preview that scrolls is drawn", function()
  local m = window(flair({ tier = 9, shown = 1 }, { edge = "gale", movement = "on", scene = "fire", crest = "gale" }),
    { width = 640, height = 360 })
  t.ok(m.scrolls("sm_panel_flair_look"))
  m.advance(3)
  for i = 1, 4 do
    pick(m, "card", i % 2 == 0 and "fire" or "water")
  end
  m.advance(1)
  for id, one in pairs(around(m)) do
    t.ok(id == "crest" or one.movies == 1 and one.movieAt == 4, id .. " began again")
  end
end)

t.test("a wide panel says beside the titles what each part is, and names the edge only where there is one", function()
  for _, one in ipairs({ { flair(), "in scene, frame and edge, and a light on your name", "moves with movement on",
    "at its top", "when it opens" },
    { flair({ parts = fixtures.sixTiers }), "in your scene and frame, and a light over your name" } }) do
    local m = window(one[1], { width = 1920, height = 1080 })
    StickMUD.settings.set("width", "wide")
    m.advance(0)
    t.eq({ says(m, page .. "movement_note"), says(m, page .. "edge_note"), says(m, page .. "crest_note"),
      says(m, page .. "sweep_note") }, { unpack(one, 2) })
  end
end)

t.test("the page says that an edge stands still without movement", function()
  local still = "It stands still until you choose “Moving” under Movement."
  local m = window()
  t.eq(says(m, page .. "edge_still"), nil)
  pick(m, "edge", "gale")
  t.eq({ says(m, page .. "edge_still"), wears(m).moves }, { still, false })
  pick(m, "movement", "on")
  t.eq({ piece(m, page .. "edge_still"), wears(m).moves }, { nil, true })
  StickMUD.settings.set("movement", false)
  m.advance(0)
  t.eq(wears(m).moves, false)
  t.eq(says(m, page .. "movement_still"), "Movement is off in Settings, so nothing moves for you.")
end)

t.test("words stand on the preview wherever the row above it makes room, and are whole somewhere", function()
  local typed = "Hunting wraiths"
  local rows = {}
  for _, one in ipairs({ { 1440, 900, 14 }, { 1000, 700, 14 }, { 800, 600, 14 }, { 800, 330, 14 }, { 640, 360, 14 },
    { 640, 360, 24 }, { 800, 330, 24 } }) do
    for _, edge in ipairs({ "none", "gale" }) do
      local m = window(nil, { width = one[1], height = one[2] }, one[3])
      StickMUD.settings.set("width", "narrow")
      m.advance(0)
      pick(m, "edge", edge)
      pick(m, "frame", "laurel")
      write(m, typed)
      local note = table.concat(one, " ") .. " " .. edge
      local above, words = says(m, "sm_panel_flair_row_row1_text"), says(m, card .. "words")
      rows[above ~= nil] = true
      t.ok(above == "Rowena " .. typed or words, note .. ": the words are nowhere")
      if words then
        t.ok(words:gsub("…", ""):len() >= 5, note .. ": only " .. words)
        t.eq(m.widget(card .. "words").tooltip, words ~= typed and typed or nil, note)
      end
    end
  end
  t.eq(rows, { [true] = true, [false] = true })
end)

-- ---- Play -------------------------------------------------------------------------------------------------------

local sweeping = "It goes over your card once, each time somebody opens it."

t.test("Play lets the theme that is tried on go over the preview, and begins it again when pressed again", function()
  local m = window()
  t.eq({ piece(m, play), piece(m, page .. "sweep_says") }, {}, "there is nothing to play")
  pick(m, "movement", "on")
  t.eq(piece(m, play), nil)
  local idle = m.timerCount()
  pick(m, "sweep", "gale")
  t.eq({ says(m, play), says(m, page .. "sweep_says"), sweeps(m) }, { "Play", sweeping })
  local button, tile = piece(m, play), piece(m, page .. "sweep_harlequin")
  t.eq({ button.accessibleRole, button.accessibleName }, { "button", "Play it on the card above" })
  t.ok(button.y >= tile.y + tile.h and button.y < piece(m, page .. "sweep_says").y, "it is not with the sweep")
  m.click(play)
  local band, light, box = around(m).sweep, around(m).sparks, cardBox(m)
  t.eq({ sweeps(m), band.x, band.y, band.w }, { { "gale", 0 }, box.x, box.y, box.w })
  t.ok(band.h > 150 and light.x >= band.x and light.x + light.w <= band.x + band.w and light.h <= band.h)
  t.eq({ band.clickthrough, light.clickthrough, m.timerCount() }, { true, true, idle + 1 })
  m.advance(1)
  t.ok(math.abs(sweeps(m)[2] - 1 / 2.32) < 0.02)
  m.click(play)
  t.eq({ sweeps(m), around(m).sparks.movieAt, m.timerCount() }, { { "gale", 0 }, 0, idle + 1 })
  m.advance(2)
  t.ok(sweeps(m))
  m.advance(0.4)
  t.eq({ sweeps(m), m.widget("sm_panel_flair_look_finery_sweep"), m.timerCount() }, { nil, nil, idle })
  pick(m, "sweep", "riptide")
  t.eq(sweeps(m), nil, "nothing plays by itself")
  m.click(play)
  m.advance(0.5)
  t.eq(sweeps(m)[1], "riptide")
  pick(m, "card", "fire")
  t.eq(sweeps(m)[1], "riptide", "another part goes on under it")
  pick(m, "sweep", "bones")
  t.eq({ sweeps(m), m.timerCount() }, { nil, idle })
  m.click(play)
  pick(m, "sweep", "none")
  t.eq({ sweeps(m), piece(m, play), piece(m, page .. "sweep_says"), m.sent }, { nil, nil, nil, {} })
end)

t.test("Play is made with its section, so that Tab comes to it before what stands below", function()
  local m = window(flair({ tier = 9 }))
  t.eq(piece(m, play), nil)
  -- In one window what is made later lies higher, and Qt goes by the same order.
  local order = { m.widget(page .. "sweep_harlequin").z, m.widget(play).z, m.widget(page .. "shown_switch_on").z }
  t.ok(order[1] < order[2] and order[2] < order[3])
  pick(m, "sweep", "gale")
  t.eq({ says(m, play), m.widget(play).z }, { "Play", order[2] })
  pick(m, "sweep", "none")
  t.eq(piece(m, play), nil)
end)

t.test("Play does nothing without a movement, and the page says why and what to do", function()
  local own = "It plays only with movement on. Choose “Moving” under Movement."
  local set = "Movement is off in Settings, so it doesn't play for you. Turn it on there to see it."
  local m = window()
  pick(m, "sweep", "warlord")
  local function pressed()
    local button = piece(m, play)
    m.click(play)
    m.advance(0.1)
    return { says(m, page .. "sweep_says"), button.accessibleName, sweeps(m) and sweeps(m)[1] }
  end
  t.eq(pressed(), { own, "Play. " .. own })
  StickMUD.settings.set("movement", false)
  m.advance(0)
  t.eq(pressed(), { own, "Play. " .. own })
  pick(m, "movement", "on")
  t.eq(pressed(), { set, "Play. " .. set })
  StickMUD.settings.set("movement", true)
  m.advance(0)
  t.eq(pressed(), { sweeping, "Play it on the card above", "warlord" })
  StickMUD.settings.set("movement", false)
  t.eq(m.click(play), nil)
  m.advance(0)
  t.eq({ sweeps(m), says(m, page .. "sweep_says") }, { nil, set }, "turned off in the middle")
  StickMUD.settings.set("movement", true)
  m.advance(0)
  m.click(play)
  pick(m, "movement", "off")
  t.eq({ sweeps(m), says(m, page .. "sweep_says") }, { nil, own })
end)

t.test("whatever ends the preview or changes it leaves no label, no movie and no timer behind", function()
  local looks = { edge = "gale", crest = "bones", sweep = "winter", movement = "on", scene = "fire" }
  for name, change in pairs({
    panel = function() StickMUD.panels.open("sound") end,
    closed = function() StickMUD.panels.open("flair") end,
    disconnect = function(m) m.disconnect() end,
    character = function(m) m.disconnect() m.connect() signIn(m, "Tamsin") end,
    stopped = function() StickMUD.app.stop() end,
    uninstall = function(m) m.raise("sysUninstallPackage", "StickMUD") end,
    problem = function(m)
      function StickMUD.card.preview() error("no preview") end
      StickMUD.panels.refresh("flair")
    end,
    script = function(m) assert(loadfile("src/scripts/StickMUD/Panel_Flair.lua"))() end,
  }) do
    local m = window(flair({ tier = 9, shown = 1 }, looks))
    m.advance(0)
    local idle = m.timerCount()
    m.click(play)
    m.advance(1)
    t.eq({ sweeps(m) ~= nil, m.timerCount() }, { true, idle + 1 }, name)
    change(m)
    m.advance(0)
    t.eq({ m.widget("sm_panel_flair_look_finery_sweep"), m.widget("sm_panel_flair_look_finery_sparks") }, {}, name)
    if name ~= "script" then
      t.eq(around(m), {}, name)
      for id, one in pairs(around(m, true)) do
        t.ok(not one.movie or one.moviePaused, name .. ": " .. id .. " moves unseen")
      end
      t.ok(m.timerCount() < idle + 1, name .. " leaves a timer")
    end
    m.advance(3)
    t.eq(m.takeErrors(), {}, name)
  end
end)

t.test("a sweep on the preview goes on with a change of size and of day and night, and is over in time", function()
  local looks = { edge = "gale", crest = "bones", sweep = "winter", movement = "on" }
  local m = window(flair({ tier = 9, shown = 1 }, looks))
  local idle = m.timerCount()
  m.click(play)
  m.advance(0.5)
  local function follows(seconds, note)
    local box, now = cardBox(m), around(m)
    t.eq({ now.sweep.x, now.sweep.y, now.sweep.w }, { box.x, box.y, box.w }, note)
    t.ok(math.abs(sweeps(m)[2] - seconds / 2.32) < 0.02, note)
    t.eq({ now.sparks.movies, wears(m) }, { 1, { edge = "gale", moves = true, crest = "bones" } }, note)
  end
  m.resize(1000, 700)
  m.advance(0)
  follows(0.5, "size")
  StickMUD.settings.set("theme", "day")
  m.advance(0.3)
  follows(0.8, "day")
  m.receive("Char.Flair", flair({ tier = 9, shown = 1, words = "Hi" }, looks))
  m.advance(0)
  follows(0.8, "words")
  looks.sweep, looks.edge = "bones", "none"
  tell(m, { tier = 9, shown = 1 }, looks)
  t.eq({ sweeps(m), wears(m) }, { nil, { crest = "bones" } }, "the game says another one")
  m.advance(2)
  t.eq(m.timerCount(), idle)
  for id, one in pairs(around(m, true)) do
    t.ok(not one.movie or one.moviePaused, id .. " moves unseen")
  end
end)

t.test("the preview's edge stands while its panel is away and moves again when it is back", function()
  local m = window(flair({ tier = 9, shown = 1 }, { edge = "gale", crest = "gale", movement = "on" }))
  local before = 0
  for _ in pairs(around(m)) do
    before = before + 1
  end
  StickMUD.panels.open("sound")
  m.advance(5)
  StickMUD.panels.open("flair")
  m.advance(0)
  local after = 0
  for id, one in pairs(around(m)) do
    after = after + 1
    t.ok(id == "crest" or one.movieAt == 0, id .. " is not in step")
  end
  t.eq({ wears(m), after }, { { edge = "gale", moves = true, crest = "gale" }, before })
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
  t.eq(finish(m), trying(scene, "You're wearing the rest."))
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
  t.eq(finish(m), trying("Movement comes with Fabled.", "You're wearing the rest."))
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
  t.eq(finish(m), trying("The frame comes with Extraordinary, and the scene with Well-renowned.",
    "Some of it is kept for you."))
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
  t.eq(finish(m), { wear = "Wear this", says = "Others see some of your changes only once you turn on "
    .. "“Show that I support StickMUD”." })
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
  t.eq(finish(m), freeOnly, "the card color is seen, and the movement is not")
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
  t.eq(finish(m), freeOnly, "what is free can still be worn")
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
  local m = window(flair({ tier = 9, shown = 1, words = "Hi" }, { scene = "fire", frame = "stars", banner = "wind",
    edge = "gale", crest = "bones", sweep = "winter" }))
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
  newer.parts.name.fire = 10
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

t.test("the gold edge is on the preview from the sixth tier, once it is shown", function()
  for _, one in ipairs({ { 5, 1, false }, { 6, 1, true }, { 8, 1, true }, { 9, 1, true }, { 9, 0, false },
    { 6, 1, true, fixtures.sixTiers } }) do
    local tier, shown, edge, parts = unpack(one, 1, 4)
    local m = window(flair({ tier = tier, shown = shown, parts = parts }))
    t.eq(piece(m, "sm_panel_flair_look_edge") ~= nil, edge, tier .. (parts and " of six" or ""))
  end
  local m = window(flair({ tier = 9, shown = 1 }))
  local edge, band = piece(m, "sm_panel_flair_look_edge"), piece(m, card .. "band")
  t.has(edge.style, "double " .. theme.color("or_fill"))
  t.eq({ band.x - edge.x, band.y - edge.y, edge.w - band.w }, { 7, 7, 14 })
end)

t.test("a name in a theme's colors has them in the row and on the card, with the light, and when it is kept", function()
  local m = window(flair({ tier = 8, shown = 1 }, { name = "starfall", movement = "on" }))
  local colored = StickMUD.parts.manyColors("Rowena", "starfall")
  t.has(m.widget("sm_panel_flair_row_row1_text").text, "<b>" .. colored .. "</b>")
  m.advance(0.1)
  t.has(m.widget(card .. "name").text, theme.color("earth_tint"))
  tell(m, { tier = 8, shown = 1 }, { name = "starfall" })
  t.has(m.widget(card .. "name").text, colored)
  t.eq(finish(m), worn)
  StickMUD.settings.set("theme", "day")
  m.advance(0)
  local byDay = StickMUD.parts.manyColors("Rowena", "starfall")
  t.ok(byDay ~= colored)
  t.has(m.widget(card .. "name").text, byDay)
  t.has(m.widget("sm_panel_flair_row_row1_text").text, byDay)
  tell(m, { tier = 7, shown = 1 }, { name = "starfall" })
  t.eq(finish(m), { patreon = "See it on Patreon",
    says = "This is kept for you. Others see it again when you have Unearthly." })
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
        local own = StickMUD.panels.defs.flair.plan.short or text
        local wear, more, line = piece(m, ending .. "wear" .. own), piece(m, ending .. "patreon_too" .. own),
          piece(m, ending .. "says")
        t.ok(form.h >= 60, note .. ": only " .. form.h .. " for the choices")
        t.ok(form.y + form.h <= wear.y, note)
        for _, one in ipairs({ wear, more, line }) do
          t.ok(one.x >= whole.x and one.x + one.w <= whole.x + whole.w, note)
          t.ok(one.y + one.h <= whole.y + whole.h, note .. ": out of sight")
        end
        t.ok(more.x >= wear.x + wear.w or more.y >= wear.y + wear.h, note .. ": the buttons lie on each other")
        t.ok(not line or line.y >= more.y + more.h or line.x >= more.x + more.w, note .. ": the words lie on a button")
        for _, one in ipairs({ wear, more }) do
          t.ok(getLabelSizeHint(one.name) <= one.w, note .. ": " .. one.name .. " is cut")
        end
        rows[size[1] .. " " .. text] = piece(m, "sm_panel_flair_row_row1") ~= nil
        stacked, beside = stacked or more.y > wear.y, beside or more.y == wear.y
      end
    end
  end
  t.eq({ stacked, beside }, { true, true })
  t.eq({ rows["640 24"], rows["640 18"] }, { false, false }, "the row goes only where it must")
  t.eq({ rows["800 14"], rows["800 24"], rows["1000 18"], rows["1440 24"] }, { true, true, true, true })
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
      local look, whole = piece(m, "sm_panel_flair_look"), m.widget("sm_drawer_back")
      local wear = piece(m, ending .. "wear" .. (StickMUD.panels.defs.flair.plan.short or text))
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

t.test("Support lists the nine tiers and what each adds, and thanks a donor by the tier's name", function()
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
    "Legendary", "A gold edge around your card.",
    "Mythical", "A living edge around your card, in one of ten themes.",
    "Unearthly", "A crest on your card, and a name in several colors.",
    "God-like", "A sweep across your card when it opens.",
    "Each tier includes the ones before it. Flair changes how you look to others and nothing else. Edges move and "
      .. "sweeps play only with Movement set to “Moving” in “Your flair”.",
    "Try it on",
  }
  t.eq(supportWords(m), all)
  tell(m, { tier = 5, tier_name = "Fabled" })
  table.insert(all, 1, "Thank you for supporting StickMUD. Your tier is Fabled.")
  t.eq(supportWords(m), all)
  for _, one in ipairs({ { 6, "Legendary" }, { 9, "God-like" }, { 6, "God-like", fixtures.sixTiers } }) do
    tell(m, { tier = one[1], tier_name = one[2], parts = one[3] })
    t.eq(supportWords(m)[1], "Thank you for supporting StickMUD. Your tier is " .. one[2] .. ".")
  end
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

-- ---- Another list of tiers --------------------------------------------------------------------------------------

local four = {
  { name = "Copper", adds = "A heart." }, { name = "Silver", adds = "A banner." },
  { name = "Gold", adds = "A gold edge." }, { name = "Platinum", adds = "Everything else." },
}

t.test("the panels go by a list of tiers of another length, with its own names, heart and gold line", function()
  local parts = t.copy(fixtures["Char.Flair"].parts, {})
  for part, values in pairs(parts) do
    parts[part] = {}
    for value, tier in pairs(values) do
      parts[part][value] = math.min(tier, 4)
    end
  end
  for _, size in ipairs({ { 1440, 900 }, { 1000, 700 }, { 800, 600 } }) do
    local note = size[1] .. "x" .. size[2]
    local m = window(flair({ tier = 3, shown = 1, parts = parts }), { width = size[1], height = size[2] })
    StickMUD.state.flair.tiers, StickMUD.state.flair.marks = four, { heart = 1, line = 3 }
    StickMUD.panels.refresh("flair")
    m.advance(0)
    t.eq(m.debug, {}, note)
    t.eq(StickMUD.panels.defs.flair:note(), "Gold, thank you", note)
    t.has(says(m, page .. "crest_tag"), "Platinum", note)
    t.has(piece(m, "sm_panel_flair_look_edge").style, "double ", note)
    StickMUD.panels.open("support")
    m.advance(0)
    t.eq(m.debug, {}, note)
    local shown = {}
    for _, widget in ipairs(m.widgets()) do
      if widget.visible and widget.name:find("sm_panel_support", 1, true) then
        shown[#shown + 1] = plain(widget.text or "")
      end
    end
    local all = table.concat(shown, " ")
    t.has(all, "Your tier is Gold.", note)
    t.has(all, "Platinum", note)
    t.ok(not all:find("Fabled", 1, true), note)
  end
end)
