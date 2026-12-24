#!/usr/bin/env python3
"""Makes the scratch profile for run.sh: profile.py HOME PORT day|night

LIVE_INI adds a line to Mudlet's own settings, such as toolBarVisibility=2.
"""
import os
import struct
import sys
from pathlib import Path
from xml.sax.saxutils import escape

HERE = Path(__file__).resolve().parent
COLORS = {"day": ("#202020", "#ffffff"), "night": ("#c0c0c0", "#000000")}
# Mudlet reads a missing one as "no".
SWITCHES = ("mEchoLuaErrors", "mEnableGMCP", "mEnableMSSP", "mEnableMSP", "mAcceptServerGUI", "mAcceptServerMedia",
            "mMapperUseAntiAlias", "mMapperStitchAreas", "mMapperShowRoomBorders", "mMapViewOnly", "mShowPanel",
            "printCommand", "enableOSC8Hyperlinks")
FONT = "Bitstream Vera Sans Mono,14,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0"


def data_stream_string(text):
    data = text.encode("utf-16-be")
    return struct.pack(">I", len(data)) + data


def main():
    home, port, look = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
    foreground, background = COLORS[look]
    config = home / ".config" / "mudlet"
    profile = config / "profiles" / "Test"
    (profile / "current").mkdir(parents=True)
    (config / "Mudlet.ini").write_text(
        "[General]\nfirstLaunchDate=2026-01-01T12:00:00Z\ninterfaceLanguage=en_US\n"
        "storePasswordsSecurely=false\nuiTourShown=true\n" + os.environ.get("LIVE_INI", "") + "\n")
    for name, value in (("url", "127.0.0.1"), ("port", port), ("autologin", "2")):
        (profile / name).write_bytes(data_stream_string(value))
    switches = " ".join(f'{name}="yes"' for name in SWITCHES)
    settings = {"name": "Test", "url": "127.0.0.1", "port": port, "borderTopHeight": 0, "borderBottomHeight": 0,
                "borderLeftWidth": 0, "borderRightWidth": 0, "wrapAt": 100, "mFgColor": foreground,
                "mDisplayFont": FONT, "mCommandLineFgColor": foreground, "mCommandLineBgColor": background,
                "mCommandLineFont": FONT, "mCommandSeparator": ";;", "commandLineMinimumHeight": 30}
    host = "".join(f"<{key}>{value}</{key}>" for key, value in settings.items())
    # Under this name Mudlet takes the profile for a new one, and adds its own packages as it does for a player.
    (profile / "current" / "Copied profile (settings only).xml").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE MudletPackage>\n<MudletPackage version="1.001">'
        f'<HostPackage><Host {switches} mRoomSize="0.5" mLineSize="10.0">{host}'
        f'<mBgColor alpha="255">{background}</mBgColor></Host></HostPackage>'
        '<ScriptPackage><Script isActive="yes" isFolder="no"><name>Probe</name><packageName></packageName>'
        f'<script>{escape((HERE / "probe.lua").read_text("utf-8"))}</script><eventHandlerList/></Script></ScriptPackage>'
        "</MudletPackage>\n", "utf-8")


if __name__ == "__main__":
    main()
