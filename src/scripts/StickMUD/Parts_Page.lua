-- The game's help pages: Markdown, of which this knows headings, bold, italics, code, lists and tables.
local parts = StickMUD.parts

local scrollBar, inset = 12, 14
-- A line this long was broken by its writer's editor, not on purpose.
local fullLine = 50

-- ---- Reading ----------------------------------------------------------------------------------------------------

local function trim(text)
  return text:match("^[ \t]*(.-)[ \t]*$")
end

-- The first of these that begins at a place of the text wins: { pattern, style }. One with a space behind it is only
-- a sign.
local marks = {
  { "^`([^`]+)`", "code" }, { "^%*%*%*([^ *][^*]*)%*%*%*", "bi" }, { "^%*%*([^ *].-)%*%*", "b" },
  { "^%*([^ *][^*]*)%*", "i" }, { "^~~([^ ~].-)~~" },
}

-- Splits a line's text into the pieces that parts.wrap takes. The pages it names are added to links.
local function pieces(text, links)
  local made, plain, at = {}, "", 1
  -- The game's color codes, and bold with nothing in it.
  text = text:gsub("%%%^[%u_]*%%%^", ""):gsub("%*%*%*%*+", "")
  local function add(words, style)
    if words ~= "" then
      made[#made + 1] = { text = words, style = style }
    end
  end
  while at <= #text do
    local sign = text:find("[!{`*~]", at) or #text + 1
    plain = plain .. text:sub(at, sign - 1)
    at = sign
    local rest = text:sub(at)
    local first, last, words, style = rest:find("^!!([^!]+)!!")
    if first then
      links[#links + 1] = words
    else
      local command
      first, last, words, command = rest:find("^{{([^;}]+);([^;}]*)[^}]*}}")
      links[#links + 1] = command and command:match("^help guild (.+)$")
    end
    for _, mark in ipairs(first and {} or marks) do
      first, last, words = rest:find(mark[1])
      if first then
        style = mark[2]
        break
      end
    end
    if first then
      add(plain)
      add(words, style)
      plain, at = "", at + last
    else
      plain, at = plain .. rest:sub(1, 1), at + 1
    end
  end
  add(plain)
  return made
end

local function cells(line)
  local made = {}
  for cell in (line:gsub("^|", ""):gsub("|$", "") .. "|"):gmatch("([^|]*)|") do
    made[#made + 1] = trim(cell)
  end
  return made
end

-- Blocks { kind = "heading", "text", "code" or "rule", pieces =, depth =, mark = } and the pages that the text names.
local function read(text)
  local blocks, links = {}, {}
  local code, head, open, before = false, nil, nil, nil

  local function block(kind, words, more)
    local made = more or {}
    made.kind, made.pieces = kind, words and pieces(words, links)
    blocks[#blocks + 1] = made
    return made
  end
  -- A line that goes on with the block before it, in a line of its own or not.
  local function continue(words, newLine)
    table.insert(open.pieces, { text = newLine and "\n" or " " })
    for _, piece in ipairs(pieces(words, links)) do
      table.insert(open.pieces, piece)
    end
  end

  local function row(line)
    local values = cells(line)
    if not head then
      head = values
    elseif line:find("[^|:%- \t]") then
      head.used = true
      local made = block("text", "", { depth = 0 })
      for i, value in ipairs(values) do
        if value ~= "" then
          open = made
          local word = head[i] and head[i] ~= "" and "**" .. head[i]:gsub("[*`]", "") .. ":** " or ""
          if made.pieces[1] then
            continue(word .. value, true)
          else
            made.pieces = pieces(word .. value, links)
          end
        end
      end
    end
  end

  -- A heading that no row came to is a row itself.
  local function endTable()
    if head and not head.used then
      block("text", table.concat(head, " "), { depth = 0 })
    end
    head = nil
  end

  for line in (text:gsub("\r", "") .. "\n\n"):gmatch("(.-)\n") do
    local words = trim(line)
    if head and not words:find("^|") then
      endTable()
    end
    if words:find("^```") then
      code, open = not code, nil
    elseif code then
      if open then
        table.insert(open.lines, line)
      else
        open = block("code")
        open.lines = { line }
      end
    elseif words == "" then
      open = nil
    elseif words:find("^|") then
      row(words)
      open = nil
    elseif words:find("^#+ ") then
      open = nil
      block("heading", words:match("^#+ +(.-) *#*$"), { level = #words:match("^#+") })
    elseif words:find("^[-=_~*][-=_~*]+$") and #words > 2 and words == words:sub(1, 1):rep(#words) then
      if open and not open.mark and words:find("^[-=]") then
        open.kind, open.level = "heading", 2
      else
        block("rule")
      end
      open = nil
    else
      local space, mark, item = line:match("^([ \t]*)([-*+]) +(.+)$")
      if not mark then
        space, mark, item = line:match("^([ \t]*)(%d+[.)]) +(.+)$")
      end
      local quote = words:match("^> ?(.*)$")
      if item then
        open = block("text", item, { depth = math.floor(#space / 2) + 1, mark = mark:find("%d") and mark or "•" })
      elseif quote then
        open = block("text", quote, { depth = 1 })
      elseif open then
        local full = open.mark or #trim(before) + 1 + #words:match("^%S+") >= fullLine
        continue(words, not full or words:find("^[%a ]+ : ") ~= nil)
      else
        open = block("text", words, { depth = 0 })
      end
    end
    before = line
  end
  return blocks, links
end

-- ---- Showing ----------------------------------------------------------------------------------------------------

-- A page that scrolls. options: id, size. set(text) shows it from its top and returns the pages that it names, as it
-- writes them; wait(words) shows a sentence instead; more(title, list) adds buttons { text =, onClick = } to its end.
function parts.page(parent, box, options)
  local page = parts.scroll(parent, options.id or "page", box)
  page.size = options.size
  local labels, used = {}, {}
  local blocks, waiting, extra = {}, nil, nil

  -- It keeps the content from ever being empty: Mudlet would then leave the box as high, and as far down, as it was.
  parts.label(page, "top", { 0, 0, 1, 1 }, "text")

  local function hideRest()
    for id, label in pairs(labels) do
      parts.shown(label, used[id] == true)
    end
  end

  -- A label is taken again for the same place on the next page. Without a height it is as high as its text.
  local function put(id, kind, html, x, y, w, size, high, detail)
    local label = labels[id]
    if not label then
      label = parts.label(page, id, { 0, 0, 10, 10 }, kind, detail)
      labels[id] = label
    end
    used[id] = true
    high = high or select(2, parts.width(html, size, kind))
    parts.style(label, kind, detail)
    parts.shown(label, true)
    parts.place(label, x, y, w, high)
    parts.write(label, html, size)
    return y + high, label
  end

  -- Spaces at the start or within a line of code have a meaning, as long as it fits.
  local function codeLines(lines, room, size)
    local made = {}
    for _, line in ipairs(lines) do
      line = line:gsub("[ \t]+$", "")
      local kept = { { text = line:gsub(" ", "\194\160"), style = "code" } }
      local html, count = parts.wrap(kept, room, size)
      if count > 1 then
        html = parts.wrap({ { text = line, style = "code" } }, room, size)
      end
      made[#made + 1] = html
    end
    return table.concat(made, "<br>")
  end

  function page.fit()
    used = {}
    local size = page.size or 14
    local w = page:get_width() - inset - scrollBar - 2
    local step = math.floor(size * 1.3)
    local y = 10
    if waiting then
      y = put("empty", "dim", (parts.wrap(waiting, w, size)), inset, y, w, size)
    end
    for i, block in ipairs(blocks) do
      local id = "block" .. i
      if block.kind == "heading" then
        local big = math.floor(size * (block.level == 1 and 1.7 or 1.35))
        y = put(id, "heading", (parts.wrap(block.pieces, w, big, "heading")), inset, y + (i > 1 and 6 or 0), w, big) + 4
      elseif block.kind == "rule" then
        y = put(id, "block", "", inset, y + 4, w, size, 1, "line") + 10
      elseif block.kind == "code" then
        y = put(id, "text", codeLines(block.lines, w - step, size), inset + step, y, w - step, size) + 10
      else
        local x = block.depth * step
        if block.mark then
          put("mark" .. i, "text", parts.escape(block.mark), inset + x - step, y, step, size)
        end
        local tight = block.mark and blocks[i + 1] and blocks[i + 1].mark
        y = put(id, "text", (parts.wrap(block.pieces, w - x, size)), inset + x, y, w - x, size) + (tight and 4 or 10)
      end
    end
    if extra then
      local big = math.floor(size * 1.35)
      y = put("more", "heading", parts.escape(extra.title), inset, y + 6, w, big) + 4
      for i, one in ipairs(extra.list) do
        local text = parts.escape(parts.shorten(one.text, w - 20, size))
        local label
        y, label = put("link" .. i, "row_link", text, inset, y, w, size, math.floor(size * 2.3))
        parts.tip(label, nil, one.text)
        parts.click(label, function(which)
          if which == "LeftButton" then
            one.onClick()
          end
        end)
      end
    end
    hideRest()
  end

  -- With the old page's labels gone the box is at its top again.
  local function show(text)
    local links = {}
    blocks, waiting, extra, used = {}, nil, nil, {}
    hideRest()
    if text then
      blocks, links = read(text)
    end
    return links
  end

  function page.set(text)
    local links = show(text)
    page.fit()
    return links
  end

  function page.wait(words)
    show()
    waiting = words
    page.fit()
  end

  function page.more(title, list)
    extra = list[1] and { title = title, list = list }
    page.fit()
  end
  return page
end
