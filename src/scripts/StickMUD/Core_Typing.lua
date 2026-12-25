StickMUD.typing = StickMUD.typing or {}

local bus, timers, typing = StickMUD.bus, StickMUD.timers, StickMUD.typing

-- Mudlet leaves a command on the command line after it was sent, selected, and tells no script so. The line is watched
-- until it changes, or the same words typed once more would pass for the ones that were sent.
local function watch()
  if getCmdLine() ~= typing.sent then
    typing.sent = nil
    timers.stop("typing")
  end
end

-- Mudlet sends a line's pieces one by one: it splits at line feeds, then at the player's separator.
local function piecesOf(line)
  local separator, pieces = getCommandSeparator(), {}
  if separator ~= "" then
    line = line:gsub(separator:gsub("%p", "%%%0"), "\n")
  end
  for piece in line:gmatch("[^\n]+") do
    pieces[#pieces + 1] = piece
  end
  return pieces
end

-- A script's commands come here too. Only a line whose pieces were all entered, one after the other, was sent. Mudlet
-- puts each piece in the global "command", which an alias may then turn into something else. An alias entered once more
-- is known by the first command it made.
local function sending(_, data)
  if typing.showing == data then
    typing.showing = nil
    denyCurrentSend()
    return
  end
  local line, entered = getCmdLine(), _G.command
  if entered ~= typing.entered then
    typing.entered, typing.made = entered, data
  end
  if line ~= typing.line then
    typing.line, typing.count = line, 0
  end
  local pieces = piecesOf(line)
  if data ~= entered and data ~= typing.made or pieces[typing.count + 1] ~= entered then
    return
  end
  typing.count, typing.put = typing.count + 1, nil
  if typing.count == #pieces then
    typing.count, typing.sent = 0, line
    timers.every("typing", watch)
  end
end

-- What the player has typed and not sent yet.
function typing.text()
  local line = getCmdLine()
  return line == typing.sent and "" or line
end

-- Whether a command may go to the game now. If not, the player is told why.
function typing.mayGo()
  local why = StickMUD.state.notSignedIn()
  if why then
    echo("main", "\nNot sent. " .. why .. "\n")
  end
  return not why
end

-- Puts a command in front of what the player has typed, unless it begins with it already. Not at a password prompt,
-- where Mudlet hides what is on the command line. older holds patterns of the commands that give way to this one.
function typing.lead(command, older)
  if not typing.mayGo() then
    return
  end
  local typed, lead = typing.text(), command .. " "
  local gone
  -- What an earlier click put there gives way, so a wrong one can be put right.
  if typing.put and typed:sub(1, #typing.put) == typing.put then
    gone = #typing.put
  elseif typed == command then
    gone = #typed
  end
  for _, pattern in ipairs(older or {}) do
    gone = gone or select(2, (typed .. " "):find(pattern))
  end
  if typed:sub(1, #lead) ~= lead then
    typed = lead .. typed:sub((gone or 0) + 1)
  end
  typing.put = lead
  printCmdLine(typed)
end

-- The player's sign at which Mudlet would send this as more than one line, or nil.
function typing.splits(line)
  local separator = getCommandSeparator()
  return separator ~= "" and line:find(separator, 1, true) and separator or nil
end

-- Sends a command of ours, or gives the reason why not. The backslash keeps the game from changing it by what the
-- player has set there: a sign that splits a line, an alias, or a command put in front of each line. With show the
-- player sees the command, without the backslash: Mudlet prints a line before it asks sysDataSendRequest, so one that
-- is turned down there is only seen.
function typing.send(command, show)
  local why = StickMUD.state.notSignedIn()
  if why then
    return "Not sent. " .. why
  end
  local line = "\\" .. command
  local separator = typing.splits(line)
  if separator then
    return string.format("Not sent. Mudlet splits a line at “%s”.", separator)
  end
  local mode = getConfig("showSentText", true)
  if show or mode == "always" then
    typing.showing = command
    send(command)
    -- Without our handler it has gone out as it is.
    if typing.showing then
      typing.showing = nil
      return
    end
  end
  if mode == "always" then
    setConfig("showSentText", "never")
  end
  send(line, false)
  if mode == "always" then
    setConfig("showSentText", mode)
  end
end

-- What a click on a button does with its command. True when it was sent.
function typing.press(command, show)
  local problem = typing.send(command, show)
  if problem then
    echo("main", "\n" .. problem .. "\n")
  end
  return problem == nil
end

function typing.note(about, word)
  typing.chosen[about] = { word = word, at = timers.now() }
  bus.emit("chosen")
end

-- For what the game does not tell the state of: remembers which button was pressed last, by what it is about. The word
-- says what the press asked for, such as "Muted".
function typing.choose(command, about, word)
  if typing.press(command, true) then
    typing.last = command
    if about then
      typing.note(about, word)
    else
      bus.emit("chosen")
    end
  end
end

-- "Muted just now", or nil before the first press.
function typing.said(about)
  local press = typing.chosen[about]
  if press then
    local minutes = math.floor((timers.now() - press.at) / 60)
    return press.word .. (minutes < 1 and " just now" or minutes < 60 and string.format(" %d min ago", minutes)
      or " over an hour ago")
  end
end

local function forget()
  typing.last, typing.chosen = nil, {}
  bus.emit("chosen")
end

function typing.start()
  typing.stop()
  typing.handler = registerAnonymousEventHandler("sysDataSendRequest", sending)
  bus.on("connected", "typing", forget)
end

function typing.stop()
  if typing.handler then
    killAnonymousEventHandler(typing.handler)
  end
  timers.stop("typing")
  bus.off("typing")
  forget()
  typing.handler, typing.sent, typing.line, typing.put = nil, nil, nil, nil
end
