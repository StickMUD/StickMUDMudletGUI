-- One table for each GMCP message the panels read, by its name: the example on the game's own GMCP pages
-- (src/doc/help/development/gmcp*.md in the StickMUD repository). A message with a bare text body is a string.
-- Do not change one in a test: t.copy(fixtures["Char.Vitals"], { hp = 10 }) makes a changed copy.
local fixtures = {}

fixtures["Char.Name"] = { fullname = "Admin Copilot", name = "Copilot" }

fixtures["Char.Vitals"] = {
  maxsp = 60, sp = 0, enemyhealth = "0", enemy = "None", fp = 0, maxhp = 60, maxfp = 60, hp = 60, nl = 1202,
}

fixtures["Char.Stats"] = { dex = 1, str = 1, con = 1, int = 1 }

fixtures["Char.Guild.Info"] = {
  guild = "psionicist", level = 22, percent = 41.37, rank = "Shaper of Thought", post = "Council member",
  powers = { { id = "resonance", name = "Resonance", value = "clear", step = 6, steps = 10, percent = 23 } },
}

fixtures["Char.MaxStats"] = { maxstr = 1, maxcon = 1, maxdex = 1, maxint = 1 }

-- The page shows 8 of the 63 fields. The rest are a new character's.
fixtures["Char.Status"] = {
  name = "Copilot", fullname = "Admin Copilot", session_login = "Sun Dec 20 22:59:45 2026", session_rooms = 1,
  race = "human", level = 1, xp = 0, class = "Adventurer", gold = 0, bank = 0, qp = 0, gender = "male",
  title = "the Newborn", nl = 1202, dead = "No", brave = "No (30%)", drunk = "No", hunger = "No", thirst = "No",
  disguise = "No", align = "Neutral", sit = "No", rest = "No", frog = "No", invis = "No", summonable = "Yes",
  pkable = "No", hallucinating = "No", poisoned = "No", confused = "No", draincon = "No", drainint = "No",
  draindex = "No", drainstr = "No", amulet = "No", armour = "No", belt = "No", boots = "No", bracers = "No",
  cloak = "No", girdle = "No", gloves = "No", helmet = "No", leggings = "No", mask = "No", necklace = "No",
  ring = "No", ring2 = "No", shield = "No", shoulders = "No", incentive_eligible = "No", incentive_active = "No",
  incentive_time_remaining = 0, incentive_base_progress = 0, incentive_base_complete = "No",
  incentive_m1_progress = 0, incentive_m1_complete = "No", incentive_m2_progress = 0, incentive_m2_complete = "No",
  incentive_m3_progress = 0, incentive_m3_complete = "No", incentive_next_milestone = 0,
  incentive_all_complete = "No",
}

-- The page shows 2 of the 63 labels. The rest are from the game's source.
fixtures["Char.StatusVars"] = {
  name = "Name", fullname = "Full Name", session_login = "Login Time", session_rooms = "Entered Rooms", race = "Race",
  level = "Level", xp = "Experience", class = "Guild", gold = "Gold", bank = "Bank", qp = "Quest Points",
  gender = "Gender", title = "Title", nl = "Next Level", dead = "Dead", brave = "Brave", drunk = "Drunk",
  hunger = "Hunger", thirst = "Thirst", disguise = "Disguise", align = "Alignment", sit = "Sitting", rest = "Resting",
  frog = "Frogged", invis = "Invisible", summonable = "Summonable", pkable = "PK Flag",
  hallucinating = "Hallucinating", poisoned = "Poisoned", confused = "Confused", draincon = "CON Drain",
  drainint = "INT Drain", draindex = "DEX Drain", drainstr = "STR Drain", amulet = "Amulet", armour = "Armour",
  belt = "Belt", boots = "Boots", bracers = "Bracers", cloak = "Cloak", girdle = "Girdle", gloves = "Gloves",
  helmet = "Helmet", leggings = "Leggings", mask = "Mask", necklace = "Necklace", ring = "Ring", ring2 = "Ring 2",
  shield = "Shield", shoulders = "Shoulders", incentive_eligible = "Incentive Eligible",
  incentive_active = "Incentive Active", incentive_time_remaining = "Time Remaining (sec)",
  incentive_base_progress = "Base Progress (%)", incentive_base_complete = "Base Complete",
  incentive_m1_progress = "Milestone 1 (%)", incentive_m1_complete = "Milestone 1 Complete",
  incentive_m2_progress = "Milestone 2 (%)", incentive_m2_complete = "Milestone 2 Complete",
  incentive_m3_progress = "Milestone 3 (%)", incentive_m3_complete = "Milestone 3 Complete",
  incentive_next_milestone = "Next Milestone", incentive_all_complete = "All Milestones Done",
}

