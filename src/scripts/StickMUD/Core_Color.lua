-- Counting with colors. The MudForge interface takes this file as it is.
StickMUD.color = StickMUD.color or {}

local color = StickMUD.color

function color.luminance(red, green, blue)
  local function linear(value)
    value = value / 255
    return value <= 0.04045 and value / 12.92 or ((value + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
end

-- The three numbers that Mudlet's own functions take for a color.
function color.numbers(hex)
  local red, green, blue = hex:match("^#(%x%x)(%x%x)(%x%x)$")
  return tonumber(red, 16), tonumber(green, 16), tonumber(blue, 16)
end

-- The color halfway from one to another, or another part of the way. That words in it can be read where they can in both
-- is not so for any two colors. For those of a name and its light a test looks at it.
function color.between(hexA, hexB, part)
  local a, b = { color.numbers(hexA) }, { color.numbers(hexB) }
  for i = 1, 3 do
    a[i] = math.floor(a[i] + (b[i] - a[i]) * (part or 0.5) + 0.5)
  end
  return string.format("#%02x%02x%02x", unpack(a))
end

local function hexLuminance(hex)
  return color.luminance(color.numbers(hex))
end

function color.contrast(hexA, hexB)
  local a, b = hexLuminance(hexA), hexLuminance(hexB)
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
end

-- The color as it is, or as far toward the ink as it takes to read it on the field. Without a color it is the ink.
function color.readable(hex, ink, field)
  hex = hex or ink
  local near, part = hex, 0
  while color.contrast(near, field) < 4.5 and part < 1 do
    part = part + 0.1
    near = color.between(hex, ink, part)
  end
  return near
end
