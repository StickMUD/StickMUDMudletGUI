-- What a look at the pictures cannot tell.
local widgets = 0
local function count(inside)
  for _, widget in pairs(inside.windowList) do
    widgets = widgets + 1
    count(widget)
  end
end
count(Geyser)
return {
  widgets = widgets, columns = getColumnCount("main"), wrap = getWindowWrap("main"), focus = hasFocus(),
  fonts = { getAvailableFonts()["StickMUD"] or false, getAvailableFonts()["Grenze Gotisch"] or false,
    getAvailableFonts()["CommitMono"] or false },
}
