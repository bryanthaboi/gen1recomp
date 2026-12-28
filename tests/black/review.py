"""Return a stable path only for a new, visually distinct QA screenshot.

Run this before opening a frame for manual review. Tests comparing animation
timing still use their original full-resolution samples and timestamps.
"""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys


def thumbnail(data):
    if not shutil.which("ffmpeg"):
        return None
    return subprocess.run(
        ["ffmpeg", "-v", "error", "-i", "pipe:0", "-frames:v", "1",
         "-vf", "scale=32:48:flags=area", "-pix_fmt", "rgb24", "-f", "rawvideo", "-"],
        input=data, capture_output=True, check=True,
    ).stdout


def review(source, directory):
    data = source.read_bytes()
    if not data.startswith(b"\x89PNG\r\n\x1a\n") or not data.endswith(b"IEND\xaeB\x60\x82"):
        raise ValueError("expected a complete PNG file")
    directory.mkdir(parents=True, exist_ok=True)
    key = hashlib.sha256(data).hexdigest()
    dest = directory / (key + ".png")
    if dest.exists():
        return None
    small = thumbnail(data)
    if small:
        # Ignore clock ticks and small idle motions. Compare both screens,
        # and leave the full-size image completely unchanged.
        for sample in directory.glob("*.rgb"):
            previous = sample.read_bytes()
            if len(previous) == len(small) and sum(
                abs(a - b) for a, b in zip(previous, small)
            ) <= 2 * len(small):
                return None
    try:
        with dest.open("xb") as file:
            file.write(data)
    except FileExistsError:
        return None
    if small:
        dest.with_suffix(".rgb").write_bytes(small)
    return dest.resolve()


if __name__ == "__main__":
    root = Path(os.environ.get("BLACK_REVIEW_DIR", ".build/black-full/review"))
    print(review(Path(sys.argv[1]), root) or "Skipped an unchanged screenshot.")
