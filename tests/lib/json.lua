-- A small JSON reader and writer, so the tests need nothing but Lua itself.
local json = {}

-- What Mudlet's yajl.null is: not a table, and true.
json.null = newproxy()

local escapes = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

local function utf8Char(code)
  if code < 0x80 then
    return string.char(code)
  elseif code < 0x800 then
    return string.char(0xC0 + math.floor(code / 0x40), 0x80 + code % 0x40)
  elseif code < 0x10000 then
    return string.char(0xE0 + math.floor(code / 0x1000), 0x80 + math.floor(code / 0x40) % 0x40, 0x80 + code % 0x40)
  end
  return string.char(0xF0 + math.floor(code / 0x40000), 0x80 + math.floor(code / 0x1000) % 0x40,
    0x80 + math.floor(code / 0x40) % 0x40, 0x80 + code % 0x40)
end

-- Without null, a null in the text is nil.
function json.decode(text, null)
  local at = 1
  local value

  local function fail(what)
    local _, line = text:sub(1, at):gsub("\n", "")
    error(string.format("JSON: %s on line %d", what, line + 1), 0)
  end

  local function skip()
    at = text:find("[^ \t\r\n]", at) or #text + 1
    return text:sub(at, at)
  end

  local function expect(char)
    if skip() ~= char then
      fail("expected '" .. char .. "'")
    end
    at = at + 1
  end

  local function readString()
    expect('"')
    local parts = {}
    while true do
      local stop = text:find('["\\]', at) or fail("unfinished string")
      parts[#parts + 1] = text:sub(at, stop - 1)
      if parts[#parts]:find("[%z\1-\31]") then
        fail("a control character that is not escaped")
      end
      at = stop + 1
      if text:sub(stop, stop) == '"' then
        return table.concat(parts)
      end
      local escape = text:sub(at, at)
      at = at + 1
      if escape == "u" then
        local code = tonumber(text:sub(at, at + 3), 16) or fail("bad \\u escape")
        at = at + 4
        if code >= 0xD800 and code < 0xDC00 then
          local low = tonumber(text:match("^\\u(%x%x%x%x)", at) or fail("half a surrogate pair"), 16)
          code = 0x10000 + (code - 0xD800) * 0x400 + low - 0xDC00
          at = at + 6
        end
        parts[#parts + 1] = utf8Char(code)
      else
        parts[#parts + 1] = escapes[escape] or fail("bad escape")
      end
    end
  end

  local function readList()
    local list = {}
    expect("[")
    if skip() == "]" then
      at = at + 1
      return list
    end
    while true do
      list[#list + 1] = value()
      if skip() == "]" then
        at = at + 1
        return list
      end
      expect(",")
    end
  end

  local function readObject()
    local object = {}
    expect("{")
    if skip() == "}" then
      at = at + 1
      return object
    end
    while true do
      skip()
      local key = readString()
      expect(":")
      object[key] = value()
      if skip() == "}" then
        at = at + 1
        return object
      end
      expect(",")
    end
  end

  function value()
    local first = skip()
    if first == "{" then
      return readObject()
    elseif first == "[" then
      return readList()
    elseif first == '"' then
      return readString()
    end
    local word = text:match("^[%w%+%-%.]+", at) or fail("expected a value")
    at = at + #word
    if word == "true" then
      return true
    elseif word == "false" then
      return false
    elseif word == "null" then
      return null
    end
    return tonumber(word) or fail("expected a value")
  end

  local result = value()
  if skip() ~= "" then
    fail("text after the end")
  end
  return result
end

local function quote(text)
  return '"' .. text:gsub('[%z\1-\31\127"\\]', function(char)
    return ({ ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" })[char]
      or string.format("\\u%04x", char:byte())
  end) .. '"'
end

-- Keys are sorted so that a test can compare the text.
function json.encode(value)
  local kind = type(value)
  if value == json.null then
    return "null"
  elseif kind == "string" then
    return quote(value)
  elseif kind == "number" then
    return string.format("%.14g", value)
  elseif kind == "boolean" then
    return tostring(value)
  elseif kind ~= "table" then
    error("JSON: cannot write a " .. kind, 2)
  end
  local parts = {}
  if #value > 0 or next(value) == nil then
    for i, item in ipairs(value) do
      parts[i] = json.encode(item)
    end
    return "[" .. table.concat(parts, ",") .. "]"
  end
  local keys = {}
  for key in pairs(value) do
    keys[#keys + 1] = tostring(key)
  end
  table.sort(keys)
  for i, key in ipairs(keys) do
    local item = value[key]
    if item == nil then
      item = value[tonumber(key)]
    end
    parts[i] = quote(key) .. ":" .. json.encode(item)
  end
  return "{" .. table.concat(parts, ",") .. "}"
end

return json
