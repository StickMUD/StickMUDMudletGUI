-- What tools/check_package.py lets through to a release.
local t = require("harness")

local root = arg[0]:match("^(.*)[/\\]tests[/\\][^/\\]*$") or "."

-- Builds the package, changes its XML, and prints what the check then says. The arguments: the kind of an item, its name,
-- and what its script becomes, or adds when it begins with "+".
local program = [[
import contextlib, io, sys, tempfile, zipfile
import xml.etree.ElementTree as ET
from pathlib import Path
sys.path.insert(0, sys.argv[1] + "/tools")
sys.dont_write_bytecode = True
import check_package, pack
kind, name, script = sys.argv[2:5]
with tempfile.TemporaryDirectory() as folder:
    file = Path(folder) / "StickMUD.mpackage"
    with contextlib.redirect_stdout(io.StringIO()):
        pack.build(Path(sys.argv[1]).resolve(), file)
    files = check_package.read(file)
    package = ET.fromstring(files["StickMUD.xml"])
    for item in package.iter(kind):
        if item.findtext("name") == name:
            now = item.find("script")
            now.text = now.text + script[1:] if script[:1] == "+" else script
    files["StickMUD.xml"] = ET.tostring(package)
    with zipfile.ZipFile(file, "w") as archive:
        for path, content in files.items():
            archive.writestr(path, content)
    print("\n".join(check_package.problems(file)))
]]

local function check(kind, name, script)
  local file = os.tmpname()
  local out = assert(io.open(file, "w"))
  out:write(program)
  out:close()
  local answer = io.popen(string.format("python3 '%s' '%s' '%s' '%s' '%s' 2>&1", file, root, kind, name, script))
  local text = answer:read("*a")
  answer:close()
  os.remove(file)
  return (text:gsub("%s+$", ""))
end

t.test("a package as it is built passes the check", function()
  t.eq(check("none", "", ""), "")
end)

t.test("an item with nothing in it is not released, of whatever kind", function()
  for kind, name in pairs({ Script = "Core Bus", Alias = "GUI layout", Trigger = "More Prompt" }) do
    for _, script in ipairs({ "", " \n " }) do
      t.eq(check(kind, name, script), "StickMUD.xml has nothing in the " .. kind:lower() .. " " .. name)
    end
  end
end)

t.test("a place that the build should have filled in is not released", function()
  for _, token in ipairs({ "__VERSION__", "__PKGNAME__" }) do
    for kind, name in pairs({ Script = "App Main", Alias = "GUI layout", Trigger = "More Prompt" }) do
      t.eq(check(kind, name, "+ -- " .. token),
        "StickMUD.xml still has " .. token .. " in the " .. kind:lower() .. " " .. name)
    end
  end
end)
