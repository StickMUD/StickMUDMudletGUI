local panels, parts, state, timers = StickMUD.panels, StickMUD.parts, StickMUD.state, StickMUD.timers

local panel = { id = "events", title = "Events", icon = "events", topics = { "events" } }

-- How long something that is due may take before the panel stops saying that it is about to happen, in seconds.
local patience = 300

-- ---- What the game sends of an event is of no certain type ------------------------------------------------------

local function number(v)
  v = (type(v) == "number" or type(v) == "string") and tonumber(v)
  return v and v >= 0 and v < 1e12 and math.floor(v) or nil
end

local function text(v)
  return type(v) == "string" and v ~= "" and v or nil
end

local function count(n, one, many)
  return string.format("%d %s", n, n == 1 and one or many or one .. "s")
end

-- "3 of 12 areas"
local function part(done, all, things)
  done, all = number(done), number(all)
  return done and all and done > 0 and string.format("%d of %d %s", done, all, things) or nil
end

-- ---- Your progress ----------------------------------------------------------------------------------------------

-- The numbers of an event, in the order they are told: field, one of it, many of it. more(own) gives what is no plain
-- number, and all(own) what everybody together has done. The game does not tell when the progress in a "quiet" event
-- changes. Of those only Trim the Tree's comes, at the sign-in: for the others, and for PK Carnage, the game takes
-- nobody for a participant today, so it sends nothing at all.
local known = {
  CAPTURETHEFLAG = { { "red_flags", "red flag" }, { "blue_flags", "blue flag" }, { "white_flags", "white flag" } },
  CAPTURETHECLOVER = { { "four_leaf_clovers", "four-leaf clover" }, { "clovers", "clover" } },
  DELIVERTHEPACKAGE = { { "gold_packages", "gold package" }, { "silver_packages", "silver package" },
    { "white_packages", "white package" }, { "npc_deliveries", "delivery", "deliveries" } },
  EASTEREGGHUNT = { { "white_eggs", "white egg" }, { "variety_count", "colored egg" } },
  BEATTHEBOSS = { more = function(own)
    local killed, all = 0, 0
    for _, area in ipairs(type(own.progress) == "table" and own.progress or {}) do
      if type(area) == "table" then
        killed, all = killed + (number(area.bosses_killed) or 0), all + (number(area.bosses_total) or 0)
      end
    end
    return part(killed, all, "bosses")
  end },
  FISHINGTOURNAMENT = { { "catches", "catch", "catches" }, { "points", "point" }, more = function(own)
    return text(own.best_catch) and "best catch " .. own.best_catch
  end },
  ZOMBIEAPOC = { { "kills", "kill" } },
  TROOPERAPOC = { { "kills", "kill" } },
  TURKEYAPOC = { { "kills", "kill" } },
  WEREWOLFAPOC = { { "kills", "kill" }, { "party_kills", "party kill" }, all = function(own)
    return part(own.areas_cleared, own.areas_total, "areas cleared")
  end },
  MURDERTHEMASCOT = { { "mascots_killed", "mascot" } },
  PKCARNAGE = { { "kills", "kill" }, { "unique_kills", "different player" }, { "deaths", "death" } },
  SNOWFLAKECOLLECT = { { "common_snowflakes", "snowflake" }, { "special_count", "special snowflake" } },
  SOLOHUNT = { quiet = true, { "treasures_found", "treasure" } },
  SOLOBOSS = { quiet = true, { "points", "point" }, more = function(own)
    return text(own.boss_defeated) and "defeated " .. own.boss_defeated
  end },
  EBONFLOWRAID = { quiet = true, { "damage", "damage", "damage" }, { "spawn_kills", "spawn killed", "spawns killed" },
    more = function(own) return number(own.killed_ebonflow) == 1 and "killed Ebonflow" end },
  SAILTHEWORLD = { quiet = true, more = function(own)
    local words, seconds = {}, number(own.best_duration)
    if text(own.best_ship) then
      words[1] = (seconds and "best time " .. timers.text(seconds) or "best trip") .. " with " .. own.best_ship
        .. (text(own.best_course) and " (" .. own.best_course .. ")" or "")
    end
    words[#words + 1] = text(own.current_ship) and "sailing " .. own.current_ship or nil
    return words[1] and table.concat(words, ", ")
  end },
  TRIMTHETREE = { quiet = true, { "hung", "bauble hung", "baubles hung" }, { "lit", "branch lit", "branches lit" },
    { "hooks_left", "hook left", "hooks left" }, all = function(own)
      return part(own.branches_lit, own.branches_total, "branches lit")
    end },
}

local function progressOf(event)
  local own, what = state.events.session[event.id], known[event.id]
  if not own or not what then
    return
  end
  local words, told = {}, false
  for _, one in ipairs(what) do
    local n = number(own[one[1]])
    told = told or n ~= nil
    words[#words + 1] = n and n > 0 and count(n, one[2], one[3]) or nil
  end
  words[#words + 1] = what.more and what.more(own) or nil
  words[#words + 1] = part(own.areas_completed, own.areas_total, "areas")
  -- In some events the game gives a place also to who has done nothing yet. And it tells the player's progress when the
  -- player scores, not when others do: what depends on them may be old.
  local rank, among = number(own.rank), number(own.total_participants)
  if words[1] and rank and rank > 0 then
    words[#words + 1] = parts.nth(rank) .. (among and among >= rank and " of " .. among or "")
      .. (what.quiet and "" or " when last told")
  end
  local line = words[1] and (what.quiet and "You, when last told: " or "You: ") .. table.concat(words, ", ")
    or told and not what.quiet and "You: nothing yet" or nil
  local all = what.all and what.all(own)
  if all then
    line = (line and line .. ". " or "") .. "All players together: " .. all .. " when last told"
  end
  return line
end

-- ---- Times ------------------------------------------------------------------------------------------------------

-- A list of our own, because Lua's names of days and months go by the computer's language, and there their letters may
-- come out broken.
local days = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local months = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

local function dayOf(when)
  local at = os.date("*t", when)
  return string.format("%s, %s %d", days[at.wday], months[at.month], at.day)
end

-- What the clock on the wall says where the player is. No script can ask Mudlet for the form that the player's system
-- uses, so it is the one of the times in Chat.
local function clockTime(when)
  return os.date("%H:%M", when)
end

-- With a wrong clock the computer does not know what day it is.
local function dayAndTime(when)
  local day, now = dayOf(when), state.gameTime()
  local at = os.date("*t", now)
  if state.events.unsure then
    return day .. ", " .. clockTime(when)
  elseif day == dayOf(now) then
    day = "Today"
  elseif day == dayOf(os.time{ year = at.year, month = at.month, day = at.day + 1, hour = 12 }) then
    day = "Tomorrow"
  end
  return day .. ", " .. clockTime(when)
end

-- What stands at the end of a row for a time: how long until then, or the words for when it has come.
local function untilThen(when, now, lead, due)
  local left = when - now
  return left > 0 and lead .. timers.text(left) or left > -patience and due or ""
end

local function timeOf(event)
  return event.ends and not state.events.unsure and untilThen(event.ends, state.gameTime(), "", "Ending") or ""
end

local function startOf(event)
  return event.starts and not state.events.unsure and untilThen(event.starts, state.gameTime(), "in ", "Starting")
    or ""
end

-- The end of a target is counted from what the game said was left, so no clock can be wrong about it.
local function targetTime(target)
  local left = target.ends and target.ends - timers.now()
  return left and (left > 0 and timers.text(left) or "Time is up") or ""
end

local function endOf(event)
  if not event.ends then
    return "No end time"
  elseif state.events.unsure then
    return "Ends " .. dayAndTime(event.ends)
  elseif timeOf(event) == "" then
    local today = dayOf(event.ends) == dayOf(state.gameTime())
    return "Was due to end " .. (today and "at " .. clockTime(event.ends) or "on " .. dayAndTime(event.ends))
  end
end

-- ---- An area ----------------------------------------------------------------------------------------------------

local mapAlias = "Go to ID or area"

-- "goto" is an alias of the mapper that Mudlet installs for this game. Other mappers do not have it, and the game does
-- not know the word.
local function mapGoes()
  return type(mmp) == "table" and type(mmp.gotoArea) == "function" and isActive(mapAlias, "alias", true) > 0
end

-- The alias takes a number for a room, "feature ..." for a kind of room, a number at the end for a choice and some
-- words there for a way to run. And what is entered passes through all aliases of the player, split at their separator.
-- So only a name of letters, with the signs that the game's areas have, and without those words goes in.
local function isPlainArea(area)
  local small, separator = state.lower(area), getCommandSeparator()
  if not area:find("^%*?%a[%a '(),.%-]*$") or small:find("^feature%f[%A]")
    or separator ~= "" and ("goto " .. area):find(separator, 1, true) then
    return false
  end
  for _, word in ipairs({ "gallop", "sprint", "dash", "runaway", "glide" }) do
    if small:sub(-#word) == word then
      return false
    end
  end
  return true
end

-- ---- The rows ---------------------------------------------------------------------------------------------------

local function heading(words)
  return { key = "heading " .. words, text = words, heading = true }
end

local function scoreOf(leader)
  local points, kills, seconds = number(leader.points), number(leader.kills), number(leader.duration)
  if points then
    return count(points, "point")
  elseif kills then
    return count(kills + (number(leader.party_kills) or 0), "kill")
  end
  return seconds and timers.text(seconds) or ""
end

local function leaderRow(event, i, leader, own)
  local name, score = state.capital(leader.name), scoreOf(leader)
  local words = { text(leader.ship) }
  words[#words + 1] = text(leader.course)
  local shown = string.format("%d. %s", number(leader.rank) or i, own and "You" or name)
  local said = { shown, unpack(words) }
  said[#said + 1] = score ~= "" and score or nil
  return {
    key = event.id .. " leader " .. i, text = shown, note = words[1] and table.concat(words, ", ") or nil,
    wraps = true, right = score, indent = 1, name = table.concat(said, ", "),
    onClick = StickMUD.card.takes(name) and function() StickMUD.card.open(name) end or nil,
  }
end

-- The game sends the best of the runs that are over. The first five, and the player's own place wherever it is.
local function addLeaders(all, event)
  local top, me = event.top or {}, state.lower(state.status.name or "")
  local titled = false
  for i, leader in ipairs(top.leaderboard or top.entries or {}) do
    local own = text(leader.name) ~= nil and state.lower(leader.name) == me
    if text(leader.name) and (i <= 5 or own) then
      if not titled then
        titled = true
        all[#all + 1] = { key = event.id .. " leaders", text = "Best of earlier runs", dim = true, indent = 1 }
      end
      all[#all + 1] = leaderRow(event, i, leader, own)
    end
  end
end

local function targetRow(event, target)
  local area = target.area
  local goes = area and isPlainArea(area) and mapGoes()
  return {
    key = event.id .. " target", icon = goes and "map" or "room", text = target.name,
    note = area and "Target in " .. area or "Target", wraps = true, right = targetTime(target),
    tip = goes and target.name .. ". Go to " .. area or nil,
    onClick = goes and function()
      if mapGoes() then
        expandAlias("goto " .. area)
      end
    end or nil,
  }
end

local function byEnd(a, b)
  if a.ends ~= b.ends then
    return (a.ends or math.huge) < (b.ends or math.huge)
  end
  return a.name < b.name
end

local function byStart(a, b)
  if a.starts ~= b.starts then
    return (a.starts or math.huge) < (b.starts or math.huge)
  end
  return a.name < b.name
end

local function comingKey(event)
  return string.format("coming %s %s", event.id, tostring(event.starts))
end

-- The game does not say so when an event that was to come does not start.
local function coming()
  local made = {}
  for _, event in ipairs(state.events.upcoming) do
    if not event.starts or state.events.unsure or startOf(event) ~= "" then
      made[#made + 1] = event
    end
  end
  table.sort(made, byStart)
  return made
end

local function rows()
  local events, all, upcoming = state.events, {}, coming()
  local clocked = false
  for _, event in ipairs(events.active) do
    clocked = clocked or event.ends ~= nil
  end
  if events.unsure and (clocked or upcoming[1]) then
    all[1] = { key = "clock", icon = "soon", text = "This computer's clock", wraps = true,
      note = "It does not agree with the game's, so there are no countdowns." }
  end
  if events.active[1] then
    all[#all + 1] = heading("Running now")
  elseif upcoming[1] and state.told.events then
    all[#all + 1] = { key = "none", text = "No events right now.", dim = true }
  end
  local running = { unpack(events.active) }
  table.sort(running, byEnd)
  for _, event in ipairs(running) do
    local notes = { progressOf(event) }
    notes[#notes + 1] = endOf(event)
    all[#all + 1] = { key = event.id, icon = "events", iconToken = "or_tint", text = event.name,
      note = notes[1] and table.concat(notes, ". ") or nil, wraps = true, right = timeOf(event) }
    if events.targets[event.id] then
      all[#all + 1] = targetRow(event, events.targets[event.id])
    end
    addLeaders(all, event)
  end
  if upcoming[1] then
    all[#all + 1] = heading("Coming up")
  end
  for _, event in ipairs(upcoming) do
    all[#all + 1] = { key = comingKey(event), icon = "soon", text = event.name,
      note = event.starts and dayAndTime(event.starts) or nil, wraps = true, right = startOf(event) }
  end
  return all
end

-- ---- The panel --------------------------------------------------------------------------------------------------

-- The notes and the rows go by these, and a passing second may change them.
local function mark()
  local words = { dayOf(state.gameTime()), tostring(#coming()) }
  for _, event in ipairs(state.events.active) do
    words[#words + 1] = tostring(timeOf(event) == "")
  end
  return table.concat(words, " ")
end

local function tick(self)
  if mark() ~= self.mark then
    self:draw()
    return
  end
  local values = {}
  for _, event in ipairs(state.events.active) do
    values[event.id] = timeOf(event)
    local target = state.events.targets[event.id]
    if target then
      values[event.id .. " target"] = targetTime(target)
    end
  end
  for _, event in ipairs(coming()) do
    values[comingKey(event)] = startOf(event)
  end
  self.list.values(values)
end

-- By id, or nil before the game has told what is running.
local function running()
  if not state.told.events then
    return
  end
  local ids = {}
  for _, event in ipairs(state.events.active) do
    ids[event.id] = true
  end
  return ids
end

function panel:build(box)
  self.list = parts.list(box, { rowHeight = 34 })
end

function panel:draw()
  local events, counts = state.events, false
  self.list.size, self.mark = self.textSize, mark()
  self.list.empty = state.told.events and "No events right now." or "What is going on shows here."
  self.list.set(rows())
  panels.tabs("events")
  self.seen = running()
  for _, event in ipairs(events.active) do
    counts = counts or event.ends ~= nil or (events.targets[event.id] or {}).ends ~= nil
  end
  for _, event in ipairs(coming()) do
    counts = counts or event.starts ~= nil
  end
  if counts then
    timers.every("panel.events", function() tick(self) end)
  else
    timers.stop("panel.events")
  end
end

function panel:note()
  local running = #state.events.active
  return running > 0 and running .. " now" or nil
end

-- An event that began while the panel was away. What was running at the sign-in is no news.
function panel:news()
  local now, new = running(), false
  for id in pairs(self.seen and now or {}) do
    new = new or not self.seen[id]
  end
  self.seen = now
  panels.tabs("events")
  return new
end

-- After an update the state is still there, and the game's next list may bring no change that would call news().
panel.seen = running()
panels.register(panel)
