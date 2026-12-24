-- liveCard(name) opens the card as a click on a name does, and tells how long that took and where it stands.
function liveCard(name)
  local clock = createStopWatch(true)
  StickMUD.card.open(name)
  local took = getStopWatchTime(clock) * 1000
  deleteStopWatch(clock)
  local at = StickMUD.parts.popupAt()
  local w, h = getMainWindowSize()
  return string.format("%s: %.0f ms, %d x %d at %d,%d in %d x %d", name, took, at.w, at.h, at.x, at.y, w, h)
end
