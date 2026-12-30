#!/usr/bin/env python3
"""Drives melonDS on the OrbStack guest's private display.

  melonds.py run             play a new game to the bedroom, walk, and capture
  melonds.py boot            write the settings and start melonDS (stays running)
  melonds.py do STEP...      send steps to the running melonDS

Steps: tap:KEY[:SECONDS]  hold:KEY:SECONDS  touch:X:Y  wait:SECONDS
       shot:NAME          still:SECONDS     state:N    load:N
       next[:KEY]         tap (A by default), then wait for the new picture

KEY is a DS button (a b x y l r start select up down left right). Touch
positions are lower-screen pixels, 0-255 by 0-191. Shots are 256x384 PNGs
in $MELONDS_OUT (/out/melonds), upper screen above lower.
Run it through orb.sh; it refuses to start outside the guest.

run captures title, bedroom_start and bedroom_walk, and writes milestones.json
with the values used. It reads ORB_TRAINER (ethan or lyra), ORB_NAME (1-7 of
A-Z 0-9), ORB_WALK_SEQ (one tile per word) and ORB_CLOCK_HOUR / _MINUTE. The
save is new each time: no cheats, and nothing downloaded or kept.
"""
import datetime
import io
import json
import os
import pathlib
import re
import subprocess
import sys
import time

if sys.platform != "linux" or not pathlib.Path("/rom/heartgold.nds").is_file():
    raise SystemExit("run this inside the guest, through scripts/heartgold-orb/orb.sh")

import numpy  # noqa: E402
from PIL import Image, ImageChops  # noqa: E402

OUT = pathlib.Path(os.environ.get("MELONDS_OUT", "/out/melonds"))
HOUR, MINUTE = (int(os.environ.get(f"ORB_CLOCK_{unit}") or value)
                for unit, value in (("HOUR", 12), ("MINUTE", 0)))
CLOCK = f"2026-06-15T{HOUR:02d}:{MINUTE:02d}:00"
# DS button: (X key name, Qt key code). None of them is a menu shortcut.
KEYS = {
    "a": ("x", 0x58), "b": ("z", 0x5A), "x": ("s", 0x53), "y": ("a", 0x41),
    "l": ("q", 0x51), "r": ("w", 0x57), "start": ("e", 0x45), "select": ("d", 0x44),
    "up": ("Up", 0x01000013), "down": ("Down", 0x01000015),
    "left": ("Left", 0x01000012), "right": ("Right", 0x01000014),
}


def xdo(*args):
    return subprocess.run(["xdotool", *map(str, args)], check=True, capture_output=True,
                          text=True, timeout=15).stdout.strip()


def settings():
    home = pathlib.Path.home()
    saves = home / "saves"
    saves.mkdir(exist_ok=True)
    folder = home / ".config/melonDS"
    folder.mkdir(parents=True, exist_ok=True)
    # The console clock is the guest's local clock plus this many seconds.
    offset = int((datetime.datetime.fromisoformat(CLOCK) - datetime.datetime.now()).total_seconds())
    keys = "\n".join(f"{name.capitalize()} = {code}" for name, (_, code) in KEYS.items())
    (folder / "melonDS.toml").write_text(f"""LimitFPS = true
AudioSync = false
PauseLostFocus = false

[Emu]
ConsoleType = 0
DirectBoot = true
ExternalBIOSEnable = false

[Screen]
UseGL = false
Filter = false

[3D]
Renderer = 0

[Instance0]
SaveFilePath = "{saves}"
SavestatePath = "{saves}"
EnableCheats = false

[Instance0.RTC]
Offset = {offset}

[Instance0.Audio]
Volume = 0

[Instance0.Keyboard]
{keys}

[Instance0.Window0]
Width = 256
Height = 384
ScreenLayout = 0
ScreenSizing = 0
ScreenGap = 0
IntegerScaling = true
ShowOSD = false
""")


def xdo_find():
    """melonDS windows; xdotool fails when there are none."""
    return subprocess.run(["xdotool", "search", "--onlyvisible", "--name", "melonDS"],
                          capture_output=True, text=True, timeout=15).stdout.split()


def window():
    ids = xdo_find()
    if not ids:
        raise SystemExit("melonDS has no window")
    return ids[-1]


class Screen:
    """The two DS screens inside the melonDS window."""

    def __init__(self):
        self.id = window()
        values = dict(line.split("=") for line in
                      xdo("getwindowgeometry", "--shell", self.id).splitlines() if "=" in line)
        width, height = int(values["WIDTH"]), int(values["HEIGHT"])
        if width < 256 or height < 384:
            raise SystemExit(f"window is {width}x{height}, smaller than the DS screens")
        # The menu bar is above the picture, which is centred in what is left.
        self.left = (width - 256) // 2
        self.top = height - 384

    def grab(self):
        data = subprocess.run(["import", "-silent", "-window", self.id, "png:-"], check=True,
                              capture_output=True, timeout=15).stdout
        full = Image.open(io.BytesIO(data)).convert("RGB")
        picture = full.crop((self.left, self.top, self.left + 256, self.top + 384))
        picture.whole = full  # the same frame, uncropped
        return picture


