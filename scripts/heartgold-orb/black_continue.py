"""Verify an exported Black save against the original game in melonDS.

Run in the existing offline OrbStack DS guest. Put the test export at
/in/black.sav through HG_ORB_FROM. Both the ROM and export are read-only.
With 'battle', face the trainer immediately in front of the player.
"""
import datetime
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

import numpy


def command_menu(image):
    """Wait for both the Fight panel and the divider above Bag/Run/Party."""
    lower = numpy.asarray(image, dtype=numpy.int16)[192:, :, :3]
    r, g, b = lower[24:39, 43:213].transpose(2, 0, 1)
    if ((r > 120) & (r > g + 82) & (r > b + 65)).mean() < .72:
        return False
    bar = lower[122:127, 22:234]
    return ((bar.min(axis=2) > 160) & (numpy.ptp(bar, axis=2) < 26)).mean() > .7


def main(battle):
    if not Path("/.dockerenv").exists() or not Path("/etc/hg-versions").exists():
        raise RuntimeError("Run the Black reference check in the muted OrbStack guest")
    import melonds
    source = Path("/in/black.sav")
    if source.stat().st_size != 524288:
        raise ValueError("expected an exported 512 KiB Black save")
    melonds.CLOCK = datetime.datetime.now().isoformat()
    Path("/out/guest-clock.txt").write_text(melonds.CLOCK + "\n")
    melonds.settings()
    shutil.copyfile(source, Path.home() / "saves/heartgold.sav")
    selected = os.getenv("BLACK_COMPARE_SCENE")
    if selected:
        # Keep the emulator's verbose device log out of the comparison
        # report. Closing the parent's file still leaves the child's copy.
        with open("/out/melonds.log", "wb") as log:
            game = subprocess.Popen(["hg-melonds"], stdout=log, stderr=subprocess.STDOUT)
    else:
        game = subprocess.Popen(["hg-melonds"])
    try:
        deadline = time.monotonic() + 20
        while not melonds.xdo_find():
            if game.poll() is not None or time.monotonic() > deadline:
                raise RuntimeError("melonDS did not start")
            time.sleep(.1)
        time.sleep(1)
        screen = melonds.Screen()
        melonds.xdo("windowactivate", "--sync", screen.id)
        trace = not selected and "trace" in sys.argv[1:]

        def capture(name, image=None):
            if selected and name != selected:
                return
            image = screen.grab() if image is None else image
            if selected:
                if image.size != (256, 384):
                    raise RuntimeError(f"Unexpected reference size {image.size}")
                Path("/tmp/black-reference.rgba").write_bytes(image.convert("RGBA").tobytes())
                print("melonDS reference ready", selected, flush=True)
            else:
                image.save("/out/" + name + ".png")
        # The guest can run below real time. Wait for the title's
        # Continue card, then the field, before sampling either screen.
        for i in range(85):
            image = screen.grab()
            arr = numpy.asarray(image).astype(int)
            card = arr[16:115, 49:209]
            red = arr[0:105, 0:18]
            if ((card[:, :, 2] > card[:, :, 0] + 20).mean() > .40 and
                    (red[:, :, 0] > red[:, :, 2] + 80).mean() > .16):
                capture("continue-card", image)
                break
            melonds.step(screen, "tap:a:0.105")
            time.sleep(.40)
            if trace and i % 6 == 2:
                capture(f"boot-{i:02}")
        else:
            capture("missing-card")
            raise RuntimeError("expected Continue at the title screen")
        gear = "gear" in sys.argv[1:]
        for _ in range(1 if gear else 4):
            melonds.step(screen, "tap:a:0.12")
            time.sleep(.30)
        for i in range(110):
            image = screen.grab()
            arr = numpy.asarray(image).astype(int)[:, :, :3]
            top = arr[:192]
            chroma = (top.max(axis=2) - top.min(axis=2) > 20).mean()
            if gear:
                # The C-Gear frame is present whether the player enabled
                # the radio or left it off. Snow and ice can be nearly
                # monochrome. Also accept a textured upper screen.
                rim = arr[-6:, 40:216]
                if ((rim[:, :, 2] - rim[:, :, 0] > 45).mean() > .15 and
                        (chroma > .09 or top.std() > 25)):
                    break
                if trace and i % 6 == 2:
                    capture(f"gear-{i:02}")
                melonds.step(screen, "tap:a:0.11" if i % 6 == 5 else "tap:b:0.11")
            elif chroma > .48:
                break
            time.sleep(.36)
        else:
            capture("missing-field")
            raise RuntimeError("the save did not return to the field")
        time.sleep(3)
        capture("continued")
        tower = "tower" in sys.argv[1:]
        if "ambient" in sys.argv[1:] or tower:
            label = "tower" if tower else "ambient"
            if tower:
                # Export at (16,22), one step south of the story trigger.
                melonds.step(screen, "hold:up:0.6")
            with open(f"/out/{label}.txt", "w") as timings:
                for i in range(320 if tower else 72):
                    stamp = datetime.datetime.now().isoformat()
                    capture(f"{label}-{i:02}")
                    print(i, stamp, file=timings)
                    time.sleep(.085 if tower else .045)
            return
        if battle:
            # With another guest running, the same wall time can land
            # in the send-out instead of at command selection. B advances
            # text without selecting a move if the menu opens mid-press.
            deadline = time.monotonic() + 95
            i = 0
            while time.monotonic() < deadline:
                melonds.step(screen, "tap:a:0.09" if i < 8 else "tap:b:0.09")
                time.sleep(.26 if trace else .47)
                i += 1
                if not trace and i < 12:
                    continue
                frame = screen.grab()
                if trace:
                    capture(f"trainer-{i-1:02}", frame)
                if command_menu(frame):
                    time.sleep(.6)
                    frame = screen.grab()
                    if command_menu(frame):
                        capture("command", frame)
                        break
            else:
                raise RuntimeError("Fight menu did not appear. No battle comparison was made.")
            if selected == "command":
                return
            attack = "attack" in sys.argv[1:]
            for i in range(22 if attack else 6):
                time.sleep(.15)
                if trace or attack:
                    capture(f"idle-{i:02}")
            if attack:
                # Use Fight and the first move on the actual touch screen.
                # Keep the samples in capture order, with the wall-clock
                # offsets recorded separately from the emulator's VBlank.
                melonds.step(screen, "touch:125:90")
                time.sleep(.9)
                capture("moves")
                melonds.step(screen, "touch:62:54")
                start = time.monotonic()
                with open("/out/attack.tsv", "w") as out:
                    for i in range(144):
                        stamp = time.monotonic() - start
                        capture(f"attack-{i:03}")
                        print(i, f"{stamp:.5f}", sep="\t", file=out)
                        time.sleep(max(0, start + (i + 1) * .115 - time.monotonic()))
        else:
            melonds.step(screen, "tap:x")
            time.sleep(4)
            capture("menu")
            if "dex" in sys.argv[1:]:
                melonds.step(screen, "touch:192:42")
                for _ in range(75):
                    image = numpy.asarray(screen.grab()).astype(int)
                    green = image[56:154, 5:244]
                    if (green[:, :, 1] - green[:, :, 0] > 45).mean() > .35:
                        break
                    time.sleep(.45)
                else:
                    capture("missing-dex")
                    raise RuntimeError("did not open Pokédex")
                time.sleep(3)
                capture("dex")
                if selected == "dex":
                    return
                melonds.step(screen, "tap:a:0.11")
                time.sleep(5)
                capture("entry")
    finally:
        game.terminate()
        try:
            game.wait(4)
        except subprocess.TimeoutExpired:
            game.kill()
            game.wait(8)


if __name__ == "__main__":
    main("battle" in sys.argv[1:])
