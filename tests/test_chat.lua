local t = require("harness")
local fixtures = require("fixtures")

local fonts = { "Bitstream Vera Sans Mono", "CommitMono" }

local function stand(id, title)
  StickMUD.panels.register({
    id = id, title = title, icon = id, topics = {},
    build = function(self, box) StickMUD.parts.label(box, "said", { 0, 0, "100%", 30 }, "text") end,
    draw = function() end,
  })
end

local function channels(...)
  local made = {}
  for _, name in ipairs({ ... }) do
    made[#made + 1] = { name = name, caption = "Channel for " .. name, command = name }
  end
  made[#made + 1] = { name = "info", caption = "Information channel (listen only)", command = "info" }
  return made
end

local function login(m, guild)
  m.receive("Char.Name", { name = "Tamarindo", fullname = "Tamarindo the Wary" })
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { name = "Tamarindo", class = guild or "druid" }))
  m.receive("Comm.Channel.List", channels("chat", "newbie", "druid", "mage"))
  m.advance(0)
end

local function window(options)
  options = options or {}
  options.fonts = fonts
  local m = t.mudlet(options)
  stand("bag", "Bag")
  m.start()
  login(m)
  return m
end

local function say(m, channel, talker, text)
  m.receive("Comm.Channel.Text", { channel = channel, talker = talker, text = text })
end

-- One line, and the drawing it causes.
local function hear(m, channel, talker, text)
  say(m, channel, talker, text)
  m.advance(0)
end

local function chatted(m, count)
  for i = 1, count do
    say(m, "chat", "jord", "{CHAT} Jord: number " .. i .. ".")
  end
  m.advance(0)
end

local function visible(m, name)
  local widget = m.widget(name)
  return widget ~= nil and widget.visible
end

local function open(m, tab)
  m.click("sm_sideBottom_tab_" .. tab)
  m.advance(0)
end

local function badge(m, name)
  local widget = m.widget("sm_" .. name .. "_badge")
  return widget and widget.visible and widget.text:match(">([%d+]+)<") or nil
end

-- What a tab counts, also one that has no room in the row.
local function counted(tab)
  for _, one in ipairs((StickMUD.panels.defs.chat:tabs())) do
    if one.id == tab then
      return one.badge
    end
  end
end

local function said(m, tab)
  return m.widget("sm_chat_" .. (tab or "all")).text
end

-- The pieces that were written to a tab, by their words.
local function piece(m, words, tab)
  for _, echo in ipairs(m.widget("sm_chat_" .. (tab or "all")).echoes) do
    if echo.plain == words then
      return echo
    end
  end
end

local function color(token)
  return { StickMUD.theme.numbers(StickMUD.theme.color(token)) }
end

local function rgb(echo)
  return { echo.color[1], echo.color[2], echo.color[3] }
end

local function option(m, words)
  m.click("sm_sideBottom_menu")
  for _, widget in ipairs(m.widgets()) do
    if widget.name:find("^sm_popup_item") and widget.kind == "label" and widget.text:find(words, 1, true) then
      m.click(widget.name)
      m.advance(0)
      return true
    end
  end
  error("the menu does not offer " .. words)
end

local function textSize(size)
  local sizes = StickMUD.settings.get("textSize")
  sizes.chat = size
  StickMUD.settings.set("textSize", sizes)
end

local function times(on)
  local chat = StickMUD.settings.get("chat")
  chat.times = on
  StickMUD.settings.set("chat", chat)
end

-- ---- The tabs -----------------------------------------------------------------------------------------------

local function shownTabs()
  local list, front = StickMUD.panels.defs.chat:tabs()
  local ids = {}
  for i, tab in ipairs(list) do
    ids[i] = tab.id
  end
  return ids, front
end

t.test("the tabs are All, Guild, Clan, Tells and Local, with Party while in one", function()
  local m = window()
  t.eq(shownTabs(), { "all", "guild", "clan", "tells", "local" })
  m.receive("Group", fixtures["Group"])
  t.eq(shownTabs(), { "all", "guild", "clan", "tells", "local", "party" })
  m.receive("Group", "")
  t.eq(shownTabs(), { "all", "guild", "clan", "tells", "local" })
end)

t.test("without a guild there is no Guild tab", function()
  local m = t.mudlet{ fonts = fonts }
  m.start()
  login(m, "Adventurer")
  t.eq(shownTabs(), { "all", "clan", "tells", "local" })
end)

