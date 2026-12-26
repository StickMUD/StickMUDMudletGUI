local bus, parts = StickMUD.bus, StickMUD.parts

local open, raising

function parts.closePopup()
  local popup = open
  open = nil
  if popup then
    if popup.command then
      removeCommand(popup.command)
      killAnonymousEventHandler(popup.handler)
    end
    -- What is hidden gives the keyboard back, what is deleted takes it along.
    popup.whole:hide()
    popup.whole:delete()
    popup.closed = true
    bus.emit("popup")
  end
  if raising and not parts.banner then
    killTimer(raising)
    raising = nil
  end
end

-- Closes this popup, unless it is gone already and another one may be open.
function parts.endPopup(popup)
  if popup and popup == open then
    parts.closePopup()
  end
end

-- For a window that changed: a popup that knows a new place for itself moves there, any other closes.
function parts.movePopup()
  if open and open.moved then
    open.moved()
  else
    parts.closePopup()
  end
end

-- Where the open popup is in the window: { x, y, w, h }, or nil. The topic "popup" tells of a change.
function parts.popupAt()
  return open and open.at
end

-- Mudlet puts a new widget over all others, so everything here that makes or raises one asks for this. It is done
-- once, after what is being drawn: the banner of a moment over the panels, and the popup over all.
function parts.raisePopup()
  if (open or parts.banner) and not raising then
    raising = tempTimer(0, function()
      raising = nil
      if parts.banner then
        parts.banner:raiseAll()
      end
      if open then
        open.whole:raiseAll()
      end
    end)
  end
end

-- The command line keeps the keyboard, and it does not pass Escape on to a key binding. A menu command's shortcut
-- comes first.
local function closeOnEscape(popup)
  if type(addCommand) ~= "function" then
    return
  end
  popup.command = addCommand({
    name = "Close the popup", menuPath = "StickMUD", surfaces = "menu", shortcut = "Escape",
  })
  if popup.command then
    popup.handler = registerAnonymousEventHandler("sysCommandClicked", function(_, id)
      if id == popup.command then
        parts.closePopup()
      end
    end)
  end
end

-- Under the anchor, else above it, else beside it. With side at its left, else at its right, and no lower than its end.
-- margins, { left, top, right, bottom, floor }, only with side: the room it leaves where it can, below it least of all.
local function near(anchor, w, h, side, margins)
  local width, height = Geyser:get_width(), Geyser:get_height()
  local x, y
  if not anchor then
    x, y = math.floor((width - w) / 2), math.floor((height - h) / 3)
  elseif side then
    x, y = anchor.x - w, math.min(anchor.y, anchor.y + anchor.h - h)
    if x < 0 and anchor.x + anchor.w + w <= width then
      x = anchor.x + anchor.w
    end
  else
    x, y = anchor.x + anchor.w - w, anchor.y + anchor.h
    if y + h > height then
      y = anchor.y - h
    end
    if y < 0 then
      x, y = anchor.x - w, anchor.y
    end
  end
  if margins then
    local left, top, right, bottom, floor = unpack(margins)
    x = x < anchor.x and x - right or x + left
    y = math.max(math.min(math.max(y, top), floor - h - bottom), math.min(top, floor - h))
  end
  return math.max(0, math.min(x, width - w)), math.max(0, math.min(y, height - h))
end

-- All around what stays free for clicks, or all over the window.
local function around(free)
  if not free then
    return { { 0, 0, "100%", "100%" } }
  end
  local right, below = free.x + free.w, free.y + free.h
  local width, height = Geyser:get_width(), Geyser:get_height()
  return { { 0, 0, width, free.y }, { 0, free.y, free.x, free.h }, { right, free.y, width - right, free.h },
    { 0, below, width, height - below } }
end

