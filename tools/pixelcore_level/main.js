// @ts-check
// Nine Sols: Kunlun Clockwork Sol-Tower — Native 640x360 Hi-Bit Chambers (exact Blasphemous / clocktower-interior-dusk density!)
// 1px delicate railings, ladders, cobwebs, ropes, clock spokes, fine 18x8 masonry, recessed twilight arched windows!

import {
  createApp, withUrlEnv, mergeEnv, setFrame,
  bakeScene, parseGrid, layerStack, Z,
  rampFrom, buildPalette, registerPalette, hexToLinear, mixRamps,
  shapeRect, shapePoly, shapeEllipse, shapeOp, shapeFn,
  formFlat, formPlane, formRound, formBevel,
  patternOf, paintSurface, bakeOcclusion, keyLight,
  createCamera, createWind, createLife, createParticles, createLamp,
} from './engine/pixelcore.js';

const FRAME = { width: 640, height: 360 };
const S = setFrame(FRAME.width, FRAME.height);

// ---- 1. Clocktower Dusk-Amber & Plum-Stone Palette ----
const STONE  = rampFrom([0x14101a, 0x2f2638, 0x56475a, 0x866f78, 0xbd9f96, 0xe8ceb8], 16);
const BRONZE = rampFrom([0x221410, 0x563220, 0x985430, 0xd48446, 0xf8c474, 0xfff0be], 14);
const WOOD   = rampFrom([0x1c1312, 0x422a22, 0x724936, 0xa86e4c, 0xd89e6c], 12);
const AMBER  = rampFrom([0x683416, 0xc26e26, 0xf2b04c, 0xffe08e, 0xfffce4], 10);
const DUSK   = rampFrom([0x221b34, 0x3f3158, 0x6b4c72, 0xb06e6e, 0xe8a480], 10);
const JADE   = rampFrom([0x162d30, 0x2c6260, 0x52a696, 0x92e4cc, 0xdcffef], 8);

const LAMP_COL = hexToLinear(0xffbe64);

const MIXED_WARM = mixRamps(
  [STONE.slice(2, 13), WOOD.slice(2, 10), BRONZE.slice(2, 11)],
  [0.5, 1.35].map((k) => LAMP_COL.map((c) => c * k)),
  { fill: [0.22, 0.18, 0.24], steps: 6 }
);

registerPalette('sol_clocktower', buildPalette({
  ramps: [STONE, BRONZE, WOOD, AMBER, DUSK, JADE, ...MIXED_WARM],
}));

const STACK = layerStack({
  planes: [
    { name: 'mid', z: 0.78 },
    { name: 'far', z: 0.90 },
  ],
  haze: { color: [0.34, 0.28, 0.36], near: [0.24, 0.20, 0.28], to: 0.32 },
});

const matOf = (ramp, body, kind, cell, seed, more = {}) => ({
  ramp, body, pattern: patternOf(kind, { cell, seed }), wear: 0.28, seed, ...more,
});

function makeGrid(W, H) {
  const cols = Math.ceil(W / 8), rows = Math.ceil(H / 8);
  const grid = [];
  for (let y = 0; y < rows; y++) grid.push('.'.repeat(cols));
  return { grid: parseGrid(grid), worldW: cols * 8, worldH: rows * 8 };
}

/** Fine hi-bit beveled stone floor deck (yTop = 296) with 2px warm rim & crisp corbel brackets */
function paintFloorDeck(P, x0, x1, yTop, seed) {
  const w = x1 - x0;
  const slab = shapeRect(x0, yTop, w, 16);
  paintSurface(P, slab, formBevel(slab, { width: 2 }),
    matOf(STONE, 7, 'courses', [20, 7], seed, { occ: 0 }), { z: Z.SURFACE });
  const rim = shapeRect(x0, yTop, w, 2);
  paintSurface(P, rim, formPlane({ pitch: 65, normal: [0, -0.95] }),
    matOf(BRONZE, 9, 'none', [8, 2], seed + 1, { occ: 0 }), { z: Z.SURFACE - 0.005 });
  for (let cx = x0 + 24; cx < x1 - 16; cx += 56) {
    const corb = shapePoly([cx, yTop + 16, cx + 12, yTop + 16, cx + 9, yTop + 26, cx + 3, yTop + 26]);
    paintSurface(P, corb, formBevel(corb, { width: 1 }),
      matOf(STONE, 5, 'none', [6, 6], seed + cx, { occ: 0 }), { z: Z.SURFACE });
  }
}