t.test("each tab holds its own lines", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  hear(m, "Tell", 0, "Rowena tells you: meet me")
  t.has(said(m), "hello")
  t.has(said(m), "meet me")
  open(m, "tells")
  t.ok(visible(m, "sm_chat_tells") and not visible(m, "sm_chat_all"))
  t.has(said(m, "tells"), "meet me")
  t.ok(not said(m, "tells"):find("hello"))
end)

t.test("a line on a tab that is not in front counts there until the tab is opened", function()
  local m = window()
  hear(m, "Tell", 0, "Rowena tells you: one")
  hear(m, "Tell", 0, "Rowena tells you: two")
  t.eq(badge(m, "sideBottom_tab_tells"), "2")
  t.eq(badge(m, "sideBottom_tab_all"), nil)
  open(m, "tells")
  t.eq(badge(m, "sideBottom_tab_tells"), nil)
  hear(m, "Tell", 0, "Rowena tells you: three")
  t.eq(badge(m, "sideBottom_tab_tells"), nil)
  open(m, "all")
  t.eq(badge(m, "sideBottom_tab_tells"), nil, "it was read")
end)

t.test("All counts what the player has not read in another tab", function()
  local m = window()
  open(m, "tells")
  hear(m, "Tell", 0, "Rowena tells you: one")
  t.eq(badge(m, "sideBottom_tab_all"), nil)
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  t.eq(badge(m, "sideBottom_tab_all"), "1")
end)

t.test("the player's own lines are no news", function()
  local m = window()
  m.receive("Group", fixtures["Group"])
  hear(m, "druid", "tamarindo", "[Druid Tamarindo] good evening")
  hear(m, "Tell", 0, "You tell Rowena: on my way")
  hear(m, "Local", 0, "You say: hello there")
  hear(m, "Party", "", "[Party: Tamarindo] ready")
  hear(m, "Party", "", "[Party] Tamarindo waves")
  for _, tab in ipairs({ "guild", "tells", "local", "party" }) do
    t.eq(counted(tab), 0, tab)
  end
  hear(m, "druid", "rina", "[Druid Rina] Tamarindo! hello")
  hear(m, "Party", "", "[Party: Rina] Tamarindo waves too")
  t.eq(counted("guild"), 1)
  t.eq(counted("party"), 1)
end)

local function behindBag(m)
  StickMUD.panels.move("bag", "sideBottom")
  m.advance(0)
end

t.test("behind another panel the Chat tab counts each new line once", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: seen")
  behindBag(m)
  t.eq(badge(m, "sideBottom_tab_chat"), nil)
  hear(m, "Tell", 0, "Rowena tells you: one")
  hear(m, "druid", "rina", "[Druid Rina] two")
  hear(m, "chat", "tamarindo", "{CHAT} Tamarindo: mine")
  t.eq(badge(m, "sideBottom_tab_chat"), "2")
  t.ok(StickMUD.panels.isNew("chat"))
  open(m, "chat")
  t.eq(badge(m, "sideBottom_tab_chat"), nil)
  t.eq(badge(m, "sideBottom_own_tab_tells"), "1", "it was read in All only")
  t.ok(not StickMUD.panels.isNew("chat"))
end)

t.test("what was seen beside another tab does not count again behind another panel", function()
  local m = window()
  open(m, "tells")
  hear(m, "chat", "jord", "{CHAT} Jord: the badge of All tells of it")
  t.eq(badge(m, "sideBottom_tab_all"), "1")
  behindBag(m)
  hear(m, "Tell", 0, "Rowena tells you: one")
  t.eq(badge(m, "sideBottom_tab_chat"), "1")
  t.eq(counted("tells"), nil, "the tab in front has no badge")
end)

t.test("only what another player wrote marks the hidden panel", function()
  local m = window()
  behindBag(m)
  hear(m, "chat", "tamarindo", "{CHAT} Tamarindo: mine")
  m.receive("Group", fixtures["Group"])
  times(true)
  m.advance(1)
  t.ok(not StickMUD.panels.isNew("chat"))
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  t.ok(StickMUD.panels.isNew("chat"))
end)

