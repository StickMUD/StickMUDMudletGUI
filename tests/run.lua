-- Runs the logic tests: lua5.1 tests/run.lua [name ...], where "theme" means tests/test_theme.lua.
local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."
package.path = root .. "/tests/?.lua;" .. root .. "/tests/lib/?.lua;" .. package.path

local t = require("harness")

local names = {}
for i = 1, #arg do
  names[i] = arg[i]
end
if #names == 0 then
  local listing = io.popen('ls "' .. root .. '/tests"')
  for file in listing:lines() do
    names[#names + 1] = file:match("^test_(.+)%.lua$")
  end
  listing:close()
end

for _, name in ipairs(names) do
  t.runFile("tests/test_" .. name .. ".lua")
end

print(string.format("%d passed, %d failed", t.passed, t.failed))
os.exit(t.failed == 0 and t.passed > 0 and 0 or 1)
