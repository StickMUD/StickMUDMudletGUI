StickMUD.chat = StickMUD.chat or {
  -- The last line the player saw: of each tab, and under "panel" of the whole panel.
  marks = {},
  -- The lines that were on screen, in whatever tab.
  read = setmetatable({}, { __mode = "k" }),
}

local chat = StickMUD.chat
local panels, parts = StickMUD.panels, StickMUD.parts
local settings, state, theme, typing = StickMUD.settings, StickMUD.state, StickMUD.theme, StickMUD.typing
local display = StickMUD.display

local edge, top = 12, 8
-- A console's scroll bar, and the pixel beside it.
local scrollBar = 16
-- How many lines are written again at most, how many of them above the place of a player who reads older ones, and
-- how many rows a console holds before Mudlet lets go of the oldest, and how many it takes then.
local again, above, mostRows, batch = 200, 60, 2000, 100
local settleTime = 0.3
-- How long the game takes replies to a line.
local replyTime = 3600

local tabs = {
  { id = "all", title = "All", empty = "Nobody has said anything yet. What people say to you and on your channels shows"
    .. " here." },
  { id = "guild", title = "Guild", empty = "What your guild says on its channel shows here." },
  { id = "clan", title = "Clan", empty = "What your clan says on its channel shows here." },
  { id = "tells", title = "Tells", empty = "What others tell you, and what you tell them, shows here." },
  { id = "local", title = "Local", empty = "What people say in the room with you shows here." },
  { id = "party", title = "Party", empty = "What your party says shows here." },
}

local tints = {
  guild = "spirit_tint", clan = "earth_tint", party = "earth_tint", tells = "water_tint", ["local"] = "ink",
}

local panel = { id = "chat", title = "Chat", icon = "chat", topics = { "chat", "status", "party", "settings",
  "display" } }

-- ---- The tabs -------------------------------------------------------------------------------------------------

local function exists(id)
  if id == "guild" then
    return state.status.guild ~= nil
  elseif id == "party" then
    return state.party ~= nil
  end
  return state.chat[id] ~= nil
end

-- The player's choice stays saved while its tab is not there.
local function frontTab()
  local chosen = settings.get("chat").tab
  return exists(chosen) and chosen or "all"
end

-- How a game that sends no tag begins a line on each channel, up to the talker or what follows.
local leads = {
  "^/%*.-%*/", "^[%[{<][^%]}>]*[%]}>]:?", "^@[^ ]-@", "^@%a+%-", "^Ninja >>", "^Ninja <K>", "^Fighter Officer <%+%+>",
  "^Fighter ==", "^%+<[%a ]+>%+", "^%+%a+%+", "^%*=%a+=%*", "^%(tell%)",
}

local function leadIn(text)
  for _, lead in ipairs(leads) do
    local last = select(2, text:find(lead))
    if last then
      return last
    end
  end
  return 0
end

-- The same for a line. A tag with a second part has the talker between the two, also one who has no name here.
local function leadEnd(line)
  local tag = line.tag
  if not tag then
    return leadIn(line.text)
  end
  return tag.after == "" and #tag.before or select(2, line.text:find(tag.after, #tag.before + 1, true))
end

-- Not every line names its talker apart: the player's emotes, socials and reactions do so in the text, or say "You".
local function isOwn(line)
  local who = line.who
  if not who then
    -- Somebody without a name here spoke, so what follows is what they said.
    if line.tag and line.tag.after ~= "" then
      return false
    end
    local words = line.text:sub(leadEnd(line) + 1):gsub("^:+[%w_+-]+: ", ""):gsub("^[^A-Za-z]+", "")
    if words:find("^You ") then
      return true
    end
    who = words:match("^([A-Za-z]+) ") or ""
  end
  return who:lower() == state.chatOwner
end

-- How many lines of others came after the marked one. A line that Tells showed is not new in All.
local function countNew(tab, mark)
  local lines, count = state.chat[tab], 0
  for i = #lines, 1, -1 do
    if lines[i] == mark then
      break
    elseif not isOwn(lines[i]) and not (tab == "all" and chat.read[lines[i]]) then
      count = count + 1
    end
  end
  return count
