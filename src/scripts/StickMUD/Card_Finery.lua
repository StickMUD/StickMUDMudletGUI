StickMUD.finery = StickMUD.finery or {}

local finery = StickMUD.finery
local art, bus, layout, parts, timers = StickMUD.art, StickMUD.bus, StickMUD.layout, StickMUD.parts, StickMUD.timers

local crestSize, sparkSize, sweepSize = parts.themeSizes.crest, parts.themeSizes.sparks, parts.themeSizes.sweep
-- With less of it in sight nobody can tell what a crest shows.
local leastCrest = 70

-- What a flair wears around the card: the edge's theme and measures, and the crest's picture. nil for what this package
-- cannot draw, and so for "none".
local function wornBy(flair)
  local edge = flair and parts.themes[flair.edge]
  return edge and flair.edge, edge and edge.tile, flair and parts.themePath(flair.crest, "crest")
end

-- The width and the height of a crest drawn at this part of its size, and how far down in it the card's edge lies.
local function crestAt(part)
  local function sized(length)
    return math.floor(length * (part or 1) + 0.5)
  end
  return sized(crestSize.width), sized(crestSize.height), sized(crestSize.line)
end

-- How far the edge and the crest, at this part of its size, reach beyond the card: left, top, right, bottom.
function finery.margins(flair, part)
  local edge, tile, crest = wornBy(flair)
  local side, top, bottom = 0, 0, 0
  if edge then
    side, top, bottom = tile.side, tile.top, tile.bottom
  end
  return side, math.max(top, crest and select(3, crestAt(part)) or 0), side, bottom
end

-- The pieces of an edge around a card, each as put(id, piece, x, y, w, h).
local function layEdge(tile, at, put)
  local x, y, w, h = at.x, at.y, at.w, at.h + (at.more or 0)
  -- Cut within a step, a strip would end with half a leaf or star.
  local wide, high = w - w % tile.step, h - h % tile.step
  local left, top = x + math.floor((w - wide) / 2), y + math.floor((h - high) / 2)
  for i = 1, math.ceil(wide / tile.length) do
    local from = (i - 1) * tile.length
    local long = math.min(tile.length, wide - from)
    put("top" .. i, "edge-top", left + from, y - tile.top, long, tile.top)
    put("bottom" .. i, "edge-bottom", left + from, y + h, long, tile.bottom)
  end
  for i = 1, math.ceil(high / tile.length) do
    local from = (i - 1) * tile.length
    local long = math.min(tile.length, high - from)
    put("left" .. i, "edge-left", x - tile.side, top + from, tile.side, long)
    put("right" .. i, "edge-right", x + w, top + from, tile.side, long)
  end
  local across, inner = tile.side + tile.corner, tile.corner
  put("top_left", "corner-top-left", x - tile.side, y - tile.top, across, tile.top + inner)
  put("top_right", "corner-top-right", x + w - inner, y - tile.top, across, tile.top + inner)
  put("bottom_left", "corner-bottom-left", x - tile.side, y + h - inner, across, tile.bottom + inner)
  put("bottom_right", "corner-bottom-right", x + w - inner, y + h - inner, across, tile.bottom + inner)
end

-- What a sweep's picture lacks at its top, right, bottom and left when this part of the time, 0 to 1, has passed.
local function sweepCut(theme, part)
  local way = parts.themes[theme].sweep
  -- A quarter of the picture lies over the card.
  local all = sweepSize[way] * 3 / 4
  local at = math.floor(all * part + 0.5)
  if way == "up" then
    return at, 0, all - at, 0
  end
  return 0, at, 0, all - at
end

local onTop = { "top_left", "top_right", "bottom_left", "bottom_right", "crest" }

