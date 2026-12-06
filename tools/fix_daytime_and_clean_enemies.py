#!/usr/bin/env python3
"""
1. Re-export ALL 3 enemies (both HD original & Pixel-Cooked) with strict frame filtering
   to eliminate dismembered body parts (L_Arm/R_Arm/Head/Armer), un-numbered concept sprites,
   and separate VFX sprites that caused animation tearing/glitches.
2. Generate 512x288 (Blasphemous-ratio) BRIGHT DAYTIME parallax sky & vista layers.
3. Generate bright sunlit daytime Tao-punk tileset + normal map.
"""
import os
import re
import sys
import json
import math
import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, r"D:\Evironment\PixelCook")
import pixelcook as pc

sys.path.insert(0, r"d:\Evironment\NineSolsPixel\tools")
import prepare_assets as pa
import prepare_hd_enemies_and_brighten as hd_mod

PROJ_ROOT = r"d:\Evironment\NineSolsPixel"


def filter_clean_frames(atlas_stem: str, entries: list) -> list:
    """Keep ONLY genuine sequential character animation frames — drop body parts, VFX, and un-numbered concept sprites."""
    # Exclude obvious VFX or body-part sprites
    bad_tokens = ("effect_", "l_arm", "r_arm", "head", "armer", "weapon")
    cleaned = [
        e for e in entries
        if not any(tok in e["name"].lower() for tok in bad_tokens)
    ]
    # Keep only entries ending with a clean integer frame index (e.g. idle0..idle5, ForwardAttack0..12),
    # excluding sub-variant suffixes like "_1"
    numbered = [e for e in cleaned if re.search(r"(?<!_)\d+$", e["name"])]
    if numbered:
        return numbered
    # Fallback (e.g. SpearMan_idle where only the full-body sprite exists without a number):
    exact = [e for e in cleaned if e["name"].lower() == atlas_stem.lower()]
    return exact if exact else cleaned[:1]


def reexport_clean_enemies():
    print("[1/3] Re-exporting 100% glitch-free HD & Pixel-Cooked enemies...")
    palette = pa.hex_to_palette(pa.ENEMY_PALETTE_HEX)

    enemies = {
        "minion": {
            "px_size": (56, 56),
            "hd_size": (224, 224),
            "states": [
                ("Idle", "StealthGameMonster_Minion_idle", 10),
                ("Walk", "StealthGameMonster_Minion_Walking", 12),
                ("Attack", "StealthGameMonster_Minion_ForwardAttack", 16),
                ("Parry", "StealthGameMonster_Minion_Parry", 12),
                ("Stun", "StealthGameMonster_Minion_FooStun", 10),
                ("Hurt", "StealthGameMonster_Minion_BigHurt", 12),
            ],
        },
        "spearman": {
            "px_size": (72, 56),
            "hd_size": (288, 224),
            "states": [
                ("Idle", "StealthGameMonster_SpearMan_idle", 8),
                ("Walk", "StealthGameMonster_SpearMan_walk", 12),
                ("Attack", "StealthGameMonster_Spearman_ForwardAttack", 16),
                ("Roll", "StealthGameMonster_Spearman_RollThrough", 14),
                ("Hurt", "StealthGameMonster_SpearMan_hurt", 12),
                ("BigHurt", "StealthGameMonster_Spearman_BigHurt", 12),
            ],
        },
        "gunboy": {
            "px_size": (56, 56),
            "hd_size": (224, 224),
            "states": [
                ("Idle", "StealthGameMonster_GunBoy_idle", 10),
                ("Walk", "StealthGameMonster_GunBoy_Walking", 12),
                ("Run", "StealthGameMonster_GunBoy_Run", 14),
                ("Shoot", "StealthGameMonster_GunBoy_ShooAttack", 14),
                ("Melee", "StealthGameMonster_GunBoy_ForwardAttack", 14),
                ("Hurt", "StealthGameMonster_GunBoy_hurt", 12),
            ],
        },
    }

    for ename, cfg in enemies.items():
        pw, ph = cfg["px_size"]
        hw, hh = cfg["hd_size"]
        px_dir = os.path.join(PROJ_ROOT, "assets", "sprites", "enemies", ename)
        px_norm = os.path.join(px_dir, "normals")
        hd_dir = os.path.join(PROJ_ROOT, "assets", "sprites", "enemies_hd", ename)
        os.makedirs(px_norm, exist_ok=True)
        os.makedirs(hd_dir, exist_ok=True)

        px_manifest = {"enemy": ename, "frame_size": [pw, ph], "states": []}
        hd_manifest = {"enemy": ename, "frame_size": [hw, hh], "hd_scale_in_game": 0.25, "states": []}

        for label, atlas_stem, fps in cfg["states"]:
            raw_entries = pa.extract_state_frames(atlas_stem)
            entries = filter_clean_frames(atlas_stem, raw_entries)

            cxs = [e["off_x"] + e["w"] * 0.5 for e in entries]
            bys = [e["off_y"] for e in entries]
            ref_cx = float(np.median(cxs))
            ref_by = float(np.percentile(bys, 15))
            n = len(entries)

            # 1) HD original sheet
            hd_frames = [hd_mod.pack_hd_frame(e, hw, hh, ref_cx, ref_by) for e in entries]
            hd_sheet = Image.new("RGBA", (hw * n, hh), (0, 0, 0, 0))
            for i, fr in enumerate(hd_frames):
                hd_sheet.paste(fr, (i * hw, 0))
            hd_sheet.save(os.path.join(hd_dir, f"{label}_sheet.png"))
            hd_manifest["states"].append({
                "state": label, "atlas": atlas_stem, "frames": n, "fps": fps, "sheet": f"{label}_sheet.png"
            })

            # 2) Pixel-cooked sheet + normal map
            px_frames = [pa.cook_frame(e, palette, pw, ph, ref_cx, ref_by) for e in entries]
            px_sheet = np.zeros((ph, pw * n, 4), dtype=np.uint8)
            for i, fr in enumerate(px_frames):
                px_sheet[:, i * pw : (i + 1) * pw] = fr
            Image.fromarray(px_sheet, "RGBA").save(os.path.join(px_dir, f"{label}_sheet.png"))
            norm = pa.generate_outline_normal_map(px_sheet, bevel=4.5, detail=1.0)
            Image.fromarray(norm, "RGBA").save(os.path.join(px_norm, f"{label}_normal.png"))
            px_manifest["states"].append({
                "state": label, "atlas": atlas_stem, "frames": n, "fps": fps,
                "sheet": f"{label}_sheet.png", "normal": f"normals/{label}_normal.png"
            })
            print(f"    {ename:9s} | {label:8s}: kept {n:2d}/{len(raw_entries):2d} clean frames")

        with open(os.path.join(px_dir, "manifest.json"), "w", encoding="utf-8") as f:
            json.dump(px_manifest, f, indent=2)
        with open(os.path.join(hd_dir, "manifest.json"), "w", encoding="utf-8") as f:
            json.dump(hd_manifest, f, indent=2)


