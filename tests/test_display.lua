local t = require("harness")
local json = require("json")

local page = "sm_panel_display_"

-- What the game really sent to a new character, a line each.
local function frame(name)
  local file = assert(io.open("tests/display/" .. name .. ".json", "rb"))
  local text = file:read("*a")
  file:close()
  return json.decode(text)
end

local function signIn(m, name)
  m.receive("Char.Name", { name = name, fullname = name })
  m.receive("Char.Display.Values", frame("values"))
  m.advance(0)
end

-- Rowena is signed in, and the panel is open with one of its tabs.
local function window(tab, options)
  local m = t.mudlet(options or { width = 1440, height = 900 })
  m.start()
  m.connect()
  signIn(m, "Rowena")
  m.enter("main", "gui colors")
  m.advance(0)
  m.receive("Char.Display.Catalog", frame("catalog"))
  m.advance(0)
  if tab then
    m.click("sm_drawer_own_tab_" .. tab)
    m.advance(0)
  end
  return m
end

local function update(m, body)
  m.receive("Char.Display.Update", body)
  m.advance(0)
end

local function press(m, name)
  m.click(page .. name)
  m.advance(0)
end

local function piece(m, name)
  local widget = m.widget(page .. name)
  return widget and widget.visible and widget or nil
end

local function says(m, name)
  local widget = piece(m, name)
  return widget and (widget.html:gsub("<br>", " "):gsub("<[^>]*>", ""):gsub("&#39;", "'")) or nil
end

