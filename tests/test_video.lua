local t = require("harness")
local fixtures = require("fixtures")

local folder = "https://raw.githubusercontent.com/StickMUD/StickMUDSounds/master/videos/"
local key = "sm_screen"
local jungle, hermit = "into-the-jungle-1.mp4", "the-hermits-artifact-1.mp4"

local films = {
  version = 1, series = { { id = "new-players", title = "New players" } },
  videos = {
    { id = "join-the-ninjas", title = "Join the Ninjas", file = "join-the-ninjas-1.mp4", seconds = 201 },
    { id = "into-the-jungle", title = "Into the Jungle", file = jungle, seconds = 171 },
    { id = "the-hermits-artifact", title = "The Hermit's Artifact", file = hermit, seconds = 100 },
  },
}

local function window(options)
  local m = t.mudlet(options)
  m.start()
  m.advance(0)
  return m, StickMUD.video
end

local function ask(m, changes)
  m.receive("Client.Media.Play", t.copy({ name = jungle, url = folder, type = "video", key = "into-the-jungle",
    stream = "true" }, changes))
  m.advance(0)
end

-- Which of the requests to the web was for the list, the newest one.
local function listed(m)
  for i = #m.http, 1, -1 do
    if m.http[i].url == folder .. "videos.json" then
      return i
    end
  end
end

local function give(m, body)
  m.answer(listed(m), body or yajl.to_string(films))
  m.advance(0)
end

-- A video that plays, with the list.
local function playing(options, changes)
  local m, video = window(options)
  ask(m, changes)
  give(m)
  m.begin(key)
  m.advance(0)
  return m, video
end

local function near(a, b)
  t.ok(math.abs(a - b) < 0.3, a .. " is not about " .. b)
end

-- ---- What the player does ------------------------------------------------------------------------------------

t.test("the game's message plays the video from its start", function()
  local m, video = window()
  ask(m)
  t.eq(m.videos, { { "play", key, jungle, 0 } })
  local film = m.film(key)
  t.eq({ film.url, film.stream, film.volume }, { folder, true, 100 })
  t.eq({ video.current.id, video.mode }, { "into-the-jungle", "starting" })
  m.begin(key)
  t.eq(video.mode, "playing")
end)

t.test("another address, another type and a strange name change nothing", function()
  local m, video = window()
  for _, changes in ipairs({ { url = "https://example.com/" }, { type = "sound" }, { name = "../a.mp4" },
    { name = "a.exe" }, { name = 7 }, { key = "GUI.GameVideoLabel" }, { key = false } }) do
    ask(m, changes)
  end
  m.receive("Client.Media.Play", "")
  m.advance(0)
  t.eq(m.videos, {})
  t.eq(m.http, {})
  t.eq(video.current, nil)
end)