/** Delicate 1px-railing timber balcony with diagonal braces */
function paintBalcony(P, x0, x1, yTop, seed) {
  const w = x1 - x0;
  const deck = shapeRect(x0, yTop, w, 6);
  paintSurface(P, deck, formBevel(deck, { width: 1 }),
    matOf(WOOD, 7, 'boards', [20, 3], seed, { occ: 0 }), { z: Z.PROP });
  const rim = shapeRect(x0, yTop, w, 2);
  paintSurface(P, rim, formPlane({ pitch: 65, normal: [0, -0.95] }),
    matOf(BRONZE, 9, 'none', [6, 2], seed + 1, { occ: 0 }), { z: Z.PROP - 0.004 });
  // Delicate 1px wooden railing posts & rails!
  P.brush({ z: Z.WALL - 0.015, occ: 0 });
  P.rect(x0 + 2, yTop - 16, w - 4, 2, WOOD[8]);
  P.rect(x0 + 2, yTop - 8, w - 4, 1, WOOD[5]);
  for (let rx = x0 + 4; rx <= x1 - 6; rx += 9) {
    P.rect(rx, yTop - 16, 1, 16, WOOD[6]);
  }
  for (const [sx, dir] of [[x0 + 12, 1], [x1 - 14, -1]]) {
    for (let i = 0; i < 20; i++) {
      P.rect(sx + dir * i, yTop + 6 + i, 2, 1, WOOD[4]);
    }
  }
}

/** Recessed arched twilight window showing moody dusk sky & distant violet tower (FIXED z-order!) */
function paintArchedWindow(P, x0, y0, w, h, seed) {
  const r = Math.floor(w / 2);
  const ry = Math.floor(r * 0.68);
  // Outer stone arch frame at Z.WALL + 0.02
  const rim = shapeOp(shapeEllipse(x0 + r, y0 + ry, r + 5, ry + 5), shapeRect(x0 - 5, y0 + ry, w + 10, h - ry + 4), 'or');
  paintSurface(P, rim, formBevel(rim, { width: 2 }),
    matOf(STONE, 6, 'courses', [10, 5], seed, { occ: 0 }), { z: Z.WALL + 0.02 });
  // Dusk sky INSIDE opening drawn cleanly ON TOP of back wall (Z.WALL + 0.005)!
  P.brush({ z: Z.WALL + 0.005, occ: 0, emis: 48 });
  for (let y = y0; y < y0 + h; y++) {
    const t = (y - y0) / Math.max(h, 1);
    const col = DUSK[Math.min(DUSK.length - 1, Math.floor(t * 4))];
    for (let x = x0; x < x0 + w; x++) {
      const dx = (x - (x0 + r)) / r;
      const dy = (y - (y0 + ry)) / ry;
      if (y >= y0 + ry || (dx * dx + dy * dy <= 1.0)) {
        P.rect(x, y, 1, 1, col);
      }
    }
  }
  // Distant glowing purple tower slit & subtle stars outside the window
  P.rect(x0 + Math.floor(w * 0.66), y0 + Math.floor(h * 0.36), 8, Math.floor(h * 0.56), DUSK[5]);
  P.rect(x0 + Math.floor(w * 0.25), y0 + Math.floor(h * 0.25), 1, 1, AMBER[7]);
  P.rect(x0 + Math.floor(w * 0.48), y0 + Math.floor(h * 0.18), 1, 1, AMBER[7]);
  P.brush({ z: Z.WALL, occ: 0, emis: 0 });
}

