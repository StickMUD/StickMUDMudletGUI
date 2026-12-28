-- What the panel "Your flair" draws each part with: its title, and a tile for each value.
StickMUD.flairTiles = StickMUD.flairTiles or {}

local tiles = StickMUD.flairTiles
local card, parts, state = StickMUD.card, StickMUD.parts, StickMUD.state
local support, theme = StickMUD.support, StickMUD.theme

local gap = 7
-- The widest that one choice gets, unless its word needs more.
local widestTile = 120
-- With more choices than this each line takes as many as fit.
local evenLines = 6
local bannerWidth, bannerHeight = 480, 102

local function wordOf(section, value)
  local several = parts.themes[value]
  return section.words and section.words[value] or several and several.title or state.capital(value)
end

-- A title, a few words about it when there is room, and at the right or else below the name of a tier on a pennant:
-- gold when the player has it.
function tiles.title(self, sheet, page, id, title, note, tier, x, y, wide, others)
  local size, high = self.textSize, math.floor(self.textSize * 1.8)
  local room, below = wide, 0
  title = "<b>" .. parts.escape(parts.shorten(title, wide, size, "text", true)) .. "</b>"
  local titleWide = parts.width(title, size)
  if tier and tier > 0 then
    local have, name = tier <= state.flair.tier, support.list()[tier].name
    local html, tall = "<b>" .. parts.escape(name) .. "</b>", math.floor(size * 1.45)
    local endWide, tagWide = parts.notchWidth(tall), parts.width(html, size - 2) + 14
    -- The letters of the title stand above the middle of its line, by about a seventh of their size.
    local at, top = x + wide - tagWide - endWide, y + math.floor((high - tall) / 2) - math.floor(size / 7 + 0.5)
    -- Below as soon as one of the others has no room: the choices would else move when that one is picked.
    local widest = tagWide
    for other in pairs(others or {}) do
      widest = math.max(widest, parts.width("<b>" .. parts.escape(support.list()[other].name) .. "</b>",
        size - 2) + 14)
    end
    if at + tagWide - widest < x + titleWide + 8 then
      at, top, below = x, y + high, tall + 6
    else
      room = wide - tagWide - endWide - 8
    end
    parts.tip(sheet.label(id .. "_tag", have and "chip_gold" or "chip_off", at, top, tagWide, tall, html, size - 2,
      "center"), "Comes with " .. name .. (have and ", which you have" or ""))
    local tail = sheet.take(id .. "_tag_end", function()
      return parts.notch("button_notch", page, { 0, 0, 10, 10 }, "or_fill", "field", id .. "_tag_end")
    end)
    parts.style(tail, "notch", { path = parts.tinted("button_notch", have and "or_fill" or "sunk"), surface = "field" })
    parts.place(tail, at + tagWide, top, endWide, tall)
  end
  sheet.label(id .. "_title", "text", x, y, titleWide, high, title, size)
  if note and titleWide + 9 + parts.width(note, size - 1) <= room then
    sheet.label(id .. "_note", "dim", x + titleWide + 9, y, room - titleWide - 9, high, note, size - 1)
  end
  return high + below
end

-- The lower left part of an edge's upper strip, as large as it is on a card. In a style a moving picture stands still at
-- its first step.
local function strip(value, wide, high)
  local tile = parts.themes[value].tile
  local across = math.min(wide, tile.length, tile.top * wide / high)
  return { path = parts.themePath(value, "edge-top"), top = math.floor(2 * (tile.top - across * high / wide) + 0.5),
    right = math.floor(2 * (tile.length - across) + 0.5) }
end

-- What a choice shows of itself: the style of a label, its detail, and words.
local function face(section, value, wide, high)
  local part, word = section.part, wordOf(section, value)
  if part == "card" then
    local realm = value == "gold" and "or" or value
    return "block", realm .. "_fill", string.format('<span style="color: %s;">%s</span>', theme.color(realm .. "_on"),
      word)
  elseif part == "name" then
    return "heading", nil, parts.colored(word, parts.nameToken(value))
  elseif value == "none" or part == "movement" then
    return "text", nil, word
  elseif part == "banner" then
    return "picture_cut", { path = parts.bannerPath(value),
      left = math.max(math.floor(bannerWidth - bannerHeight * wide / high + 0.5), 0) }
  elseif part == "frame" then
    return "icon", parts.framePath(value)
  elseif part == "edge" then
    return "picture_cut", strip(value, wide, high)
  elseif part == "crest" then
    return "icon", parts.themePath(value, "crest")
  elseif part == "sweep" then
    -- A sweep looks the same by day, and the colors of the day are dark ones for letters.
    return "sheen", theme.nameColors[value].night
  end
  return "picture_cut", card.scene(value, wide, high)
end

local function drawTile(self, sheet, page, section, value, x, y, wide, high)
  local id, on = section.part .. "_" .. value, self.wanted(section.part) == value
  local tile = sheet.label(id, on and "tile_on" or "tile", x, y, wide, high)
  local tier = state.flair.parts[section.part][value]
  local comes = tier > 0 and "Comes with " .. support.list()[tier].name or nil
  local word = wordOf(section, value)
  parts.tip(tile, word .. (comes and ". " .. comes or ""), string.format("%s: %s%s%s", section.title, word,
    on and ", chosen" or "", comes and ". " .. comes or ""))
  parts.click(tile, function(which)
    if which == "LeftButton" then
      self.pick(section.part, value)
    end
  end)
  local edge = on and 4 or 1
  local kind, detail, words = face(section, value, wide - 2 * edge, high - 2 * edge)
  local art = sheet.take(id .. "_art", function()
    local new = parts.label(page, id .. "_art", { 0, 0, 10, 10 }, "text")
    new:enableClickthrough()
    return new
  end)
  parts.style(art, kind, detail, words and kind ~= "heading" and "3px 0px 0px 0px" or nil)
  parts.place(art, x + edge, y + edge, wide - 2 * edge, high - 2 * edge)
  parts.write(art, words or "", kind == "heading" and math.floor(self.textSize * 1.35) or self.textSize, "center")
end

local function drawTiles(self, sheet, page, section, values, x, y, wide)
  local size, least = self.textSize, section.least or 0
  for _, value in ipairs(values) do
    local kind, _, words = face(section, value, 10, 10)
    if words then
      least = math.max(least, 18 + (kind == "heading" and parts.width(words, math.floor(size * 1.35), "heading")
        or parts.width(words, size)))
    end
  end
  local count = #values
  if count > evenLines then
    count = math.max(math.min(count, math.floor((wide + gap) / (least + gap))), 1)
  end
  while count > 1 and count * (least + gap) - gap > wide do
    count = math.ceil(count / 2)
  end
  local each = math.min(math.floor((wide - (count - 1) * gap) / count), math.max(widestTile, least))
  local high = math.floor(size * 1.6) + 20
  for i, value in ipairs(values) do
    local column, line = (i - 1) % count, math.floor((i - 1) / count)
    drawTile(self, sheet, page, section, value, x + column * (each + gap), y + line * (high + gap), each, high)
  end
  return math.ceil(#values / count) * (high + gap)
end

-- Returns how high they are. The names in several colors are longer, so they have lines of their own below the others.
function tiles.draw(self, sheet, page, section, values, x, y, wide)
  local first, several = {}, {}
  for _, value in ipairs(values) do
    local list = section.part == "name" and parts.themes[value] and several or first
    list[#list + 1] = value
  end
  local high = drawTiles(self, sheet, page, section, first, x, y, wide)
  return high + (several[1] and drawTiles(self, sheet, page, section, several, x, y + high, wide) or 0)
end