fixtures["Char.Training.List"] = {
  {
    rank = "Non-existent", skill = "psionic.clairsentience.mindsight", active = "Yes", percent = "0.00%",
    name = "Mindsight",
  },
  {
    rank = "Non-existent", skill = "combat.weapon.1h pointed", active = "Yes", percent = "0.00%", name = "1h pointed",
  },
}

fixtures["Char.Session.Training"] = {
  { percent = "0.33%", name = "Psionic", skill = "psionic" },
  { percent = "0.37%", name = "Ironmind", skill = "psionic.psychometabolism.ironmind" },
}

fixtures["Char.Help.List"] = { guilds = { "bards", "demote" }, communication = { "allow", "ask" } }

fixtures["Char.Guild.Help.List"] = {
  general = { "ability_levels", "bard_ranks" }, commands = { "bard", "campsite" },
}

fixtures["Char.Guild.Help.Info"] = {
  info = "# Piano\n\n\n## Description\n\nThere is a special piano that was left behind at the abandoned Performing Arts Center along Godshire in Tristeza. Anyone can play it, if they know how.\n\nThe piano has a magical property when played by a Bard. It will transport the player to the Bard's guild entrance.",
  topic = "piano",
}

fixtures["Char.Abilities.Add"] = {
  monitor = { warn = 0, expires = 12, id = "356a192b7913b04c54574d18c28d46e6395428ab" }, name = "ironmind",
}

fixtures["Char.Abilities.Remove"] = {
  monitor = { id = "356a192b7913b04c54574d18c28d46e6395428ab" }, name = "ironmind",
}

fixtures["Char.Abilities.Update"] = {
  monitor = { warn = 1, id = "356a192b7913b04c54574d18c28d46e6395428ab" }, name = "ironmind",
}

fixtures["Char.Cooldowns.Add"] = {
  cooldown = { remaining = 4, duration = 4, id = "d025867cb9a1c87f0399858e4a432b9f635a59bd" },
  name = "crystalshaping",
}

fixtures["Char.Resistances.List"] = {
  { desc = "very competent", name = "resist_fire" },
  { desc = "above average", name = "resist_physical" },
}

fixtures["Char.Resistances.Add"] = { desc = "above average", name = "resist_cold" }

fixtures["Char.Resistances.Update"] = { desc = "quite competent", name = "resist_cold" }

fixtures["Char.Resistances.Remove"] = "resist_fire"

fixtures["Char.Defenses.List"] = {
  { desc = "Ironmind", id = "356a192b7913b04c54574d18c28d46e6395428ab", name = "ironmind" },
}

fixtures["Char.Defenses.Add"] = {
  desc = "Ironmind", id = "356a192b7913b04c54574d18c28d46e6395428ab", name = "ironmind",
}

fixtures["Char.Defenses.Remove"] = { id = "356a192b7913b04c54574d18c28d46e6395428ab", name = "ironmind" }

fixtures["Char.Afflictions.List"] = {
  {
    cure = "A priest's elixir of hearing cures it.", desc = "You cannot hear.",
    id = "720eede600fc1f3dd9ab4b6b25a58162b2d648c5", name = "deaf", time = 58, type = "condition",
  },
  {
    desc = "kistrike (strength)", id = "ac3478d69a3c81fa62e60f5c3696165a4e5e6ac4", name = "kistrike", time = 95,
    type = "effect",
  },
}