t.test("a line that is written again is not new again", function()
  local m = window()
  hear(m, "Tell", 0, "Rowena tells you: one")
  open(m, "tells")
  open(m, "all")
  times(true)
  StickMUD.theme.set{ mode = "day" }
  m.advance(1)
  t.eq(badge(m, "sideBottom_tab_tells"), nil)
  t.eq(badge(m, "sideBottom_tab_all"), nil)
  t.ok(not StickMUD.panels.isNew("chat"))
end)

t.test("the tab in front is remembered", function()
  local m = window()
  open(m, "tells")
  t.eq(StickMUD.settings.get("chat").tab, "tells")
  StickMUD.settings.flush()
  m = t.mudlet{ files = m.files, fonts = fonts }
  m.start()
  login(m)
  local _, front = shownTabs()
  t.eq(front, "tells")
end)

t.test("when the party ends All comes to front, and the next party has its tab in front again", function()
  local m = window()
  m.receive("Group", fixtures["Group"])
  m.advance(0)
  open(m, "party")
  hear(m, "Party", "", "[Party: Rina] ready?")
  t.ok(visible(m, "sm_chat_party"))
  m.receive("Group", "")
  m.advance(0)
  t.ok(visible(m, "sm_chat_all") and not visible(m, "sm_chat_party"))
  t.eq(StickMUD.settings.get("chat").tab, "party")
  m.receive("Group", fixtures["Group"])
  m.advance(0)
  t.ok(visible(m, "sm_chat_party"))
end)

t.test("an empty tab says what will be there", function()
  local m = window()
  local empty = "sm_panel_chat_empty"
  t.has(m.widget(empty).text, "Nobody has said anything yet.")
  open(m, "tells")
  t.has(m.widget(empty).text, "tell")
  t.ok(visible(m, empty))
  hear(m, "Tell", 0, "Rowena tells you: one")
  t.ok(not visible(m, empty) and visible(m, "sm_chat_tells"))
end)

t.test("another character starts with an empty chat", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  hear(m, "Tell", 0, "Rowena tells you: one")
  m.receive("Char.Name", { name = "Copilot", fullname = "Copilot" })
  m.advance(0)
  t.ok(visible(m, "sm_panel_chat_empty") and not visible(m, "sm_chat_all"))
  t.eq(badge(m, "sideBottom_tab_tells"), nil)
  hear(m, "chat", "mira", "{CHAT} Mira: two minutes")
  t.ok(not said(m):find("hello"))
end)

-- ---- What a line looks like -----------------------------------------------------------------------------------

