-- At the name or password prompt the game takes any line for a name or a password, and five wrong ones lock the account.
local t = require("harness")
local fixtures = require("fixtures")

local refusal, unsure = "Not sent. You are not signed in.", "Not sent. The game has not said yet who you are."
local typed = "half a name"
local idOfFirst = "d87cd4035032a30bb9ebe9d6001719135d0e920f"

-- Which panels are in front, so that all of them are once.
local fronts = {
  { "map", "chat", "character", "players" }, { "room", "chat", "effects", "party" }, { "bag", "chat", "skills", "events" },
}
local drawers = { "help", "settings", "sound", "support", "flair" }

local function receiveAll(m)
  m.receive("Char.Name", fixtures["Char.Name"])
  for name, body in pairs(fixtures) do
    if name:find("%.") and not name:find("^Client") and name ~= "Core.Goodbye" and name ~= "Char.Name" then
      m.receive(name, body)
    end
  end
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { level = 88, title = "the Wary" }))
  m.receive("Char.Flair", t.copy(fixtures["Char.Flair"], { tier = 9, tier_name = "God-like" }))
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { details = { "bank", "shop" } }))
  m.receive("Room.Players", { { name = "orin", fullname = "Orin is here" } })
  m.receive("Game.Players.List", { { name = "orin", level = 61, race = "dwarf", guild = "fighter", gender = "male" } })
  m.receive("Comm.Channel.List", { { name = "newbie", caption = "Newbie channel", command = "newbie" } })
  m.receive("Comm.Channel.Text", { channel = "newbie", talker = "orin", text = "[Newbie Orin] find a shop" })
  m.receive("Comm.Channel.Text", { channel = "Tell", talker = "orin", text = "Orin tells you: hello" })
  m.advance(2)
end

local function ofPopup(name)
  return name:find("^sm_over") or name:find("^sm_popup")
end

-- A click as a player can make it: a popup that lies over the widget is closed first.
local function press(m, name)
  local done, problem = pcall(m.click, name)
  if not done and ofPopup(problem:match("is covered by '(.*)'") or "") and not ofPopup(name) then
    m.command("Escape")
    local now = m.widget(name)
    if not (now and now.visible) then
      return
    end
    done, problem = pcall(m.click, name)
  end
  t.ok(done or problem:find("does nothing", 1, true) or problem:find("the mouse goes through", 1, true), problem)
end

-- Left clicks on all that is on screen, or on the part with these names, and on what those clicks bring up.
local function clickAll(m, names)
  for _ = 1, 2 do
    for _, one in ipairs(m.widgets()) do
      local now = one.name:find(names or "") and m.widget(one.name)
      if now and now.visible and now.kind == "label" then
        press(m, one.name)
        m.advance(0.3)
      elseif now and now.visible and now.kind == "miniconsole" then
        for _, echo in ipairs(now.echoes) do
          if echo.command then
            echo.command()
            m.advance(0.3)
          end
        end
      end
    end
  end
end

-- Clicks through the whole GUI, and gives all that went to the game and all that was put on the command line.
local function clickThrough(options, prepare)
  local all = { sent = {}, asked = {}, line = {}, told = 0 }
  for _, front in ipairs(fronts) do
    for _, mode in ipairs({ "full", "quiet" }) do
      local m = t.mudlet(t.copy(options, { width = 1920, height = 1080 }))
      m.start()
      StickMUD.settings.set("mode", mode)
      prepare(m)
      for _, id in ipairs(front) do
        StickMUD.panels.show(id)
      end
      m.advance(2)
      local sent, asked = #m.sent, #m.gmcpSent
      printCmdLine(typed)
      local put = printCmdLine
      printCmdLine = function(text, own)
        -- With two, the first is the name of a line of ours.
        all.line[own or text] = not own or nil
        put(text, own)
      end
      clickAll(m, "^sm_chat_")
      for _, id in ipairs(front) do
        clickAll(m, "^sm_panel_" .. id)
      end
      for _, id in ipairs(drawers) do
        -- A click in the one before may have opened it.
        if not StickMUD.panels.isVisible(id) then
          StickMUD.panels.open(id)
        end
        m.advance(1.1)
        clickAll(m, "^sm_panel_" .. id)
      end
      StickMUD.card.open("Orin")
      m.advance(0.3)
      clickAll(m, "^sm_popup")
      clickAll(m)
      for i = sent + 1, #m.sent do
        all.sent[m.sent[i]] = true
      end
      for i = asked + 1, #m.gmcpSent do
        all.asked[m.gmcpSent[i]] = true
      end
      for _, echo in ipairs(m.main().echoes) do
        all.told = all.told + (echo.plain:find("Not sent.", 1, true) and 1 or 0)
        all.words = all.words or echo.plain:match("Not sent%.[^\n]*")
      end
    end
  end
  return all