-- The anchor is { x, y, w, h } in the window, or nil for the middle. build(box, popup) fills it. options: side, true to
-- stand beside the anchor; moved(), after the window changed. popup.closed says that it is gone.
function parts.popup(anchor, w, h, build, options)
  options = options or {}
  parts.closePopup()
  local whole = Geyser.Container:new({ name = "sm_over", x = 0, y = 0, width = "100%", height = "100%" })
  local popup = { whole = whole, moved = options.moved }
  open = popup
  local outside = {}
  for i = 1, options.side and 4 or 1 do
    outside[i] = parts.label(whole, "outside" .. (i > 1 and i or ""), { 0, 0, 10, 10 }, "text")
    parts.tip(outside[i], nil, "Close")
    parts.click(outside[i], parts.closePopup)
    outside[i]:resetCursor()
  end
  local card = parts.label(whole, "card", { 0, 0, w, h }, "popup")
  popup.box = parts.container("sm_popup", whole, { 0, 0, w - 2, h - 2 })

  -- free is a part of the window that a click still reaches, only with side. With edge the line is gold and that wide.
  function popup.place(to, wide, high, free, edge, margins)
    local areas = around(free)
    for i, label in ipairs(outside) do
      parts.shown(label, areas[i] ~= nil)
      if areas[i] then
        parts.place(label, unpack(areas[i]))
      end
    end
    local x, y = near(to, wide, high, options.side, margins)
    local at = popup.at
    popup.at = { x = x, y = y, w = wide, h = high }
    parts.style(card, edge and "popup_gold" or "popup", edge)
    parts.place(card, x, y, wide, high)
    local line = edge or 1
    parts.place(popup.box, x + line, y + line, wide - 2 * line, high - 2 * line)
    if at then
      bus.emit("popup")
    end
  end
  popup.place(anchor, w, h)
  closeOnEscape(popup)
  build(popup.box, popup)
  bus.emit("popup")
  return popup
end

-- items: { text =, onClick =, icon =, on = (a chosen one) }. A choice closes the menu, then runs.
function parts.menu(anchor, items)
  local high, widest, icons = 30, 120, false
  for _, item in ipairs(items) do
    widest = math.max(widest, parts.width(parts.escape(item.text), 14))
    icons = icons or item.icon ~= nil or item.on ~= nil
  end
  local left = icons and 36 or 14
  return parts.popup(anchor, widest + left + 18, #items * high + 10, function(box)
    for i, item in ipairs(items) do
      local y = 4 + (i - 1) * high
      local label = parts.label(box, "item" .. i, { 0, y, "100%", high }, "spot")
      parts.style(label, "spot", nil, string.format("0px 0px 0px %dpx", left))
      parts.write(label, parts.escape(item.text), 14)
      if item.icon or item.on then
        parts.icon(item.icon or "check", box, { 12, y + 6, 18, 18 }, "ink")
      end
      parts.tip(label, nil, item.text .. (item.on and ", chosen" or ""))
      parts.click(label, function(which)
        if which == "LeftButton" then
          parts.closePopup()
          item.onClick()
        end
      end)
    end
  end)
end

-- Asks before something that cannot be taken back. onYes runs only on the main button.
function parts.confirm(question, yesText, onYes)
  local w = 320
  -- At most about eight lines: a name in it can be of any length, and the buttons stand below.
  local words, lines = parts.wrap(parts.shorten(question, 8 * (w - 34), 15), w - 34, 15)
  local high = math.floor(lines * 15 * 1.5)
  return parts.popup(nil, w, high + 78, function(box)
    local label = parts.label(box, "question", { 16, 14, w - 34, high }, "text")
    parts.write(label, words, 15)
    local yes = math.min(math.max(parts.width("<b>" .. parts.escape(yesText) .. "</b>", 14) + 40, 90), 180)
    local y = high + 30
    parts.button(box, { w - 18 - yes, y, yes, 30 }, { id = "yes", text = yesText, main = true, onClick = function()
      parts.closePopup()
      onYes()
    end })
    parts.button(box, { w - 28 - yes - 90, y, 90, 30 }, { id = "no", text = "Cancel", onClick = parts.closePopup })
  end)
end
