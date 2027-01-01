local t = require("harness")
local json = require("json")

local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."

local function read(path)
  local file = assert(io.open(root .. "/" .. path, "rb"))
  local text = file:read("*a")
  file:close()
  return text
end

t.test("each feature says what it is and names the tests that keep it", function()
  local names = {}
  local listing = io.popen('ls "' .. root .. '/tests"')
  for file in listing:lines() do
    if file:find("^test_.+%.lua$") then
      for name in read("tests/" .. file):gmatch('\n%s*t%.test%("([^"\n]*)",') do
        names[name] = true
      end
    end
  end
  listing:close()
  for id, one in pairs(json.decode(read("features.json"))) do
    t.ok(type(one.what) == "string" and one.what ~= "", id .. " does not say what it is")
    t.ok(type(one.tests) == "table" and one.tests[1], id .. " names no test")
    for _, name in ipairs(one.tests) do
      t.ok(names[name], id .. " names a test that is not there: " .. name)
    end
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
