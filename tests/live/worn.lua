-- For flair.txt and service.txt. liveWorn() says what the open card shows of a player's flair beside its colors, and
-- liveRowWorn(name) what the row in the Players panel shows, each in one order with commas between, or "nothing".
-- Frames, scenes and banners go by the file of the picture that shows. liveWear() clicks "Wear this", whose name has the
-- text size in it.
local function shows(name)
  local found, widget = pcall(liveFind, name)
  return found and not widget.hidden and widget
end

local function together(made)
  return made[1] and table.concat(made, ", ") or "nothing"
end

local function still(widget, kind, ending)
  local file = widget and widget.css:match("art/" .. kind .. "s/([^/\"]+)%" .. ending .. "\"")
  return file and kind .. " " .. file or nil
end

local function moving(widget, kind)
  local file = widget and widget.movie and not widget.resting
    and widget.movie:match("art/movement/" .. kind .. "%-([^/]+)@2x%.gif$")
  return file and "moving " .. kind .. " " .. file or nil
end

function liveWorn()
  local made = {}
  for _, one in ipairs({ { "mark_support", "heart" }, { "words", "words" } }) do
    made[#made + 1] = shows("sm_popup_" .. one[1]) and one[2] or nil
  end
  local band, frame = shows("sm_popup_band"), shows("sm_popup_frame")
  made[#made + 1] = liveFind("sm_over_card").css:find("double", 1, true) and "gold edge" or nil
  made[#made + 1] = still(frame, "frame", ".png")
  made[#made + 1] = moving(frame, "frame")
  made[#made + 1] = still(band, "scene", ".jpg")
  made[#made + 1] = moving(band, "scene")
  made[#made + 1] = StickMUD.parts.gleaming[shows("sm_popup_name")] and "light" or nil
  return together(made)
end

function liveRowWorn(name)
  for id, widget in pairs(StickMUD.panels.defs.players.list.windowList) do
    local row = id:match("^(.*_row%d+)_text$")
    if row and not widget.hidden and (widget.html:gsub("<[^>]*>", ""):gsub("\226\128\140", "")):find("^" .. name) then
      local made = { widget.html:find("^<div[^>]*><b><span") and "color" or nil }
      for _, part in ipairs({ "tag", "heart" }) do
        made[#made + 1] = shows(row .. "_" .. part) and part or nil
      end
      made[#made + 1] = still(shows(row .. "_banner"), "banner", "-" .. StickMUD.theme.mode .. ".png")
      return together(made)
    end
  end
  error("no row begins with " .. name)
end

function liveWear()
  for name, widget in pairs(StickMUD.panels.defs.flair.endBox.windowList) do
    if name:find("_wear%d+$") and not widget.hidden then
      return liveClick(name)
    end
  end
  error("there is no \"Wear this\"")
end
