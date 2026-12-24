local w, h = getMainWindowSize()
return {
  ver = getMudletVersion("string"), w = w, h = h, gui = getPackageInfo("StickMUD", "version"),
  hp = gmcp.Char.Vitals.hp, global = type(StickMUD),
}
