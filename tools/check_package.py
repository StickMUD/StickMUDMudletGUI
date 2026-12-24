#!/usr/bin/env python3
"""Checks a built package before it is released. pack.py uses it too.

    python3 tools/check_package.py [--add-mobile] FILE

Without `mobile = [[yes]]` in config.lua a phone hides the whole interface. muddler 1.1.0 has no key for it in mfile, so
--add-mobile writes the line into the package when it is missing. Ends with 1, and says why, if anything is wrong.
"""
import argparse
import json
import re
import sys
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
MOST_BYTES = 8 * 1024 * 1024


def read(file):
    with zipfile.ZipFile(file) as archive:
        return {name: archive.read(name) for name in archive.namelist() if not name.endswith("/")}


def config_values(files):
    text = files.get("config.lua", b"").decode("utf-8")
    return re.findall(r"^(\w+) = \[\[(.*?)\]\]\s*$", text, re.MULTILINE | re.DOTALL)


def add_mobile(file):
    files = read(file)
    if "config.lua" not in files or any(key == "mobile" for key, _ in config_values(files)):
        return
    files["config.lua"] = files["config.lua"].rstrip() + b"\nmobile = [[yes]]\n"
    with zipfile.ZipFile(file, "w", zipfile.ZIP_DEFLATED) as archive:
        for name, content in files.items():
            archive.writestr(name, content)
    print(f"{file}: added mobile = [[yes]] to config.lua")


def problems(file, root=REPO):
    about = json.loads((root / "mfile").read_text("utf-8"))
    resources = root / "src" / "resources"
    wanted = {path.relative_to(resources).as_posix(): path.read_bytes() for path in resources.rglob("*")
              if path.is_file() and path.name != ".DS_Store"}
    files, found = read(file), []
    values = config_values(files)
    for key, value in (("mpackage", about["package"]), ("version", about["version"]), ("mobile", "yes")):
        has = [text for name, text in values if name == key]
        if has != [value]:
            found.append(f"config.lua should have {key} = [[{value}]] once, and has {has}")
    if about["package"] + ".xml" not in files:
        found.append(f"there is no {about['package']}.xml")
    for name, content in wanted.items():
        if files.get(name) != content:
            found.append(f"{name} is {'not as in src/resources' if name in files else 'missing'}")
    for name in files.keys() - wanted.keys() - {about["package"] + ".xml", "config.lua"}:
        # muddler keeps a package's icon in this folder.
        if not name.startswith(".mudlet/"):
            found.append(f"{name} does not belong in the package")
    size = file.stat().st_size
    if size > MOST_BYTES:
        found.append(f"{size} bytes are more than {MOST_BYTES}")
    return found


def check(file, root=REPO):
    found = problems(file, root)
    if found:
        sys.exit("\n".join(f"{file}: {problem}" for problem in found))


def main():
    parser = argparse.ArgumentParser(description="Checks a built package.")
    parser.add_argument("file", type=Path)
    parser.add_argument("--add-mobile", action="store_true", help="write mobile = [[yes]] when it is missing")
    options = parser.parse_args()
    if options.add_mobile:
        add_mobile(options.file)
    check(options.file)
    print(f"{options.file}: {len(read(options.file))} files, {options.file.stat().st_size} bytes, as it should be")


if __name__ == "__main__":
    main()