end

function panel:tabs()
  local list, front = {}, frontTab()
  for _, tab in ipairs(tabs) do
    if exists(tab.id) then
      list[#list + 1] = { id = tab.id, title = tab.title,
        badge = tab.id ~= front and countNew(tab.id, chat.marks[tab.id]) or nil }
    end
  end
  return list, front
end

local function choose(key, value)
  local choices = settings.get("chat")
  choices[key] = value
  settings.set("chat", choices)
end

function panel:pickTab(id)
  choose("tab", id)
end

function panel:options()
  local times = settings.get("chat").times
  return { { text = times and "Hide times" or "Show times", onClick = function() choose("times", not times) end } }
end

function panel:news(topic)
  if topic == "chat" then
    self.badge = countNew("all", chat.marks.panel)
    panels.tabs("chat")
  end
end

-- ---- A line ---------------------------------------------------------------------------------------------------

-- Where the talker's name is in a line, or nil. The game writes the name after the channel's, but not always: some
-- talkers are hidden, and then a name in what is said must not give them away.
local function findName(line)
  local text, tag = line.text, line.tag
  local start, after = tag and #tag.before + 1 or 1, tag and tag.after or ""
  local from = start
  while line.who do
    local first, last = text:find(line.who, from, true)
    if not first then
      return
    end
    local between = text:sub(start, first - 1)
    if (tag or line.tab ~= "party") and between:find("[%w%)]: ") then
      return
    elseif after ~= "" and between:find(after, 1, true) then
      return
    elseif text:sub(last + 1, last + #after) == after
      and not (line.who:find("%a$") and text:find("^%a", last + 1)) then
      return first, last
    end
    from = last + 1
  end
end

-- How much of a line without a name says where it comes from: "{CHAT}", or "Rowena tells you:". An away message stands
-- in brackets before the colon, and may hold colons and brackets of its own.
local function leadOf(line)
  local text, last = line.text, leadEnd(line)
  if line.tab == "tells" and last == 0 then
    if text:find("^You %a+ %a+ %(") then
      last = select(2, text:find("^You %a+ %a+ %b():")) or select(2, text:find("):", 1, true))
    else
      last = text:find(":", 1, true)
    end
  end
  return last or #text
end

-- What still belongs to the lead after the name, as in "[Newbie Tam]" and "Genin Rina > Ninja >>".
local closings = { "^[%]}>%+=%*]+", "^ > Ninja >>", "^ <K>", "^ %[Council%]" }

local function closingFrom(line, from)
  local text = line.text
  if line.tag then
    return from - 1 + #line.tag.after
  elseif line.tab == "tells" then
    return math.max(leadOf(line), from - 1)
  end
  for _, closing in ipairs(closings) do
    local last = select(2, text:find(closing, from))
    if last then
      return last
    end
  end
  return from - 1
end

local function canTalk(line)
  -- The command mort only calls for help, and takes no words.
  if not line.command or line.channel == "mort" then
    return false
  end
  for _, channel in ipairs(state.channels) do
    if channel.name == line.channel then
      return not channel.caption:find("listen only", 1, true)
    end
  end
  return true
end

local noReplies = { broadcast = true, event = true, info = true, kingdom = true, mort = true, Party = true }

-- The command that answers a line, or nil. A game that gives no ids finds the talker's last line by the name. One
-- that sends tags gives them, and a line without an id then takes no reply.
local function replyTo(line, named)
  local target = line.replyId
  if not target and named and not line.tag and not line.game.givesIds and canTalk(line)
    and not noReplies[line.channel] then
    target = line.who:match("^[A-Za-z]+$")
  end
  if target and line.channel:find("^[@&]?[A-Za-z0-9_-]+$") then
    return "channel " .. line.channel .. " reply " .. target
  end
end

local function commandPattern(command)
  return "^" .. command:gsub("%p", "%%%0") .. " "
end

-- What a reply on this line's channel begins with, whichever line it answers.
local function replyPattern(line)
  return commandPattern("channel " .. line.channel .. " reply") .. "%S+ "
end

local function tooOld(line)
  return StickMUD.timers.now() - line.time >= replyTime
end

-- What the game takes for a bracket in a channel's tag: every ASCII sign but a letter, a digit or a space.
local signs = "[!-/:-@[-`{-~]+"

-- The player's color settings, once the game has sent them with what its colors are.
local function gameColors()
  return state.displayCatalog and state.display and state.display.channels
end

-- The color that a setting has, or false.
local function colorOf(setting)
  return display.hex(display.look("channels", setting).color) or false
end

-- The game's colors are made for its own window. Here one goes as far toward our ink as it takes to read it.
local function readable(hex)
  local ink, field = theme.color("ink"), theme.color("field")
  hex = hex or ink
  local near, part = hex, 0
  while theme.contrast(near, field) < 4.5 and part < 1 do
    part = part + 0.1
    near = theme.between(hex, ink, part)
  end
  return near
end

-- What a line's tag is drawn in: the name of a color of ours, or the game's own two, for the words and for the signs.
local function paintOf(line)
  local channels = line.setting and gameColors()
  if channels then
    line.colors = { words = colorOf(line.setting), signs = colorOf(line.setting .. " brackets") }
  end
  -- The line keeps them for when the connection has ended.
  if line.colors then
    -- "Chat, " is a tag in plain words, and "Chat" that of a notice. It has no brackets, and its comma has no color.
    local before = line.tag.before
    local plainly = line.tag.after == "" and (before:find(", $") or before:find("^%a.*%w$"))
    return { words = readable(line.colors.words), signs = readable(not plainly and line.colors.signs),
      pattern = plainly and ",%s*$" or signs }
  end
  return tints[line.tab] or "or_tint"
end

-- Calls draw with each piece of a text that has a color of its own. paint is one of paintOf.
local function eachPiece(name, paint, text, draw)
  local function one(hex, piece)
    if piece ~= "" then
      setFgColor(name, theme.numbers(hex))
      draw(piece)
    end
  end
  if type(paint) == "string" or paint.words == paint.signs then
    one(paint.words or theme.color(paint), text)
    return
  end
  local from = 1
  while from <= #text do
    local first, last = text:find(paint.pattern, from)
    first, last = first or #text + 1, last or #text
    one(paint.words, text:sub(from, first - 1))
    one(paint.signs, text:sub(first, last))
    from = last + 1
  end
end

-- Plain text only: nothing in it is read as a color or a link.
local function plain(name, text)
  -- Mudlet 5.1.2 throws away a text with this in it and prints its own examples in the game window.
  local trap = text:find("!osc8-docs", 1, true)
  if trap then
    echo(name, text:sub(1, trap))
    plain(name, text:sub(trap + 1))
  else
    echo(name, text)
  end
end

local function say(name, paint, text)
  eachPiece(name, paint, text, function(piece) plain(name, piece) end)
end

local function link(name, paint, text, hint, onClick)
  eachPiece(name, paint, text, function(piece) echoLink(name, piece, onClick, hint, true) end)
end

-- When the console is full Mudlet takes away the oldest rows, a batch at a time.
local function rowsSince(name, before)
  return (getLineCount(name) - before - 1) % batch + 1
end

-- Some channels have their sign after the name: "Genin Rina > Ninja >>".
local function signAfter(line, closing)
  if line.tag then
    return not line.tag.before:find("%S")
  end
  return closing:find("%a") ~= nil
end

-- Where the channel's sign is in what comes before a name or after it.
local function findSign(text, line)
  local tag = line.tag
  if tag then
    local sign = (signAfter(line) and tag.after or tag.before):match("^%s*(.-)%s*$")
    if sign ~= "" then
      return text:find(sign, 1, true)
    end
    return
  end
  local from = text:find("%S")
  if from then
    local last = leadIn(text:sub(from))
    return from, last > 0 and from + last - 1 or text:find("%s*$") - 1
  end
end

-- Writes what comes before a name or after it. The channel's sign in it is a link when the player can talk there.
local function writeSign(name, paint, text, line)
  local from, last = findSign(text, line)
  if from and canTalk(line) then
    say(name, paint, text:sub(1, from - 1))
    link(name, paint, text:sub(from, last), "Talk on " .. line.channel,
      function() typing.lead(line.command, { replyPattern(line) }) end)
    text = text:sub(last + 1)
  end
  say(name, paint, text)
end

local showBar

local function lead(console, line, command)
  if not tooOld(line) then
    typing.lead(command, { replyPattern(line), line.command and commandPattern(line.command) })
    return
  end
  local name, before = console.name, getLineCount(console.name)
  say(name, "dim", "No reply: that line is over an hour old.")
  echo(name, "\n")
  -- It belongs to no line, but the place of a player who reads older ones is counted in rows.
  console.rows[console.last] = console.rows[console.last] + rowsSince(name, before)
  showBar(console)
end

-- Writes a line, and notes how many rows it fills.
local function write(console, line, times)
  local name, text, before = console.name, line.text, getLineCount(console.name)
  local paint = paintOf(line)
  if times then
    say(name, "dim", os.date("%H:%M ", line.time))
  end
  local first, last = findName(line)
  local named = first ~= nil
  local closed = named and closingFrom(line, last + 1) or leadOf(line)
  local opening, closing = text:sub(1, named and first - 1 or closed), named and text:sub(last + 1, closed) or ""
  local title = ""
  if type(paint) == "table" then
    -- The game writes a title as a part of the name, so what stands before the name is taken for one.
    opening, closing = line.tag.before, line.tag.after
    title = text:sub(#opening + 1, named and first - 1 or closed - #closing)
  end
  local after = closing ~= "" and signAfter(line, closing)
  local writeBefore, writeAfter = after and say or writeSign, after and writeSign or say
  writeBefore(name, paint, opening, line)
  setBold(name, true)
  say(name, "ink", title)
  if named then
    link(name, "ink", line.who, "About " .. line.who, function() StickMUD.card.open(line.who) end)
  end
  setBold(name, false)
  writeAfter(name, paint, closing, line)
  say(name, "ink", text:sub(closed + 1))
  local command = replyTo(line, named)
  if command and not tooOld(line) then
    echo(name, "  ")
    link(name, "dim", "reply", "Reply to " .. (named and line.who or "this line"),
      function() lead(console, line, command) end)
  end
  echo(name, "\n")
  console.rows[line] = rowsSince(name, before)
end

-- ---- The consoles ---------------------------------------------------------------------------------------------

-- Which line is the lowest in view, when the player has scrolled up to read. nil at the end.
local function placeIn(console, lines, last)
  local row, bottom = getLineCount(console.name), getScroll(console.name)
  if bottom >= row then
    return
  end
  for i = last, 1, -1 do
    row = row - (console.rows[lines[i]] or 0)
    if row < bottom then
      return i
    end
  end
  return 1
end

-- Clearing a console takes the player to its end, so the place has to be found again.
local function returnTo(console, lines, place)
  local row = getLineCount(console.name)
  for i = place + 1, #lines do
    row = row - console.rows[lines[i]]
  end
  scrollTo(console.name, math.max(row, 0))
end

local function writeAll(console, lines, last, times)
  local place = last and placeIn(console, lines, last)
  local field = { theme.numbers(theme.color("field")) }
  clearWindow(console.name)
  setBackgroundColor(console.name, unpack(field))
  setBgColor(console.name, unpack(field))
  local first = #lines - again + 1
  if place then
    first = math.min(first, place - above)
  end
  for i = math.max(first, 1), #lines do
    write(console, lines[i], times)
  end
  if place then
    returnTo(console, lines, place)
  end
end

-- Whether the console's lines have other colors than the settings, which are nil when there are none to go by.
local function outdated(console, channels)
  for id, value in pairs(channels or {}) do
    if not console.channels or console.channels[id] ~= value then
      return true
    end
  end
  return false
end

local function indexOf(lines, line)
  for i = #lines, 1, -1 do
    if lines[i] == line then
      return i
    end
  end
end

local function make(self, tab)
  local console = Geyser.MiniConsole:new({ name = "sm_chat_" .. tab, x = edge, y = top, width = 10, height = 10,
    fontSize = theme.points(self.textSize), scrollBar = true }, self.box)
  console:setFont(theme.font("mono"))
  setConsoleBufferSize(console.name, mostRows, batch)
  setWindowWrapHangingIndent(console.name, 2)
  console.rows = setmetatable({}, { __mode = "k" })
  self.consoles[tab] = console
  parts.styleProfile()
  parts.raisePopup()
  return console
end

-- Mudlet wraps only new text, so a new width or size means writing all again. That waits until a drag has ended.
local function settle(self, shape)
  if self.waiting == shape then
    return
  end
  chat.stop()
  self.waiting = shape
  chat.timer = tempTimer(settleTime, function()
    chat.timer = nil
    self.waiting, self.settled = nil, true
    panels.refresh("chat")
  end)
end

-- Mudlet shows a bar as high as the console while all rows fit. The wrap always leaves room for it.
function showBar(console)
  local high = select(2, calcFontSize(console.name))
  -- It counts the empty row after the last line too.
  local needed = getLineCount(console.name) + 1 > math.floor(console:get_height() / high)
  if needed ~= console.scrollBar then
    if needed then
      console:enableScrollBar()
    else
      console:disableScrollBar()
    end
  end
end

-- Brings a tab's console up to date with its lines.
local function update(self, tab, lines)
  local console = self.consoles[tab] or make(self, tab)
  local size = theme.points(self.textSize)
  parts.place(console, edge, top, self.w - edge, self.h - top)
  if console.size ~= size then
    console.size = size
    console:setFontSize(size)
  end
  local columns = math.max(math.floor((self.w - edge - scrollBar) / calcFontSize(console.name)), 1)
  if columns ~= console.columns then
    console.columns = columns
    setWindowWrap(console.name, columns)
  end

  local times = settings.get("chat").times
  -- The first line with an id ends the replies by name, also on the lines before it.
  local look, shape = theme.mode .. tostring(times) .. tostring(state.idGames), columns .. " " .. size
  local last = indexOf(lines, console.last)
  local fits = console.shape == shape
  local channels = state.game.givesSettings and gameColors() or nil
  if not last or #lines - last > again or console.look ~= look or outdated(console, channels)
    or not fits and (self.settled or tab ~= self.front) then
    writeAll(console, lines, last, times)
    console.look, console.shape, console.channels = look, shape, channels
  else
    if not fits then
      settle(self, shape)
    end
    for i = last + 1, #lines do
      write(console, lines[i], times)
    end
  end
  console.last = lines[#lines]
  showBar(console)
end

-- What is in front now has been seen.
local function markRead(tab, lines)
  for i = #lines, 1, -1 do
    if chat.read[lines[i]] then
      break
    end
    chat.read[lines[i]] = true
  end
  chat.marks[tab], chat.marks.panel = lines[#lines], state.chat.all[#state.chat.all]
end

-- ---- The panel ------------------------------------------------------------------------------------------------

function panel:build(box)
  self.consoles, self.front, self.waiting, self.settled = {}, nil, nil, nil
  self.empty = parts.label(box, "empty", { edge, top, 10, 10 }, "dim")
end

function panel:draw()
  local tab = frontTab()
  local lines = state.chat[tab]
  if state.game.givesSettings then
    state.askDisplay()
  end
  if #lines > 0 then
    update(self, tab, lines)
  end
  for id, console in pairs(self.consoles) do
    parts.shown(console, id == tab and #lines > 0)
  end
  parts.shown(self.empty, #lines == 0)
  for _, one in ipairs(tabs) do
    if one.id == tab and #lines == 0 then
      local words, count = parts.wrap(one.empty, self.w - 2 * edge, self.textSize)
      parts.place(self.empty, edge, top, self.w - 2 * edge, math.ceil(count * self.textSize * 1.6))
      parts.write(self.empty, words, self.textSize)
    end
  end
  self.front, self.settled = tab, nil
  markRead(tab, lines)
  self.badge = nil
  panels.tabs("chat")
end

function chat.stop()
  if chat.timer then
    killTimer(chat.timer)
    chat.timer = nil
  end
end

panels.register(panel)
