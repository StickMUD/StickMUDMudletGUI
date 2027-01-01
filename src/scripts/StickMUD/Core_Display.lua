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
-- "plain" is only said of brackets that have nothing.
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
    elseif word == "normal" or word == "default" or word == "plain" then
      look = { effects = {} }
    elseif display.hex(word) then
      look.color = word
    else
      look.effects[word] = "on"
    end
  end
  return look
end

-- The channel of a setting that is for the brackets around a channel's name, or nil.
function display.channelOf(tab, id)
  return tab == "channels" and id:match("^(.+) brackets$") or nil
end

-- Whether this is a setting of brackets that have the look of their channel.
local function follows(tab, id, value)
  return display.channelOf(tab, id) ~= nil and (value or "normal") == "normal"
end

-- How one setting looks, with what the game says it is, or with another value.
function display.look(tab, id, value)
  value = value or state.display[tab][id]
  if follows(tab, id, value) then
    value = state.display[tab][display.channelOf(tab, id)]
  end
  return display.read(tab, value)
end

-- The colors of a line's tag by the setting it came with, for the words and for the brackets: false is none. nil until
-- the game has sent the settings with what its colors are.
function display.tagColors(setting)
  if state.displayCatalog and state.display and state.display.channels then
    return { words = display.hex(display.look("channels", setting).color) or false,
      signs = display.hex(display.look("channels", setting .. " brackets").color) or false }
  end
end

-- What the game takes for a bracket in a channel's tag: every ASCII sign but a letter, a digit or a space.
local signs = "[!-/:-@[-`{-~]+"

-- What the tag of a chat line is painted in, as the game has it: the color of its words and that of its signs, where
-- false is none, and the pattern of a sign. nil when the game gives the line no color.
function display.tagPaint(line)
  -- A line keeps its colors when the connection has ended.
  local colors = line.setting and display.tagColors(line.setting) or line.colors
  if colors then
    -- "Chat, " is a tag in plain words, and "Chat" that of a notice. It has no brackets, and its comma has no color.
    local before = line.tag.before
    local plainly = line.tag.after == "" and (before:find(", $") or before:find("^%a.*%w$"))
    return { words = colors.words, signs = not plainly and colors.signs, pattern = plainly and ",%s*$" or signs }
  end
end

-- A text of a tag in pieces, by the pattern of its paint. Those that are signs say so.
function display.pieces(text, pattern)
  local made, from = {}, 1
  while from <= #text do
    local first, last = text:find(pattern, from)
    first, last = first or #text + 1, last or #text
    if first > from then
      made[#made + 1] = { text = text:sub(from, first - 1) }
    end
    if first <= #text then
      made[#made + 1] = { text = text:sub(first, last), sign = true }
    end
    from = last + 1
  end
  return made
end

function display.effects(tab)
  return tab == "links" and state.displayCatalog.linkEffects or state.displayCatalog.effects
end

-- What one setting is, in words.
function display.words(tab, id)
  local value = state.display[tab][id]
  if follows(tab, id, value) then
    return "the channel's color"
  elseif value == "plain" then
    return "no color or effects"
  elseif tab ~= "links" then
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

-- A heading takes only a whole setting, so a change has to know of one that the game did not answer yet. By id: the
-- words that were sent, and until when they count. After that the game has answered, or did not take them.
local sent, answerTime = {}, 5

local function latest(tab, id)
  local last = tab == "styles" and sent[id]
  return last and StickMUD.timers.now() < last.till and last.words or state.display[tab][id]
end

-- What get(look) gives for all of a subject, "none", or "mixed" when they differ. With ahead it also counts what was
-- only sent.
local function common(about, get, ahead)
  local first
  for i, item in ipairs(about.items) do
    local value = get(display.look(about.tab, item.id, ahead and latest(about.tab, item.id) or nil)) or "none"
    if i > 1 and value ~= first then
      return "mixed"
    end
    first = value
  end
  return first
end

-- "on", "off", "mixed", or a kind of line such as "wavy".
function display.effectNow(about, name, ahead)
  return common(about, function(look) return look.effects[name] or "off" end, ahead)
end

-- what is "color", "back" or "line".
function display.colorNow(about, what, ahead)
  return common(about, function(look) return look[what] end, ahead)
end

-- How a subject looks, as far as all of it looks the same.
function display.lookOf(about, ahead)
  local look = { effects = {} }
  for _, effect in ipairs(display.effects(about.tab)) do
    local how = display.effectNow(about, effect.name, ahead)
    look.effects[effect.name] = how ~= "off" and how ~= "mixed" and how or nil
  end
  for _, what in ipairs({ "color", "back", "line" }) do
    local color = display.colorNow(about, what, ahead)
    look[what] = color ~= "mixed" and color ~= "none" and color or nil
  end
  return look
end

-- ---- Changes ----------------------------------------------------------------------------------------------------

local function sendStyle(about, words)
  for _, item in ipairs(about.items) do
    sent[item.id] = { words = words, till = StickMUD.timers.now() + answerTime }
  end
  press(about.command .. " to " .. words)
end

-- What the heading has now goes along.
local function setStyle(about, what, value)
  local look, words = display.lookOf(about, true), {}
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
  sendStyle(about, words[1] and table.concat(words, " ") or "normal")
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
  if about.tab == "styles" then
    sendStyle(about, "default")
  else
    press(about.command .. " to normal")
  end
end

-- An item or a group of the gags. way is "hide" or "show".
function display.gag(what, way)
  press(what.command .. " " .. way)
end

-- The game has an undo for its colors and one for its gags. tab decides when nothing was changed yet.
function display.undo(tab)
  sent = {}
  local last = state.displayLast or tab == "gags" and "gag" or "colors"
  press(last .. " undo")
end
