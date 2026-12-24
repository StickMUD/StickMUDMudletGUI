#!/usr/bin/env python3
"""A stand-in for StickMUD that plays a script to one Mudlet. run.sh starts it together with a Mudlet.

    game.py --script FILE [--port 4177] [--web 4178] [--out FOLDER] [--pid-file FILE]

It serves build/, agrees GMCP, offers the package with Client.GUI as the game does, waits until Mudlet has
installed it, and then plays the script, one line at a time. # starts a comment.

    gmcp <Message> <json>   sends a GMCP message
    text <line>             sends a line of game text
    wait <seconds>
    lua <file>              runs a file inside Mudlet (found beside the script) and prints what it returned
    shot <name>             takes a picture of the window: <name>.png in the --out folder
    gui <name>              offers build/<name>.mpackage and waits for it. As the script's first line it takes the
                            place of StickMUD.mpackage, so a script can start with 134 and then upgrade.

Everything Mudlet sends goes to sent.log. Ends with 1 if there was a Lua error, or a line could not be played.
"""
import argparse
import functools
import http.server
import json
import re
import socket
import subprocess
import sys
import tempfile
import threading
import time
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
BUILD = HERE.parent.parent / "build"
IAC, DO, WILL, SB, SE = 255, 253, 251, 250, 240
GMCP = 201
NAMES = {251: "WILL", 252: "WONT", 253: "DO", 254: "DONT"}


class Stop(Exception):
    """The script cannot go on."""


class Web(http.server.SimpleHTTPRequestHandler):
    """Serves build/. /134/StickMUD.mpackage is build/134.mpackage, as Mudlet names a package after its file."""

    def translate_path(self, path):
        named = re.fullmatch(r"/([\w.-]+)/StickMUD\.mpackage", path)
        return super().translate_path(f"/{named.group(1)}.mpackage" if named else path)

    def log_message(self, *args):
        pass


class Server(http.server.ThreadingHTTPServer):
    allow_reuse_address = True


