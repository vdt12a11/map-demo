#!/usr/bin/env python3
"""
Batch Asset Pipeline for NineSolsPixel (Godot 4.7.2):
1. Copy pre-cooked Yi 48x48 pixel sheets & generate 2D outline normal maps.
2. Extract & PixelCook 3 early-game Nine Sols enemies (Minion, Spearman, GunBoy)
   directly from Unity AssetRipper SpriteAtlases + generate their normal maps.
3. Generate Tao-punk pixel art environment tileset, normal maps, parallax layers,
   and interactive props (Root Node, lanterns, banners, gates, projectiles).
"""
import os
import sys
import re
import glob
import json
import math
import shutil
import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, r"D:\Evironment\PixelCook")
import pixelcook as pc

NINE_SOLS_BASE = r"d:\Gaming\Asset\Nine sol\Assets_1"
YI_SRC = r"d:\Evironment\Asset\NineSols_Yi_48x48"
PROJ_ROOT = r"d:\Evironment\NineSolsPixel"

GLOBAL_SCALE = 0.135  # Matches Yi's exact pixel density!

# Nine Sols Soldier / Tao-punk Enemy Palette (cohesive with nine_sols_yi.hex)
ENEMY_PALETTE_HEX = [
    "110d16",  # deep ink outline
    "1d1924",  # dark iron shadow
    "2c2938",  # slate armor dark
    "444054",  # slate armor mid
    "656078",  # slate armor light
    "8d89a0",  # steel highlight
    "c7c4d4",  # bright steel / white glint
    "f2efe9",  # pure specular
    "3b1d20",  # dark crimson cloth
    "6e2228",  # mid crimson
    "a82e34",  # bright crimson scarf/visor
    "e6483e",  # glowing red energy / unblockable
    "ff9e6b",  # orange-gold spark
    "3d2b1f",  # dark bronze
    "6b492e",  # mid bronze
    "a67542",  # bright bronze / gold trim
    "dbad65",  # pale gold
    "1c3638",  # dark jade
    "2f6462",  # mid jade
    "55a898",  # bright jade
    "9ef0d2",  # glowing cyan-jade
    "4a3b34",  # muted warm gray
    "786357",  # leather / wood
    "b09884",  # bone / parchment
]


def hex_to_palette(hex_list):
    return np.array(
        [[int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)] for h in hex_list],
        dtype=np.uint8,
    )


def natural_sort_key(name: str):
    parts = re.split(r"(\d+)", name.lower())
    return [int(p) if p.isdigit() else p for p in parts]


def find_atlas_texture(atlas_stem: str) -> str:
    pattern = os.path.join(NINE_SOLS_BASE, "Texture2D", f"*-{atlas_stem}_master_atlas-*.png")
    matches = sorted(glob.glob(pattern))
    if not matches:
        # Case-insensitive fallback
        all_pngs = glob.glob(os.path.join(NINE_SOLS_BASE, "Texture2D", "*_master_atlas-*.png"))
        needle = f"-{atlas_stem.lower()}_master_atlas-"
        matches = [p for p in all_pngs if needle in os.path.basename(p).lower()]
    if not matches:
        raise FileNotFoundError(f"No Texture2D PNG found for {atlas_stem}")
    matches.sort(key=lambda p: os.path.getsize(p), reverse=True)
    return matches[0]


def extract_state_frames(atlas_stem: str):
    atlas_json = os.path.join(NINE_SOLS_BASE, "SpriteAtlas", f"{atlas_stem}_pc_atlas.json")
    with open(atlas_json, "r", encoding="utf-8") as f:
        atlas = json.load(f)

    tex_path = find_atlas_texture(atlas_stem)
    tex_img = Image.open(tex_path).convert("RGBA")
    tw, th = tex_img.size

    names = atlas.get("m_PackedSpriteNamesToIndex", [])
    rdm = atlas.get("m_RenderDataMap", [])
    entries = []
    for name, entry in zip(names, rdm):
        val = entry["Value"]
        tr = val["m_TextureRect"]
        tro = val["m_TextureRectOffset"]
        rot = (val.get("m_SettingsRaw", 0) >> 2) & 0xF

        x0 = max(0, int(round(tr["m_X"])))
        y0_unity = int(round(tr["m_Y"]))
        w = max(1, int(round(tr["m_Width"])))
        h = max(1, int(round(tr["m_Height"])))
        y0_pil = max(0, th - (y0_unity + h))
        x1 = min(tw, x0 + w)
        y1 = min(th, y0_pil + h)

        crop = tex_img.crop((x0, y0_pil, x1, y1))
        if rot == 4:
            crop = crop.rotate(90, expand=True)

        entries.append({
            "name": name,
            "img": crop,
            "off_x": float(tro["m_X"]),
            "off_y": float(tro["m_Y"]),
            "w": crop.width,
            "h": crop.height,
        })

    entries.sort(key=lambda e: natural_sort_key(e["name"]))
    return entries


