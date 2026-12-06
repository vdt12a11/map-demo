#!/usr/bin/env python3
"""
1. Extract original HD (non-pixelated, smooth hand-drawn) Nine Sols enemy sprites
   into assets/sprites/enemies_hd/ at 4x resolution (224x224 / 288x224) so they render
   at true crisp HD when drawn at 0.25x scale in Godot canvas_items mode.
2. Brighten the Tao-punk tileset and parallax sky/background layers so the level
   environment is vivid, well-lit, and clearly readable.
"""
import os
import sys
import json
import math
import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, r"d:\Evironment\NineSolsPixel\tools")
import prepare_assets as pa

PROJ_ROOT = r"d:\Evironment\NineSolsPixel"
NINE_SOLS_BASE = r"d:\Gaming\Asset\Nine sol\Assets_1"
HD_SCALE = 0.135 * 4.0  # Exact 4x of pixel-art scale -> 1:1 HD at 1536x864 when sprite.scale = 0.25!


def pack_hd_frame(entry, target_w, target_h, ref_cx, ref_base_y, scale=HD_SCALE):
    img = entry["img"].convert("RGBA")
    arr = np.array(img, dtype=np.uint8)
    cw, ch = entry["w"], entry["h"]
    ys, xs = np.where(arr[:, :, 3] > 8)
    if len(ys) == 0:
        return Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))

    tx0, tx1 = int(xs.min()), int(xs.max()) + 1
    ty0, ty1 = int(ys.min()), int(ys.max()) + 1
    sub_img = img.crop((tx0, ty0, tx1, ty1))
    sw, sh = tx1 - tx0, ty1 - ty0

    orig_left = entry["off_x"] + tx0
    orig_bottom = entry["off_y"] + (ch - ty1)

    usable_w = target_w - 8
    usable_h = target_h - 8
    nw = max(1, int(round(sw * scale)))
    nh = max(1, int(round(sh * scale)))
    if nw > usable_w or nh > usable_h:
        fit = min(usable_w / sw, usable_h / sh)
        nw = max(1, int(round(sw * fit)))
        nh = max(1, int(round(sh * fit)))
        eff_scale = fit
    else:
        eff_scale = scale

    # Smooth HD LANCZOS resize — preserves original Nine Sols hand-drawn line art & shading!
    resized = sub_img.resize((nw, nh), Image.Resampling.LANCZOS)

    anchor_x = target_w // 2
    ground_y = target_h - 12
    ox = int(round(anchor_x + (orig_left - ref_cx) * eff_scale))
    bottom_target = ground_y - int(round((orig_bottom - ref_base_y) * eff_scale))
    oy = bottom_target - nh

    ox = max(2, min(target_w - 2 - nw, ox))
    oy = max(2, min(target_h - 2 - nh, oy))

    canvas = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    canvas.paste(resized, (ox, oy), resized)
    return canvas


