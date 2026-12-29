-- The one file that talks to the supporter service, which knows how players look: their heart, words and flair, and the
-- tiers that pay for them. It does so only after Char.Look.Info has named the service, and until Char.Flair or the end
-- of the connection.
StickMUD.looks = StickMUD.looks or {
  handlers = {},
  -- The ids that are on screen, by who shows them.
  shown = {},
  -- Who needs the tiers.
  needed = {},
  -- The number of the last request. An update of the package must not use one twice, so they begin with the time.
  number = math.floor(getEpoch() * 1000) % 1000000000,
}

local looks = StickMUD.looks
local bus, state, timers = StickMUD.bus, StickMUD.state, StickMUD.timers

-- In seconds, but for the first.
local idsInRequest, patience, freshFor, firstWait, longestWait = 100, 20, 120, 60, 600
-- A look of this age goes along when others are asked for, or players who came at different times would never share a
-- request.
local alongFrom = 60
-- For how long the player's own look is new enough, for how long after a save an answer about it can be older, and
-- after how long others have asked for it again.
local ownFreshFor, oldAnswers, othersKnow = 60, 70, freshFor + 10
-- The game answers one message a second at most. For us a pass ends a little earlier, as its way takes a while.
local passPatience, passAgain, passMargin = 10, 2, 15

local cantLoad = "Your flair can't be loaded right now."
local isSaved = "Saved. Others can see your old look for up to two minutes."
local notSaved = "Nothing was saved. Try again in a moment."
local maybeSaved = "There was no answer, so this may not be saved. Try again in a moment."
-- What a save can end with, but for what the game or the service says itself.
looks.sentences = { isSaved, notSaved, maybeSaved }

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

-- The waits of looks and of tiers are their own, and grow the same way.
local function longer(wait)
  return wait and math.min(wait * 2, longestWait) or firstWait
end

local tick

local function watch()
  if looks.base and (looks.current or looks.queue[1] or next(looks.shown)
    or next(looks.needed) and not looks.sheet or looks.job and looks.job.waits) then
    timers.every("looks", tick)
  else
    timers.stop("looks")
  end
end

local mayGo

-- Mudlet's events name a request only by its address. What follows the # is not sent, and comes back with the event.
local function sendNext()
  if looks.current then
    return
  end
  local one
  repeat
    one = table.remove(looks.queue, 1)
    if not one then
      return
    end
  until not one.job or mayGo(one.job)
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
-- came, and failed(undone), with true when the request surely changed nothing. One of the two is called, once and never
-- at once, unless leave() comes first. While the service is off it does nothing. With a job, one of the player's own
-- look, neither is called once that job is over.
function looks.request(method, path, options)
  if not looks.base then
    return
  end
  local queue, at = looks.queue, 1
  while queue[at] and (queue[at].pass or not options.pass) do
    at = at + 1
  end
  table.insert(queue, at, { method = method, path = path, pass = options.pass, body = options.body,
    done = options.done, failed = options.failed, job = options.job })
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
      finish("failed", false)
    end
  end
end

-- Whether the service itself answered with an error, which it does in JSON. Otherwise the connection may have broken
-- after the service did what it was asked for, or what is before the service gave up on it.
local function fromService(response)
  for name, value in pairs(list(list(response).headers)) do
    if tostring(name):lower() == "content-type" then
      return tostring(value):lower():find("^application/json") ~= nil
    end
  end
  return false
end

local function failed(_, _, address, response)
  if isCurrent(address) then
    finish("failed", fromService(response))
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

local function ownId()
  return state.look and state.look.id
end