def moved(a, b):
    """Share of pixels that differ clearly between two pictures."""
    diff = ImageChops.difference(a, b).convert("L").point(lambda v: 255 if v > 24 else 0)
    return diff.histogram()[255] / (a.width * a.height)


def still(screen, seconds, limit=30.0, share=0.002):
    """Wait until the picture has not changed for this long."""
    end = time.monotonic() + limit
    last, since = screen.grab(), time.monotonic()
    while time.monotonic() < end:
        time.sleep(0.1)
        now = screen.grab()
        if moved(last, now) > share:
            last, since = now, time.monotonic()
        elif time.monotonic() - since >= seconds:
            return now
    raise SystemExit(f"the picture was still changing after {limit:.0f} s")


def follow(screen, act, limit=20.0):
    """Do something, wait for the picture to change, then for it to settle."""
    before = still(screen, 0.4)
    act()
    end = time.monotonic() + limit
    while moved(before, screen.grab()) <= 0.002:
        if time.monotonic() > end:
            raise SystemExit("the game did not react to the input")
        time.sleep(0.05)
    return still(screen, 0.6)


def step(screen, text):
    name, *args = text.split(":")
    if name == "next":
        return follow(screen, lambda: step(screen, "tap:" + (args[0] if args else "a")))
    if name == "tap" or name == "hold":
        key = KEYS[args[0]][0]
        xdo("keydown", key)
        time.sleep(float(args[1]) if len(args) > 1 else 0.1)
        xdo("keyup", key)
    elif name == "touch":
        # Window-relative: the absolute position xdotool reports is off by the title bar.
        xdo("mousemove", "--window", screen.id, screen.left + int(args[0]), screen.top + 192 + int(args[1]))
        time.sleep(0.05)
        xdo("mousedown", 1)
        time.sleep(0.12)
        xdo("mouseup", 1)
    elif name == "wait":
        time.sleep(float(args[0]))
    elif name == "still":
        still(screen, float(args[0]))
    elif name == "shot":
        OUT.mkdir(parents=True, exist_ok=True)
        screen.grab().save(OUT / f"{args[0]}.png")
    elif name == "state":
        xdo("key", f"shift+F{int(args[0])}")
    elif name == "load":
        xdo("key", f"F{int(args[0])}")
    else:
        raise SystemExit(f"unknown step {text}")


# Average colours of plain areas that identify each screen: (x, y, w, h),
# colour. They were read off the running game; no picture is stored here.
SIGNS = {
    "title": [((0, 0, 16, 8), (89, 40, 32)), ((40, 376, 200, 6), (209, 197, 201))],
    "info": [((60, 222, 20, 20), (27, 186, 194)), ((60, 334, 20, 20), (27, 186, 194))],
    "trainer": [((22, 232, 10, 30), (219, 162, 65)), ((150, 232, 10, 30), (219, 162, 65))],
    "confirm": [((140, 240, 20, 16), (37, 202, 210)), ((140, 318, 20, 16), (42, 210, 218))],
    # Choosing Lyra puts the same two buttons on the left.
    "confirm_lyra": [((20, 240, 20, 16), (37, 202, 210)), ((20, 318, 20, 16), (42, 210, 218))],
    "naming": [((0, 200, 6, 150), (216, 234, 107)), ((30, 356, 200, 4), (251, 211, 194))],
    "bedroom": [((0, 0, 16, 8), (0, 0, 0)), ((20, 240, 120, 100), (24, 203, 113))],
}
# How far the room moves on the upper screen when the player walks one tile.
TILE = {"left": (16, 0), "right": (-16, 0), "up": (0, 12), "down": (0, -12)}


def shows(picture, name):
    pixels = numpy.asarray(picture, dtype=float)
    slack = 50 if name == "title" else 24  # its light pulses and its clouds drift
    return all(numpy.abs(pixels[y:y + h, x:x + w].mean((0, 1)) - colour).max() <= slack
               for (x, y, w, h), colour in SIGNS[name])


def prompt(picture):
    """Whether the title's red "Touch to Start" is in its lit phase."""
    red, green, _ = numpy.asarray(picture, dtype=int)[334:356, 76:184].transpose(2, 0, 1)
    return ((red > 170) & (green < 90)).sum() > 100