def cook_frame(entry, palette, target_w, target_h, ref_cx, ref_base_y, scale=GLOBAL_SCALE):
    arr = np.array(entry["img"], dtype=np.uint8)
    cw, ch = entry["w"], entry["h"]
    ys, xs = np.where(arr[:, :, 3] > 16)
    if len(ys) == 0:
        return np.zeros((target_h, target_w, 4), dtype=np.uint8)

    tx0, tx1 = int(xs.min()), int(xs.max()) + 1
    ty0, ty1 = int(ys.min()), int(ys.max()) + 1
    sub = arr[ty0:ty1, tx0:tx1]
    sw, sh = tx1 - tx0, ty1 - ty0

    orig_left = entry["off_x"] + tx0
    orig_bottom = entry["off_y"] + (ch - ty1)

    usable_w = target_w - 2
    usable_h = target_h - 2
    nw = max(1, int(round(sw * scale)))
    nh = max(1, int(round(sh * scale)))
    if nw > usable_w or nh > usable_h:
        fit = min(usable_w / sw, usable_h / sh)
        nw = max(1, int(round(sw * fit)))
        nh = max(1, int(round(sh * fit)))
        eff_scale = fit
    else:
        eff_scale = scale

    small = pc.downscale_pixel_perfect(sub, nw, nh, preserve_thin=True)

    anchor_x = target_w // 2
    ground_y = target_h - 3
    ox = int(round(anchor_x + (orig_left - ref_cx) * eff_scale))
    bottom_target = ground_y - int(round((orig_bottom - ref_base_y) * eff_scale))
    oy = bottom_target - nh

    ox = max(1, min(target_w - 1 - nw, ox))
    oy = max(1, min(target_h - 1 - nh, oy))

    canvas = np.zeros((target_h, target_w, 4), dtype=np.uint8)
    canvas[oy : oy + nh, ox : ox + nw] = small
    clean = pc.quantize_and_clean(canvas, palette, clean_clusters=True, min_island=2)
    final = pc.apply_outline(clean, "360-dark")
    return final