def export_hd_enemies():
    print("[1/3] Exporting original HD (non-pixelated) Nine Sols enemy sprites...")
    enemies = {
        "minion": {
            "size": (224, 224),
            "states": [
                ("Idle", "StealthGameMonster_Minion_idle", 10, 12),
                ("Walk", "StealthGameMonster_Minion_Walking", 12, 12),
                ("Attack", "StealthGameMonster_Minion_ForwardAttack", 16, 16),
                ("Parry", "StealthGameMonster_Minion_Parry", 12, 12),
                ("Stun", "StealthGameMonster_Minion_FooStun", 10, 12),
                ("Hurt", "StealthGameMonster_Minion_BigHurt", 12, 12),
            ],
        },
        "spearman": {
            "size": (288, 224),
            "states": [
                ("Idle", "StealthGameMonster_SpearMan_idle", 10, 12),
                ("Walk", "StealthGameMonster_SpearMan_walk", 12, 12),
                ("Attack", "StealthGameMonster_Spearman_ForwardAttack", 16, 16),
                ("Roll", "StealthGameMonster_Spearman_RollThrough", 14, 12),
                ("Hurt", "StealthGameMonster_SpearMan_hurt", 12, 10),
                ("BigHurt", "StealthGameMonster_Spearman_BigHurt", 12, 12),
            ],
        },
        "gunboy": {
            "size": (224, 224),
            "states": [
                ("Idle", "StealthGameMonster_GunBoy_idle", 10, 12),
                ("Walk", "StealthGameMonster_GunBoy_Walking", 12, 12),
                ("Run", "StealthGameMonster_GunBoy_Run", 14, 12),
                ("Shoot", "StealthGameMonster_GunBoy_ShooAttack", 14, 14),
                ("Melee", "StealthGameMonster_GunBoy_ForwardAttack", 14, 14),
                ("Hurt", "StealthGameMonster_GunBoy_hurt", 12, 10),
            ],
        },
    }

    for ename, cfg in enemies.items():
        tw, th = cfg["size"]
        out_dir = os.path.join(PROJ_ROOT, "assets", "sprites", "enemies_hd", ename)
        os.makedirs(out_dir, exist_ok=True)
        manifest = {"enemy": ename, "frame_size": [tw, th], "hd_scale_in_game": 0.25, "states": []}

        for label, atlas_stem, fps, max_frames in cfg["states"]:
            entries = pa.extract_state_frames(atlas_stem)
            if len(entries) > max_frames:
                idxs = np.linspace(0, len(entries) - 1, max_frames).round().astype(int)
                entries = [entries[i] for i in idxs]

            cxs = [e["off_x"] + e["w"] * 0.5 for e in entries]
            bys = [e["off_y"] for e in entries]
            ref_cx = float(np.median(cxs))
            ref_by = float(np.percentile(bys, 15))

            frames = [pack_hd_frame(e, tw, th, ref_cx, ref_by) for e in entries]
            n = len(frames)
            sheet = Image.new("RGBA", (tw * n, th), (0, 0, 0, 0))
            for i, fr in enumerate(frames):
                sheet.paste(fr, (i * tw, 0))

            sheet_name = f"{label}_sheet.png"
            sheet.save(os.path.join(out_dir, sheet_name))
            manifest["states"].append({
                "state": label,
                "atlas": atlas_stem,
                "frames": n,
                "fps": fps,
                "sheet": sheet_name,
            })
            print(f"    HD {ename:9s} | {label:8s}: {n:2d} frames ({tw}x{th})")

        with open(os.path.join(out_dir, "manifest.json"), "w", encoding="utf-8") as f:
            json.dump(manifest, f, indent=2)


