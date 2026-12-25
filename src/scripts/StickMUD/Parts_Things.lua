local parts = StickMUD.parts

-- An action's word, its command, and what its tooltip begins with.
local actions = {
  look = { "Look", "look at", "Look at" },
  get = { "Get", "get", "Get" },
  wear = { "Wear", "wear", "Wear" },
  remove = { "Remove", "remove", "Remove" },
  -- The game's own "unwield" finds nothing by an id. "remove" does, and puts a weapon away too.
  unwield = { "Unwield", "remove", "Unwield" },
  drop = { "Drop", "drop", "Drop" },
}

local articles = { A = "a", An = "an", The = "the", Some = "some" }

-- "A torch" as it is written within a sentence.
function parts.within(name)
  return (name:gsub("^(%a+) ", function(word) return articles[word] and articles[word] .. " " end))
end

-- The game's ids are forty hex digits. Nothing else gets into a command, where it could begin a second one.
function parts.isThingId(id)
  return #id == 40 and not id:find("[^0-9a-f]")
end

-- The things of a list of the state as groups { key, name, kind, count, ids }. The same thing several times is one
-- group. Containers stay apart, as each holds its own. The game puts the newest first; here it comes last, so that
-- it moves no other row of its section. The places are a table of the caller's that remembers this.
function parts.things(items, places)
  local groups, byKey, last = {}, {}, 0
  for _, item in ipairs(items) do
    local key = item.kind == "container" and item.id or item.kind .. " " .. item.name
    local group = byKey[key]
    if not group then
      group = { key = key, name = item.name, kind = item.kind, count = 0, ids = {} }
      byKey[key] = group
      groups[#groups + 1] = group
    end
    group.count = group.count + 1
    if parts.isThingId(item.id) then
      group.ids[#group.ids + 1] = item.id
    end
  end
  for key, place in pairs(places) do
    if byKey[key] then
      last = math.max(last, place)
    else
      places[key] = nil
    end
  end
  for _, group in ipairs(groups) do
    if not places[group.key] then
      last = last + 1
      places[group.key] = last
    end
  end
  table.sort(groups, function(a, b) return places[a.key] < places[b.key] end)
  return groups
end

-- A row for a group, with the named actions. now() gives the list as it is at a click: what has gone or changed since
-- the last drawing is left alone. from is the id of the container that the things are in, if they are in one.
function parts.thingRow(group, names, now, from)
  local row = { key = group.key, text = group.name, actions = {} }
  if group.count > 1 then
    row.right = "×" .. group.count
    row.name = string.format("%s, %d of them", group.name, group.count)
  end
  for _, name in ipairs(group.ids[1] and names or {}) do
    local word, command, tip = unpack(actions[name])
    local function act()
      for _, item in ipairs(now()) do
        if table.contains(group.ids, item.id) and item.kind == group.kind and item.name == group.name then
          StickMUD.typing.press(command .. " " .. item.id .. (from and " from " .. from or ""))
          return
        end
      end
    end
    local function ask()
      local question = "Drop " .. parts.within(group.name) .. "?"
      if group.count > 1 then
        question = string.format("%s You have %d, and one of them is dropped.", question, group.count)
      end
      parts.confirm(question, "Drop it", act)
    end
    row.actions[#row.actions + 1] = { text = word, tip = tip .. " " .. parts.within(group.name),
      onClick = name == "drop" and ask or act }
  end
  return row
end
