StickMUD.realms = StickMUD.realms or {}

local towns = {
  fire = { "Flashburn", "Emberlight", "Cinderfel", "Scorchmark", "Ashenbane" },
  water = { "Eloria", "Crystalcove", "Misthollow", "Murkvale", "Drowndeep" },
  earth = { "Darkhill", "Stonehaven", "Dustmere", "Grimehold", "Tombrock" },
  wind = { "Westhorn", "Zephyrglade", "Galewatch", "Howlmoor", "Voidgust" },
  spirit = { "Eidolon", "Soulrest", "Twilightveil", "Hauntfen", "Dreadshade" },
}

local byTown = {}
for realm, names in pairs(towns) do
  for _, name in ipairs(names) do
    byTown[name] = realm
  end
end

-- "City of Eidolon" as "Eidolon".
function StickMUD.realms.town(area)
  return (area:gsub("^City of ", ""):gsub("^Town of ", ""):gsub("^Village of ", ""))
end

-- The whole name has to match: Grimhold is a free town, Grimehold one of earth's.
function StickMUD.realms.of(area)
  if type(area) ~= "string" then
    return nil
  end
  return byTown[StickMUD.realms.town(area)]
end