t.test("the clock follows the events, the pause and the skips", function()
  local m, video = window()
  ask(m)
  m.advance(4)
  t.eq(video.time(), 0)
  give(m)
  m.begin(key)
  m.advance(10)
  near(video.time(), 10)
  video.toggle()
  t.eq(video.mode, "paused")
  m.advance(5)
  near(video.time(), 10)
  video.toggle()
  t.eq({ video.mode, m.film(key).state }, { "playing", "playing" })
  m.advance(3)
  near(video.time(), 13)
  video.skip(10)
  near(video.time(), 23)
  near(m.videos[#m.videos][4] / 1000, 23)
  m.advance(2)
  near(video.time(), 23)
  m.begin(key)
  m.advance(1)
  near(video.time(), 24)
  video.skip(-100)
  t.eq(m.videos[#m.videos], { "play", key, jungle, 0 })
  m.begin(key)
  -- It never goes past the end, nor does a skip. The last second is left, so that there is something to see.
  m.advance(180)
  t.eq(video.time(), 171)
  video.seek(9999)
  t.eq(m.videos[#m.videos][4], 170000)
end)

t.test("a skip while it is paused goes on playing there", function()
  local m, video = playing()
  m.advance(20)
  video.pause()
  video.skip(-10)
  t.eq(video.mode, "starting")
  m.begin(key)
  t.eq(video.mode, "playing")
  near(video.time(), 10)
end)

t.test("a pause while it starts is carried out when it plays", function()
  local m, video = window()
  ask(m)
  video.pause()
  t.eq({ video.mode, video.waiting }, { "starting", true })
  m.begin(key)
  m.advance(2)
  t.eq({ video.mode, m.film(key).state }, { "paused", "paused" })
  local at = video.time()
  m.advance(5)
  t.eq(video.time(), at)
  video.toggle()
  t.eq(m.film(key).state, "playing")
  -- And a second press takes it back.
  video.skip(10)
  video.toggle()
  video.toggle()
  m.begin(key)
  t.eq(video.mode, "playing")
end)

t.test("a pause during a skip holds the video at the new place", function()
  for _, press in ipairs({ "pause", "website" }) do
    local m, video = playing()
    video.seek(60)
    video[press]()
    m.begin(key)
    m.advance(2)
    t.eq({ video.mode, m.film(key).state }, { "paused", "paused" })
    t.ok(video.time() >= 60 and video.time() < 62, video.time())
  end
end)

-- Mudlet shows black for as long as such a pause lasts.
t.test("a pause waits until the picture is there, 1.5 seconds after a start or a skip", function()
  local m, video = playing()
  for _, at in ipairs({ 0, 60 }) do
    if at > 0 then
      video.seek(at)
      m.begin(key)
    end
    m.advance(0.5)
    video.pause()
    t.eq({ video.mode, video.waiting, m.film(key).state }, { "playing", true, "playing" })
    m.advance(0.75)
    t.eq(m.film(key).state, "playing")
    m.advance(0.5)
    t.eq({ video.mode, video.waiting, m.film(key).state }, { "paused", false, "paused" })
    t.ok(video.time() >= at + 1.5 and video.time() < at + 2, video.time())
  end
  -- After a pause the picture is there already.
  video.toggle()
  m.advance(0)
  video.pause()
  t.eq({ video.mode, m.film(key).state }, { "paused", "paused" })
  -- And a skip after that has to wait for it again.
  video.toggle()
  video.skip(10)
  m.begin(key)
  video.pause()
  t.eq({ video.mode, video.waiting }, { "playing", true })
end)

t.test("a second press takes back a pause that waits for the picture", function()
  local m, video = playing()
  video.toggle()
  t.eq(video.waiting, true)
  video.toggle()
  m.advance(3)
  t.eq({ video.mode, video.waiting, m.film(key).state }, { "playing", false, "playing" })
end)

t.test("a skip or a stop right after such a pause is not held up by it", function()
  local m, video = playing()
  video.seek(60)
  video.pause()
  m.begin(key)
  video.seek(90)
  m.advance(0)
  m.begin(key)
  m.advance(2)
  t.eq({ video.mode, m.film(key).state, m.film(key).at }, { "playing", "playing", 90000 })
  video.seek(60)
  video.pause()
  m.begin(key)
  video.close()
  m.advance(1)
  t.eq({ video.mode, m.film(key) }, {})
end)

t.test("a list that didn't come is asked for again, so that a video which stands still is noticed", function()
  local m, video = window()
  ask(m)
  m.fail(listed(m), "Host not found")
  m.begin(key)
  local asked = #m.http
  m.advance(14)
  t.eq(#m.http, asked)
  m.advance(2)
  t.eq(#m.http, asked + 1)
  give(m)
  t.eq(video.current.seconds, 171)
  m.advance(180)
  t.eq(video.mode, "failed")
  -- Without a video nobody needs it.
  ask(m, { name = "new-1.mp4", key = "new" })
  m.fail(listed(m), "Host not found")
  video.close()
  asked = #m.http
  m.advance(60)
  t.eq(#m.http, asked)
end)

t.test("a video whose end never comes says so 15 seconds later", function()
  local m, video = playing()
  m.advance(171 + 13)
  t.eq(video.mode, "playing")
  m.advance(3)
  t.eq({ video.mode, m.film(key) }, { "failed" })
  t.ok(m.widget("sm_panel_watch_player_says").text:find("The video stopped.", 1, true))
end)

t.test("a pause still works after the computer's clock is set back", function()
  local m, video = playing()
  m.advance(10)
  m.sleep(-60)
  m.advance(1)
  near(video.time(), 11)
  video.pause()
  t.eq({ video.mode, m.film(key).state }, { "paused", "paused" })
end)

t.test("the clock stands still while the computer sleeps", function()
  local m, video = playing()
  m.advance(10)
  m.sleep(3600)
  m.advance(1)
  t.eq(video.mode, "playing")
  near(video.time(), 11)
  video.skip(10)
  m.sleep(3600)
  m.advance(1)
  t.eq(video.mode, "starting")
end)

t.test("what the player presses right after the computer wakes finds the clock right", function()
  local m, video = playing()
  m.advance(10)
  m.sleep(3600)
  video.pause()
  near(video.time(), 10)
  m.sleep(3600)
  video.toggle()
  m.advance(1)
  near(video.time(), 11)
  video.pause()
  near(video.time(), 11)
  -- A skip that never begins still fails after 15 seconds.
  m.sleep(3600)
  video.skip(10)
  m.advance(16)
  t.eq(video.mode, "failed")
end)

t.test("the end of the old video during a skip is not the end, and several skips end in the last", function()
  local m, video = playing()
  video.skip(10)
  t.eq(video.mode, "starting")
  video.skip(10)
  video.skip(10)
  m.advance(1)
  t.eq(video.mode, "starting")
  near(video.time(), 30)
  m.begin(key)
  t.eq({ video.mode, m.film(key).state }, { "playing", "playing" })
  m.endVideo(key)
  t.eq(video.mode, "ended")
end)

t.test("an end before the start says that it failed, also after a skip", function()
  local m, video = window()
  ask(m)
  m.endVideo(key)
  t.eq(video.mode, "failed")
  m, video = playing()
  video.skip(10)
  m.endVideo(key)
  t.eq(video.mode, "failed")
end)

t.test("15 seconds without a start say that it failed, and a slow skip has as long", function()
  local m, video = window()
  ask(m)
  m.advance(14)
  t.eq(video.mode, "starting")
  m.advance(2)
  t.eq({ video.mode, m.film(key) }, { "failed" })
  m, video = playing()
  m.advance(60)
  video.skip(10)
  m.advance(14)
  t.eq(video.mode, "starting")
  m.begin(key)
  m.advance(20)
  t.eq(video.mode, "playing")
end)

t.test("the end stays until it is closed, and again begins anew", function()
  local m, video = playing()
  m.advance(171)
  m.endVideo(key)
  t.eq(video.mode, "ended")
  m.advance(60)
  t.eq(video.mode, "ended")
  video.again()
  t.eq(m.videos[#m.videos], { "play", key, jungle, 0 })
  m.begin(key)
  t.eq(video.mode, "playing")
  m.endVideo(key)
  video.seek(50)
  t.eq(m.videos[#m.videos][4], 50000)
  video.close()
  t.eq({ video.current, video.mode, m.film(key) }, {})
  t.eq(m.takeErrors(), {})
end)

t.test("what comes next is the next one of the list, and nothing after the last", function()
  local m, video = window()
  ask(m)
  t.eq(video.following(), nil)
  give(m)
  t.eq(video.following().title, "The Hermit's Artifact")
  m.begin(key)
  m.endVideo(key)
  local after = video.following()
  video.play(after.id, after.file)
  t.eq({ video.current.id, video.current.title, video.current.seconds }, { "the-hermits-artifact",
    "The Hermit's Artifact", 100 })
  t.eq(video.following(), nil)
end)

-- ---- What the game says ---------------------------------------------------------------------------------------

t.test("the game's stop and pause count for videos and for everything, not for a sound", function()
  local m, video = playing()
  m.advance(2)
  m.receive("Client.Media.Pause", { key = "ambience" })
  m.receive("Client.Media.Stop", { key = "ambience", fadeaway = "true" })
  m.receive("Client.Media.Stop", { type = "music" })
  m.receive("Client.Media.Pause", { type = "video", key = "the-way-home" })
  m.receive("Client.Media.Stop", { type = "video", key = "GUI.GameVideoLabel" })
  t.eq(video.mode, "playing")
  m.receive("Client.Media.Pause", { type = "video", key = "into-the-jungle" })
  t.eq(video.mode, "paused")
  m.receive("Client.Media.Stop", { type = "video" })
  t.eq({ video.current, m.film(key) }, {})
  for _, all in ipairs({ {}, "" }) do
    ask(m)
    m.begin(key)
    m.receive("Client.Media.Stop", all)
    t.eq({ video.current, m.film(key) }, {})
  end
end)

t.test("the same video again begins anew, another takes its place, and only one plays", function()
  local m, video = playing()
  m.advance(30)
  ask(m)
  t.eq({ video.mode, video.time(), m.videos[#m.videos][4] }, { "starting", 0, 0 })
  m.begin(key)
  ask(m, { name = hermit, key = "the-hermits-artifact" })
  t.eq({ video.mode, video.current.title, m.film(key).name }, { "starting", "The Hermit's Artifact", hermit })
  m.begin(key)
  t.eq(video.mode, "playing")
end)

t.test("a paused video that the game asks for again begins anew, and is not only let go on", function()
  local m, video = playing()
  m.advance(30)
  video.pause()
  ask(m)
  m.begin(key)
  t.eq(video.time(), 0)
end)

t.test("a drop of the connection leaves the video alone", function()
  local m, video = playing()
  m.disconnect()
  m.advance(3)
  t.eq(video.mode, "playing")
  m.connect()
  m.raise("sysProtocolEnabled", "GMCP")
  t.eq(video.mode, "playing")
end)

-- ---- The list -------------------------------------------------------------------------------------------------

t.test("the list is asked for with the first video, once", function()
  local m, video = window()
  t.eq(#m.http, 0)
  ask(m)
  ask(m)
  t.eq(#m.http, 1)
  t.eq({ m.http[1].url, m.http[1].headers }, { folder .. "videos.json", {} })
  t.eq(video.current.title, nil)
  give(m)
  t.eq({ video.current.title, video.current.seconds }, { "Into the Jungle", 171 })
  ask(m)
  t.eq(#m.http, 1)
end)

t.test("a list that never comes, or is no list, leaves the title out, and the next video asks again", function()
  local bad = { "<html>404</html>", "7", "[]", "{}", '{"videos": 3}', '{"videos": [7, {"id": "into-the-jungle"}]}',
    '{"videos": [{"id": "into-the-jungle", "title": null, "file": "a.mp4", "seconds": 5}]}',
    '{"videos": [{"id": "into-the-jungle", "title": "A", "file": "../a.mp4", "seconds": 5}]}',
    '{"videos": [{"id": "into-the-jungle", "title": "A", "file": "a.mp4", "seconds": -1}]}' }
  for _, body in ipairs(bad) do
    local m, video = window()
    ask(m)
    give(m, body)
    m.begin(key)
    t.eq({ video.mode, video.current.title, video.current.seconds, video.following() }, { "playing" }, body)
    m.advance(500)
    near(video.time(), 500)
    ask(m)
    t.eq(#m.http, 2, body)
  end
  local m, video = window()
  ask(m)
  m.fail(1, "Connection refused")
  m.begin(key)
  t.eq(video.mode, "playing")
  ask(m)
  t.eq(#m.http, 2)
end)

t.test("a video that the list does not know asks for a new list", function()
  local m, video = playing()
  ask(m, { name = "the-way-home-1.mp4", key = "the-way-home" })
  t.eq({ #m.http, video.current.title }, { 2 })
  local more = t.copy(films)
  more.videos[4] = { id = "the-way-home", title = "The Way Home", file = "the-way-home-1.mp4", seconds = 90 }
  give(m, yajl.to_string(more))
  t.eq(video.current.title, "The Way Home")
end)

-- ---- Where it is ----------------------------------------------------------------------------------------------

local function declares(m)
  for _, line in ipairs(m.gmcpSent) do
    if line:find("Game.Video", 1, true) then
      return true
    end
  end
  return false
end

t.test("in the web client, in Mudlet Web and on a phone there is no player", function()
  local m = window()
  t.eq(declares(m), true)
  for _, options in ipairs({ { site = "https://play.stickmud.com/" }, { web = true }, { os = "android" },
    { os = "ios" } }) do
    m = window(options)
    m.disconnect()
    m.connect()
    m.raise("sysProtocolEnabled", "GMCP")
    t.eq(declares(m), false)
    ask(m)
    m.advance(1)
    t.eq({ m.videos, m.http, StickMUD.video.current }, { {}, {} })
  end
end)

t.test("when the interface can't start, the game hears that there is no player", function()
  local m = window()
  StickMUD.moments.start = function() error("boom", 0) end
  StickMUD.app.start()
  t.eq(m.gmcpSent[#m.gmcpSent], 'Core.Supports.Remove ["Game.Video"]')
end)

t.test("nothing of the player is left when the interface goes", function()
  local m = playing()
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq(m.film(key), nil)
  t.eq(m.timerCount(), 0)
  t.eq(m.gmcpSent[#m.gmcpSent], 'Core.Supports.Remove ["Game.Video"]')
end)

-- ---- The panel ------------------------------------------------------------------------------------------------

local panel = "sm_panel_watch_player_"

local function visible(m, name)
  local widget = m.widget(name)
  return widget ~= nil and widget.visible
end

local function words(m, name)
  local widget = m.widget(name)
  return widget and widget.visible and (widget.text:gsub("<[^>]*>", ""):gsub("&#39;", "'"):gsub("&quot;", '"')) or nil
end

local function overlap(a, b)
  return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

local function inside(a, b)
  return a.x >= b.x and a.y >= b.y and a.x + a.w <= b.x + b.w and a.y + a.h <= b.y + b.h
end

local function front()
  return StickMUD.panels.front("sideTop")
end

-- What can be seen of the player, by the last part of its name.
local function shown(m, from)
  local found = {}
  for _, widget in ipairs(m.widgets()) do
    local id = widget.name:match("^" .. (from or panel) .. "(%w+)$")
    if id and widget.visible then
      found[id] = widget
    end
  end
  return found
end

local function press(m, id)
  m.click(panel .. id)
  m.advance(0)
end

-- No label with something to see lies under the picture or over another, and all are in the place they belong to.
local function tidy(m, place, from)
  local all, picture = shown(m, from), m.widget(key)
  for _, id in ipairs({ "ground", "line", "stage", "fill" }) do
    if picture.visible and id == "stage" then
      t.ok(inside(picture, all.stage), "the picture is not where the panel has room for it")
    end
    all[id] = nil
  end
  for id, one in pairs(all) do
    t.ok(one.x >= place.x and one.x + one.w <= place.x + place.w and one.y + one.h <= place.y + place.h,
      id .. " leaves its place")
    if picture.visible then
      t.ok(not overlap(one, picture), id .. " lies under the picture")
    end
    for other, two in pairs(all) do
      t.ok(other == id or not overlap(one, two), id .. " lies over " .. other)
    end
  end
end

t.test("the panel opens with the picture and the controls below it", function()
  local m = playing()
  t.eq(front(), "watch")
  local picture, slot = m.widget(key), m.widget("sm_sideTop")
  t.ok(picture.visible and inside(picture, slot))
  near(picture.w / picture.h, 16 / 9)
  tidy(m, slot)
  t.eq(words(m, panel .. "title"), "Into the Jungle")
  t.eq(words(m, panel .. "time"), "0:00 / 2:51")
  for _, id in ipairs({ "pause", "less", "more", "bar", "size", "site", "stop", "back" }) do
    t.ok(visible(m, panel .. id), id)
  end
  t.ok(not visible(m, panel .. "play"))
  t.ok(not visible(m, "sm_map"))
end)

t.test("the panel is there before Mudlet is asked, so that the picture has its place", function()
  local m, place = window(), nil
  local play = playVideoFile
  playVideoFile = function(...)
    place = m.widget(key)
    return play(...)
  end
  ask(m)
  t.ok(place.visible and place.w > 200 and place.h > 100)
  t.eq(words(m, panel .. "title"), "Now playing")
end)

t.test("each control does what it says", function()
  local m, video = playing()
  m.advance(20)
  t.eq(words(m, panel .. "time"), "0:20 / 2:51")
  press(m, "pause")
  t.eq(video.mode, "paused")
  t.ok(visible(m, panel .. "play") and not visible(m, panel .. "pause"))
  press(m, "play")
  t.eq(video.mode, "playing")
  t.ok(visible(m, panel .. "pause") and not visible(m, panel .. "play"))
  press(m, "less")
  near(video.time(), 10)
  m.begin(key)
  press(m, "more")
  near(video.time(), 20)
  m.begin(key)
  press(m, "bar")
  t.ok(math.abs(video.time() - 85.5) < 1, "the middle of the bar is the middle of the video")
  t.eq(words(m, panel .. "time"), "1:25 / 2:51")
  m.begin(key)
  m.advance(2)
  press(m, "site")
  t.eq({ m.opened[1], video.mode }, { "https://www.stickmud.com/index.php/videos/#into-the-jungle", "paused" })
  press(m, "stop")
  t.eq({ video.current, front(), visible(m, key), visible(m, "sm_map") }, { [2] = "map", [3] = false, [4] = true })
  t.eq(visible(m, "sm_sideTop_tab_watch"), false)
end)

t.test("the right mouse button does nothing on the bar", function()
  local m, video = playing()
  m.click(panel .. "bar", "RightButton")
  t.eq(video.mode, "playing")
end)

t.test("the bar fills as the video goes on", function()
  local m = playing()
  local bar = m.widget(panel .. "bar")
  m.advance(85.5)
  local fill = m.widget(panel .. "fill")
  t.ok(math.abs(fill.w / bar.w - 0.5) < 0.02)
  t.eq(fill.clickthrough, true)
end)

t.test("each button has a name that says what it does", function()
  local m = playing()
  local names = {}
  for id, one in pairs(shown(m)) do
    if one.accessibleRole == "button" then
      names[id] = one.accessibleName
    end
  end
  t.eq(names, { pause = "Pause", less = "Back 10 seconds", more = "Forward 10 seconds",
    bar = "Time bar. Click it to go to another place in the video", size = "Larger. Opens the video in a window of its own",
    site = "Website. Opens this video in your browser", stop = "Stop. Closes the video",
    back = "Show the map. The sound goes on until the video ends." })
  press(m, "pause")
  t.eq(m.widget(panel .. "play").accessibleName, "Play")
end)

t.test("at every width and height nothing is cut, covered or under the picture", function()
  local m = playing()
  for _, size in ipairs({ { 1440, 900 }, { 1100, 700 }, { 1000, 500 }, { 900, 420 }, { 1000, 360 }, { 1920, 1080 } }) do
    m.resize(size[1], size[2])
    m.advance(0)
    if visible(m, "sm_panel_watch_player_pause") then
      local slot = m.widget("sm_sideTop")
      tidy(m, slot.visible and slot or m.widget("sm_drawer"))
    end
  end
end)

t.test("a low panel does without the bar, and has a picture that can be seen", function()
  local m = playing()
  m.resize(1440, 420)
  m.advance(0)
  local all = shown(m)
  t.ok(all.pause and all.time and all.size and all.stop)
  t.ok(not all.bar and not all.fill)
  t.ok(m.widget(key).h >= 90, m.widget(key).h)
  tidy(m, m.widget("sm_sideTop"))
end)

t.test("without a list there are a name for it, the time and no bar", function()
  local m = window()
  ask(m)
  m.fail(listed(m), "Connection refused")
  m.begin(key)
  m.advance(65)
  t.eq({ words(m, panel .. "title"), words(m, panel .. "time") }, { "Now playing", "1:05" })
  t.ok(not visible(m, panel .. "bar") and not visible(m, panel .. "fill"))
end)

t.test("at the end it offers the next, and nothing starts by itself", function()
  local m, video = playing()
  m.endVideo(key)
  m.advance(30)
  t.eq({ video.mode, front(), visible(m, key) }, { "ended", "watch", false })
  t.eq(words(m, panel .. "next"), "Next: The Hermit's Artifact")
  t.ok(visible(m, panel .. "again") and visible(m, panel .. "close"))
  t.ok(not visible(m, panel .. "pause") and not visible(m, panel .. "bar"))
  tidy(m, m.widget("sm_sideTop"))
  press(m, "next")
  t.eq({ video.current.id, video.mode, visible(m, key) }, { "the-hermits-artifact", "starting", true })
  m.begin(key)
  m.endVideo(key)
  m.advance(0)
  t.ok(not visible(m, panel .. "next"))
  press(m, "again")
  t.eq(m.videos[#m.videos], { "play", key, hermit, 0 })
  m.begin(key)
  m.endVideo(key)
  m.advance(0)
  press(m, "close")
  t.eq({ video.current, front() }, { [2] = "map" })
end)

t.test("a video that doesn't play says so, with the way to the website", function()
  local m, video = window()
  ask(m)
  m.endVideo(key)
  m.advance(0)
  t.eq(words(m, panel .. "says"), "This video doesn't play here.")
  t.eq(visible(m, key), false)
  tidy(m, m.widget("sm_sideTop"))
  press(m, "web")
  t.eq(m.opened[1], "https://www.stickmud.com/index.php/videos/#into-the-jungle")
  press(m, "close")
  t.eq(video.current, nil)
end)

t.test("Show the map leaves the video playing, and it goes at its end", function()
  local m, video = playing()
  press(m, "back")
  t.eq({ front(), visible(m, "sm_map"), visible(m, key), video.mode }, { "map", true, false, "playing" })
  -- A skip by the game shows nothing over the map.
  m.click("sm_sideTop_tab_watch")
  m.advance(0)
  t.ok(visible(m, key))
  press(m, "back")
  m.endVideo(key)
  m.advance(1)
  t.eq({ front(), video.current, visible(m, "sm_sideTop_tab_watch") }, { "map", [3] = false })
end)

t.test("Mudlet shows the picture's label for a video that begins, and not over another panel", function()
  local m, video = playing()
  press(m, "back")
  video.skip(10)
  m.begin(key)
  m.advance(1)
  t.eq({ front(), visible(m, key) }, { "map", false })
end)

t.test("a menu that would open under the picture hides it", function()
  local m = playing()
  m.click("sm_sideTop_menu")
  m.advance(0)
  t.eq(visible(m, key), false)
  m.click("sm_over_outside")
  m.advance(0)
  t.eq(visible(m, key), true)
end)

t.test("of the game's own video and ours the newer one plays, and the other ends", function()
  local own = { name = "steps.mp4", type = "video", key = "GUI.GameVideoLabel" }
  local m, video = playing()
  m.play(own)
  m.advance(1)
  t.eq({ video.current, m.film(key), front(), visible(m, key), visible(m, "GUI.GameVideoLabel") },
    { [3] = "watch", [4] = false, [5] = true })
  t.ok(not visible(m, panel .. "pause"))
  t.eq(words(m, "sm_panel_watch_words"), "Now playing")
  local purged = m.calls.purgeMediaCache
  ask(m)
  t.eq(m.calls.purgeMediaCache, purged + 1)
  m.finish(own)
  m.begin(key)
  m.advance(1)
  t.eq({ video.mode, front(), visible(m, key), visible(m, "GUI.GameVideoLabel") }, { "playing", "watch", true, false })
  t.ok(visible(m, panel .. "pause"))
  m.click(panel .. "stop")
  m.advance(1)
  t.eq(front(), "map")
end)

t.test("in Quiet the video opens as a drawer, and by day it has the colors of the day", function()
  local m = window()
  m.enter("main", "gui layout quiet")
  ask(m)
  give(m)
  m.begin(key)
  m.advance(0)
  t.eq(StickMUD.drawer.id, "watch")
  t.ok(inside(m.widget(key), m.widget("sm_drawer")))
  tidy(m, m.widget("sm_drawer"))
  local before = m.widget(panel .. "pause").style
  StickMUD.settings.set("theme", "day")
  m.advance(0)
  t.ok(m.widget(panel .. "pause").style ~= before)
  m.click("sm_drawer_close")
  m.advance(0)
  -- This X is on the video, as the one of its own window is.
  t.eq({ StickMUD.video.current, m.film(key), StickMUD.drawer.id, visible(m, key) }, { nil, nil, nil, false })
end)

t.test("the X of a drawer with another panel leaves the video alone", function()
  local m = window()
  m.enter("main", "gui layout quiet")
  ask(m)
  give(m)
  m.begin(key)
  m.advance(0)
  StickMUD.panels.open("map")
  m.advance(0)
  m.click("sm_drawer_close")
  m.advance(0)
  t.eq(StickMUD.video.mode, "playing")
end)

t.test("a narrow panel leaves out the least, in this order: words, the length, the website, the skips", function()
  local m = playing()
  local box = StickMUD.parts.container("sm_box", Geyser, { 0, 0, 800, 400 })
  local player = StickMUD.parts.player(box, { top = 0, onSize = function() end })
  local function at(w)
    player.draw(w, 300)
    local all = shown(m, "sm_box_player_")
    return { all.size.text:find("Larger", 1, true) ~= nil, all.time.text:find(" / ", 1, true) ~= nil, all.site ~= nil,
      all.less ~= nil and all.more ~= nil }, all
  end
  t.eq(at(800), { true, true, true, true })
  t.eq(at(400), { false, true, true, true })
  t.eq(at(300), { false, false, true, true })
  t.eq(at(260), { false, false, false, true })
  local left, all = at(200)
  t.eq(left, { false, false, false, false })
  t.ok(all.pause and all.size and all.stop)
end)

-- ---- The larger window ----------------------------------------------------------------------------------------

local theater = "sm_theater_player_"

local function larger(options)
  local m, video = playing(options)
  m.advance(20)
  press(m, "size")
  return m, video
end

t.test("Larger moves the picture to a window of its own without stopping it, and the map is back", function()
  local m, video = playing()
  m.advance(20)
  local asked = #m.videos
  press(m, "size")
  local window, picture = m.widget("sm_theater"), m.widget(key)
  t.eq({ window.w, window.h, window.title, window.visible }, { 960, 620, "Into the Jungle", true })
  t.eq({ picture.window, picture.visible, picture.w }, { "sm_theater", true, 960 })
  t.eq({ #m.videos, video.mode }, { asked, "playing" })
  near(video.time(), 20)
  tidy(m, { x = 0, y = 0, w = 960, h = 620 }, theater)
  t.eq({ front(), visible(m, "sm_map"), visible(m, "sm_sideTop_tab_watch") }, { "map", true, false })
  t.ok(words(m, theater .. "size"):find("Smaller", 1, true))
  m.click(theater .. "size")
  m.advance(0)
  picture = m.widget(key)
  t.eq({ picture.window, picture.visible, visible(m, "sm_theater"), front() }, { "main", true, false, "watch" })
  t.ok(inside(picture, m.widget("sm_sideTop")))
  t.eq({ #m.videos, video.mode }, { asked, "playing" })
end)

t.test("the controls in the window do what those in the panel do", function()
  local m, video = larger()
  m.advance(10)
  t.eq(words(m, theater .. "time"), "0:30 / 2:51")
  m.click(theater .. "pause")
  m.advance(0)
  t.ok(visible(m, theater .. "play"))
  m.click(theater .. "more")
  m.begin(key)
  near(video.time(), 40)
  m.click(theater .. "bar")
  t.ok(math.abs(video.time() - 85.5) < 1)
  m.begin(key)
  m.click(theater .. "stop")
  m.advance(0)
  t.eq({ video.current, visible(m, "sm_theater"), front(), m.film(key) }, { [2] = false, [3] = "map" })
end)

t.test("the next video opens where the last one was, also after a restart", function()
  local m, video = larger()
  m.endVideo(key)
  m.advance(0)
  t.eq({ video.mode, visible(m, key) }, { "ended", false })
  tidy(m, { x = 0, y = 0, w = 960, h = 620 }, theater)
  m.click(theater .. "next")
  m.advance(0)
  t.eq({ m.widget(key).window, visible(m, key), m.widget("sm_theater").title }, { "sm_theater", true,
    "The Hermit's Artifact" })
  m.begin(key)
  m.click(theater .. "stop")
  ask(m)
  t.eq({ m.widget(key).window, visible(m, "sm_theater"), front() }, { "sm_theater", true, "map" })
  m.begin(key)
  m.click(theater .. "size")
  m.advance(3)
  m.click(panel .. "stop")
  ask(m)
  t.eq({ m.widget(key).window, front() }, { "main", "watch" })
  StickMUD.settings.set("largeVideo", true)
  StickMUD.settings.flush()
  m = window({ files = m.files })
  ask(m)
  t.eq(m.widget(key).window, "sm_theater")
end)

t.test("closing the window stops the video, and the next one opens it again", function()
  local m, video = larger()
  m.closeWindow("sm_theater")
  m.advance(0.3)
  t.eq({ video.current, m.film(key), front(), m.widget(key).window }, { [3] = "map", [4] = "main" })
  ask(m)
  m.begin(key)
  m.advance(1)
  t.eq({ visible(m, "sm_theater"), visible(m, key), video.mode }, { true, true, "playing" })
  -- Also while it is paused, and after the end.
  video.pause()
  m.closeWindow("sm_theater")
  m.advance(0.3)
  t.eq(video.current, nil)
  ask(m)
  m.begin(key)
  m.endVideo(key)
  m.closeWindow("sm_theater")
  m.advance(0.3)
  t.eq(video.current, nil)
end)

t.test("the picture and the controls follow the window's size, and it is no larger than Mudlet's", function()
  local m = larger({ width = 800, height = 560 })
  local window = m.widget("sm_theater")
  t.eq({ window.w, window.h }, { 800, 560 })
  for _, size in ipairs({ { 1600, 940 }, { 500, 400 }, { 320, 200 } }) do
    m.resizeWindow("sm_theater", size[1], size[2])
    m.advance(0)
    tidy(m, { x = 0, y = 0, w = size[1], h = size[2] }, theater)
    near(m.widget(key).w / m.widget(key).h, 16 / 9)
  end
end)

t.test("an update of the interface takes the window along, and what plays in it", function()
  local m = larger()
  m.start()
  m.advance(0)
  t.eq({ m.widget("sm_theater"), m.film(key), Geyser.windowList.sm_theaterContainer }, {})
  ask(m)
  m.begin(key)
  m.advance(0)
  t.ok(visible(m, "sm_theater") and visible(m, key))
  m.raise("sysUninstallPackage", "StickMUD")
  t.eq({ m.widget("sm_theater"), m.widget(key), m.film(key), m.timerCount() }, { [4] = 0 })
end)

t.test("the window changes with day and night, and a popup in Mudlet's own window leaves it alone", function()
  local m = larger()
  local before = m.widget(theater .. "pause").style
  StickMUD.settings.set("theme", "day")
  m.advance(0)
  t.ok(m.widget(theater .. "pause").style ~= before)
  m.click("sm_sideTop_menu")
  m.advance(0)
  t.ok(visible(m, key))
end)

t.test("the game's own video beside ours in the window ends ours, and has the panel", function()
  local own = { name = "steps.mp4", type = "video", key = "GUI.GameVideoLabel" }
  local m, video = larger()
  m.play(own)
  m.advance(1)
  t.eq({ video.current, visible(m, "sm_theater"), front(), visible(m, "GUI.GameVideoLabel") },
    { [2] = false, [3] = "watch", [4] = true })
  ask(m)
  m.begin(key)
  m.advance(1)
  t.eq({ visible(m, "sm_theater"), front(), visible(m, "GUI.GameVideoLabel") }, { true, "map", false })
end)