def black(picture):
    return numpy.asarray(picture).max() < 8


def until(screen, name, limit):
    """Wait for a screen without pressing anything."""
    end = time.monotonic() + limit
    while time.monotonic() < end:
        picture = screen.grab()
        if shows(picture, name):
            return picture
        time.sleep(0.1)
    raise SystemExit(f"the {name} screen did not appear within {limit:.0f} s")


def advance(screen, name, limit):
    """Press A at each finished message until a screen appears."""
    end = time.monotonic() + limit
    last, since = screen.grab(), time.monotonic()
    while time.monotonic() < end:
        time.sleep(0.1)
        now = screen.grab()
        if shows(now, name):
            return now
        if moved(last, now) > 0.002:
            last, since = now, time.monotonic()
        elif time.monotonic() - since >= 0.6 and not black(now):
            step(screen, "tap:a")
            since = time.monotonic()
    raise SystemExit(f"the {name} screen did not appear within {limit:.0f} s")


def leave(screen, name, x, y):
    """Touch a button until its screen has gone."""
    for _ in range(5):
        step(screen, f"touch:{x}:{y}")
        end = time.monotonic() + 4
        while time.monotonic() < end:
            if not shows(screen.grab(), name):
                return
            time.sleep(0.1)
    raise SystemExit(f"the {name} screen ignored the touch at {x},{y}")


def travel(before, after):
    """How far the room moved between two pictures of the upper screen."""
    a, b = (numpy.asarray(p.convert("L"), dtype=float)[:192] for p in (before, after))
    best = None
    for dy in range(-16, 17):
        for dx in range(-20, 21):
            p = a[40:152, 40:216]
            q = b[40 + dy:152 + dy, 40 + dx:216 + dx]
            error = numpy.minimum(numpy.abs(p - q), 60).mean()
            if best is None or error < best[0]:
                best = (error, dx, dy)
    return best[1:]


def walk(screen, words):
    """One tile per word. A tap in a new direction may only turn the player."""
    total = [0, 0]
    for word in words:
        for _ in range(3):
            before = still(screen, 0.4)
            step(screen, f"tap:{word}:0.05")
            time.sleep(0.4)
            got = travel(before, still(screen, 0.4))
            if got != (0, 0):
                break
        if got != TILE[word]:
            raise SystemExit(f"walking {word} moved the room by {got}, not {TILE[word]}")
        total = [total[0] + got[0], total[1] + got[1]]
    return total


def choices():
    trainer = (os.environ.get("ORB_TRAINER") or "ethan").lower()
    trainer = "lyra" if trainer in ("lyra", "female", "girl") else "ethan"
    name = (os.environ.get("ORB_NAME") or trainer).upper()
    words = (os.environ.get("ORB_WALK_SEQ") or "left left down").lower().replace(",", " ").split()
    if not re.fullmatch(r"[A-Z0-9]{1,7}", name):
        raise SystemExit("ORB_NAME must be 1 to 7 letters or digits")
    if not words or any(word not in TILE for word in words):
        raise SystemExit("ORB_WALK_SEQ takes up, down, left and right")
    return trainer, name, words


def letter(character):
    """The middle of a key on the game's upper-case keyboard page."""
    for row, keys in enumerate(("ABCDEFGHIJ", "KLMNOPQRST", "UVWXYZ", "", "0123456789")):
        if character in keys:
            return 34 + 16 * keys.index(character), 100 + 19 * row


