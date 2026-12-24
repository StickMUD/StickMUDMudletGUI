-- Goes into the scratch profile. Runs files inside Mudlet for game.py, and hands back with each answer the Lua
-- errors since the last one. Mudlet itself shows those only in its editor.
local errors, seen = {}, 0

local function keep(text)
  errors[#errors + 1] = tostring(text)
end

-- Listeners of the package report through debugc, which reaches only the debug window.
local realDebugc = debugc
function debugc(...)
  local text = table.concat({ ... }, " ")
  if text:find("StickMUD", 1, true) then
    keep(text)
  end
  return realDebugc(...)
end

-- The profile has "echo Lua errors to the main console" on, so what fails in a timer or a handler is there.
local function readConsole()
  local last = getLineCount("main")
  if last < seen then
    seen = 0
  end
  local lines = getLines("main", seen, last + 1)
  for i, line in ipairs(lines) do
    if line:find("[  LUA  ]", 1, true) then
      -- The message follows on lines of its own, set in from the edge.
      local parts, at = { line }, i + 1
      while lines[at] and lines[at]:find("^%s+%S") do
        parts[#parts + 1] = lines[at]:match("^%s*(.*)$")
        at = at + 1
      end
      keep(table.concat(parts, " "))
    elseif line:find("these parts of it are not working", 1, true) then
      -- A script that fails while the package loads is named only here.
      keep(line .. " " .. (lines[i + 1] or ""))
    end
  end
  seen = last
end

local function find(name, inside)
  if inside.windowList[name] then
    return inside.windowList[name]
  end
  for _, widget in pairs(inside.windowList) do
    local found = find(name, widget)
    if found then
      return found
    end
  end
end

-- For the word "click" of a script.
function liveClick(name)
  local widget = assert(find(name, Geyser), "there is no " .. name)
  assert(widget.pressed, name .. " cannot be clicked")("LeftButton")
  return name
end

-- Clicks an action of a row in a panel's list, by the words of both, or the row itself without an action.
function liveRow(panel, words, action)
  local list = StickMUD.panels.defs[panel].list
  local function says(widget, what)
    return widget.html and not widget.hidden and widget.html:gsub("<[^>]*>", ""):find(what, 1, true)
  end
  for name, widget in pairs(list.windowList) do
    local row = name:match("^(.*_row%d+)_text$")
    if row and says(widget, words) then
      if not action then
        return liveClick(row)
      end
      for other, button in pairs(list.windowList) do
        if other:find(row .. "_action", 1, true) and says(button, action) then
          return liveClick(other)
        end
      end
    end
  end
  error("no row says " .. words .. (action and " with " .. action or ""))
end

registerAnonymousEventHandler("gmcp.Test.Run", function()
  local ok, result = true, nil
  if gmcp.Test.Run.file ~= "" then
    local chunk
    chunk, result = loadfile(gmcp.Test.Run.file)
    ok = chunk ~= nil
    if chunk then
      ok, result = pcall(chunk)
    end
  end
  readConsole()
  -- Written aside and then renamed, so that game.py never reads half a file.
  local out = gmcp.Test.Run.out
  local file = io.open(out .. ".part", "w")
  file:write(yajl.to_string({ ok = ok, result = result == nil and "nil" or result, errors = errors }))
  file:close()
  os.rename(out .. ".part", out)
  errors = {}
end)
