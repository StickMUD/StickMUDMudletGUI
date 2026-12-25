local panels, parts, state, timers = StickMUD.panels, StickMUD.parts, StickMUD.state, StickMUD.timers

local panel = { id = "effects", title = "Effects", icon = "effects",
  topics = { "effects", "resists", "status", "training" } }

-- ---- Using an ability again -------------------------------------------------------------------------------------

local function set(words)
  local made = {}
  for word in words:gmatch("%S+") do
    made[word] = true
  end
  return made
end

-- The abilities whose effects or cooldowns the game tells of, by the guild that has them. A member may enter the bare
-- name of one ("bare"), unless it is also a word of the game's own ("other" has what to send then). Those in "lead"
-- do not work without a target or a choice, or would by themselves take any corpse or play for everybody in the room,
-- so the player finishes them. What attacks without a target is left out. The effects of others' abilities come under
-- their names too, so what is not listed here is not offered.
local uses = {
  bard = { bare = set("darkness invisibility scan"),
    lead = set("animate fortification inspiration relaxation resist") },
  druid = { bare = set("barkskin forage kinship rootedness scan seasonsong thornward"),
    lead = set("bondbeast lifecircle wildshape") },
  fighter = { bare = set("concentrate defend scan"), lead = set("berserk") },
  healer = { bare = set("darkness detectdivine invisibility luck scan shield summonsprite"),
    lead = set("insight lresist"), other = { light = "invoke light" } },
  mage = { bare = set("aura darkness darkvision detectinvis detectmagic dragonskin image invisibility lightvision"
    .. " pocket scan shadow"), lead = set("wall"), other = { light = "cast light", disguise = "cast disguise as " } },
  necromancer = { bare = set("darkness deathshroud earthmeld gravemist gravestench scan summonlycanthrope"
    .. " summonundead withstanddeath"),
    lead = set("absorblife animatedead ashwall controlundead energysiphon lifeleech manadrain") },
  ninja = { bare = set("hide scan sneak"), lead = set("assassin kifocus meditate nlook"),
    other = { parry = "parry on", disguise = "ndisguise as " } },
  priest = { bare = set("airsteel dark detectdivine detectinvis earthmeld lux scan shield summonangel summondemon"),
    lead = set("absorb meditate store web") },
  psionicist = { bare = set("adrenalsurge biofeedback cellrepair crystalshaping dampenpain ironmind mindsight"
    .. " precognition scan stillpoint thoughtform trance"), lead = {} },
  thief = { bare = set("hide scan sneak"), lead = set("backstab garrote peek plant steal tlook tmark warmup"),
    other = { demon_flame = "dflame" } },
}

-- What to send for an ability of the player's guild. One that ends with a space is for the player to finish.
local function commandFor(name)
  local own = uses[state.status.guild]
  if own then
    return own.bare[name] and name or own.lead[name] and name .. " " or own.other and own.other[name]
  end
end

-- The game lists all skills of the guild, and calls one without any training points yet non-existent. Such an effect
-- was likely somebody else's, unless a cooldown came with it: the game tells of those only to who used the ability.
local function unused(name)
  if state.abilitiesUsed[name] then
    return false
  end
  for _, skill in ipairs(state.training) do
    if skill.active and skill.path[#skill.path] == name and (skill.rank or ""):find("^Non%-existent") then
      return true
    end
  end
  return false
end

local function running(name)
  for _, effect in ipairs(state.effects) do
    if effect.name == name then
      return true
    end
  end
  return false
end

-- ---- The rows ---------------------------------------------------------------------------------------------------

local sections = {
  { kind = "affliction", title = "Afflictions", icon = "bad", token = "fire_tint" },
  { kind = "ability", title = "Abilities", icon = "skills", token = "or_tint" },
  { kind = "buff", title = "Buffs", icon = "heart", token = "earth_tint" },
  { kind = "defense", title = "Defenses", icon = "shield", token = "earth_tint" },
  { kind = "cooldown", title = "Cooldowns", icon = "soon", token = "dim" },
}

local function shown(name)
  return (name:gsub("_", " "):gsub("^[a-z]", string.upper))
end

-- The game ends an effect itself, so one whose time is over is still there and only has no time to show.
local function timeOf(effect)
  local left = effect.ends and effect.ends - timers.now() or 0
  return left > 0 and timers.text(left) or effect.kind == "ability" and "active" or ""
end

-- The time is not in the row's name: a screen reader would hear of a new name each second. It has a label of its own.
local function effectRow(effect, section)
  local name = shown(effect.name)
  local cure = effect.kind == "affliction" and (effect.cure or "No known cure") or nil
  return {
    key = effect.id, icon = section.icon, iconToken = section.token, right = timeOf(effect), tip = effect.desc,
    text = effect.warn and name .. " (ends soon)" or name, note = cure, wraps = true,
    name = name .. (effect.warn and ", ends soon" or "") .. (cure and ", " .. cure or ""),
  }
end

local function readyRow(name)
  local command = commandFor(name)
  local open = command:sub(-1) == " "
  return {
    key = "ready " .. name, icon = "play", iconToken = "ink", text = shown(name), right = "ready",
    tip = open and string.format("Write “%s” for you to finish", command:sub(1, -2)) or "Use " .. shown(name),
    onClick = function()
      -- It may have been used since the last drawing.
      if running(name) then
        return
      elseif open then
        StickMUD.typing.lead(command:sub(1, -2))
      else
        StickMUD.typing.press(command)
      end
    end,
  }
end

local function rows()
  local all = {}
  local function add(title, list)
    if list[1] then
      all[#all + 1] = { key = title, text = title, heading = true }
    end
    for _, row in ipairs(list) do
      all[#all + 1] = row
    end
  end
  for _, section in ipairs(sections) do
    local list = {}
    for _, effect in ipairs(state.effects) do
      if effect.kind == section.kind then
        list[#list + 1] = effectRow(effect, section)
      end
    end
    if section.kind == "ability" then
      for _, name in ipairs(state.abilitiesSeen) do
        if commandFor(name) and not running(name) and not unused(name) then
          list[#list + 1] = readyRow(name)
        end
      end
    end
    add(section.title, list)
  end
  local resists = {}
  for _, resist in ipairs(state.resists) do
    resists[#resists + 1] = { key = "resist " .. resist.name, icon = "armour", iconToken = "dim",
      text = shown(resist.name), right = resist.desc }
  end
  add("Resistances", resists)
  return all
end

-- ---- The panel --------------------------------------------------------------------------------------------------

local function tick(self)
  local values = {}
  for _, effect in ipairs(state.effects) do
    values[effect.id] = timeOf(effect)
  end
  self.list.values(values)
end

function panel:build(box)
  self.list = parts.list(box, { rowHeight = 34 })
end

function panel:draw()
  self.list.size = self.textSize
  self.list.empty = state.told.effects and "No effects right now." or "What affects you shows here."
  self.list.set(rows())
  local timed = false
  for _, effect in ipairs(state.effects) do
    timed = timed or effect.ends ~= nil and effect.ends > timers.now()
  end
  if timed then
    timers.every("panel.effects", function() tick(self) end)
  else
    timers.stop("panel.effects")
  end
end

panels.register(panel)
