// @ts-check
// Nine Sols: Afternoon Kunlun Conservatory & Courtyard (768x288)
// Built in pixelcore using the 5 glasshouse-afternoon techniques:
// 1. Wide value range: blinding warm afternoon sun + dark cast-iron arch & foreground leaf framing
// 2. Patterned diagonal sunlight through roof lattice (setDarkMap gobo + volumetric shafts)
// 3. Warm golden-terracotta <-> deep emerald-jade color harmony
// 4. Asymmetric 3-scale composition (arched filigree dome, brick parapet, palm/banana/bamboo, bench + cat, incense rack + ladder)
// 5. Clean depth-masked RGBA layer export (?mode=full|sky|far|mid|fore)

import {
  createApp, withUrlEnv, mergeEnv, setFrame,
  bakeScene, parseGrid, layerStack, Z,
  rampFrom, buildPalette, registerPalette, hexToLinear, mixRamps,
  hash1,
  shapeRect, shapePoly, shapeEllipse, shapeOp, shapeFn,
  formFlat, formPlane, formRound, formBevel, formRidged, formRelief,
  patternOf, paintSurface, bakeOcclusion, keyLight,
  createCamera, createWind, createLife, createParticles, createLamp,
} from './engine/pixelcore.js';

const FRAME = { width: 768, height: 288 };
const S = setFrame(FRAME.width, FRAME.height);

// ---- 1. High-Contrast Warm Afternoon Sun <-> Deep Emerald & Terracotta Palette ----
const IRON = rampFrom([0x070d0f, 0x111c1f, 0x223236, 0x3d5052, 0x6c7c78], 8);
const BRICK = rampFrom([0x281510, 0x5c2e20, 0x984e32, 0xd07e4e, 0xf4bc82], 14);
const WOOD = rampFrom([0x28160c, 0x58331a, 0x90582c, 0xc88646, 0xf0be78], 12);
const FOLIAGE = rampFrom([0x0a2216, 0x164a2e, 0x2a7a44, 0x4eab52, 0x84d464, 0xcaf092], 16);
const BRONZE = rampFrom([0x2e1e10, 0x6e4b24, 0xb8843c, 0xebc26a, 0xfff5c4], 10);
const CRIMSON = rampFrom([0x321016, 0x7a1e24, 0xc83838, 0xf06e58, 0xffc0a8], 10);
const HAZE = rampFrom([0x8c9278, 0xb0b290, 0xd2cea6, 0xebe2ba, 0xf9f0cc, 0xfffce8], 12);
const SUN_COL = hexToLinear(0xfff4cc);
const LAMP_COL = hexToLinear(0xffb858);

const MIXED_SUN = mixRamps(
  [BRICK.slice(3, 12), FOLIAGE.slice(3, 13), WOOD.slice(3, 10)],
  [0.55, 1.25].map((k) => SUN_COL.map((c) => c * k)),
  { fill: [0.24, 0.25, 0.20], steps: 6 }
);

registerPalette('kunlun_afternoon', buildPalette({
  ramps: [IRON, BRICK, WOOD, FOLIAGE, BRONZE, CRIMSON, HAZE, ...MIXED_SUN],
}));

// ---- 2. Layer Stack (with real FORE silhouette plane at z=0.14 < 0.18!) ----
const STACK = layerStack({
  planes: [
    { name: 'mid', z: 0.78 },
    { name: 'far', z: 0.90 },
  ],
  near: 1, // 'fore' framing ink layer!
  haze: { color: [0.84, 0.82, 0.66], near: [0.68, 0.68, 0.56], to: 0.52 },
});

const matOf = (ramp, body, kind, cell, seed, more = {}) => ({
  ramp, body, pattern: patternOf(kind, { cell, seed }), wear: 0.26, seed, ...more,
});

function makeGrid(W, H) {
  const cols = Math.ceil(W / 8), rows = Math.ceil(H / 8);
  const grid = [];
  for (let y = 0; y < rows; y++) grid.push('.'.repeat(cols));
  return { grid: parseGrid(grid), worldW: cols * 8, worldH: rows * 8 };
}