fixtures["Char.Afflictions.Add"] = {
  cure = "A priest's elixir of hearing cures it.", desc = "You cannot hear.",
  id = "720eede600fc1f3dd9ab4b6b25a58162b2d648c5", name = "deaf", time = 58, type = "condition",
}

fixtures["Char.Afflictions.Remove"] = { id = "720eede600fc1f3dd9ab4b6b25a58162b2d648c5", name = "deaf" }

fixtures["Char.Buffs.List"] = {
  {
    desc = "You act twice each round.", id = "e135226fa64b2f20f655ebfcd0eac4193fdbe65f", name = "hasted", time = 20,
    type = "condition",
  },
}

fixtures["Char.Buffs.Add"] = {
  desc = "You act twice each round.", id = "e135226fa64b2f20f655ebfcd0eac4193fdbe65f", name = "hasted", time = 20,
  type = "condition",
}

fixtures["Char.Buffs.Remove"] = { id = "e135226fa64b2f20f655ebfcd0eac4193fdbe65f", name = "hasted" }

fixtures["Char.Items.List"] = {
  location = "inv",
  items = {
    {
      icon = 0, attrib = "t", name = "Tinkly, the fairy of enlightenment",
      id = "d87cd4035032a30bb9ebe9d6001719135d0e920f",
    },
  },
}

fixtures["Char.Items.Add"] = {
  item = { icon = 0, attrib = "t", name = "A jewelled dagger", id = "450a7b5e34394819853eaeee6fd28f4cd0c28009" },
  location = "14df6ef72f742c740b6488f91c666f0fffdaf78e",
}

fixtures["Char.Items.Remove"] = {
  item = { icon = 0, attrib = "t", name = "A jewelled dagger", id = "450a7b5e34394819853eaeee6fd28f4cd0c28009" },
  location = "inv",
}

fixtures["Char.Items.Update"] = {
  item = {
    icon = 0, attrib = "l", name = "A jewelled dagger (wielded)", id = "450a7b5e34394819853eaeee6fd28f4cd0c28009",
  },
  location = "inv",
}

fixtures["Room.Info"] = {
  exits = { east = 18, south = 20 }, environment = "Shop", map = "", coords = "", details = { "shop" },
  name = "Common shop", num = 19, area = "City of Tristeza",
}

fixtures["Room.Players"] = { { fullname = "Admin Copilot is here", name = "copilot" } }

fixtures["Room.AddPlayer"] = { fullname = " Mortaltwo is here", name = "mortaltwo" }

fixtures["Room.RemovePlayer"] = "mortaltwo"

fixtures["Room.WrongDir"] = "up"

fixtures["Comm.Channel.List"] = {
  { command = "auction", caption = "Auction notices (listen only)", name = "auction" },
  { command = "broadcast", caption = "StickMUD Broadcast channel (listen only, always on)", name = "broadcast" },
}

fixtures["Comm.Channel.Players"] = {
  { channels = { "auction", "broadcast", "chat", "event", "info", "mort", "newbie" }, name = "mortalone" },
  { channels = { "auction", "broadcast", "chat", "event", "info", "mort", "newbie" }, name = "copilot" },
}

fixtures["Comm.Channel.Text"] = { text = "{CHAT} Mortalone: hello all", talker = "mortalone", channel = "chat" }

fixtures["Group"] = {
  count = 2, leader = "mortalone",
  members = {
    {
      info = { maxsp = 60, sp = 0, fp = 0, maxhp = 60, here = "Yes", lvl = 1, maxfp = 60, hp = 60 },
      name = "mortalone",
    },
    {
      info = { maxsp = 60, sp = 0, fp = 0, maxhp = 60, here = "Yes", lvl = 1, maxfp = 60, hp = 60 },
      name = "mortaltwo",
    },
  },
  exp = 0, groupname = "",
}

fixtures["Game.Info"] = { event = "level" }

fixtures["Game.Players.List"] = {
  {
    level = 1, coder = 400, gender = "male", afk = 0, race = "human", exprate_hour = 0, name = "copilot",
    opt_in_pk = 0, guild = "none",
  },
  {
    level = 1, coder = 0, gender = "male", afk = 0, race = "human", exprate_hour = 0, name = "mortalone",
    opt_in_pk = 0, guild = "none",
  },
}

