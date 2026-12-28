#!/usr/bin/env python3
"""Compare uncropped melonDS and Gen1Recomp LÖVE dual-screen HeartGold captures.

Preserves all raw evidence untouched under /out/melonds and /out/love, normalizes
both engines' top/bottom DS screens to comparable native-aspect 2x (512x768)
nearest-neighbor stacks, writes labeled side-by-side PNGs plus an overview sheet,
summary.json, and report.md under /out/compare.

Does NOT fail on exact pixel equality across distinct renderers; instead verifies
non-blank captures, expected dual-screen geometry, real bedroom movement delta in
both engines, and reports objective luminance/color/block-structure differences.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys
from pathlib import Path
from typing import Any

from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageStat

DS_W, DS_H = 256, 192
SCALE = 2
NORM_W, NORM_H = DS_W * SCALE, DS_H * SCALE  # 512x384 per screen
SCREEN_GAP = 4  # subtle separator between upper and lower DS screens
STACK_H = NORM_H * 2 + SCREEN_GAP  # 772


def load_font(size: int) -> ImageFont.ImageFont:
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    ]
    for path in candidates:
        if os.path.isfile(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                pass
    return ImageFont.load_default()


def load_mono_font(size: int) -> ImageFont.ImageFont:
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationMono-Regular.ttf",
    ]
    for path in candidates:
        if os.path.isfile(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                pass
    return load_font(size)


def load_manifest(base_dir: Path, engine_fallback: str) -> dict[str, Any]:
    for fname in ("milestones.json", "manifest.json"):
        manifest_path = base_dir / fname
        if manifest_path.is_file():
            data = json.loads(manifest_path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                scenes = data.get("scenes") or data.get("milestones")
                if isinstance(scenes, dict):
                    norm = []
                    for sid, entry in scenes.items():
                        item = dict(entry) if isinstance(entry, dict) else {"image": str(entry)}
                        item.setdefault("id", sid)
                        norm.append(item)
                    data = dict(data)
                    data["scenes"] = norm
                    return data
                if isinstance(scenes, list):
                    data = dict(data)
                    data["scenes"] = scenes
                    return data

    # Fallback: discover PNGs in base_dir or dual/ if no JSON metadata exists.
    scenes = []
    search_dir = base_dir
    pngs = sorted(search_dir.glob("*.png"))
    if not pngs and (base_dir / "dual").is_dir():
        search_dir = base_dir / "dual"
        pngs = sorted(search_dir.glob("*.png"))
    for png in pngs:
        rel = str(png.relative_to(base_dir))
        scenes.append(
            {
                "id": png.stem,
                "label": png.stem,
                "image": rel,
                "raw_image": rel,
                "dual_image": rel,
                "inputs": "",
                "notes": "discovered without milestones.json",
            }
        )
    return {"engine": engine_fallback, "scenes": scenes}


def extract_dual_screens(
    base_dir: Path, scene: dict[str, Any]
) -> tuple[Image.Image, Image.Image, str, tuple[int, int]]:
    """Return (top_512x384, bottom_512x384, source_rel_path, raw_size)."""
    top_img: Image.Image | None = None
    bot_img: Image.Image | None = None
    src_rel = ""
    raw_size = (0, 0)

    sid = scene.get("id", "")
    default_rel = f"{sid}.png" if sid and (base_dir / f"{sid}.png").is_file() else ""
    img_field = scene.get("image") or scene.get("file") or scene.get("path") or default_rel
    raw_rel = scene.get("raw_image") or img_field
    dual_rel = scene.get("dual_image") or img_field
    raw_top_rel = scene.get("raw_top")
    raw_bot_rel = scene.get("raw_bottom")

    if raw_rel and (base_dir / raw_rel).is_file():
        with Image.open(base_dir / raw_rel) as im:
            raw_size = im.size

    if raw_top_rel and raw_bot_rel:
        tp, bp = base_dir / raw_top_rel, base_dir / raw_bot_rel
        if tp.is_file() and bp.is_file():
            top_img = Image.open(tp).convert("RGB")
            bot_img = Image.open(bp).convert("RGB")
            src_rel = raw_rel or raw_top_rel

    if top_img is None and scene.get("top_rect") and scene.get("bottom_rect"):
        img_rel = dual_rel if (dual_rel and (base_dir / dual_rel).is_file()) else raw_rel
        p = base_dir / img_rel
        if p.is_file():
            with Image.open(p).convert("RGB") as im:
                if raw_size == (0, 0):
                    raw_size = im.size
                tx, ty, tw, th = [int(v) for v in scene["top_rect"]]
                bx, by, bw, bh = [int(v) for v in scene["bottom_rect"]]
                top_img = im.crop((tx, ty, tx + tw, ty + th))
                bot_img = im.crop((bx, by, bx + bw, by + bh))
                src_rel = img_rel

    if top_img is None:
        img_rel = dual_rel if (dual_rel and (base_dir / dual_rel).is_file()) else raw_rel
        p = base_dir / img_rel
        if not p.is_file():
            raise FileNotFoundError(f"Missing scene image under {base_dir}: {scene}")
        with Image.open(p).convert("RGB") as im:
            if raw_size == (0, 0):
                raw_size = im.size
            w, h = im.size
            if h >= w:
                half = h // 2
                top_img = im.crop((0, 0, w, half))
                bot_img = im.crop((0, h - half, w, h))
            else:
                half = w // 2
                top_img = im.crop((0, 0, half, h))
                bot_img = im.crop((w - half, 0, w, h))
            src_rel = img_rel

    assert top_img is not None and bot_img is not None
    top_norm = top_img.resize((NORM_W, NORM_H), Image.Resampling.NEAREST)
    bot_norm = bot_img.resize((NORM_W, NORM_H), Image.Resampling.NEAREST)
    return top_norm, bot_norm, src_rel, raw_size


def screen_stats(img: Image.Image) -> dict[str, Any]:
    stat = ImageStat.Stat(img)
    luma = ImageStat.Stat(img.convert("L"))
    colors = img.getcolors(maxcolors=65536)
    unique_colors = len(colors) if colors is not None else 65536
    return {
        "mean_luma": round(luma.mean[0], 2),
        "std_luma": round(luma.stddev[0], 2),
        "mean_rgb": [round(v, 1) for v in stat.mean],
        "unique_colors": unique_colors,
        "is_blank": luma.stddev[0] < 1.0 and unique_colors <= 2,
    }


def pair_metrics(a: Image.Image, b: Image.Image) -> dict[str, float]:
    """Compute objective diagnostic differences between two normalized screens."""
    diff = ImageChops.difference(a, b)
    stat = ImageStat.Stat(diff)
    mae = sum(stat.mean) / 3.0
    rmse = math.sqrt(sum(v * v for v in stat.rms) / 3.0)

    # Coarse 16x12 block-luminance correlation (resistant to minor sub-pixel/palette shifts)
    ag = list(a.convert("L").resize((16, 12), Image.Resampling.BOX).getdata())
    bg = list(b.convert("L").resize((16, 12), Image.Resampling.BOX).getdata())
    ma = sum(ag) / len(ag)
    mb = sum(bg) / len(bg)
    va = sum((x - ma) ** 2 for x in ag)
    vb = sum((y - mb) ** 2 for y in bg)
    if va > 1e-6 and vb > 1e-6:
        corr = sum((x - ma) * (y - mb) for x, y in zip(ag, bg)) / math.sqrt(va * vb)
    else:
        corr = 1.0 if abs(ma - mb) < 1.0 else 0.0

    # Fraction of pixels with noticeable delta (>16/255 in grayscale diff)
    gdiff = diff.convert("L")
    hist = gdiff.histogram()
    total = sum(hist)
    changed_pct = 100.0 * sum(hist[17:]) / total if total else 0.0

    return {
        "rgb_mae": round(mae, 2),
        "rgb_rmse": round(rmse, 2),
        "luma_delta": round(mb - ma, 2),
        "block_corr": round(corr, 3),
        "pct_pixels_delta_gt16": round(changed_pct, 2),
    }


def stack_dual(top: Image.Image, bot: Image.Image) -> Image.Image:
    canvas = Image.new("RGB", (NORM_W, STACK_H), (20, 24, 32))
    canvas.paste(top, (0, 0))
    canvas.paste(bot, (0, NORM_H + SCREEN_GAP))
    return canvas


def wrap_line(text: str, max_chars: int) -> list[str]:
    text = " ".join(str(text).split())
    if not text:
        return []
    words = text.split(" ")
    lines: list[str] = []
    cur = ""
    for w in words:
        if not cur:
            cur = w
        elif len(cur) + 1 + len(w) <= max_chars:
            cur += " " + w
        else:
            lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines


def render_side_by_side(
    scene_id: str,
    label: str,
    left_label: str,
    right_label: str,
    left_stack: Image.Image,
    right_stack: Image.Image,
    left_meta: str,
    right_meta: str,
    footer_lines: list[str],
) -> Image.Image:
    pad = 20
    col_gap = 28
    header_h = 68
    sub_h = 44
    footer_h = max(72, 22 + 18 * len(footer_lines))

    total_w = pad * 2 + NORM_W * 2 + col_gap
    total_h = header_h + sub_h + STACK_H + footer_h + pad

    img = Image.new("RGB", (total_w, total_h), (18, 21, 28))
    draw = ImageDraw.Draw(img)

    f_title = load_font(20)
    f_sub = load_font(15)
    f_meta = load_mono_font(12)

    # Header band
    draw.rectangle([0, 0, total_w, header_h], fill=(28, 34, 46))
    draw.text((pad, 14), f"HeartGold Comparison: {scene_id}  —  {label}", fill=(244, 246, 250), font=f_title)
    draw.text(
        (pad, 42),
        "Comparable 2x native DS dual screens (512x384 top + 512x384 bottom, nearest-neighbor). Raw captures preserved separately.",
        fill=(165, 178, 198),
        font=f_meta,
    )

    lx = pad
    rx = pad + NORM_W + col_gap
    sy = header_h + 8

    draw.text((lx, sy), left_label, fill=(255, 206, 102), font=f_sub)
    draw.text((lx, sy + 20), left_meta[:64], fill=(175, 186, 204), font=f_meta)

    draw.text((rx, sy), right_label, fill=(116, 212, 255), font=f_sub)
    draw.text((rx, sy + 20), right_meta[:64], fill=(175, 186, 204), font=f_meta)

    iy = header_h + sub_h
    # Borders around each dual-screen column
    draw.rectangle([lx - 2, iy - 2, lx + NORM_W + 1, iy + STACK_H + 1], outline=(72, 84, 108), width=2)
    draw.rectangle([rx - 2, iy - 2, rx + NORM_W + 1, iy + STACK_H + 1], outline=(72, 84, 108), width=2)
    img.paste(left_stack, (lx, iy))
    img.paste(right_stack, (rx, iy))

    # Subtle screen labels on left edge divider
    fy = iy + STACK_H + 12
    draw.rectangle([pad, fy - 4, total_w - pad, total_h - pad + 4], fill=(24, 28, 38), outline=(52, 60, 78))
    ty = fy + 4
    for line in footer_lines:
        draw.text((pad + 10, ty), line, fill=(212, 220, 232), font=f_meta)
        ty += 18

    return img


def normalize_clock(value: Any) -> str | None:
    if not isinstance(value, str) or ":" not in value:
        return None
    parts = value.strip().split("T")[-1].split(":")
    if len(parts) >= 2 and parts[0].isdigit() and parts[1].isdigit():
        return f"{int(parts[0]):02d}:{int(parts[1]):02d}"
    return value.strip()


def normalize_walk_seq(value: Any) -> str | None:
    if isinstance(value, list):
        tokens = [str(x).strip().lower() for x in value if str(x).strip()]
        return " ".join(tokens) if tokens else None
    if isinstance(value, str):
        tokens = [t.lower() for t in value.replace(",", " ").split() if t]
        return " ".join(tokens) if tokens else None
    return None


def verify_metadata_match(
    melon_manifest: dict[str, Any], love_manifest: dict[str, Any]
) -> tuple[dict[str, Any], list[str]]:
    """Verify matched run metadata (trainer, name, clock, walk_seq) agree."""
    normalizers = {
        "trainer": lambda v: v.strip().lower() if isinstance(v, str) and v.strip() else None,
        "name": lambda v: v.strip() if isinstance(v, str) and v.strip() else None,
        "clock": normalize_clock,
        "walk_seq": normalize_walk_seq,
    }
    checked: dict[str, Any] = {}
    mismatches: list[str] = []
    for field, norm in normalizers.items():
        mv = norm(melon_manifest.get(field))
        lv = norm(love_manifest.get(field))
        checked[field] = {"melonds": mv, "love": lv, "match": mv == lv}
        if mv is not None or lv is not None:
            if mv != lv:
                mismatches.append(f"{field}: melonDS={mv!r} vs LÖVE={lv!r}")
    return checked, mismatches


def main() -> int:
    parser = argparse.ArgumentParser(description="Compare melonDS and LÖVE dual-screen HeartGold captures.")
    parser.add_argument("--melonds-dir", required=True, help="Directory with melonDS captures and milestones.json")
    parser.add_argument("--love-dir", required=True, help="Directory with LÖVE captures and milestones.json")
    parser.add_argument("--out-dir", required=True, help="Writable output directory for comparison images and reports")
    parser.add_argument(
        "--required-scenes",
        default="title,bedroom_start,bedroom_walk",
        help="Comma-separated scene IDs required on both sides (default: title,bedroom_start,bedroom_walk)",
    )
    parser.add_argument(
        "--allow-blank",
        action="append",
        default=[],
        help="Explicitly allow an intentionally blank/dark screen, formatted as <engine>:<scene>:<top|bottom>",
    )
    args = parser.parse_args()

    melon_dir = Path(args.melonds_dir)
    love_dir = Path(args.love_dir)
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    required_scenes = [s.strip() for s in args.required_scenes.split(",") if s.strip()]
    allow_blank = {item.strip().lower() for item in args.allow_blank if item.strip()}

    melon_manifest = load_manifest(melon_dir, "melonds")
    love_manifest = load_manifest(love_dir, "love")

    metadata_check, metadata_mismatches = verify_metadata_match(melon_manifest, love_manifest)
    if metadata_mismatches:
        for msg in metadata_mismatches:
            sys.stderr.write(f"error: metadata mismatch ({msg})\n")
        return 3

    melon_by_id = {s["id"]: s for s in melon_manifest.get("scenes", []) if "id" in s}
    love_by_id = {s["id"]: s for s in love_manifest.get("scenes", []) if "id" in s}

    ordered_ids = [s["id"] for s in love_manifest.get("scenes", []) if s.get("id") in melon_by_id]
    for s in melon_manifest.get("scenes", []):
        sid = s.get("id")
        if sid and sid in love_by_id and sid not in ordered_ids:
            ordered_ids.append(sid)

    melon_only = sorted(set(melon_by_id) - set(love_by_id))
    love_only = sorted(set(love_by_id) - set(melon_by_id))

    failures: list[str] = []
    for req in required_scenes:
        if req not in melon_by_id:
            failures.append(f"required scene {req!r} missing from melonDS")
        if req not in love_by_id:
            failures.append(f"required scene {req!r} missing from LÖVE")
    if melon_only:
        failures.append(f"scenes present only in melonDS: {', '.join(melon_only)}")
    if love_only:
        failures.append(f"scenes present only in LÖVE: {', '.join(love_only)}")

    if not ordered_ids:
        for msg in failures or [
            f"no matching scene IDs between melonDS ({sorted(melon_by_id)}) and LÖVE ({sorted(love_by_id)})"
        ]:
            sys.stderr.write(f"error: {msg}\n")
        return 2

    scene_reports: list[dict[str, Any]] = []
    normalized_cache: dict[str, dict[str, tuple[Image.Image, Image.Image]]] = {"melonds": {}, "love": {}}
    side_by_side_thumbs: list[Image.Image] = []
    warnings: list[str] = []

    melon_title = melon_manifest.get("engine_label") or f"melonDS ({melon_manifest.get('version', 'US ROM')})"
    love_title = love_manifest.get("engine_label") or f"Gen1Recomp Lua (LÖVE {love_manifest.get('version', '')})".strip()

    for sid in ordered_ids:
        ms = melon_by_id[sid]
        ls = love_by_id[sid]
        label = ls.get("label") or ms.get("label") or sid

        m_top, m_bot, m_src, m_raw_sz = extract_dual_screens(melon_dir, ms)
        l_top, l_bot, l_src, l_raw_sz = extract_dual_screens(love_dir, ls)

        normalized_cache["melonds"][sid] = (m_top, m_bot)
        normalized_cache["love"][sid] = (l_top, l_bot)

        m_top_st, m_bot_st = screen_stats(m_top), screen_stats(m_bot)
        l_top_st, l_bot_st = screen_stats(l_top), screen_stats(l_bot)

        for eng, scr_name, st in (
            ("melonds", "top", m_top_st),
            ("melonds", "bottom", m_bot_st),
            ("love", "top", l_top_st),
            ("love", "bottom", l_bot_st),
        ):
            if st["is_blank"]:
                key = f"{eng}:{sid}:{scr_name}".lower()
                if key in allow_blank:
                    warnings.append(f"{sid}: {eng} {scr_name} screen is blank (explicitly allowed via --allow-blank)")
                else:
                    failures.append(f"{sid}: {eng} {scr_name} screen is blank (std_luma={st['std_luma']}, colors={st['unique_colors']})")

        top_diff = pair_metrics(m_top, l_top)
        bot_diff = pair_metrics(m_bot, l_bot)

        m_meta = f"raw {m_raw_sz[0]}x{m_raw_sz[1]} | {ms.get('inputs', '')}"
        pos_str = f"map {ls['map']} ({ls['x']},{ls['z']} {ls.get('dir','')})" if ls.get("map") is not None else "title"
        l_meta = f"raw {l_raw_sz[0]}x{l_raw_sz[1]} | {pos_str}"

        footer = [
            f"TOP screen (diagnostic, distinct renderers):  RGB MAE={top_diff['rgb_mae']}  block_corr={top_diff['block_corr']}  luma_delta={top_diff['luma_delta']:+.1f}  changed(>16)={top_diff['pct_pixels_delta_gt16']}%",
            f"BOTTOM screen (diagnostic, distinct renderers): RGB MAE={bot_diff['rgb_mae']}  block_corr={bot_diff['block_corr']}  luma_delta={bot_diff['luma_delta']:+.1f}  changed(>16)={bot_diff['pct_pixels_delta_gt16']}%",
        ]
        if ms.get("notes"):
            footer.extend(wrap_line("melonDS: " + str(ms["notes"]), 135))
        if ls.get("notes"):
            footer.extend(wrap_line("LÖVE: " + str(ls["notes"]), 135))

        comp_img = render_side_by_side(
            sid,
            label,
            melon_title,
            love_title,
            stack_dual(m_top, m_bot),
            stack_dual(l_top, l_bot),
            m_meta,
            l_meta,
            footer,
        )
        comp_path = out_dir / f"compare_{sid}.png"
        comp_img.save(comp_path)
        side_by_side_thumbs.append(comp_img)

        scene_reports.append(
            {
                "id": sid,
                "label": label,
                "compare_image": comp_path.name,
                "melonds": {
                    "source": m_src,
                    "raw_size": list(m_raw_sz),
                    "inputs": ms.get("inputs", ""),
                    "notes": ms.get("notes", ""),
                    "top": m_top_st,
                    "bottom": m_bot_st,
                },
                "love": {
                    "source": l_src,
                    "raw_size": list(l_raw_sz),
                    "inputs": ls.get("inputs", ""),
                    "notes": ls.get("notes", ""),
                    "map": ls.get("map"),
                    "x": ls.get("x"),
                    "z": ls.get("z"),
                    "dir": ls.get("dir"),
                    "top": l_top_st,
                    "bottom": l_bot_st,
                },
                "diagnostics": {
                    "top": top_diff,
                    "bottom": bot_diff,
                },
            }
        )

    # Check genuine bedroom walking delta between bedroom_start and bedroom_walk
    movement_check: dict[str, Any] = {}
    start_key = next((k for k in ("bedroom_start", "02_bedroom_start") if k in ordered_ids), None)
    walk_key = next((k for k in ("bedroom_walk", "03_bedroom_walk") if k in ordered_ids), None)
    if start_key and walk_key:
        for eng in ("melonds", "love"):
            t0, _ = normalized_cache[eng][start_key]
            t1, _ = normalized_cache[eng][walk_key]
            delta = pair_metrics(t0, t1)
            moved = delta["pct_pixels_delta_gt16"] > 0.2
            movement_check[eng] = {
                "top_screen_moved": moved,
                "pct_pixels_delta_gt16": delta["pct_pixels_delta_gt16"],
                "rgb_mae": delta["rgb_mae"],
            }
            if not moved:
                failures.append(
                    f"{eng}: top screen did not move between {start_key} and {walk_key} "
                    f"(changed={delta['pct_pixels_delta_gt16']}%, rgb_mae={delta['rgb_mae']})"
                )
    elif "bedroom_start" in required_scenes or "bedroom_walk" in required_scenes:
        failures.append("bedroom movement check could not run (bedroom_start or bedroom_walk missing)")

    # Overview sheet combining all side-by-side cards (scaled down 50% if multiple)
    if side_by_side_thumbs:
        scale = 0.5 if len(side_by_side_thumbs) > 1 else 1.0
        scaled = [
            im.resize((int(im.width * scale), int(im.height * scale)), Image.Resampling.LANCZOS)
            for im in side_by_side_thumbs
        ]
        gap = 16
        ov_w = max(im.width for im in scaled) + gap * 2
        ov_h = sum(im.height for im in scaled) + gap * (len(scaled) + 1)
        ov = Image.new("RGB", (ov_w, ov_h), (12, 14, 20))
        y = gap
        for im in scaled:
            ov.paste(im, ((ov_w - im.width) // 2, y))
            y += im.height + gap
        ov.save(out_dir / "overview.png")

    summary = {
        "passed": len(failures) == 0,
        "melonds_engine": melon_title,
        "love_engine": love_title,
        "metadata_check": metadata_check,
        "required_scenes": required_scenes,
        "matched_scenes": ordered_ids,
        "melonds_only_scenes": melon_only,
        "love_only_scenes": love_only,
        "movement_check": movement_check,
        "failures": failures,
        "warnings": warnings,
        "scenes": scene_reports,
    }
    (out_dir / "summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")

    md = [
        "# HeartGold OrbStack Comparison Report",
        "",
        f"- **Status**: {'PASS' if not failures else 'FAIL'}",
        f"- **Reference**: {melon_title}",
        f"- **Native Lua**: {love_title}",
        f"- **Matched scenes**: {', '.join(ordered_ids)}",
    ]
    if melon_only:
        md.append(f"- **melonDS-only scenes**: {', '.join(melon_only)}")
    if love_only:
        md.append(f"- **LÖVE-only scenes**: {', '.join(love_only)}")
    if movement_check:
        md.append("")
        md.append("## Bedroom Walking Verification (`bedroom_start` -> `bedroom_walk`)")
        for eng, chk in movement_check.items():
            md.append(
                f"- **{eng}**: moved={chk['top_screen_moved']} "
                f"(top screen pixels changed >16: {chk['pct_pixels_delta_gt16']}%, RGB MAE={chk['rgb_mae']})"
            )
    md.append("")
    md.append("## Scene Diagnostics (Distinct Renderers — Informational Only)")
    md.append("")
    md.append("| Scene | Image | Top RGB MAE | Top Block Corr | Bottom RGB MAE | Bottom Block Corr |")
    md.append("| --- | --- | ---: | ---: | ---: | ---: |")
    for sr in scene_reports:
        td, bd = sr["diagnostics"]["top"], sr["diagnostics"]["bottom"]
        md.append(
            f"| `{sr['id']}` ({sr['label']}) | `{sr['compare_image']}` "
            f"| {td['rgb_mae']} | {td['block_corr']} | {bd['rgb_mae']} | {bd['block_corr']} |"
        )
    if failures:
        md.append("")
        md.append("## Verification Failures")
        for fmsg in failures:
            md.append(f"- {fmsg}")
    if warnings:
        md.append("")
        md.append("## Warnings")
        for w in warnings:
            md.append(f"- {w}")
    (out_dir / "report.md").write_text("\n".join(md) + "\n", encoding="utf-8")

    print(f"compare_images: generated {len(scene_reports)} side-by-side image(s) in {out_dir}")
    for w in warnings:
        print(f"warning: {w}", file=sys.stderr)
    if failures:
        for fmsg in failures:
            print(f"FAIL: {fmsg}", file=sys.stderr)
        return 4
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