/** Narrow twilight slit window with 1px stone trim */
function paintSlitWindow(P, x, y, w, h) {
  P.brush({ z: Z.WALL + 0.01, occ: 0 });
  P.rect(x - 1, y - 1, w + 2, h + 2, STONE[9]);
  P.brush({ z: Z.WALL + 0.004, occ: 0, emis: 125 });
  for (let iy = 0; iy < h; iy++) {
    const t = iy / Math.max(h, 1);
    P.rect(x, y + iy, w, 1, DUSK[Math.min(DUSK.length - 1, 3 + Math.floor(t * 5))]);
  }
  P.brush({ z: Z.WALL, occ: 0, emis: 0 });
}

/** Hanging bronze bell with 1px suspension rope & sculpted highlight */
function paintBell(P, cx, yTop, scale, seed) {
  const w = Math.round(32 * scale), h = Math.round(38 * scale);
  P.brush({ z: Z.PROP, occ: 0 });
  P.rect(cx, 0, 1, yTop, WOOD[6]);
  const bell = shapePoly([
    cx - Math.round(w * 0.22), yTop,
    cx + Math.round(w * 0.22), yTop,
    cx + Math.round(w * 0.40), yTop + Math.round(h * 0.72),
    cx + Math.round(w * 0.54), yTop + h,
    cx - Math.round(w * 0.54), yTop + h,
    cx - Math.round(w * 0.40), yTop + Math.round(h * 0.72),
  ]);
  paintSurface(P, bell, formRound({ of: 'cylinder', box: [cx - w / 2, yTop, w, h] }),
    matOf(BRONZE, 8, 'none', [6, 6], seed, { occ: 0 }), { z: Z.PROP });
  P.brush({ z: Z.PROP + 0.01, occ: 0 });
  P.rect(cx - 2, yTop + h, 4, 3, BRONZE[4]);
}

/** Delicate 1px-rail wooden ladder */
function paintLadder(P, x, yTop, yBot) {
  P.brush({ z: Z.PROP - 0.005, occ: 0 });
  P.rect(x, yTop, 1, yBot - yTop, WOOD[7]);
  P.rect(x + 11, yTop, 1, yBot - yTop, WOOD[7]);
  for (let y = yTop + 4; y < yBot; y += 7) {
    P.rect(x + 1, y, 10, 1, WOOD[9]);
  }
}

/** Warm amber glowing lantern bulb */
function paintLantern(P, x, y, standing = true) {
  P.brush({ z: Z.PROP, occ: 0 });
  if (standing) {
    P.rect(x - 3, y - 2, 6, 2, BRONZE[5]);
    P.rect(x - 3, y - 9, 6, 7, BRONZE[7]);
  } else {
    P.rect(x, y - 18, 1, 10, STONE[1]);
    P.rect(x - 3, y - 8, 6, 7, BRONZE[6]);
  }
  P.brush({ z: Z.PROP - 0.01, occ: 0, emis: 245 });
  P.rect(x - 2, y - 8, 4, 5, AMBER[9]);
  P.brush({ z: Z.PROP, occ: 0, emis: 0 });
}