def brighten_tileset():
    print("[2/3] Brightening Tao-punk tileset for high readability...")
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
                px[ox + x, oy + 0] = (24, 20, 32, 255)
                px[ox + x, oy + 1] = top_trim[0]
                px[ox + x, oy + 2] = top_trim[1]
                px[ox + x, oy + 3] = mortar
        if jade_moss:
            for x in range(TS):
                depth = 2 + int((math.sin(x * 0.9) + 1.0) * 1.4)
                for y in range(1, depth + 1):
                    px[ox + x, oy + y] = (115, 208, 185, 255) if y == 1 else (64, 142, 134, 255)

    # Brighter, crisp stone & bronze tones
    draw_stone_bricks(0, 0, (78, 76, 98, 255), (108, 106, 132, 255), (56, 54, 74, 255), (32, 30, 44, 255),
                      top_trim=((214, 168, 102, 255), (156, 114, 68, 255)))
    draw_stone_bricks(1, 0, (68, 66, 88, 255), (94, 92, 118, 255), (48, 46, 66, 255), (28, 26, 40, 255))
    draw_stone_bricks(2, 0, (78, 76, 98, 255), (108, 106, 132, 255), (56, 54, 74, 255), (32, 30, 44, 255), jade_moss=True)
    draw_stone_bricks(3, 0, (72, 70, 92, 255), (100, 98, 124, 255), (50, 48, 68, 255), (28, 26, 40, 255))
    for y in range(TS):
        px[3 * TS + 0, y] = (24, 20, 32, 255)
        px[3 * TS + 1, y] = (196, 152, 92, 255)
        px[3 * TS + 2, y] = (132, 96, 58, 255)
    draw_stone_bricks(4, 0, (72, 70, 92, 255), (100, 98, 124, 255), (50, 48, 68, 255), (28, 26, 40, 255))
    for y in range(TS):
        px[4 * TS + 15, y] = (24, 20, 32, 255)
        px[4 * TS + 14, y] = (196, 152, 92, 255)
        px[4 * TS + 13, y] = (132, 96, 58, 255)
    for y in range(TS):
        for x in range(2, 14):
            c = (112, 82, 58, 255)
            if x in (2, 13):
                c = (24, 20, 32, 255)
            elif x in (3, 4):
                c = (212, 162, 98, 255)
            elif x in (5, 6):
                c = (158, 114, 70, 255)
            elif x in (11, 12):
                c = (72, 52, 40, 255)
            if y in (0, 8) and 3 <= x <= 12:
                c = (244, 204, 132, 255)
            px[5 * TS + x, y] = c
    for y in range(TS):
        for x in range(1, 15):
            if y < 5:
                c = (212, 162, 98, 255) if y in (1, 2) else (136, 94, 58, 255)
                if y == 0 or x in (1, 14):
                    c = (24, 20, 32, 255)
                px[6 * TS + x, y] = c
            elif 2 <= x <= 13:
                px[6 * TS + x, y] = px[5 * TS + x, y]
    for y in range(0, 7):
        for x in range(TS):
            if y == 0 or y == 6:
                c = (24, 20, 32, 255)
            elif y == 1:
                c = (224, 168, 102, 255)
            elif y in (2, 3):
                c = (168, 106, 62, 255)
            else:
                c = (104, 62, 42, 255)
            if x in (3, 12) and 1 <= y <= 5:
                c = (244, 204, 132, 255)
            px[7 * TS + x, y] = c

    # Row 1: Recessed background bricks (readable dark blue-slate, not pitch black!)
    draw_stone_bricks(0, 1, (44, 46, 66, 255), (58, 62, 86, 255), (34, 36, 52, 255), (24, 24, 36, 255))
    draw_stone_bricks(1, 1, (44, 46, 66, 255), (58, 62, 86, 255), (34, 36, 52, 255), (24, 24, 36, 255))
    for x in range(TS):
        px[1 * TS + x, TS + 7] = (64, 142, 134, 255)
        px[1 * TS + x, TS + 8] = (120, 218, 198, 255)
    draw_stone_bricks(2, 1, (68, 48, 62, 255), (96, 68, 84, 255), (48, 34, 46, 255), (28, 20, 30, 255))
    for x in range(2, 14):
        px[2 * TS + x, TS + 7] = (248, 92, 78, 255)
    fill_tile(3, 1, (38, 32, 46, 255))
    for y in range(TS):
        for x in range(TS):
            if x % 4 == 0 or y % 4 == 0:
                px[3 * TS + x, TS + y] = (88, 74, 96, 255)
    for x in range(TS):
        px[4 * TS + x, TS + 6] = (24, 20, 32, 255)
        px[4 * TS + x, TS + 7] = (198, 64, 70, 255)
        px[4 * TS + x, TS + 8] = (138, 46, 52, 255)
        px[4 * TS + x, TS + 9] = (24, 20, 32, 255)
    for y in range(6, 16):
        px[4 * TS + 2, TS + y] = (138, 46, 52, 255)
        px[4 * TS + 13, TS + y] = (138, 46, 52, 255)
    draw_stone_bricks(6, 1, (54, 66, 84, 255), (76, 92, 114, 255), (38, 46, 62, 255), (24, 28, 40, 255))
    draw_stone_bricks(7, 1, (68, 66, 88, 255), (94, 92, 118, 255), (48, 46, 66, 255), (28, 26, 40, 255))
    for x in range(TS):
        px[7 * TS + x, TS + 14] = (132, 96, 58, 255)
        px[7 * TS + x, TS + 15] = (24, 20, 32, 255)

    img.save(os.path.join(env_dir, "tileset_taopunk.png"))
    ts_norm = pa.generate_outline_normal_map(np.array(img, dtype=np.uint8), bevel=3.0, detail=1.4)
    Image.fromarray(ts_norm, "RGBA").save(os.path.join(env_dir, "tileset_taopunk_normal.png"))


