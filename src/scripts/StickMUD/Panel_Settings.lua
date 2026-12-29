local layout, match, panels, parts = StickMUD.layout, StickMUD.match, StickMUD.panels, StickMUD.parts
local settings, sound, state, typing = StickMUD.settings, StickMUD.sound, StickMUD.state, StickMUD.typing

local discord = "https://discord.gg/BduazjAKxR"

local old = panels.defs.settings

local panel = { id = "settings", title = "Settings", icon = "gear", page = old and old.page or "layout",
  topics = { "settings", "layout", "match", "channels", "sound", "chosen", "display" } }

local onOff = { { id = "on", text = "On" }, { id = "off", text = "Off" } }
local showHide = { { id = "show", text = "Show" }, { id = "hide", text = "Hide" } }

-- ---- Layout -----------------------------------------------------------------------------------------------------

local modes = {
  { id = "quiet", text = "Quiet", says = "Panels stay out of sight. An icon on the right opens one over the game." },
  { id = "balanced", text = "Balanced", says = "One column of panels stands beside the game." },
  { id = "full", text = "Full", says = "Two columns of panels stand beside the game." },
}
local widths = {
  { id = "narrow", text = "Narrow" }, { id = "normal", text = "Normal" }, { id = "wide", text = "Wide" },
}
local themes = { { id = "auto", text = "Auto" }, { id = "day", text = "Day" }, { id = "night", text = "Night" } }
local accents = {
  { id = "auto", text = "Auto" }, { id = "or", text = "Gold" }, { id = "fire", text = "Fire" },
  { id = "water", text = "Water" }, { id = "earth", text = "Earth" }, { id = "wind", text = "Wind" },
  { id = "spirit", text = "Spirit" },
}
local canHide = { "map", "room", "chat", "character", "effects", "bag", "players", "party", "skills", "events", "help" }

local matchWords = {
  usual = "Gives the game window the background of the panels. Your own comes back when you turn this off.",
  faint = "Your background stays for now: the game's text would be too faint on this one. Mudlet's settings can change "
    .. "the text color.",
  locked = "Your background stays as it is, because the GUI could not read your saved choices. Restart Mudlet to try "
    .. "again.",
  unsaved = "Your background stays as it is for now, because the GUI could not save your choices. It will try again.",
  waiting = "This waits for more text from the game, to see whether it can be read on the new background.",
}

local function setter(key)
  return function(value) settings.set(key, value) end
end

local function show(id)
  return function(choice)
    local hidden = settings.get("hidden")
    hidden[id] = choice == "hide" or nil
    settings.set("hidden", hidden)
  end
end

local function reset()
  parts.confirm("Put the layout, panels, colors, movement, text sizes and chat choices back to how they came, and leave "
    .. "your channels and sounds as they are?", "Reset", settings.reset)
end

local pages = {}

function pages.layout(form)
  if state.display then
    form.buttons({ { id = "display", text = "Colors and gags",
      tip = "The color of each kind of message, and which are hidden", onClick = function() panels.open("display") end } })
    form.gap(8)
  end
  local mode = settings.get("mode")
  form.choice("mode", "Layout", modes, mode, layout.setMode)
  for _, one in ipairs(modes) do
    if one.id == mode then
      form.words("mode_says", StickMUD.rail.tooSmall() or one.says, "dim")
    end
  end
  form.gap(8)
  form.choice("width", "Column width", widths, settings.get("width"), setter("width"))
  if mode == "full" then
    form.words("width_says", "Full has widths of its own.", "dim")
  end
  form.gap(8)
  form.switch("effects_row", "Effects on their own row", onOff, settings.get("effectsRow") and "on" or "off",
    function(value)
      settings.set("effectsRow", value == "on")
    end)
  form.words("effects_row_says", "With On, the strip at the bottom is taller. Your effects and cooldowns are under the "
    .. "gauges there, as many as fit.", "dim")
  form.gap(8)
  form.choice("theme", "Day or night", themes, settings.get("theme"), setter("theme"))
  form.words("theme_says", "Auto is Day when the game window's background is light, and Night when it is dark.", "dim")
  form.gap(8)
  form.choice("accent", "Accent color", accents, settings.get("accent"), setter("accent"))
  form.words("accent_says", "Auto takes the color of the realm you are in, and gold everywhere else.", "dim")
  form.gap(8)
  form.switch("movement", "Movement", onOff, settings.get("movement") and "on" or "off", function(value)
    settings.set("movement", value == "on")
  end)
  form.words("movement_says", "Some players' cards have pictures and edges that move, a light that goes over the name, "
    .. "and a sweep when they open. With Off, none of it moves. This is only about what you see.", "dim")
  form.gap(8)
  form.switch("match", "Make the game window match", onOff, settings.get("matchGame") and "on" or "off", function(value)
    settings.set("matchGame", value == "on")
  end)
  form.words("match_says", matchWords[match.state or "usual"], "dim")
  form.gap(8)
  form.heading("panels", "Panels")
  form.words("panels_says", "A hidden panel is gone from the columns and from the icons, in Quiet, Balanced and Full.",
    "dim")
  local hidden = settings.get("hidden")
  for _, id in ipairs(canHide) do
    form.switch("panel_" .. id, panels.defs[id].title, showHide, hidden[id] and "hide" or "show", show(id))
  end
  form.gap(8)
  form.buttons({ { id = "reset", text = "Reset the layout", onClick = reset } })
