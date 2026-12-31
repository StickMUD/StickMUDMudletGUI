local t = require("harness")
local json = require("json")

local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."

local function read(path)
  local file = assert(io.open(root .. "/" .. path, "rb"))
  local text = file:read("*a")
  file:close()
  return text
end

t.test("each feature says what it is and names a test that is there", function()
  local names = {}
  local listing = io.popen('ls "' .. root .. '/tests"')
  for file in listing:lines() do
    if file:find("^test_.+%.lua$") then
      for name in read("tests/" .. file):gmatch('t%.test%("([^"\n]*)",') do
        names[name] = true
      end
    end
  end
  listing:close()
  for id, one in pairs(json.decode(read("features.json"))) do
    t.ok(type(one.what) == "string" and one.what ~= "", id .. " does not say what it is")
    t.ok(names[one.test], id .. " names a test that is not there: " .. tostring(one.test))
  end
end)

t.test("each panel and each command belongs to one feature", function()
  t.mudlet()
  local wanted, got = { panels = {}, commands = {} }, { panels = {}, commands = {} }
  for id in pairs(StickMUD.panels.defs) do
    wanted.panels[id] = 1
  end
  for _, alias in ipairs(json.decode(read("src/aliases/aliases.json"))) do
    local command = alias.regex:match("^%^(gui %a+)")
    t.ok(command, alias.name .. " is no gui command")
    wanted.commands[command] = 1
  end
  for _, one in pairs(json.decode(read("features.json"))) do
    for kind, count in pairs(got) do
      for _, name in ipairs(one[kind] or {}) do
        count[name] = (count[name] or 0) + 1
      end
    end
  end
  t.eq(got, wanted)
end)
