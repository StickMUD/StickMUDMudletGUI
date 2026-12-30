local t = require("harness")
local fixtures = require("fixtures")
local json = require("json")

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

local function say(m, channel, talker, text, tag)
  m.receive("Comm.Channel.Text", { channel = channel, talker = talker, text = text, tag = tag })
end

-- One line, and the drawing it causes.
local function hear(m, channel, talker, text, tag)
  say(m, channel, talker, text, tag)
  m.advance(0)
end

-- The same from a game that says how to answer a line.
local function hearId(m, id, channel, talker, text, tag)
  m.receive("Comm.Channel.Text", { channel = channel, talker = talker, text = text, reply_id = id, tag = tag })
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

local function hasColor(echo, token)
  return table.concat(rgb(echo), ",") == table.concat(color(token), ",")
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
  hear(m, "druid", "tamarindo", "{Druid} Tamarindo: good evening")
  hear(m, "Tell", 0, "You tell Rowena: on my way")
  hear(m, "Local", 0, "You say: hello there")
  hear(m, "Party", "", "[Party: Tamarindo] ready")
  hear(m, "Party", "", "[Party] Tamarindo waves")
  for _, tab in ipairs({ "guild", "tells", "local", "party" }) do
    t.eq(counted(tab), 0, tab)
  end
  hear(m, "druid", "rina", "{Druid} Rina: Tamarindo! hello")
  hear(m, "Party", "", "[Party: Rina] Tamarindo waves too")
  t.eq(counted("guild"), 1)
  t.eq(counted("party"), 1)
end)

