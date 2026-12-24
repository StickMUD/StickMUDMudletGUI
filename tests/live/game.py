#!/usr/bin/env python3
"""A stand-in for StickMUD that plays a script to one Mudlet. run.sh starts it together with a Mudlet.

    game.py --script FILE [--port 4177] [--web 4178] [--out FOLDER] [--pid-file FILE]

It serves build/, and the folder that LIVE_FILES names at /files/. It agrees GMCP, offers the package with Client.GUI
as the game does, waits until Mudlet has installed it, and then plays the script, one line at a time. # starts a
comment.

    gmcp <Message> <json>   sends a GMCP message. "now+90" in it becomes the time 90 seconds from now, as a number.
    answer <Message> <json> from now on answers that request of Mudlet with a Char.Items.List. Without json it no longer
                            does, as the game to a character who cannot see.
    text <line>             sends a line of game text
    wait <seconds>
    lua <file>              runs a file inside Mudlet (found beside the script) and prints what it returned
    do <code>               runs a line of Lua inside Mudlet and prints what it returned
    click <widget>          does what a click on one of the package's labels does, such as sm_panel_map_more
    press <x> <y>           clicks that point of the window with the mouse, counted from the corner of its title bar.
                            The real mouse stays where it is.
    type <words>            types into that Mudlet with the keyboard; \\n is Enter
    shot <name>             takes a picture of the window: <name>.png in the --out folder
    drop                    ends the connection
    back                    waits until Mudlet has connected again (a script calls reconnect() before the drop)
    gui <name>              offers build/<name>.mpackage and waits for it. In a script with this word StickMUD.mpackage is not
                            offered first, so it can start with 134 and then upgrade.
    hand                    installs build/StickMUD.mpackage as a player does with a file. Not offered first either.

Everything Mudlet sends goes to sent.log. Ends with 1 if there was a Lua error, or a line could not be played.
"""
import argparse
import functools
import http.server
import json
import os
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

    def do_GET(self):
        """A player of streamed video asks for parts of the file, which Python's own server does not answer."""
        part = re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
        file = Path(self.translate_path(self.path))
        if not (part and file.is_file()):
            super().do_GET()
            return
        data = file.read_bytes()
        first, last = int(part.group(1)), min(int(part.group(2) or len(data)), len(data) - 1)
        self.send_response(206)
        self.send_header("Content-Type", self.guess_type(str(file)))
        self.send_header("Content-Range", f"bytes {first}-{last}/{len(data)}")
        self.send_header("Content-Length", str(last - first + 1))
        self.end_headers()
        try:
            self.wfile.write(data[first:last + 1])
        except ConnectionError:
            pass

    def end_headers(self):
        self.send_header("Accept-Ranges", "bytes")
        super().end_headers()

    def translate_path(self, path):
        file = re.fullmatch(r"/files/([\w.-]+)", path)
        if file and os.environ.get("LIVE_FILES"):
            return str(Path(os.environ["LIVE_FILES"]) / file.group(1))
        named = re.fullmatch(r"/([\w.-]+)/StickMUD\.mpackage", path)
        return super().translate_path(f"/{named.group(1)}.mpackage" if named else path)

    def log_message(self, *args):
        pass


class Server(http.server.ThreadingHTTPServer):
    allow_reuse_address = True


