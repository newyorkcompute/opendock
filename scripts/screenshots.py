#!/usr/bin/env python3
"""Takes screenshots of the real app for the README.

    scripts/screenshots.py [--app build/OpenDock.app] [--out build/screenshots]

Starts the app with sample layouts over a plain backdrop and captures the strip of the screen
the dock is in: stills of each layout, and frames of the pointer moving along the dock for
the magnification GIF. Running the CI workflow by hand keeps the pictures as an artifact; run
this on a Mac with a Retina display for pictures sharp enough to publish.

The app gets a temporary home folder and the layouts use no calendars, reminders, or
location, so your own layout isn't touched and none of your data is in the pictures. Quit your own
OpenDock first, and leave the pointer alone while it runs, for about two minutes. The program
you run it from needs Screen Recording and Accessibility access.
"""

import argparse
import json
import os
import subprocess
import tempfile
import time
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WIDGET = "com.newyorkcompute.opendock.widget."
# Height of the captured strip, in points: the dock, its magnified icons, and their labels.
STRIP = 200
SWEEP_FRAMES = 48


def item(kind, value=None):
    return {"id": str(uuid.uuid4()).upper(), "kind": {kind: {} if value is None else {"_0": value}}}


def app(path):
    return item("app", {"url": Path(path).as_uri()})


def widget(name, **settings):
    return item("widget", {"typeID": WIDGET + name, "settings": settings})


def divider():
    return item("divider")


def layouts(home):
    apps = [
        app("/System/Library/CoreServices/Finder.app"),
        app("/Applications/Safari.app"),
        app("/System/Applications/Mail.app"),
        app("/System/Applications/Messages.app"),
        app("/System/Applications/Music.app"),
        app("/System/Applications/Notes.app"),
    ]
    end = [divider(), item("folder", {"url": (home / "Downloads").as_uri()}), item("trash")]
    weather = widget(
        "weather", unit="fahrenheit", locationMode="place", placeName="New York",
        placeRegion="New York", latitude="40.7128", longitude="-74.0060")
    return {
        "dock": apps + [
            divider(),
            weather,
            widget("clock"),
            widget("stocks", symbols="AAPL", style="single"),
            widget("focustimer"),
        ] + end,
        "widgets-live": [
            weather,
            widget("stocks", symbols="AAPL", style="single"),
            widget("network"),
            widget("systemactivity"),
        ],
        "widgets-time": [
            widget("focustimer"),
            widget("countdown", date="2027-01-01", label="New Year"),
            widget("timeprogress"),
            widget("stickynote", text="Ship it!\nThen take a nap", color="yellow"),
            widget("airdrop"),
        ],
    }


def write_layout(home, items):
    profile = {"id": str(uuid.uuid4()).upper(), "name": "Default", "items": items}
    document = {
        "version": 2,
        "profiles": [profile],
        "activeProfileID": profile["id"],
        # Badges would show real unread counts.
        "settings": {"iconSize": 56, "showBadges": False, "showRunningApps": False},
        "hasSeenWelcome": True,
    }
    folder = home / "Library/Application Support/com.newyorkcompute.opendock"
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "dock.json").write_text(json.dumps(document))


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--app", type=Path, default=ROOT / "build/OpenDock.app")
    parser.add_argument("--out", type=Path, default=ROOT / "build/screenshots")
    options = parser.parse_args()
    options.out.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory() as temporary:
        home = Path(temporary) / "home"
        (home / "Downloads").mkdir(parents=True)
        helper = Path(temporary) / "screenshot-helper"
        subprocess.run(["swiftc", str(ROOT / "scripts/screenshot-helper.swift"), "-o", str(helper)], check=True)

        def run_helper(*arguments):
            command = [str(helper), *map(str, arguments)]
            return subprocess.run(command, check=True, capture_output=True, text=True).stdout

        x, y, width, height, scale = map(int, run_helper("display").split())
        print(f"display: {width}x{height} at {scale}x")
        bottom = y + height
        strip = f"{x},{bottom - STRIP},{width},{STRIP}"

        def capture(name):
            path = options.out / f"{name}.png"
            subprocess.run(["screencapture", "-x", "-C", "-R", strip, str(path)], check=True)

        backdrop = subprocess.Popen([str(helper), "backdrop"])
        try:
            for name, items in layouts(home).items():
                write_layout(home, items)
                run_helper("move", x + width / 2, y + height / 3)
                process = subprocess.Popen(
                    [str(options.app / "Contents/MacOS/OpenDock"), "-AppleInterfaceStyle", "Dark"],
                    # Foundation reads this instead of the account's home folder.
                    env={**os.environ, "CFFIXED_USER_HOME": str(home)})
                try:
                    # Long enough for forecasts, quotes, and a minute's sparkline to begin.
                    time.sleep(25)
                    if process.poll() is not None:
                        raise SystemExit(f"OpenDock exited with status {process.returncode}")
                    capture(name)
                    if name == "dock":
                        (options.out / "sweep").mkdir(exist_ok=True)
                        for frame in range(SWEEP_FRAMES):
                            run_helper("move", x + width * (0.1 + 0.8 * frame / (SWEEP_FRAMES - 1)), bottom - 45)
                            time.sleep(0.12)
                            capture(f"sweep/{frame:02}")
                finally:
                    process.terminate()
                    process.wait(timeout=10)
                print(f"captured {name}")
        finally:
            backdrop.terminate()


if __name__ == "__main__":
    main()
