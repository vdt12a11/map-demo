// @ts-check
// Nine Sols: Level 2 — Sunken Overgrown Kunlun Ruins (640x360 Hi-Bit)
// Faithfully captures the 4-tier olive-mist chasm depth, heavy self-shadowed ruined masonry,
// sunlit dripping moss crusts, sloped terraces, ribbed iron girders, rusted pipes,
// glowing mushroom clusters, and focal warm orange lantern pools from the reference!

import {
  createApp, withUrlEnv, mergeEnv, setFrame,
  bakeScene, parseGrid, layerStack, Z,
  rampFrom, buildPalette, registerPalette, hexToLinear, mixRamps,
  hash1,
  shapeRect, shapePoly, shapeEllipse, shapeOp, shapeEdge, shapeFn,
  formFlat, formPlane, formRound, formBevel, formRelief,
  patternOf, paintSurface, bakeOcclusion, keyLight,
  createCamera, createWind, createLife, createParticles, createLamp,
} from './engine/pixelcore.js';

const FRAME = { width: 640, height: 360 };
const S = setFrame(FRAME.width, FRAME.height);

// ---- 1. Sunken Overgrown Ruins Palette (4 clear depth value tiers + warm focal lantern!) ----
const DEEP_STONE = rampFrom([0x12110f, 0x1e1c18, 0x2f2c26, 0x454137, 0x625c4d, 0x847c67], 16);
const MOSS       = rampFrom([0x2d3224, 0x4c543c, 0x767f5a, 0xa8af82, 0xd8d8ac, 0xf2eed0], 14);
const MID_FOG    = rampFrom([0x3c4036, 0x525749, 0x6c7260, 0x8a8f7a], 10);
const FAR_MIST   = rampFrom([0x8a907c, 0xa6aa92, 0xc2c4aa, 0xd8d8be, 0xebe8d2], 10);
const RUST_IRON  = rampFrom([0x1a1916, 0x32302a, 0x504c42, 0x746e5e, 0x9c947f], 10);
const AMBER      = rampFrom([0x6c3210, 0xc86a1e, 0xf6a638, 0xffdc7c, 0xfffce2], 10);

const LAMP_COL = hexToLinear(0xffa83e);
const MUSH_COL = hexToLinear(0xffe69c);

const MIXED_WARM = mixRamps(
  [DEEP_STONE.slice(2, 13), MOSS.slice(2, 11), RUST_IRON.slice(2, 8)],
  [0.5, 1.35].map((k) => LAMP_COL.map((c) => c * k)),
  { fill: [0.16, 0.16, 0.14], steps: 6 }
);

registerPalette('sunken_ruins', buildPalette({
  ramps: [DEEP_STONE, MOSS, MID_FOG, FAR_MIST, RUST_IRON, AMBER, ...MIXED_WARM],
}));

const STACK = layerStack({
  planes: [
    { name: 'mid', z: 0.78 },
    { name: 'far', z: 0.90 },
  ],
  haze: { color: [0.64, 0.66, 0.54], near: [0.36, 0.38, 0.31], to: 0.56 },
});

const matOf = (ramp, body, kind, cell, seed, more = {}) => ({
  ramp, body, pattern: patternOf(kind, { cell, seed }), wear: 0.34, seed, ...more,
});

function makeGrid(W, H) {
  const cols = Math.ceil(W / 8), rows = Math.ceil(H / 8);
  const grid = [];
  for (let y = 0; y < rows; y++) grid.push('.'.repeat(cols));
  return { grid: parseGrid(grid), worldW: cols * 8, worldH: rows * 8 };
}

/** Paint sunlit top moss crust + organic dripping moss tendrils hanging below a floor/ledge edge */
function paintMossCrust(P, x0, x1, yFn, seed, z = Z.SURFACE - 0.008) {
  P.brush({ z, occ: 0 });
  for (let x = x0; x <= x1; x++) {
    const y = Math.round(yFn(x));
    const hTop = 3 + Math.round(hash1(x, seed) * 3);
    P.rect(x, y - 1, 1, 2, MOSS[11]); // bright sunlit top rim
    P.rect(x, y + 1, 1, hTop, MOSS[7]);
    // Organic dripping moss tendrils hanging down irregularly!
    if (hash1(x * 7 + 3, seed) > 0.74) {
      const drip = 5 + Math.round(hash1(x * 13, seed + 5) * 14);
      P.rect(x, y + hTop, 1, drip, MOSS[4 + (x % 3)]);
    }
  }
}

