-- Keeps what Mudlet says about media, with the seconds since the start. mediaLog() hands it over.
local start, said = getEpoch(), {}
for _, event in ipairs({ "sysMediaStarted", "sysMediaFinished", "sysMediaPaused" }) do
  registerAnonymousEventHandler(event, function(_, name, _, kind, key)
    said[#said + 1] = string.format("%.1f %s %s %s %s", getEpoch() - start, event:sub(9), name, kind, key)
  end)
end
function mediaLog()
  local all = said
  said = {}
  return { now = string.format("%.1f", getEpoch() - start), said = all, front = StickMUD.panels.front("sideTop"),
    drawer = StickMUD.drawer.id, playing = StickMUD.watch.playing(), focus = hasFocus() }
end