t.test("what the player does without a word of speech is no news either", function()
  local m = window()
  open(m, "clan")
  local function news(channel, talker, text, tag)
    local before = counted("all")
    hear(m, channel, talker, text, tag)
    return counted("all") - before
  end
  for _, one in ipairs({
    { "Local", 0, "Tamarindo waves to everyone." }, { "chat", "", "{CHAT} Tamarindo smiles happily." },
    { "ChannelReact", 0, "::\240\159\142\137 You reacted *tada* to Jord's message, \"hello\"" },
    { "ChannelReact", 0, ":::tada: You and 2 others reacted *tada* to Jord's message, \"hello\"" },
    { "ChannelReact", 0, "You reacted *tada* to Jord's message, \"hello\"" },
    { "Party", "", "[Party: Tamarindo] ready" }, { "Party", "", "[Party] Tamarindo waves." },
    { "druid", "", "{Druid} Tamarindo bows." }, { "Shout", 0, "You shout: help!" },
    { "Tell", 0, "You send Rowena: Tamarindo waves." }, { "Tell", 0, "You whisper to Rowena: psst" },
    { "Tell", "tamarindo", "You tell Rowena: hi" },
    { "newbie", "tamarindo", "[Newbie] Tamarindo waves.", { "[Newbie] ", "" } },
    { "Party", "tamarindo", "Party, Tamarindo: ready", { "Party, ", "" } },
    { "newbie", "", "Newbie, Tamarindo smiles.", { "Newbie, ", "" } },
  }) do
    t.eq(news(unpack(one)), 0, one[3])
  end
  for _, one in ipairs({
    { "Local", 0, "Rowena waves to Tamarindo." }, { "Local", 0, "Tamarindon waves." },
    { "Local", 0, "Tamarindo's dog barks." }, { "chat", "", "{CHAT} Rowena smiles at Tamarindo." },
    { "ChannelReact", 0, "::\240\159\142\137 Rowena reacted *tada* to your message, \"hello\"" },
    { "Tell", 0, "(tell) Rowena waves." }, { "Party", "", "[Party: Notice] The party is disbanded." },
    { "Tell", "rowena", "Rowena tells you: Tamarindo!" },
    { "Party", "", "[Party] The party is disbanded.", { "[Party]", "" } },
    { "ninjakanbu", "", "Someone <Kanbu> You there?", { "", " <Kanbu>" } },
    { "ninjakanbu", "", "Someone <Kanbu> Tamarindo rocks", { "", " <Kanbu>" } },
    { "ninja", "", "Genin Someone > Ninja >> You there?", { "", " > Ninja >>" } },
    { "fighter", "", "Fighter =Captain Someone= You there?", { "Fighter =", "=" } },
    { "Party", "", "[Party: Someone] You there?", { "[Party: ", "]" } },
  }) do
    t.eq(news(unpack(one)), 1, one[3])
  end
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
  hear(m, "druid", "rina", "{Druid} Rina: two")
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

t.test("another character has no news of the first one's chat", function()
  local m = window()
  behindBag(m)
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  t.ok(visible(m, "sm_rail_chat_news"))
  m.receive("Char.Name", { name = "Copilot", fullname = "Copilot" })
  m.advance(0)
  t.eq(badge(m, "sideBottom_tab_chat"), nil)
  t.ok(not StickMUD.panels.isNew("chat") and not visible(m, "sm_rail_chat_news"))
end)

t.test("an update of the package begins with an empty chat and no count", function()
  local m = window()
  behindBag(m)
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  t.eq(badge(m, "sideBottom_tab_chat"), "1")
  m.raise("sysUninstallPackage", "StickMUD")
  m.loadScripts()
  stand("bag", "Bag")
  m.start()
  t.eq(StickMUD.state.chat.all, {})
  t.eq(badge(m, "sideBottom_tab_chat"), nil)
  t.ok(not visible(m, "sm_rail_chat_news"))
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
  hear(m, "druid", "dru", "{Druid} Keeper Dru: hello")
  t.eq(piece(m, "Dru").command ~= nil, true)
  t.eq(piece(m, " Keeper ").command, nil)
  hear(m, "chat", "zyr", "{CHAT} Someone: is Zyr here?")
  t.eq(piece(m, "Zyr"), nil)
  t.has(said(m), "{CHAT} Someone: is Zyr here?\n")
end)

-- How the game writes each channel, from its own source. "|" stands where a color or a link begins or ends: the lead,
-- the name, the rest of the lead, the words. A line without a talker has no name.
local written = {
  { "druid", "spirit_tint", "druid", "rina", "{Druid} Keeper |Rina||: hello" },
  { "druid", "spirit_tint", "druid", "rina", "{Druid} |Rina|| waves." },
  { "druid", "spirit_tint", "druid", "", "{Druid}||| Rina smiles." },
  { "bard", "spirit_tint", "bard", "rina", "{Bard} Leader |Rina||: hello" },
  { "bard", "spirit_tint", "bardleaders", "rina", "{*Bard Leaders*} |Rina||: hello" },
  { "fighter", "spirit_tint", "fighter", "rina", "Fighter =Captain |Rina|=| hello" },
  { "fighter", "spirit_tint", "fighter", "rina", "Fighter ==Captain |Rina|| waves." },
  { "fighter", "spirit_tint", "fighter", "", "Fighter ==|||Rina smiles." },
  { "fighter", "spirit_tint", "fighterofc", "rina", "Fighter Officer <+Captain |Rina|+>| hello" },
  { "fighter", "spirit_tint", "fighterofc", "rina", "<++>Captain |Rina|| waves." },
  { "fighter", "spirit_tint", "fighterofc", "", "Fighter Officer <++>||| Rina smiles." },
  { "healer", "spirit_tint", "healer", "rina", "@H-|Rina||: hello" },
  { "healer", "spirit_tint", "healerchief", "rina", "@HChief-|Rina|| waves." },
  { "healer", "spirit_tint", "healer", "", "@H-|||Rina smiles." },
  { "mage", "spirit_tint", "mage", "rina", "@M-|Rina||: hello" },
  { "mage", "spirit_tint", "magecouncil", "rina", "@MCouncil-|Rina|| hello" },
  { "necromancer", "spirit_tint", "necro", "rina", "[Necro |Rina|]| hello" },
  { "necromancer", "spirit_tint", "necro", "rina", "[Necro] |Rina|| waves." },
  { "necromancer", "spirit_tint", "necrocouncil", "rina", "[Council] |Rina|| hello" },
  { "necromancer", "spirit_tint", "necrocouncil", "rina", "|Rina| [Council]| waves." },
  { "ninja", "spirit_tint", "ninja", "rina", "Genin |Rina| > Ninja >>| hello" },
  { "ninja", "spirit_tint", "ninja", "rina", "Ninja >> Genin |Rina|| waves." },
  { "ninja", "spirit_tint", "ninja", "", "Ninja >>||| Rina smiles." },
  { "ninja", "spirit_tint", "ninjakanbu", "rina", "|Rina| <K>| hello" },
  { "ninja", "spirit_tint", "ninjakanbu", "", "Ninja <K>||| Rina smiles." },
  { "priest", "spirit_tint", "priest", "rina", "+High Priest |Rina|+| hello" },
  { "priest", "spirit_tint", "priest", "rina", "+Priest+ |Rina|| waves." },
  { "priest", "spirit_tint", "priest", "", "+Priest+||| Rina smiles." },
  { "priest", "spirit_tint", "priestofc", "rina", "+<|Rina|>+| hello" },
  { "priest", "spirit_tint", "priestofc", "", "+<Priest Officer>+||| Rina smiles." },
  { "psionicist", "spirit_tint", "psionicist", "rina", "{Psionicist} Convergent |Rina||: hello" },
  { "thief", "spirit_tint", "thief", "rina", "[Thief |Rina|]| hello" },
  { "thief", "spirit_tint", "thiefarc", "rina", "[Archdemon] |Rina|| waves." },
  { "druid", "or_tint", "newbie", "rina", "[Newbie |Rina|]| hello" },
  { "druid", "or_tint", "chat", "rina", "{CHAT} |Rina||: hello" },
  { "druid", "or_tint", "lord", "rina", "<Lady |Rina|>| hello" },
  { "druid", "or_tint", "vampire", "rina", "*=Head Vampire |Rina|=*| hello" },
  { "druid", "or_tint", "vampire", "", "*=Vampire=*||| Rina smiles." },
  { "druid", "or_tint", "sea", "rina", "[Sea |Rina|]| hello" },
  { "druid", "or_tint", "mort", "rina", "[M O R T !] |Rina|| has died." },
  { "druid", "or_tint", "info", "rina", "[Info]: |Rina|| enters StickMUD." },
  { "druid", "or_tint", "@pals", "rina", "@pals@ |Rina|| hello" },
  { "druid", "or_tint", "@pals", "", "@pals@||| Rina smiles." },
  { "druid", "earth_tint", "&owls", "rina", "/*owls*/ |Rina||: hello" },
  { "druid", "earth_tint", "&owls", "", "/*owls*/||| Rina resigns the clan! Rina resigns the clan!" },
  { "druid", "earth_tint", "Party", "", "[Party: |Rina|]| hello" },
  { "druid", "earth_tint", "Party", "", "[Party] |Rina|| waves." },
  { "druid", "earth_tint", "Party", "", "[Party: Notice]||| The party is disbanded." },
  { "druid", "water_tint", "Tell", 0, "Rina tells you:||| see: here" },
  { "druid", "water_tint", "Tell", 0, "Rina whispers to you:||| see: here" },
  { "druid", "water_tint", "Tell", 0, "(tell)||| Rina waves: hello" },
  { "druid", "water_tint", "Tell", 0, "You tell Rina:||| see: here" },
  { "druid", "water_tint", "Tell", 0, "You tell Rina (Idle for 6 min):||| see (here): now" },
  { "druid", "water_tint", "Tell", 0, "You tell Rina (Away: back at 5):||| hi" },
  { "druid", "water_tint", "Tell", 0, "You tell Rina (Away: back (maybe): soon):||| hi" },
  { "druid", "water_tint", "Tell", 0, "You tell Rina (Away: brb :)):||| hi" },
  { "druid", "water_tint", "Tell", 0, "You tell Rina (Idle 6 min and away: food: yes):||| hi" },
  { "druid", "water_tint", "Tell", 0, "You send Rina (Idle and away: food):||| Tamarindo waves." },
  { "druid", "ink", "Local", 0, "|||Rina says: hello" },
}

-- Hears a line, and gives the four parts of it as they are drawn.
local function drawn(m, tint, channel, talker, plain, tag)
  local before = m.widget("sm_chat_all") and #m.widget("sm_chat_all").echoes or 0
  hear(m, channel, talker, plain, tag)
  local got = { "", "", "", "" }
  for i, echo in ipairs(m.widget("sm_chat_all").echoes) do
    if i > before and echo.plain ~= "reply" and echo.plain ~= "  " and echo.plain ~= "\n" then
      local ink = hasColor(echo, "ink")
      local at = ink and (echo.command and 2 or 4) or got[2] ~= "" and 3 or 1
      t.ok(ink or hasColor(echo, tint), plain)
      got[at] = got[at] .. echo.plain
    end
  end
  return got
end

local function checkParts(m, tint, channel, talker, text, tag)
  local plain = text:gsub("|", "")
  t.eq(drawn(m, tint, channel, talker, plain, tag), { text:match("^(.-)|(.-)|(.-)|(.*)$") }, plain)
  local line = StickMUD.state.chat.all[#StickMUD.state.chat.all]
  t.eq(line.text, plain)
end

t.test("every channel as the game writes it: the lead's color, the name, the words, and whose line it is", function()
  local m = window()
  for _, row in ipairs(written) do
    local guild, tint, channel, talker, text = unpack(row)
    m.receive("Char.Status", t.copy(fixtures["Char.Status"], { name = "Tamarindo", class = guild }))
    m.receive("Comm.Channel.List", channels("chat", "newbie", "lord", "vampire", "sea", "mort", guild == "necromancer"
      and "necro" or guild, channel:find("^%l") and channel or nil))
    checkParts(m, tint, channel, talker, text)
  end
end)

-- The same from a game that sends the channel's tag.
local tagged = {
  { "or_tint", "newbie", "tam", "[Newbie |Tam|]| hi", { "[Newbie ", "]" } },
  { "or_tint", "newbie", "tam", "[Newbie] |Tam|| waves.", { "[Newbie] ", "" } },
  { "or_tint", "newbie", "", "[Newbie]||| Welcome!", { "[Newbie]", "" } },
  { "or_tint", "newbie", "tam", "Newbie, |Tam||: hi", { "Newbie, ", "" } },
  { "or_tint", "newbie", "ew", "Newbie, |Ew||: hi", { "Newbie, ", "" } },
  { "or_tint", "chat", "chat", "{Chat} |Chat||: hi", { "{Chat} ", "" } },
  { "or_tint", "newbie", "O'Neil]]", "[Newbie |O'Neil]]|]| hi", { "[Newbie ", "]" } },
  { "or_tint", "event", "Santa Claus", "[Event] |Santa Claus||: hi", { "[Event] ", "" } },
  { "or_tint", "kingdom", "", "[Chios INFO]||| Rina is no longer a noble.", { "[Chios INFO]", "" } },
  { "or_tint", "fighter", "rina", "Fighter =Captain |Rina|=| hi", { "Fighter =", "=" } },
  { "or_tint", "fighter", "captain", "Fighter =Captain |Captain|=| hi", { "Fighter =", "=" } },
  { "or_tint", "mage", "rina", "@Mage-|Rina||: hi", { "@Mage-", "" } },
  { "or_tint", "ninja", "rina", "Genin |Rina| > Ninja >>| hi", { "", " > Ninja >>" } },
  { "or_tint", "ninjakanbu", "rina", "|Rina| <Kanbu>| hi", { "", " <Kanbu>" } },
  { "or_tint", "ninjakanbu", "rina", "Ninja <Kanbu> |Rina|| waves.", { "Ninja <Kanbu> ", "" } },
  { "or_tint", "ring", "rina", "<*<Ring>*> |Rina||: hi", { "<*<Ring>*> ", "" } },
  { "earth_tint", "&owls", "rina", "&owls |Rina||: hi", { "&owls ", "" } },
  { "earth_tint", "Party", "mira", "[Party: |Mira|]| hi", { "[Party: ", "]" } },
  { "earth_tint", "Party", "mira", "[Party] |Mira|| waves.", { "[Party] ", "" } },
  { "earth_tint", "Party", "mira", "Party, |Mira||: hi", { "Party, ", "" } },
  { "earth_tint", "Party", "", "[Party]||| The party is disbanded.", { "[Party]", "" } },
  -- A hidden talker, whose name is only in what is said.
  { "or_tint", "newbie", "zyr", "[Newbie Someone]||| is Zyr here?", { "[Newbie ", "]" } },
  { "or_tint", "newbie", "zyr", "[Newbie Someone]||| where [is Zyr] now?", { "[Newbie ", "]" } },
  { "or_tint", "newbie", "zyr", "[Newbie Zyr of Darkhill]||| hi", { "[Newbie ", "]" } },
  { "or_tint", "newbie", "zyr", "Newbie, |||Someone: is Zyr here?", { "Newbie, ", "" } },
  { "or_tint", "ninjakanbu", "zyr", "Someone <Kanbu>||| Zyr <Kanbu> is here", { "", " <Kanbu>" } },
  { "earth_tint", "Party", "zyr", "Party, |||Someone: is Zyr here?", { "Party, ", "" } },
}

t.test("a line with a tag: the tag's color, the name, the words", function()
  local m = window()
  m.receive("Comm.Channel.List", channels("chat", "newbie", "fighter", "mage", "ninja", "ninjakanbu"))
  for _, row in ipairs(tagged) do
    checkParts(m, unpack(row))
  end
end)

-- The same from a game that names who tells or says something.
local told = {
  { "water_tint", "Tell", "rowena", "|Rowena| tells you:| hi" },
  { "water_tint", "Tell", "rowena", "|Rowena| whispers to you:| see: here" },
  { "water_tint", "Tell", "rowena", "(tell) |Rowena|| waves: hello" },
  { "water_tint", "Tell", "", "Someone tells you:||| hi" },
  { "water_tint", "Tell", 0, "Rowena tells you:||| hi" },
  { "water_tint", "Tell", "tamarindo", "You tell Rowena:||| Tamarindo is here" },
  { "water_tint", "Tell", "tamarindo", "You send Rowena (Idle for 6 min):||| Tamarindo waves." },
  { "ink", "Local", "rina", "|Rina|| says: hello" },
}

t.test("a tell keeps the color of its lead when the game names the talker", function()
  local m = window()
  for _, row in ipairs(told) do
    checkParts(m, unpack(row))
  end
end)

t.test("a tag that does not fit the line is as good as none", function()
  local function look(channel, talker, text, tag)
    local m = window()
    m.receive("Comm.Channel.List", channels("newbie", "ninjakanbu"))
    hear(m, channel, talker, text, tag)
    local pieces = {}
    for i, echo in ipairs(m.widget("sm_chat_all").echoes) do
      pieces[i] = { echo.plain, echo.hint or "", rgb(echo) }
    end
    return pieces
  end
  for _, line in ipairs({ { "newbie", "tam", "Newbie, Tam: hi" }, { "newbie", "tam", "[Newbie Tam] hi" },
    { "ninjakanbu", "rina", "Rina <K> hi" }, { "Party", "", "[Party: Mira] hi" } }) do
    local channel, talker, text = unpack(line)
    local plain = look(channel, talker, text)
    for _, tag in ipairs({ "x", 5, {}, { "a" }, { "zz", "" }, { "", " <Kanbu>" }, { 1, 2 }, { "", false } }) do
      t.eq(look(channel, talker, text, tag), plain, text)
    end
  end
end)

t.test("the lines of the live scene, with a tag and without", function()
  local m = window()
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { name = "Tamarindo", class = "ninja" }))
  m.receive("Comm.Channel.List", channels("newbie", "chat", "ninja", "ninjakanbu"))
  local tints = { ["&owls"] = "earth_tint", Party = "earth_tint", Tell = "water_tint", Local = "ink",
    ninja = "spirit_tint", ninjakanbu = "spirit_tint" }
  -- Each line up to its words.
  local expected = {
    "[Info]: |Jord|", "[Newbie |Tam|]", "[Newbie |Orin|]", "[Newbie] |Tam|", "Genin |Rina| > Ninja >>",
    "{CHAT} |Jord|", "{CHAT} |Mira|", "/*owls*/ |Veda|", "Rowena tells you:||", "You tell Rowena (Away: back at 5):||",
    "||", "||", "{CHAT}||", "{CHAT} |Tamarindo|", "[Party: |Mira|]", "[Party] |Mira|", "[Newbie |Tam|]",
    "Genin |Rina| > Ninja >>", "|Rina| <Kanbu>", "[Party]||", "[Party] |Mira|", "Newbie, |Tam|", "|Rowena| tells you:",
    "You tell Rowena:||", "{CHAT} |Jord|",
    "{CHAT}||", "{CHAT}||", "{CHAT} |Mira|", "{CHAT} |Jord|", "[Newbie |Tam|]", "{CHAT} |Mira|",
  }
  local at = 0
  for line in io.lines("tests/live/chat.txt") do
    local body = line:match("^gmcp Comm%.Channel%.Text (.+)$")
    body = body and json.decode(body)
    if body then
      at = at + 1
      local lead, name, rest = expected[at]:match("^(.-)|(.-)|(.*)$")
      t.eq(drawn(m, tints[body.channel] or "or_tint", body.channel, body.talker, body.text, body.tag),
        { lead, name, rest, body.text:sub(#lead + #name + #rest + 1) }, body.text)
    end
  end
  t.eq(at, #expected)
end)

t.test("each channel's lines of the player are own ones", function()
  local m = window()
  open(m, "clan")
  local own = 0
  for _, row in ipairs(written) do
    local guild, _, channel, talker, text = unpack(row)
    if channel ~= "Tell" and not text:find("Notice") then
      m.receive("Char.Status", t.copy(fixtures["Char.Status"], { name = "Tamarindo", class = guild }))
      text = text:gsub("|", ""):gsub("Rina", "Tamarindo", 1)
      local before = counted("all")
      hear(m, channel, talker == "rina" and "tamarindo" or talker, text)
      if channel ~= "&owls" then
        t.eq(counted("all"), before, text)
        own = own + 1
      end
    end
  end
  t.ok(own > 40)
end)

t.test("a tell has no links", function()
  local m = window()
  hear(m, "Tell", 0, "Rowena tells you: meet me")
  for _, echo in ipairs(m.widget("sm_chat_all").echoes) do
    t.eq(echo.command, nil, echo.plain)
  end
end)

-- Mudlet 5.1.2 escapes a hint itself, so escaped words would show as "&amp;".
t.test("the hint of a link is plain words", function()
  local m = window()
  hear(m, "&owls", "mira", "/*owls*/ Mira: four")
  t.eq({ piece(m, "/*owls*/").hint, piece(m, "Mira").hint, piece(m, "reply").hint },
    { "Talk on &owls", "About Mira", "Reply to Mira" })
end)

t.test("each kind of line has its color, the name and the words are ink", function()
  local m = window()
  m.receive("Group", fixtures["Group"])
  hear(m, "chat", "jord", "{CHAT} Jord: one")
  hear(m, "newbie", "tam", "[Newbie Tam] two")
  hear(m, "druid", "rina", "{Druid} Rina: three")
  hear(m, "&owls", "mira", "/*owls*/ Mira: four")
  hear(m, "Party", "", "[Party: Orin] five")
  hear(m, "Tell", 0, "Rowena tells you: six")
  hear(m, "Local", 0, "Silas says: seven")
  for words, token in pairs({
    ["{CHAT}"] = "or_tint", ["[Newbie"] = "or_tint", ["{Druid}"] = "spirit_tint", ["/*owls*/"] = "earth_tint",
    ["[Party:"] = "earth_tint", ["Orin"] = "ink", ["Rowena tells you:"] = "water_tint", ["Silas says: seven"] = "ink",
    [": one"] = "ink", [" two"] = "ink", [" six"] = "ink", ["Jord"] = "ink", ["reply"] = "dim",
  }) do
    local echo = piece(m, words) or error("nothing says '" .. words .. "'")
    t.eq(rgb(echo), color(token), words)
    t.eq(echo.bold == true, words == "Jord" or words == "Orin", words)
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

local function reply(m)
  m.link("sm_chat_all", "reply")
  return getCmdLine()
end

local function offersReply(m)
  return said(m):match("([^\n]*)\n$"):find("  reply$") ~= nil
end

t.test("reply puts the command that answers the line on the command line", function()
  local m = window()
  hearId(m, "3f9a1c", "chat", "zyr", "{CHAT} Zyr: need a reunite")
  hearId(m, "77b0de", "chat", "zyr", "{CHAT} Zyr: anyone?")
  t.eq(reply(m), "channel chat reply 77b0de ")
  t.eq(m.sent, {})
  t.eq(piece(m, "reply").hint, "Reply to Zyr")
  for _, echo in ipairs(m.widget("sm_chat_all").echoes) do
    if echo.plain == "reply" then
      echo.command()
      break
    end
  end
  t.eq(getCmdLine(), "channel chat reply 3f9a1c ", "each link answers its own line")
end)

t.test("a line whose talker it does not name is answered by its id, and the link names nobody", function()
  local m = window()
  hearId(m, "3f9a1c", "chat", "zyr", "{CHAT} Someone: is Zyr here?")
  t.eq(piece(m, "reply").hint, "Reply to this line")
  t.eq(reply(m), "channel chat reply 3f9a1c ")
end)

t.test("a private channel's line can be answered too once the game says how", function()
  local m = window()
  hear(m, "@pals", "zyr", "@pals@ Zyr hello")
  t.ok(not offersReply(m), "no command for the channel is known")
  hearId(m, "3f9a1c", "@pals", "zyr", "@pals@ Zyr hello")
  t.eq(reply(m), "channel @pals reply 3f9a1c ")
end)

t.test("a game that sends no ids is asked for the talker's last line", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  t.eq(reply(m), "channel chat reply Jord ")
  t.eq(piece(m, "reply").hint, "Reply to Jord")
  hear(m, "chat", "", "{CHAT} Jord smiles.")
  t.ok(not offersReply(m), "a social has no talker")
  hear(m, "chat", "Santa Claus", "{CHAT} Santa Claus: ho ho")
  t.ok(not offersReply(m), "a name of two words would be read as a name and a message")
  m.receive("Comm.Channel.List", channels("chat", "kingdom"))
  hear(m, "kingdom", "jord", "Duke Jord: hello")
  t.ok(not offersReply(m), "the channel takes no replies")
end)

t.test("a line with a tag is answered only by its id, also before the first line that has one", function()
  for _, name in ipairs({ "Copilot", "Tamarindo" }) do
    local m = window()
    hear(m, "newbie", name:lower(), "[Newbie] " .. name .. " smiles.", { "[Newbie] ", "" })
    t.ok(not offersReply(m), name)
    t.ok(piece(m, name).command, "the name is a link all the same")
    hearId(m, "3f9a1c", "newbie", "copilot", "[Newbie Copilot] hi", { "[Newbie ", "]" })
    t.eq(reply(m), "channel newbie reply 3f9a1c ")
  end
  local m = window()
  hear(m, "newbie", "copilot", "[Newbie] Copilot waves.")
  t.eq(reply(m), "channel newbie reply Copilot ", "a game without tags and ids")
end)

t.test("once a line had an id, a line without one cannot be answered", function()
  local m = window()
  hear(m, "chat", "tamarindo", "{CHAT} Tamarindo: before any id")
  t.ok(offersReply(m))
  hearId(m, "3f9a1c", "chat", "zyr", "{CHAT} Zyr: hello")
  t.eq(said(m), "{CHAT} Tamarindo: before any id\n{CHAT} Zyr: hello  reply\n", "the older line is put right too")
  hear(m, "chat", "tamarindo", "{CHAT} Tamarindo: mine")
  t.ok(not offersReply(m))
end)

t.test("what a game can do is learned anew on each connection, and holds for the lines it sent", function()
  local m = window()
  hear(m, "chat", "tamarindo", "{CHAT} Tamarindo: mine")
  hearId(m, "3f9a1c", "chat", "zyr", "{CHAT} Zyr: hello")
  local cleared = m.calls.clearWindow
  m.disconnect()
  m.connect()
  login(m)
  hear(m, "chat", "jord", "{CHAT} Jord: an older game")
  t.eq(m.calls.clearWindow, cleared, "nothing is written again for a reconnect")
  t.eq(reply(m), "channel chat reply Jord ")
  times(true)
  times(false)
  StickMUD.theme.set{ mode = "day" }
  m.advance(1)
  t.eq(said(m), "{CHAT} Tamarindo: mine\n{CHAT} Zyr: hello  reply\n{CHAT} Jord: an older game  reply\n")
end)

t.test("an id that is more than letters and digits is as good as none", function()
  local m = window()
  for _, id in ipairs({ "3f9a1c;quit", "3f 9a", "", "3f9a1c\nquit", "é1", 7, {} }) do
    hearId(m, id, "chat", "zyr", "{CHAT} Zyr: hello")
    printCmdLine("")
    t.eq(reply(m), "channel chat reply Zyr ", tostring(id))
  end
  hearId(m, "3f9a1c", "@pals;quit", "zyr", "@pals;quit@ Zyr hello")
  t.ok(not offersReply(m), "a channel's name goes into the command as well")
end)

-- ---- An hour later --------------------------------------------------------------------------------------------

local late = "No reply: that line is over an hour old.\n"

t.test("the game takes replies for an hour, so an older line that is written again has none", function()
  local m = window()
  hearId(m, "3f9a1c", "chat", "zyr", "{CHAT} Zyr: one")
  m.advance(1800)
  hearId(m, "77b0de", "chat", "zyr", "{CHAT} Zyr: two")
  m.advance(1799)
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  t.eq(said(m), "{CHAT} Zyr: one  reply\n{CHAT} Zyr: two  reply\n")
  m.advance(1)
  StickMUD.theme.set{ mode = "night" }
  m.advance(0)
  t.eq(said(m), "{CHAT} Zyr: one\n{CHAT} Zyr: two  reply\n")
end)

t.test("reply on a line that got too old says so in the chat, and leaves the command line alone", function()
  for _, id in ipairs({ "3f9a1c", false }) do
    local m = window()
    hearId(m, id or nil, "chat", "zyr", "{CHAT} Zyr: hello")
    m.advance(3600)
    printCmdLine("say hi")
    t.eq(reply(m), "say hi")
    t.eq(said(m), "{CHAT} Zyr: hello  reply\n" .. late)
    t.eq(rgb(piece(m, late:sub(1, -2))), color("dim"))
    t.eq(#StickMUD.state.chat.all, 1, "it is no line of the chat")
    t.eq(m.sent, {})
  end
end)

t.test("the note about an old line does not shift the place of a player who reads older ones", function()
  local m = window()
  chatted(m, 100)
  m.advance(3600)
  for _ = 1, 5 do
    m.link("sm_chat_all", "reply")
  end
  scrollTo("sm_chat_all", 40)
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  t.eq(getScroll("sm_chat_all"), 40)
end)

t.test("notes about an old line that fill the panel bring the scroll bar", function()
  local m = window()
  chatted(m, 1)
  m.advance(3600)
  t.eq(m.widget("sm_chat_all").scrollBar, false)
  for _ = 1, math.floor(m.widget("sm_chat_all").h / select(2, calcFontSize("sm_chat_all"))) do
    m.link("sm_chat_all", "reply")
  end
  t.eq(m.widget("sm_chat_all").scrollBar, true)
end)

-- ---- The channel's sign ---------------------------------------------------------------------------------------

t.test("the sign of the channel puts its command on the command line", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  m.link("sm_chat_all", "{CHAT}")
  t.eq(getCmdLine(), "chat ")
  t.eq(m.sent, {})
  t.eq(piece(m, "{CHAT}").hint, "Talk on chat")
  printCmdLine("hello yourself")
  m.link("sm_chat_all", "{CHAT}")
  t.eq(getCmdLine(), "chat hello yourself")
end)

t.test("the sign is a link wherever the game writes it, also on a line that names nobody", function()
  local m = window()
  m.receive("Comm.Channel.List", channels("chat", "newbie", "ninja", "ninjakanbu", "necrocouncil", "fighter", "healer"))
  m.receive("Group", fixtures["Group"])
  for _, row in ipairs({
    { "chat", "", "{CHAT} Jord smiles.", "{CHAT}", "chat " },
    { "newbie", "tam", "[Newbie Tam] hi", "[Newbie", "newbie " },
    { "ninja", "rina", "Genin Rina > Ninja >> hi", "> Ninja >>", "ninja " },
    { "ninja", "rina", "Ninja >> Genin Rina waves.", "Ninja >>", "ninja " },
    { "ninjakanbu", "rina", "Rina <K> hi", "<K>", "ninjakanbu " },
    { "necrocouncil", "rina", "Rina [Council] waves.", "[Council]", "necrocouncil " },
    { "fighter", "rina", "Fighter ==Captain Rina waves.", "Fighter ==", "fighter " },
    { "healer", "rina", "@H-Rina: hi", "@H-", "healer " },
    { "&owls", "mira", "/*owls*/ Mira: hi", "/*owls*/", "&owls " },
    { "Party", "", "[Party: Mira] ready?", "[Party:", "party say " },
    { "newbie", "tam", "Newbie, Tam: hi", "Newbie,", "newbie ", { "Newbie, ", "" } },
    { "newbie", "tam", "Newbie, Novice Tam waves.", "Newbie,", "newbie ", { "Newbie, ", "" } },
    { "newbie", "", "[Newbie Someone] hi", "[Newbie", "newbie ", { "[Newbie ", "]" } },
    { "ninja", "rina", "Genin Rina > Ninja >> hi", "> Ninja >>", "ninja ", { "", " > Ninja >>" } },
    { "ninjakanbu", "rina", "Rina <Kanbu> hi", "<Kanbu>", "ninjakanbu ", { "", " <Kanbu>" } },
    { "ninjakanbu", "", "Someone <Kanbu> hi", "<Kanbu>", "ninjakanbu ", { "", " <Kanbu>" } },
    { "fighter", "rina", "Fighter =Captain Rina= hi", "Fighter =", "fighter ", { "Fighter =", "=" } },
    { "Party", "mira", "Party, Mira: ready?", "Party,", "party say ", { "Party, ", "" } },
    { "ninja", "rina", "Genin Rina >> hi", ">>", "ninja ", { "", " >>" } },
    { "ninja", "rina", "Ninja Rina (Guild) hi", "Ninja", "ninja ", { "Ninja ", " (Guild)" } },
  }) do
    local channel, talker, text, sign, command, tag = unpack(row)
    clearCmdLine()
    hear(m, channel, talker, text, tag)
    m.link("sm_chat_all", sign)
    t.eq(getCmdLine(), command, text)
  end
end)

t.test("the sign after a talker whom the game does not name is a link too", function()
  local m = window()
  m.receive("Comm.Channel.List", channels("ninjakanbu"))
  hear(m, "ninjakanbu", "zyr", "Someone <Kanbu> hi", { "", " <Kanbu>" })
  t.eq(piece(m, "<Kanbu>").hint, "Talk on ninjakanbu")
end)

t.test("a channel that the player cannot talk on has no link in its sign", function()
  local m = window()
  m.receive("Comm.Channel.List", channels("chat", "mort"))
  for _, row in ipairs({
    { "info", "jord", "[Info]: Jord enters StickMUD." }, { "mort", "jord", "[M O R T !] Jord: is mortally wounded" },
    { "Tell", 0, "Rowena tells you: hi" }, { "Local", 0, "Silas says: hi" }, { "@pals", "zyr", "@pals@ Zyr hello" },
  }) do
    local channel, talker, text = unpack(row)
    hear(m, channel, talker, text)
    for _, echo in ipairs(m.widget("sm_chat_all").echoes) do
      t.ok(not (echo.hint or ""):find("^Talk"), text)
    end
  end
end)

t.test("the sign and reply take each other's place on the command line", function()
  local m = window()
  hearId(m, "3f9a1c", "chat", "zyr", "{CHAT} Zyr: hello")
  m.link("sm_chat_all", "{CHAT}")
  printCmdLine("chat chat is fun")
  t.eq(reply(m), "channel chat reply 3f9a1c chat is fun")
  printCmdLine("channel chat reply 3f9a1c on my way")
  m.link("sm_chat_all", "{CHAT}")
  t.eq(getCmdLine(), "chat on my way")
end)

-- Such as one that was called back with the arrow keys and then changed.
t.test("a reply on the same channel that the player began with gives way to the one that is clicked", function()
  local m = window()
  hearId(m, "bbbbbb", "chat", "zyr", "{CHAT} Zyr: hello")
  for typed, words in pairs({
    ["channel chat reply aaaaaa hi"] = "hi", ["channel chat reply zyr hi there"] = "hi there",
    ["channel chat reply aaaaaa "] = "", ["channel chat reply aaaaaa"] = "",
    ["channel chat reply aaaaaa chat is fun"] = "chat is fun",
    ["channel chat reply bbbbbb hi"] = "hi",
    ["channel newbie reply aaaaaa hi"] = "channel newbie reply aaaaaa hi",
    ["channel chat replying is fun"] = "channel chat replying is fun",
  }) do
    for word, lead in pairs({ reply = "channel chat reply bbbbbb ", ["{CHAT}"] = "chat " }) do
      m.enter("main", "score")
      printCmdLine(typed)
      m.link("sm_chat_all", word)
      t.eq(getCmdLine(), lead .. words, typed)
      m.link("sm_chat_all", word)
      t.eq(getCmdLine(), lead .. words, typed .. ", clicked twice")
    end
  end
  hearId(m, "bbbbbb", "&night-owls", "mira", "/*night-owls*/ Mira: hello")
  m.enter("main", "score")
  printCmdLine("channel &night-owls reply aaaaaa hi")
  t.eq(reply(m), "channel &night-owls reply bbbbbb hi")
end)

-- ---- What the player has typed --------------------------------------------------------------------------------

t.test("reply keeps what the player has typed", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  for typed, after in pairs({
    ["hello yourself"] = "hello yourself", ["chat hello"] = "hello", ["chat"] = "",
    ["chatter"] = "chatter", ["chat "] = "", ["channel chat reply Jord hello"] = "hello",
  }) do
    m.enter("main", "score")
    printCmdLine(typed)
    m.link("sm_chat_all", "reply")
    t.eq(getCmdLine(), "channel chat reply Jord " .. after)
  end
end)

t.test("reply on another channel takes the place of the command it put there before", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  m.link("sm_chat_all", "reply")
  printCmdLine("channel chat reply Jord the shop is east")
  hear(m, "newbie", "tam", "[Newbie Tam] how do I sell?")
  m.link("sm_chat_all", "reply")
  t.eq(getCmdLine(), "channel newbie reply Tam the shop is east")
end)

-- Mudlet leaves a command that was sent on the line, selected, so that the next letter replaces it.
t.test("a command that was sent already is not taken for typed text", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  for _, text in ipairs({ "north", "chat good evening", "north;;east" }) do
    m.enter("main", text)
    t.eq(getCmdLine(), text)
    m.link("sm_chat_all", "{CHAT}")
    t.eq(getCmdLine(), "chat ", text)
  end
  m.enter("main", "north")
  printCmdLine("say north")
  m.link("sm_chat_all", "{CHAT}")
  t.eq(getCmdLine(), "chat say north")
end)

t.test("words that were not sent stay, also when they end with or are the last command", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  local function talk()
    m.link("sm_chat_all", "{CHAT}")
    return getCmdLine()
  end
  m.enter("main", "east")
  printCmdLine("say wait for me;;east")
  t.eq(talk(), "chat say wait for me;;east")

  m.enter("main", "hello")
  m.advance(1)
  printCmdLine("hel")
  m.advance(1)
  printCmdLine("hello")
  t.eq(talk(), "chat hello", "it was typed again")

  m.enter("main", "east")
  printCmdLine("east;;say wait for me")
  send("east")
  t.eq(talk(), "chat east;;say wait for me", "a script sent something meanwhile")
end)

t.test("a line that an alias took is sent too, a script's command is not the player's", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  tempAlias("^kk$", function() send("kill orc") send("wield axe") end)
  m.enter("main", "kk")
  m.link("sm_chat_all", "{CHAT}")
  t.eq(getCmdLine(), "chat ")
  m.enter("main", "north")
  printCmdLine("score")
  send("score")
  m.link("sm_chat_all", "{CHAT}")
  t.eq(getCmdLine(), "chat score")
  m.enter("main", "kk")
  m.advance(1)
  printCmdLine("k")
  m.advance(1)
  printCmdLine("kk")
  send("score")
  m.link("sm_chat_all", "{CHAT}")
  t.eq(getCmdLine(), "chat kk", "typed again, and only a script sent something")
end)

t.test("a sent command makes no timer of its own, also when it stays on the line", function()
  local m = window()
  m.advance(1)
  local running, made = m.timerCount(), m.calls.tempTimer
  m.enter("main", "north")
  t.eq(m.timerCount(), running)
  m.advance(60)
  t.eq({ m.timerCount(), m.calls.tempTimer }, { running, made })
end)

t.test("the shared timer watches a sent line until it changes or the GUI stops", function()
  local m = window()
  local function watched()
    return StickMUD.timers.listeners.typing ~= nil
  end
  m.enter("main", "north")
  m.advance(60)
  t.ok(watched(), "it is still on the line")
  printCmdLine("nor")
  m.advance(1)
  t.ok(not watched())
  m.enter("main", "north")
  t.ok(watched())
  StickMUD.typing.stop()
  t.ok(not watched())
end)

local function talk(m)
  m.link("sm_chat_all", "{CHAT}")
  return getCmdLine()
end

local function withAlias()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  tempAlias("^kk$", function() send("kill orc") send("wield axe") end)
  return m
end

t.test("an alias that is typed and sent twice is sent both times", function()
  local m = withAlias()
  m.enter("main", "kk")
  m.advance(1)
  printCmdLine("k")
  m.advance(1)
  m.enter("main", "kk")
  t.eq(talk(m), "chat ")
end)

t.test("several lines sent at once are sent", function()
  local m = withAlias()
  m.enter("main", "north\nsay hello;;east\nkk")
  t.eq(talk(m), "chat ")
  m.enter("main", "east")
  printCmdLine("east\nsay wait for me")
  send("east")
  t.eq(talk(m), "chat east\nsay wait for me", "only the first line was")
end)

-- The next line begins by chance with the word that a link had put on the one before.
for name, line in pairs({ ["an alias sent twice"] = "kk", ["several lines"] = "north\nsay hello;;east" }) do
  t.test("what a link put there is forgotten after " .. name, function()
    local m = withAlias()
    m.enter("main", "kk")
    StickMUD.typing.lead("newbie")
    m.enter("main", line)
    printCmdLine("newbie channel, anyone?")
    t.eq(talk(m), "chat newbie channel, anyone?")
  end)
end

t.test("what a link put there is forgotten once the line was sent", function()
  local m = window()
  hear(m, "chat", "jord", "{CHAT} Jord: hello")
  hear(m, "newbie", "tam", "[Newbie Tam] how do I sell?")
  m.link("sm_chat_all", "[Newbie")
  m.enter("main", "newbie sell all")
  printCmdLine("newbie is a word")
  m.link("sm_chat_all", "[Newbie")
  t.eq(getCmdLine(), "newbie is a word")
  hear(m, "chat", "jord", "{CHAT} Jord: again")
  m.enter("main", "say hello")
  printCmdLine("newbie channel, anyone?")
  m.link("sm_chat_all", "{CHAT}")
  t.eq(getCmdLine(), "chat newbie channel, anyone?")
end)

t.test("a clan line can be answered, a party line cannot", function()
  local m = window()
  hear(m, "&owls", "mira", "/*owls*/ Mira: the vault is open")
  t.eq(reply(m), "channel &owls reply Mira ")
  hear(m, "Party", "", "[Party: Mira] ready?")
  t.ok(not offersReply(m))
end)

t.test("there is no reply to a channel that only talks to the player", function()
  local m = window()
  hear(m, "info", "jord", "[Info]: Jord enters StickMUD.")
  t.eq(said(m), "[Info]: Jord enters StickMUD.\n")
  t.ok(piece(m, "Jord").command, "the name is a link all the same")
end)

t.test("there is no reply on the channel mort, whose command takes no words", function()
  local m = window()
  m.receive("Comm.Channel.List", { { name = "mort", caption = "Mort notification channel", command = "mort" } })
  hear(m, "mort", "jord", "[M O R T !] Jord: is mortally wounded at Village square and requests your assistance!")
  t.ok(not said(m):find("reply", 1, true))
end)

-- ---- The game's own colors --------------------------------------------------------------------------------------

local function sent(name)
  local file = assert(io.open("tests/display/" .. name .. ".json", "rb"))
  local text = file:read("*a")
  file:close()
  return json.decode(text)
end

-- A game that says which color setting each line has. chat is gold in what it sent, with brackets as the channel.
local function colored(channels, noCatalog)
  local m = window()
  m.receive("Char.Display.Values", sent("values"))
  if channels then
    m.receive("Char.Display.Update", { channels = channels })
  end
  if not noCatalog then
    m.receive("Char.Display.Catalog", sent("catalog"))
  end
  m.advance(0)
  return m
end

local function hearSet(m, setting, channel, talker, text, tag)
  m.receive("Comm.Channel.Text", { channel = channel, talker = talker, text = text, tag = tag, setting = setting })
  m.advance(0)
end

local gold = "#ffd700"

-- The words of the last line with the color of each piece: a color of the game's as it is, one of ours by its name.
local function pieces(m)
  local made, echoes = {}, m.widget("sm_chat_all").echoes
  local at = #echoes - 1
  while at > 0 and echoes[at].plain ~= "\n" do
    local echo = echoes[at]
    local hex = string.format("#%02x%02x%02x", unpack(rgb(echo)))
    for _, token in ipairs({ "ink", "or_tint", "spirit_tint", "earth_tint" }) do
      hex = hasColor(echo, token) and token or hex
    end
    table.insert(made, 1, echo.plain .. "|" .. hex .. (echo.bold and "|bold" or ""))
    at = at - 1
  end
  return made
end

local function asks(m)
  local count = 0
  for _, one in ipairs(m.gmcpSent) do
    count = count + (one:find("^Char%.Display%.List") and 1 or 0)
  end
  return count
end

t.test("a tag has the channel's color, and the signs in it that of its brackets", function()
  -- Light enough for the panel by night, so that they are drawn as they are.
  local m = colored({ ["chat brackets"] = "coral", ["newbie brackets"] = "bold gold", newbie = "coral" })
  hearSet(m, "chat", "chat", "jord", "{Chat} Jord: hi (all)", { "{Chat} ", "" })
  t.eq(pieces(m), { "{|#ff8787", "Chat|" .. gold, "}|#ff8787", " |" .. gold, "Jord|ink|bold", ": hi (all)|ink" })
  hearSet(m, "newbie", "newbie", "tam", "[Newbie Tam] hi", { "[Newbie ", "]" })
  t.eq(pieces(m), { "[|" .. gold, "Newbie|#ff8787", " |#ff8787", "Tam|ink|bold", "]|" .. gold, " hi|ink" })
end)

t.test("every sign in a tag is a bracket", function()
  local m = colored({ ring = "coral", ["ring brackets"] = "gold" })
  hearSet(m, "ring", "ring", "", "(a!\"#$%&'()*+,-./b:;<=>?@c[\\]^_`d{|}~e\195\1639 hi",
    { "(a!\"#$%&'()*+,-./b:;<=>?@c[\\]^_`d{|}~e\195\1639", "" })
  t.eq(pieces(m), { "(|" .. gold, "a|#ff8787", "!\"#$%&'()*+,-./|" .. gold, "b|#ff8787", ":;<=>?@|" .. gold,
    "c|#ff8787", "[\\]^_`|" .. gold, "d|#ff8787", "{|}~|" .. gold, "e\195\1639|#ff8787", " hi|ink" })
end)

t.test("normal brackets have the channel's color, and plain ones none", function()
  local m = colored()
  hearSet(m, "chat", "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  t.eq(pieces(m), { "{Chat}|" .. gold, " |" .. gold, "Jord|ink|bold", ": hi|ink" })
  m.receive("Char.Display.Update", { channels = { ["chat brackets"] = "plain" } })
  m.advance(0)
  t.eq(pieces(m), { "{|ink", "Chat|" .. gold, "}|ink", " |" .. gold, "Jord|ink|bold", ": hi|ink" })
end)

t.test("brackets that the game has no setting for have the channel's color", function()
  local m = window()
  local values = sent("values")
  values.channels = { chat = "gold" }
  m.receive("Char.Display.Values", values)
  m.receive("Char.Display.Catalog", sent("catalog"))
  hearSet(m, "chat", "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  t.eq(pieces(m)[1], "{Chat}|" .. gold)
end)

t.test("a title is a part of the name, and so is a talker the game does not name", function()
  local m = colored({ guild = "coral", ["guild brackets"] = "gold", newbie = "coral" })
  hearSet(m, "guild", "druid", "rina", "Genin Rina > Druid >> hi", { "", " > Druid >>" })
  t.eq(pieces(m), { "Genin |ink|bold", "Rina|ink|bold", " |#ff8787", ">|" .. gold, " Druid |#ff8787", ">>|" .. gold,
    " hi|ink" })
  hearSet(m, "newbie", "newbie", "", "[Newbie Someone] hi", { "[Newbie ", "]" })
  t.eq(pieces(m), { "[Newbie|#ff8787", " |#ff8787", "Someone|ink|bold", "]|#ff8787", " hi|ink" })
end)

t.test("each piece of a tag puts the channel's command on the command line", function()
  local m = colored({ ["chat brackets"] = "coral" })
  hearSet(m, "chat", "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  local count = 0
  for _, echo in ipairs(m.widget("sm_chat_all").echoes) do
    count = count + (echo.hint == "Talk on chat" and 1 or 0)
  end
  t.eq(count, 3)
  for _, words in ipairs({ "{", "Chat", "}" }) do
    t.ok(piece(m, words).command, words)
  end
end)

t.test("a color that is hard to read on the panel is drawn nearer to the ink", function()
  local m = colored({ ["chat brackets"] = "indigo" })
  hearSet(m, "chat", "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  local function contrast(words)
    local hex = string.format("#%02x%02x%02x", unpack(rgb(piece(m, words))))
    return StickMUD.theme.contrast(hex, StickMUD.theme.color("field")), hex
  end
  t.ok(contrast("{") >= 4.5)
  t.eq(select(2, contrast("Chat")), gold)
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  t.ok(contrast("Chat") >= 4.5)
  t.eq(select(2, contrast("{")), "#5f0087")
  t.ok(not hasColor(piece(m, "Chat"), "ink"))
end)

t.test("the first line with a setting asks for the colors, and gets them once they are here", function()
  local m = colored({ ["chat brackets"] = "coral" }, true)
  hear(m, "chat", "jord", "{Chat} Jord: one", { "{Chat} ", "" })
  t.eq(asks(m), 0)
  hearSet(m, "chat", "chat", "jord", "{Chat} Jord: two", { "{Chat} ", "" })
  hearSet(m, "chat", "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  t.eq({ asks(m), pieces(m)[1] }, { 1, "{Chat}|or_tint" })
  m.receive("Char.Display.Catalog", sent("catalog"))
  m.advance(0)
  t.eq({ asks(m), pieces(m)[1] }, { 1, "{|#ff8787" })
end)

t.test("the colors are asked for also when the game tells its settings after the first line", function()
  local m = window()
  hearSet(m, "chat", "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  t.eq(asks(m), 0)
  m.receive("Char.Display.Values", sent("values"))
  m.advance(0)
  t.eq(asks(m), 1)
end)

t.test("a line in plain words has no brackets, and its comma no color", function()
  local m = colored({ ["chat brackets"] = "coral", private = "gold", ["private brackets"] = "coral" })
  hearSet(m, "chat", "chat", "jord", "Chat, Jord: hi", { "Chat, ", "" })
  t.eq(pieces(m), { "Chat|" .. gold, ",|ink", " |" .. gold, "Jord|ink|bold", ": hi|ink" })
  hearSet(m, "private", "@old-friends", "jord", "Channel old-friends, Jord: hi", { "Channel old-friends, ", "" })
  t.eq(pieces(m)[1], "Channel old-friends|" .. gold)
  hearSet(m, "private", "@old-friends", "", "Channel old-friends Welcome!", { "Channel old-friends", "" })
  t.eq(pieces(m)[1], "Channel old-friends|" .. gold)
end)

t.test("a setting that the game's list does not have has no color", function()
  local m = colored()
  hearSet(m, "moon", "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  t.eq(pieces(m)[1], "{Chat}|ink")
end)

t.test("a line without a setting keeps the color of its tab", function()
  local m = colored({ ["chat brackets"] = "coral" })
  for _, setting in ipairs({ 5, "" }) do
    hearSet(m, setting, "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
    t.eq(pieces(m)[1], "{Chat}|or_tint", setting)
  end
  hearSet(m, nil, "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  t.eq(pieces(m)[1], "{Chat}|or_tint")
  hearSet(m, "chat", "chat", "jord", "{CHAT} Jord: hi")
  t.eq(pieces(m)[1], "{CHAT}|or_tint", "no tag")
end)

t.test("a new color reaches the lines that are there, and a gag writes nothing again", function()
  local m = colored()
  hearSet(m, "chat", "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  local cleared = m.calls.clearWindow or 0
  m.receive("Char.Display.Update", { gags = { hitting = 1 } })
  m.advance(0)
  t.eq(m.calls.clearWindow or 0, cleared)
  m.receive("Char.Display.Update", { channels = { chat = "coral" } })
  m.advance(0)
  t.eq({ m.calls.clearWindow, pieces(m)[1] }, { cleared + 1, "{Chat}|#ff8787" })
end)

t.test("the same colors sent again write nothing again", function()
  local m = colored()
  hearSet(m, "chat", "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  local cleared = m.calls.clearWindow or 0
  m.receive("Char.Display.Values", sent("values"))
  m.advance(0)
  t.eq({ m.calls.clearWindow or 0, pieces(m)[1] }, { cleared, "{Chat}|" .. gold })
end)

t.test("a game that gives no settings has nothing written again for a new color", function()
  local m = colored()
  hear(m, "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  local cleared = m.calls.clearWindow or 0
  m.receive("Char.Display.Update", { channels = { chat = "coral" } })
  m.advance(0)
  t.eq(m.calls.clearWindow or 0, cleared)
end)

t.test("brackets that the game says nothing of any more take the channel's color", function()
  local m = colored({ ["chat brackets"] = "indigo" })
  hearSet(m, "chat", "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  local values = sent("values")
  values.channels["chat brackets"] = nil
  m.receive("Char.Display.Values", values)
  m.advance(0)
  t.eq(pieces(m)[1], "{Chat}|" .. gold)
end)

t.test("a line that was not drawn before the connection ends gets its colors too", function()
  local m = colored()
  m.receive("Comm.Channel.Text", { channel = "chat", talker = "jord", text = "{Chat} Jord: hi", tag = { "{Chat} ", "" },
    setting = "chat" })
  m.disconnect()
  m.advance(0)
  t.eq({ StickMUD.state.display, pieces(m)[1] }, { nil, "{Chat}|" .. gold })
end)

t.test("the colors stay when the connection ends, also when the lines are written again", function()
  local m = colored({ ["chat brackets"] = "indigo" })
  hearSet(m, "chat", "chat", "jord", "{Chat} Jord: hi", { "{Chat} ", "" })
  m.disconnect()
  m.advance(0)
  t.eq({ StickMUD.state.display, pieces(m)[2] }, { nil, "Chat|" .. gold })
  StickMUD.theme.set{ mode = "day" }
  m.advance(0)
  t.eq(pieces(m)[1], "{|#5f0087")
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

t.test("a text size is as large as on a label, whatever a point is on this system", function()
  for dpi, points in pairs({ [72] = { 10, 14, 24 }, [96] = { 8, 11, 18 }, [120] = { 6, 8, 14 } }) do
    local m = window({ dpi = dpi })
    chatted(m, 1)
    for i, size in ipairs({ 10, 14, 24 }) do
      textSize(size)
      m.advance(1)
      local widget = m.widget("sm_chat_all")
      t.eq(widget.fontSize, points[i], dpi .. " dpi, size " .. size)
      t.ok(widget.wrap * calcFontSize("sm_chat_all") <= widget.w - 16)
    end
  end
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

t.test("the scroll bar shows once there is something to scroll, and the wrap stays the same", function()
  local m = window()
  chatted(m, 1)
  local wrap, high = m.widget("sm_chat_all").wrap, select(2, calcFontSize("sm_chat_all"))
  local rows = math.floor(m.widget("sm_chat_all").h / high)
  t.eq(m.widget("sm_chat_all").scrollBar, false)
  -- Mudlet counts the empty row after the last line.
  for i = 2, rows + 1 do
    chatted(m, 1)
    t.eq(m.widget("sm_chat_all").scrollBar, getLineCount("sm_chat_all") + 1 > rows, "line " .. i)
  end
  t.eq({ m.widget("sm_chat_all").scrollBar, m.widget("sm_chat_all").wrap }, { true, wrap })
  local enabled = m.calls.enableScrollBar
  chatted(m, 1)
  t.eq(m.calls.enableScrollBar, enabled)
  m.resize(1440, 1800)
  m.advance(1)
  t.eq(m.widget("sm_chat_all").scrollBar, false, "a higher window shows them all")
  m.resize(1440, 700)
  m.advance(1)
  t.eq(m.widget("sm_chat_all").scrollBar, true)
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
  m.enter("main", "north")
  m.advance(0)
  StickMUD.app.stop()
  t.eq(m.timerCount(), 0)
  t.eq(m.widget("sm_chat_all"), nil)
end)
