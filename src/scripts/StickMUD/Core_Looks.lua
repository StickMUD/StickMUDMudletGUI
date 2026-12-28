-- The one file that talks to the supporter service, which knows how players look: their heart, words and flair. It does
-- so only after Char.Look has named the service, and until Char.Flair or the end of the connection.
StickMUD.looks = StickMUD.looks or {
  handlers = {},
  -- The ids that are on screen, by who shows them.
  shown = {},
  -- The number of the last request. An update of the package must not use one twice, so they begin with the time.
  number = math.floor(getEpoch() * 1000) % 1000000000,
}

local looks = StickMUD.looks
local state, timers = StickMUD.state, StickMUD.timers

-- In seconds, but for the first.
local idsInRequest, patience, freshFor, firstWait, longestWait = 100, 20, 120, 60, 600

local function list(v)
  return type(v) == "table" and v or {}
end

-- Without the slash at its end, or nil when it is none of ours. A pass goes there, so nothing else may.
local function checked(address)
  local base = type(address) == "string" and address:gsub("/$", "") or ""
  if base == "https://stickmud.com" or base:find("^https://[a-z0-9-]+%.stickmud%.com$")
    or base:find("^http://127%.0%.0%.1:[0-9]+$") or base:find("^http://localhost:[0-9]+$") then
    return base
  end
end

-- Whether that many seconds are over since then. A time in the future shows that the computer's clock was put back.
local function over(since, seconds)
  local now = timers.now()
  return now < since or now - since >= seconds
end

-- ---- One request at a time --------------------------------------------------------------------------------------

local tick

local function watch()
  if looks.base and (looks.current or looks.queue[1] or next(looks.shown)) then
    timers.every("looks", tick)
  else
    timers.stop("looks")
  end
end

-- Mudlet's events name a request only by its address. What follows the # is not sent, and comes back with the event.
local function sendNext()
  if looks.current or not looks.queue[1] then
    return
  end
  local one = table.remove(looks.queue, 1)
  looks.number = looks.number + 1
  local address = string.format("%s%s#%d", looks.base, one.path, looks.number)
  -- Refused until Mudlet has taken it, so that an error in a call ends it too.
  one.address, one.sent, one.refused = address, timers.now(), true
  looks.current = one
  watch()
  local headers = { Authorization = one.pass and "Bearer " .. one.pass or nil }
  local taken, used
  if one.method == "PUT" then
    headers["Content-Type"] = "application/json"
    taken, used = putHTTP(one.body, address, headers)
  else
    taken, used = getHTTP(address, headers)
  end
  if taken then
    -- As Mudlet writes it, and as the event will have it.
    one.address, one.refused = used, false
  end
end

-- how is "done" or "failed". The next request goes out after it, as it may ask for something more urgent.
local function finish(how, what)
  local one = looks.current
  looks.current = nil
  one[how](what)
  if looks.base then
    sendNext()
  end
  watch()
end

-- method is "GET" or "PUT", and path begins with a slash. options: pass, body (a text), done(data) with the object that
-- came, and failed(inTime), with false when none came in time. One of the two is called, once and never at once, unless
-- leave() comes first. While the service is off it does nothing.
function looks.request(method, path, options)
  if not looks.base then
    return
  end
  local queue, at = looks.queue, 1
  while queue[at] and (queue[at].pass or not options.pass) do
    at = at + 1
  end
  table.insert(queue, at, { method = method, path = path, pass = options.pass, body = options.body,
    done = options.done, failed = options.failed })
  sendNext()
end

local function isCurrent(address)
  return looks.current ~= nil and looks.current.address == address
end

local function answered(_, address, body)
  if isCurrent(address) then
    local read, data = pcall(yajl.to_value, body)
    if read and type(data) == "table" and data[1] == nil then
      finish("done", data)
    else
      finish("failed", true)
    end
  end
end

local function failed(_, _, address)
  if isCurrent(address) then
    finish("failed", true)
  end