t.test("what somebody wrote is on screen as they wrote it", function()
  local m = window()
  for _, words in ipairs({
    "<b>hi</b> <red>x &amp;", "<255,0,0>red<r> <#ff0000>hex", "|cff0000pipe #r #ff0000", "%d %s %1 \\n [[x]] ]]",
    "[link](https://example.com) **bold** `code`", "\"quoted\" 'single' \\back\\", "naïve à 日本 🐉 ♥",
    "type !osc8-docs now", ":::<<<>>>{}[]()", "   spaces   ", "reply",
  }) do
    local text = "{CHAT} Jord: " .. words
    hear(m, "chat", "jord", text)
    local lines = said(m)
    t.eq(lines:sub(-#(text .. "  reply\n")), text .. "  reply\n")
    hear(m, "Tell", 0, "Rowena tells you: " .. words)
    lines = said(m)
    t.eq(lines:sub(-#words - 1), words .. "\n")
  end
  for _, echo in ipairs(m.widget("sm_chat_all").echoes) do
    t.ok(echo.how == "echo" or echo.how == "echoLink", echo.how)
  end
end)

local function opened()
  local names = {}
  StickMUD.card.open = function(name) names[#names + 1] = name end
  return names
end

t.test("the name in a line opens the card, whatever is in the name", function()
  local m = window()
  local names = opened()
  hear(m, "chat", "jord", "{CHAT} Jord: hello, Jord here")
  m.link("sm_chat_all", "Jord")
  hear(m, "chat", "O'Neil]]", "{CHAT} O'Neil]]: hello")
  m.link("sm_chat_all", "O'Neil]]")
  hear(m, "chat", 'the "Boss" %d', '{CHAT} The "Boss" %d: hello')
  m.link("sm_chat_all", 'The "Boss" %d')
  t.eq(names, { "Jord", "O'Neil]]", 'The "Boss" %d' })
end)

t.test("a name is the speaker's, not a piece of the channel's or of what is said", function()
  local m = window()
  hear(m, "druid", "dru", "[Druid Dru] hello")
  t.eq(piece(m, "Dru").command ~= nil, true)
  t.eq(piece(m, "[Druid ").command, nil)
  hear(m, "chat", "zyr", "{CHAT} Someone: is Zyr here?")
  t.eq(piece(m, "Zyr"), nil)
  t.has(said(m), "{CHAT} Someone: is Zyr here?  reply\n")
end)

t.test("a tell has no links", function()
  local m = window()
  hear(m, "Tell", 0, "Rowena tells you: meet me")
  for _, echo in ipairs(m.widget("sm_chat_all").echoes) do
    t.eq(echo.command, nil, echo.plain)
  end
end)

t.test("each kind of line has its color, the name and the words are ink", function()
  local m = window()
  m.receive("Group", fixtures["Group"])
  hear(m, "chat", "jord", "{CHAT} Jord: one")
  hear(m, "newbie", "tam", "[Newbie Tam] two")
  hear(m, "druid", "rina", "[Druid Rina] three")
  hear(m, "&owls", "mira", "[Owls] Mira: four")
  hear(m, "Party", "", "[Party: Orin] five")
  hear(m, "Tell", 0, "Rowena tells you: six")
  hear(m, "Local", 0, "Silas says: seven")
  for words, token in pairs({
    ["{CHAT} "] = "or_tint", ["[Newbie "] = "or_tint", ["[Druid "] = "spirit_tint", ["[Owls] "] = "earth_tint",
    ["[Party: Orin]"] = "earth_tint", ["Rowena tells you:"] = "water_tint", ["Silas says: seven"] = "ink",
    [": one"] = "ink", [" two"] = "ink", [" six"] = "ink", ["Jord"] = "ink", ["reply"] = "dim",
  }) do
    local echo = piece(m, words) or error("nothing says '" .. words .. "'")
    t.eq(rgb(echo), color(token), words)
    t.eq(echo.bold == true, words == "Jord", words)
  end
end)

t.test("with times on each line begins with its time, and the tab is written again", function()
  local m = window()
  chatted(m, 2)
  m.advance(60)
  local first = os.date("%H:%M", 1700000000)
  option(m, "Show times")
  t.eq(StickMUD.settings.get("chat").times, true)
  t.eq(said(m), first .. " {CHAT} Jord: number 1.  reply\n" .. first .. " {CHAT} Jord: number 2.  reply\n")
  t.eq(rgb(piece(m, first .. " ")), color("dim"))
  hear(m, "chat", "jord", "{CHAT} Jord: now")
  t.has(said(m), "\n" .. os.date("%H:%M", 1700000060) .. " {CHAT} Jord: now")
  option(m, "Hide times")
  t.ok(not said(m):find(first, 1, true))
end)

-- ---- Reply ----------------------------------------------------------------------------------------------------

t.test("reply puts the channel's command on the command line", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  m.link("sm_chat_all", "reply")
  t.eq(getCmdLine(), "chat ")
  t.eq(m.sent, {})
end)

t.test("reply keeps what the player has typed", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  for typed, after in pairs({
    ["hello yourself"] = "chat hello yourself", ["chat hello"] = "chat hello", ["chat"] = "chat ",
    ["chatter"] = "chat chatter", ["chat "] = "chat ",
  }) do
    StickMUD.chat.put = nil
    printCmdLine(typed)
    m.link("sm_chat_all", "reply")
    t.eq(getCmdLine(), after)
  end
end)

t.test("reply on another channel takes the place of the command it put there before", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  m.link("sm_chat_all", "reply")
  printCmdLine("chat the shop is east")
  hear(m, "newbie", "tam", "[Newbie Tam] how do I sell?")
  m.link("sm_chat_all", "reply")
  t.eq(getCmdLine(), "newbie the shop is east")
end)

-- Mudlet leaves a command that was sent on the line, selected, so that the next letter replaces it.
t.test("a command that was sent already is not taken for typed text", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  for _, text in ipairs({ "north", "chat good evening", "north;;east" }) do
    m.enter("main", text)
    command = text:match("[^;]+$")
    t.eq(getCmdLine(), text)
    m.link("sm_chat_all", "reply")
    t.eq(getCmdLine(), "chat ", text)
  end
  m.enter("main", "north")
  printCmdLine("say north")
  m.link("sm_chat_all", "reply")
  t.eq(getCmdLine(), "chat say north")
end)

t.test("there is no reply to a channel that only talks to the player", function()
  local m = window()
  hear(m, "info", "jord", "[Info]: Jord enters StickMUD.")
  t.eq(said(m), "[Info]: Jord enters StickMUD.\n")
  t.ok(piece(m, "Jord").command, "the name is a link all the same")
end)

-- ---- Writing again --------------------------------------------------------------------------------------------

t.test("a new line is added, and nothing is written again for it", function()
  local m = window()
  chatted(m, 3)
  local cleared = m.calls.clearWindow or 0
  local echoes = #m.widget("sm_chat_all").echoes
  chatted(m, 50)
  t.eq(m.calls.clearWindow or 0, cleared)
  t.eq(#m.widget("sm_chat_all").echoes, echoes / 3 * 53)
  StickMUD.panels.refresh("chat")
  m.advance(0)
  t.eq(#m.widget("sm_chat_all").echoes, echoes / 3 * 53, "nothing new")
end)

t.test("a new text size reaches every tab", function()
  local m = window()
  hear(m, "Tell", 0, "Rowena tells you: one")
  open(m, "tells")
  textSize(12)
  m.advance(1)
  t.eq(m.widget("sm_chat_tells").fontSize, 12)
  open(m, "all")
  t.eq(m.widget("sm_chat_all").fontSize, 12)
  t.eq(m.widget("sm_chat_all").font, "CommitMono")
end)

t.test("the wrap follows the width and the text size, and leaves room for the scroll bar", function()
  local m = window()
  chatted(m, 1)
  for _, size in ipairs({ 10, 14, 20 }) do
    textSize(size)
    m.advance(1)
    local widget = m.widget("sm_chat_all")
    local room = widget.w - 16
    local wide = calcFontSize("sm_chat_all")
    t.ok(widget.wrap * wide <= room and (widget.wrap + 1) * wide > room, size)
  end
end)

t.test("the front tab is written again once a drag has ended, not at every step", function()
  local m = window()
  chatted(m, 3)
  local cleared = m.calls.clearWindow
  for step = 1, 20 do
    m.resize(1440 - step * 15, 900)
    m.advance(0.05)
    if step % 5 == 0 then
      hear(m, "chat", "jord", "{CHAT} Jord: during it")
    end
  end
  t.eq(m.calls.clearWindow, cleared)
  t.ok(m.widget("sm_chat_all").w < 389, "the box follows at once")
  m.advance(0.5)
  t.eq(m.calls.clearWindow, cleared + 1)
  m.advance(5)
  t.eq(m.calls.clearWindow, cleared + 1)
end)

t.test("a tab opened after a new width is written for that width at once", function()
  local m = window()
  chatted(m, 3)
  hear(m, "Tell", 0, "Rowena tells you: one")
  open(m, "tells")
  m.resize(1140, 900)
  m.advance(1)
  local cleared = m.calls.clearWindow
  open(m, "all")
  t.eq(m.calls.clearWindow, cleared + 1)
  m.advance(1)
  t.eq(m.calls.clearWindow, cleared + 1)
end)

t.test("a menu that is open stays above a tab's first line", function()
  local m = window()
  m.click("sm_sideBottom_menu")
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  t.ok(m.widget("sm_popup_item1").z > m.widget("sm_chat_all").z, "it is under the console")
  m.click("sm_popup_item1")
  m.advance(0)
  t.eq(StickMUD.settings.get("chat").times, true)
end)

t.test("a new console asks for the look of its scroll bar", function()
  local m = window()
  local there = false
  local set = setProfileStyleSheet
  setProfileStyleSheet = function(css)
    there = there or m.widget("sm_chat_all") ~= nil
    return set(css)
  end
  chatted(m, 1)
  t.ok(there)
end)

t.test("the second row of a line is set in", function()
  local m = window()
  chatted(m, 1)
  t.eq(m.widget("sm_chat_all").indent, 2)
end)

t.test("lines that arrive do not put off the writing after a new size", function()
  local m = window()
  chatted(m, 3)
  local cleared = m.calls.clearWindow
  textSize(18)
  for _ = 1, 10 do
    m.advance(0.1)
    hear(m, "chat", "jord", "{CHAT} Jord: busy")
  end
  t.eq(m.calls.clearWindow, cleared + 1)
end)

t.test("day and night change the background and all colors", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  hear(m, "Tell", 0, "Rowena tells you: one")
  open(m, "tells")
  open(m, "all")
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  local function dayIn(tab, words)
    local back = m.widget("sm_chat_" .. tab).background
    t.eq({ back[1], back[2], back[3] }, color("field"), tab)
    back = m.widget("sm_chat_" .. tab).bgColor
    t.eq({ back[1], back[2], back[3] }, color("field"), tab)
    t.eq(rgb(piece(m, words, tab)), color("water_tint"), tab)
  end
  dayIn("all", "Rowena tells you:")
  open(m, "tells")
  dayIn("tells", "Rowena tells you:")
end)

t.test("writing again stops at the newest 200 lines", function()
  local m = window()
  chatted(m, 260)
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  t.eq(select(2, said(m):gsub("\n", "")), 200)
  t.ok(said(m):find("number 61.", 1, true) and not said(m):find("number 60.", 1, true))
  t.has(said(m), "number 260.")
  open(m, "tells")
  chatted(m, 240)
  open(m, "all")
  t.eq(select(2, said(m):gsub("\n", "")), 200, "more than that came in the meantime")
end)

t.test("the console does not grow for ever", function()
  local m = window()
  for _ = 1, 25 do
    chatted(m, 100)
  end
  t.ok(getLineCount("sm_chat_all") <= 2000, getLineCount("sm_chat_all"))
end)

-- ---- Older lines ----------------------------------------------------------------------------------------------

-- The line at the lower end of what is in view, when each line fills as many rows as this.
local function lastSeen(rows)
  return math.ceil(getScroll("sm_chat_all") / rows)
end

t.test("a player who reads older lines keeps the place when new ones arrive", function()
  local m = window()
  chatted(m, 100)
  scrollTo("sm_chat_all", 40)
  chatted(m, 20)
  t.eq(getScroll("sm_chat_all"), 40)
end)

t.test("a player who reads older lines keeps the place when all is written again", function()
  local m = window()
  chatted(m, 100)
  t.eq(getLineCount("sm_chat_all"), 100)
  scrollTo("sm_chat_all", 40)
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  t.eq(lastSeen(1), 40)
  textSize(24)
  m.advance(1)
  t.eq(getLineCount("sm_chat_all"), 200, "a line fills two rows now")
  t.eq(lastSeen(2), 40)
end)

t.test("a place among the oldest lines is kept too", function()
  local m = window()
  for _ = 1, 9 do
    chatted(m, 50)
  end
  scrollTo("sm_chat_all", 60)
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  local row = getScroll("sm_chat_all")
  local lines = {}
  for line in said(m):gmatch("[^\n]+") do
    lines[#lines + 1] = line
  end
  t.eq(StickMUD.state.chat.all[60].text, "{CHAT} Jord: number 10.")
  t.has(lines[row], "number 10.")
  t.eq(#lines, 450)
end)

t.test("the place is kept after Mudlet let go of the oldest rows", function()
  local m = window()
  for _ = 1, 21 do
    chatted(m, 100)
  end
  scrollTo("sm_chat_all", getLineCount("sm_chat_all") - 30)
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  t.eq(getLineCount("sm_chat_all") - getScroll("sm_chat_all"), 30)
end)

t.test("a player at the end stays at the end", function()
  local m = window()
  chatted(m, 100)
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  chatted(m, 10)
  t.eq(getScroll("sm_chat_all"), getLineCount("sm_chat_all"))
end)

-- ---- The rest -------------------------------------------------------------------------------------------------

t.test("chat goes on after a second start, and nothing is left after a stop", function()
  local m = window()
  hear(m, "Tell", 0, "Rowena tells you: one")
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  m.loadScripts()
  stand("bag", "Bag")
  m.start()
  login(m)
  t.has(said(m), "hello")
  t.eq(badge(m, "sideBottom_tab_tells"), "1")
  textSize(18)
  m.advance(0)
  StickMUD.app.stop()
  t.eq(m.timerCount(), 0)
  t.eq(m.widget("sm_chat_all"), nil)
end)
