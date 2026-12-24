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
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
MOST_BYTES = 8 * 1024 * 1024
# The build puts the package's name and version in their place.
TOKENS = ("__PKGNAME__", "__VERSION__")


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


def source_of(item, folder, about):
    """The text and the patterns of an item in a package by muddler, which only fills in the tokens (and ends lines with
    LF, as read_text does)."""
    file = folder / (item["name"].replace(" ", "_") + ".lua")
    text = item.get("script") or (file.read_text("utf-8") if file.exists() else "")
    text = text.replace("__PKGNAME__", about["package"]).replace("__VERSION__", about["version"])
    return text, [pattern["pattern"] for pattern in item.get("patterns", [])] or [item.get("regex", "")]


def xml_problems(text, root, about):
    try:
        package = ET.fromstring(text)
    except ET.ParseError as error:
        return [f"cannot be read: {error}"]
    found = []
    for kind, folder in (("Script", "scripts"), ("Alias", "aliases"), ("Trigger", "triggers")):
        items = [(item.findtext("name"), item.findtext("script") or "",
                  [pattern.text or "" for pattern in item.findall("regexCodeList/string") + item.findall("regex")] or [""])
                 for item in package.iter(kind)]
        has, wanted, sources = [name for name, _, _ in items], [], {}
        # muddler keeps the order inside a folder, but not that of the folders among each other.
        for file in (root / "src" / folder).rglob(folder + ".json"):
            listed = []
            for item in json.loads(file.read_text("utf-8")):
                if item.get("isFolder") != "yes":
                    listed.append(item["name"])
                    sources.setdefault(item["name"], []).append(source_of(item, file.parent, about))
            wanted += listed
            found += [f"has no {kind.lower()} {name}" for name in listed if name not in has]
            if [name for name in has if name in listed] != [name for name in listed if name in has]:
                found.append(f"has its {folder} in another order than {file.relative_to(root)}, or one twice")
        found += [f"has the {kind.lower()} {name}, which is not in src/{folder}" for name in has if name not in wanted]
        for name, script, patterns in items:
            item, tokens = f"{kind.lower()} {name}", [token for token in TOKENS if token in script]
            texts, lists = zip(*sources.get(name, [(script, patterns)]))
            found += [f"still has {token} in the {item}" for token in tokens]
            if not script.strip():
                found.append(f"has nothing in the {item}")
            elif not tokens and script not in texts:
                found.append(f"has another text in the {item} than its source")
            if patterns not in lists:
                found.append(f"has another pattern in the {item} than its source")
    return found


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
    xml = about["package"] + ".xml"
    if xml in files:
        found += [f"{xml} {problem}" for problem in xml_problems(files[xml], root, about)]
    else:
        found.append(f"there is no {xml}")
    for name, content in wanted.items():
        if files.get(name) != content:
            found.append(f"{name} is {'not as in src/resources' if name in files else 'missing'}")
    for name in files.keys() - wanted.keys() - {xml, "config.lua"}:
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
