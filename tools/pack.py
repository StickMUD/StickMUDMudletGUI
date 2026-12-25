#!/usr/bin/env python3
"""Builds the package without Java: the same tree muddler makes from mfile and src/.

    python3 tools/pack.py [-o FILE] [--ref GITREF]

--ref packs a commit in place of the working tree, so an older version can be built for an upgrade test. It needs -o,
or the old version would take the place of the one that is being worked on.
Releases are still built by muddler.
"""
import argparse
import io
import json
import subprocess
import sys
import tarfile
import tempfile
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

from check_package import check

REPO = Path(__file__).resolve().parent.parent
DEFAULT_OUTPUT = REPO / "build" / "StickMUD.mpackage"

NOT_USED = {"multiline": "no", "multilineDelta": "0", "matchall": "no", "filter": "no", "fireLength": "0",
            "highlight": "no", "highlightFG": "#ff0000", "highlightBG": "#ffff00", "command": ""}
PLURAL = {"Script": "scripts", "Alias": "aliases", "Trigger": "triggers"}
KNOWN = {"name", "isActive", "isFolder", "script"}
TRIGGER_FLAGS = ("isMultiline", "isPerlSlashGOption", "isColorizerTrigger", "isFilterTrigger", "isColorTrigger",
                 "isColorTriggerFg", "isColorTriggerBg")


def child(parent, tag, text=""):
    element = ET.SubElement(parent, tag)
    element.text = text
    return element


def check_keys(item, where, known):
    """An option this script does not write must stop the build, or the package would differ from muddler's."""
    for key, value in item.items():
        if key not in known and NOT_USED.get(key) != value:
            sys.exit(f"{where}: pack.py does not know \"{key}\": {json.dumps(value)}")


def script_parts(element, item, where):
    check_keys(item, where, KNOWN | {"eventHandlerList"})
    child(element, "packageName")
    handlers = child(element, "eventHandlerList")
    for event in item.get("eventHandlerList", []):
        child(handlers, "string", event)


def trigger_parts(element, item, where):
    check_keys(item, where, KNOWN | {"patterns"})
    for flag in TRIGGER_FLAGS:
        element.set(flag, "no")
    for tag, text in (("triggerType", "0"), ("conditonLineDelta", "0"), ("mStayOpen", "0"), ("mCommand", ""),
                      ("packageName", ""), ("mFgColor", "#ff0000"), ("mBgColor", "#ffff00"), ("mSoundFile", ""),
                      ("colorTriggerFgColor", "#000000"), ("colorTriggerBgColor", "#000000")):
        child(element, tag, text)
    patterns, properties = child(element, "regexCodeList"), child(element, "regexCodePropertyList")
    for pattern in item.get("patterns", []):
        if pattern["type"] != "regex":
            sys.exit(f"{where}: pack.py knows only patterns of the type regex, not {pattern['type']}")
        child(patterns, "string", pattern["pattern"])
        child(properties, "integer", "1")


def alias_parts(element, item, where):
    check_keys(item, where, KNOWN | {"regex", "command"})
    child(element, "command", item.get("command", ""))
    child(element, "packageName")
    child(element, "regex", item.get("regex", ""))


def add_items(parent, folder, kind, parts, tokens):
    """Adds what a folder's JSON file lists, in its order, then the folders it does not mention."""
    listing = folder / f"{PLURAL[kind]}.json"
    items = json.loads(listing.read_text("utf-8")) if listing.exists() else []
    listed = {item["name"].replace(" ", "_") for item in items if item.get("isFolder") == "yes"}
    for path in sorted(folder.iterdir()) if folder.exists() else []:
        if path.is_dir() and path.name.replace(" ", "_") not in listed:
            items.append({"name": path.name, "isFolder": "yes"})
    for item in items:
        is_folder = item.get("isFolder") == "yes"
        file_name = item["name"].replace(" ", "_")
        element = ET.SubElement(parent, kind + ("Group" if is_folder else ""),
                                isActive=item.get("isActive", "yes"), isFolder="yes" if is_folder else "no")
        child(element, "name", item["name"])
        source = folder / f"{file_name}.lua"
        script = source.read_text("utf-8") if source.exists() else item.get("script", "")
        if not script and not is_folder and kind == "Script":
            sys.exit(f"{listing}: there is no script {source.name}")
        for token, value in tokens.items():
            script = script.replace(token, value)
        child(element, "script", script)
        parts(element, item, f"{listing}: {item['name']}")
        if is_folder:
            inside = folder / item["name"]
            add_items(element, inside if inside.is_dir() else folder / file_name, kind, parts, tokens)


def build(root, output):
    about = json.loads((root / "mfile").read_text("utf-8"))
    tokens = {"__PKGNAME__": about["package"], "__VERSION__": about["version"]}
    package = ET.Element("MudletPackage", version="1.001")
    for kind, parts in (("Script", script_parts), ("Alias", alias_parts), ("Trigger", trigger_parts)):
        add_items(ET.SubElement(package, kind + "Package"), root / "src" / PLURAL[kind], kind, parts, tokens)
    xml = ('<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE MudletPackage>\n'
           + ET.tostring(package, encoding="unicode", short_empty_elements=False) + "\n")
    config = {"mpackage": about["package"], "author": about["author"], "title": about["title"],
              "description": about["description"], "version": about["version"], "mobile": "yes"}
    files = {about["package"] + ".xml": xml.encode("utf-8"),
             "config.lua": "".join(f"{key} = [[{value}]]\n" for key, value in config.items()).encode("utf-8")}
    resources = root / "src" / "resources"
    for path in sorted(resources.rglob("*")):
        if path.is_file() and path.name != ".DS_Store":
            files[path.relative_to(resources).as_posix()] = path.read_bytes()

    output.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
        for name, content in files.items():
            # A fixed date, so the same source always gives the same file.
            entry = zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0))
            entry.compress_type = zipfile.ZIP_DEFLATED
            entry.external_attr = 0o644 << 16
            archive.writestr(entry, content)
    check(output, root)
    print(f"{output} {output.stat().st_size} bytes")


def main():
    parser = argparse.ArgumentParser(description="Builds StickMUD.mpackage without Java.")
    parser.add_argument("-o", "--output", type=Path)
    parser.add_argument("--ref", help="pack this commit in place of the working tree")
    options = parser.parse_args()
    if not options.ref:
        build(REPO, (options.output or DEFAULT_OUTPUT).resolve())
        return
    if not options.output:
        parser.error("--ref needs -o FILE, such as -o build/134.mpackage")
    archive = subprocess.run(["git", "-C", str(REPO), "archive", options.ref, "mfile", "src"],
                             stdout=subprocess.PIPE, check=True).stdout
    with tempfile.TemporaryDirectory() as folder:
        with tarfile.open(fileobj=io.BytesIO(archive)) as tree:
            tree.extractall(folder, filter="data")
        build(Path(folder), options.output.resolve())


if __name__ == "__main__":
    main()
