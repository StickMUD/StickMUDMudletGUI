-- What the Chat tab in front holds, row by row, as Mudlet has it.
local name = "sm_chat_" .. select(2, StickMUD.panels.defs.chat:tabs())
local rows = {}
for i, row in ipairs(getLines(name, 0, getLineCount(name))) do
  rows[i] = row
end
return { rows = rows, columns = getWindowWrap(name), cells = { calcFontSize(name) }, scroll = getScroll(name),
  last = getLineCount(name), commandLine = getCmdLine(), focus = hasFocus() }
