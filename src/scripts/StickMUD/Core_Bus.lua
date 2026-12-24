StickMUD = StickMUD or {}
StickMUD.bus = StickMUD.bus or { topics = {} }

local bus = StickMUD.bus

-- An owner listens to a topic once. Listening again replaces its function, so a script may run twice.
function bus.on(topic, owner, fn)
  local listeners = bus.topics[topic] or {}
  bus.topics[topic] = listeners
  local listener = { owner = owner, fn = fn }
  for i, old in ipairs(listeners) do
    if old.owner == owner then
      old.gone = true
      listeners[i] = listener
      return
    end
  end
  listeners[#listeners + 1] = listener
end

function bus.off(owner)
  for _, listeners in pairs(bus.topics) do
    for i = #listeners, 1, -1 do
      if listeners[i].owner == owner then
        listeners[i].gone = true
        table.remove(listeners, i)
      end
    end
  end
end

function bus.emit(topic, ...)
  -- A copy, because a listener may add or remove others while this runs.
  local listeners = { unpack(bus.topics[topic] or {}) }
  for _, listener in ipairs(listeners) do
    if not listener.gone then
      local done, problem = pcall(listener.fn, ...)
      if not done and listener.reported ~= problem then
        listener.reported = problem
        debugc(string.format("StickMUD: %s failed on %s: %s", tostring(listener.owner), topic, tostring(problem)))
      end
    end
  end
end
