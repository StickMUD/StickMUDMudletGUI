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

function liveFind(name)
  return assert(find(name, Geyser), "there is no " .. name)
end

-- For the word "click" of a script.
function liveClick(name)
  local widget = liveFind(name)
  assert(widget.pressed, name .. " cannot be clicked")("LeftButton")
  return name
end

-- Clicks an action of a row in a panel's list, by the words of both, or the row itself without an action.
function liveRow(panel, words, action)
  local list = StickMUD.panels.defs[panel].list
  local function says(widget, what)
    return widget.html and not widget.hidden
      and widget.html:gsub("<[^>]*>", ""):gsub("\226\128\140", ""):find(what, 1, true)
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

-- For the word "point": counted from the corner of the title bar, which is 28 pixels high.
function liveMiddle(panel, part, words)
  local list = StickMUD.panels.defs[panel].list
  for name, widget in pairs(list.windowList) do
    local row = name:match("^(.*_row%d+)_text$")
    if row and not widget.hidden and widget.html:gsub("<[^>]*>", ""):gsub("\226\128\140", ""):find(words, 1, true) then
      local at = liveFind(part == "row" and row or row .. "_" .. part)
      -- The list's own get_x() is 0, for what lies in it.
      local x = list.container:get_x() + tonumber((list.x:gsub("px", "")))
      local y = list.container:get_y() + tonumber((list.y:gsub("px", "")))
      return { math.floor(x + at:get_x() + at:get_width() / 2), math.floor(y + at:get_y() + at:get_height() / 2) + 28 }
    end
  end
  error("no row says " .. words)
end

local entities = { amp = "&", lt = "<", gt = ">", quot = '"', ["#39"] = "'", nbsp = " " }

local function said(widget)
  return widget.html and widget.html:gsub("<br>", " "):gsub("<[^>]*>", ""):gsub("\226\128\140", "")
    :gsub("&([#%w]+);", entities) or ""
end

-- What can be read in a widget and all that is in it, from the top, and apart from that its tooltips and spoken names.
local function gather(widget, texts, tips)
  if widget.hidden or widget.auto_hidden then
    return
  end
  local text = said(widget)
  if widget.type == "miniConsole" then
    text = table.concat(getLines(widget.name, 0, getLineCount(widget.name) + 1), "\n")
  end
  if text ~= "" then
    texts[#texts + 1] = { x = widget:get_x(), y = widget:get_y(), text = text }
  end
  tips[#tips + 1] = widget.tipText
  tips[#tips + 1] = widget.spoken
  for _, inside in pairs(widget.windowList) do
    gather(inside, texts, tips)
  end
end

-- A place is a panel, which comes to the front if it is not there, or the strip, the rail, the card (any open popup) or
-- the banner.
function liveRead(place)
  local panel, box = StickMUD.panels.defs[place], nil
  if panel then
    if not StickMUD.panels.isVisible(place) then
      StickMUD.panels.open(place)
    end
    box = panel.box
  elseif place == "card" then
    box = StickMUD.parts.popupAt() and Geyser.windowList.sm_over.windowList.sm_popup
  else
    box = assert(({ strip = StickMUD.strip, rail = StickMUD.rail, banner = StickMUD.moments })[place],
      "there is no " .. place).box
  end
  local texts, tips, words = {}, {}, {}
  if box then
    gather(box, texts, tips)
  end
  table.sort(texts, function(a, b) return a.y < b.y or a.y == b.y and a.x < b.x end)
  for i, one in ipairs(texts) do
    words[i] = one.text
  end
  return { text = table.concat(words, " | "), tips = table.concat(tips, " | ") }
end

-- Whether a label with these words lies whole inside its panel, or inside the scroll box it is in while that is not
-- scrolled. liveRead alone also finds what is further down.
function liveInView(id, words)
  local function look(inside, left, top, right, bottom)
    for _, widget in pairs(inside.windowList) do
      if not widget.hidden and not widget.auto_hidden then
        local w, h = widget:get_width(), widget:get_height()
        if widget.type == "scrollBox" then
          -- What is in it counts from its corner.
          if look(widget, 0, 0, w, h) then
            return true
          end
        else
          local x, y = widget:get_x(), widget:get_y()
          if said(widget):find(words, 1, true) and x >= left and y >= top and x + w <= right and y + h <= bottom
            or look(widget, left, top, right, bottom) then
            return true
          end
        end
      end
    end
    return false
  end
  liveRead(id)
  local box = StickMUD.panels.defs[id].box
  local x, y = box:get_x(), box:get_y()
  return look(box, x, y, x + box:get_width(), y + box:get_height())
end

-- Where a text is in what the state holds, by the names of its tables.
function liveInState(words)
  local found, seen = {}, {}
  local function look(value, path)
    if type(value) == "string" and value:lower():find(words:lower(), 1, true) then
      found[#found + 1] = path
    elseif type(value) == "table" and not seen[value] then
      seen[value] = true
      for key, item in pairs(value) do
        look(key, path .. " key")
        look(item, path .. "." .. tostring(key))
      end
    end
  end
  look(StickMUD.state, "state")
  return found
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