/** Paint a cluster of tiny glowing cream-gold ruin mushrooms (signature left-slope detail!) */
function paintMushrooms(P, cx, baseY, count, seed) {
  for (let i = 0; i < count; i++) {
    const dx = Math.round((hash1(i * 3, seed) - 0.5) * 24);
    const stemH = 5 + Math.round(hash1(i * 3 + 1, seed) * 11);
    const capW = 3 + (i % 3);
    const x = cx + dx;
    P.brush({ z: Z.PROP, occ: 0 });
    P.rect(x, baseY - stemH, 1, stemH, MOSS[9]);
    P.brush({ z: Z.PROP - 0.005, occ: 0, emis: 215 });
    P.rect(x - (capW >> 1), baseY - stemH - 2, capW, 2, AMBER[8]);
    P.rect(x, baseY - stemH - 3, 1, 1, AMBER[9]);
    P.brush({ z: Z.PROP, occ: 0, emis: 0 });
  }
}

/** Paint a weathered horizontal ribbed iron girder bridge (signature center structure in reference!) */
function paintIronGirder(P, x0, y0, w, h, seed) {
  const box = shapeRect(x0, y0, w, h);
  paintSurface(P, box, formBevel(box, { width: 2 }),
    matOf(RUST_IRON, 4, 'boards', [24, 6], seed, { occ: 0 }), { z: Z.PROP });
  // Horizontal rib seams & vertical riveted stanchions
  P.brush({ z: Z.PROP - 0.004, occ: 0 });
  P.rect(x0, y0 + 2, w, 1, RUST_IRON[7]);
  P.rect(x0, y0 + Math.floor(h * 0.5), w, 2, RUST_IRON[1]);
  P.rect(x0, y0 + h - 3, w, 2, RUST_IRON[1]);
  for (let rx = x0 + 6; rx < x0 + w - 4; rx += 14) {
    P.rect(rx, y0 + 1, 2, h - 2, RUST_IRON[2]);
    P.rect(rx + 2, y0 + 2, 1, h - 4, RUST_IRON[6]);
  }
}

/** Paint a rusted industrial conduit pipe with flange joints */
function paintPipe(P, x, y0, y1, w, seed) {
  const rect = shapeRect(x, y0, w, y1 - y0);
  paintSurface(P, rect, formRound({ of: 'cylinder', box: [x, y0, w, y1 - y0] }),
    matOf(RUST_IRON, 5, 'none', [6, 6], seed, { occ: 0 }), { z: Z.PROP });
  P.brush({ z: Z.PROP - 0.003, occ: 0 });
  for (let jy = y0 + 18; jy < y1 - 8; jy += 32) {
    P.rect(x - 1, jy, w + 2, 3, RUST_IRON[2]);
    P.rect(x - 1, jy, w + 2, 1, RUST_IRON[7]);
  }
}

/** Paint drooping 1px hanging cables & tangled ceiling vines */
function paintCables(P, spans) {
  P.brush({ z: Z.PROP, occ: 0 });
  for (const [x0, x1, y0, sag] of spans) {
    for (let x = x0; x <= x1; x++) {
      const t = (x - x0) / Math.max(x1 - x0, 1);
      const y = y0 + Math.round(Math.sin(t * Math.PI) * sag);
      P.rect(x, y, 1, 1, DEEP_STONE[0]);
    }
  }
}

