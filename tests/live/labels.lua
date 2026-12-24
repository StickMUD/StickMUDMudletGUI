-- What the labels of Character, Effects and Skills show, from the top: place, room, words. "wrong" names what a picture
-- would show as cut or as lying over something else, by the size Mudlet itself gives for each text.
local shown, wrong = {}, {}

local function gather(inside, made)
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
      gather(widget, made)
    end
  end
  return made
end

for _, id in ipairs({ "character", "effects", "skills" }) do
  local panel = StickMUD.panels.defs[id]
  if StickMUD.panels.isVisible(id) then
    local labels = gather(panel.box, {})
    table.sort(labels, function(a, b) return a.y < b.y or a.y == b.y and a.x < b.x end)
    for i, one in ipairs(labels) do
      if one.wide > one.w + 1 or one.high > one.h + 2 then
        wrong[#wrong + 1] = string.format("%s is cut: %d x %d in %d x %d", one.name, one.wide, one.high, one.w, one.h)
      end
      for j = i + 1, #labels do
        local other = labels[j]
        if other.top >= one.top + one.high then
          break
        elseif one.left + one.wide > other.left + 1 and other.left + other.wide > one.left + 1
          and one.top + one.high > other.top + 3 and #wrong < 20 then
          wrong[#wrong + 1] = one.name .. " lies over " .. other.name
        end
      end
      if i <= 60 then
        shown[#shown + 1] = string.format("%d,%d %dx%d %s", one.x, one.y, one.w, one.h, one.text:sub(1, 90))
      end
    end
    shown[#shown + 1] = string.format("%s: %d labels in %dx%d", id, #labels, panel.w, panel.h)
  end
end
return { shown = shown, wrong = wrong }