class Game:
    def __init__(self, listener, options, work):
        self.listener = listener
        self.options = options
        self.log = open(options.out / "sent.log", "w", encoding="utf-8")
        self.failed = False
        self.work = work
        self.runs = 0
        self.answers = {}
        self.sending = threading.Lock()

    def welcome(self, wait):
        """Waits for Mudlet to connect and agrees GMCP with it."""
        self.listener.settimeout(wait)
        try:
            self.connection, _ = self.listener.accept()
        except TimeoutError:
            raise Stop(f"Mudlet did not connect within {wait} seconds") from None
        self.agreed = threading.Event()
        threading.Thread(target=self.read, args=(self.connection,), daemon=True).start()
        self.connection.sendall(b"Welcome to the stand-in for StickMUD.\r\n" + bytes([IAC, WILL, GMCP]))
        if not self.agreed.wait(15):
            raise Stop("Mudlet did not agree to GMCP")

    def note(self, text):
        self.log.write(f"{time.strftime('%H:%M:%S')} {text}\n")
        self.log.flush()

    def read(self, connection):
        """Splits what Mudlet sends into telnet commands, GMCP messages and lines of text."""
        data = b""
        while True:
            try:
                new = connection.recv(65536)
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
                answer = self.answers.get(body.decode("utf-8", "replace"))
                if answer:
                    self.send_gmcp("Char.Items.List", answer)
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
        with self.sending:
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

    def show_lua(self, file):
        answer = self.run_lua(file)
        self.failed = self.failed or not answer["ok"]
        print(json.dumps(answer, separators=(",", ":"), ensure_ascii=False))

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

    def pid(self):
        if not self.options.pid_file:
            raise Stop("pictures and clicks need --pid-file")
        return self.options.pid_file.read_text().strip()

    def shot(self, name):
        window = subprocess.run(["swift", str(HERE / "window_id.swift"), self.pid()], stdout=subprocess.PIPE, check=True, text=True)
        picture = self.options.out / f"{name}.png"
        subprocess.run(["screencapture", "-x", "-o", "-l", window.stdout.strip(), str(picture)], check=True)
        print(picture)

    def play(self, line):
        word, _, rest = line.partition(" ")
        rest = rest.strip()
        if word == "gmcp":
            message, _, body = rest.partition(" ")
            body = re.sub(r'"now([+-]\d+)"', lambda found: str(int(time.time()) + int(found.group(1))), body)
            json.loads(body)
            self.send_gmcp(message, body)
        elif word == "answer":
            message, _, body = rest.partition(" ")
            if body:
                json.loads(body)
            self.answers[message] = body
        elif word == "text":
            self.connection.sendall(rest.encode() + b"\r\n")
        elif word == "wait":
            time.sleep(float(rest))
        elif word == "lua":
            file = self.options.script.parent / rest
            if not file.exists():
                raise Stop(f"there is no {file}")
            self.show_lua(file)
        elif word in ("do", "click"):
            file = self.work / "line.lua"
            file.write_text((rest if word == "do" else f'return liveClick("{rest}")') + "\n", "utf-8")
            self.show_lua(file)
        elif word == "press":
            subprocess.run(["swift", str(HERE / "press.swift"), self.pid(), *rest.split()], check=True)
        elif word == "type":
            subprocess.run(["swift", str(HERE / "type.swift"), self.pid(), rest.replace("\\n", "\n")], check=True)
        elif word == "shot":
            self.shot(rest)
        elif word == "drop":
            self.connection.shutdown(socket.SHUT_RDWR)
            self.connection.close()
        elif word == "back":
            self.welcome(20)
        elif word == "hand":
            file = self.work / "line.lua"
            file.write_text(f'return installPackage("{BUILD / "StickMUD.mpackage"}")\n', "utf-8")
            self.show_lua(file)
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
    work = tempfile.TemporaryDirectory()
    listener = socket.create_server(("127.0.0.1", options.port))
    game = Game(listener, options, Path(work.name))
    line = "the start"
    try:
        game.welcome(60)
        if not any(line == "hand" or line.startswith("gui ") for line in lines):
            game.offer("StickMUD")
        for line in lines:
            game.play(line)
        line = "the end"
        game.run_lua("")
    except (Stop, OSError, ValueError, subprocess.CalledProcessError) as problem:
        sys.exit(f"game.py: at \"{line}\": {problem}")
    finally:
        listener.close()
        work.cleanup()
    sys.exit(1 if game.failed else 0)


if __name__ == "__main__":
    main()
