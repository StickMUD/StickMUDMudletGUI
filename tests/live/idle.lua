-- Counts for 10 seconds, by name, what is asked of Mudlet, but for what only reads. liveIdle() hands it over.
local base = {}
for name in ([[assert collectgarbage dofile error gcinfo getfenv getmetatable ipairs load loadfile loadstring module
  newproxy next pairs pcall print rawequal rawget rawset require select setfenv setmetatable tonumber tostring type
  unpack xpcall]]):gmatch("%S+") do
  base[name] = true
end

local counted, real = {}, {}
for name, fn in pairs(_G) do
  if type(fn) == "function" and debug.getinfo(fn).what == "C" and not base[name] then
    real[name] = fn
  end
end
for name, fn in pairs(real) do
  _G[name] = function(...)
    counted[name] = (counted[name] or 0) + 1
    return fn(...)
  end
end

function liveIdle() end
real.tempTimer(10, function()
  for name, fn in pairs(real) do
    _G[name] = fn
  end
  local writes, reads = {}, 0
  for name, count in pairs(counted) do
    if name:find("^get") or name:find("^calc") or name:find("^has") or name:find("Exists$") then
      reads = reads + count
    else
      writes[name] = count
    end
  end
  function liveIdle() return { writes = writes, reads = reads } end
end)
