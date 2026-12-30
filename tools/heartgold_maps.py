#!/usr/bin/env python3
"""Writes src/core/game4/maps/<region>.lua, one row per map header.

    python3 tools/heartgold_maps.py <pokeheartgold checkout> <regions file>

The regions file has one "name: id id-id ..." line per region. Rows that are
already in the port keep their names, and a region file that exists keeps
everything but its rows. Run it again only to add a column.
"""
import html, pathlib, re, sys

source, regions = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
out = pathlib.Path(__file__).resolve().parent.parent / "src/core/game4/maps"


def read(path):
    return (source / path).read_text(errors="ignore")


def defines(path, prefix):
    return {m[1]: int(m[2], 0) for m in re.finditer(
        r"#define\s+(" + prefix + r"\w+)\s+\(?(0x[0-9A-Fa-f]+|\d+)\)?", read(path))}


maps = defines("include/constants/maps.h", "MAP_")
sections = defines("include/constants/map_sections.h", "MAPSEC_")
songs = defines("include/constants/sndseq.h", "SEQ_")
land = {m[1]: int(m[2]) for m in re.finditer(
    r"#define\s+(ENCDATA_\w+)\s+ENCDATA\(_0*(\d+)\)", read("include/encounter_tables_narc.h"))}
backdrops, n = {}, -1
for line in read("include/constants/battle.h").splitlines():
    m = re.match(r"\s*(BATTLE_BG_\w+)(?:\s*=\s*(\d+))?,", line)
    if m:
        n = int(m[2]) if m[2] else n + 1
        backdrops[m[1]] = n
places = [html.unescape(t).strip() for t in re.findall(
    r'<language name="English">(.*?)</language>', read("files/msgdata/msg/msg_0279.gmm"), re.S)]
kinds = {"INVALID": 0, "CITY_TOWN": 1, "ROUTE": 2, "CAVE": 3, "INTERIOR": 4, "POKEMON_CENTER": 5, "UNDERGROUND": 6}

names = {}
for path in [out.parent / "Maps.lua", *out.glob("*.lua")]:
    if path.exists():
        for m in re.finditer(r'^\s*(?:map\((\d+),|\[(\d+)\]=\{)("(?:[^"\\]|\\.)*")', path.read_text(), re.M):
            names[int(m[1] or m[2])] = m[3]

rows = {}
for m in re.finditer(r"\[(MAP_\w+)\]\s*=\s*\{(.*?)\n\s*\},", read("src/data/map_headers.h"), re.S):
    h = {k: v.strip() for k, v in re.findall(r"\.(\w+)\s*=\s*([^,\n]+),", m[2])}
    number = lambda key: re.search(r"_(\d+)", h[key])[1].lstrip("0") or "0"
    kind = kinds[h["mapType"].replace("MAP_TYPE_", "")]
    section = sections[h["mapsec"]]
    floor = re.search(r"_(B?\d+F)(?:_|$)", m[1])
    if h["areaIcon"].isdigit() and 1 <= int(h["areaIcon"]) <= 8:
        name = places[section] + (" " + floor[1] if floor else "")
    else:
        name = m[1][4:].replace("POKECENTER", "POKéMON_CENTER").replace("POKEMART", "POKé_MART")
        name = " ".join(w if re.fullmatch(r"B?\d+F", w) else w.capitalize() for w in name.split("_"))
    flags = "".join(letter for letter, on in (
        ("b", h["bikeAllowed"] == "TRUE"), ("r", h["escapeRopeAllowed"] == "TRUE"), ("f", h["flyAllowed"] == "TRUE"),
        ("t", h["followMode"].endswith("ALLOW")), ("n", h["followMode"].endswith("PREVENT")),
        ("i", h["incomingCalls"] == "TRUE"), ("o", h["outgoingCalls"] == "TRUE"), ("s", h["radioSignal"] == "TRUE"),
        ("k", "JOHTO" not in h["regionNo"])) if on)
    encounters = h["wildEncounterBank"]
    id = maps[m[1]]
    rows[id] = ",".join(str(v) for v in (
        names.get(id) or '"%s"' % name, number("matrixId"), int(h["areaDataBank"], 0), number("eventsBank"),
        number("scriptsBank"), number("scriptHeaderBank"), number("msgBank"), songs[h["dayMusicId"]], section,
        h["areaIcon"], h["cameraType"], backdrops[h["battleBg"]],
        "false" if encounters == "ENCDATA_NA" else land[encounters], '"%s"' % flags, h["weather"], kind,
        h["worldMapX"], h["worldMapY"], h["momCallIntroParam"]))

out.mkdir(exist_ok=True)
seen, order = set(), []
for line in regions.read_text().splitlines():
    if not line.strip():
        continue
    region, ids = line.split(":")
    order.append(region)
    ids = [i for part in ids.split() for i in range(int(part.split("-")[0]), int(part.split("-")[-1]) + 1)]
    assert not seen & set(ids), (region, seen & set(ids))
    seen |= set(ids)
    path = out / (region + ".lua")
    block = "  rows={\n%s\n  },\n" % "\n".join("    [%d]={%s}," % (i, rows[i]) for i in ids)
    if path.exists():
        text = path.read_text()
        start = text.index("  rows={\n")
        path.write_text(text[:start] + block + text[text.index("\n  },\n", start) + 6:])
        continue
    path.write_text("-- Columns are in ../Maps.lua. tools/heartgold_maps.py wrote the rows.\nreturn {\n  open=%s,\n%s}\n" % (
        "true" if region == "today" else "false", block))
(out / "Index.lua").write_text("-- Every region file in this folder.\nreturn {%s}\n" % ",".join('"%s"' % r for r in order))
print(len(order), "regions,", len(seen), "maps; no region:", sorted(set(rows) - seen))