/** Paint an organic arching palm/pine frond using overlapping leaf blades */
function paintFrond(pb, x0, y0, dir, len, droop, seed, z) {
  for (let i = 0; i < len; i += 2) {
    const t = i / len;
    const cx = Math.round(x0 + dir * i);
    const cy = Math.round(y0 - Math.sin(t * Math.PI * 0.78) * 14 + t * t * droop);
    const bladeLen = Math.round((1 - Math.abs(t - 0.45) * 1.3) * 18 + 5);
    const colIdx = t < 0.35 ? 6 : (t < 0.75 ? 9 : 11);
    pb.brush({ z, occ: 0 });
    pb.rect(cx, cy, 2, 2, FOLIAGE[colIdx]);
    // Hanging leaflets below the rib
    for (let b = 0; b < bladeLen; b += 2) {
      const bx = cx + Math.round(dir * b * 0.18);
      const by = cy + b;
      const shade = b < 4 ? colIdx + 1 : Math.max(2, colIdx - Math.floor(b / 5));
      pb.rect(bx, by, 2, 2, FOLIAGE[Math.min(FOLIAGE.length - 1, shade)]);
    }
  }
}

/** Paint a broad sunlit banana/lotus leaf with central midrib and notched edges */
function paintBananaLeaf(pb, x0, y0, angleDeg, len, width, seed, z) {
  const rad = (angleDeg * Math.PI) / 180;
  const ca = Math.cos(rad), sa = Math.sin(rad);
  const nx = -sa, ny = ca;
  const pts = [];
  const steps = 10;
  for (let i = 0; i <= steps; i++) {
    const t = i / steps;
    const w = Math.sin(t * Math.PI) * width * (1 - 0.15 * t);
    const notch = (i === 5 || i === 7) ? 0.55 : 1.0;
    pts.push(x0 + ca * len * t + nx * w * notch, y0 + sa * len * t + ny * w * notch);
  }
  for (let i = steps; i >= 0; i--) {
    const t = i / steps;
    const w = Math.sin(t * Math.PI) * width * (1 - 0.15 * t);
    pts.push(x0 + ca * len * t - nx * w, y0 + sa * len * t - ny * w);
  }
  const poly = shapePoly(pts);
  paintSurface(pb, poly, formPlane({ pitch: 38, normal: [nx * 0.5, -0.75] }),
    matOf(FOLIAGE, 9, 'streaks', [4, 14], seed, { occ: 0 }), { z });
  // Crisp bright central vein
  pb.brush({ z: z - 0.005, occ: 0 });
  for (let i = 2; i < len - 3; i += 2) {
    pb.rect(Math.round(x0 + ca * i), Math.round(y0 + sa * i), 2, 1, FOLIAGE[13]);
  }
}

/** Paint a lush, dense emerald bush/shrub cluster (solid dark-emerald core + layered sunlit leaf tufts) */
function paintShrub(pb, cx, cy, rx, ry, seed, z, toneBase = 6) {
  const core = shapeEllipse(cx, cy, Math.round(rx * 0.9), Math.round(ry * 0.85));
  paintSurface(pb, core, formRelief({ shape: core, round: 10, bumps: [[0.08, 4]], seed }),
    matOf(FOLIAGE, Math.max(3, toneBase - 2), 'grain', [8, 6], seed, { occ: 0 }), { z });
  const n = Math.round((rx * ry) / 10);
  for (let i = 0; i < n; i++) {
    const a = hash1(i * 3 + 1, seed) * Math.PI * 2;
    const r = Math.sqrt(hash1(i * 3 + 2, seed)) * 0.95;
    const lx = Math.round(cx + Math.cos(a) * rx * r);
    const ly = Math.round(cy + Math.sin(a) * ry * r);
    const upBias = (cy - ly) / Math.max(ry, 1);
    const idx = Math.max(3, Math.min(FOLIAGE.length - 2, Math.round(toneBase + upBias * 4 + (hash1(i, seed + 7) - 0.5) * 2)));
    const s = 4 + Math.round(hash1(i + 99, seed) * 4);
    pb.brush({ z: z - 0.002, occ: 0 });
    pb.rect(lx - (s >> 1), ly - (s >> 1), s, s - 1, FOLIAGE[idx]);
  }
}

