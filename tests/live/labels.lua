-- What the labels of some panels and of the open popup show, from the top: place, room, words. livePlace names one
-- panel, the strip or the card to look at in place of those. "wrong" names what a picture would show as cut or as lying
-- over something else, by the size Mudlet itself gives for each text.
local shown, wrong = {}, {}

-- What is in a scroll box counts from the box and may be out of sight, so each box is a list of its own.
local function gather(inside, made, boxes)
  for name, widget in pairs(inside.windowList) do
    if not widget.hidden then
      local text = widget.html and widget.html:gsub("^<div[^>]*>", ""):gsub("</div>$", "") or ""
      if text ~= "" then
        local wide, high = getLabelSizeHint(name)
        local x, y, w, h = widget:get_x(), widget:get_y(), widget:get_width(), widget:get_height()
        local label = { name = name, x = x, y = y, w = w, h = h, wide = wide, high = high,
          text = text:gsub("<br>", " / "):gsub("<[^>]*>", "") }
        local align = widget.html:match('align="(%a+)"')
        label.left = align == "right" and x + w - wide or align == "center" and x + (w - wide) / 2 or x
        -- A label's words stand in its middle.
        label.top = y + (h - high) / 2
        made[#made + 1] = label
      end
      if widget.type == "scrollBox" and boxes then
        boxes[#boxes + 1] = widget
      else
        gather(widget, made, boxes)
      end
    end
  end
  return made
end

local function report(id, inside, boxes)
  local labels = gather(inside, {}, boxes)
  -- By where the words stand, which the early break below counts on.
  table.sort(labels, function(a, b) return a.top < b.top or a.top == b.top and a.left < b.left end)
  for i, one in ipairs(labels) do
    if one.wide > one.w + 1 or one.high > one.h + 2 then
      wrong[#wrong + 1] = string.format("%s is cut: %d x %d in %d x %d", one.name, one.wide, one.high, one.w, one.h)
    end
    for j = i + 1, #labels do
      local other = labels[j]
      if other.top >= one.top + one.high then
        break
      -- A clan tag stands behind the name, and the line below that can be longer.
      elseif other.name ~= one.name:gsub("_text$", "_tag") and one.left + one.wide > other.left + 1
        and other.left + other.wide > one.left + 1
        and one.top + one.high > other.top + 3 and #wrong < 20 then
        wrong[#wrong + 1] = one.name .. " lies over " .. other.name
      end
    end
    if i <= 60 then
      shown[#shown + 1] = string.format("%d,%d %dx%d %s", one.x, one.y, one.w, one.h, utf8.sub(one.text, 1, 90))
    end
  end
  shown[#shown + 1] = string.format("%s: %d labels in %dx%d", id, #labels, inside:get_width(), inside:get_height())
end

local places = {}
if livePlace == "strip" then
  places[1] = { "strip", StickMUD.strip.box }
end
for _, id in ipairs(livePlace and { livePlace } or { "character", "effects", "skills", "players", "party", "events",
  "help", "sound", "support", "flair", "settings" }) do
  if StickMUD.panels.defs[id] and StickMUD.panels.isVisible(id) then
    places[#places + 1] = { id, StickMUD.panels.defs[id].box }
  end
end
if StickMUD.parts.popupAt() and (not livePlace or livePlace == "card") then
  places[#places + 1] = { "popup", Geyser.windowList.sm_over.windowList.sm_popup }
end
if StickMUD.phone.box then
  places[#places + 1] = { "phone", StickMUD.phone.box }
end
for _, place in ipairs(places) do
  local boxes = {}
  report(place[1], place[2], boxes)
  for _, box in ipairs(boxes) do
    report(box.name, box)
  end
end
return { shown = shown, wrong = wrong }
