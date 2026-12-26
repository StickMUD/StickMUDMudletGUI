-- For themes.txt. livePreview() says what the card in "Your flair" wears and where it stands, and fails when a piece
-- reaches out of the preview's page or lies under the card, and in a panel that is not very low also when the preview
-- scrolls. liveBand() says how much of the card's band is in sight and how high the end is, and fails when a scene or a
-- color could not be made out there, or the end has more than a quarter. liveChoices(size) says how much of the room
-- the choices have, and fails when it is less than half, or when they do not stand where they stood at the last call
-- with the same words. liveSection(part) gives the choices the whole panel and takes that section to its top,
-- liveSection() puts them back. livePlay(seconds) presses "Play" and holds the sweep where it is after so long,
-- livePlay() lets it go on. liveSwept() says whether one is on the card.
local panel = StickMUD.panels.defs.flair
local look = "sm_panel_flair_look"
local page = "sm_panel_flair_form_page"

local function box(widget)
  return { x = widget:get_x(), y = widget:get_y(), w = widget:get_width(), h = widget:get_height() }
end

function livePreview()
  local view, at = panel.view, panel.at
  local wide, high = view:get_width(), view:get_height()
  local all = 0
  local edge, crest, moves, side, tall, under
  for i, name in ipairs(view.windows) do
    local label, id = view.windowList[name], name:match("^" .. look .. "_finery_(.*)$")
    if name == look .. "_card" then
      under = i
    elseif id and not label.hidden and id ~= "sweep" and id ~= "sparks" then
      local one, path = box(label), label.movie or label.css:match('url%("([^"]*)"')
      local theme, piece = path:match("/art/themes/(%l+)%-(.*)@2x%.%l+$")
      assert(under, name .. " lies under the card")
      assert(one.x >= 0 and one.y >= 0 and one.x + one.w <= wide, string.format("%s at %d,%d %dx%d is out of the page",
        name, one.x, one.y, one.w, one.h))
      all = math.max(all, one.y + one.h)
      if piece == "crest" then
        crest, tall = theme, string.format("%dx%d", one.w, one.h)
      else
        local plays = label.movie ~= nil and not label.resting
        assert(not edge or edge == theme and moves == plays, name .. " is not like the others")
        edge, moves = theme, plays
        side = piece == "edge-left" and one.w or side
      end
    end
  end
  assert(panel.plan.rowHigh == 0 or all <= high, "the preview scrolls")
  -- Beside a scroll bar the page is narrower.
  all = math.max(all, at.y + at.h)
  local bar = all > high and 12 or 0
  assert(at.x * 2 + at.w == wide - bar, "the card is not in the middle")
  return string.format("%s, %s, card %dx%d at %d,%d, page %dx%d in sight %d, side %d, crest %s",
    edge and "edge " .. edge .. (moves and " moves" or " stands") or "no edge", crest and "crest " .. crest or "no crest",
    at.w, at.h, at.x, at.y, wide, all, high, side or 0, tall or "none")
end

function liveBand()
  local band, done = box(panel.look.box.windowList[look .. "_card_band"]), panel.endBox:get_height()
  local seen = math.min(band.h, panel.view:get_height() - panel.at.y)
  assert(seen >= 20, string.format("only %d of the band in sight", seen))
  assert(done <= panel.h / 4, string.format("the end has %d of %d", done, panel.h))
  return string.format("%d of the band in sight, the end %d of %d", seen, done, panel.h)
end

local stood = {}

function liveChoices(size)
  local form, look, done = box(panel.form), box(panel.view), box(panel.endBox)
  local all = panel.h - done.h
  local place = string.format("%d below a preview of %d", panel.form.at[2], look.h)
  assert(form.h >= all / 2, string.format("the choices have only %d of %d", form.h, all))
  assert((stood[size] or place) == place, "the choices moved from " .. (stood[size] or "") .. " to " .. place)
  stood[size] = place
  return string.format("%s: %d of %d for the choices, at %s", size, form.h, all, place)
end

function liveSection(part)
  local form, inside = panel.form, liveFind(page)
  local up = 0
  if part then
    form:raiseAll()
    form.at = nil
    StickMUD.parts.place(form, 0, 0, panel.w, panel.h)
    up = liveFind(page .. "_" .. part .. "_title"):get_y() - 10
  end
  for name, widget in pairs(inside.windowList) do
    moveWindow(name, widget:get_x(), widget:get_y() - up)
  end
  if not part then
    StickMUD.panels.refresh("flair")
  end
  return part and part .. " at " .. up + 10 or "back"
end

function livePlay(seconds)
  local timers = StickMUD.timers
  if not seconds then
    timers.now, liveNow = liveNow or timers.now, nil
    return "goes on"
  end
  liveNow = liveNow or timers.now
  timers.now = liveNow
  liveClick(page .. "_sweep_play")
  local at = liveNow() + seconds
  timers.now = function() return at end
  return "held after " .. seconds .. " s"
end

function liveSwept()
  local band, sparks = panel.view.windowList[look .. "_finery_sweep"], panel.view.windowList[look .. "_finery_sparks"]
  assert(not band == not sparks, "one of the two labels is there without the other")
  if not band then
    assert(not windowType(look .. "_finery_sweep") and not windowType(look .. "_finery_sparks"), "a label is left")
    return "no sweep"
  end
  local at, card, lights = box(band), panel.at, box(sparks)
  assert(at.x == card.x and at.y == card.y and at.w == card.w and at.h == card.h, "the sweep is not on the card")
  assert(lights.x >= at.x and lights.y >= at.y and lights.x + lights.w <= at.x + at.w
    and lights.y + lights.h <= at.y + at.h, "the sparks reach out of the card")
  return "sweep " .. band.css:match("/art/themes/(%l+)%-sweep%.png")
end
