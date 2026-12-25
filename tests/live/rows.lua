-- What the lists of Room and Bag show, row by row from the top: indent, icon, text, value, actions. "wrong" names what
-- a picture would show as cut or overlapping.
local shown, wrong = {}, {}

local function words(widget)
  return (widget.html:gsub("<[^>]*>", ""))
end

for _, id in ipairs({ "room", "bag" }) do
  local list = StickMUD.panels.isVisible(id) and StickMUD.panels.defs[id].list
  local rows = {}
  for name, widget in pairs(list and list.windowList or {}) do
    local row, part = name:match("_(row%d+)_?(.*)$")
    if row and not widget.hidden then
      rows[row] = rows[row] or { parts = {} }
      if part == "" then
        rows[row].y, rows[row].base = widget.at[2], widget
      elseif part ~= "icon" then
        table.insert(rows[row].parts, { x = widget.at[1], w = widget.at[3], text = words(widget),
          needs = StickMUD.parts.width(words(widget), list.size - 1) })
      end
    end
  end
  local sorted = {}
  for _, row in pairs(rows) do
    sorted[#sorted + 1] = row
  end
  table.sort(sorted, function(a, b) return a.y < b.y end)
  for i, row in ipairs(sorted) do
    table.sort(row.parts, function(a, b) return a.x < b.x end)
    local line, reached = {}, 0
    for _, part in ipairs(row.parts) do
      line[#line + 1] = part.text
      if part.x < reached or part.x + part.w > row.base.at[3] or part.needs > part.w + 1 then
        wrong[#wrong + 1] = part.text
      end
      reached = part.x + part.w
    end
    if sorted[i + 1] and row.y + row.base.at[4] > sorted[i + 1].y then
      wrong[#wrong + 1] = "the row under " .. line[1]
    end
    if i <= 40 then
      shown[#shown + 1] = string.format("%d+%d %s", row.y, row.parts[1].x, table.concat(line, " | "))
    end
  end
  if list and list.windowList[list.name .. "_empty"] and not list.windowList[list.name .. "_empty"].hidden then
    shown[#shown + 1] = words(list.windowList[list.name .. "_empty"])
  end
  if list then
    shown[#shown + 1] = string.format("%d rows in %dx%d", #sorted, list:get_width(), list:get_height())
  end
end
return { shown = shown, wrong = wrong }