def generate_outline_normal_map(rgba_arr: np.ndarray, bevel: float = 5.0, detail: float = 1.2) -> np.ndarray:
    """
    Generate Godot-compatible 2D normal map (Green = Up) from sprite outline
    following SecondBrain [[pixel-art-normal-maps-from-outline]]:
    distance-from-edge -> smooth bevel height + luminance detail -> Sobel slope -> RGB normal.
    """
    h, w, _ = rgba_arr.shape
    alpha = (rgba_arr[:, :, 3] > 16).astype(np.float32)

    # Fast approximate Euclidean distance via iterative chamfer/box erosion (pure numpy, no scipy needed)
    dist = np.zeros((h, w), dtype=np.float32)
    cur = alpha.copy()
    max_steps = int(math.ceil(bevel)) + 2
    for _ in range(max_steps):
        dist += cur
        padded = np.pad(cur, 1, mode="constant", constant_values=0.0)
        cur = (
            cur
            * padded[0:h, 1 : w + 1]
            * padded[2 : h + 2, 1 : w + 1]
            * padded[1 : h + 1, 0:w]
            * padded[1 : h + 1, 2 : w + 2]
        )

    # Smooth bevel profile (quarter-circle dome)
    t = np.clip(dist / max(bevel, 1.0), 0.0, 1.0)
    height = np.sqrt(np.clip(2.0 * t - t * t, 0.0, 1.0)) * bevel

    # Add subtle luminance detail
    luma = (
        0.299 * rgba_arr[:, :, 0].astype(np.float32)
        + 0.587 * rgba_arr[:, :, 1].astype(np.float32)
        + 0.114 * rgba_arr[:, :, 2].astype(np.float32)
    ) / 255.0
    height = (height + luma * detail) * alpha

    # Compute gradients (Sobel-like)
    hp = np.pad(height, 1, mode="edge")
    dx = (hp[1 : h + 1, 2 : w + 2] - hp[1 : h + 1, 0:w]) * 0.5
    dy = (hp[2 : h + 2, 1 : w + 1] - hp[0:h, 1 : w + 1]) * 0.5

    # Godot 2D normal map convention: +X right, +Y UP (so invert screen-Y gradient)
    nx = -dx
    ny = dy
    nz = np.ones_like(nx) * 1.6
    length = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    nx /= length
    ny /= length
    nz /= length

    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[:, :, 0] = np.clip((nx * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 1] = np.clip((ny * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 2] = np.clip((nz * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 3] = rgba_arr[:, :, 3]
    # Flat neutral normal for transparent pixels
    mask = rgba_arr[:, :, 3] <= 16
    out[mask, 0] = 128
    out[mask, 1] = 128
    out[mask, 2] = 255
    return out


def step1_copy_yi():
    print("[1/4] Copying pre-cooked Yi 48x48 sheets & generating normal maps...")
    dst = os.path.join(PROJ_ROOT, "assets", "sprites", "yi")
    dst_norm = os.path.join(dst, "normals")
    os.makedirs(dst_norm, exist_ok=True)

    shutil.copy2(os.path.join(YI_SRC, "manifest.json"), os.path.join(dst, "manifest.json"))
    src_sheets = os.path.join(YI_SRC, "sheets_48x48")
    count = 0
    for fname in sorted(os.listdir(src_sheets)):
        if not fname.endswith(".png"):
            continue
        sp = os.path.join(src_sheets, fname)
        dp = os.path.join(dst, fname)
        shutil.copy2(sp, dp)
        arr = np.array(Image.open(dp).convert("RGBA"), dtype=np.uint8)
        norm = generate_outline_normal_map(arr, bevel=4.5, detail=1.0)
        nname = fname.replace("_sheet_48x48.png", "_normal_48x48.png")
        Image.fromarray(norm, "RGBA").save(os.path.join(dst_norm, nname))
        count += 1
    print(f"    Copied {count} Yi sheets + generated {count} normal maps.")


def step2_cook_enemies():
    print("[2/4] Extracting & pixel-cooking 3 Nine Sols early-game enemies...")
    palette = hex_to_palette(ENEMY_PALETTE_HEX)

    enemies = {
        "minion": {
            "size": (56, 56),
            "scale": 0.135,
            "states": [
                ("Idle", "StealthGameMonster_Minion_idle", 8, 12),
                ("Walk", "StealthGameMonster_Minion_Walking", 10, 12),
                ("Attack", "StealthGameMonster_Minion_ForwardAttack", 14, 18),
                ("Parry", "StealthGameMonster_Minion_Parry", 12, 12),
                ("Stun", "StealthGameMonster_Minion_FooStun", 10, 12),
                ("Hurt", "StealthGameMonster_Minion_BigHurt", 12, 12),
            ],
        },
        "spearman": {
            "size": (72, 56),
            "scale": 0.135,
            "states": [
                ("Idle", "StealthGameMonster_SpearMan_idle", 8, 12),
                ("Walk", "StealthGameMonster_SpearMan_walk", 10, 12),
                ("Attack", "StealthGameMonster_Spearman_ForwardAttack", 14, 20),
                ("Roll", "StealthGameMonster_Spearman_RollThrough", 14, 12),
                ("Hurt", "StealthGameMonster_SpearMan_hurt", 12, 10),
                ("BigHurt", "StealthGameMonster_Spearman_BigHurt", 12, 12),
            ],
        },
        "gunboy": {
            "size": (56, 56),
            "scale": 0.135,
            "states": [
                ("Idle", "StealthGameMonster_GunBoy_idle", 8, 12),
                ("Walk", "StealthGameMonster_GunBoy_Walking", 10, 12),
                ("Run", "StealthGameMonster_GunBoy_Run", 12, 12),
                ("Shoot", "StealthGameMonster_GunBoy_ShooAttack", 14, 18),
                ("Melee", "StealthGameMonster_GunBoy_ForwardAttack", 14, 16),
                ("Hurt", "StealthGameMonster_GunBoy_hurt", 12, 10),
            ],
        },
    }

    for ename, cfg in enemies.items():
        tw, th = cfg["size"]
        scale = cfg["scale"]
        out_dir = os.path.join(PROJ_ROOT, "assets", "sprites", "enemies", ename)
        norm_dir = os.path.join(out_dir, "normals")
        os.makedirs(norm_dir, exist_ok=True)

        manifest = {"enemy": ename, "frame_size": [tw, th], "states": []}

        for label, atlas_stem, fps, max_frames in cfg["states"]:
            entries = extract_state_frames(atlas_stem)
            # Subsample evenly if an atlas has very many frames (keep snappy pixel-art cadence)
            if len(entries) > max_frames:
                idxs = np.linspace(0, len(entries) - 1, max_frames).round().astype(int)
                entries = [entries[i] for i in idxs]

            cxs = [e["off_x"] + e["w"] * 0.5 for e in entries]
            bys = [e["off_y"] for e in entries]
            ref_cx = float(np.median(cxs))
            ref_by = float(np.percentile(bys, 15))

            cooked = [cook_frame(e, palette, tw, th, ref_cx, ref_by, scale) for e in entries]
            n = len(cooked)
            sheet = np.zeros((th, tw * n, 4), dtype=np.uint8)
            for i, fr in enumerate(cooked):
                sheet[:, i * tw : (i + 1) * tw] = fr

            sheet_name = f"{label}_sheet.png"
            norm_name = f"{label}_normal.png"
            Image.fromarray(sheet, "RGBA").save(os.path.join(out_dir, sheet_name))
            norm = generate_outline_normal_map(sheet, bevel=4.5, detail=1.0)
            Image.fromarray(norm, "RGBA").save(os.path.join(norm_dir, norm_name))

            manifest["states"].append({
                "state": label,
                "atlas": atlas_stem,
                "frames": n,
                "fps": fps,
                "sheet": sheet_name,
                "normal": f"normals/{norm_name}",
            })
            print(f"    {ename:10s} | {label:8s}: {n:2d} frames ({tw}x{th})")

        with open(os.path.join(out_dir, "manifest.json"), "w", encoding="utf-8") as f:
            json.dump(manifest, f, indent=2)

    # Also cook GunBoy bullet projectile
    bullet_src = os.path.join(NINE_SOLS_BASE, "Texture2D", "Effect_StealthGameMonster_GunBoy_ShooAttack_bullet0.png")
    props_dir = os.path.join(PROJ_ROOT, "assets", "props")
    os.makedirs(props_dir, exist_ok=True)
    if os.path.exists(bullet_src):
        bimg = np.array(Image.open(bullet_src).convert("RGBA"), dtype=np.uint8)
        ys, xs = np.where(bimg[:, :, 3] > 16)
        sub = bimg[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
        small = pc.downscale_pixel_perfect(sub, 12, 8, preserve_thin=True)
        canvas = np.zeros((16, 16, 4), dtype=np.uint8)
        canvas[4:12, 2:14] = small
        clean = pc.quantize_and_clean(canvas, palette, clean_clusters=False)
        final = pc.apply_outline(clean, "360-dark")
        Image.fromarray(final, "RGBA").save(os.path.join(props_dir, "gunboy_bullet.png"))
        print("    Cooked gunboy_bullet.png (16x16).")


def step3_generate_tileset_and_props():
    print("[3/4] Generating Tao-punk pixel tileset, normal map, and props...")
    env_dir = os.path.join(PROJ_ROOT, "assets", "environment")
    props_dir = os.path.join(PROJ_ROOT, "assets", "props")
    os.makedirs(env_dir, exist_ok=True)
    os.makedirs(props_dir, exist_ok=True)

    # 8x4 tiles of 16x16 = 128x64 Tao-punk Tileset
    # Row 0: Stone Floor Top (0,0), Stone Body (1,0), Mossy Jade Top (2,0), Stone Left Edge (3,0),
    #        Stone Right Edge (4,0), Bronze Pillar Mid (5,0), Bronze Pillar Cap (6,0), One-Way Pagoda Beam (7,0)
    # Row 1: BG Brick Dark (0,1), BG Brick Conduit (1,1), Crimson Circuit Stone (2,1), Furnace Grate (3,1),
    #        Temple Rail (4,1), Spikes (5,1), Water-Wet Stone (6,1), Stone Bottom Trim (7,1)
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
        # Brick mortar pattern
        for x in range(TS):
            px[ox + x, oy + 7] = mortar
            px[ox + x, oy + 15] = mortar
        for y in range(0, 7):
            px[ox + 7, oy + y] = mortar
        for y in range(8, 15):
            px[ox + 15, oy + y] = mortar
            px[ox + 0, oy + y] = mortar
        # Highlights & shadows
        for x in range(TS):
            if px[ox + x, oy + 1] != mortar:
                px[ox + x, oy + 1] = hi
            if px[ox + x, oy + 8] != mortar:
                px[ox + x, oy + 8] = hi
            if px[ox + x, oy + 6] != mortar:
                px[ox + x, oy + 6] = lo
            if px[ox + x, oy + 14] != mortar:
                px[ox + x, oy + 14] = lo
        # Subtle pixel speckle
        for _ in range(18):
            rx, ry = int(rng.integers(1, TS - 1)), int(rng.integers(1, TS - 1))
            if px[ox + rx, oy + ry] == base:
                px[ox + rx, oy + ry] = lo if rng.random() < 0.5 else hi
        if top_trim:
            for x in range(TS):
                px[ox + x, oy + 0] = (17, 13, 22, 255)
                px[ox + x, oy + 1] = top_trim[0]
                px[ox + x, oy + 2] = top_trim[1]
                px[ox + x, oy + 3] = mortar
        if jade_moss:
            for x in range(TS):
                depth = 2 + int((math.sin(x * 0.9) + 1.0) * 1.4)
                for y in range(1, depth + 1):
                    px[ox + x, oy + y] = (85, 168, 152, 255) if y == 1 else (47, 100, 98, 255)

    # (0,0) Stone Floor Top (with bronze-slate cap)
    draw_stone_bricks(0, 0, (44, 42, 56, 255), (66, 64, 84, 255), (30, 28, 40, 255), (19, 17, 26, 255),
                      top_trim=((166, 125, 72, 255), (112, 80, 48, 255)))
    # (1,0) Stone Body
    draw_stone_bricks(1, 0, (38, 36, 50, 255), (56, 54, 72, 255), (26, 24, 36, 255), (17, 15, 24, 255))
    # (2,0) Jade Mossy Courtyard Top
    draw_stone_bricks(2, 0, (44, 42, 56, 255), (66, 64, 84, 255), (30, 28, 40, 255), (19, 17, 26, 255), jade_moss=True)
    # (3,0) Left Wall Edge
    draw_stone_bricks(3, 0, (40, 38, 52, 255), (62, 60, 78, 255), (28, 26, 38, 255), (17, 15, 24, 255))
    for y in range(TS):
        px[3 * TS + 0, y] = (17, 13, 22, 255)
        px[3 * TS + 1, y] = (150, 114, 68, 255)
        px[3 * TS + 2, y] = (92, 66, 40, 255)
    # (4,0) Right Wall Edge
    draw_stone_bricks(4, 0, (40, 38, 52, 255), (62, 60, 78, 255), (28, 26, 38, 255), (17, 15, 24, 255))
    for y in range(TS):
        px[4 * TS + 15, y] = (17, 13, 22, 255)
        px[4 * TS + 14, y] = (150, 114, 68, 255)
        px[4 * TS + 13, y] = (92, 66, 40, 255)
    # (5,0) Bronze Pillar Mid
    for y in range(TS):
        for x in range(2, 14):
            c = (72, 50, 36, 255)
            if x in (2, 13):
                c = (17, 13, 22, 255)
            elif x in (3, 4):
                c = (166, 117, 66, 255)
            elif x in (5, 6):
                c = (118, 80, 48, 255)
            elif x in (11, 12):
                c = (44, 30, 24, 255)
            if y in (0, 8) and 3 <= x <= 12:
                c = (219, 173, 101, 255)
            px[5 * TS + x, y] = c
    # (6,0) Bronze Pillar Cap
    for y in range(TS):
        for x in range(1, 15):
            if y < 5:
                c = (166, 117, 66, 255) if y in (1, 2) else (98, 66, 40, 255)
                if y == 0 or x in (1, 14):
                    c = (17, 13, 22, 255)
                px[6 * TS + x, y] = c
            elif 2 <= x <= 13:
                px[6 * TS + x, y] = px[5 * TS + x, y]
    # (7,0) One-Way Pagoda Timber Platform
    for y in range(0, 7):
        for x in range(TS):
            if y == 0 or y == 6:
                c = (17, 13, 22, 255)
            elif y == 1:
                c = (186, 132, 74, 255)
            elif y in (2, 3):
                c = (128, 76, 44, 255)
            else:
                c = (74, 42, 28, 255)
            if x in (3, 12) and 1 <= y <= 5:
                c = (219, 173, 101, 255)  # bronze bolt
            px[7 * TS + x, y] = c

    # Row 1:
    # (0,1) BG Brick Dark
    draw_stone_bricks(0, 1, (22, 22, 34, 255), (30, 30, 46, 255), (16, 16, 26, 255), (11, 11, 18, 255))
    # (1,1) BG Brick Jade Conduit
    draw_stone_bricks(1, 1, (22, 22, 34, 255), (30, 30, 46, 255), (16, 16, 26, 255), (11, 11, 18, 255))
    for x in range(TS):
        px[1 * TS + x, TS + 7] = (47, 100, 98, 255)
        px[1 * TS + x, TS + 8] = (85, 168, 152, 255)
    # (2,1) Crimson Circuit Stone (Furnace Zone)
    draw_stone_bricks(2, 1, (36, 26, 36, 255), (54, 38, 50, 255), (24, 18, 26, 255), (16, 12, 18, 255))
    for x in range(2, 14):
        px[2 * TS + x, TS + 7] = (230, 72, 62, 255)
    # (3,1) Furnace Grate
    fill_tile(3, 1, (20, 16, 24, 255))
    for y in range(TS):
        for x in range(TS):
            if x % 4 == 0 or y % 4 == 0:
                px[3 * TS + x, TS + y] = (58, 48, 62, 255)
    # (4,1) Temple Rail
    for x in range(TS):
        px[4 * TS + x, TS + 6] = (17, 13, 22, 255)
        px[4 * TS + x, TS + 7] = (168, 46, 52, 255)
        px[4 * TS + x, TS + 8] = (110, 34, 40, 255)
        px[4 * TS + x, TS + 9] = (17, 13, 22, 255)
    for y in range(6, 16):
        px[4 * TS + 2, TS + y] = (110, 34, 40, 255)
        px[4 * TS + 13, TS + y] = (110, 34, 40, 255)
    # (5,1) Spikes (metallic crimson-tipped)
    for sx in (0, 8):
        for h_i in range(10):
            y = TS + 15 - h_i
            half = max(0, (10 - h_i) // 3)
            cx = 5 * TS + sx + 4
            for x in range(cx - half, cx + half + 1):
                c = (141, 137, 160, 255) if x == cx else (68, 64, 84, 255)
                if h_i >= 7:
                    c = (230, 72, 62, 255)
                px[x, y] = c
    # (6,1) Wet Stone (near water)
    draw_stone_bricks(6, 1, (30, 36, 48, 255), (46, 56, 70, 255), (20, 24, 34, 255), (14, 16, 24, 255))
    # (7,1) Stone Ceiling Bottom Trim
    draw_stone_bricks(7, 1, (38, 36, 50, 255), (56, 54, 72, 255), (26, 24, 36, 255), (17, 15, 24, 255))
    for x in range(TS):
        px[7 * TS + x, TS + 14] = (92, 66, 40, 255)
        px[7 * TS + x, TS + 15] = (17, 13, 22, 255)

    ts_path = os.path.join(env_dir, "tileset_taopunk.png")
    img.save(ts_path)
    ts_norm = generate_outline_normal_map(np.array(img, dtype=np.uint8), bevel=3.0, detail=1.4)
    Image.fromarray(ts_norm, "RGBA").save(os.path.join(env_dir, "tileset_taopunk_normal.png"))

    # --- Props ---
    # 1. Root Node Shrine (48x64)
    rn = Image.new("RGBA", (48, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(rn)
    # Pedestal
    d.rectangle([6, 54, 41, 63], fill=(44, 42, 56, 255), outline=(17, 13, 22, 255))
    d.rectangle([10, 48, 37, 54], fill=(107, 73, 46, 255), outline=(17, 13, 22, 255))
    # Glowing Taoist golden tree/crystal trunk
    d.polygon([(24, 10), (32, 24), (28, 48), (20, 48), (16, 24)], fill=(47, 100, 98, 255), outline=(17, 13, 22, 255))
    d.polygon([(24, 14), (29, 24), (26, 44), (22, 44), (19, 24)], fill=(85, 168, 152, 255))
    d.ellipse([19, 18, 29, 28], fill=(158, 240, 210, 255))
    d.ellipse([21, 20, 27, 26], fill=(242, 239, 233, 255))
    # Floating gold rings
    d.arc([12, 12, 36, 36], 0, 360, fill=(219, 173, 101, 255))
    rn.save(os.path.join(props_dir, "root_node.png"))
    Image.fromarray(generate_outline_normal_map(np.array(rn, dtype=np.uint8), bevel=4.0), "RGBA").save(
        os.path.join(props_dir, "root_node_normal.png")
    )

    # 2. Lantern (16x24)
    lan = Image.new("RGBA", (16, 24), (0, 0, 0, 0))
    d = ImageDraw.Draw(lan)
    d.line([(8, 0), (8, 5)], fill=(107, 73, 46, 255))
    d.rectangle([4, 5, 11, 7], fill=(166, 117, 66, 255), outline=(17, 13, 22, 255))
    d.rectangle([3, 7, 12, 18], fill=(230, 120, 58, 255), outline=(17, 13, 22, 255))
    d.rectangle([5, 9, 10, 16], fill=(255, 220, 140, 255))
    d.rectangle([4, 18, 11, 20], fill=(166, 117, 66, 255), outline=(17, 13, 22, 255))
    d.line([(8, 20), (8, 23)], fill=(168, 46, 52, 255))
    lan.save(os.path.join(props_dir, "lantern.png"))

    # 3. Talisman Banner (16x40)
    ban = Image.new("RGBA", (16, 40), (0, 0, 0, 0))
    d = ImageDraw.Draw(ban)
    d.rectangle([1, 0, 14, 3], fill=(166, 117, 66, 255), outline=(17, 13, 22, 255))
    d.polygon([(3, 3), (12, 3), (12, 34), (8, 39), (3, 34)], fill=(142, 34, 40, 255), outline=(17, 13, 22, 255))
    # Gold Taoist glyph strokes
    d.line([(8, 7), (8, 28)], fill=(219, 173, 101, 255))
    d.line([(5, 11), (10, 11)], fill=(219, 173, 101, 255))
    d.line([(5, 17), (10, 17)], fill=(219, 173, 101, 255))
    d.line([(6, 23), (9, 23)], fill=(219, 173, 101, 255))
    ban.save(os.path.join(props_dir, "talisman_banner.png"))

    # 4. Jade Relic Pickup (24x24)
    jade = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
    d = ImageDraw.Draw(jade)
    d.polygon([(12, 2), (20, 12), (12, 22), (4, 12)], fill=(47, 100, 98, 255), outline=(17, 13, 22, 255))
    d.polygon([(12, 5), (17, 12), (12, 19), (7, 12)], fill=(85, 168, 152, 255))
    d.polygon([(12, 8), (14, 12), (12, 16), (10, 12)], fill=(158, 240, 210, 255))
    jade.save(os.path.join(props_dir, "jade_shrine.png"))

    # 5. Shortcut Gate (16x64)
    gate = Image.new("RGBA", (16, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(gate)
    d.rectangle([2, 0, 13, 63], fill=(68, 64, 84, 255), outline=(17, 13, 22, 255))
    for y in range(6, 60, 10):
        d.rectangle([4, y, 11, y + 4], fill=(166, 117, 66, 255))
    d.rectangle([6, 24, 9, 38], fill=(230, 72, 62, 255))
    gate.save(os.path.join(props_dir, "shortcut_gate.png"))

    # 6. Lever Switch (16x16)
    lev = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(lev)
    d.rectangle([2, 11, 13, 15], fill=(68, 64, 84, 255), outline=(17, 13, 22, 255))
    d.line([(8, 11), (12, 3)], fill=(166, 117, 66, 255), width=2)
    d.ellipse([10, 1, 14, 5], fill=(158, 240, 210, 255), outline=(17, 13, 22, 255))
    lev.save(os.path.join(props_dir, "lever.png"))

    # 7. Sol Seal Victory Monument (48x64)
    seal = Image.new("RGBA", (48, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(seal)
    d.rectangle([4, 54, 43, 63], fill=(44, 42, 56, 255), outline=(17, 13, 22, 255))
    d.ellipse([8, 10, 40, 42], fill=(107, 73, 46, 255), outline=(17, 13, 22, 255))
    d.ellipse([12, 14, 36, 38], fill=(219, 173, 101, 255), outline=(17, 13, 22, 255))
    d.ellipse([17, 19, 31, 33], fill=(255, 244, 200, 255))
    d.rectangle([20, 42, 28, 54], fill=(107, 73, 46, 255), outline=(17, 13, 22, 255))
    seal.save(os.path.join(props_dir, "sol_seal.png"))

    # 8. Azure Bow Arrow (20x8)
    arr = Image.new("RGBA", (20, 8), (0, 0, 0, 0))
    d = ImageDraw.Draw(arr)
    d.rectangle([1, 3, 15, 4], fill=(85, 168, 152, 255))
    d.polygon([(14, 1), (19, 3), (19, 4), (14, 6)], fill=(158, 240, 210, 255))
    d.rectangle([5, 3, 16, 4], fill=(242, 255, 250, 255))
    arr.save(os.path.join(props_dir, "yi_arrow.png"))

    # 9. Talisman Tag (12x12)
    tal = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    d = ImageDraw.Draw(tal)
    d.rectangle([3, 1, 8, 10], fill=(242, 212, 120, 255), outline=(17, 13, 22, 255))
    d.line([(5, 3), (5, 8)], fill=(215, 48, 42, 255))
    d.line([(4, 5), (7, 5)], fill=(215, 48, 42, 255))
    tal.save(os.path.join(props_dir, "talisman_tag.png"))
    print("    Generated tileset_taopunk.png, normal map, and 9 props.")


def step4_generate_parallax():
    print("[4/4] Generating 384x216 Tao-punk parallax atmospheric layers...")
    env_dir = os.path.join(PROJ_ROOT, "assets", "environment")
    W, H = 384, 216

    # 1. Sky gradient (384x216) - deep Kunlun night-indigo to jade-teal horizon
    sky = Image.new("RGB", (W, H))
    spx = sky.load()
    stops = [
        (0.0, (14, 16, 30)),
        (0.35, (22, 28, 48)),
        (0.68, (34, 54, 68)),
        (0.88, (54, 86, 92)),
        (1.0, (76, 108, 102)),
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
    # Crescent moon & subtle stars
    d = ImageDraw.Draw(sky)
    d.ellipse([290, 22, 322, 54], fill=(235, 224, 196))
    d.ellipse([298, 20, 326, 48], fill=(20, 24, 42))
    rng = np.random.default_rng(7)
    for _ in range(40):
        sx, sy = int(rng.integers(0, W)), int(rng.integers(4, 90))
        spx[sx, sy] = (195, 215, 225)
    sky.save(os.path.join(env_dir, "bg_sky.png"))

    # 2. Far New Kunlun Monoliths & Mountains (tileable horizontally, 384x216)
    far = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(far)
    col_m = (24, 34, 48, 255)
    col_hi = (36, 52, 68, 255)
    # Mountain ridge
    pts = [(0, H)]
    for x in range(0, W + 1, 8):
        y = int(125 + 22 * math.sin(x * 2 * math.pi / W) + 12 * math.sin(x * 6 * math.pi / W + 1.1))
        pts.append((x, y))
    pts.append((W, H))
    d.polygon(pts, fill=col_m)
    # Towering Tao-punk monoliths
    for mx, mw, mh in [(48, 22, 95), (170, 30, 115), (296, 20, 88)]:
        d.rectangle([mx, H - mh, mx + mw, H], fill=(20, 28, 42, 255))
        d.rectangle([mx + 2, H - mh + 6, mx + mw - 2, H - mh + 9], fill=(85, 168, 152, 255))
        d.line([(mx + mw // 2, H - mh + 14), (mx + mw // 2, H - 20)], fill=col_hi)
    far.save(os.path.join(env_dir, "bg_far_monoliths.png"))

    # 3. Mid Pagodas & Aqueduct Arches (384x216)
    mid = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(mid)
    col_p = (26, 28, 42, 255)
    col_roof = (42, 46, 62, 255)
    # Aqueduct wall across bottom
    d.rectangle([0, 156, W, H], fill=col_p)
    for ax in range(16, W, 48):
        d.pieslice([ax, 164, ax + 28, 214], 180, 360, fill=(0, 0, 0, 0))
        d.rectangle([ax, 189, ax + 28, H], fill=(0, 0, 0, 0))
    # Two tiered pagodas
    for px0 in (84, 260):
        for tier in range(3):
            tw = 52 - tier * 10
            ty = 148 - tier * 20
            d.rectangle([px0 - tw // 2 + 4, ty, px0 + tw // 2 - 4, ty + 14], fill=col_p)
            # Pagoda eaves
            d.polygon(
                [(px0 - tw // 2 - 4, ty + 2), (px0 + tw // 2 + 4, ty + 2),
                 (px0 + tw // 2 - 2, ty - 5), (px0 - tw // 2 + 2, ty - 5)],
                fill=col_roof,
            )
            # Warm window slit
            d.rectangle([px0 - 2, ty + 4, px0 + 2, ty + 10], fill=(219, 150, 74, 255))
    mid.save(os.path.join(env_dir, "bg_mid_pagodas.png"))

    # 4. Near Pillars & Bamboo Silhouettes (384x216)
    near = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(near)
    col_n = (20, 20, 32, 255)
    for bx in (24, 156, 310):
        d.rectangle([bx, 0, bx + 14, H], fill=col_n)
        d.rectangle([bx + 2, 0, bx + 4, H], fill=(34, 34, 50, 255))
    # Bamboo stalks
    for bx in (62, 74, 212, 224, 232, 352):
        d.line([(bx, 50), (bx + 2, H)], fill=(22, 32, 36, 255), width=2)
        for by in range(60, H, 18):
            d.line([(bx - 6, by), (bx + 8, by - 4)], fill=(28, 46, 48, 255))
    near.save(os.path.join(env_dir, "bg_near_pillars.png"))
    print("    Generated 4 parallax layers (384x216).")


if __name__ == "__main__":
    step1_copy_yi()
    step2_cook_enemies()
    step3_generate_tileset_and_props()
    step4_generate_parallax()
    print("ALL ASSETS PREPARED SUCCESSFULLY!")
