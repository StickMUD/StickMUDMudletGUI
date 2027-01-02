-- The logic tests' tools, and a pretend Mudlet to run the package in. Nothing here needs Mudlet.
-- mudlet.lua holds the Mudlet functions, geyser.lua the widgets, json.lua what yajl does, regex.lua what PCRE does.
-- As in Mudlet, yajl reads a null as yajl.null, which counts as true. In a message of the game it is left out.
local json = require("json")
local regex = require("regex")
local installMudlet = require("mudlet")
local installGeyser = require("geyser")

local t = { passed = 0, failed = 0, home = "/mudlet/profiles/Test" }

local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."
local scripts = "src/scripts/StickMUD/"
local xpcall, io_open, print = xpcall, io.open, print

-- ---- One clean set of globals to a test ---------------------------------------------------------------------

local clean = {}
for name, value in pairs(_G) do
  clean[name] = value
end
local cleanInside = {}
for _, library in ipairs({ "string", "table", "math", "io", "os", "coroutine", "debug" }) do
  cleanInside[library] = {}
  for name, value in pairs(_G[library]) do
    cleanInside[library][name] = value
  end
end

local function restore(where, what)
  for name in pairs(where) do
    if what[name] == nil then
      where[name] = nil
    end
  end
  for name, value in pairs(what) do
    where[name] = value
  end
end

local function resetGlobals()
  restore(_G, clean)
  for library, inside in pairs(cleanInside) do
    restore(clean[library], inside)
  end
end

-- The pretend Mudlets the running test has made so far.
local worlds = {}
-- Names the stand-ins add, so that newGlobals reports only what the scripts added.
local standIns = { matches = true, command = true }

function t.globals()
  local names = {}
  for name in pairs(_G) do
    names[name] = true
  end
  return names
end