/** Paint hanging vine strands draping from the pavilion roof beam */
function paintHangingVines(pb, xStart, xEnd, yTop, seed, z) {
  for (let x = xStart; x < xEnd; x += 6 + Math.round(hash1(x, seed) * 14)) {
    const vLen = 14 + Math.round(hash1(x + 31, seed) * 34);
    pb.brush({ z, occ: 0 });
    for (let y = 0; y < vLen; y += 2) {
      const sway = Math.round(Math.sin(y * 0.16 + x) * 1.6);
      pb.rect(x + sway, yTop + y, 1, 2, FOLIAGE[4]);
      if (y % 6 === 2) {
        const side = ((y + x) % 4 === 0) ? 1 : -1;
        pb.rect(x + sway + side, yTop + y, 3, 2, FOLIAGE[7 + (y % 3)]);
      }
    }
  }
}

/** Paint a potted plant in a hanging basket or terracotta pot */
function paintTerracottaPot(pb, cx, baseY, w, h, seed, z) {
  const x0 = Math.round(cx - w / 2);
  const pot = shapePoly([x0 + 1, baseY, x0 + w - 1, baseY, x0 + w, baseY - h, x0, baseY - h]);
  paintSurface(pb, pot, formRound({ of: 'cylinder', box: [x0, baseY - h, w, h] }),
    matOf(BRICK, 7, 'none', [4, 4], seed, { occ: 0 }), { z });
  pb.brush({ z: z - 0.004, occ: 0 });
  pb.rect(x0 - 1, baseY - h, w + 2, 2, BRICK[9]);
  paintShrub(pb, cx, baseY - h - 4, w * 0.85, 6, seed + 5, z - 0.005, 7);
}

/** Paint the delicate circular iron-filigree beam + glazed glasshouse mullions */
function paintPavilionLattice(M, W, H, beamY, z) {
  // Back glazed vertical & horizontal mullions (pale warm bronze-sage, reading cleanly against bright sky)
  M.brush({ z: z + 0.02, occ: 0 });
  for (let x = 24; x < W; x += 36) {
    M.rect(x, beamY + 12, 2, 166, HAZE[1]);
  }
  for (const hy of [beamY + 46, beamY + 92, beamY + 138]) {
    M.rect(0, hy, W, 2, HAZE[1]);
  }

  // Main horizontal iron-bronze beam with circular filigree rings (signature glasshouse look!)
  M.brush({ z, occ: 0 });
  M.rect(0, beamY, W, 3, IRON[1]);
  M.rect(0, beamY + 11, W, 3, IRON[1]);
  M.rect(0, beamY + 1, W, 1, BRONZE[5]); // sunlit top edge glint
  for (let x = 2; x < W; x += 10) {
    // 7x7 filigree ring inside the beam
    M.rect(x + 2, beamY + 3, 4, 1, IRON[2]);
    M.rect(x + 2, beamY + 9, 4, 1, IRON[2]);
    M.rect(x + 1, beamY + 4, 1, 5, IRON[2]);
    M.rect(x + 6, beamY + 4, 1, 5, IRON[2]);
  }

  // Slender iron/bronze support columns with arched brackets under the beam
  for (const cx of [146, 408, 632]) {
    const col = shapeRect(cx - 3, beamY + 14, 6, 152);
    paintSurface(M, col, formRound({ of: 'cylinder', box: [cx - 3, beamY + 14, 6, 152] }),
      matOf(IRON, 3, 'none', [4, 4], cx, { occ: 0 }), { z });
    // Decorative curved corner brackets
    for (const side of [-1, 1]) {
      for (let i = 0; i < 12; i++) {
        const bx = cx + side * (3 + i);
        const by = beamY + 14 + Math.round((1 - i / 12) * (1 - i / 12) * 14);
        M.brush({ z, occ: 0 });
        M.rect(bx, by, 2, 2, IRON[2]);
      }
    }
  }
}

