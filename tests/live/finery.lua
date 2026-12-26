-- For finery.txt and sweep.txt. liveFinery() says which edge and which crest the open card wears, or "nothing", and
-- fails when one of their labels reaches out of the window, covers the readouts, or moves unseen. liveRoom() says where
-- the card stands, and what shows of the crest and of the edge at its four sides. liveOver(x, y) tells whether a piece
-- of them is there.
local function pieces()
  local made = {}
  for name, widget in pairs(liveFind("sm_over").windowList) do
    local id = name:match("^sm_over_finery_(.*)$")
    if id and id ~= "sweep" and id ~= "sparks" then
      local path = widget.movie or widget.css:match('url%("([^"]*)"')
      local theme, piece = path:match("/art/themes/(%l+)%-(.*)@2x%.%l+$")
      made[#made + 1] = { name = name, label = widget, theme = theme, piece = piece, x = widget:get_x(),
        y = widget:get_y(), w = widget:get_width(), h = widget:get_height() }
    end
  end
  return made
end

function liveFinery()
  local width, height = Geyser:get_width(), StickMUD.layout.r.strip.y
  local edge, crest, moves = nil, nil, nil
  for _, one in ipairs(pieces()) do
    local plays = one.label.movie ~= nil and not one.label.resting
    if one.label.hidden then
      assert(not plays, one.name .. " moves unseen")
    else
      local place = string.format("%s at %d,%d %dx%d", one.name, one.x, one.y, one.w, one.h)
      assert(one.x >= 0 and one.y >= 0 and one.w > 0 and one.h > 0 and one.x + one.w <= width
        and one.y + one.h <= height, place .. " is out of the window")
      if one.piece == "crest" then
        crest = one.theme
      else
        assert(not edge or edge == one.theme and moves == plays, place .. " is not like the others")
        edge, moves = one.theme, plays
      end
    end
  end
  local made = { edge and string.format("edge %s %s", edge, moves and "moves" or "stands") }
  made[#made + 1] = crest and "crest " .. crest
  return made[1] and table.concat(made, ", ") or "nothing"
end

function liveRoom()
  local at, shows = StickMUD.parts.popupAt(), {}
  for _, one in ipairs(pieces()) do
    local side = one.piece:match("^edge%-(%l+)$") or one.piece == "crest" and "crest"
    if side and not one.label.hidden then
      shows[side] = (side == "left" or side == "right") and one.w or one.h
    end
  end
  return string.format("card %dx%d at %d,%d in %dx%d, crest %d, edge above %d, left %d, right %d, below %d", at.w, at.h,
    at.x, at.y, Geyser:get_width(), Geyser:get_height(), shows.crest or 0, shows.top or 0, shows.left or 0,
    shows.right or 0, shows.bottom or 0)
end

function liveOver(x, y)
  for _, one in ipairs(pieces()) do
    if not one.label.hidden and x >= one.x and y >= one.y and x < one.x + one.w and y < one.y + one.h then
      return true
    end
  end
  return false
end
