-- What is in Mudlet now, and what is left of all that was there at an earlier look: widgets that Mudlet still knows
-- though no script does, handlers that were not there at the first look, timers, files.
liveNames = liveNames or {}
local now, shown = {}, 0
local function look(inside)
  for name, widget in pairs(inside.windowList) do
    now[name], liveNames[name] = true, true
    if name:find("^sm_") and not (widget.hidden or widget.auto_hidden) then
      shown = shown + 1
    end
    look(widget)
  end
end
look(Geyser)

local orphans, old, ours = {}, {}, 0
for name in pairs(liveNames) do
  local here = windowType(name)
  if name:find("^sm_") then
    ours = ours + (now[name] and 1 or 0)
  elseif now[name] then
    old[#old + 1] = name
  end
  if here and not now[name] then
    orphans[#orphans + 1] = name
  end
end

-- Mudlet has no function for the list of handlers, but its own Lua keeps one.
local handlers = {}
for i = 1, 20 do
  local name, value = debug.getupvalue(registerAnonymousEventHandler, i)
  if name == "handlerIdsToHandlers" then
    for _, handler in pairs(value) do
      handlers[handler.event] = (handlers[handler.event] or 0) + 1
    end
  end
end

liveFirst = liveFirst or handlers
local more = {}
for event, number in pairs(handlers) do
  local extra = number - (liveFirst[event] or 0)
  more[#more + 1] = extra ~= 0 and event .. " " .. extra or nil
end
table.sort(more)

local told = 0
for _, line in ipairs(getLines("main", 0, getLineCount("main") + 1)) do
  told = told + (line:find("The old StickMUD GUI left something", 1, true) and 1 or 0)
end
local files = {}
for _, name in ipairs({ "Layout_Settings.lua", "Content_Preferences.lua", "StickMUD_Settings.lua", "media",
  "media.kept" }) do
  files[name] = io.exists(getMudletHomeDir() .. "/" .. name)
end
local keys = {}
for key in pairs(GUI or {}) do
  keys[#keys + 1] = tostring(key)
end
local gui = StickMUD and StickMUD.settings and StickMUD
return {
  version = gui and gui.app.version or "none", mode = gui and gui.layout.r and gui.layout.r.mode,
  chat = gui and gui.settings.get("textSize").chat, borders = getBorderSizes(), wrap = getWindowWrap("main"),
  background = { getBackgroundColor("main") }, ourWidgets = ours, ourShown = shown,
  otherWidgets = #old < 9 and old or #old,
  orphans = orphans, handlers = #more < 12 and more or #more, timers = getProfileStats().timers,
  restartLine = told, files = files,
  GUI = #keys, keys = #keys < 9 and keys or nil, packages = getPackages(),
}