function t.newGlobals(before)
  local names = {}
  for name in pairs(_G) do
    if not before[name] and not standIns[name] then
      names[#names + 1] = tostring(name)
    end
  end
  table.sort(names)
  return names
end

-- ---- Checks -------------------------------------------------------------------------------------------------

local function show(value)
  if type(value) == "string" then
    return string.format("%q", value)
  elseif type(value) ~= "table" then
    return tostring(value)
  end
  local parts, seen = {}, {}
  for i, item in ipairs(value) do
    parts[i], seen[i] = show(item), true
  end
  local named = {}
  for key, item in pairs(value) do
    if not seen[key] then
      named[#named + 1] = (type(key) == "string" and key or "[" .. show(key) .. "]") .. " = " .. show(item)
    end
  end
  table.sort(named)
  for _, part in ipairs(named) do
    parts[#parts + 1] = part
  end
  return "{" .. table.concat(parts, ", ") .. "}"
end

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end
  for key, value in pairs(a) do
    if not same(value, b[key]) then
      return false
    end
  end
  for key in pairs(b) do
    if a[key] == nil then
      return false
    end
  end
  return true
end

local function fail(message, note)
  error((note and note .. ": " or "") .. message, 3)
end

-- Tables are equal when all they hold is.
function t.eq(got, want, note)
  if not same(got, want) then
    fail("got " .. show(got) .. ", want " .. show(want), note)
  end
end

function t.ok(value, note)
  if not value then
    fail("got " .. show(value) .. ", want something true", note)
  end
end

-- Plain text, not a pattern.
function t.has(text, part)
  if type(text) ~= "string" or not text:find(part, 1, true) then
    fail(show(text) .. " does not hold " .. show(part))
  end
end

-- A copy of a table, with some fields changed: t.copy(fixtures["Char.Vitals"], { hp = 10 }).
function t.copy(what, changes)
  local made = {}
  for key, value in pairs(what) do
    made[key] = type(value) == "table" and t.copy(value) or value
  end
  for key, value in pairs(changes or {}) do
    made[key] = value
  end
  return made
end

-- ---- Running tests ------------------------------------------------------------------------------------------

local function report(name, problems)
  t.failed = t.failed + 1
  print("FAIL: " .. name)
  for _, problem in ipairs(problems) do
    print("  " .. problem:gsub("\n", "\n  "))
  end
end

local function trace(problem)
  problem = tostring(problem)
  local lines = {}
  for line in debug.traceback("", 2):gmatch("[^\n]+") do
    if line:find("src/scripts/", 1, true) or line:find("tests/test_", 1, true) then
      lines[#lines + 1] = "  from " .. line:match("^%s*(.*)$")
    end
  end
  return table.concat({ problem, unpack(lines) }, "\n")
end

-- Runs a function as a test and lists what is wrong. An error in an event handler, a timer or a callback does
-- not reach the test in Mudlet either. It counts all the same, unless the test took it with m.takeErrors().
function t.problems(fn)
  resetGlobals()
  local outer = worlds
  worlds = {}
  local done, problem = xpcall(fn, trace)
  local problems = { not done and problem or nil }
  for _, m in ipairs(worlds) do
    for _, hidden in ipairs(m.takeErrors()) do
      if done or not problem:find(hidden, 1, true) then
        problems[#problems + 1] = hidden
      end
    end
  end
  resetGlobals()
  worlds = outer
  return problems
end

function t.test(name, fn)
  t.running = name
  local problems = t.problems(fn)
  if #problems > 0 then
    report(name, problems)
  else
    t.passed = t.passed + 1
  end
end

-- Runs fn under a locale in which Lua takes single bytes of a UTF-8 letter for letters or spaces of their own, as
-- Mudlet does on macOS. Without that locale fn does not run, and a line says so.
function t.inUtf8Locale(fn)
  local before = os.setlocale()
  if not os.setlocale("en_US.UTF-8") or not ("\160"):find("%s") then
    os.setlocale(before)
    print("SKIPPED: " .. t.running .. " (no locale here that splits UTF-8)")
    return
  end
  local done, problem = xpcall(fn, trace)
  os.setlocale(before)
  if not done then
    error(problem, 0)
  end
end

function t.runFile(path)
  local before = t.passed + t.failed
  local chunk, problem = loadfile(root .. "/" .. path)
  if chunk then
    setfenv(chunk, _G)
    local done
    done, problem = xpcall(chunk, trace)
    problem = not done and problem or t.passed + t.failed == before and "it holds no tests" or nil
  end
  if problem then
    report(path, { problem })
  end
end

-- ---- The scripts --------------------------------------------------------------------------------------------

local function readFile(path)
  local file = io_open(root .. "/" .. path, "rb")
  if not file then
    return nil
  end
  local text = file:read("*a")
  file:close()
  return text
end

-- Loads the scripts the way the package does: each a chunk of its own, in the order of scripts.json.
local function loadScripts()
  local about = json.decode(readFile("mfile"))
  local list = json.decode(readFile(scripts .. "scripts.json") or error(scripts .. "scripts.json missing", 0))
  for _, script in ipairs(list) do
    for key in pairs(script) do
      if key ~= "name" and key ~= "isActive" and key ~= "isFolder" then
        error(scripts .. "scripts.json: the harness does not know '" .. key .. "' of " .. script.name, 0)
      end
    end
    if script.isFolder == "yes" then
      error(scripts .. "scripts.json: the list must be flat, but " .. script.name .. " is a folder", 0)
    end
    if script.isActive ~= "no" then
      local path = scripts .. script.name:gsub(" ", "_") .. ".lua"
      local text = readFile(path) or error(path .. " missing", 0)
      -- muddler fills these two in.
      text = text:gsub("__PKGNAME__", about.package):gsub("__VERSION__", about.version)
      assert(loadstring(text, "@" .. path))()
    end
  end
end

-- The package's aliases, in their order: { regex = , fn = }. A script gets the global table `matches`.
local function loadAliases()
  local aliases = {}
  for _, alias in ipairs(json.decode(readFile("src/aliases/aliases.json") or "[]")) do
    for key in pairs(alias) do
      if not ({ name = 1, isActive = 1, isFolder = 1, regex = 1, command = 1, script = 1 })[key] then
        error("aliases.json: the harness does not know '" .. key .. "' of " .. tostring(alias.name), 0)
      end
    end
    if alias.isFolder == "yes" or (alias.command or "") ~= "" then
      error("aliases.json: the harness knows neither folders nor commands, as in " .. alias.name, 0)
    end
    if alias.isActive ~= "no" then
      local path = "src/aliases/" .. alias.name:gsub(" ", "_") .. ".lua"
      local text = readFile(path) or alias.script or error(path .. " missing", 0)
      aliases[#aliases + 1] = { regex = alias.regex, fn = assert(loadstring(text, "@" .. path)) }
    end
  end
  return aliases
end

-- ---- The pretend Mudlet -------------------------------------------------------------------------------------

local function newWorld(options)
  local world = {
    width = options.width or 1440, height = options.height or 900, charWidth = options.charWidth or 8,
    dpi = options.dpi or 72,
    os = options.os or "mac", connected = options.connected ~= false, home = t.home, root = root,
    gmcpWanted = options.gmcp ~= false, gmcpAgreed = options.connected ~= false and options.gmcp ~= false,
    now = 1700000000, borders = { top = 0, right = 0, bottom = 0, left = 0 }, fonts = {}, files = {},
    unreadable = {},
    widgets = {}, handlers = {}, timers = {}, commands = {}, calls = {}, sent = {}, gmcpSent = {}, opened = {},
    http = {}, answered = {}, site = options.site, downloads = {}, loaded = {}, folders = {},
    web = options.web == true, videos = {}, films = {},
    announced = {}, debug = {}, complaints = {}, errors = {}, top = 0, bottom = 0, lastId = 0, denied = false,
    mapperButton = "default", toolbarMap = false, keyboard = "main", autoClear = options.autoClear == true,
    separator = options.separator or ";;", showSentText = options.showSentText or "script", printed = {},
    mapColors = { ground = { 0, 0, 0, 255 }, lines = { 192, 192, 192 } }, rooms = {},
    ink = options.ink or { 192, 192, 192 }, gameLines = options.gameLines or { true },
  }
  for _, font in ipairs(options.fonts or { "Bitstream Vera Sans Mono" }) do
    world.fonts[font] = true
  end
  local background = options.bg or { 0, 0, 0 }
  -- The web client's package: the pictures of art/ are on its site.
  if options.site then
    StickMUDSite = options.site
    world.files[t.home .. "/StickMUD/art/from.txt"] = "art/\n1a2b\n"
  end
  world.widgets.main = {
    name = "main", kind = "main", text = "", echoes = {}, callbacks = {}, shown = true, fontSize = 14, wrap = 100,
    scrollBar = true, font = "Bitstream Vera Sans Mono", background = { background[1], background[2], background[3], 255 },
  }
  return world
end

function t.mudlet(options)
  options = options or {}
  for name in pairs(options) do
    if not ({ width = 1, height = 1, bg = 1, charWidth = 1, dpi = 1, files = 1, os = 1, fonts = 1,
      connected = 1, gmcp = 1, autoClear = 1, separator = 1, showSentText = 1, mapper = 1,
      ink = 1, gameLines = 1, site = 1, web = 1 })[name] then
      error("t.mudlet: there is no option '" .. tostring(name) .. "'", 2)
    end
  end
  resetGlobals()
  -- What the mapper that Mudlet installs for this game leaves in the globals, as far as we look at it.
  mmp = options.mapper and { gotoArea = function() end } or nil
  local before = t.globals()
  local world = newWorld(options)
  local m = {
    sent = world.sent, gmcpSent = world.gmcpSent, opened = world.opened, files = world.files, debug = world.debug,
    calls = world.calls, commands = world.commands, home = world.home, printed = world.printed,
    -- The requests that went to the web, in order: { method, url, headers, body }.
    http = world.http,
    -- The files that were asked for with downloadFile, in order: { path, url }.
    downloads = world.downloads,
    -- What scripts asked of their videos, in order: { "play", key, name, start }, { "pause", key } or { "stop", key }.
    videos = world.videos,
    -- What a screen reader was told of labels that are live regions, in order.
    announced = world.announced, went = {},
    -- The paths of files that are there, but that the computer opens for nobody.
    unreadable = world.unreadable,
  }
  worlds[#worlds + 1] = m

  -- Runs a handler, a timer or a callback. As in Mudlet, an error in one stops only that one.
  local function guarded(fn, ...)
    local args, count = { ... }, select("#", ...)
    local done, problem = xpcall(function() return fn(unpack(args, 1, count)) end, trace)
    if not done then
      world.errors[#world.errors + 1] = problem
    end
  end

  -- What a line is split into at the player's separator, if they have one. An empty line stays one.
  function world.pieces(line)
    local separator, pieces, from = world.separator, {}, 1
    while separator ~= "" and line ~= "" do
      local first, last = line:find(separator, from, true)
      pieces[#pieces + 1] = (first or #line + 1) > from and line:sub(from, (first or 0) - 1) or nil
      if not first then
        return pieces
      end
      from = last + 1
    end
    return { line }
  end

  -- Handlers added by a handler wait for the next event.
  function world.raise(event, ...)
    if event == "sysConnectionEvent" or event == "sysDisconnectionEvent" then
      world.connected = event == "sysConnectionEvent"
      world.gmcpAgreed = world.connected and world.gmcpWanted
    elseif event == "sysWindowResizeEvent" then
      world.repositionAll()
    end
    local due = {}
    for _, handler in ipairs(world.handlers) do
      if handler.event == event or handler.event == "*" then
        due[#due + 1] = handler
      end
    end
    for _, handler in ipairs(due) do
      if not handler.killed then
        if handler.oneShot then
          killAnonymousEventHandler(handler.id)
        end
        guarded(handler.fn, event, ...)
      end
    end
  end

  function world.raiseResize()
    local borders = world.borders
    world.raise("sysWindowResizeEvent", world.width - borders.left - borders.right,
      world.height - borders.top - borders.bottom, "main")
  end

  installMudlet(world)
  installGeyser(world)
  for name in pairs(t.globals()) do
    if not before[name] then
      standIns[name] = true
    end
  end
  for path, content in pairs(options.files or {}) do
    if type(content) == "table" then
      table.save(path, content)
    else
      world.files[path] = content
    end
  end

  -- ---- What a test does with it ---------------------------------------------------------------------------

  m.loadScripts = loadScripts
  m.raise = world.raise
  m.changes = world.changes

  function m.start()
    StickMUD.app.start()
  end

  -- As Mudlet does: the message lands in the gmcp table, then an event is raised for each part of its name.
  -- Only Char.Status is merged with what was there; every other message replaces it.
  function m.receive(message, payload)
    if world.connected and not world.gmcpAgreed then
      error("m.receive: GMCP is off, so nothing comes", 2)
    end
    local parts = {}
    for part in message:gmatch("[^%.]+") do
      parts[#parts + 1] = part
    end
    local at = gmcp
    for i = 1, #parts - 1 do
      at[parts[i]] = type(at[parts[i]]) == "table" and at[parts[i]] or {}
      at = at[parts[i]]
    end
    local last = parts[#parts]
    local value = type(payload) == "table" and t.copy(payload) or payload
    if message == "Char.Status" and type(at[last]) == "table" and type(value) == "table" then
      for key, item in pairs(value) do
        at[last][key] = item
      end
    else
      at[last] = value
    end
    local event = "gmcp"
    for _, part in ipairs(parts) do
      event = event .. "." .. part
      world.raise(event, "gmcp." .. message)
    end
  end

  -- The box for GMCP in Mudlet's settings. Mudlet and the game agree on GMCP when they connect, so it counts from then.
  function m.setGmcp(on)
    world.gmcpWanted = on
  end

  -- Puts the computer's clock right, or wrong. No time passes, and Mudlet's timers do not go by that clock.
  function m.setClock(by)
    world.now = world.now + by
    for _, timer in pairs(world.timers) do
      timer.due = timer.due + by
    end
  end

  -- Moves the clock, and fires what falls due on the way, in order, with timers made meanwhile.
  function m.advance(seconds)
    local stop, fired = world.now + seconds, 0
    while true do
      local next
      for _, timer in pairs(world.timers) do
        if timer.due <= stop and (not next or timer.due < next.due or timer.due == next.due and timer.id < next.id) then
          next = timer
        end
      end
      if not next then
        break
      end
      fired = fired + 1
      if fired > 100000 then
        error("m.advance: a timer keeps starting itself again without a delay", 2)
      end
      world.now = math.max(world.now, next.due)
      if next.every then
        next.due = next.due + math.max(next.every, 0.001)
      else
        world.timers[next.id] = nil
      end
      guarded(next.fn)
    end
    world.now = stop
  end

  function m.resize(width, height)
    world.width, world.height = width, height
    world.raiseResize()
  end

  function m.connect()
    world.raise("sysConnectionEvent")
  end

  function m.disconnect()
    world.raise("sysDisconnectionEvent")
  end

  -- Ends a request of m.http, by its number there. They may end in any order, each once. With both events comes a table
  -- with the headers and cookies of the answer.
  local function finish(caller, n, done, words, headers)
    local one = world.http[n]
    if not one or world.answered[n] then
      error("m." .. caller .. ": request " .. tostring(n) .. (one and " is over" or " was never sent"), 3)
    end
    world.answered[n] = true
    local event = (one.method == "PUT" and "sysPutHttp" or "sysGetHttp") .. (done and "Done" or "Error")
    if done then
      world.raise(event, one.url, words, { headers = {}, cookies = {} })
    else
      world.raise(event, words, one.url, { headers = headers or {}, cookies = {} })
    end
  end

  function m.answer(n, body)
    finish("answer", n, true, body)
  end

  -- With Mudlet's own words, as "Connection refused". An error that a server answered has its headers too.
  function m.fail(n, message, headers)
    finish("fail", n, false, message, headers)
  end

  -- Ends a download of m.downloads, by its number there: with the package's own picture, or with a problem.
  function m.download(n, problem)
    local one = world.downloads[n]
    if not one or world.loaded[n] then
      error("m.download: download " .. tostring(n) .. (one and " is over" or " was never asked for"), 2)
    end
    world.loaded[n] = true
    if problem then
      world.raise("sysDownloadError", problem, one.path, one.url)
      return
    end
    local bytes = readFile("src/resources/art/" .. one.path:match("/StickMUD/art/(.*)$"))
    world.files[one.path] = bytes
    world.raise("sysDownloadDone", one.path, #bytes)
  end

  -- Opens the map in a window of its own, which keeps createMapper, and so Geyser.Mapper, from working.
  function m.useMapWindow(open)
    world.mapWindow = open ~= false
  end

  -- The Map button on Mudlet's toolbar, and "Show map" in its menu. Mudlet's own answer shows or hides the map in the
  -- main window, of whatever size it is. Without one it is a window that no script can see or close.
  function m.pressMapButton()
    if world.mapperButton == "scripted" then
      world.raise("sysMapperButtonAction")
    elseif world.mapperButton == "default" and world.widgets.mapper then
      world.widgets.mapper.shown = not world.widgets.mapper.shown
    elseif world.mapperButton == "default" then
      world.toolbarMap = true
    end
  end

  function m.toolbarMap()
    return world.toolbarMap
  end

  -- The room that the map shows the player in.
  function m.centered()
    return world.centered
  end

  -- The rooms on the player's own map, which come and go with a map that is loaded.
  function m.mapRooms(...)
    world.rooms = {}
    for _, id in ipairs({ ... }) do
      world.rooms[id] = true
    end
  end

  function m.mapColors()
    return t.copy(world.mapColors)
  end

  -- What Client.Media.Play does in 5.1.2 (TMedia::play, TMainConsole::setupVideoOutput). A video plays only in a
  -- label or console that has its key for a name; Mudlet shows that one, wherever it is, before the first event.
  -- True when it plays. The event names the file, its path, its type, its key and its tag.
  function m.play(media)
    if media.type == "video" then
      local target = world.widgets[media.key or ""]
      if not target or target.kind ~= "label" and target.kind ~= "miniconsole" then
        return false
      end
      target.shown = true
    end
    world.raise("sysMediaStarted", media.name, "/media/" .. media.name, media.type, media.key or "", media.tag or "")
    return true
  end

  -- The end, a stop and a file that cannot be played all raise the same event. The label stays as it is.
  function m.finish(media)
    world.raise("sysMediaFinished", media.name, "/media/" .. media.name, media.type, media.key or "", media.tag or "")
  end

  local function film(caller, key)
    return world.films[key] or error("m." .. caller .. ": no script's video is there for '" .. tostring(key) .. "'", 3)
  end

  -- The video that a script asked for plays now.
  function m.begin(key)
    local one = film("begin", key)
    if one.state ~= "loading" then
      error("m.begin: it is " .. one.state .. " already", 2)
    end
    one.state = "playing"
    world.raise("sysMediaStarted", one.name, "/media/" .. one.name, "video", key, "")
    -- Mudlet goes to the start after that event, and not in a video that is paused by then.
    if one.state == "playing" then
      one.at = one.start
    end
  end

  -- The computer sleeps: the clock goes on, and no timer fires.
  function m.sleep(seconds)
    world.now = world.now + seconds
    for _, timer in pairs(world.timers) do
      timer.due = timer.due + seconds
    end
  end

  -- Its end, or before m.begin a file that cannot be played.
  function m.endVideo(key)
    film("endVideo", key)
    world.endFilm(key)
  end

  -- "loading", "playing" or "paused", at, the milliseconds where it began, and the rest of what was asked for. Nil when there is none.
  function m.film(key)
    return world.films[key] and t.copy(world.films[key])
  end

  -- The player closes a window of its own with the button in its title bar. Mudlet tells nobody.
  function m.closeWindow(name)
    world.widgets[name].shown = false
  end

  -- The player gives a window of its own another size.
  function m.resizeWindow(name, w, h)
    world.widgets[name].w, world.widgets[name].h = w, h
    Geyser.windowList[name .. "Container"]:reposition()
    world.raise("sysUserWindowResizeEvent", w, h, name)
  end

  -- ---- What a test looks at -------------------------------------------------------------------------------

  local function find(name)
    if name == world.mapOwner then
      return world.widgets.mapper
    end
    return world.widgets[name]
  end

  -- How wide and high a scroll box makes its content (TScrollBoxWidget, QWidget::adjustSize): what is shown in it, and
  -- the room that this leaves free at the left and at the top once more at the right and at the bottom.
  local function content(box)
    local left, top, right, bottom = math.huge, math.huge, 0, 0
    for _, widget in pairs(world.widgets) do
      if widget.window == box.name and widget.shown then
        left, top = math.min(left, widget.x), math.min(top, widget.y)
        right, bottom = math.max(right, widget.x + widget.w), math.max(bottom, widget.y + widget.h)
      end
    end
    return right > 0 and { w = right + left, h = bottom + top } or nil
  end

  -- What is in a scroll box counts from the box, so its place in the window takes the box's as well.
  local function look(widget)
    local x, y, visible = widget.x or 0, widget.y or 0, widget.shown
    local box = world.widgets[widget.window]
    if box and box.kind == "scrollbox" then
      local outside = look(box)
      x, y, visible = x + outside.x, y + outside.y, visible and outside.visible
    elseif box and box.kind == "userwindow" then
      visible = visible and box.shown
    end
    local isMap = widget.kind == "mapper"
    visible = visible and not (isMap and (widget.w <= 0 or widget.h <= 0))
    return {
      name = isMap and world.mapOwner or widget.name, kind = (widget.type or widget.kind):lower(),
      x = x, y = y, w = widget.w or 0, h = widget.h or 0, z = widget.z, visible = visible, window = widget.window,
      text = widget.message or widget.text, html = widget.kind == "label" and widget.text or nil,
      echoes = widget.echoes, style = widget.style, tooltip = widget.tooltip, accessibleName = widget.accessibleName,
      accessibleRole = widget.accessibleRole, liveRegion = widget.liveRegion, background = widget.background,
      image = widget.image, movie = widget.movie, movies = widget.movies,
      -- For how many seconds the picture has moved since its first step.
      movieAt = widget.movie and (widget.moviePaused and widget.movieBegan or world.now - widget.movieBegan) or nil,
      moviePaused = widget.moviePaused, tint = widget.tint, cursor = widget.cursor, font = widget.font,
      fontSize = widget.fontSize,
      wrap = widget.wrap, indent = widget.indent, bgColor = widget.bgColor, scrollBar = widget.scrollBar,
      clickthrough = widget.clickthrough, forgets = widget.forgets, title = widget.title,
      content = widget.kind == "scrollbox" and content(widget) or nil,
    }
  end

  function m.widget(name)
    local widget = find(name)
    return widget and look(widget)
  end

  -- Whether a scroll box shows its bar, which takes 12 pixels of its width, and whether it moves sideways then.
  function m.scrolls(name)
    local box = look(find(name))
    local down = box.content ~= nil and box.content.h > box.h
    return down, box.content ~= nil and box.content.w > box.w - (down and 12 or 0)
  end

  -- Everything but the main window, by name. A map that was deleted while hidden is as good as gone.
  function m.widgets()
    local list = {}
    for _, widget in pairs(world.widgets) do
      if widget.kind ~= "main" and (widget.kind ~= "mapper" or world.mapOwner or look(widget).visible) then
        list[#list + 1] = look(widget)
      end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
  end

  -- What is on the game's own window: colors, font, wrap and text.
  function m.main()
    return look(world.widgets.main)
  end

  -- The profile's text color, as set in Mudlet's settings.
  function m.setInk(...)
    world.ink = { ... }
  end

  -- What the game prints: for each line, whether it begins in the plain text color.
  function m.setLines(...)
    world.gameLines = { ... }
  end

  function m.borders()
    return getBorderSizes()
  end

  function m.handlerCount()
    return #world.handlers
  end

  function m.profileStyle()
    return world.profileStyle or ""
  end

  function m.timerCount()
    return table.size(world.timers)
  end

  -- The errors since the last call, and none of them fail the test any more. Beside those of handlers, timers
  -- and callbacks these are the ones a script caught itself but that come from its own code or from a call
  -- the stand-ins refused, because such a mistake must not hide in a pcall.
  function m.takeErrors()
    local taken = {}
    local function take(problem)
      for _, had in ipairs(taken) do
        if had:find(problem, 1, true) or problem:find(had, 1, true) then
          return
        end
      end
      taken[#taken + 1] = problem
    end
    for _, problem in ipairs(world.errors) do
      take(problem)
    end
    for _, problem in ipairs(world.complaints) do
      take(problem)
    end
    for i = (world.debugSeen or 0) + 1, #world.debug do
      if world.debug[i]:find("src/scripts/.-:%d+:") or world.debug[i]:find("tests/lib/.-:%d+:") then
        take(world.debug[i])
      end
    end
    world.debugSeen = #world.debug
    for _, list in ipairs({ world.errors, world.complaints }) do
      for i = #list, 1, -1 do
        list[i] = nil
      end
    end
    return taken
  end

  -- ---- The mouse and the keyboard -------------------------------------------------------------------------

  local function target(caller, name)
    local widget = find(name) or error("m." .. caller .. ": there is no widget '" .. tostring(name) .. "'", 3)
    if widget.kind ~= "label" and widget.kind ~= "commandline" then
      error("m." .. caller .. ": '" .. name .. "' is a " .. look(widget).kind .. ", which takes no clicks", 3)
    elseif not look(widget).visible then
      error("m." .. caller .. ": '" .. name .. "' is hidden", 3)
    elseif widget.clickthrough then
      error("m." .. caller .. ": the mouse goes through '" .. name .. "'", 3)
    end
    return widget
  end

  -- What keeps the mouse from the middle of a widget, or nil. A player can scroll to what is out of sight in a scroll
  -- box, so what lies over the box counts only for what is in sight.
  local function obstacle(widget)
    if widget.w <= 1 or widget.h <= 1 then
      return "has no size"
    end
    local x, y = widget.x + math.floor(widget.w / 2), widget.y + math.floor(widget.h / 2)
    -- The same place in each window that the widget is in, and what of it lies there: itself, or the box around it.
    local places, inside = {}, widget
    while true do
      places[inside.window] = { x = x, y = y, z = inside.z }
      local box = world.widgets[inside.window]
      if box.kind ~= "scrollbox" or x < 0 or y < 0 or x >= box.w or y >= box.h then
        break
      end
      x, y, inside = x + box.x, y + box.y, box
    end
    if places.main and (x < 0 or y < 0 or x >= world.width or y >= world.height) then
      return "is outside the window"
    end
    local over
    for _, other in pairs(world.widgets) do
      local at = other.shown and other.z and not other.clickthrough and places[other.window]
      if at and other.z > at.z and at.x >= other.x and at.y >= other.y and at.x < other.x + other.w
        and at.y < other.y + other.h and not (over and over.window == other.window and over.z > other.z) then
        over = other
      end
    end
    return over and "is covered by '" .. look(over).name .. "'"
  end

  local function mouse(widget, button)
    local at = look(widget)
    local x, y = math.floor(at.w / 2), math.floor(at.h / 2)
    return { x = x, y = y, globalX = at.x + x, globalY = at.y + y, button = button, buttons = button and { button } }
  end

  -- Presses and lets go, in the middle, where the mouse has to reach it. The button is "LeftButton" unless another is
  -- named.
  function m.click(name, button)
    local widget = target("click", name)
    local press, release = widget.callbacks.click, widget.callbacks.release
    if widget.kind == "label" and not press and not release then
      error("m.click: a click on '" .. name .. "' does nothing", 2)
    end
    local problem = obstacle(widget)
    if problem then
      error("m.click: '" .. name .. "' " .. problem, 2)
    end
    if widget.kind == "commandline" then
      world.keyboard = name
      return
    end
    if press then
      guarded(press, mouse(widget, button or "LeftButton"))
    end
    if release and find(name) == widget then
      guarded(release, mouse(widget, button or "LeftButton"))
    end
  end

  -- Presses the newest link with these words in a console.
  function m.link(name, words)
    local widget = find(name) or error("m.link: there is no console '" .. tostring(name) .. "'", 2)
    if not look(widget).visible then
      error("m.link: '" .. name .. "' is hidden", 2)
    end
    for i = #widget.echoes, 1, -1 do
      if widget.echoes[i].command and widget.echoes[i].plain == words then
        return guarded(widget.echoes[i].command)
      end
    end
    error("m.link: '" .. name .. "' has no link '" .. words .. "'", 2)
  end

  local function enter(widget)
    local old = world.hovered
    if old == widget then
      return
    end
    world.hovered = widget
    if old and world.widgets[old.name] == old and old.callbacks.leave then
      guarded(old.callbacks.leave)
    end
    if widget and widget.callbacks.enter and world.widgets[widget.name] == widget then
      guarded(widget.callbacks.enter, mouse(widget))
    end
  end

  -- Moves the mouse onto the middle of a label, off the one it was on. With no name it leaves the widgets.
  function m.hover(name)
    local widget = name and target("hover", name)
    local at = widget and mouse(widget)
    world.pointer = at and { x = at.globalX, y = at.globalY }
    enter(widget)
  end

  -- The highest widget in a window that takes the mouse at this place, and whether it is or lies in the one asked for.
  local function under(window, x, y, asked)
    local found
    for _, other in pairs(world.widgets) do
      if other.window == window and other.shown and other.z and not other.clickthrough and x >= other.x
        and y >= other.y and x < other.x + other.w and y < other.y + other.h and not (found and found.z > other.z) then
        found = other
      end
    end
    if not found or found.kind ~= "scrollbox" then
      return found, found == asked
    end
    local inside, is = under(found.name, x - found.x, y - found.y, asked)
    return inside or found, is or found == asked
  end

  -- When a widget hides or shows under the resting mouse, Qt sends leave and enter within that call
  -- (QApplicationPrivate::sendSyntheticEnterLeave). When one moves, nothing comes until the mouse moves too.
  function world.settle(widget)
    if not world.pointer then
      return
    end
    local now, here = under("main", world.pointer.x, world.pointer.y, widget)
    if widget.shown and here or world.hovered and not look(world.hovered).visible then
      enter(now)
    end
  end

  -- What is typed goes through the aliases, and to the game when none of them takes it.
  function world.typed(text)
    local taken = false
    command = text
    for _, alias in ipairs(world.aliases) do
      local found = not alias.off and regex.match(alias.regex, text)
      if found then
        taken = true
        matches = found
        guarded(alias.fn)
      end
    end
    if not taken then
      send(text)
    end
  end

  -- The command line that has the keyboard: "main", or the name of the one that was clicked. nil when that one was
  -- deleted while it had it, because then no line has.
  function m.keyboard()
    return world.keyboard
  end

  -- Types a text into a command line, in place of what is there, and does not press Enter.
  function m.type(name, text)
    target("type", name).text = text
  end

  -- Types a text into a command line and presses Enter. "main" is the game's, where the text stays, selected. For
  -- another the action runs for each line of the text, which is still in the box then, and stays unless the player has
  -- set that a command line empties itself, as the setting is once the action is over.
  function m.enter(name, text)
    if name == "main" then
      world.widgets.main.commandLine = text
      for line in (text .. "\n"):gmatch("(.-)\n") do
        for _, piece in ipairs(world.pieces(line)) do
          world.typed(piece)
        end
      end
      return
    end
    local widget = target("enter", name)
    if widget.kind ~= "commandline" or not widget.callbacks.enter then
      error("m.enter: '" .. name .. "' is not a command line with an action", 2)
    end
    widget.text = text
    for line in (text .. "\n"):gmatch("(.-)\n") do
      if widget.callbacks.enter then
        guarded(widget.callbacks.enter, line)
      end
    end
    if world.autoClear then
      widget.text = ""
      -- There Mudlet hides the line for a moment, against VoiceOver, and that hands the keyboard back.
      if world.os == "mac" and world.keyboard == name then
        world.keyboard = "main"
      end
    end
  end

  -- Picks a command that addCommand added, or presses its shortcut.
  function m.command(name)
    for id, command in pairs(world.commands) do
      if command.name == name or command.shortcut == name then
        return world.raise("sysCommandClicked", id)
      end
    end
    error("m.command: there is no command '" .. tostring(name) .. "'", 2)
  end

  loadScripts()
  world.aliases = loadAliases()
  if options.mapper then
    table.insert(world.aliases, { name = "Go to ID or area", regex = "^goto (.+)$",
      fn = function() m.went[#m.went + 1] = matches[2] end })
  end

  -- Turns the mapper's alias on or off, as a player can in Mudlet's editor.
  function m.mapper(on)
    world.aliases[#world.aliases].off = not on
  end
  return m
end

return t
