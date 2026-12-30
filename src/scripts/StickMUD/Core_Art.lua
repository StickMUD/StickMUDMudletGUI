StickMUD.art = StickMUD.art or {}

-- The web client carries this package without the pictures in art/, so that nobody waits for them before the game
-- begins. In their place it puts art/from.txt, and it keeps the address of its site in StickMUDSite. The file's first
-- line names the folder of the site that has them, and its second changes when any of them does. Each picture is then
-- downloaded when it is first to be shown. In Mudlet all of them are here, and this does nothing.
local art = StickMUD.art
local bus = StickMUD.bus

local folder = getMudletHomeDir() .. "/StickMUD/art/"
-- How many seconds after a failed download the picture is asked for again. It doubles each time, up to the most.
local again, most = 60, 3600

local function read(name)
  local file = io.open(folder .. name, "r")
  local first = file and file:read("*l")
  local second = file and file:read("*l")
  if file then
    file:close()
  end
  return first, second
end

-- An update leaves the files of the version before, and a picture can have changed without a new name. So all of them
-- go when any has changed.
local function dropOld(mark)
  if read("kept.txt") == mark then
    return
  end
  for kind in lfs.dir(folder) do
    if not kind:find(".", 1, true) then
      for name in lfs.dir(folder .. kind) do
        if name:sub(1, 1) ~= "." then
          os.remove(folder .. kind .. "/" .. name)
        end
      end
    end
  end
  local file = io.open(folder .. "kept.txt", "w")
  if file then
    file:write(mark .. "\n")
    file:close()
  end
end

local function arrived(_, path)
  if art.asked[path] then
    art.asked[path], art.here[path] = nil, true
    -- Many can arrive at once, and all are drawn together.
    art.due = art.due or tempTimer(0.05, function()
      art.due = nil
      bus.emit("pictures")
    end)
  end
end

local function failed(_, _, path)
  if art.asked[path] then
    art.failed[path] = true
    art.retry = art.retry or tempTimer(art.wait, function()
      for one in pairs(art.failed) do
        art.asked[one] = nil
      end
      art.failed, art.retry, art.wait = {}, nil, math.min(art.wait * 2, most)
      bus.emit("pictures")
    end)
  end
end

-- Whether a picture can be shown now. One that is not here yet is asked for, and "pictures" comes on the bus when it
-- is time to draw again. Any path may come here.
function art.have(path)
  if not art.from or path:sub(1, #folder) ~= folder or art.here[path] then
    return true
  elseif not art.asked[path] then
    if io.exists(path) then
      art.here[path] = true
      return true
    end
    art.asked[path] = true
    lfs.mkdir((path:gsub("/[^/]*$", "")))
    downloadFile(path, art.from .. path:sub(#folder + 1))
  end
  return false
end

function art.stop()
  for _, id in ipairs(art.handlers or {}) do
    killAnonymousEventHandler(id)
  end
  for _, id in ipairs({ art.due or false, art.retry or false }) do
    if id then
      killTimer(id)
    end
  end
  art.from, art.due, art.retry, art.wait, art.handlers = nil, nil, nil, again, {}
  -- By path: which are here, which were asked for and have not come, and which of those failed.
  art.here, art.asked, art.failed = {}, {}, {}
end

function art.start()
  art.stop()
  local from, mark = read("from.txt")
  if StickMUDSite and from then
    dropOld(mark)
    art.from = StickMUDSite .. from
    art.handlers = { registerAnonymousEventHandler("sysDownloadDone", arrived),
      registerAnonymousEventHandler("sysDownloadError", failed) }
  end
end
