#!/usr/bin/env python3
"""Copies the project for a job and prints the SHA-256 of what was copied.

usage: source_copy.py REPO DESTINATION

Takes tracked and new files, never ignored ones, games, saves or generated
data. The hash is the team's review snapshot hash, made from the same bytes
that are written, so a job's record names the exact source it ran.
"""
import hashlib
import os
import stat
import subprocess
import sys

TOP = {".build", "dist", ".bazinga", "save", "saves", "baseroms", "pokeheartgold", "pokefirered",
       "pokeemerald", "pokeruby", "pokered", "pokegold", "pokecrystal"}
FOLDERS = {"baseroms", "baseroms-recovery"}
ENDINGS = {".nds", ".narc", ".sdat", ".gb", ".gbc", ".gba", ".sav", ".pgf", ".pk4", ".pk5", ".love"}
NAMES = {"rom-cache.complete", ".ds_store"}


def private(path):
    parts = path.decode("utf-8", "surrogateescape").lower().split("/")
    return (parts[0] in TOP or any(p in FOLDERS for p in parts[:-1]) or parts[-1] in NAMES
            or os.path.splitext(parts[-1])[1] in ENDINGS
            or any(a in ("data", "assets") and b == "generated" for a, b in zip(parts, parts[1:])))


def copy(source, target):
    """Copies one entry and returns its type, mode and hash for the snapshot."""
    if not os.path.lexists(source):
        return b"D", b"-", b"-"
    mode = os.lstat(source).st_mode
    os.makedirs(os.path.dirname(target), exist_ok=True)
    if stat.S_ISLNK(mode):
        link = os.readlink(source)
        os.symlink(link, target)
        return b"L", b"120000", hashlib.sha256(link).hexdigest().encode()
    if not stat.S_ISREG(mode):
        sys.exit("source_copy.py: not a file: " + os.fsdecode(source))
    with open(source, "rb") as file:
        data = file.read()
    with open(target, "wb") as file:
        file.write(data)
    runs = mode & 0o111
    os.chmod(target, 0o755 if runs else 0o644)
    return b"F", b"100755" if runs else b"100644", hashlib.sha256(data).hexdigest().encode()


def main(repo, destination):
    listed = subprocess.check_output(
        ["git", "-C", repo, "ls-files", "-z", "--cached", "--others", "--exclude-standard"])
    total = hashlib.sha256()
    for path in sorted({p for p in listed.split(b"\0") if p}):
        if not private(path):
            record = copy(os.path.join(os.fsencode(repo), path), os.path.join(os.fsencode(destination), path))
            total.update(b"\t".join(record + (path,)) + b"\0")
    print(total.hexdigest())


if len(sys.argv) != 3:
    sys.exit(__doc__)
main(sys.argv[1], sys.argv[2])