/** Paint a standing focal warm orange-gold lantern post */
function paintFocalLantern(P, x, floorY) {
  P.brush({ z: Z.PROP, occ: 0 });
  P.rect(x - 1, floorY - 22, 2, 22, RUST_IRON[3]);
  P.rect(x - 4, floorY - 2, 8, 2, RUST_IRON[4]);
  P.rect(x - 5, floorY - 34, 10, 12, RUST_IRON[5]);
  P.brush({ z: Z.PROP - 0.01, occ: 0, emis: 250 });
  P.rect(x - 4, floorY - 33, 8, 10, AMBER[8]);
  P.rect(x - 2, floorY - 31, 4, 6, AMBER[9]);
  P.brush({ z: Z.PROP, occ: 0, emis: 0 });
}

/** Paint a delicate 1px vertical iron ladder */
function paintIronLadder(P, x, y0, y1) {
  P.brush({ z: Z.PROP - 0.005, occ: 0 });
  P.rect(x, y0, 1, y1 - y0, RUST_IRON[5]);
  P.rect(x + 11, y0, 1, y1 - y0, RUST_IRON[5]);
  for (let y = y0 + 5; y < y1; y += 8) {
    P.rect(x + 1, y, 10, 1, RUST_IRON[7]);
  }
}

function bakeRuins(L, seed, view, mode) {
  const showFar  = (mode === 'full' || mode === 'far');
  const showMid  = (mode === 'full' || mode === 'mid');
  const showPlay = (mode === 'full' || mode === 'play0' || mode === 'play1' || mode === 'play2');
  const roomIdx  = mode === 'play1' ? 1 : (mode === 'play2' ? 2 : 0);

  return bakeScene({
    seed, view, grid: L.grid,
    layers: STACK.layers,
    stages: [
      // ---- LAYER 1: FAR MISTY CHASM & GIANT CURVING ANCIENT ROOTS/PILLARS ----
      {
        name: 'far',
        paint(ctx) {
          if (!showFar) return;
          const F = ctx.layers.far;
          const detail = STACK.planes[1].detail;

          // Bright olive-cream misty backdrop
          F.brush({ z: STACK.planes[1].z + 0.02, occ: 0 });
          for (let y = 0; y < F.h; y++) {
            const t = y / F.h;
            const c = FAR_MIST[Math.min(FAR_MIST.length - 1, Math.floor((1 - t * 0.5) * 4) + 2)];
            F.rect(0, y, F.w, 1, c);
          }

          // Giant curving ancient root/arch sweeping across the distant misty chasm (iconic reference shape!)
          const giantArch = shapeFn(0, 0, F.w, F.h, (x, y) => {
            const cy1 = 120 + Math.sin((x / F.w) * Math.PI * 2 + 0.3) * 65 + (x * 0.14);
            const cy2 = 220 + Math.cos((x / F.w) * Math.PI * 2 - 0.5) * 45;
            if (Math.abs(y - cy1) < 22 || Math.abs(y - cy2) < 16) return 1;
            return 0;
          });
          paintSurface(F, giantArch, formFlat(), matOf(FAR_MIST, 1, 'none', [16, 16], seed + 1, { detail, occ: 0 }));

          // Faint distant ruined vertical columns fading into pale mist
          for (const [cx, cw] of [[78, 28], [218, 36], [364, 26], [516, 40]]) {
            const col = shapeRect(cx, 0, cw, F.h);
            paintSurface(F, col, formFlat(), matOf(FAR_MIST, 2, 'courses', [16, 12], seed + cx, { detail, occ: 0 }));
          }
        },
      },

      // ---- LAYER 2: MID RUINED PILLARS, BROKEN ARCHES & PIPES (Medium olive-fog tone) ----
      {
        name: 'mid',
        paint(ctx) {
          if (!showMid) return;
          const M = ctx.layers.mid;
          const detail = STACK.planes[0].detail;

          // Tall mid-depth ruined stone columns with broken jagged gaps
          for (const [px, pw, topY] of [[42, 34, 40], [186, 44, 24], [332, 32, 58], [462, 46, 30], [584, 30, 48]]) {
            const col = shapeEdge(shapeRect(px, topY, pw, M.h - topY), { kind: 'step', sides: 'left,right', amp: 4, cell: 14, seed: seed + px });
            paintSurface(M, col, formBevel(col, { width: 2 }),
              matOf(MID_FOG, 3, 'courses', [16, 10], seed + px, { detail, occ: 0 }));
          }
          // Mid-depth broken horizontal lintels & distant pipes
          for (const [bx, by, bw, bh] of [[70, 96, 126, 18], [358, 122, 114, 16], [498, 86, 98, 14]]) {
            const beam = shapeEdge(shapeRect(bx, by, bw, bh), { kind: 'chip', sides: 'bottom', seed: seed + bx });
            paintSurface(M, beam, formBevel(beam, { width: 1 }),
              matOf(MID_FOG, 4, 'courses', [16, 8], seed + bx, { detail, occ: 0 }));
          }
          // Hanging mid-plane vine curtains
          M.brush({ z: STACK.planes[0].z, occ: 0 });
          for (let x = 84; x < M.w - 40; x += 48) {
            for (let y = 96; y < 180; y += 2) {
              M.rect(x + Math.round(Math.sin(y * 0.12) * 2), y, 1, 2, MID_FOG[1]);
            }
          }
          bakeOcclusion(M);
        },
      },

      // ---- LAYER 3: PLAY PLANE — HEAVY SELF-SHADOWED RUINED MASONRY WITH GIANT BREACHED OPENINGS! ----
      {
        name: 'surface',
        paint(ctx) {
          if (!showPlay) return;
          const P = ctx.layers.surface;
          const W = P.w, H = P.h;

          // Heavy dark shadowed ruined ceiling spanning top (jagged broken underside!)
          const ceilRaw = shapeRect(0, 0, W, 86);
          // Carve dramatic breached skylight/chasm openings right through the ruined upper wall!
          let ceil = shapeEdge(ceilRaw, { kind: 'step', sides: 'bottom', amp: 14, cell: 20, seed: seed + roomIdx * 17 });
          if (roomIdx === 0) {
            // Skylight breach at center-right (just like the reference's vertical bright breach!)
            ceil = shapeOp(ceil, shapeRect(390, 0, 26, 98), 'sub');
          } else if (roomIdx === 2) {
            // Grand cathedral skylight breach in the center of Sanctum!
            ceil = shapeOp(ceil, shapeRect(256, 0, 128, 98), 'sub');
          }
          paintSurface(P, ceil, formFlat({ origin: [0, 0] }),
            matOf(DEEP_STONE, 1, 'courses', [18, 9], seed + 1, { occ: 255 }), { z: Z.SURFACE });

          // Top horizontal iron walkway rail along the ceiling ruin edge (y=86..94)
          const topBeam = shapeRect(204, 86, W - 204, 8);
          paintSurface(P, topBeam, formBevel(topBeam, { width: 1 }),
            matOf(RUST_IRON, 2, 'boards', [16, 4], seed + 3, { occ: 0 }), { z: Z.PROP });

          // =================================================================
          // PLAY ROOM 0: OVERGROWN MUSHROOM SLOPE & LANTERN RUINS (Matches Reference 1:1!)
          // =================================================================
          if (roomIdx === 0) {
            // Left ruined stone buttress wall (x: 0..236) with jagged inner opening at x: 236..376!
            const leftWall = shapeEdge(shapeRect(0, 86, 224, 150), { kind: 'step', sides: 'right', amp: 10, cell: 18, seed: seed + 10 });
            paintSurface(P, leftWall, formFlat({ origin: [0, 86] }),
              matOf(DEEP_STONE, 2, 'courses', [18, 9], seed + 11, { occ: 0 }), { z: Z.WALL });

            // Center-right ruined stone brick pillar beside the focal orange lantern (x: 424..496)!
            // (Leaves HUGE open chasm breaches at x: 224..424 and x: 496..640!)
            const midPillar = shapeEdge(shapeRect(424, 94, 72, 202), { kind: 'step', sides: 'left,right', amp: 8, cell: 16, seed: seed + 12 });
            paintSurface(P, midPillar, formBevel(midPillar, { width: 2 }),
              matOf(DEEP_STONE, 4, 'courses', [16, 9], seed + 13, { occ: 0 }), { z: Z.WALL });

            // SLOPED LEFT TERRACE + MAIN FLOOR (y=236 on left, sloping down x: 104..216 -> y=296, pit at x: 482..546!)
            const groundPoly = shapePoly([
              0, 236,
              104, 236,
              216, 296,
              482, 296,
              482, H,
              0, H,
            ]);
            paintSurface(P, groundPoly, formFlat({ origin: [0, 236] }),
              matOf(DEEP_STONE, 2, 'courses', [18, 9], seed + 14, { occ: 255 }), { z: Z.SURFACE });

            // Right raised ruin bunker block (x: 546..640, y: 248..H) with glowing shrine alcove inside!
            const rightBlock = shapeRect(546, 248, W - 546, H - 248);
            paintSurface(P, rightBlock, formBevel(rightBlock, { width: 2 }),
              matOf(DEEP_STONE, 3, 'courses', [16, 9], seed + 15, { occ: 255 }), { z: Z.SURFACE });
            // Recessed shrine room inside right block
            P.brush({ z: Z.SURFACE - 0.004, occ: 0 });
            P.rect(562, 260, 56, 48, DEEP_STONE[1]);
            P.brush({ z: Z.SURFACE - 0.008, occ: 0, emis: 235 });
            P.rect(586, 286, 8, 12, AMBER[8]);
            P.rect(588, 288, 4, 8, AMBER[9]);
            P.brush({ z: Z.SURFACE, occ: 0, emis: 0 });

            // Glowing little recessed warm grate in the left slope wall (signature reference detail!)
            P.brush({ z: Z.SURFACE - 0.006, occ: 0, emis: 210 });
            P.rect(144, 274, 18, 12, AMBER[6]);
            P.rect(148, 276, 10, 8, AMBER[8]);
            P.brush({ z: Z.SURFACE - 0.008, occ: 0, emis: 0 });
            P.rect(149, 274, 1, 12, DEEP_STONE[0]);
            P.rect(155, 274, 1, 12, DEEP_STONE[0]);

            // Sunlit top MOSS CRUST + dripping tendrils on slope, main floor, and right bunker!
            paintMossCrust(P, 0, 480, (x) => (x <= 104 ? 236 : (x <= 216 ? 236 + ((x - 104) / 112) * 60 : 296)), seed + 20);
            paintMossCrust(P, 546, W - 1, () => 248, seed + 21);

            // Horizontal Ribbed Iron Girder Bridge (x: 224..356, y: 216) + Rusted Pipes + Ladders!
            paintIronGirder(P, 224, 216, 132, 32, seed + 22);
            paintPipe(P, 234, 94, 216, 10, seed + 23);
            paintPipe(P, 288, 94, 216, 12, seed + 24);
            paintPipe(P, 368, 146, 232, 9, seed + 25);
            paintPipe(P, 200, 230, 296, 8, seed + 26);
            paintIronLadder(P, 152, 132, 260);
            paintIronLadder(P, 568, 94, 248);

            // Glowing mushroom clusters along the left sunlit moss slope!
            paintMushrooms(P, 26, 236, 5, seed + 30);
            paintMushrooms(P, 82, 236, 6, seed + 31);
            paintMushrooms(P, 138, 254, 4, seed + 32);
            paintMushrooms(P, 218, 296, 4, seed + 33);
            paintMushrooms(P, 608, 248, 3, seed + 34);

            // 1 FOCAL GLOWING ORANGE LANTERN on the main floor beside the ruined brick pillar!
            paintFocalLantern(P, 436, 296);

            // Drooping 1px cables across the chasm openings
            paintCables(P, [
              [364, 424, 102, 22], [364, 424, 108, 28],
              [12, 148, 126, 24], [496, 568, 112, 18],
            ]);
          }

          // =================================================================
          // PLAY ROOM 1: BROKEN AQUEDUCT & SUNKEN CHASM (x: 640..1280)
          // =================================================================
          else if (roomIdx === 1) {
            // Ruined stone pillars framing giant open chasm windows
            for (const [px, pw] of [[0, 48], [268, 56], [568, 72]]) {
              const pil = shapeEdge(shapeRect(px, 90, pw, 206), { kind: 'step', sides: 'left,right', amp: 8, cell: 16, seed: seed + px });
              paintSurface(P, pil, formBevel(pil, { width: 2 }),
                matOf(DEEP_STONE, 3, 'courses', [16, 9], seed + px, { occ: 0 }), { z: Z.WALL });
            }
            // Stepped mossy ruin floor (left y=248 -> drops to y=296 -> right y=296)
            const floor1 = shapePoly([0, 248, 96, 248, 168, 296, W, 296, W, H, 0, H]);
            paintSurface(P, floor1, formFlat({ origin: [0, 248] }),
              matOf(DEEP_STONE, 2, 'courses', [18, 9], seed + 40, { occ: 255 }), { z: Z.SURFACE });

            paintMossCrust(P, 0, W - 1, (x) => (x <= 96 ? 248 : (x <= 168 ? 248 + ((x - 96) / 72) * 48 : 296)), seed + 41);

            // Elevated iron girder gantry & pipes
            paintIronGirder(P, 176, 196, 148, 24, seed + 42);
            paintIronGirder(P, 388, 172, 152, 24, seed + 43);
            paintPipe(P, 196, 92, 196, 10, seed + 44);
            paintPipe(P, 488, 92, 172, 12, seed + 45);
            paintIronLadder(P, 316, 196, 296);

            paintMushrooms(P, 60, 248, 5, seed + 46);
            paintMushrooms(P, 232, 296, 5, seed + 47);
            paintFocalLantern(P, 542, 296);
            paintCables(P, [[48, 268, 104, 24], [324, 568, 98, 28]]);
          }

          // =================================================================
          // PLAY ROOM 2: SANCTUM OF THE ANCIENT ROOT (x: 1280..1920)
          // =================================================================
          else {
            // Right solid cliff wall
            const rightWall = shapeEdge(shapeRect(W - 36, 0, 36, H), { kind: 'step', sides: 'left', amp: 6, cell: 14, seed: seed + 60 });
            paintSurface(P, rightWall, formFlat({ origin: [W - 36, 0] }),
              matOf(DEEP_STONE, 2, 'courses', [18, 9], seed + 61, { occ: 255 }), { z: Z.SURFACE });

            // Left & right sanctuary stone floor flanking central sunken reflecting pool (x: 224..416)!
            paintSurface(P, shapeRect(0, 296, 224, H - 296), formFlat(),
              matOf(DEEP_STONE, 2, 'courses', [18, 9], seed + 62, { occ: 255 }), { z: Z.SURFACE });
            paintSurface(P, shapeRect(416, 296, W - 416, H - 296), formFlat(),
              matOf(DEEP_STONE, 2, 'courses', [18, 9], seed + 63, { occ: 255 }), { z: Z.SURFACE });

            paintMossCrust(P, 0, 224, () => 296, seed + 64);
            paintMossCrust(P, 416, W - 36, () => 296, seed + 65);

            // Two mossy girder combat ledges overlooking the central pool
            paintIronGirder(P, 68, 204, 136, 22, seed + 66);
            paintIronGirder(P, 436, 204, 136, 22, seed + 67);
            paintIronGirder(P, 244, 286, 152, 12, seed + 68); // battle bridge over pool!

            paintMushrooms(P, 112, 296, 5, seed + 69);
            paintMushrooms(P, 504, 296, 6, seed + 70);
            paintFocalLantern(P, 196, 296);
            paintFocalLantern(P, 444, 296);
            paintCables(P, [[120, 256, 98, 22], [384, 590, 98, 24]]);
          }

          bakeOcclusion(P);
        },
      },
    ],
  });
}