/** Delicate 1px corner cobwebs & draping ropes */
function paintCobwebsAndRopes(P, W) {
  P.brush({ z: Z.PROP, occ: 0 });
  for (const [rx0, rx1, sag] of [[56, 194, 16], [296, 434, 20], [492, 594, 14]]) {
    for (let x = rx0; x <= rx1; x += 1) {
      const t = (x - rx0) / (rx1 - rx0);
      const y = 16 + Math.round(Math.sin(t * Math.PI) * sag);
      P.rect(x, y, 1, 1, WOOD[8]);
    }
  }
  // Delicate 1px web radials + concentric arcs in top corners
  for (const [cx, dir] of [[14, 1], [W - 14, -1]]) {
    for (let i = 0; i < 5; i++) {
      const ang = (i / 4) * (Math.PI * 0.48);
      for (let r = 0; r < 34; r += 1) {
        P.rect(cx + Math.round(dir * Math.cos(ang) * r), 14 + Math.round(Math.sin(ang) * r), 1, 1, STONE[11]);
      }
    }
    for (const ar of [10, 18, 26]) {
      for (let a = 0; a <= 90; a += 5) {
        const rad = (a * Math.PI) / 180;
        P.rect(cx + Math.round(dir * Math.cos(rad) * ar), 14 + Math.round(Math.sin(rad) * ar), 1, 1, STONE[9]);
      }
    }
  }
}

/** GIANT BACKLIT SOL-ASTROLABE CLOCK DIAL at crisp 1px hi-bit line weight! */
function paintSolClockDial(P, cx, cy, R, seed) {
  const outer = shapeEllipse(cx, cy, R + 12, R + 12);
  const inner = shapeEllipse(cx, cy, R, R);
  const frame = shapeOp(outer, inner, 'sub');
  paintSurface(P, frame, formBevel(frame, { width: 2 }),
    matOf(STONE, 9, 'courses', [12, 8], seed, { occ: 0 }), { z: Z.WALL - 0.01 });

  // Glowing golden-cream backlit dial face
  P.brush({ z: Z.WALL - 0.005, occ: 0, emis: 175 });
  for (let y = cy - R; y <= cy + R; y++) {
    for (let x = cx - R; x <= cx + R; x++) {
      const d = Math.hypot(x - cx, y - cy);
      if (d <= R) {
        const t = d / R;
        const c = t < 0.30 ? AMBER[9] : (t < 0.66 ? AMBER[7] : AMBER[5]);
        P.rect(x, y, 1, 1, c);
      }
    }
  }
  // Crisp 1px bronze radial hour spokes & concentric rings!
  P.brush({ z: Z.WALL - 0.02, occ: 0, emis: 0 });
  for (let k = 0; k < 12; k++) {
    const a = (k / 12) * Math.PI * 2;
    const ca = Math.cos(a), sa = Math.sin(a);
    for (let r = 16; r < R; r += 1) {
      P.rect(Math.round(cx + ca * r), Math.round(cy + sa * r), 1, 1, STONE[0]);
    }
  }
  for (const rr of [R - 1, Math.round(R * 0.68), Math.round(R * 0.34)]) {
    for (let a = 0; a < 720; a += 1) {
      const rad = (a * Math.PI) / 360;
      P.rect(Math.round(cx + Math.cos(rad) * rr), Math.round(cy + Math.sin(rad) * rr), 1, 1, STONE[0]);
    }
  }
  // Fine 1px Sol-numeral marks in outer ring
  for (let k = 0; k < 12; k++) {
    const a = ((k + 0.5) / 12) * Math.PI * 2;
    const nx = Math.round(cx + Math.cos(a) * (R * 0.84));
    const ny = Math.round(cy + Math.sin(a) * (R * 0.84));
    P.rect(nx - 2, ny - 4, 1, 8, STONE[0]);
    if (k % 2 === 0) P.rect(nx + 1, ny - 4, 1, 8, STONE[0]);
    if (k % 3 === 0) P.rect(nx - 3, ny - 4, 6, 1, STONE[0]);
    if (k % 3 === 0) P.rect(nx - 3, ny + 4, 6, 1, STONE[0]);
  }
}