class Game:
    def __init__(self, connection, options, work):
        self.connection = connection
        self.options = options
        self.log = open(options.out / "sent.log", "w", encoding="utf-8")
        self.agreed = threading.Event()
        self.failed = False
        self.work = work
        self.runs = 0
        threading.Thread(target=self.read, daemon=True).start()

    def note(self, text):
        self.log.write(f"{time.strftime('%H:%M:%S')} {text}\n")
        self.log.flush()

    def read(self):
        """Splits what Mudlet sends into telnet commands, GMCP messages and lines of text."""
        data = b""
        while True:
            try:
                new = self.connection.recv(65536)
            except OSError:
                return
            if not new:
                self.note("closed")
                return
            data = self.take(data + new)

    def take(self, data):
        while data:
            if data[0] != IAC:
                end = data.find(b"\n")
                at = data.find(bytes([IAC]))
                if at >= 0 and (end < 0 or at < end):
                    end = at - 1
                if end < 0:
                    return data
                self.note("text " + data[:end + 1].decode("utf-8", "replace").rstrip("\r\n"))
                data = data[end + 1:]
            elif len(data) < 2:
                return data
            elif data[1] == SB:
                end = data.find(bytes([IAC, SE]))
                if end < 0:
                    return data
                body = data[3:end]
                self.note("gmcp " + body.decode("utf-8", "replace") if data[2] == GMCP else f"option {data[2]} {body!r}")
                data = data[end + 2:]
            elif data[1] in NAMES:
                if len(data) < 3:
                    return data
                self.note(f"{NAMES[data[1]]} {data[2]}")
                if data[1] == DO and data[2] == GMCP:
                    self.agreed.set()
                data = data[3:]
            else:
                data = data[2:]
        return data

    def send_gmcp(self, message, body):
        self.connection.sendall(bytes([IAC, SB, GMCP]) + f"{message} {body}".encode() + bytes([IAC, SE]))

    def run_lua(self, file):
        self.runs += 1
        out = self.work / f"{self.runs}.json"
        self.send_gmcp("Test.Run", json.dumps({"file": str(file), "out": str(out)}))
        until = time.monotonic() + 15
        while not out.exists():
            if time.monotonic() > until:
                raise Stop("Mudlet did not answer within 15 seconds")
            time.sleep(0.05)
        answer = json.loads(out.read_text("utf-8"))
        for error in answer.pop("errors") or []:
            self.failed = True
            print("LUA ERROR:", error)
        return answer

    def offer(self, name):
        package = BUILD / f"{name}.mpackage"
        if not package.exists():
            raise Stop(f"there is no {package}: run tools/pack.py")
        with zipfile.ZipFile(package) as archive:
            version = re.search(r"^version = \[\[(.*)\]\]$", archive.read("config.lua").decode(), re.M).group(1)
        address = f"http://127.0.0.1:{self.options.web}/{name}/StickMUD.mpackage"
        self.send_gmcp("Client.GUI", json.dumps({"version": version, "url": address}))
        check = self.work / "installed.lua"
        check.write_text('return table.contains(getPackages(), "StickMUD") and getPackageInfo("StickMUD", "version")\n')
        until = time.monotonic() + 30
        while self.run_lua(check).get("result") != version:
            if time.monotonic() > until:
                raise Stop(f"Mudlet did not install version {version} within 30 seconds")
            time.sleep(0.25)

    def shot(self, name):
        if not self.options.pid_file:
            raise Stop("shot needs --pid-file")
        pid = self.options.pid_file.read_text().strip()
        window = subprocess.run(["swift", str(HERE / "window_id.swift"), pid], stdout=subprocess.PIPE, check=True, text=True)
        picture = self.options.out / f"{name}.png"
        subprocess.run(["screencapture", "-x", "-o", "-l", window.stdout.strip(), str(picture)], check=True)
        print(picture)

    def play(self, line):
        word, _, rest = line.partition(" ")
        rest = rest.strip()
        if word == "gmcp":
            message, _, body = rest.partition(" ")
            json.loads(body)
            self.send_gmcp(message, body)
        elif word == "text":
            self.connection.sendall(rest.encode() + b"\r\n")
        elif word == "wait":
            time.sleep(float(rest))
        elif word == "lua":
            file = self.options.script.parent / rest
            if not file.exists():
                raise Stop(f"there is no {file}")
            answer = self.run_lua(file)
            self.failed = self.failed or not answer["ok"]
            print(json.dumps(answer, separators=(",", ":"), ensure_ascii=False))
        elif word == "shot":
            self.shot(rest)
        elif word == "gui":
            self.offer(rest)
        else:
            raise Stop(f"\"{word}\" is not something a script can do")
        sys.stdout.flush()


def main():
    parser = argparse.ArgumentParser(description="A stand-in for StickMUD that plays a script to one Mudlet.")
    parser.add_argument("--script", type=Path, required=True)
    parser.add_argument("--port", type=int, default=4177)
    parser.add_argument("--web", type=int, default=4178)
    parser.add_argument("--out", type=Path, default=BUILD / "live")
    parser.add_argument("--pid-file", type=Path)
    options = parser.parse_args()
    options.script = options.script.resolve()
    options.out = options.out.resolve()
    options.out.mkdir(parents=True, exist_ok=True)
    lines = [line.strip() for line in options.script.read_text("utf-8").splitlines()]
    lines = [line for line in lines if line and not line.startswith("#")]

    web = Server(("127.0.0.1", options.web), functools.partial(Web, directory=str(BUILD)))
    threading.Thread(target=web.serve_forever, daemon=True).start()
    with socket.create_server(("127.0.0.1", options.port)) as listener:
        listener.settimeout(60)
        try:
            connection, _ = listener.accept()
        except TimeoutError:
            sys.exit("game.py: Mudlet did not connect within 60 seconds")
    work = tempfile.TemporaryDirectory()
    game = Game(connection, options, Path(work.name))
    line = "the start"
    try:
        connection.sendall(b"Welcome to the stand-in for StickMUD.\r\n" + bytes([IAC, WILL, GMCP]))
        if not game.agreed.wait(15):
            raise Stop("Mudlet did not agree to GMCP")
        if not lines or not lines[0].startswith("gui "):
            game.offer("StickMUD")
        for line in lines:
            game.play(line)
        line = "the end"
        game.run_lua("")
    except (Stop, OSError, ValueError, subprocess.CalledProcessError) as problem:
        sys.exit(f"game.py: at \"{line}\": {problem}")
    finally:
        connection.close()
        work.cleanup()
    sys.exit(1 if game.failed else 0)


if __name__ == "__main__":
    main()
