StickMUD.typing = StickMUD.typing or {}

local typing = StickMUD.typing

-- Mudlet leaves a command on the command line after it was sent, selected, and tells no script so. The line is watched
-- until it changes, or the same words typed once more would pass for the ones that were sent.
local watchTime = 0.1

local function watch()
  typing.timer = nil
  if getCmdLine() == typing.sent then
    typing.timer = tempTimer(watchTime, watch)
  else
    typing.sent = nil
  end
end

local function piecesOf(line)
  local separator, pieces, from = getCommandSeparator(), {}, 1
  while separator ~= "" do
    local first, last = line:find(separator, from, true)
    if not first then
      break
    elseif first > from then
      pieces[#pieces + 1] = line:sub(from, first - 1)
    end
    from = last + 1
  end
  if from <= #line then
    pieces[#pieces + 1] = line:sub(from)
  end
  return pieces
end

-- A script's commands come here too. Only a line whose pieces were all entered, one after the other, was sent. Mudlet
-- puts each piece in the global "command", which an alias may then turn into something else.
local function sending(_, data)
  local line, entered = getCmdLine(), _G.command
  local fromPlayer = data == entered or entered ~= typing.entered
  typing.entered = entered
  if line ~= typing.line then
    typing.line, typing.count = line, 0
  end
  local pieces = piecesOf(line)
  if not fromPlayer or pieces[typing.count + 1] ~= entered then
    return
  end
  typing.count, typing.put = typing.count + 1, nil
  if typing.count == #pieces then
    typing.count, typing.sent = 0, line
    typing.timer = typing.timer or tempTimer(watchTime, watch)
  end
end

-- What the player has typed and not sent yet.
function typing.text()
  local line = getCmdLine()
  return line == typing.sent and "" or line
end

-- Puts a command in front of what the player has typed, unless it begins with it already.
function typing.lead(command)
  local typed, lead = typing.text(), command .. " "
  -- What an earlier click put there gives way, so a wrong one can be put right.
  if typing.put and typed:sub(1, #typing.put) == typing.put then
    typed = typed:sub(#typing.put + 1)
  elseif typed == command then
    typed = ""
  end
  if typed:sub(1, #lead) ~= lead then
    typed = lead .. typed
  end
  typing.put = lead
  printCmdLine(typed)
end

function typing.start()
  typing.stop()
  typing.handler = registerAnonymousEventHandler("sysDataSendRequest", sending)
end

function typing.stop()
  if typing.handler then
    killAnonymousEventHandler(typing.handler)
  end
  if typing.timer then
    killTimer(typing.timer)
  end
  typing.handler, typing.timer, typing.sent, typing.line, typing.put = nil, nil, nil, nil, nil
end