def generate_daytime_tileset():
    print("[2/3] Generating bright sunlit daytime Tao-punk tileset...")
    env_dir = os.path.join(PROJ_ROOT, "assets", "environment")
    TS = 16
    img = Image.new("RGBA", (TS * 8, TS * 2), (0, 0, 0, 0))
    px = img.load()
    rng = np.random.default_rng(42)

    def fill_tile(tx, ty, col):
        for y in range(TS):
            for x in range(TS):
                px[tx * TS + x, ty * TS + y] = col

    def draw_stone_bricks(tx, ty, base, hi, lo, mortar, top_trim=None, jade_moss=False):
        fill_tile(tx, ty, base)
        ox, oy = tx * TS, ty * TS
        for x in range(TS):
            px[ox + x, oy + 7] = mortar
            px[ox + x, oy + 15] = mortar
        for y in range(0, 7):
            px[ox + 7, oy + y] = mortar
        for y in range(8, 15):
            px[ox + 15, oy + y] = mortar
            px[ox + 0, oy + y] = mortar
        for x in range(TS):
            if px[ox + x, oy + 1] != mortar:
                px[ox + x, oy + 1] = hi
            if px[ox + x, oy + 8] != mortar:
                px[ox + x, oy + 8] = hi
            if px[ox + x, oy + 6] != mortar:
                px[ox + x, oy + 6] = lo
            if px[ox + x, oy + 14] != mortar:
                px[ox + x, oy + 14] = lo
        for _ in range(18):
            rx, ry = int(rng.integers(1, TS - 1)), int(rng.integers(1, TS - 1))
            if px[ox + rx, oy + ry] == base:
                px[ox + rx, oy + ry] = lo if rng.random() < 0.5 else hi
        if top_trim:
            for x in range(TS):
                px[ox + x, oy + 0] = (46, 38, 48, 255)
                px[ox + x, oy + 1] = top_trim[0]
                px[ox + x, oy + 2] = top_trim[1]
                px[ox + x, oy + 3] = mortar
        if jade_moss:
            for x in range(TS):
                depth = 2 + int((math.sin(x * 0.9) + 1.0) * 1.4)
                for y in range(1, depth + 1):
                    px[ox + x, oy + y] = (128, 218, 178, 255) if y == 1 else (72, 162, 136, 255)

    # Sunlit warm limestone / slate + gold bronze trim
    draw_stone_bricks(0, 0, (124, 122, 138, 255), (156, 154, 172, 255), (96, 94, 112, 255), (62, 60, 76, 255),
                      top_trim=((234, 192, 116, 255), (184, 138, 78, 255)))
    draw_stone_bricks(1, 0, (112, 110, 128, 255), (140, 138, 156, 255), (86, 84, 102, 255), (56, 54, 70, 255))
    draw_stone_bricks(2, 0, (124, 122, 138, 255), (156, 154, 172, 255), (96, 94, 112, 255), (62, 60, 76, 255), jade_moss=True)
    draw_stone_bricks(3, 0, (116, 114, 132, 255), (146, 144, 162, 255), (90, 88, 106, 255), (58, 56, 72, 255))
    for y in range(TS):
        px[3 * TS + 0, y] = (46, 38, 48, 255)
        px[3 * TS + 1, y] = (224, 178, 108, 255)
        px[3 * TS + 2, y] = (164, 122, 74, 255)
    draw_stone_bricks(4, 0, (116, 114, 132, 255), (146, 144, 162, 255), (90, 88, 106, 255), (58, 56, 72, 255))
    for y in range(TS):
        px[4 * TS + 15, y] = (46, 38, 48, 255)
        px[4 * TS + 14, y] = (224, 178, 108, 255)
        px[4 * TS + 13, y] = (164, 122, 74, 255)
    for y in range(TS):
        for x in range(2, 14):
            c = (152, 114, 80, 255)
            if x in (2, 13):
                c = (46, 38, 48, 255)
            elif x in (3, 4):
                c = (234, 192, 118, 255)
            elif x in (5, 6):
                c = (192, 144, 92, 255)
            elif x in (11, 12):
                c = (106, 78, 56, 255)
            if y in (0, 8) and 3 <= x <= 12:
                c = (252, 224, 158, 255)
            px[5 * TS + x, y] = c
    for y in range(TS):
        for x in range(1, 15):
            if y < 5:
                c = (234, 192, 118, 255) if y in (1, 2) else (168, 122, 76, 255)
                if y == 0 or x in (1, 14):
                    c = (46, 38, 48, 255)
                px[6 * TS + x, y] = c
            elif 2 <= x <= 13:
                px[6 * TS + x, y] = px[5 * TS + x, y]
    for y in range(0, 7):
        for x in range(TS):
            if y == 0 or y == 6:
                c = (46, 38, 48, 255)
            elif y == 1:
                c = (242, 192, 124, 255)
            elif y in (2, 3):
                c = (196, 134, 82, 255)
            else:
                c = (134, 86, 56, 255)
            if x in (3, 12) and 1 <= y <= 5:
                c = (252, 224, 158, 255)
            px[7 * TS + x, y] = c

    # Row 1: Recessed daytime shaded temple background walls (distinct from foreground, bright & readable)
    draw_stone_bricks(0, 1, (76, 84, 104, 255), (94, 102, 124, 255), (60, 68, 86, 255), (44, 50, 66, 255))
    draw_stone_bricks(1, 1, (76, 84, 104, 255), (94, 102, 124, 255), (60, 68, 86, 255), (44, 50, 66, 255))
    for x in range(TS):
        px[1 * TS + x, TS + 7] = (72, 168, 152, 255)
        px[1 * TS + x, TS + 8] = (142, 232, 210, 255)
    draw_stone_bricks(2, 1, (108, 78, 92, 255), (138, 102, 118, 255), (82, 58, 70, 255), (54, 38, 48, 255))
    for x in range(2, 14):
        px[2 * TS + x, TS + 7] = (252, 108, 88, 255)
    fill_tile(3, 1, (64, 56, 72, 255))
    for y in range(TS):
        for x in range(TS):
            if x % 4 == 0 or y % 4 == 0:
                px[3 * TS + x, TS + y] = (114, 100, 122, 255)
    draw_stone_bricks(6, 1, (84, 104, 122, 255), (112, 134, 154, 255), (64, 80, 96, 255), (44, 56, 70, 255))
    draw_stone_bricks(7, 1, (112, 110, 128, 255), (140, 138, 156, 255), (86, 84, 102, 255), (56, 54, 70, 255))
    for x in range(TS):
        px[7 * TS + x, TS + 14] = (164, 122, 74, 255)
        px[7 * TS + x, TS + 15] = (46, 38, 48, 255)

    img.save(os.path.join(env_dir, "tileset_taopunk.png"))
    ts_norm = pa.generate_outline_normal_map(np.array(img, dtype=np.uint8), bevel=3.0, detail=1.4)
    Image.fromarray(ts_norm, "RGBA").save(os.path.join(env_dir, "tileset_taopunk_normal.png"))


