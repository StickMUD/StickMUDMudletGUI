StickMUD.app = StickMUD.app or { handlers = {}, commands = {} }

local app = StickMUD.app
local bus, chat, drawer, layout, looks, map = StickMUD.bus, StickMUD.chat, StickMUD.drawer, StickMUD.layout,
  StickMUD.looks, StickMUD.map
local match, moments, panels, phone = StickMUD.match, StickMUD.moments, StickMUD.panels, StickMUD.phone
local parts, rail, settings, sound, state, strip = StickMUD.parts, StickMUD.rail, StickMUD.settings, StickMUD.sound,
  StickMUD.state, StickMUD.strip
local theme, timers, typing, video, watch = StickMUD.theme, StickMUD.timers, StickMUD.typing, StickMUD.video,
  StickMUD.watch

app.version = "__VERSION__"

local modes = { { "quiet", "Quiet layout" }, { "balanced", "Balanced layout" }, { "full", "Full layout" } }

local function chooseTheme()
  local accent = settings.get("accent")
  theme.set{
    mode = theme.resolve(settings.get("theme"), match.own()),
    accent = accent == "auto" and (state.room.realm or "or") or accent,
  }
  match.apply()
end

-- With no mode it takes the next one. The mark, the alias and Mudlet's menu all end here.
function app.setMode(mode)
  if not app.running then
    echo("main", "\nThe StickMUD GUI shows no panels here, so there is no layout to change.\n")
    return
  end
  local before, wasSmall = layout.r and layout.r.mode, rail.tooSmall()
  if mode then
    layout.setMode(mode)
  else
    layout.nextMode()
  end
  local why = rail.tooSmall()
  if not why and not mode and wasSmall and layout.r.mode == before then
    why = string.format("The layout stays %s. %s", rail.modeWords[before], wasSmall)
  end
  if why then
    echo("main", "\n" .. why .. "\n")
  end
end

local function addCommands()
  if type(addCommand) ~= "function" then
    return
  end
  for _, mode in ipairs(modes) do
    local id = addCommand({ name = mode[2], menuPath = "StickMUD", surfaces = "menu" })
    if id then
      app.commands[id] = mode[1]
    end
  end
end

-- One step that fails must not keep the next ones from what they give back to the player.
local function attempt(step, ...)
  local done, problem = pcall(step, ...)
  if not done then
    debugc("StickMUD: " .. tostring(problem))
  end
  return done
end