-- What went to the game. What a player sees of it is sent without the backslash, and stopped.
local function commands(m)
  local made = {}
  while m.sent[1] do
    local one = table.remove(m.sent, 1)
    made[#made + 1] = one:match("^\\(.*)$") or error("sent without the backslash: " .. one)
  end
  return made
end

local function asked(m)
  local count = 0
  for _, one in ipairs(m.gmcpSent) do
    count = count + (one:find("^Char%.Display%.List") and 1 or 0)
  end
  return count
end

t.test("the long catalog is asked for when the panel opens, and once in a connection", function()
  local m = t.mudlet({ width = 1440, height = 900 })
  m.start()
  m.connect()
  signIn(m, "Rowena")
  t.eq(asked(m), 0)
  m.enter("main", "gui colors")
  m.advance(0)
  t.eq({ asked(m), says(m, "wait_page_wait") }, { 1, "Asking the game for its colors." })
  StickMUD.panels.refresh("display")
  m.advance(0)
  t.eq(asked(m), 1)
  m.receive("Char.Display.Catalog", frame("catalog"))
  m.advance(0)
  t.eq({ says(m, "wait_page_wait"), says(m, "messages_page_combat_title") }, { nil, "Combat" })
end)

t.test("before the game told of colors the panel says so and sends nothing", function()
  local m = t.mudlet({ width = 1440, height = 900 })
  m.start()
  m.connect()
  m.enter("main", "gui colors")
  m.advance(0)
  t.ok(piece(m, "wait_page_wait"))
  t.eq({ asked(m), commands(m), piece(m, "undo") }, { 0, {} })
end)

t.test("another character sees nothing of the first one's colors", function()
  local m = window()
  m.receive("Char.Name", { name = "Bob", fullname = "Bob" })
  m.advance(0)
  t.eq({ StickMUD.state.display, StickMUD.state.displayCatalog, piece(m, "messages_page") }, {})
  m.receive("Char.Display.Values", frame("values"))
  m.advance(0)
  t.eq(asked(m), 2)
end)

t.test("a name is drawn as its messages are", function()
  local m = window()
  local hitting = piece(m, "messages_page_combat_hitting_name").html
  t.has(hitting, "<b>")
  t.has(hitting, "color: #d70000;")
  t.has(piece(m, "messages_page_combat_death_name").html, "text-decoration: underline;")
  update(m, { messages = { hitting = "italic reverse gold b_navy" } })
  local changed = piece(m, "messages_page_combat_hitting_name").html
  -- Reversed, so the background is the color of the letters.
  t.has(changed, "<i>")
  t.has(changed, "color: #000080;")
  t.ok(not changed:find("<b>", 1, true))
end)

t.test("a title opens and closes its group", function()
  local m = window()
  t.eq({ piece(m, "messages_page_combat_hitting") ~= nil, piece(m, "messages_page_healing_heal_send") }, { true })
  press(m, "messages_page_combat_fold")
  press(m, "messages_page_healing_fold")
  t.eq({ piece(m, "messages_page_healing_heal_send") ~= nil, piece(m, "messages_page_combat_hitting") }, { true })
end)

t.test("a switch hides one message, and shows what the game says of it", function()
  local m = window()
  press(m, "messages_page_combat_hitting_gag_hide")
  t.eq(commands(m), { "gag hitting hide" })
  local function chosen()
    return piece(m, "messages_page_combat_hitting_gag_hide").style == StickMUD.theme.css("choice_on")
  end
  t.eq(chosen(), false)
  update(m, { gags = { hitting = 1 } })
  t.eq(chosen(), true)
  press(m, "undo")
  t.eq(commands(m), { "gag undo" })
end)

t.test("the gags of a group go together", function()
  local m = window("gags")
  t.eq(says(m, "gags_page_combat_all"), "Every message about a fight: 1 of 10 hidden or shortened.")
  press(m, "gags_page_combat_hide")
  press(m, "gags_page_combat_show")
  t.eq(commands(m), { "gag combat hide", "gag combat show" })
end)

t.test("a click on a message opens its page, where effects and colors are one press each", function()
  local m = window()
  press(m, "messages_page_combat_hitting")
  t.eq({ says(m, "edit_hitting_messages_page_now"), piece(m, "messages_page_combat_hitting") }, { "Now: bold crimson" })
  press(m, "edit_hitting_messages_page_effect_bold")
  press(m, "edit_hitting_messages_page_effect_italic")
  press(m, "edit_hitting_messages_page_color_gold")
  press(m, "edit_hitting_messages_page_color_none")
  press(m, "edit_hitting_messages_page_back_fold")
  press(m, "edit_hitting_messages_page_back_navy")
  press(m, "edit_hitting_messages_page_normal")
  t.eq(commands(m), { "colors message hitting to -b off", "colors message hitting to -i on",
    "colors message hitting to -c gold", "colors message hitting to -c delete", "colors message hitting to -bg navy",
    "colors message hitting to normal" })
  update(m, { messages = { hitting = "gold b_navy" } })
  t.eq(says(m, "edit_hitting_messages_page_now"), "Now: gold b_navy")
  t.has(piece(m, "edit_hitting_messages_page_sample").html, "color: #ffd700;")
  press(m, "undo")
  t.eq(commands(m), { "colors undo" })
  press(m, "back")
  t.eq({ piece(m, "edit_hitting_messages_page_now"), piece(m, "messages_page_combat_hitting") ~= nil }, { nil, true })
end)

t.test("a change for a whole group goes to all of it", function()
  local m = window()
  press(m, "messages_page_combat_all")
  t.has(says(m, "edit_all_combat_messages_page_now"), "goes to all of them.")
  press(m, "edit_all_combat_messages_page_color_orange")
  t.eq(commands(m), { "colors combat to -c orange" })
end)

t.test("a link has a line of its own color, and kinds of underline", function()
  local m = window("links")
  press(m, "links_page_links_focus")
  t.eq(says(m, "edit_focus_links_page_now"),
    "Now: bold, dotted underline, color #66ccff, line color #66ccff")
  t.has(says(m, "edit_focus_links_page_lines"), "Here a line is always plain")
  press(m, "edit_focus_links_page_line_fold")
  press(m, "edit_focus_links_page_line_gold")
  t.eq(commands(m), { "colors link focus to -d gold" })
end)

-- One channel's brackets on their own page, or those of all channels.
local function brackets(channels, one)
  local m = window("channels")
  press(m, "channels_page_channels brackets_fold")
  update(m, { channels = channels })
  press(m, "channels_page_channels brackets_" .. (one and one .. "_brackets" or "all"))
  return m, "edit_" .. (one and one .. "_brackets" or "all_channels_brackets") .. "_channels_page_"
end

t.test("brackets that are normal have the look of their channel", function()
  local m = window("channels")
  press(m, "channels_page_channels brackets_fold")
  local name = "channels_page_channels brackets_chat_brackets"
  t.has(piece(m, name .. "_name").html, "color: #ffd700;")
  t.has(piece(m, name .. "_name").html, "<b>")
  update(m, { channels = { chat = "italic teal" } })
  t.has(piece(m, name .. "_name").html, "color: #008080;")
  t.has(piece(m, name .. "_name").html, "<i>")
  update(m, { channels = { ["chat brackets"] = "crimson" } })
  t.has(piece(m, name .. "_name").html, "color: #d70000;")
  update(m, { channels = { ["chat brackets"] = "plain" } })
  t.ok(not piece(m, name .. "_name").html:find("color: #008080;", 1, true))
  t.ok(not piece(m, name .. "_name").html:find("<i>", 1, true))
end)

t.test("the page of normal brackets has the channel's effects and color as the ones in use", function()
  local m, at = brackets({ chat = "bold gold" }, "chat")
  t.eq({ says(m, at .. "now"), says(m, at .. "color_title"), says(m, at .. "normal") },
    { "Now: the channel's color", "Text color: gold", "The channel's own color" })
  press(m, at .. "effect_bold")
  press(m, at .. "effect_italic")
  press(m, at .. "color_teal")
  press(m, at .. "normal")
  t.eq(commands(m), { "colors channel chat brackets to -b off", "colors channel chat brackets to -i on",
    "colors channel chat brackets to -c teal", "colors channel chat brackets to normal" })
end)

t.test("plain brackets have neither color nor effect, whatever the channel has", function()
  local m, at = brackets({ chat = "bold gold", ["chat brackets"] = "plain" }, "chat")
  t.eq({ says(m, at .. "now"), says(m, at .. "color_title") }, { "Now: no color or effects", "Text color: none" })
  t.eq(StickMUD.display.look("channels", "chat brackets"), { effects = {} })
  press(m, at .. "effect_bold")
  t.eq(commands(m), { "colors channel chat brackets to -b on" })
end)

t.test("all brackets are mixed when their channels are", function()
  local m, at = brackets({ chat = "bold gold" })
  t.eq({ says(m, at .. "color_title"), says(m, at .. "normal") },
    { "Text color: mixed", "The channel's own color" })
  press(m, at .. "color_teal")
  t.eq(commands(m), { "colors channels brackets to -c teal" })
end)

t.test("the button of a channel itself takes off its color", function()
  local m = window("channels")
  press(m, "channels_page_channels_chat")
  t.eq(says(m, "edit_chat_channels_page_normal"), "No color or effects")
end)

t.test("links that Mudlet reports late get their settings", function()
  local m = window("links")
  local catalog, values = frame("catalog"), frame("values")
  local groups = {}
  for _, group in ipairs(catalog.groups) do
    groups[#groups + 1] = group.tab ~= "links" and group or nil
  end
  catalog.groups, values.links = groups, {}
  m.receive("Char.Display.Catalog", catalog)
  m.receive("Char.Display.Values", values)
  m.advance(0)
  t.eq(piece(m, "links_page_links_focus"), nil)
  t.has(says(m, "links_page_none"), "Mudlet did not say that it shows links")
  m.receive("Char.Display.Catalog", frame("catalog"))
  m.receive("Char.Display.Values", frame("values"))
  m.advance(0)
  t.ok(piece(m, "links_page_links_focus"))
  t.eq(asked(m), 1)
end)

t.test("a heading takes a whole setting, so a change sends along what it has", function()
  local m = window("styles")
  press(m, "styles_page_styles_heading1")
  press(m, "edit_heading1_styles_page_effect_bold")
  t.eq(commands(m), { "colors style heading 1 to bold" })
  update(m, { styles = { heading1 = "bold gold" } })
  m.advance(5)
  press(m, "edit_heading1_styles_page_effect_underline")
  press(m, "edit_heading1_styles_page_color_none")
  press(m, "edit_heading1_styles_page_normal")
  t.eq(commands(m), { "colors style heading 1 to bold underline gold",
    "colors style heading 1 to bold underline", "colors style heading 1 to default" })
end)

t.test("a heading keeps each of two quick changes, and an undo forgets them", function()
  local m = window("styles")
  update(m, { styles = { heading1 = "default" } })
  press(m, "styles_page_styles_heading1")
  press(m, "edit_heading1_styles_page_color_gold")
  press(m, "edit_heading1_styles_page_effect_italic")
  update(m, { styles = { heading1 = "gold" } })
  press(m, "edit_heading1_styles_page_effect_bold")
  t.eq(commands(m), { "colors style heading 1 to gold", "colors style heading 1 to italic gold",
    "colors style heading 1 to bold italic gold" })
  press(m, "undo")
  update(m, { styles = { heading1 = "italic" } })
  press(m, "edit_heading1_styles_page_effect_bold")
  t.eq(commands(m), { "colors undo", "colors style heading 1 to bold italic" })
end)

t.test("in a narrow panel all that takes a press is large enough for a finger", function()
  local m = window(nil, { width = 420, height = 800 })
  StickMUD.panels.defs.display.w = 320
  StickMUD.panels.defs.display:draw()
  local small = {}
  for _, name in ipairs({ "undo", "messages_page_combat_fold", "messages_page_combat_all",
    "messages_page_combat_hitting", "messages_page_combat_hitting_gag_hide" }) do
    if piece(m, name).h < 44 then
      small[#small + 1] = name .. " " .. piece(m, name).h
    end
  end
  local display = StickMUD.panels.defs.display
  display:pickTab("gags")
  display:draw()
  small[#small + 1] = piece(m, "gags_page_combat_hide").h < 44 and "Hide all" or nil
  display:pickTab("links")
  display.editing = { tab = "links", group = "links", item = "focus" }
  display:draw()
  local kinds = 0
  for _, widget in ipairs(m.widgets()) do
    if widget.name:find("edit_focus_links_page_effect_underline_%d+_%d+$") then
      kinds = kinds + 1
      small[#small + 1] = widget.h < 44 and widget.name or nil
    end
  end
  t.ok(kinds > 0)
  t.eq(small, {})
end)

t.test("a catalog with things that are not as they should be sends none of them to the game", function()
  local m = t.mudlet()
  StickMUD.state.start()
  m.receive("Char.Display.Values", { messages = 5, gags = { hitting = 1 } })
  m.receive("Char.Display.Catalog", {
    colors = { { name = "gold", hex = "url(x)" }, { name = "red", hex = "#FF0000" }, 7 },
    effects = { { name = "bold", flag = "; quit" } },
    groups = { { tab = "messages", id = "a", items = { { id = "x", command = "say hi; quit" },
      { id = "y", command = "colors message y" } } }, { tab = "gags", id = "b" } },
  })
  local catalog = StickMUD.state.displayCatalog
  t.eq({ StickMUD.state.display.messages, catalog.colors, catalog.hex, catalog.effects, #catalog.groups,
    #catalog.groups[1].items, catalog.groups[1].items[1].id }, { {}, { "red" }, { red = "#ff0000" }, {}, 1, 1, "y" })
end)

t.test("Settings leads to it once the game told of colors", function()
  local m = t.mudlet({ width = 1440, height = 900 })
  m.start()
  m.connect()
  m.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  StickMUD.panels.open("settings")
  m.advance(0)
  local button = "sm_panel_settings_layout_page_display"
  t.eq(m.widget(button), nil)
  m.receive("Char.Display.Values", frame("values"))
  m.advance(0)
  m.click(button)
  m.advance(0)
  t.ok(StickMUD.panels.isVisible("display"))
end)

t.test("the paint of a tag, and its pieces", function()
  window()
  local display = StickMUD.display
  local function paint(before, setting, colors)
    return display.tagPaint({ setting = setting, colors = colors, tag = { before = before, after = "" } })
  end
  local usual = paint("{Chat} ", "chat")
  t.eq({ usual.words, usual.signs }, { "#ffd700", "#ffd700" })
  t.eq(display.pieces("{Chat} ", usual.pattern),
    { { text = "{", sign = true }, { text = "Chat" }, { text = "}", sign = true }, { text = " " } })
  local plain = paint("Chat, ", "chat")
  t.eq({ plain.words, plain.signs }, { "#ffd700", false })
  t.eq(display.pieces("Chat, ", plain.pattern), { { text = "Chat" }, { text = ", ", sign = true } })
  t.eq(display.pieces("", usual.pattern), {})
  t.eq(paint("{Chat} "), nil)
  t.eq(paint("{Chat} ", nil, { words = "#ff8787", signs = false }).words, "#ff8787", "the colors that a line kept")
end)