/** Fine-toothed spoked Bronze Clockwork Gear */
function paintGear(P, cx, cy, outerR, innerR, teeth, spokes, bodyTone, seed) {
  const gearShape = shapeFn(cx - outerR - 6, cy - outerR - 6, (outerR + 6) * 2, (outerR + 6) * 2, (x, y) => {
    const dx = x - cx, dy = y - cy;
    const d = Math.hypot(dx, dy);
    if (d > outerR + 4) return 0;
    const ang = Math.atan2(dy, dx);
    const tooth = Math.sin(ang * teeth) > 0.18 ? 4 : 0;
    if (d <= outerR + tooth && d >= outerR - 7) return 1;
    if (d <= innerR) return 1;
    const step = (Math.PI * 2) / spokes;
    const spokeA = ((ang % step) + step) % step;
    if (d < outerR - 5 && d > innerR - 2 && (spokeA < 0.11 || spokeA > step - 0.11)) return 1;
    return 0;
  });
  paintSurface(P, gearShape, formBevel(gearShape, { width: 1 }),
    matOf(BRONZE, bodyTone, 'none', [6, 6], seed, { occ: 0 }), { z: Z.PROP });
  const hub = shapeEllipse(cx, cy, Math.max(4, Math.floor(innerR * 0.42)), Math.max(4, Math.floor(innerR * 0.42)));
  paintSurface(P, hub, formFlat(), matOf(STONE, 1, 'none', [4, 4], seed + 3, { occ: 0 }), { z: Z.PROP - 0.005 });
}