fixtures["Game.Players.Info"] = {
  level = 1, age = "58s", coder = 0, alignment = "Neutral", gender = "female", afk = 0, race = "human",
  exprate_hour = 0, opt_in_pk = 0, guild = "none", name = "mortaltwo",
}

-- The tier that each theme needs, beside those of the other values.
local function themesAt(tier, others)
  for _, theme in ipairs({ "wildfire", "riptide", "wildwood", "gale", "starfall", "winter", "warlord", "bones",
    "clockwork", "harlequin" }) do
    others[theme] = tier
  end
  return others
end

fixtures["Char.Flair"] = {
  tier = 5, tier_name = "Fabled", shown = 1, blocked = 0, words = "Ask me about ships",
  choices = { card = "water", name = "gold", banner = "none", frame = "laurel", scene = "none", movement = "on",
    edge = "none", crest = "none", sweep = "none" },
  parts = {
    card = { gold = 0, fire = 0, water = 0, earth = 0, wind = 0, spirit = 0 },
    name = themesAt(8, { plain = 0, gold = 1, fire = 4, water = 4, earth = 4, spirit = 4 }),
    banner = { none = 0, fire = 2, water = 2, earth = 2, wind = 2, spirit = 2 },
    frame = { none = 0, line = 3, laurel = 3, thorns = 3, flames = 3, stars = 3 },
    scene = { none = 0, fire = 4, water = 4, earth = 4, wind = 4, spirit = 4 },
    movement = { off = 0, on = 5 },
    edge = themesAt(7, { none = 0 }),
    crest = themesAt(8, { none = 0 }),
    sweep = themesAt(9, { none = 0 }),
  },
}

-- The parts in Char.Flair of a game with six tiers, where the last one is God-like.
fixtures.sixTiers = {
  card = fixtures["Char.Flair"].parts.card,
  name = { plain = 0, gold = 1, fire = 4, water = 4, earth = 4, spirit = 4 },
  banner = fixtures["Char.Flair"].parts.banner,
  frame = fixtures["Char.Flair"].parts.frame,
  scene = fixtures["Char.Flair"].parts.scene,
  movement = fixtures["Char.Flair"].parts.movement,
}

-- What Game.Players.List and Game.Players.Info have besides, for a player who has chosen everything.
fixtures.flair = {
  tier = 5, words = "Ask me about ships", clan_tag = "EMBER",
  flair = { card = "fire", name = "spirit", banner = "wind", frame = "stars", scene = "earth", movement = "on",
    edge = "gale", crest = "winter", sweep = "bones" },
}

fixtures["Game.Events.List"] = {
  { type = 4, has_session = 1, has_top = 0, name = "Solo Boss", id = "SOLOBOSS" },
  { type = 2, has_session = 1, has_top = 1, name = "Turkey Apocalypse", id = "TURKEYAPOC" },
}

fixtures["Game.Events.Active"] = {
  {
    type = 2,
    top = {
      leaderboard = {
        { rank = 1, timestamp = 1797743743, kills = 12, name = "Mortalone" },
        { rank = 2, timestamp = 1797740143, kills = 7, name = "Mortaltwo" },
      },
      event_name = "Zombie Apocalypse", total_participants = 2, event_id = "ZOMBIEAPOC",
    },
    end_time = 1797833807, start_time = 1797830207, name = "Zombie Apocalypse", id = "ZOMBIEAPOC",
  },
  { type = 6, end_time = 0, start_time = 0, name = "Daily Player Incentive", id = "PLRINCENTIVE" },
}

fixtures["Game.Events.Upcoming"] = {
  {
    event_type = 4, event_name = "Solo Hunt", event_id = "SOLOHUNT", description = "", end_time = 0,
    start_time = 1798160400,
  },
}

fixtures["Game.Events.Start"] = {
  type = 1, end_time = 1797833827, start_time = 1797830227, name = "Enhanced Experience Rate", id = "ENHANCEDEXP",
}

fixtures["Game.Events.End"] = { type = 2, name = "Zombie Apocalypse", id = "ZOMBIEAPOC" }

