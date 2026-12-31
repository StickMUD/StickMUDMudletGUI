-- What the pictures of supporters' looks measure and which colors they have. The MudForge interface takes this file as
-- it is, so there is nothing in it but data. tools/theme_art.py and tools/flair_art.py draw the pictures.
StickMUD.lookData = {
  -- An edge may end after any whole "step", in points. A sweep goes "across" or "up". "light" is the color of the light
  -- that goes over a name in the theme's colors, as gold or ink would not show on some of them. A name goes through its
  -- "colors" from its first letter to its last.
  themes = {
    wildfire = { title = "Wildfire", step = 12, sweep = "across", light = "ink", colors = {
      night = { "#ffd35c", "#ff9b3d", "#ff7d4a", "#ff6f5e" },
      day = { "#865000", "#a03e00", "#b12712", "#7a1408" } } },
    riptide = { title = "Riptide", step = 20, sweep = "up", light = "or", colors = {
      night = { "#d5f6ff", "#7fd0ee", "#58aee6", "#74a0f0" },
      day = { "#0c6387", "#165ea3", "#1a4fa0", "#123f6b" } } },
    wildwood = { title = "Wildwood", step = 20, sweep = "across", light = "water", colors = {
      night = { "#e6e98c", "#a7cf6b", "#74b85f", "#4fb37a" },
      day = { "#60600d", "#3f671a", "#28692e", "#1f4a24" } } },
    gale = { title = "Gale", step = 15, sweep = "across", light = "or", colors = {
      night = { "#ffffff", "#d3e4ee", "#9dbccd", "#81a0b5" },
      day = { "#446070", "#3a5a70", "#2e4a60", "#1f3346" } } },
    starfall = { title = "Starfall", step = 15, sweep = "across", light = "earth", colors = {
      night = { "#f6e3a0", "#d8a6ea", "#b289e4", "#8397ed" },
      day = { "#79570e", "#8b399f", "#6a3cc0", "#2f46b8" } } },
    winter = { title = "Deep Winter", step = 15, sweep = "across", light = "or", colors = {
      night = { "#ffffff", "#c9f1fb", "#8ed3ea", "#5aa6cf" },
      day = { "#0f667c", "#156384", "#1c5390", "#23407f" } } },
    warlord = { title = "Warlord", step = 15, sweep = "across", light = "fire", colors = {
      night = { "#f3f5f7", "#c3cbd3", "#dfb250", "#c99229" },
      day = { "#4f5b68", "#343d47", "#79570e", "#5e4208" } } },
    bones = { title = "Old Bones", step = 15, sweep = "across", light = "spirit", colors = {
      night = { "#f6efda", "#d8cba6", "#ae9d72", "#e0826c" },
      day = { "#685c37", "#5e5230", "#40371f", "#8e2f20" } } },
    clockwork = { title = "Clockwork", step = 20, sweep = "across", light = "spirit", colors = {
      night = { "#f7dd8c", "#dca04a", "#d08d57", "#6fb0a4" },
      day = { "#79570e", "#904a17", "#6e3c14", "#1d685d" } } },
    harlequin = { title = "Harlequin", step = 20, sweep = "across", light = "spirit", colors = {
      night = { "#f3c64d", "#ef7f4d", "#ec86a8", "#5cc4b8" },
      day = { "#79570e", "#9b4112", "#ab2759", "#116863" } } },
  },
  -- "sight" is which part of a scene shows of what is too high for the card: 0 is the top, 1 the bottom. "at" is a
  -- point of the scene, and how much of the picture that moves there is left of it and below it on the card. The scene
  -- grows with the card and that picture does not. Then how far down the scene has to be in sight for it.
  scenes = {
    fire = { sight = 0.15, at = { 503, 72, 150, 40, 0 } },
    water = { sight = 0.5, at = { 525, 331, 72, 18, 377 } },
    earth = { sight = 0.1, at = { 620, 112, 6, 4, 0 } },
    wind = { sight = 0.1, at = { 640, 110, 84, 24, 0 } },
    spirit = { sight = 0.4, at = { 591, 229, 68, 14, 270 } },
  },
  sizes = {
    -- The tiles of an edge are "length" long along the card and "top", "bottom" or "side" across. The corners lie over
    -- the ends, and reach "corner" along them.
    edge = { length = 120, top = 65, bottom = 42, side = 50, corner = 40 },
    -- "line" is where the card's edge lies in a crest.
    crest = { width = 320, height = 150, line = 125 },
    sparks = { width = 368, height = 590, seconds = 2.32 },
    -- The pixels along a sweep's way. A quarter of them lies over the card: the quarter goes from the far end to the
    -- first ("across"), or from the first to the last ("up").
    sweep = { across = 736, up = 592 },
    scene = { width = 860, height = 422 },
  },
}
