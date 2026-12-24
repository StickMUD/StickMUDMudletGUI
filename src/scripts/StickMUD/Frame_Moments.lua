StickMUD.moments = StickMUD.moments or { waiting = {} }

local moments = StickMUD.moments
local bus, layout, parts = StickMUD.bus, StickMUD.layout, StickMUD.parts

local seconds, atMost = 3, 5
-- The drawing of the pennant's end is 10 wide and 32 high.
local tailShare = 10 / 32

local kinds = {
  level = { "You gained a level", "level" }, rank = { "You rose in rank", "rank" }, rip = { "You have died", "grave" },
  boom = { "Boom!", "boom" }, zombie = { "A zombie falls", "monster" }, trooper = { "A trooper falls", "helmet" },
  turkey = { "A turkey falls", "creature" }, werewolf = { "A werewolf falls", "creature" },
  snowflake_common = { "You caught a snowflake", "snowflake" },
  snowflake_special = { "You caught a rare snowflake", "snowflake" }, egg_white = { "You found an egg", "egg" },
  egg_colored = { "You found a painted egg", "egg" }, clover3 = { "You found a clover", "clover" },
  clover4 = { "You found a four-leaf clover", "clover" }, flag_white = { "You took the white flag", "flag" },
  flag_red = { "You took the red flag", "flag" }, flag_blue = { "You took the blue flag", "flag" },
  delivery = { "Package delivered", "parcel" },
}

local function place()
  local r, box = layout.r and layout.r.moment, moments.box
  if not (moments.now and r and box) then
    return
  end
  local tail = math.floor(r.h * tailShare)
  local side = math.min(40, r.h - 8)
  local left = 16 + side + 14
  local room = r.w - left - tail - 6
  parts.place(box, r.x, r.y, r.w, r.h)
  parts.place(moments.back, 0, 0, r.w - tail, r.h)
  parts.place(moments.tail, r.w - tail, 0, tail, r.h)
  parts.place(moments.icon, 16, math.floor((r.h - side) / 2), side, side)
  parts.place(moments.words, left, 0, math.max(room, 1), r.h)
  local size, words = 30, kinds[moments.now][1]
  while size > 18 and parts.width(parts.escape(words), size, "banner") > room do
    size = size - 1
  end
  if size == 18 then
    -- One line of this size, or two: the banner has the height for that.
    words = parts.wrap(words, math.max(room, 1), size, "banner")
  else
    words = parts.escape(words)
  end
  parts.write(moments.words, words, size)
  box:raiseAll()
  parts.raisePopup()
end

local function follow()
  if moments.timer then
    killTimer(moments.timer)
    moments.timer = nil
  end
  moments.now = table.remove(moments.waiting, 1)
  parts.shown(moments.box, moments.now ~= nil)
  parts.banner = moments.now and moments.box or nil
  if moments.now then
    moments.icon.setIcon(kinds[moments.now][2])
    place()
    moments.timer = tempTimer(seconds, follow)
  else
    -- A screen reader speaks up when words change, so the same moment later needs a change.
    parts.write(moments.words, "", 14)
  end
end

-- A fight can end many at once: what already waits is not added again.
local function happened(event)
  if not kinds[event] or table.contains(moments.waiting, event) or #moments.waiting >= atMost then
    return
  end
  moments.waiting[#moments.waiting + 1] = event
  if not moments.now then
    follow()
  end
end

function moments.start()
  moments.stop()
  local box = parts.container("sm_moment", Geyser, { 0, 0, 10, 10 })
  moments.box = box
  moments.back = parts.label(box, "back", { 0, 0, 10, 10 }, "block", "fill")
  parts.tip(moments.back, nil, "Close")
  parts.click(moments.back, function(which)
    if which == "LeftButton" and moments.now then
      follow()
    end
  end)
  moments.tail = parts.icon("tab_notch", box, { 0, 0, 10, 10 }, "fill", "tail")
  moments.icon = parts.icon("level", box, { 0, 0, 10, 10 }, "on", "icon")
  moments.words = parts.label(box, "words", { 0, 0, 10, 10 }, "banner")
  moments.words:enableClickthrough()
  moments.words:setLiveRegion("polite")
  parts.shown(box, false)
  bus.on("moment", "moments", happened)
  bus.on("layout", "moments", place)
end

function moments.stop()
  bus.off("moments")
  if moments.timer then
    killTimer(moments.timer)
  end
  moments.timer, moments.now, moments.box, moments.waiting = nil, nil, nil, {}
  parts.banner = nil
end