end

-- ---- Channels ---------------------------------------------------------------------------------------------------

function pages.channels(form)
  local any = false
  for _, channel in ipairs(state.channels) do
    local name = channel.name
    -- Only a name of the form that the game gives its channels goes into a command.
    if name:find("^[A-Za-z0-9_-]+$") then
      any = true
      local about = "channel " .. name
      local said = typing.said(about)
      local note = channel.caption ~= name and channel.caption or nil
      note = said and (note and note .. ". " or "") .. said or note
      local function turn(way)
        return { id = name .. "_" .. way, text = state.capital(way),
          tip = string.format("Turn the %s channel %s", name, way),
          onClick = function() typing.choose(string.format("channel %s %s", name, way), about, "Turned " .. way) end }
      end
      -- The game says so of a channel that it does not let a player turn off.
      local fixed = channel.caption:find("always on", 1, true)
      form.row(name, state.capital(name), note, fixed and {} or { turn("on"), turn("off") })
    end
  end
  if not any then
    form.words("none", "Your channels arrive when you sign in.", "dim")
  end
end

-- ---- Sound and About --------------------------------------------------------------------------------------------

pages.sound = sound.fill

function pages.about(form)
  form.heading("name", "StickMUD GUI")
  form.words("version", "Version " .. StickMUD.app.version)
  form.words("makers", "Maintained by the StickMUD community.")
  form.gap(6)
  form.buttons({
    { id = "help", text = "Help", tip = "Open the Help panel", onClick = function() panels.open("help") end },
    { id = "support", text = "Support StickMUD", onClick = function() panels.open("support") end },
    { id = "discord", text = "Discord", tip = "Opens " .. discord, onClick = function() openWebPage(discord) end },
  })
  form.words("discord_address", discord, "dim")
  form.gap(6)
  form.heading("licenses", "Credits and licenses")
  form.words("code", "The code: MIT License, Copyright (c) 2020-2026 StickMUD.")
  form.gap(6)
  form.words("icons", "The icons, with the mark and the signs of the five realms, are under the same license.")
  form.gap(6)
  form.words("art", "The race portraits, the realm scenes, the frames, the banners, the moving pictures and the "
    .. "themes belong to StickMUD Entertainment, LLC. They are not under the MIT License. You may use them only as "
    .. "part of this package. For any other use, ask StickMUD Entertainment, LLC first.")
  form.gap(6)
  form.words("fonts", "The fonts are under the SIL Open Font License 1.1, and their licenses are in the package's "
    .. "folder “fonts”:")
  form.words("vollkorn", "Vollkorn, by The Vollkorn Project Authors. Changed here, and so named StickMUD.")
  form.words("grenze", "Grenze Gotisch, by The Grenze Gotisch Project Authors.")
  form.words("commit", "Commit Mono, by Eigil Nikolajsen.")
end

-- ---- The panel --------------------------------------------------------------------------------------------------

function panel:tabs()
  return {
    { id = "layout", title = "Layout" }, { id = "channels", title = "Channels" }, { id = "sound", title = "Sound" },
    { id = "about", title = "About" },
  }, self.page
end

function panel:pickTab(id)
  self.page = id
end

-- The command that the last click sent, in what room the tab row has beside this panel's tab and its two buttons.
function panel:note()
  return typing.last and parts.shorten(typing.last, (self.w or 0) - 170, 13)
end

function panel:build()
  self.forms = {}
end

function panel:draw()
  for id, form in pairs(self.forms) do
    parts.shown(form, id == self.page)
  end
  self.forms[self.page] = self.forms[self.page] or parts.form(self.box, self.page, { 0, 0, "100%", "100%" })
  self.forms[self.page].draw(self.textSize, pages[self.page])
  panels.tabs("settings")
  if next(typing.chosen) then
    panels.refreshIn("settings", 30)
  end
end

panels.register(panel)
