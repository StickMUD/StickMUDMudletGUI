local t = require("harness")
local fixtures = require("fixtures")

-- The package as the web client carries it: its pictures are on the client's site, and come when they are first shown.

local site = "https://play.example/"

local function begin(options)
  local m = t.mudlet(t.copy({ width = 1440, height = 900 }, options))
  m.start()
  m.enter("main", "gui layout balanced")
  m.connect()
  m.receive("Char.Name", { name = "Rowena", fullname = "Rowena" })
  m.receive("Char.Status", t.copy(fixtures["Char.Status"], { name = "Rowena", fullname = "Rowena", race = "elf",
    gender = "female" }))
  m.receive("Char.Vitals", fixtures["Char.Vitals"])
  m.advance(0)
  return m
end

local function asked(m)
  local made = {}
  for i, one in ipairs(m.downloads) do
    t.eq(one.url, site .. "art/" .. one.path:match("/StickMUD/art/(.*)$"))
    made[i] = one.path:match("/StickMUD/art/(.*)$")
  end
  table.sort(made)
  return made
end

local function numberOf(m, file)
  for i, one in ipairs(m.downloads) do
    if one.path:sub(-#file) == file then
      return i
    end
  end
  error(file .. " was not asked for")
end

-- Ends all that are on their way, but not those they lead to.
local function deliver(m, from)
  for i = from or 1, #m.downloads do
    m.download(i)
  end
  m.advance(0.1)
end

-- No label may name a picture that is not there: the client would keep the gap.
local function sound(m)
  for _, widget in ipairs(m.widgets()) do
    for path in (widget.style or ""):gmatch('url%("([^"]*)"%)') do
      t.ok(io.exists(path), widget.name .. " shows " .. path)
    end
  end
end

local function face(m)
  return m.widget("sm_strip_face").style:match('url%("[^"]*/art/([^"]*)"%)')
end

local function open(m, looks)
  local player = { name = "bob", level = 88, race = "elf", guild = "mage", gender = "male", coder = 0, afk = 0,
    opt_in_pk = 0, exprate_hour = 0, tier = 9, flair = t.copy({ card = "fire", name = "gold", banner = "none",
    frame = "none", scene = "none", movement = "on", edge = "none", crest = "none", sweep = "none" }, looks) }
  m.receive("Game.Players.List", { player })
  StickMUD.card.open("bob")
  m.receive("Game.Players.Info", player)
  m.advance(0)
  return player
end

t.test("in Mudlet all pictures are here, and none is downloaded", function()
  local m = begin()
  open(m, { frame = "laurel", scene = "spirit", edge = "winter", crest = "bones", sweep = "gale" })
  t.eq(#m.downloads, 0)
  t.eq(face(m), "races/elf-female.png")
end)

t.test("on the web a new player downloads the own portrait and nothing else", function()
  local m = begin{ site = site }
  t.eq(asked(m), { "races/elf-female.png" })
  t.eq(face(m), nil)
  sound(m)
  m.advance(10)
  t.eq(#m.downloads, 1, "it is asked for once")
  deliver(m)
  t.eq(face(m), "races/elf-female.png")
  sound(m)
end)

t.test("a picture that is here already is not downloaded in the next session", function()
  local m = begin{ site = site }
  deliver(m)
  StickMUD.app.stop()
  StickMUD.app.start()
  m.receive("Char.Vitals", fixtures["Char.Vitals"])
  m.advance(0)
  t.eq(#m.downloads, 1)
end)

t.test("when the site's pictures have changed, the old ones go and the new ones are downloaded", function()
  local m = begin{ site = site }
  deliver(m)
  local portrait, own = m.downloads[1].path, m.home .. "/own.txt"
  m.files[own] = "x"
  m.files[m.home .. "/StickMUD/art/from.txt"] = "art/\n3c4d\n"
  StickMUD.app.stop()
  StickMUD.app.start()
  t.eq({ io.exists(portrait), io.exists(own) }, { false, true })
  m.receive("Char.Vitals", fixtures["Char.Vitals"])
  m.advance(0)
  t.eq(m.downloads[2].url, site .. "art/races/elf-female.png")
  m.download(2)
  m.advance(0.1)
  t.eq(face(m), "races/elf-female.png")
end)

t.test("without the site's address the panels work and ask nobody", function()
  local m = t.mudlet{ width = 1440, height = 900, site = site }
  StickMUDSite = nil
  m.start()
  m.connect()
  m.receive("Char.Status", fixtures["Char.Status"])
  m.receive("Char.Vitals", fixtures["Char.Vitals"])
  t.eq(#m.downloads, 0)
end)

-- How often the panels are told to draw pictures while fn runs.
local function drawings(fn)
  local count = 0
  StickMUD.bus.on("pictures", "test", function() count = count + 1 end)
  fn()
  StickMUD.bus.off("test")
  return count
end

t.test("pictures that arrive together are drawn once", function()
  local m = begin{ site = site }
  open(m, { frame = "laurel", scene = "spirit", crest = "bones" })
  t.eq(drawings(function() deliver(m) end), 1)
end)

t.test("downloads that fail are tried again together, and then after ever longer waits", function()
  local m = begin{ site = site }
  open(m, { frame = "laurel", scene = "spirit", crest = "bones" })
  local all = #m.downloads
  t.eq(drawings(function()
    for try = 1, 3 do
      for i = (try - 1) * all + 1, try * all do
        m.download(i, "server replied: Not Found")
      end
      m.advance(60 * 2 ^ (try - 1) - 5)
      t.eq(#m.downloads, try * all)
      m.advance(10)
      t.eq(#m.downloads, (try + 1) * all)
    end
  end), 3)
end)

t.test("a download that fails is tried again after a minute, while the picture is wanted", function()
  local m = begin{ site = site }
  m.download(1, "Host not found")
  m.advance(50)
  t.eq(#m.downloads, 1)
  m.advance(20)
  t.eq(#m.downloads, 2)
  m.download(2)
  m.advance(0.1)
  t.eq(face(m), "races/elf-female.png")
end)

t.test("nothing is asked for after the package has gone", function()
  local m = begin{ site = site }
  m.download(1, "Host not found")
  StickMUD.app.stop()
  t.eq(m.timerCount(), 0)
  m.advance(200)
  t.eq(#m.downloads, 1)
end)

t.test("a download of another script changes nothing", function()
  local m = begin{ site = site }
  downloadFile(m.home .. "/map.dat", "https://example.com/map.dat")
  t.eq(drawings(function()
    raiseEvent("sysDownloadDone", m.home .. "/map.dat", 1)
    raiseEvent("sysDownloadError", "Host not found", m.home .. "/map.dat")
    m.advance(100)
  end), 0)
  t.eq(#m.downloads, 2)
end)

t.test("a card draws its scene, its frame and its movement when they arrive", function()
  local m = begin{ site = site }
  open(m, { frame = "laurel", scene = "spirit", crest = "bones" })
  t.eq(asked(m), { "frames/laurel.png", "movement/frame-laurel@2x.gif", "movement/scene-spirit@2x.gif",
    "races/elf-female.png", "races/elf-male.png", "scenes/spirit.jpg", "themes/bones-crest@2x.png" })
  t.eq(m.widget("sm_popup_frame").movie, nil)
  sound(m)
  -- The still frame stands in while the moving one is on its way.
  m.download(numberOf(m, "frames/laurel.png"))
  m.advance(0.1)
  t.ok(m.widget("sm_popup_frame").style:find("frames/laurel.png", 1, true))
  for i, one in ipairs(m.downloads) do
    if not one.path:find("frames/laurel.png", 1, true) then
      m.download(i)
    end
  end
  m.advance(0.1)
  t.ok(m.widget("sm_popup_frame").movie:find("frame-laurel@2x.gif", 1, true))
  t.ok(not m.widget("sm_popup_frame").style:find("frames/laurel.png", 1, true))
  t.ok(m.widget("sm_popup_band").movie:find("scene-spirit@2x.gif", 1, true))
  t.ok(m.widget("sm_popup_band").style:find("scenes/spirit.jpg", 1, true))
  t.ok(m.widget("sm_over_finery_crest").style:find("bones-crest@2x.png", 1, true))
  sound(m)
end)

t.test("the pieces of an edge begin together, when the last of them is here", function()
  local m = begin{ site = site }
  open(m, { edge = "winter" })
  local function edge()
    local places, count = {}, 0
    for _, widget in ipairs(m.widgets()) do
      if widget.name:find("^sm_over_finery_") and widget.visible and widget.movie then
        places[widget.movieAt], count = true, count + 1
      end
    end
    local times = 0
    for _ in pairs(places) do
      times = times + 1
    end
    return count, times
  end
  local last
  for i, one in ipairs(m.downloads) do
    if one.path:find("winter-edge-top", 1, true) then
      last = i
    else
      m.download(i)
      m.advance(0.2)
    end
  end
  t.eq({ edge() }, { 0, 0 })
  -- Nor does a card begin that opens with most of them here.
  StickMUD.card.close()
  m.advance(0)
  StickMUD.card.open("bob")
  m.advance(0)
  t.eq({ edge() }, { 0, 0 })
  m.download(last)
  m.advance(0.1)
  local count, times = edge()
  t.ok(count >= 8, count .. " pieces play")
  t.eq(times, 1, "they are in step")
end)

t.test("the look in \"Your flair\" draws its pictures and its movement when they arrive", function()
  local m = begin{ site = site }
  m.receive("Char.Flair", t.copy(fixtures["Char.Flair"], { tier = 9, choices = { card = "gold", name = "plain",
    banner = "none", frame = "laurel", scene = "none", movement = "on", edge = "winter", crest = "none",
    sweep = "none" } }))
  StickMUD.panels.open("flair")
  m.advance(0)
  local function playing()
    local count = 0
    for _, widget in ipairs(m.widgets()) do
      count = count + (widget.name:find("^sm_panel_flair_look") and widget.visible and widget.movie and 1 or 0)
    end
    return count
  end
  t.eq(playing(), 0)
  deliver(m)
  t.ok(playing() > 8, playing() .. " play")
  sound(m)
end)

t.test("a sweep goes over the card once its pictures are here, and only once", function()
  local m = begin{ site = site }
  open(m, { sweep = "gale" })
  t.eq(m.widget("sm_over_finery_sparks"), nil)
  deliver(m)
  t.ok(m.widget("sm_over_finery_sparks").movie:find("gale-sparks@2x.gif", 1, true))
  sound(m)
  m.advance(3)
  t.eq(m.widget("sm_over_finery_sparks"), nil)
  StickMUD.bus.emit("pictures")
  m.advance(0.1)
  t.eq(m.widget("sm_over_finery_sparks"), nil)
end)

t.test("a sweep does not play when movement was turned off while its pictures were on their way", function()
  local m = begin{ site = site }
  open(m, { sweep = "gale" })
  StickMUD.settings.set("movement", false)
  m.advance(0)
  deliver(m)
  t.eq(m.widget("sm_over_finery_sparks"), nil)
end)

t.test("a sweep that comes too late for its card does not go over the next one", function()
  local m = begin{ site = site }
  open(m, { sweep = "gale" })
  open(m, { sweep = "none" })
  deliver(m)
  t.eq(m.widget("sm_over_finery_sparks"), nil)
  sound(m)
end)