function bake(L, seed, view, mode) {
  const showFar = (mode === 'full' || mode === 'far');
  const showMid = (mode === 'full' || mode === 'mid');
  const showFore = (mode === 'full' || mode === 'fore');

  return bakeScene({
    seed, view, grid: L.grid,
    layers: STACK.layers,
    stages: [
      {
        name: 'far',
        paint(ctx) {
          if (!showFar) return;
          const F = ctx.layers.far;
          const detail = STACK.planes[1].detail;

          // Pale misty distant Kunlun hills & pagoda spires seen softly through the conservatory glass
          const hill = new Int16Array(F.w);
          for (let x = 0; x < F.w; x++) {
            const a = (x / F.w) * Math.PI * 2;
            const h = 0.34
              + 0.08 * Math.sin(a * 1.0 + 0.5)
              + 0.05 * Math.sin(a * 2.0 + 1.9)
              + 0.03 * Math.sin(a * 4.0 + 0.3);
            hill[x] = Math.round(F.h * (1 - h));
          }
          const ridge = shapeFn(0, 0, F.w, F.h, (x, y) => (y >= hill[x] ? 1 : 0));
          paintSurface(F, ridge, formRelief({ shape: ridge, round: 28, bumps: [[0.015, 10]], seed }),
            matOf(HAZE, 4, 'grain', [40, 6], seed + 5, { detail, occ: 0 }));

          // Faint distant Kunlun pagoda spires rising into the warm afternoon haze
          for (const [sx, sh] of [[112, 138], [268, 166], [462, 152], [656, 144]]) {
            const y0 = F.h - sh;
            const spire = shapePoly([sx - 9, F.h, sx - 5, y0 + 26, sx, y0, sx + 5, y0 + 26, sx + 9, F.h]);
            paintSurface(F, spire, formFlat(), matOf(HAZE, 3, 'none', [8, 8], seed + sx, { detail, occ: 0 }));
            for (let t = 0; t < 3; t++) {
              const ey = y0 + 28 + t * 18;
              const ew = 10 + t * 4;
              const eave = shapePoly([sx - ew, ey + 3, sx, ey - 3, sx + ew, ey + 3]);
              paintSurface(F, eave, formFlat(), matOf(HAZE, 3, 'none', [8, 8], seed + sx + t, { detail, occ: 0 }));
            }
          }

          // Mid-distant lush hedge treeline visible through lower glass panes (just like glasshouse!)
          const hedge = new Int16Array(F.w);
          for (let x = 0; x < F.w; x++) {
            const a = (x / F.w) * Math.PI * 2;
            const bump = Math.abs(Math.sin(x * 0.085)) * 7 + Math.sin(a * 3.0) * 5;
            hedge[x] = Math.round(178 - bump);
          }
          const hedgeShape = shapeFn(0, 0, F.w, F.h, (x, y) => (y >= hedge[x] ? 1 : 0));
          paintSurface(F, hedgeShape, formRelief({ shape: hedgeShape, round: 12, bumps: [[0.05, 6]], seed: seed + 12 }),
            matOf(FOLIAGE, 7, 'grain', [16, 8], seed + 12, { detail, occ: 0 }));
        },
      },
      {
        name: 'mid',
        paint(ctx) {
          if (!showMid) return;
          const M = ctx.layers.mid;
          const zM = STACK.planes[0].z;
          const beamY = 74;

          // 1. Glazed pavilion lattice, filigree beam & slender columns
          paintPavilionLattice(M, M.w, M.h, beamY, zM);

          // 2. Low sunlit terracotta brick parapet wall running across the courtyard (y: 196..252)
          const wallRect = shapeRect(0, 198, M.w, 54);
          paintSurface(M, wallRect, formFlat({ origin: [0, 198] }),
            matOf(BRICK, 7, 'courses', [16, 6], seed + 21, { occ: 0 }), { z: zM });
          // Stone coping ledge on top of brick parapet
          const cap = shapeRect(0, 194, M.w, 5);
          paintSurface(M, cap, formPlane({ pitch: 55, normal: [0, -0.85] }),
            matOf(BRICK, 10, 'courses', [24, 5], seed + 22, { occ: 0 }), { z: zM });

          // 3. Tiled warm terracotta courtyard floor band at bottom (y: 252..288)
          const floor = shapeRect(0, 252, M.w, 36);
          paintSurface(M, floor, formPlane({ pitch: 65, normal: [0, -0.9] }),
            matOf(BRICK, 8, 'courses', [22, 7], seed + 23, { occ: 0 }), { z: zM });

          // 3b. Crisp diagonal lattice shadow bands across the brick wall & tiled floor (glasshouse gobo look!)
          for (let sx = -120; sx < M.w + 120; sx += 42) {
            const band = shapePoly([
              sx, 194,
              sx + 12, 194,
              sx + 64, 288,
              sx + 52, 288,
            ]);
            paintSurface(M, band, formFlat(),
              matOf(BRICK, 3, 'courses', [16, 6], seed + 29, { occ: 0 }), { z: zM - 0.002 });
          }

          // 3c. Tranquil Koi & Lotus Water Basin on the left courtyard floor (x: 34..186, y: 256..282)
          const pondRim = shapeRect(32, 254, 156, 30);
          paintSurface(M, pondRim, formBevel(pondRim, { width: 2 }),
            matOf(HAZE, 6, 'courses', [16, 5], seed + 35, { occ: 0 }), { z: zM - 0.006 });
          M.brush({ z: zM - 0.008, occ: 0 });
          M.rect(36, 258, 148, 22, FOLIAGE[1]);
          M.rect(36, 258, 148, 4, FOLIAGE[2]);
          // Little orange-white koi fish & green lily pads!
          for (const [fx, fy, col] of [[68, 268, CRIMSON[7]], [102, 265, HAZE[11]], [136, 272, BRONZE[8]], [158, 264, CRIMSON[6]]]) {
            M.rect(fx, fy, 7, 3, col);
            M.rect(fx + 7, fy + 1, 2, 1, HAZE[11]);
          }
          for (const [pxL, pyL] of [[50, 263], [88, 273], [122, 262], [168, 271]]) {
            M.rect(pxL, pyL, 8, 4, FOLIAGE[6]);
            M.rect(pxL + 1, pyL + 1, 5, 2, FOLIAGE[9]);
          }

          // 4. LEFT SECTION (x: 20..195): Gnarled Palm/Pine Tree + Hanging Basket + Mossy Stone Lantern
          // Curved segmented palm trunk
          for (let ty = 114; ty < 252; ty += 5) {
            const curve = Math.round(Math.sin((ty - 114) * 0.022) * 5);
            const seg = shapeRect(72 + curve, ty, 11, 6);
            paintSurface(M, seg, formRound({ of: 'cylinder', box: [72 + curve, ty, 11, 6] }),
              matOf(WOOD, 6 + ((ty / 5) % 2), 'none', [4, 4], seed + ty, { occ: 0 }), { z: zM - 0.01 });
          }
          paintFrond(M, 76, 114, -1, 56, 46, seed + 30, zM - 0.02);
          paintFrond(M, 78, 112, -1, 46, 30, seed + 31, zM - 0.02);
          paintFrond(M, 82, 112, 1, 58, 44, seed + 32, zM - 0.02);
          paintFrond(M, 84, 116, 1, 44, 28, seed + 33, zM - 0.02);
          paintShrub(M, 78, 114, 18, 12, seed + 34, zM - 0.015, 7);

          // 5. CENTER-LEFT (x: 175..345): Broad-Leaf Banana & Fern Grove!
          paintShrub(M, 215, 232, 34, 20, seed + 40, zM - 0.01, 5);
          paintShrub(M, 288, 236, 42, 22, seed + 41, zM - 0.01, 6);
          paintBananaLeaf(M, 236, 226, -125, 68, 14, seed + 42, zM - 0.02);
          paintBananaLeaf(M, 240, 222, -72, 76, 15, seed + 43, zM - 0.02);
          paintBananaLeaf(M, 244, 224, -32, 62, 13, seed + 44, zM - 0.02);
          paintBananaLeaf(M, 294, 232, -110, 58, 12, seed + 45, zM - 0.02);
          paintBananaLeaf(M, 298, 230, -52, 54, 11, seed + 46, zM - 0.02);

          // 6. CENTER (x: 345..470): Wooden Ceremonial Bench + Sleeping Calico Sol Cat + Hanging Basket!
          const bx = 358, by = 236;
          for (const ly of [0, 5, 11]) {
            const slat = shapeRect(bx, by + ly, 86, 3);
            paintSurface(M, slat, formBevel(slat, { width: 1 }),
              matOf(WOOD, 7, 'boards', [22, 3], seed + 50 + ly, { occ: 0 }), { z: zM - 0.02 });
          }
          M.brush({ z: zM - 0.01, occ: 0 });
          M.rect(bx + 6, by + 11, 3, 14, IRON[1]);
          M.rect(bx + 76, by + 11, 3, 14, IRON[1]);
          // Little sleeping white-and-gold Sol cat curled on the sunlit bench!
          M.brush({ z: zM - 0.025, occ: 0 });
          M.rect(bx + 18, by + 1, 18, 6, HAZE[11]); // cream body
          M.rect(bx + 20, by + 0, 7, 4, BRONZE[8]); // golden patch
          M.rect(bx + 14, by + 2, 6, 5, HAZE[11]);  // curled head
          M.rect(bx + 15, by + 0, 2, 2, BRONZE[7]); // ear
          M.rect(bx + 19, by + 0, 2, 2, BRONZE[7]); // ear
          M.rect(bx + 35, by + 3, 5, 2, BRONZE[7]); // tail

          // Hanging fern baskets suspended from the filigree beam
          for (const [hx, hy] of [[248, 122], [536, 130]]) {
            M.brush({ z: zM - 0.01, occ: 0 });
            M.rect(hx - 1, beamY + 13, 1, hy - (beamY + 13), IRON[2]);
            M.rect(hx + 1, beamY + 13, 1, hy - (beamY + 13), IRON[2]);
            paintTerracottaPot(M, hx, hy + 10, 16, 10, seed + hx, zM - 0.015);
            paintFrond(M, hx + 4, hy + 2, 1, 24, 24, seed + hx + 2, zM - 0.02);
          }

          // 7. CENTER-RIGHT (x: 470..615): Taoist Crimson-Gold Banners + Warm Glowing Shrine Lantern!
          for (const [tx, ty] of [[492, beamY + 14], [584, beamY + 14]]) {
            const ban = shapePoly([tx, ty, tx + 14, ty, tx + 14, ty + 48, tx + 7, ty + 58, tx, ty + 48]);
            paintSurface(M, ban, formRidged(formFlat(), { along: 'u', period: 5, profile: 'round' }),
              matOf(CRIMSON, 5, 'streaks', [3, 16], seed + tx, { occ: 0 }), { z: zM - 0.01 });
            M.brush({ z: zM - 0.015, occ: 0, emis: 120 });
            M.rect(tx + 6, ty + 8, 2, 34, BRONZE[9]);
            M.rect(tx + 3, ty + 14, 8, 2, BRONZE[9]);
            M.rect(tx + 3, ty + 24, 8, 2, BRONZE[9]);
            M.brush({ z: zM, occ: 0, emis: 0 });
          }
          // Glowing bronze lantern hanging between banners
          M.brush({ z: zM - 0.01, occ: 0 });
          M.rect(544, beamY + 14, 2, 22, IRON[1]);
          M.rect(539, beamY + 36, 12, 3, BRONZE[6]);
          M.rect(539, beamY + 51, 12, 3, BRONZE[6]);
          M.brush({ z: zM - 0.015, occ: 0, emis: 230 });
          M.rect(541, beamY + 39, 8, 12, BRONZE[9]);
          M.brush({ z: zM, occ: 0, emis: 0 });

          // 8. RIGHT SECTION (x: 615..755): Dense Foliage Bank + Tiered Wooden Pot Shelf + Tall Ladder!
          paintShrub(M, 694, 188, 56, 38, seed + 60, zM - 0.005, 4);
          // Wooden 2-tier greenhouse shelf
          for (const sy of [212, 238]) {
            const plank = shapeRect(622, sy, 130, 4);
            paintSurface(M, plank, formBevel(plank, { width: 1 }),
              matOf(WOOD, 7, 'boards', [24, 3], seed + sy, { occ: 0 }), { z: zM - 0.015 });
            for (let px0 = 632; px0 < 742; px0 += 18) {
              paintTerracottaPot(M, px0, sy, 11, 10, seed + px0 + sy, zM - 0.02);
            }
          }
          // Tall leaning wooden ladder climbing into the sunlit rafters!
          for (let step = 0; step < 15; step++) {
            const ly = 250 - step * 11;
            const lx = 668 + Math.round(step * 2.6);
            M.brush({ z: zM - 0.025, occ: 0 });
            M.rect(lx, ly, 16, 2, WOOD[8]);
            M.rect(lx, ly - 11, 2, 12, WOOD[6]);
            M.rect(lx + 14, ly - 11, 2, 12, WOOD[6]);
          }

          // 9. Hanging Jade Vines across the beam
          paintHangingVines(M, 30, 740, beamY + 13, seed + 88, zM - 0.02);

          bakeOcclusion(M);
        },
      },
      {
        name: 'fore',
        paint(ctx) {
          if (!showFore) return;
          const N = ctx.layers.fore;

          // 1. Curved Dark Cast-Iron Dome Arch Ribs framing the top of the viewport (glasshouse signature!)
          // Arch spanning cleanly across 768px (2 graceful arches side-by-side so it tiles seamlessly!)
          for (const archX of [192, 576]) {
            const archR = 230;
            const archCY = 224;
            for (let x = archX - 192; x < archX + 192; x++) {
              const dx = x - archX;
              const yCurve = Math.round(archCY - Math.sqrt(Math.max(0, archR * archR - dx * dx)));
              // Main thick arch rib
              N.rect(x, Math.max(0, yCurve - 3), 2, 5, IRON[0]);
              // Upper lattice cross-rings in the spandrel corners above the arch
              if (yCurve > 12) {
                for (let ry = 4; ry < yCurve - 6; ry += 12) {
                  if (x % 12 === 0) N.rect(x, ry, 2, 10, IRON[0]);
                  if (ry % 12 === 4) N.rect(x, ry, 1, 2, IRON[0]);
                }
              }
            }
            // Radial glazing ribs inside the dome
            for (let a = -68; a <= 68; a += 17) {
              const rad = (a * Math.PI) / 180;
              for (let r = 152; r < archR; r += 2) {
                const rx = Math.round(archX + Math.sin(rad) * r);
                const ry = Math.round(archCY - Math.cos(rad) * r);
                if (ry >= 0 && ry < 76) N.rect(rx, ry, 2, 2, IRON[0]);
              }
            }
            // Horizontal dome purlins
            for (const py of [24, 48, 68]) {
              for (let x = archX - 192; x < archX + 192; x++) {
                const dx = x - archX;
                const yCurve = Math.round(archCY - Math.sqrt(Math.max(0, archR * archR - dx * dx)));
                if (py > yCurve) N.rect(x, py, 2, 2, IRON[0]);
              }
            }
          }

          // 2. Organic Pointed Heart / Monstera Foreground Framing Leaves in bottom corners (crisp deep ink!)
          const paintCornerLeaf = (x0, y0, tipX, tipY, spread) => {
            const mx = (x0 + tipX) * 0.5, my = (y0 + tipY) * 0.5;
            const dx = tipX - x0, dy = tipY - y0;
            const len = Math.hypot(dx, dy) || 1;
            const nx = -dy / len, ny = dx / len;
            const leaf = shapePoly([
              x0, y0,
              mx + nx * spread, my + ny * spread,
              tipX, tipY,
              mx - nx * spread, my - ny * spread,
            ]);
            paintSurface(N, leaf, formFlat(), { ramp: IRON, body: 0 }, { z: 0.14 });
          };
          // Bottom-left climbing heart-leaf vine
          paintCornerLeaf(-8, 178, 34, 152, 16);
          paintCornerLeaf(-6, 224, 48, 206, 20);
          paintCornerLeaf(-4, 266, 60, 248, 22);
          paintCornerLeaf(12, 294, 88, 266, 18);
          // Bottom-right monstera cluster
          paintCornerLeaf(776, 210, 728, 192, 18);
          paintCornerLeaf(774, 254, 706, 232, 22);
          paintCornerLeaf(754, 294, 668, 262, 20);
        },
      },
    ],
  });
}