function bakeRoom(L, seed, view, room) {
  return bakeScene({
    seed, view, grid: L.grid,
    layers: STACK.layers,
    stages: [
      {
        name: 'surface',
        paint(ctx) {
          const P = ctx.layers.surface;
          const W = P.w, H = P.h;

          if (room === 'gears') {
            paintGear(P, 110, 180, 68, 18, 36, 6, 6, seed + 1); // Large fine-toothed gear (156x156)
            paintGear(P, 300, 180, 44, 13, 24, 5, 8, seed + 2); // Medium copper gear (108x108)
            paintGear(P, 450, 180, 26,  8, 16, 4, 9, seed + 3); // Small golden pinion (68x68)
            bakeOcclusion(P);
            return;
          }

          // Fine 18x8 weathered stone masonry wall
          const backWall = shapeRect(0, 0, W, H);
          paintSurface(P, backWall, formFlat({ origin: [0, 0] }),
            matOf(STONE, 5, 'courses', [18, 8], seed + Number(room) * 17, { occ: 0 }), { z: Z.WALL + 0.05 });

          // Top heavy wooden ceiling beam
          const roof = shapeRect(0, 0, W, 14);
          paintSurface(P, roof, formBevel(roof, { width: 2 }),
            matOf(WOOD, 5, 'boards', [28, 4], seed + 2, { occ: 0 }), { z: Z.PROP });

          // Lower shadowed stone vault under y=312
          const vault = shapeRect(0, 312, W, H - 312);
          paintSurface(P, vault, formFlat({ origin: [0, 312] }),
            matOf(STONE, 2, 'courses', [18, 8], seed + 9, { occ: 0 }), { z: Z.WALL + 0.02 });

          paintCobwebsAndRopes(P, W);

          // CHAMBER 0: LOWER BELFRY & ROOT NODE VAULT (640x360, floor y=296)
          if (room === '0') {
            const leftW = shapeRect(0, 14, 24, H - 14);
            paintSurface(P, leftW, formBevel(leftW, { width: 2 }),
              matOf(STONE, 4, 'courses', [14, 8], seed + 10, { occ: 0 }), { z: Z.SURFACE });

            paintArchedWindow(P, 54, 32, 164, 114, seed + 11);
            paintSlitWindow(P, 34, 186, 8, 56);
            paintArchedWindow(P, 408, 40, 150, 108, seed + 12);

            paintBalcony(P, 24, 232, 164, seed + 13);
            paintBalcony(P, 384, 568, 204, seed + 14);
            paintBell(P, 294, 38, 1.15, seed + 15);
            paintLadder(P, 184, 164, 296);

            // Main floor deck with Water Canal gap at x: 432..592
            paintFloorDeck(P, 24, 432, 296, seed + 16);
            paintFloorDeck(P, 592, W, 296, seed + 17);
            paintBalcony(P, 446, 578, 286, seed + 18);

            paintLantern(P, 144, 296, true);
            paintLantern(P, 356, 296, true);
            paintLantern(P, 102, 164, true);
            paintLantern(P, 526, 204, true);
          }
          // CHAMBER 1: GRAND SOL-CLOCKWORK HALL (640x360, floor y=296)
          else if (room === '1') {
            paintArchedWindow(P, 24, 28, 148, 106, seed + 20);
            paintSlitWindow(P, 26, 174, 8, 54);
            paintSlitWindow(P, 586, 60, 10, 68);
            paintSlitWindow(P, 604, 60, 10, 68);

            // GIANT BACKLIT GOLDEN SOL-ASTROLABE CLOCK DIAL (R=104px!)
            paintSolClockDial(P, 392, 160, 104, seed + 21);

            paintBell(P, 248, 32, 1.15, seed + 22);
            paintLadder(P, 148, 14, 296);

            paintBalcony(P, 0, 184, 152, seed + 23);
            paintBalcony(P, 528, W, 172, seed + 24);
            paintFloorDeck(P, 0, W, 296, seed + 25);

            paintLantern(P, 90, 152, false);
            paintLantern(P, 208, 296, true);
            paintLantern(P, 464, 296, true);
            paintLantern(P, 596, 172, true);
          }
          // CHAMBER 2: CLOCKWORK SANCTUM ARENA (640x360, floor y=296)
          else if (room === '2') {
            const rightW = shapeRect(W - 24, 14, 24, H - 14);
            paintSurface(P, rightW, formBevel(rightW, { width: 2 }),
              matOf(STONE, 4, 'courses', [14, 8], seed + 30, { occ: 0 }), { z: Z.SURFACE });

            for (const wx of [112, 294, 476]) {
              paintArchedWindow(P, wx, 34, 96, 134, seed + wx);
            }
            paintBell(P, 236, 30, 1.0, seed + 31);
            paintBell(P, 428, 30, 1.0, seed + 32);

            paintBalcony(P, 48, 208, 184, seed + 33);
            paintBalcony(P, 408, 588, 184, seed + 34);

            paintFloorDeck(P, 0, 224, 296, seed + 35);
            paintFloorDeck(P, 392, W - 24, 296, seed + 36);
            paintBalcony(P, 240, 376, 286, seed + 37);

            paintLantern(P, 112, 296, true);
            paintLantern(P, 532, 296, true);
            paintLantern(P, 142, 184, true);
            paintLantern(P, 496, 184, true);
          }
          // CHAMBER 3: UPPER BELFRY GALLERY (640x360, floor y=296)
          else if (room === '3') {
            paintArchedWindow(P, 62, 40, 172, 122, seed + 40);
            paintArchedWindow(P, 404, 40, 172, 122, seed + 41);
            paintBell(P, 320, 28, 1.35, seed + 42);

            // Shaft opening at x: 120..192 connecting down to Chamber 1!
            paintFloorDeck(P, 0, 120, 296, seed + 43);
            paintFloorDeck(P, 192, W, 296, seed + 44);
            paintBalcony(P, 228, 434, 192, seed + 45);
            paintLadder(P, 148, 192, H);

            paintLantern(P, 72, 296, true);
            paintLantern(P, 320, 192, true);
            paintLantern(P, 518, 296, true);
          }

          bakeOcclusion(P);
        },
      },
    ],
  });
}

