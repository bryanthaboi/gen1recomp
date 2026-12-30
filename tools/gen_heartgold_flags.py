#!/usr/bin/env python3
import argparse
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "save-editor", "Gen4FlagNames.lua")
DEFINE = re.compile(r"^#define\s+(FLAG|VAR)_(\w+)\s+(0x[0-9A-Fa-f]+|\d+)\b")
SKIP = re.compile(r"^(UNK|MAPTEMP|TEMP|HIDDENITEM|HIDE_ITEMBALL|ACTION|NOTHING|SPECIAL|OBJ_|BASE$)")
UPPER = re.compile(r"^(TM\d+|HM\d+|[A-Z]?\d\w*|SS|PC|TV|PP|NPC|EXPN|RKS)$")


def label(name):
    name = re.sub(r"^SYS_", "", name).replace("FLYPOINT_", "VISITED_")
    return " ".join(w if UPPER.match(w) else w.capitalize() for w in name.split("_") if w)


def read(path, kind, low, high):
    out = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = DEFINE.match(line)
            if m and m.group(1) == kind and not SKIP.match(m.group(2)):
                value = int(m.group(3), 0)
                if low <= value <= high:
                    out.setdefault(value, m.group(2))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("decomp")
    args = ap.parse_args()
    base = os.path.join(args.decomp, "include", "constants")
    lines = ["-- Written by tools/gen_heartgold_flags.py from pret/pokeheartgold include/constants/flags.h and vars.h.",
             "return {"]
    for key, name, kind, low, high in (("flags", "flags.h", "FLAG", 0x41, 2911), ("vars", "vars.h", "VAR", 0x4000, 0x416F)):
        lines.append("  %s = {" % key)
        for value, text in sorted(read(os.path.join(base, name), kind, low, high).items()):
            hide = text.startswith("HIDE_")
            lines.append('    [0x%X] = { "%s"%s },' % (value, label(text[5:] if hide else text), ", true" if hide else ""))
        lines.append("  },")
    lines.append("}")
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


main()