// ---- 3. Golden Afternoon Sun + Dithered Sun Disc + Volumetric Diagonal Shafts ----
const KEY = keyLight({ azimuth: 128, elevation: 44 });
const ENV = withUrlEnv(STACK.apply(mergeEnv({
  palette: 'kunlun_afternoon',
  sky: {
    top: [0.84, 0.80, 0.62],
    bottom: [0.98, 0.94, 0.78],
    // Luminous dithered golden afternoon sun disc glowing right behind the left glasshouse dome!
    glow: {
      x: 0.17, y: 0.26, radius: 0.36, radiusY: 0.48,
      levels: 4, dither: 0.26,
      ramp: [
        hexToLinear(0xe6d8a8),
        hexToLinear(0xf2e6bc),
        hexToLinear(0xfaf2d4),
        hexToLinear(0xfffff0),
      ],
    },
  },
  ambient: { near: [0.42, 0.42, 0.36], far: [0.74, 0.72, 0.58] },
  sun: { color: [1.0, 0.94, 0.74], intensity: 1.55, cast: { floor: 0.42, floorFar: 0.62 }, farWell: 1 },
  gi: { sky: [0.42, 0.44, 0.34], skyBelow: 0.24, emissiveGain: 1.7 },
  rim: { plane: true, width: 2, color: [1.0, 0.96, 0.80], gain: 1.15 },
  areas: [],
  shafts: {
    mode: 'parallel', dir: [0.48, 1.0], color: [1.0, 0.96, 0.76],
    intensity: 0.52, levels: 3, streak: { contrast: 0.36 },
    source: { x: 0.17, y: 0.0, radius: 0.32, radiusY: 0.95, power: 1.5 },
  },
  bloom: { threshold: 0.85, intensity: 1.0, radius: S.len(8), halo: 0.10, quant: 0.05 },
  lights: { wobble: 0.0, dither: 0.025 },
  grade: { dither: 0.03, ditherFar: 0.02 },
  frame: [0.004, 0.009, 0.010], toe: [0.01, 0.015, 0.015, 4], actorLight: [0.34, 0.36, 0.30],
  dark: 0.18,
  litClamp: 1.0, emissiveGain: 0.72,
}, KEY)));