local function deleteWidgets()
  local ours = {}
  for name, widget in pairs(Geyser.windowList) do
    if name:find("^sm_") then
      ours[#ours + 1] = widget
    end
  end
  for _, widget in ipairs(ours) do
    attempt(widget.delete, widget)
  end
end

-- 134's files are read once, for the chat's text size and for the borders it left. Only when what they told is on the
-- disk may they go. After a save that failed the file can be an older one, as can one that could not be read.
local function deleteOldFiles()
  if io.exists(settings.path()) and not (settings.reported or settings.locked) then
    local home = getMudletHomeDir()
    os.remove(home .. "/Layout_Settings.lua")
    if settings.read134 then
      os.remove(home .. "/Content_Preferences.lua")
    end
  end
end

local function start(afterReset)
  settings.load()
  StickMUD.cleanup134.run()
  -- Mudlet before 5.1 has none of the functions for screen readers. 134's files stay for the start in a newer one.
  if not Geyser.Label.setAccessibleRole then
    echo("main", "\nThis StickMUD GUI needs Mudlet 5.1 or newer, and this is Mudlet " .. getMudletVersion("string")
      .. ". You can get the newest one at https://www.mudlet.org/download\n")
    return
  end
  StickMUD.art.start()
  if phone.here() then
    phone.start()
    deleteOldFiles()
    return
  end
  app.running = true
  match.start()
  chooseTheme()
  looks.start()
  state.start()
  sound.start()
  typing.start()
  bus.on("theme", "app", function()
    parts.redress()
    parts.styleProfile()
  end)
  bus.on("pictures", "app", parts.redress)
  bus.on("room", "app", chooseTheme)
  bus.on("settings", "app", function(key)
    if key == "theme" or key == "accent" or key == "matchGame" then
      chooseTheme()
    end
  end)
  bus.on("layout", "app", parts.movePopup)
  bus.on("leaving", "app", match.leave)
  rail.start(app.setMode)
  strip.start()
  layout.start()
  deleteOldFiles()
  watch.start()
  video.start()
  map.start(afterReset)
  panels.start()
  moments.start()
  rail.draw()
  strip.draw()
  addCommands()

  for event, fn in pairs({
    sysWindowResizeEvent = chooseTheme,
    sysCommandClicked = function(_, id)
      if app.commands[id] then
        app.setMode(app.commands[id])
      end
    end,
  }) do
    app.handlers[#app.handlers + 1] = registerAnonymousEventHandler(event, fn)
  end
  -- Mudlet has no event for a new background color.
  local passed = 0
  timers.every("app", function()
    passed = passed + 1
    if passed % 30 == 0 then
      chooseTheme()
    end
  end)
end

function app.stop()
  if phone.running then
    attempt(phone.stop)
    attempt(state.stop)
    deleteWidgets()
  end
  if app.running then
    app.running = false
    for _, id in ipairs(app.handlers) do
      killAnonymousEventHandler(id)
    end
    for id in pairs(app.commands) do
      removeCommand(id)
    end
    app.handlers, app.commands = {}, {}
    bus.off("app")
    timers.stop("app")
    drawer.id = nil
    for _, step in ipairs({ moments.stop, parts.closePopup, chat.stop, typing.stop, video.stop, watch.stop, map.stop,
      panels.stop, rail.stop, strip.stop, sound.stop, state.stop, looks.stop, layout.stop, match.stop, deleteWidgets }) do
      attempt(step)
    end
    setProfileStyleSheet("")
  end
  attempt(StickMUD.art.stop)
  attempt(settings.stop)
end

function app.start(afterReset)
  app.stop()
  if not attempt(start, afterReset) then
    -- An early error comes before either is set, and the window can still have ours from the session before.
    phone.running = phone.here()
    app.running = not phone.running
    app.stop()
    echo("main", "\nThe StickMUD GUI could not start. The details are in the Errors view of Mudlet's script editor.\n")
  end
end

-- These stay for as long as the package is installed. Running this script again must not add them again, and after
-- the uninstall another package called StickMUD must not start this one. Mudlet runs the scripts of an update
-- before it raises sysInstallPackage, so an update has its own by then.
local function endLifecycle()
  for _, id in ipairs(app.lifecycle or {}) do
    killAnonymousEventHandler(id)
  end
  app.lifecycle = nil
end

endLifecycle()
app.lifecycle = {
  -- Mudlet says false after resetProfile(), and true when it has opened the profile.
  registerAnonymousEventHandler("sysLoadEvent", function(_, opened) app.start(opened == false) end),
  -- Mudlet's starter interface goes when it hears sysServerGuiInstalled, and has to go before we read the borders.
  -- Mudlet raises that before this event for a package that the game offers, and never for one the player installs.
  registerAnonymousEventHandler("sysInstallPackage", function(_, name)
    if name == "StickMUD" then
      raiseEvent("sysServerGuiInstalled", "StickMUD")
      app.start()
    end
  end),
  registerAnonymousEventHandler("sysUninstallPackage", function(_, name)
    if name == "StickMUD" then
      -- An update says it again. Without it the game would go on sending videos that nothing shows.
      if app.running and state.connected and video.can() then
        sendGMCP('Core.Supports.Remove ["Game.Video"]')
      end
      app.stop()
      endLifecycle()
      -- An update runs its own scripts next, and must not find what this version had.
      StickMUD = nil
    end
  end),
}