const KEY = keyLight({ azimuth: 125, elevation: 48 });
const ENV = withUrlEnv(STACK.apply(mergeEnv({
  palette: 'sol_clocktower',
  sky: { top: [0.16, 0.13, 0.22], bottom: [0.36, 0.25, 0.34] },
  ambient: { near: [0.36, 0.30, 0.36], far: [0.44, 0.36, 0.42] },
  sun: { color: [1.0, 0.88, 0.66], intensity: 1.15, cast: { floor: 0.35, floorFar: 0.55 }, farWell: 1 },
  gi: { sky: [0.24, 0.19, 0.26], skyBelow: 0.20, emissiveGain: 1.9 },
  rim: { plane: true, width: 1, color: [1.0, 0.82, 0.54], gain: 1.1 },
  areas: [],
  shafts: {
    mode: 'parallel', dir: [0.42, 1.0], color: [1.0, 0.88, 0.62],
    intensity: 0.36, levels: 3, streak: { contrast: 0.28 },
    source: { x: 0.62, y: 0.0, radius: 0.28, radiusY: 0.95, power: 1.6 },
  },
  bloom: { threshold: 0.78, intensity: 1.55, radius: S.len(10), halo: 0.16, quant: 0.05 },
  lights: { wobble: 0.0, dither: 0.025 },
  grade: { dither: 0.03, ditherFar: 0.02 },
  frame: [0.02, 0.015, 0.025], toe: [0.02, 0.015, 0.022, 4], actorLight: [0.30, 0.26, 0.30],
  litClamp: 0.98, emissiveGain: 0.85,
}, KEY)));

function clocktowerScene(app) {
  const W = app.width, H = app.height;
  const room = String(app.param('room', '1'));
  const L = makeGrid(W, H);
  const baked = bakeRoom(L, app.seed, [W, H], room);
  const cam = createCamera({ viewW: W, viewH: H, seed: app.seed });
  cam.setScene({ pxW: L.worldW, pxH: L.worldH });
  cam.snap({ x: 0, y: 0, w: W, h: H, vx: 0, onGround: true });

  const wind = createWind({ x: 4, gust: 2, seed: app.seed });
  const ps = createParticles({ capacity: 64, seed: app.seed });
  const life = createLife({ wind, particles: ps, events: app.events, view: [W, H], seed: app.seed });

  const lampsByRoom = {
    '0': [[144, 288, 1.5, 130], [356, 288, 1.5, 130], [102, 156, 1.3, 110], [526, 196, 1.3, 110]],
    '1': [[90, 144, 1.4, 115], [208, 288, 1.6, 140], [464, 288, 1.6, 140], [596, 164, 1.4, 115], [392, 160, 1.35, 175]],
    '2': [[112, 288, 1.5, 130], [532, 288, 1.5, 130], [142, 176, 1.3, 110], [496, 176, 1.3, 110]],
    '3': [[72, 288, 1.5, 130], [320, 184, 1.5, 135], [518, 288, 1.5, 130]],
    'gears': [[220, 110, 1.4, 260], [420, 120, 1.4, 260]],
  };
  for (const [lx, ly, inten, rad] of (lampsByRoom[room] || [])) {
    life.add(createLamp({ x: lx, y: ly, color: LAMP_COL, intensity: inten, radius: rad, model: 'steady' }));
  }

  return {
    camera: cam,
    enter() {
      const envNow = (room === 'gears')
        ? Object.assign({}, ENV, { shafts: { intensity: 0 }, bloom: { intensity: 0 }, well: { x: 320, parallax: 1.0 } })
        : Object.assign({}, ENV, { well: { x: 392, parallax: 1.0 } });
      app.renderer?.setEnvironment(envNow);
      app.renderer?.preloadPalette('sol_clocktower');
      app.setLayers(baked);
    },
    update(dt) { life.update(dt, cam); },
    time(t) { life.update(t, cam); },
    render(r) {
      life.draw(r.batch, 0, r.camera);
      life.lights(r);
    },
  };
}

const canvas = /** @type {HTMLCanvasElement} */ (document.getElementById('view'));
const app = await createApp({
  canvas, ...FRAME, seed: 19,
  scenes: { tower: clocktowerScene },
  initial: 'tower',
  rendererOptions: { depth: STACK.depth },
});
app.start();