/** Build diagonal lattice gobo darkness map (patterned sunlight stripes like glasshouse-afternoon!) */
function buildLatticeGobo(W, H) {
  const tile = 2;
  const cols = Math.ceil(W / tile), rows = Math.ceil(H / tile);
  const data = new Uint8Array(cols * rows);
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      const wx = c * tile, wy = r * tile;
      // Diagonal shadow bands cast by the arched roof ribs onto the lower wall & floor
      const diag = (wx - wy * 0.56);
      const stripe = ((diag % 38) + 38) % 38;
      const inShadow = (wy > 186) && (stripe < 11);
      // Darker shaded zone under the right-hand foliage shelf
      const rightShade = (wx > 610 && wy > 170) ? 140 : 0;
      data[r * cols + c] = Math.min(255, (inShadow ? 195 : 0) + rightShade);
    }
  }
  return { cols, rows, data, tile };
}

function kunlunAfternoonScene(app) {
  const W = app.width, H = app.height;
  const mode = String(app.param('mode', 'full'));
  const L = makeGrid(W, H);
  const baked = bake(L, app.seed, [W, H], mode);
  const cam = createCamera({ viewW: W, viewH: H, seed: app.seed });
  cam.setScene({ pxW: L.worldW, pxH: L.worldH });
  cam.snap({ x: 0, y: 0, w: W, h: H, vx: 0, onGround: true });

  const wind = createWind({ x: 5, gust: 3, seed: app.seed });
  const ps = createParticles({ capacity: 96, seed: app.seed });
  const life = createLife({ wind, particles: ps, events: app.events, view: [W, H], seed: app.seed });

  if (mode === 'full' || mode === 'mid') {
    life.add(createLamp({ x: 545, y: 118, color: LAMP_COL, intensity: 1.25, radius: 84, model: 'steady', name: 'lantern' }));
  }

  return {
    camera: cam,
    enter() {
      const envNow = (mode === 'sky' || mode === 'full')
        ? Object.assign({}, ENV, { well: { x: 140, parallax: 1.0 } })
        : Object.assign({}, ENV, { shafts: { intensity: 0 }, well: { x: 140, parallax: 1.0 } });
      app.renderer?.setEnvironment(envNow);
      app.renderer?.preloadPalette('kunlun_afternoon');
      const gobo = buildLatticeGobo(W, H);
      app.renderer?.setDarkMap(gobo.cols, gobo.rows, gobo.data, { tile: gobo.tile });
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
  canvas, ...FRAME, seed: 11,
  scenes: { kunlun: kunlunAfternoonScene },
  initial: 'kunlun',
  rendererOptions: { depth: STACK.depth },
});
app.start();