end

local prompts = {
  ["at the name prompt"] = { {}, function(m) m.connect() end, refusal },
  ["at the prompts after a dropped link, with the chat still there"] = { {}, function(m)
    m.connect()
    receiveAll(m)
    m.disconnect()
    m.advance(2)
    m.connect()
  end, refusal },
  ["after the game closed the connection"] = { {}, function(m)
    m.connect()
    receiveAll(m)
    m.receive("Core.Goodbye", "Goodbye, adventurer")
  end, refusal },
  ["with the link down"] = { { connected = false }, function() end, refusal },
  ["with the link down after a session"] = { {}, function(m)
    m.connect()
    receiveAll(m)
    m.disconnect()
  end, refusal },
  ["after an install at a prompt"] = { {}, function() end, unsure },
}

for case, about in pairs(prompts) do
  t.test("no click sends anything " .. case, function()
    local all = clickThrough(about[1], about[2])
    t.eq({ all.sent, all.asked, all.line }, { {}, {}, {} })
    t.ok(all.told > 0, "nothing was refused")
    t.eq(all.words, about[3])
  end)
end

t.test("signed in, every button still sends its command", function()
  local all = clickThrough({}, function(m)
    m.connect()
    receiveAll(m)
  end)
  t.eq(all.told, 0)
  local commands = table.keys(all.sent)
  table.sort(commands)
  t.eq(commands, {
    "\\area", "\\balance", "\\east", "\\equipment", "\\finger orin", "\\flair banner wind", "\\flair card wind",
    "\\flair crest winter", "\\flair edge winter", "\\flair frame thorns", "\\flair name winter",
    "\\flair scene wind", "\\flair show off", "\\flair sweep winter", "\\look at " .. idOfFirst, "\\media",
    "\\media ambience off", "\\media ambience on", "\\media mute combat", "\\media mute comm", "\\media mute event",
    "\\media mute fishing", "\\media mute status", "\\media mute ui", "\\media mute world", "\\media off", "\\media on",
    "\\media unmute combat", "\\media unmute comm", "\\media unmute event", "\\media unmute fishing",
    "\\media unmute status", "\\media unmute ui", "\\media unmute world", "\\party help", "\\party invite orin",
    "\\quests", "\\score guild", "\\session status", "\\south", "\\where orin",
  })
  t.eq(all.line, { ["newbie " .. typed] = true, ["channel newbie reply Orin " .. typed] = true,
    ["title " .. typed] = true })
end)

