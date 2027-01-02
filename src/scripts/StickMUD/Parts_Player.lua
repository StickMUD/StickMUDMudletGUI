local parts, video = StickMUD.parts, StickMUD.video

-- What is below the picture: the bar and a row of buttons, or in a low box only the row.
local rowHeight, barHeight = 28, 10
local below, belowLow, leastPicture = 52, 36, 90

-- Where the picture is in a box of this size, under so many pixels, and whether the box is a low one. What a box holds
-- does not count, so the picture stays where it is when the list comes.
function parts.playerStage(w, h, top)
  local low = h - top - below < leastPicture
  local high = math.max(math.min(h - top - (low and belowLow or below), math.floor(w * 9 / 16)), 1)
  local wide = math.max(math.min(math.floor(high * 16 / 9), w), 1)
  return { x = math.floor((w - wide) / 2), y = top, w = wide, h = high }, low
end

local function clock(seconds)
  return string.format("%d:%02d", math.floor(seconds / 60), math.floor(seconds % 60))
end

-- From the most to the least that a row can show: words beside the icons, the length of the video, the website, and the
-- skips.
local rows = {
  { words = true, length = true, site = true, skips = true }, { length = true, site = true, skips = true },
  { site = true, skips = true }, { skips = true }, {},
}

-- The controls of the video, and what is there instead of it after its end. Mudlet draws a video over everything, so
-- they stand below the picture. options: top, how much is free above the picture; large, for the window of its own;
-- onSize(), for "Larger" and "Smaller"; and with a top back(), which gives the words and the tip for the button there,
-- or nil, and onBack().
function parts.player(box, options)
  local top = options.top
  local player = parts.container(box.name .. "_player", box, { 0, 0, "100%", "100%" })
  local made = {}

  local function label(id, kind, detail)
    made[id] = parts.label(player, id, { 0, 0, 10, 10 }, kind, detail)
  end
  local function button(id, details)
    details.id = id
    made[id] = parts.button(player, { 0, 0, 10, 10 }, details)
  end

  parts.label(player, "ground", { 0, 0, "100%", "100%" }, "page")
  if top > 0 then
    parts.label(player, "line", { 0, 0, "100%", top }, "raised")
    label("title", "heading")
    button("back", { text = "", onClick = options.onBack })
  end
  label("stage", "sunk")
  button("play", { icon = "play", tip = "Play", onClick = video.toggle })
  button("pause", { icon = "pause", tip = "Pause", onClick = video.toggle })
  button("less", { text = "-10", tip = "Back 10 seconds", onClick = function() video.skip(-10) end })
  button("more", { text = "+10", tip = "Forward 10 seconds", onClick = function() video.skip(10) end })
  label("time", "mono")
  label("bar", "sunk")
  label("fill", "block", "or_fill")
  made.fill:enableClickthrough()
  parts.tip(made.bar, "Time bar. Click it to go to another place in the video")
  parts.click(made.bar, function(which, x)
    if which == "LeftButton" and video.current and video.current.seconds then
      video.seek(x / made.bar:get_width() * video.current.seconds)
    end
  end)
  local sizeWords = options.large and "Smaller" or "Larger"
  local sizeTip = options.large and "Smaller. Puts the video back beside the game"
    or "Larger. Opens the video in a window of its own"
  button("size", { icon = options.large and "smaller" or "larger", tip = sizeTip, onClick = options.onSize })
  button("site", { icon = "website", tip = "Website. Opens this video in your browser", onClick = video.website })
  button("stop", { icon = "stop", tip = "Stop. Closes the video", onClick = video.close })

  label("says", "text")
  button("next", { text = "", main = true, surface = "field", onClick = function()
    local after = video.following()
    if after then
      video.play(after.id, after.file)
    end
  end })
  button("again", { text = "Watch again", onClick = video.again })
  button("web", { text = "Open the website", main = true, surface = "field",
    tip = "Open the website. This video is there too", onClick = video.website })
  button("close", { text = "Close", tip = "Close the video", onClick = video.close })

  local seen = {}
  local function put(id, x, y, w, h)
    seen[id] = true
    parts.place(made[id], x, y, w, h)
    parts.shown(made[id], true)
  end

  local function timeOf(length)
    local seconds = video.current.seconds
    return clock(video.time()) .. (length and seconds and " / " .. clock(seconds) or "")
  end

  -- What changes while the video plays.
  function player.tick()
    if player.length == nil or not video.current or made.time.hidden then
      return
    end
    parts.write(made.time, timeOf(player.length), 13, "center")
    if not made.bar.hidden and video.current.seconds then
      local at = player.bar
      local wide = math.floor(at.w * math.min(video.time() / video.current.seconds, 1))
      parts.shown(made.fill, wide > 0)
      parts.place(made.fill, at.x, at.y, math.max(wide, 1), at.h)
    end
  end

  local function heading(w)
    local right = w - 6
    local text, tip = options.back()
    if text then
      local wide = parts.width(parts.escape(text), 14) + 28
      right = right - wide
      put("back", right, 3, wide, 28)
      made.back.setText(text, tip)
    end
    if right - 20 > 30 then
      put("title", 12, 0, right - 20, top)
      parts.write(made.title, parts.escape(parts.shorten(video.current.title or "Now playing", right - 20, 18,
        "heading")), 18)
    end
  end

  local function controls(w, h)
    local stage, low = parts.playerStage(w, h, top)
    put("stage", stage.x, stage.y, stage.w, stage.h)
    local y = stage.y + stage.h + 4
    local gap, edge = w < 340 and 4 or 6, w < 340 and 6 or 8
    if not low and video.current.seconds then
      player.bar = { x = edge, y = y, w = w - 2 * edge, h = barHeight }
      put("bar", edge, y, w - 2 * edge, barHeight)
      seen.fill = true
    end
    y = low and y or y + barHeight + 4

    local words = { size = sizeWords, site = "Website", stop = "Stop" }
    local wides, room, row
    for _, one in ipairs(rows) do
      row = one
      -- The zeros are as wide as any other digits, so the row stands still while the time goes on.
      local digits = (timeOf(one.length)):gsub("%d", "0")
      room = parts.width(digits, 13, "mono") + 8
      wides = { size = 34, site = one.site and 34 or nil, stop = 34, pause = 34, less = one.skips and 42 or nil,
        more = one.skips and 42 or nil }
      local all = room + 2 * edge
      for id, wide in pairs(wides) do
        if one.words and words[id] then
          wide = parts.width(words[id], 14) + 42
          wides[id] = wide
        end
        all = all + wide + gap
      end
      if all <= w then
        break
      end
    end
    player.length = row.length == true
    local x = edge
    for _, id in ipairs({ "pause", "less", "more" }) do
      if wides[id] then
        local shown = id == "pause" and (video.mode == "paused" or video.waiting) and "play" or id
        put(shown, x, y, wides[id], rowHeight)
        x = x + wides[id] + gap
      end
    end
    local right = w - edge
    for _, id in ipairs({ "stop", "site", "size" }) do
      if wides[id] then
        right = right - wides[id]
        put(id, right, y, wides[id], rowHeight)
        made[id].setText(row.words and words[id] or nil, made[id].tipText)
        right = right - gap
      end
    end
    put("time", x, y, math.max(math.min(room, right - x), 1), rowHeight)
  end

  local function over(w, h)
    local after = video.mode == "ended" and video.following()
    local ids = video.mode == "failed" and { "web", "close" } or after and { "next", "again", "close" }
      or { "again", "close" }
    local high, wide = h - top, math.min(w - 24, 320)
    local step = math.max(math.min(math.floor((high - 32) / #ids), rowHeight + 10), 1)
    local y = top + math.max(math.floor((high - 32 - step * #ids) / 2), 0)
    local x = math.floor((w - wide) / 2)
    put("says", x, y, wide, 26)
    parts.write(made.says, parts.escape(video.mode == "ended" and "That was the whole video."
      or video.began and "The video stopped." or "This video doesn't play here."), 14, "center")
    y = y + 32
    for _, id in ipairs(ids) do
      put(id, x, y, wide, math.max(step - math.min(10, math.floor(step / 4)), 1))
      y = y + step
    end
    if after then
      made.next.setText(parts.shorten("Next: " .. after.title, wide - 30, 14, "button_main", true),
        "Next: " .. after.title)
    end
  end

  function player.draw(w, h)
    if not video.current then
      return
    end
    if top > 0 then
      heading(w)
    end
    if video.mode == "ended" or video.mode == "failed" then
      over(w, h)
    else
      controls(w, h)
    end
    for id, one in pairs(made) do
      if not seen[id] then
        parts.shown(one, false)
      end
    end
    seen = {}
    player.tick()
  end

  return player
end
