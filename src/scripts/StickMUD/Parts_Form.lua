local parts = StickMUD.parts

-- At the right there is room for the scroll bar.
local inset, right, between = 14, 20, 6

-- A page of settings, from the top down: what fill(form) asks for in each drawing gets its place, and the rest is
-- hidden. Everything has an id of its own on the page.
function parts.form(parent, id, box)
  local form = parts.container(parent.name .. "_" .. id, parent, box)
  local page, sheet, size, y, across, least

  local function buttonHigh()
    return math.max(math.floor(size * 1.9) + 2, least or 0)
  end

  local function buttonWide(text, main)
    local html = parts.escape(text)
    return parts.width(main and "<b>" .. html .. "</b>" or html, size) + 24
      + (main and parts.notchWidth(buttonHigh()) or 0)
  end

  local function put(what, x, w)
    local button = sheet.take(what.id, function()
      return parts.button(page, { x, y, w, 10 }, { id = what.id, text = what.text, tip = what.tip, main = what.main,
        size = size, surface = "field", onClick = what.onClick })
    end)
    parts.place(button, x, y, w, buttonHigh())
  end

  function form.gap(high)
    y = y + high
  end

  function form.heading(name, text)
    local high = math.floor(size * 2.2)
    sheet.label(name, "heading", inset, y, across, high, parts.escape(text), math.floor(size * 1.35))
    y = y + high
  end

  -- Plain text in as many lines as it needs. The kind is that of a label: "text" or "dim".
  function form.words(name, text, kind, wide)
    local html, lines = parts.wrap(text, wide or across, size)
    local high = math.ceil(lines * size * 1.5)
    sheet.label(name, kind or "text", inset, y, wide or across, high, html, size)
    y = y + high + 4
  end

  -- Buttons side by side, and on the next line when there is no more room. A button: id, text, tip, main, onClick.
  function form.buttons(list)
    local x = inset
    for _, what in ipairs(list) do
      local wide = math.min(buttonWide(what.text, what.main), across)
      if x > inset and x + wide > inset + across then
        x, y = inset, y + buttonHigh() + between
      end
      put(what, x, wide)
      x = x + wide + between
    end
    y = y + buttonHigh() + between
  end

  -- A title with buttons at its right, or below it when they do not fit there, and a note under the title.
  function form.row(name, title, note, list)
    local all = -between
    for _, what in ipairs(list) do
      all = all + buttonWide(what.text) + between
    end
    local room = across - all - 10
    local top, high = y, buttonHigh()
    local beside = parts.width("<b>" .. parts.escape(title) .. "</b>", size) <= room
    sheet.label(name, "text", inset, y, beside and room or across, high,
      "<b>" .. parts.escape(parts.shorten(title, beside and room or across, size, "text", true)) .. "</b>", size)
    y = y + high
    if note then
      form.words(name .. "_note", note, "dim", beside and room or across)
    end
    if beside then
      local x, below = inset + across - all, y
      y = top
      for _, what in ipairs(list) do
        put(what, x, buttonWide(what.text))
        x = x + buttonWide(what.text) + between
      end
      y = math.max(below, top + high)
    else
      form.buttons(list)
    end
    y = y + 8
  end

  -- A title over one choice of a few, in as many lines of choices as they need. An option: id, text.
  function form.choice(name, title, options, value, onChange)
    local widest = 0
    for _, option in ipairs(options) do
      widest = math.max(widest, parts.width("<b>" .. parts.escape(option.text) .. "</b>", size) + 14)
    end
    local count = #options
    while count > 1 and widest * count > across do
      count = math.ceil(count / 2)
    end
    form.words(name, title)
    for first = 1, #options, count do
      local own = string.format("%s_%d_%d", name, count, first)
      local some = { unpack(options, first, math.min(first + count - 1, #options)) }
      local switch = sheet.take(own, function()
        return parts.switch(page, { inset, y, 10, 10 }, { id = own, name = title, options = some, size = size,
          onChange = onChange })
      end)
      parts.place(switch, inset, y, math.floor(across * #some / count), buttonHigh())
      switch.set(value)
      y = y + buttonHigh() + (first + count > #options and between or -1)
    end
  end

  -- One line with a switch at its right: a title and two options.
  function form.switch(name, title, options, value, onChange)
    local wide = 0
    for _, option in ipairs(options) do
      wide = math.max(wide, parts.width("<b>" .. parts.escape(option.text) .. "</b>", size) + 20)
    end
    wide = wide * #options
    local room = across - wide - 10
    local html, lines = parts.wrap(title, room, size)
    local high = math.max(math.ceil(lines * size * 1.5), buttonHigh())
    sheet.label(name, "text", inset, y, room, high, html, size)
    local switch = sheet.take(name .. "_switch", function()
      return parts.switch(page, { inset, y, 10, 10 }, { id = name .. "_switch", name = title, options = options,
        size = size, onChange = onChange })
    end)
    parts.place(switch, inset + across - wide, y + math.floor((high - buttonHigh()) / 2), wide, buttonHigh())
    switch.set(value)
    y = y + high + between
  end

  -- For what only one page has: draw(sheet, page, x, y, wide) puts it there and gives its height.
  function form.own(draw)
    y = y + draw(sheet, page, inset, y, across)
  end

  -- leastHigh is for a page that a finger has to use.
  function form.draw(textSize, fill, leastHigh)
    least = leastHigh
    -- Buttons and switches keep the text size they were made with.
    if size ~= textSize then
      if page then
        -- What is hidden gives the keyboard back, what is deleted takes it along.
        page:hide()
        page:delete()
      end
      size, page = textSize, parts.scroll(form, "page", { 0, 0, "100%", "100%" })
      sheet = parts.sheet(page)
    end
    across, y = form:get_width() - inset - right, 10
    fill(form)
    sheet.finish()
  end

  return form
end
