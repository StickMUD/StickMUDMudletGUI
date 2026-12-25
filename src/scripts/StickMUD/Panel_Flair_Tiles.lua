-- What the panel "Your flair" draws each part with: its title, and a tile for each value.
StickMUD.flairTiles = StickMUD.flairTiles or {}

local tiles = StickMUD.flairTiles
local card, parts, state = StickMUD.card, StickMUD.parts, StickMUD.state
local support, theme = StickMUD.support, StickMUD.theme

local gap = 7
-- The widest that one choice gets.
local widestTile = 120
local bannerWidth, bannerHeight = 480, 102

local function wordOf(section, value)
  return section.words and section.words[value] or state.capital(value)
end

-- A title, a few words about it when there is room, and at the right or else below the name of a tier on a pennant:
-- gold when the player has it.
function tiles.title(self, sheet, page, id, title, note, tier, x, y, wide)
  local size, high = self.textSize, math.floor(self.textSize * 1.8)
  local room, below = wide, 0
  title = "<b>" .. parts.escape(parts.shorten(title, wide, size, "text", true)) .. "</b>"
  local titleWide = parts.width(title, size)
  if tier and tier > 0 then
    local have, name = tier <= state.flair.tier, support.tiers[tier].name
    local html, tall = "<b>" .. name .. "</b>", math.floor(size * 1.45)
    local endWide, tagWide = parts.notchWidth(tall), parts.width(html, size - 2) + 14
    -- The letters of the title stand above the middle of its line, by about a seventh of their size.
    local at, top = x + wide - tagWide - endWide, y + math.floor((high - tall) / 2) - math.floor(size / 7 + 0.5)
    if at < x + titleWide + 8 then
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

-- What a choice shows of itself: the style of a label, its detail, and words.
local function face(section, value, wide, high)
  local part, word = section.part, wordOf(section, value)
  if part == "card" then
    local realm = value == "gold" and "or" or value
    return "block", realm .. "_fill", string.format('<span style="color: %s;">%s</span>', theme.color(realm .. "_on"),
      word)
  elseif part == "name" then
    local token = parts.nameToken(value)
    return "heading", nil,
      token and string.format('<span style="color: %s;">%s</span>', theme.color(token), word) or word
  elseif value == "none" or part == "movement" then
    return "text", nil, word
  elseif part == "banner" then
    return "picture_cut", { path = parts.bannerPath(value),
      left = math.max(math.floor(bannerWidth - bannerHeight * wide / high + 0.5), 0) }
  elseif part == "frame" then
    return "icon", parts.framePath(value)
  end
  return "picture_cut", card.scene(value, wide, high)
end

local function drawTile(self, sheet, page, section, value, x, y, wide, high)
  local id, on = section.part .. "_" .. value, self.wanted(section.part) == value
  local tile = sheet.label(id, on and "tile_on" or "tile", x, y, wide, high)
  local tier = state.flair.parts[section.part][value]
  local comes = tier > 0 and "Comes with " .. support.tiers[tier].name or nil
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

function tiles.draw(self, sheet, page, section, values, x, y, wide)
  local size, least = self.textSize, section.least or 0
  for _, value in ipairs(values) do
    local kind, _, words = face(section, value, 10, 10)
    if words then
      least = math.max(least, 18 + (kind == "heading" and parts.width(words, math.floor(size * 1.35), "heading")
        or parts.width(words, size)))
    end
  end
  local count = #values
  while count > 1 and count * (least + gap) - gap > wide do
    count = math.ceil(count / 2)
  end
  local each = math.min(math.floor((wide - (count - 1) * gap) / count), widestTile)
  local high = math.floor(size * 1.6) + 20
  for i, value in ipairs(values) do
    local column, line = (i - 1) % count, math.floor((i - 1) / count)
    drawTile(self, sheet, page, section, value, x + column * (each + gap), y + line * (high + gap), each, high)
  end
  return math.ceil(#values / count) * (high + gap)
end
