StickMUD.support = StickMUD.support or {}

local panels, parts, state, support = StickMUD.panels, StickMUD.parts, StickMUD.state, StickMUD.support

support.address = "https://www.patreon.com/stickmud"
support.tiers = {
  { name = "Exceptional", adds = "A gold name, and a heart beside it." },
  { name = "Phenomenal", adds = "A banner on your row in the player list." },
  { name = "Extraordinary", adds = "A frame around your portrait." },
  { name = "Well-renowned", adds = "Four more colors for your name, and a scene on your card." },
  { name = "Fabled", adds = "Movement on your card, and a light that goes over your name." },
  { name = "Legendary", adds = "A gold edge around your card." },
  { name = "Mythical", adds = "A living edge around your card, in one of ten themes." },
  { name = "Unearthly", adds = "A crest on your card, and a name in several colors." },
  { name = "God-like", adds = "A sweep across your card when it opens." },
}

-- The tiers, the lowest first.
function support.list()
  return state.flair and state.flair.tiers or support.tiers
end

local panel = { id = "support", title = "Support StickMUD", icon = "heart", topics = { "flair" } }

function support.open()
  openWebPage(support.address)
end

local function fill(form)
  -- A game without flair says nothing of it, and then there is nothing to tell of the tiers.
  local flair = state.flair
  if flair and flair.tier > 0 then
    form.words("thanks", string.format("Thank you for supporting StickMUD. Your tier is %s.",
      support.list()[flair.tier].name))
    form.gap(8)
  end
  form.words("why", "StickMUD is free, and has been since 1991. Patrons pay for the server and the work that keeps the "
    .. "world growing.")
  form.gap(8)
  form.buttons({ { id = "patreon", text = "Support on Patreon", tip = "Opens " .. support.address, main = true,
    onClick = support.open } })
  form.words("address", support.address, "dim")
  if not flair then
    return
  end
  form.gap(8)
  form.heading("tiers", "What each tier adds")
  for i, tier in ipairs(support.list()) do
    form.row("tier" .. i, tier.name, tier.adds, {})
  end
  form.words("include", "Each tier includes the ones before it. Flair changes how you look to others and nothing else. "
    .. "Edges move and sweeps play only with Movement set to “Moving” in “Your flair”.")
  form.gap(8)
  form.buttons({ { id = "flair", text = "Try it on", tip = "Open “Your flair”", onClick = function()
    panels.open("flair")
  end } })
end

function panel:build(box)
  self.form = parts.form(box, "form", { 0, 0, "100%", "100%" })
end

function panel:draw()
  self.form.draw(self.textSize, fill)
end

panels.register(panel)