// ---- 2. Atmospheric Misty Daylight + Heavy Self-Shadowed Stone + Focal Warm Lanterns ----
const KEY = keyLight({ azimuth: 112, elevation: 62 });
const ENV = withUrlEnv(STACK.apply(mergeEnv({
  palette: 'sunken_ruins',
  sky: { top: [0.68, 0.70, 0.58], bottom: [0.84, 0.84, 0.72] },
  ambient: { near: [0.22, 0.22, 0.19], far: [0.62, 0.64, 0.54] },
  sun: { color: [0.95, 0.94, 0.80], intensity: 0.92, cast: { floor: 0.25, floorFar: 0.65 }, farWell: 1 },
  gi: { sky: [0.24, 0.25, 0.20], skyBelow: 0.12, emissiveGain: 1.8 },
  rim: { plane: true, width: 1, color: [0.88, 0.88, 0.72], gain: 0.85 },
  areas: [],
  shafts: {
    mode: 'parallel', dir: [0.24, 1.0], color: [0.96, 0.95, 0.82],
    intensity: 0.28, levels: 3, streak: { contrast: 0.22 },
    source: { x: 0.62, y: 0.0, radius: 0.18, radiusY: 0.95, power: 1.8 },
  },
  bloom: { threshold: 0.82, intensity: 1.45, radius: S.len(10), halo: 0.15, quant: 0.05 },
  lights: { wobble: 0.0, dither: 0.025 },
  grade: { dither: 0.025, ditherFar: 0.015 },
  frame: [0.04, 0.04, 0.035], toe: [0.015, 0.015, 0.012, 4], actorLight: [0.22, 0.22, 0.19],
  litClamp: 0.98, emissiveGain: 0.85,
}, KEY)));