-- A set of labels for one card, on the container or the scroll box that the card is on.
function finery.on(parent)
  local set, made, used, playing = {}, {}, {}, nil
  -- The sweep that is on its way: theme, began, timer, and its two labels.
  local going
  -- The theme of a sweep whose pictures are not here yet.
  local late
  -- Whether a label is there that was not, or not in sight, so that it is not in step with the others.
  local fresh

  local function take(id, x, y, w, h)
    local label = made[id]
    if not label then
      label = parts.label(parent, "finery_" .. id, { x, y, w, h }, "text")
      label:enableClickthrough()
      made[id] = label
    end
    fresh = fresh or not used[id]
    used[id] = true
    parts.place(label, x, y, w, h)
    parts.shown(label, true)
    return label
  end

  local function finish(now)
    for id, label in pairs(made) do
      if not now[id] then
        used[id] = nil
        parts.restMovie(label)
        parts.shown(label, false)
      end
    end
  end

  -- Puts the corners and the crest over the tiles, and with all the whole edge over a sweep that was just made.
  local function order(all)
    for _, label in pairs(all and made or {}) do
      label:raise()
    end
    for _, id in ipairs(onTop) do
      if made[id] then
        made[id]:raise()
      end
    end
  end

  -- Puts all of it over what was made on the card since.
  function set.raise()
    if going then
      going.band:raise()
      going.sparks:raise()
    end
    order(true)
  end

  -- Lays the two over the card. The sparks keep their size, so a card that is smaller cuts them at all sides.
  local function follow(at)
    local wide, high = math.min(sparkSize.width, at.w), math.min(sparkSize.height, at.h)
    parts.place(going.band, at.x, at.y, at.w, at.h)
    parts.place(going.sparks, at.x + math.floor((at.w - wide) / 2), at.y + math.floor((at.h - high) / 2), wide, high)
    parts.style(going.sparks, "movie", { left = math.floor((sparkSize.width - wide) / 2),
      top = math.floor((sparkSize.height - high) / 2) })
  end

  -- Ends a sweep. After the popup closed its labels are gone, and to delete them again does nothing.
  function set.still()
    late = nil
    if going then
      killTimer(going.timer)
      going.band:delete()
      going.sparks:delete()
      going = nil
    end
  end

  local function step()
    local part = (timers.now() - going.began) / sparkSize.seconds
    -- It is below 0 when the computer's clock was put back.
    if part < 0 or part >= 1 then
      return set.still()
    end
    local top, right, bottom, left = sweepCut(going.theme, part)
    parts.style(going.band, "picture_cut", { path = parts.themePath(going.theme, "sweep"), top = top, right = right,
      bottom = bottom, left = left })
  end

  -- Lets a theme go over the card once. set.dress keeps it on the card, and ends it when the flair has it no more.
  function set.sweep(at, theme)
    set.still()
    if not parts.themes[theme] then
      return
    end
    local band, sparks = art.have(parts.themePath(theme, "sweep")), art.have(parts.themePath(theme, "sparks"))
    if not (band and sparks) then
      late = theme
      return
    end
    going = { theme = theme, began = timers.now() }
    for _, id in ipairs({ "band", "sparks" }) do
      going[id] = parts.label(parent, "finery_" .. (id == "band" and "sweep" or id), { at.x, at.y, at.w, at.h }, "text")
      going[id]:enableClickthrough()
    end
    follow(at)
    parts.movie(going.sparks, parts.themePath(theme, "sparks"))
    -- The timer comes first, as the first step may end it all: the clock was put back, or the labels took too long.
    going.timer = tempTimer(0.033, step, true)
    step()
    order(true)
  end

  -- at, { x, y, w, h }, is the card, and at.more how far it goes on below what is in sight. "low" is how far below the
  -- card's top a crest without room above may come, and "part" the part of its size that it is drawn at.
  function set.dress(at, flair, moves, room, low, part)
    local edge, tile, crest = wornBy(flair)
    -- What reaches past room is left out, as Geyser counts a negative place from the other side.
    local now, movies, before = {}, {}, #parent.windows
    local play = edge and (moves and edge .. " moves" or edge)
    fresh = false
    if edge then
      layEdge(tile, at, function(id, piece, x, y, w, h)
        local left, top = math.max(-x, 0), math.max(-y, 0)
        w, h = math.min(w - left, room.w - x - left), math.min(h - top, room.h - y - top)
        if w > 0 and h > 0 then
          local label = take(id, x + left, y + top, w, h)
          parts.style(label, "movie", { left = left, top = top })
          now[id], movies[label] = true, parts.themePath(edge, piece)
        end
      end)
    end
    -- They move in step, so none begins before the pictures of all are here.
    local here = true
    for _, path in pairs(movies) do
      here = art.have(path) and here
    end
    if not here then
      play = nil
    end
    if fresh or play ~= playing then
      for label, path in pairs(movies) do
        parts.movie(label, here and path or nil, true)
        if not moves then
          parts.restMovie(label)
        end
      end
      playing = play
    end
    if crest then
      local wide, tall, line = crestAt(part)
      local x, y = at.x + math.floor(at.w / 2) - math.floor(wide / 2), at.y - line
      y = y + math.min(math.max(-y, 0), math.max((low or 0) - (tall - line), 0))
      local cut = math.max(-y, 0)
      local high = math.min(tall - cut, room.h - y - cut)
      if high >= leastCrest * (part or 1) and x >= 0 and x + wide <= room.w then
        -- At its own size its picture has two pixels to a point.
        local pixels = 2 * crestSize.height / tall
        parts.style(take("crest", x, y + cut, wide, high), "picture_cut", { path = crest,
          top = math.floor(cut * pixels + 0.5), bottom = math.floor((tall - cut - high) * pixels + 0.5) })
        now.crest = true
      end
    end
    finish(now)
    if #parent.windows > before then
      order()
    end
    if going and moves and flair and flair.sweep == going.theme then
      follow(at)
    elseif late and moves and flair and flair.sweep == late then
      set.sweep(at, late)
    else
      set.still()
    end
  end

  function set.undress()
    finish({})
    set.still()
  end

  return set
end

local worn

-- Dresses the card in a popup, and changes what it wears. popup.low is how far below its top a crest may reach.
function finery.dress(popup, flair, moves)
  popup.finery = popup.finery or finery.on(popup.whole)
  worn = popup
  -- The readouts below stay free.
  popup.finery.dress(popup.at, flair, moves, { w = Geyser:get_width(), h = layout.r.strip.y }, popup.low)
end

-- Lets a theme go over the card in a popup, which is dressed already.
function finery.sweep(popup, theme)
  popup.finery.sweep(popup.at, theme)
end

function finery.undress()
  if worn and worn.closed then
    worn.finery.still()
  elseif worn then
    worn.finery.undress()
  end
  worn = nil
end

bus.on("popup", "finery", function()
  if worn and worn.closed then
    finery.undress()
  end
end)