fixtures["Game.Events.Target"] = {
  target = {
    announced_at = 1797830265, time_remaining = 900, area_id = 29,
    teaser_next = "The mystical device hums... another target will be revealed soon.", time_limit = 900,
    area = "Forest South of Tristeza", name = "Black leather belt",
  },
  event_id = "SOLOHUNT",
}

fixtures["Char.Events.Session"] = {
  { rank = 1, event_name = "Zombie Apocalypse", event_id = "ZOMBIEAPOC", total_participants = 1, kills = 0 },
  {
    milestone_2_complete = 0, milestone_2_progress = 0, base_progress = 0, event_id = "PLRINCENTIVE",
    milestone_1_complete = 0, all_milestones_complete = 0, milestone_1_progress = 0,
    event_name = "Daily Player Incentive", next_milestone = 1, milestone_3_complete = 0, time_remaining = 86194,
    milestone_3_progress = 0, base_complete = 0,
  },
}

fixtures["Client.Media.Play"] = {
  type = "sound", direction = "east", loops = "1", caption = "footsteps approach", key = "move.arrive", volume = "20",
  url = "https://raw.githubusercontent.com/StickMUD/StickMUDSounds/master/sounds/", name = "world/steps_arrive.mp3",
}

fixtures["Core.Goodbye"] = "Goodbye, adventurer"

-- The page has no example of this one.
fixtures["Client.Media.Stop"] = { key = "ambience", fadeaway = "true" }

-- A busy evening for the players list, and long lists of effects and things.

local races = {
  "human", "elf", "dwarf", "hobbit", "dark elf", "half-orc", "troll", "gnome", "illithid", "tiefling", "ogre",
}
local guilds = {
  "none", "bard", "druid", "fighter", "healer", "mage", "necromancer", "ninja", "priest", "psionicist", "thief",
}
local starts = { "al", "bor", "cae", "dra", "el", "far", "gor", "hal", "il", "jor" }
local ends = { "dan", "wyn", "mir", "thas", "ric", "vara" }

-- Every tenth is a coder, every seventh is away, every ninth is open to player killing.
fixtures.players60 = {}
for i = 1, 60 do
  fixtures.players60[i] = {
    name = starts[(i - 1) % 10 + 1] .. ends[math.floor((i - 1) / 10) + 1],
    race = races[i % #races + 1], guild = guilds[i * 3 % #guilds + 1], level = i * 37 % 300 + 1,
    gender = i % 2 == 0 and "female" or "male", coder = i % 10 == 0 and 100 or 0, afk = i % 7 == 0 and 1 or 0,
    opt_in_pk = i % 9 == 0 and 1 or 0, exprate_hour = i % 10 == 0 and 0 or i * 12345,
  }
end

-- Twenty Char.Abilities.Add messages. Every fifth has no end.
fixtures.effects20 = {}
for i = 1, 20 do
  fixtures.effects20[i] = {
    name = "effect " .. i,
    monitor = { id = string.format("%040x", i), expires = i % 5 == 0 and -1 or i * 15, warn = 0 },
  }
end

-- Two bodies of Char.Items.List: 50 things carried and 50 in a room, all with names of their own, some of them long.
local things = {
  "torch", "loaf of bread", "short sword", "leather sack", "iron ring", "kite shield (worn)", "jewelled dagger",
  "scroll of protection from evil spirits", "pair of dusty old boots", "map <of> the \"northern\" & eastern coasts",
}
local owners = { "small", "Large", "faded", "Rowena's", "dwarven" }
local function fifty(location, kinds, from)
  local items = {}
  for i = 1, 50 do
    items[i] = {
      icon = 0, id = string.format("%040x", from + i), attrib = kinds[i % #kinds + 1],
      name = "A " .. owners[math.floor((i - 1) / 10) + 1] .. " " .. things[(i - 1) % 10 + 1],
    }
  end
  return { location = location, items = items }
end
fixtures.carried50 = fifty("inv", { "t", "w", "l", "c", "W" }, 1000)
fixtures.room50 = fifty("room", { "m", "t", "d", "c" }, 2000)

return fixtures
