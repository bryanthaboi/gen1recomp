"""Compare raster_field or raster_tower top.rgba with a matching reference.

Run with the isolated profile path, the capture directory from
scripts/heartgold-orb/black_continue.py, and either ambient or tower.
Requires NumPy and Pillow. Neither the game nor the emulator runs here.
"""
import argparse
from datetime import datetime
from pathlib import Path

import numpy as np
from PIL import Image


def scores(image, reference):
    diff = np.abs(image.astype(np.int16) - reference)
    return diff.mean(), 100 * (diff.max(axis=-1) == 0).mean()


def report(label, result):
    error, exact = result
    print(f"{label}   MAE {error:.3f}   {exact:.2f}% identical RGB pixels")


def compare(profile, directory, mode):
    frames = np.memmap(profile / "top.rgba", dtype=np.uint8, mode="r")
    frames = frames.reshape(-1, 192, 256, 4)[..., :3]
    samples = (directory / f"{mode}.txt").read_text().splitlines()
    expected = (1900, 320) if mode == "tower" else (380, 72)
    if (len(frames), len(samples)) != expected:
        raise ValueError(f"expected {expected[0]} frames and {expected[1]} captures")

    def reference(i):
        with Image.open(directory / f"{mode}-{i:02}.png") as image:
            return np.array(image.convert("RGB"), dtype=np.int16)[:192]

    if mode == "ambient":
        # Reduce the influence of randomly positioned snowflakes.
        current = np.median(frames[-60:], axis=0)
        target = np.median([reference(i) for i in range(len(samples)-25, len(samples))], axis=0)
        report("Temporal median", scores(current, target.astype(np.int16)))
        return

    # Find candidate frames using sparse pixels. Rank the closest six at
    # full resolution, independent of wall-clock speed or load times.
    sparse = frames[:, ::8, ::8].astype(np.int16)
    matches = []
    for i, line in enumerate(samples):
        index, stamp = line.split()
        if int(index) != i:
            raise ValueError(f"out of order reference at sample {i}")
        when = datetime.fromisoformat(stamp)
        if i == 0:
            start = when
        image = reference(i)
        distance = np.abs(sparse - image[::8, ::8]).mean(axis=(1, 2, 3))
        shortlist = np.argpartition(distance, 5)[:6]
        best = min(shortlist, key=lambda j: np.abs(frames[j] - image).mean())
        matches.append(((when-start).total_seconds(), best+1, *scores(frames[best], image)))

    # These windows are specific to the recorded summit sequence. Exclude
    # the black loads, where many ticks are visually indistinguishable.
    data = np.asarray(matches)
    report("Opening fade (42–57)", data[42:58, 2:].mean(axis=0))
    motion = data[48:180]
    report("Camera motion (48–179)", motion[:, 2:].mean(axis=0))
    seconds, ticks = motion[:, :2].T
    rate, offset = np.polyfit(seconds, ticks, 1)
    rms = np.sqrt(np.mean((rate * seconds + offset - ticks) ** 2))
    print(f"{rate:.3f} ticks/s   RMS residual {rms:.3f} ticks")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("profile", type=Path)
    parser.add_argument("directory", type=Path)
    parser.add_argument("mode", choices=("ambient", "tower"))
    compare(**vars(parser.parse_args()))
