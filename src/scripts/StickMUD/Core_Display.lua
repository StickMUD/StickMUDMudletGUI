-- What the colors and gags mean, and the commands that change them. The GUI for MudForge has this file too, so nothing
-- of Mudlet's own is in it. A subject is what an editor is about: one setting, or all of a group.
StickMUD.display = StickMUD.display or {}

local display, state = StickMUD.display, StickMUD.state

local function press(command)
  StickMUD.typing.press(command, true)
end

function display.hex(color)
  return color and (state.displayCatalog.hex[color] or color:match("^#%x%x%x%x%x%x$"))
end

-- A setting comes in the words that the player could type, a link's in fields: { effects by name, color, back, line }.
function display.read(tab, value)
  local look = { effects = {} }
  if tab == "links" then
    for name, how in pairs(type(value) == "table" and value or {}) do
      if name == "color" or name == "line" then
        look[name] = how ~= "" and how or nil
      elseif name == "bg" then
        look.back = how ~= "" and how or nil
      elseif how ~= "off" then
        look.effects[name] = how
      end
    end
    return look
  end
  for word in tostring(value or ""):gmatch("[^ ]+") do
    local back = word:match("^b_(.+)$")
    if back then
      look.back = back
    elseif word == "normal" or word == "default" then
      look = { effects = {} }
    elseif display.hex(word) then
      look.color = word
    else
      look.effects[word] = "on"
    end
  end
  return look
end

function display.effects(tab)
  return tab == "links" and state.displayCatalog.linkEffects or state.displayCatalog.effects
end

function display.words(tab, value)
  if tab ~= "links" then
    return tostring(value or "normal")
  end
  local look, words = display.read(tab, value), {}
  for _, effect in ipairs(display.effects(tab)) do
    local how = look.effects[effect.name]
    if how then
      words[#words + 1] = how == "on" and effect.name or how .. " " .. effect.name
    end
  end
  for _, one in ipairs({ { "color", look.color }, { "background", look.back }, { "line color", look.line } }) do
    if one[2] then
      words[#words + 1] = one[1] .. " " .. one[2]
    end
  end
  return words[1] and table.concat(words, ", ") or "normal"
end

-- The gag of a message, which has the same id.
function display.gagOf(id)
  for _, group in ipairs(state.displayCatalog.groups) do
    if group.tab == "gags" then
      for _, item in ipairs(group.items) do
        if item.id == id then
          return item
        end
      end
    end
  end
end

function display.hidden(item)
  return state.display.gags[item.id] == 1
end

-- What an editor is about, by { tab, group, item }, or nil when the game has it no more. Without an item it is all of the
-- group.
function display.subject(at)
  for _, group in ipairs(at and state.displayCatalog.groups or {}) do
    if group.tab == at.tab and group.id == at.group then
      if not at.item then
        return { tab = at.tab, name = "All of " .. group.name, desc = group.desc, command = group.command,
          items = group.items }
      end
      for _, item in ipairs(group.items) do
        if item.id == at.item then
          return { tab = at.tab, name = item.name, desc = item.desc, command = item.command, items = { item },
            one = item }
        end
      end
    end
  end
end

-- What get(look) gives for all of a subject, "none", or "mixed" when they differ.
local function common(about, get)
  local first
  for i, item in ipairs(about.items) do
    local value = get(display.read(about.tab, state.display[about.tab][item.id])) or "none"
    if i > 1 and value ~= first then
      return "mixed"
    end
    first = value
  end
  return first
end

-- "on", "off", "mixed", or a kind of line such as "wavy".
function display.effectNow(about, name)
  return common(about, function(look) return look.effects[name] or "off" end)
end

-- what is "color", "back" or "line".
function display.colorNow(about, what)
  return common(about, function(look) return look[what] end)
end

-- How a subject looks, as far as all of it looks the same.
function display.lookOf(about)
  local look = { effects = {} }
  for _, effect in ipairs(display.effects(about.tab)) do
    local how = display.effectNow(about, effect.name)
    look.effects[effect.name] = how ~= "off" and how ~= "mixed" and how or nil
  end
  for _, what in ipairs({ "color", "back", "line" }) do
    local color = display.colorNow(about, what)
    look[what] = color ~= "mixed" and color ~= "none" and color or nil
  end
  return look
end

-- ---- Changes ----------------------------------------------------------------------------------------------------

-- A heading takes only a whole setting, so what it has now goes along.
local function setStyle(about, what, value)
  local look, words = display.lookOf(about), {}
  if what == "color" or what == "back" then
    look[what] = value
  else
    look.effects[what] = value
  end
  for _, effect in ipairs(display.effects(about.tab)) do
    if look.effects[effect.name] then
      words[#words + 1] = effect.name
    end
  end
  words[#words + 1] = look.color
  words[#words + 1] = look.back and "b_" .. look.back
  press(about.command .. " to " .. (words[1] and table.concat(words, " ") or "normal"))
end

function display.setEffect(about, effect, value)
  if about.tab == "styles" then
    setStyle(about, effect.name, value ~= "off" and value or nil)
  else
    press(string.format("%s to %s %s", about.command, effect.flag, value))
  end
end

local flags = { color = "-c", back = "-bg", line = "-d" }

-- No name takes the color off.
function display.setColor(about, what, name)
  if about.tab == "styles" then
    setStyle(about, what, name)
  else
    press(string.format("%s to %s %s", about.command, flags[what], name or "delete"))
  end
end

function display.setPlain(about)
  press(about.command .. " to " .. (about.tab == "styles" and "default" or "normal"))
end

-- An item or a group of the gags. way is "hide" or "show".
function display.gag(what, way)
  press(what.command .. " " .. way)
end

-- The game has an undo for its colors and one for its gags. tab decides when nothing was changed yet.
function display.undo(tab)
  local last = state.displayLast or tab == "gags" and "gag" or "colors"
  press(last .. " undo")
end