def generate_daytime_parallax_512x288():
    print("[3/3] Generating 512x288 BRIGHT DAYTIME parallax sky & vista layers...")
    env_dir = os.path.join(PROJ_ROOT, "assets", "environment")
    W, H = 512, 288

    # Crisp sunlit daytime Kunlun sky
    sky = Image.new("RGB", (W, H))
    spx = sky.load()
    stops = [
        (0.0, (92, 158, 212)),
        (0.38, (132, 192, 228)),
        (0.72, (182, 222, 232)),
        (0.90, (218, 236, 220)),
        (1.0, (236, 240, 214)),
    ]
    for y in range(H):
        t = y / (H - 1)
        for i in range(len(stops) - 1):
            t0, c0 = stops[i]
            t1, c1 = stops[i + 1]
            if t0 <= t <= t1:
                f = (t - t0) / max(t1 - t0, 1e-6)
                r = int(round(c0[0] + (c1[0] - c0[0]) * f))
                g = int(round(c0[1] + (c1[1] - c0[1]) * f))
                b = int(round(c0[2] + (c1[2] - c0[2]) * f))
                for x in range(W):
                    spx[x, y] = (r, g, b)
                break
    d = ImageDraw.Draw(sky)
    # Warm daytime sun + soft halo + bright clouds
    d.ellipse([378, 26, 434, 82], fill=(242, 244, 218))
    d.ellipse([388, 36, 424, 72], fill=(255, 252, 232))
    for cx, cy, cw, ch in [(68, 56, 72, 18), (210, 42, 92, 20), (310, 74, 64, 15), (440, 92, 58, 14)]:
        d.ellipse([cx, cy, cx + cw, cy + ch], fill=(238, 246, 248))
        d.ellipse([cx + 12, cy - 6, cx + cw - 10, cy + ch - 4], fill=(248, 252, 252))
    sky.save(os.path.join(env_dir, "bg_sky.png"))

    # Far Sunlit Kunlun Monoliths & Mountain Ridge (512x288)
    far = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(far)
    pts = [(0, H)]
    for x in range(0, W + 1, 8):
        y = int(162 + 26 * math.sin(x * 2 * math.pi / W) + 14 * math.sin(x * 6 * math.pi / W + 1.1))
        pts.append((x, y))
    pts.append((W, H))
    d.polygon(pts, fill=(104, 146, 168, 255))
    for mx, mw, mh in [(64, 26, 128), (220, 36, 152), (392, 24, 118)]:
        d.rectangle([mx, H - mh, mx + mw, H], fill=(88, 128, 152, 255))
        d.rectangle([mx + 3, H - mh + 8, mx + mw - 3, H - mh + 12], fill=(158, 236, 218, 255))
    far.save(os.path.join(env_dir, "bg_far_monoliths.png"))

    # Mid Sunlit Taoist Pagodas & Aqueduct Arches (512x288)
    mid = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(mid)
    d.rectangle([0, 212, W, H], fill=(92, 112, 134, 255))
    for ax in range(20, W, 64):
        d.pieslice([ax, 222, ax + 36, 286], 180, 360, fill=(0, 0, 0, 0))
        d.rectangle([ax, 254, ax + 36, H], fill=(0, 0, 0, 0))
    for px0 in (112, 346):
        for tier in range(3):
            tw = 66 - tier * 12
            ty = 202 - tier * 24
            d.rectangle([px0 - tw // 2 + 5, ty, px0 + tw // 2 - 5, ty + 18], fill=(92, 112, 134, 255))
            d.polygon(
                [(px0 - tw // 2 - 6, ty + 3), (px0 + tw // 2 + 6, ty + 3),
                 (px0 + tw // 2 - 3, ty - 6), (px0 - tw // 2 + 3, ty - 6)],
                fill=(124, 142, 164, 255),
            )
            d.rectangle([px0 - 2, ty + 5, px0 + 2, ty + 12], fill=(248, 214, 128, 255))
    mid.save(os.path.join(env_dir, "bg_mid_pagodas.png"))

    # Near Sunlit Pillars & Jade Bamboo Groves (512x288)
    near = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(near)
    for bx in (32, 208, 412):
        d.rectangle([bx, 0, bx + 16, H], fill=(78, 86, 106, 255))
        d.rectangle([bx + 2, 0, bx + 5, H], fill=(116, 124, 146, 255))
    for bx in (84, 98, 280, 296, 308, 466):
        d.line([(bx, 64), (bx + 3, H)], fill=(66, 118, 108, 255), width=2)
        for by in range(78, H, 20):
            d.line([(bx - 8, by), (bx + 10, by - 5)], fill=(92, 158, 138, 255))
    near.save(os.path.join(env_dir, "bg_near_pillars.png"))


if __name__ == "__main__":
    reexport_clean_enemies()
    generate_daytime_tileset()
    generate_daytime_parallax_512x288()
    print("ALL FIXES GENERATED!")
