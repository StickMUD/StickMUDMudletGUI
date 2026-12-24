local t = require("harness")
local fixtures = require("fixtures")

local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."

local north, area = "sm_panel_map_exit_north", "sm_panel_map_area"

local function window(options)
  local m = t.mudlet(options)
  m.start()
  m.connect()
  m.receive("Char.Name", fixtures["Char.Name"])
  m.receive("Room.Info", t.copy(fixtures["Room.Info"], { exits = { north = 8 } }))
  m.advance(0)
  return m
end

t.test("a button's command goes out so that nothing the player has set in the game can change it", function()
  local m = window()
  m.click(north)
  m.click(area)
  m.click("sm_rail_sound")
  t.eq(m.sent, { "\\north", "\\area", "\\media off" })
end)

t.test("the player sees the command itself, as they would type it", function()
  local m = window()
  m.click(north)
  t.eq(m.printed, { "north" })
  StickMUD.typing.press("balance")
  t.eq(m.printed, { "north" }, "one that was quiet stays so")
  t.eq(m.sent, { "\\north", "\\balance" })
end)

t.test("Mudlet's own choice of what to show of sent commands holds, and stays as it was", function()
  for mode, seen in pairs({ always = { "north", "balance" }, never = {}, script = { "north" } }) do
    local m = window{ showSentText = mode }
    m.click(north)
    StickMUD.typing.press("balance")
    t.eq(m.printed, seen, mode)
    t.eq(m.sent, { "\\north", "\\balance" }, mode)
    t.eq(getConfig("showSentText", true), mode)
  end
end)

t.test("a command that Mudlet would split is not sent, and the game's window says why", function()
  for _, separator in ipairs({ "o", " ", "\\" }) do
    local m = window{ separator = separator }
    local before = #m.main().echoes
    StickMUD.typing.press("look at " .. ("0"):rep(40), true)
    t.eq({ m.sent, m.printed }, { {}, {} })
    t.eq(#m.main().echoes, before + 1)
    t.has(m.main().text, "Not sent. Mudlet splits a line at “" .. separator .. "”.")
  end
  local m = window{ separator = "" }
  m.click(north)
  t.eq(m.sent, { "\\north" })
end)

t.test("the speaker knows the player's own command, with and without a backslash", function()
  local m = window()
  for _, line in ipairs({ "media off", "media on", "\\media off", "\\media on" }) do
    m.enter("main", line)
    t.eq(StickMUD.sound.known, line:match("%a+$"), line)
  end
end)

t.test("a click does not make unsent words of the same kind pass for sent ones", function()
  local m = window()
  m.enter("main", "north")
  printCmdLine("")
  m.advance(1)
  printCmdLine("north")
  m.click(north)
  t.eq(StickMUD.typing.text(), "north")
  StickMUD.typing.lead("title")
  t.eq(getCmdLine(), "title north")
end)

t.test("a click is taken back by no handler of ours when the GUI has stopped", function()
  local m = window()
  StickMUD.app.stop()
  StickMUD.typing.press("north", true)
  t.eq({ m.sent, m.printed }, { { "north" }, { "north" } }, "once, though plain")
  m.start()
  m.enter("main", "north")
  t.eq(#m.sent, 2, "what the player types later is sent")
end)

t.test("no script sends a command to the game by itself", function()
  local listing = io.popen('grep -nE "(^|[^.a-z])send\\(" "' .. root .. '"/src/scripts/StickMUD/*.lua')
  local found = {}
  for line in listing:lines() do
    found[#found + 1] = not line:find("Core_Typing.lua", 1, true) and line or nil
  end
  listing:close()
  t.eq(found, {})
end)
