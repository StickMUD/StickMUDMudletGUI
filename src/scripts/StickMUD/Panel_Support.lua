local panels, parts = StickMUD.panels, StickMUD.parts

local address = "https://www.patreon.com/stickmud"

local panel = { id = "support", title = "Support StickMUD", icon = "heart" }

local function fill(form)
  form.words("why", "StickMUD is free, and has been since 1991. Patrons pay for the server and the work that keeps the "
    .. "world growing.")
  form.gap(8)
  form.buttons({ { id = "patreon", text = "Support on Patreon", tip = "Opens " .. address, main = true,
    onClick = function() openWebPage(address) end } })
  form.words("address", address, "dim")
end

function panel:build(box)
  self.form = parts.form(box, "form", { 0, 0, "100%", "100%" })
end

function panel:draw()
  self.form.draw(self.textSize, fill)
end

panels.register(panel)