function ruinsScene(app) {
  const W = app.width, H = app.height;
  const mode = String(app.param('mode', 'full'));
  const L = makeGrid(W, H);
  const baked = bakeRuins(L, app.seed, [W, H], mode);
  const cam = createCamera({ viewW: W, viewH: H, seed: app.seed });
  cam.setScene({ pxW: L.worldW, pxH: L.worldH });
  cam.snap({ x: 0, y: 0, w: W, h: H, vx: 0, onGround: true });

  const wind = createWind({ x: 4, gust: 2, seed: app.seed });
  const ps = createParticles({ capacity: 64, seed: app.seed });
  const life = createLife({ wind, particles: ps, events: app.events, view: [W, H], seed: app.seed });

  // Focal warm orange lanterns & subtle mushroom glows per room!
  if (mode === 'full' || mode === 'play0') {
    life.add(createLamp({ x: 436, y: 268, color: LAMP_COL, intensity: 1.9, radius: 130, model: 'steady' }));
    life.add(createLamp({ x: 152, y: 280, color: LAMP_COL, intensity: 1.1, radius: 68, model: 'steady' }));
    life.add(createLamp({ x: 64,  y: 226, color: MUSH_COL, intensity: 0.75, radius: 64, model: 'steady' }));
    life.add(createLamp({ x: 590, y: 292, color: LAMP_COL, intensity: 1.2, radius: 64, model: 'steady' }));
  } else if (mode === 'play1') {
    life.add(createLamp({ x: 542, y: 268, color: LAMP_COL, intensity: 1.9, radius: 135, model: 'steady' }));
    life.add(createLamp({ x: 60,  y: 238, color: MUSH_COL, intensity: 0.85, radius: 70, model: 'steady' }));
  } else if (mode === 'play2') {
    life.add(createLamp({ x: 196, y: 268, color: LAMP_COL, intensity: 1.7, radius: 125, model: 'steady' }));
    life.add(createLamp({ x: 444, y: 268, color: LAMP_COL, intensity: 1.7, radius: 125, model: 'steady' }));
  }

  return {
    camera: cam,
    enter() {
      const envNow = (mode === 'full' || mode === 'far')
        ? Object.assign({}, ENV, { well: { x: 400, parallax: 1.0 } })
        : Object.assign({}, ENV, { shafts: { intensity: 0 }, well: { x: 400, parallax: 1.0 } });
      app.renderer?.setEnvironment(envNow);
      app.renderer?.preloadPalette('sunken_ruins');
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
  canvas, ...FRAME, seed: 29,
  scenes: { ruins: ruinsScene },
  initial: 'ruins',
  rendererOptions: { depth: STACK.depth },
});
app.start();
