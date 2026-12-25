local parts = StickMUD.parts

local rowHeight, padding, notch, menuWidth = 32, 11, 10, 30

parts.tabHeight = rowHeight

-- options: onPick(id), onMenu(anchor), id, x and y (of the row), closes (a function: adds a button for it),
-- second (a row under another one: a line marks its front tab, not a banner).
-- The anchor is where the menu button is in the window. Tabs without room are behind a "+2" at the end of the row.
function parts.tabs(parent, options)
  local prefix = options.id and options.id .. "_" or ""
  local startX, y = options.x or 0, options.y or 0
  local frontKind, tail = "tab_on", notch
  if options.second then
    frontKind, tail = "tab_line", 0
  end
  local tabs = { labels = {} }
  local hidden = {}

  local function control(id, icon, tip, fn)
    local spot = parts.label(parent, prefix .. id, { 0, 0, 10, rowHeight }, "spot")
    parts.icon(icon, parent, { 0, 0, 16, 16 }, "dim", prefix .. id .. "_icon")
    parts.tip(spot, tip)
    parts.click(spot, function(which)
      if which == "LeftButton" then
        fn(spot)
      end
    end)
    return spot, parent.windowList[parent.name .. "_" .. prefix .. id .. "_icon"]
  end

  local function anchor(spot)
    return { x = spot:get_x(), y = spot:get_y(), w = spot:get_width(), h = rowHeight }
  end

  local close, closeIcon, menu, menuIcon
  if options.closes then
    close, closeIcon = control("close", "close", "Close", options.closes)
  end
  if options.onMenu then
    menu, menuIcon = control("menu", "more", "More choices", function(spot)
      options.onMenu(anchor(spot))
    end)
  end
  local more = parts.label(parent, prefix .. "more", { 0, 0, 10, rowHeight }, "tab")
  parts.click(more, function(which)
    if which == "LeftButton" then
      parts.menu(anchor(more), tabs.hiddenItems())
    end
  end)

  local moreNews = parts.label(parent, prefix .. "more_news", { 0, 0, 7, 7 }, "block", "fire_tint")
  moreNews:enableClickthrough()

  local function titleOf(tab)
    return tab.title .. (tab.badge and tab.badge > 0 and string.format(" (%d new)", tab.badge) or "")
  end

  -- The tabs that had no room, for a menu.
  function tabs.hiddenItems()
    local items = {}
    for i, tab in ipairs(hidden) do
      items[i] = { text = titleOf(tab), onClick = function() options.onPick(tab.id) end }
    end
    return items
  end

  local function make(id)
    local label = parts.label(parent, prefix .. "tab_" .. id, { 0, 0, 10, rowHeight }, "tab")
    label.notch = parts.notch("tab_notch", parent, { 0, 0, notch, rowHeight }, "fill", "field",
      prefix .. "tab_" .. id .. "_notch")
    label.badge = parts.label(parent, prefix .. "tab_" .. id .. "_badge", { 0, 0, 10, 16 }, "badge")
    label.badge:enableClickthrough()
    parts.click(label, function(which)
      if which == "LeftButton" then
        options.onPick(id)
      end
    end)
    return label
  end

  -- A tab: id, title, badge (a number of new things). note is a word or two at the right end, or nil.
  function tabs.set(list, frontId, note)
    local room = parent:get_width()
    if close then
      room = room - menuWidth
      parts.place(close, room, y, menuWidth, rowHeight)
      parts.place(closeIcon, room + 7, y + 8, 16, 16)
    end
    if menu then
      room = room - menuWidth
      parts.place(menu, room, y, menuWidth, rowHeight)
      parts.place(menuIcon, room + 7, y + 8, 16, 16)
      parts.shown(menu, #list > 0)
      parts.shown(menuIcon, #list > 0)
    end

    local function measure(tab, front)
      local title = parts.escape(tab.title)
      local wide = parts.width(front and "<b>" .. title .. "</b>" or title, 14) + 2 * padding + (front and tail or 0)
      local badge = tab.badge and tab.badge > 0 and (tab.badge > 99 and "99+" or tostring(tab.badge)) or nil
      return wide, badge, badge and parts.width("<b>" .. badge .. "</b>", 11, "mono") + 8 or 0
    end

    -- The front tab always gets its place, so the others are the ones to go.
    local kept, all = 0, startX
    for _, tab in ipairs(list) do
      local wide, _, extra = measure(tab, tab.id == frontId)
      local whole = wide + (extra > 0 and extra + 6 or 0)
      all = all + whole
      kept = tab.id == frontId and whole or kept
    end
    local moreWide = parts.width("+" .. #list, 14) + 2 * padding
    local row = all > room and room - moreWide or room
    local x, used, left = startX, {}, kept
    hidden = {}
    for _, tab in ipairs(list) do
      local front = tab.id == frontId
      local wide, badge, extra = measure(tab, front)
      local whole = wide + (badge and extra + 6 or 0)
      left = front and 0 or left
      if x + whole + left > row then
        hidden[#hidden + 1] = tab
      else
        local label = tabs.labels[tab.id] or make(tab.id)
        tabs.labels[tab.id], used[tab.id] = label, true
        parts.shown(label, true)
        parts.place(label, x, y, whole, rowHeight)
        parts.style(label, front and frontKind or "tab", nil, string.format("0px 0px 0px %dpx", padding))
        parts.write(label, parts.escape(tab.title), 14)
        parts.tip(label, nil, tab.title .. (front and ", open" or "") .. (badge and ", " .. badge .. " new" or ""))
        parts.shown(label.notch, front and tail > 0)
        parts.place(label.notch, x + whole - notch, y, notch, rowHeight)
        parts.shown(label.badge, badge ~= nil)
        if badge then
          parts.place(label.badge, x + whole - extra - padding + 2 - (front and tail or 0), y + 8, extra, 16)
          parts.write(label.badge, badge, 11, "center")
        end
        x = x + whole
      end
    end
    for id, label in pairs(tabs.labels) do
      if not used[id] then
        parts.shown(label, false)
        parts.shown(label.notch, false)
        parts.shown(label.badge, false)
      end
    end

    parts.shown(more, #hidden > 0)
    local news = false
    if #hidden > 0 then
      local titles = {}
      for i, tab in ipairs(hidden) do
        titles[i] = titleOf(tab)
        news = news or (tab.badge or 0) > 0
      end
      parts.place(more, x, y, moreWide, rowHeight)
      parts.write(more, "+" .. #hidden, 14, "center")
      parts.tip(more, "More: " .. table.concat(titles, ", "))
      x = x + moreWide
      parts.place(moreNews, x - 9, y + 6, 7, 7)
    end
    parts.shown(moreNews, news)

    local wide = note and parts.width(parts.escape(note), 13) + 8 or 0
    local fits = note ~= nil and x + wide <= room
    if fits and not tabs.note then
      tabs.note = parts.label(parent, prefix .. "note", { 0, 0, 10, rowHeight }, "dim")
    end
    if tabs.note then
      parts.shown(tabs.note, fits)
      if fits then
        parts.place(tabs.note, room - wide, y, wide, rowHeight)
        parts.write(tabs.note, parts.escape(note), 13, "right")
      end
    end
  end

  return tabs
end
