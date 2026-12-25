-- The part of Perl's regular expressions that the aliases use: groups, | ? * + . ^ $, classes and \d \s \w.
-- regex.match(pattern, text) gives Mudlet's `matches`: the whole match first, then each group, "" when unused.
local regex = {}

local shorthand = { d = "%d", s = "%s", w = "[%w_]", D = "%D", S = "%S", W = "[^%w_]" }

local function parse(pattern)
  local at, groups = 1, 0
  local alternatives

  local function atom()
    local char = pattern:sub(at, at)
    if char == "(" then
      local plain = pattern:sub(at, at + 2) == "(?:"
      if not plain and pattern:sub(at + 1, at + 1) == "?" then
        error("regex: '" .. pattern .. "' has a group the stand-in does not know", 0)
      end
      at = at + (plain and 3 or 1)
      local group = nil
      if not plain then
        groups = groups + 1
        group = groups
      end
      local inside = alternatives()
      if pattern:sub(at, at) ~= ")" then
        error("regex: '" .. pattern .. "' lacks a )", 0)
      end
      at = at + 1
      return { any = inside, group = group }
    elseif char == "[" then
      local stop = pattern:find("]", at + 2, true) or error("regex: '" .. pattern .. "' lacks a ]", 0)
      local set = pattern:sub(at, stop):gsub("%%", "%%%%"):gsub("\\", "%%")
      at = stop + 1
      return { set = set }
    elseif char == "\\" then
      local letter = pattern:sub(at + 1, at + 1)
      at = at + 2
      return { set = shorthand[letter] or letter:gsub("%p", "%%%0") }
    elseif char == "{" then
      error("regex: '" .. pattern .. "' has a {, which the stand-in does not know", 0)
    end
    at = at + 1
    return char == "^" and { first = true } or char == "$" and { last = true } or char == "." and { set = "." }
      or { set = char:gsub("%p", "%%%0") }
  end

  function alternatives()
    local all, one = {}, {}
    while at <= #pattern and pattern:sub(at, at) ~= ")" do
      if pattern:sub(at, at) == "|" then
        all[#all + 1], one = one, {}
        at = at + 1
      else
        local item = atom()
        local times = pattern:sub(at, at)
        if times == "?" or times == "*" or times == "+" then
          item.least, item.most = times == "+" and 1 or 0, times == "?" and 1 or math.huge
          at = at + 1
        else
          item.least, item.most = 1, 1
        end
        one[#one + 1] = item
      end
    end
    all[#all + 1] = one
    return all
  end

  return alternatives(), groups
end

function regex.match(pattern, text)
  local tree, groups = parse(pattern)
  local found = {}
  local sequence

  -- Tries an item once more, then what follows it. Each step returns where the match ends, or nil.
  local function item(one, index, times, from, done)
    local it = one[index]
    if times < it.most then
      local function again(to)
        return (to > from or times < it.least) and item(one, index, times + 1, to, done) or nil
      end
      local stop
      if it.first then
        stop = from == 1 and again(from) or nil
      elseif it.last then
        stop = from == #text + 1 and again(from) or nil
      elseif it.any then
        for _, inside in ipairs(it.any) do
          local old = it.group and found[it.group]
          stop = sequence(inside, 1, from, function(to)
            local kept = it.group and found[it.group]
            if it.group then
              found[it.group] = text:sub(from, to - 1)
            end
            local ended = again(to)
            if not ended and it.group then
              found[it.group] = kept
            end
            return ended
          end)
          if stop then
            break
          elseif it.group then
            found[it.group] = old
          end
        end
      elseif from <= #text and text:sub(from, from):find("^" .. it.set) then
        stop = again(from + 1)
      end
      if stop then
        return stop
      end
    end
    return times >= it.least and sequence(one, index + 1, from, done) or nil
  end

  function sequence(one, index, from, done)
    if not one[index] then
      return done(from)
    end
    return item(one, index, 0, from, done)
  end

  for from = 1, #text + 1 do
    for _, one in ipairs(tree) do
      local stop = sequence(one, 1, from, function(to) return to end)
      if stop then
        local matches = { text:sub(from, stop - 1) }
        for i = 1, groups do
          matches[i + 1] = found[i] or ""
        end
        return matches
      end
    end
  end
end

return regex