-- What the next request asks for: the ids on screen whose look is not known or too old. If there are any, others go
-- along, as many as it has room for.
local function due()
  local ids, along, seen = {}, {}, {}
  for _, shown in pairs(looks.shown) do
    for _, id in ipairs(shown) do
      local known = looks.known[id]
      if not seen[id] then
        seen[id] = true
        if not known or over(known.at, freshFor) then
          ids[#ids + 1] = id
        elseif over(known.at, alongFrom) then
          along[#along + 1] = id
        end
      end
    end
  end
  for _, id in ipairs(ids[1] and along or {}) do
    ids[#ids + 1] = id
  end
  return { unpack(ids, 1, math.min(#ids, idsInRequest)) }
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
    looks.wait = longer(looks.wait)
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
      local known = looks.known[id]
      local older = known and id == ownId() and looks.savedAt and not over(looks.savedAt, oldAnswers)
      looks.known[id] = { at = timers.now(), look = older and known.look or read(found[id]) }
    end
    state.redress(ids)
    looks.wait = nil
    ask()
  end })
end

-- ---- Tiers ------------------------------------------------------------------------------------------------------

local function named(v)
  return type(v) == "string" and v:find("%S") and v or nil
end

-- What GET /tiers sent, as looks.tiers() gives it, or nil when it makes no sense.
local function readTiers(data)
  local made = { list = {}, places = {}, marks = {}, parts = {}, links = {} }
  for place, tier in ipairs(list(data.tiers)) do
    tier = list(tier)
    local name = named(tier.name)
    if not name or made.places[name] or type(tier.description) ~= "string" then
      return
    end
    made.list[place], made.places[name] = { name = name, adds = tier.description }, place
  end
  local marks = data.marks
  if marks == nil or marks == yajl.null then
    marks = {}
  end
  if not made.list[1] or type(marks) ~= "table" or type(data.parts) ~= "table" then
    return
  end
  for mark, name in pairs(marks) do
    if name ~= yajl.null then
      if not made.places[name] then
        return
      end
      made.marks[mark] = made.places[name]
    end
  end
  -- Only what the package can draw. A null is free, and what is not there is not offered.
  for part, values in pairs(state.looks) do
    local needs = list(data.parts[part])
    made.parts[part] = {}
    for _, value in ipairs(values) do
      local name = needs[value]
      if name ~= nil then
        local place = name == yajl.null and 0 or made.places[name]
        if not place then
          return
        end
        made.parts[part][value] = place
      end
    end
  end
  local had = {}
  for _, link in ipairs(list(data.links)) do
    link = list(link)
    local name, url = named(link.name), link.url
    local both = name and type(url) == "string" and url:find("^https://") and name .. "\n" .. url
    if both and not had[both] then
      had[both] = true
      made.links[#made.links + 1] = { name = name, url = url }
    end
  end
  return made
end

local showOwn

local function askTiers()
  if not looks.base or looks.sheet or looks.tierAsking or not next(looks.needed) then
    return
  end
  looks.tierAgain = math.min(looks.tierAgain, timers.now() + (looks.tierWait or 0))
  if timers.now() < looks.tierAgain then
    return
  end
  looks.tierAsking = true

  local function missed()
    looks.tierAsking, looks.tierFailed = false, true
    looks.tierWait = longer(looks.tierWait)
    looks.tierAgain = timers.now() + looks.tierWait
  end
  looks.request("GET", "/tiers", {
    failed = function()
      missed()
      bus.emit("tiers")
      showOwn()
    end,
    done = function(data)
      missed()
      looks.sheet = readTiers(data)
      if looks.sheet then
        looks.tierFailed, looks.tierWait = false, nil
      end
      bus.emit("tiers")
      showOwn()
    end,
  })
end

-- ---- The player's own look --------------------------------------------------------------------------------------

-- looks.job is what is on its way: { method, body, take(data), fail(said), unsureSays }. take returns false for an
-- answer that makes no sense, and unsureSays is what to say when a try may have done its work all the same. A job has
-- two tries, the second with a new pass, as Mudlet does not say for certain what an error was. Only the job that is
-- there hears of answers.

-- state.saving tells the panel, by the topic "flair": nil, { doing = "loading" or "saving" }, or { said, failed }.
local function tell(saving)
  state.saving = saving
  bus.emit("flair")
end

local function busy()
  return state.saving ~= nil and state.saving.doing ~= nil
end

local function giveUp(job, said)
  looks.job = nil
  job.fail(job.unsure and job.unsureSays or said)
end

local needPass

local function try(job)
  job.waits = false
  local function missed(undone)
    job.unsure, looks.pass = job.unsure or not undone, nil
    if job.tries < 2 then
      needPass(job)
    else
      giveUp(job)
    end
  end
  looks.request(job.method, "/look", { pass = looks.pass, body = job.body, job = job, failed = missed,
    done = function(data)
      if job.take(data) == false then
        missed(false)
      end
    end })
end

-- Whether a request of this job can go out now that it is its turn, which may have taken a while.
function mayGo(job)
  if looks.job ~= job then
    return false
  elseif over(looks.passAt, looks.passFor) then
    needPass(job)
    return false
  end
  job.tries = job.tries + 1
  return true
end

-- Nobody waits for a request on its way whose job is over, so it no longer holds up the next one.
local function letGo()
  local one = looks.current
  if one and one.job and one.job ~= looks.job then
    looks.current = nil
    sendNext()
    watch()
  end
end

local function askPass()
  local job = looks.job
  if not (job and job.waits) then
    return
  elseif job.asked then
    if over(job.asked, passPatience) then
      if job.inherited then
        needPass(job)
      else
        giveUp(job)
      end
    end
  elseif not looks.passAsked or over(looks.passAsked, passAgain) then
    looks.passAsked, job.asked = timers.now(), timers.now()
    sendGMCP("Char.Look.Edit")
  end
end

function needPass(job)
  if looks.pass and not over(looks.passAt, looks.passFor) then
    try(job)
    return
  end
  looks.pass, job.waits, job.asked, job.inherited = nil, true, nil, false
  askPass()
  watch()
end

-- What Char.Look.Pass brought. One that nobody waits for is not ours.
function looks.takePass(sent)
  local job = looks.job
  if not (job and job.waits and job.asked) then
    return
  end
  sent = list(sent)
  local pass = sent.token
  if type(pass) ~= "string" or not pass:find("^[!-~]+$") then
    giveUp(job, state.sentenceOf(sent.error))
    return
  end
  local seconds = type(sent.expires_in) == "number" and sent.expires_in or 0
  -- Whatever the game says of it, it is good for a request that goes out at once.
  looks.pass, looks.passAt, looks.passFor = pass, timers.now(), math.max(seconds - passMargin, 1)
  try(job)
end

-- A look that is being read again gives way to a save. A pass that was asked for is good for either, but if it doesn't
-- come the save asks for one itself.
local function begin(job)
  local before = looks.job
  job.tries, looks.job = 0, job
  if before and before.waits and before.asked then
    job.waits, job.asked, job.inherited = true, before.asked, true
  else
    needPass(job)
  end
  letGo()
end

-- What GET /look sent and PUT /look gives back, or nil when it is no look.
local function readOwn(data)
  if data.choices == nil or data.shown == nil then
    return nil
  end
  return { tier = data.tier, shown = data.shown == true, blocked = data.words_blocked == true,
    words = state.wordsOf(data.words), choices = state.lookOf(data.choices) }
end

-- Takes it over as what "Your flair" goes by.
local function publish(mine)
  local sheet = looks.sheet
  state.flair = {
    tier = sheet.places[mine.tier] or 0, shown = mine.shown, blocked = mine.blocked, words = mine.words,
    choices = mine.choices, parts = sheet.parts, tiers = sheet.list, service = true,
    -- Nobody has a mark that the service doesn't name.
    marks = { heart = sheet.marks.heart or math.huge, line = sheet.marks.line or math.huge },
  }
end

-- Shows the look that was read once the tiers are there too, as it says nothing without them.
function showOwn()
  if not looks.mine then
    return
  elseif looks.sheet then
    local known = state.flair ~= nil
    publish(looks.mine)
    looks.mine = nil
    -- What a save has said stays, but not what was said of the loading.
    tell(known and state.saving or nil)
  elseif not looks.tierAsking and busy() then
    tell({ said = cantLoad, failed = true })
  end
end

-- Reads the player's own look for "Your flair", unless it has a new one. One that is known stays until the answer.
function looks.edit()
  if not looks.base or looks.job or busy() or state.flair and looks.readAt and not over(looks.readAt, ownFreshFor) then
    return
  end
  -- The tiers too are asked for at once, whatever they wait for.
  looks.tierAgain = 0
  looks.needTiers("flair")
  if not state.flair then
    tell({ doing = "loading" })
  elseif state.saving and not state.saving.failed then
    tell(nil)
  end
  begin({ method = "GET", take = function(data)
    local mine = readOwn(data)
    if not mine then
      return false
    end
    looks.job, looks.mine, looks.readAt = nil, mine, timers.now()
    showOwn()
  end, fail = function(said)
    if not state.flair then
      tell({ said = said or cantLoad, failed = true })
    end
  end })
end

-- What others see of the player from now on, as the service judges it: the words, what is free, and with the switch on
-- all that the tier covers.
local function dressOwn()
  local id, flair = ownId(), state.flair
  if not id then
    return
  end
  local tier, seen = flair.shown and flair.tier or 0, {}
  for part, value in pairs(flair.choices) do
    seen[part] = (flair.parts[part][value] or math.huge) <= tier and value or nil
  end
  looks.known[id] = { at = timers.now(), look = { heart = tier >= flair.marks.heart, line = tier >= flair.marks.line,
    words = flair.words, flair = state.lookOf(seen) } }
  state.redress({ id })
end

-- change has any of choices = { part = value }, words and shown. Returns false when it can't go now, as one save is on
-- its way at a time.
function looks.save(change)
  local body = { words = change.words, shown = change.shown, choices = next(change.choices or {}) and change.choices }
  if not looks.base or not state.flair or busy() or next(body) == nil then
    return false
  end
  local function failed(said)
    -- What is known of the look may be wrong, so the next opening reads it.
    looks.job, looks.readAt = nil, nil
    tell({ said = said or notSaved, failed = true })
  end
  tell({ doing = "saving" })
  begin({ method = "PUT", body = yajl.to_string(body), unsureSays = maybeSaved, fail = failed, take = function(data)
    local refused, mine = data.refused, readOwn(data)
    if refused ~= nil and refused ~= yajl.null then
      failed(state.sentenceOf(refused))
      return
    elseif not mine then
      return false
    end
    looks.job, looks.readAt, looks.savedAt = nil, timers.now(), timers.now()
    publish(mine)
    dressOwn()
    tell({ said = isSaved, failed = false })
  end })
  return true
end

-- The player has seen what state.saving said, and goes on.
function looks.heard()
  if state.saving and state.saving.said then
    state.saving = nil
  end
end

-- Ends the word that a save went well once others have the new look too. Returns whether it did.
function looks.endSaved()
  if state.saving and state.saving.said == isSaved and over(looks.savedAt, othersKnow) then
    state.saving = nil
    return true
  end
  return false
end

-- Keeps nothing of the player's own: neither the look nor the pass, nor what waits for them.
function looks.forget()
  looks.job, looks.pass, looks.passAt, looks.passFor, looks.mine = nil, nil, nil, nil, nil
  looks.readAt, looks.savedAt, state.flair, state.saving = nil, nil, nil, nil
  letGo()
end

function tick()
  local one = looks.current
  if one and (one.refused or over(one.sent, patience)) then
    finish("failed", one.refused)
  end
  if looks.base then
    sendNext()
    ask()
    askTiers()
    askPass()
  end
  watch()
end

-- owner has these ids on screen now, or none. With age, looks that are at least that many seconds old are asked for at
-- once. The others follow when they are two minutes old, or a minute if a request goes out by then.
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

-- owner needs the tiers from now on, or with false no longer. They are asked for until they have come once.
function looks.needTiers(owner, needed)
  looks.needed[owner] = needed ~= false or nil
  askTiers()
  watch()
end

-- { list = { { name, adds } }, the lowest first, places = { name = its place }, marks = { heart, line }, places too,
-- parts = { part = { value = the place it needs, 0 when free } }, links = { { name, url } } }, or nil until they are
-- known. Don't change it. The topic "tiers" says that they came, failed or are forgotten, or that the service is new.
function looks.tiers()
  return looks.sheet
end

-- Whether they were asked for in vain, and have not come since.
function looks.tiersFailed()
  return looks.tierFailed
end

-- ---- Turning it on and off --------------------------------------------------------------------------------------

function looks.active()
  return looks.base ~= nil
end

-- Nobody hears of the requests that this ends. The state tells of the flair that goes with them.
function looks.leave()
  local on = looks.base ~= nil
  looks.base, looks.current, looks.wait = nil, nil, nil
  looks.known, looks.queue, looks.asking, looks.again = {}, {}, false, 0
  looks.sheet, looks.tierAsking, looks.tierWait, looks.tierAgain, looks.tierFailed = nil, false, nil, 0, false
  timers.stop("looks")
  if on then
    looks.forget()
    bus.emit("tiers")
  end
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
    bus.emit("tiers")
  end
  ask()
  askTiers()
  watch()
  return true
end

function looks.stop()
  for _, id in ipairs(looks.handlers) do
    killAnonymousEventHandler(id)
  end
  looks.handlers, looks.shown, looks.needed = {}, {}, {}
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