end

-- ---- Looks ------------------------------------------------------------------------------------------------------

local function read(sent)
  sent = list(sent)
  local marks = {}
  for _, mark in ipairs(list(sent.marks)) do
    marks[mark] = true
  end
  return { heart = marks.heart or false, line = marks.line or false, words = state.wordsOf(sent.words),
    flair = state.lookOf(sent.flair) }
end

-- The ids on screen whose look is not known or too old, as many as go into one request.
local function due()
  local ids, seen = {}, {}
  for _, shown in pairs(looks.shown) do
    for _, id in ipairs(shown) do
      local known = looks.known[id]
      if #ids < idsInRequest and not seen[id] and (not known or over(known.at, freshFor)) then
        seen[id] = true
        ids[#ids + 1] = id
      end
    end
  end
  return ids
end

local function ask()
  if not looks.base or looks.asking then
    return
  end
  -- The wait is never longer than it was meant to be, also when the clock was put back.
  looks.again = math.min(looks.again, timers.now() + (looks.wait or 0))
  if timers.now() < looks.again then
    return
  end
  local ids = due()
  if not ids[1] then
    return
  end
  looks.asking = true

  local function missed()
    looks.asking = false
    looks.wait = looks.wait and math.min(looks.wait * 2, longestWait) or firstWait
    looks.again = timers.now() + looks.wait
  end
  looks.request("GET", "/looks?ids=" .. table.concat(ids, ","), { failed = missed, done = function(data)
    -- It counts as missed until all of it is read.
    missed()
    local found = data.looks
    if type(found) ~= "table" or found[1] ~= nil then
      return
    end
    for _, id in ipairs(ids) do
      looks.known[id] = { at = timers.now(), look = read(found[id]) }
    end
    state.redress(ids)
    looks.wait = nil
    ask()
  end })
end

function tick()
  local one = looks.current
  if one and (one.refused or over(one.sent, patience)) then
    finish("failed", one.refused)
  end
  if looks.base then
    sendNext()
    ask()
  end
  watch()
end

-- owner has these ids on screen now, or none. With age, looks that are at least that many seconds old are asked for at
-- once. The others follow when they are two minutes old.
function looks.show(owner, ids, age)
  looks.shown[owner] = ids and ids[1] and ids or nil
  if age then
    for _, id in ipairs(ids or {}) do
      local known = looks.known[id]
      if known and over(known.at, age) then
        known.at = 0
      end
    end
  end
  ask()
  watch()
end

-- { heart, line, words, flair }, those of somebody without any when nothing is known.
function looks.of(id)
  local known = looks.known[id]
  return known and known.look or read()
end

-- ---- Turning it on and off --------------------------------------------------------------------------------------

function looks.active()
  return looks.base ~= nil
end

-- Nobody hears of the requests that this ends.
function looks.leave()
  looks.base, looks.current, looks.wait = nil, nil, nil
  looks.known, looks.queue, looks.asking, looks.again = {}, {}, false, 0
  timers.stop("looks")
end

-- Returns true, or nil for an address that is not ours, which changes nothing.
function looks.use(address)
  local base = checked(address)
  if not base then
    return nil
  end
  if base ~= looks.base then
    looks.leave()
    looks.base = base
  end
  ask()
  watch()
  return true
end

function looks.stop()
  for _, id in ipairs(looks.handlers) do
    killAnonymousEventHandler(id)
  end
  looks.handlers, looks.shown = {}, {}
  looks.leave()
end

function looks.start()
  looks.stop()
  for event, fn in pairs({ sysGetHttpDone = answered, sysPutHttpDone = answered, sysGetHttpError = failed,
    sysPutHttpError = failed }) do
    looks.handlers[#looks.handlers + 1] = registerAnonymousEventHandler(event, fn)
  end
end

-- Running this script again must not lose what the service has sent.
if not looks.known then
  looks.leave()
end
