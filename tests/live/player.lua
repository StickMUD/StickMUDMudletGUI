-- Fails unless the player is in this state, at about this second, with this panel in front, and as Mudlet says too.
function livePlayer(mode, at, within, front)
  local video = StickMUD.video
  local is = { mode = video.mode, at = video.time(), front = StickMUD.panels.front("sideTop"),
    playing = #getPlayingVideos(), paused = #getPausedVideos(), window = windowVisible("sm_theater") == true }
  local words = yajl.to_string(is)
  assert(is.mode == mode and math.abs(is.at - at) <= within and is.front == front, words)
  assert(is.playing == (mode == "playing" and 1 or 0) and is.paused == (mode == "paused" and 1 or 0), words)
  return is
end