local function said(m)
  local last = m.main().echoes[#m.main().echoes]
  return last and last.plain:match("^%s*(.-)%s*$")
end

t.test("before the sign-in the speaker says why it sends nothing, and keeps its state", function()
  local m = t.mudlet{}
  m.start()
  m.connect()
  local tip = m.widget("sm_rail_sound").tooltip
  m.click("sm_rail_sound")
  t.eq({ m.sent, m.printed, said(m) }, { {}, {}, refusal })
  t.eq({ m.widget("sm_rail_sound").tooltip, StickMUD.typing.said("all sound") }, { tip })
  m.enter("main", "media off")
  t.eq(m.widget("sm_rail_sound").tooltip, tip, "typed at the prompt it is a name")
  m.receive("Char.Name", fixtures["Char.Name"])
  m.advance(1)
  t.has(m.widget("sm_strip_note").text, "Waiting for the game")
  m.click("sm_rail_sound")
  t.eq(m.sent, { "media off", "\\media off" })
  t.has(m.widget("sm_rail_sound").tooltip, "Turn sound on.")
end)

t.test("nothing goes out after the game's goodbye, also when a last message still names the character", function()
  local m = t.mudlet{}
  m.start()
  m.connect()
  receiveAll(m)
  m.receive("Core.Goodbye", "Goodbye, adventurer")
  m.receive("Char.Status", fixtures["Char.Status"])
  m.click("sm_rail_sound")
  t.eq({ m.sent, said(m) }, { {}, refusal })
end)

-- An install or update sees no sign-in, and the game may take five seconds to answer.
t.test("a player who is signed in during an install is never told that they are not", function()
  local m = t.mudlet{ width = 1920, height = 1080 }
  m.raise("sysInstallPackage", "StickMUD", "/x")
  StickMUD.panels.show("party")
  m.advance(4)
  t.has(m.gmcpSent[1], 'Core.Supports.Add ["Core 1","Char 1"')
  m.click("sm_rail_sound")
  t.eq({ m.sent, said(m) }, { {}, unsure })
  StickMUD.card.open("Orin")
  m.advance(1)
  for _, one in ipairs(m.widgets()) do
    t.ok(not (one.visible and tostring(one.text):lower():find("not signed in", 1, true)), one.name)
  end
  t.eq(m.widget("sm_strip_note").text:gsub("<[^>]*>", ""), "Waiting for the game")
  m.command("Escape")
  receiveAll(m)
  m.click("sm_rail_sound")
  t.eq(m.sent, { "\\media off" })
  m.disconnect()
  m.connect()
  m.click("sm_rail_sound")
  t.eq({ m.sent, said(m) }, { { "\\media off" }, refusal }, "at the next sign-in it is known")
  m = t.mudlet{}
  m.start()
  m.disconnect()
  m.click("sm_rail_sound")
  t.eq({ m.sent, said(m) }, { {}, refusal }, "the link dropped before the answer")
end)

local gmcpOff = "GMCP is off, so the game cannot tell the GUI who you are. Turn it on in Mudlet's settings, under"
  .. " Connection, Game protocols, and then reconnect."

t.test("with GMCP turned off in Mudlet the GUI says that, and where to turn it on", function()
  for _, install in ipairs({ true, false }) do
    local m = t.mudlet{ gmcp = false, connected = install }
    m.start()
    if not install then
      m.connect()
    end
    m.advance(10)
    t.has(m.widget("sm_strip_note").text, "GMCP is off in Mudlet")
    m.click("sm_rail_sound")
    t.eq({ m.sent, m.gmcpSent, said(m) }, { {}, {}, "Not sent. " .. gmcpOff })
    StickMUD.card.open("Orin")
    m.advance(1)
    t.has(m.widget("sm_popup_who").text:gsub("<br>", " "), "GMCP is off")
    m.command("Escape")
    m.disconnect()
    m.advance(0)
    t.has(m.widget("sm_strip_note").text, "Not connected")
    m.setGmcp(true)
    m.connect()
    m.click("sm_rail_sound")
    t.eq({ m.sent, said(m) }, { {}, refusal })
    receiveAll(m)
    m.setGmcp(false)
    m.click("sm_rail_sound")
    t.eq(m.sent, { "\\media off" }, "GMCP goes on until the connection ends")
  end
  local m = t.mudlet{ gmcp = false, os = "android", width = 400, height = 760 }
  m.start()
  t.has(m.widget("sm_phone_note").text, "GMCP is off in Mudlet")
end)

t.test("nor does the bar on a phone say so", function()
  local m = t.mudlet{ os = "android", width = 400, height = 760 }
  m.raise("sysInstallPackage", "StickMUD", "/x")
  t.has(m.widget("sm_phone_note").text, "Waiting for the game")
  m.disconnect()
  t.has(m.widget("sm_phone_note").text, "Not connected")
  m.connect()
  t.has(m.widget("sm_phone_note").text, "Not signed in")
end)