def play(screen, trainer, name, words):
    began, scenes = time.monotonic(), []

    def capture(id_, label, inputs, notes, picture):
        picture.save(OUT / f"{id_}.png")
        (OUT / "raw").mkdir(exist_ok=True)
        picture.whole.save(OUT / "raw" / f"{id_}.png")
        scenes.append({"id": id_, "label": label, "image": f"{id_}.png", "raw_image": f"raw/{id_}.png",
                       "top_rect": [0, 0, 256, 192], "bottom_rect": [0, 192, 256, 192],
                       "width": 256, "height": 384, "inputs": inputs, "notes": notes,
                       "clock": f"{HOUR:02d}:{MINUTE:02d}", "seconds": round(time.monotonic() - began, 1)})
        print(f"captured {id_} after {scenes[-1]['seconds']} s: {notes}", flush=True)

    # The opening ignores Start until its first pictures are up.
    end = time.monotonic() + 20
    while black(screen.grab()) or len(screen.grab().getcolors(65536) or ()) < 60:
        if time.monotonic() > end:
            raise SystemExit("the opening did not start")
        time.sleep(0.2)
    for _ in range(4):
        time.sleep(2)
        step(screen, "tap:start")
        try:
            until(screen, "title", 6)
            break
        except SystemExit:
            pass
    until(screen, "title", 1)
    time.sleep(3)
    end = time.monotonic() + 8
    title = screen.grab()
    while not (shows(title, "title") and prompt(title)):
        if time.monotonic() > end:
            raise SystemExit("the title screen did not settle with Touch to Start lit")
        time.sleep(0.05)
        title = screen.grab()
    capture("title", "Title Screen (Ho-Oh / Touch to Start)", "Start (skip opening), wait for Touch to Start",
            "Ho-Oh never stops moving, so its pose is close to the other side's, not identical", title)

    step(screen, "tap:start")
    advance(screen, "info", 40)
    still(screen, 0.6)
    leave(screen, "info", 128, 156)
    advance(screen, "trainer", 150)
    time.sleep(1)
    leave(screen, "trainer", 52 if trainer == "ethan" else 180, 100)
    confirm, yes = ("confirm", 192) if trainer == "ethan" else ("confirm_lyra", 68)
    until(screen, confirm, 10)
    time.sleep(1.5)
    leave(screen, confirm, yes, 56)
    until(screen, "naming", 20)
    time.sleep(1)
    for character in name:
        step(screen, "touch:%d:%d" % letter(character))
        time.sleep(0.4)
    screen.grab().save(OUT / "check_name.png")
    step(screen, "tap:start")
    time.sleep(0.5)
    step(screen, "tap:a")
    until(screen, confirm, 15)
    time.sleep(1.5)
    leave(screen, confirm, yes, 56)
    advance(screen, "bedroom", 60)

    start = still(screen, 1.5)
    time.sleep(1)
    idle = moved(start, screen.grab())
    if not shows(start, "bedroom") or idle > 0.001:
        raise SystemExit(f"the player is not standing still in the bedroom (changed {idle:.4f})")
    capture("bedroom_start", "Your Room (Initial Playable Spawn)",
            f"New Game, no info needed, Oak's introduction, {trainer.capitalize()}, name {name}",
            f"standing still: {idle:.4f} of the picture changed in 1 s", start)

    total = walk(screen, words)
    after = still(screen, 1)
    upper = moved(start.crop((0, 0, 256, 192)), after.crop((0, 0, 256, 192)))
    if not shows(after, "bedroom") or (total != [0, 0] and upper < 0.05):
        raise SystemExit(f"no walk is visible (changed {upper:.4f})")
    capture("bedroom_walk", "Your Room (After Directional Walking)", "walk: " + " -> ".join(words),
            f"{len(words)} tiles; the room moved {total[0]},{total[1]} pixels and {upper:.2f} of the upper "
            "screen changed", after)
    return scenes


def run():
    trainer, name, words = choices()
    OUT.mkdir(parents=True, exist_ok=True)
    for old in ("milestones.json", "failure.png"):
        (OUT / old).unlink(missing_ok=True)
    settings()
    with open(OUT / "melonds.log", "w") as log:
        game = subprocess.Popen(["hg-melonds"], stdout=log, stderr=log)
        screen = None
        try:
            end = time.monotonic() + 30
            while screen is None:
                if game.poll() is not None:
                    raise SystemExit(f"melonDS exited with {game.returncode}")
                if xdo_find():
                    time.sleep(1)
                    screen = Screen()
                elif time.monotonic() > end:
                    raise SystemExit("melonDS opened no window")
                else:
                    time.sleep(0.3)
            xdo("windowactivate", "--sync", screen.id)
            scenes = play(screen, trainer, name, words)
        except BaseException:
            try:
                if screen:
                    screen.grab().save(OUT / "failure.png")
            except (OSError, subprocess.SubprocessError):
                pass
            raise
        finally:
            # melonDS catches the polite signal and keeps running.
            game.kill()
            game.wait()
    (OUT / "milestones.json").write_text(json.dumps({
        "engine": "melonds", "engine_label": "melonDS 1.1 (US HeartGold ROM)", "version": "1.1",
        "renderer": "software", "bios": "built-in, direct boot", "orientation": "vertical_top_bottom",
        "native_width": 256, "native_height": 384, "clock": f"{HOUR:02d}:{MINUTE:02d}",
        "trainer": trainer, "name": name, "walk_seq": " ".join(words), "scenes": scenes}, indent=1) + "\n")
    print(f"wrote {len(scenes)} scenes to {OUT}")


def main(argv):
    if argv[:1] == ["run"]:
        run()
    elif argv[:1] == ["boot"]:
        settings()
        os.execvp("hg-melonds", ["hg-melonds"])
    elif argv[:1] == ["do"] and len(argv) > 1:
        screen = Screen()
        xdo("windowactivate", "--sync", screen.id)
        for text in argv[1:]:
            step(screen, text)
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
