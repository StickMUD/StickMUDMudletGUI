-- That all 16 panels are there, and every icon of the rail with its picture.
local wanted = { "map", "watch", "room", "bag", "chat", "character", "effects", "skills", "players", "party", "events",
  "help", "sound", "support", "flair", "settings" }
for _, id in ipairs(wanted) do
  assert(StickMUD.panels.defs[id], "there is no panel " .. id)
end
assert(table.size(StickMUD.panels.defs) == #wanted, "there is a panel that nobody knows")

local icons = { "map", "room", "chat", "character", "effects", "bag", "players", "skills", "events", "sound", "help",
  "support", "settings" }
for _, id in ipairs(icons) do
  local spot = assert(StickMUD.rail.spots[id], "the rail has no icon " .. id)
  assert(not spot.hidden and not spot.icon.hidden, "the icon is hidden: " .. id)
  assert(io.exists(assert(spot.icon.css:match("([^\"'(]+%.svg)"), "no picture for " .. id)), "a dead picture: " .. id)
  assert(spot.spoken and spot.spoken ~= "", "no spoken name: " .. id)
end
assert(StickMUD.rail.spots.mark, "the rail has no mark")
assert(table.size(StickMUD.rail.spots) == #icons + 1, "the rail has an icon that nobody knows")
return { #wanted, #icons + 1 }