def brighten_parallax():
    print("[3/3] Brightening Tao-punk dusk parallax sky & vista layers...")
    env_dir = os.path.join(PROJ_ROOT, "assets", "environment")
    W, H = 384, 216

    # Luminous Kunlun jade-dusk sky
    sky = Image.new("RGB", (W, H))
    spx = sky.load()
    stops = [
        (0.0, (28, 36, 64)),
        (0.35, (44, 58, 92)),
        (0.68, (64, 98, 118)),
        (0.88, (96, 142, 146)),
        (1.0, (132, 174, 162)),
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
    d.ellipse([288, 20, 324, 56], fill=(250, 240, 212))
    d.ellipse([297, 18, 329, 50], fill=(38, 50, 82))
    rng = np.random.default_rng(7)
    for _ in range(45):
        sx, sy = int(rng.integers(0, W)), int(rng.integers(4, 92))
        spx[sx, sy] = (225, 240, 248)
    sky.save(os.path.join(env_dir, "bg_sky.png"))

    far = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(far)
    pts = [(0, H)]
    for x in range(0, W + 1, 8):
        y = int(122 + 22 * math.sin(x * 2 * math.pi / W) + 12 * math.sin(x * 6 * math.pi / W + 1.1))
        pts.append((x, y))
    pts.append((W, H))
    d.polygon(pts, fill=(46, 66, 88, 255))
    for mx, mw, mh in [(48, 22, 95), (170, 30, 115), (296, 20, 88)]:
        d.rectangle([mx, H - mh, mx + mw, H], fill=(38, 54, 76, 255))
        d.rectangle([mx + 2, H - mh + 6, mx + mw - 2, H - mh + 9], fill=(120, 218, 198, 255))
    far.save(os.path.join(env_dir, "bg_far_monoliths.png"))

    mid = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(mid)
    d.rectangle([0, 156, W, H], fill=(48, 52, 74, 255))
    for ax in range(16, W, 48):
        d.pieslice([ax, 164, ax + 28, 214], 180, 360, fill=(0, 0, 0, 0))
        d.rectangle([ax, 189, ax + 28, H], fill=(0, 0, 0, 0))
    for px0 in (84, 260):
        for tier in range(3):
            tw = 52 - tier * 10
            ty = 148 - tier * 20
            d.rectangle([px0 - tw // 2 + 4, ty, px0 + tw // 2 - 4, ty + 14], fill=(48, 52, 74, 255))
            d.polygon(
                [(px0 - tw // 2 - 4, ty + 2), (px0 + tw // 2 + 4, ty + 2),
                 (px0 + tw // 2 - 2, ty - 5), (px0 - tw // 2 + 2, ty - 5)],
                fill=(74, 80, 108, 255),
            )
            d.rectangle([px0 - 2, ty + 4, px0 + 2, ty + 10], fill=(248, 190, 96, 255))
    mid.save(os.path.join(env_dir, "bg_mid_pagodas.png"))

    near = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(near)
    for bx in (24, 156, 310):
        d.rectangle([bx, 0, bx + 14, H], fill=(38, 40, 58, 255))
        d.rectangle([bx + 2, 0, bx + 4, H], fill=(64, 66, 92, 255))
    for bx in (62, 74, 212, 224, 232, 352):
        d.line([(bx, 50), (bx + 2, H)], fill=(42, 66, 72, 255), width=2)
        for by in range(60, H, 18):
            d.line([(bx - 6, by), (bx + 8, by - 4)], fill=(58, 96, 98, 255))
    near.save(os.path.join(env_dir, "bg_near_pillars.png"))


if __name__ == "__main__":
    export_hd_enemies()
    brighten_tileset()
    brighten_parallax()
    print("DONE!")
