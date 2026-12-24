StickMUD.timers = StickMUD.timers or { listeners = {}, reported = {} }

local timers = StickMUD.timers

function timers.now()
  return getEpoch()
end

local function tick()
  -- A copy, because a listener may add or remove others while this runs.
  local due = {}
  for owner, fn in pairs(timers.listeners) do
    due[owner] = fn
  end
  for owner, fn in pairs(due) do
    if timers.listeners[owner] == fn then
      local done, problem = pcall(fn)
      if not done and timers.reported[owner] ~= problem then
        timers.reported[owner] = problem
        debugc(string.format("StickMUD: %s failed on the timer: %s", tostring(owner), tostring(problem)))
      end
    end
  end
end

-- An owner has one function, so a script may run twice.
function timers.every(owner, fn)
  timers.listeners[owner] = fn
  timers.id = timers.id or tempTimer(1, tick, true)
end

function timers.stop(owner)
  timers.listeners[owner] = nil
  if timers.id and not next(timers.listeners) then
    killTimer(timers.id)
    timers.id = nil
  end
end

function timers.text(seconds)
  local left = math.ceil(math.max(tonumber(seconds) or 0, 0))
  if left < 60 then
    return string.format("%ds", left)
  elseif left < 3600 then
    return string.format("%dm %02ds", math.floor(left / 60), left % 60)
  elseif left < 86400 then
    return string.format("%dh %02dm", math.floor(left / 3600), math.floor(left % 3600 / 60))
  end
  return string.format("%dd %dh", math.floor(left / 86400), math.floor(left % 86400 / 3600))
end
