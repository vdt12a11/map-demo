# Nine Sols: Pixel Kunlun (`NineSolsPixel`)

A **Godot 4** 2D Taopunk Metroidvania / Action-Platformer demo inspired by *Nine Sols*, featuring dynamic 6-band 2D pixel lighting, parallax ruins & chambers, anti-spam Parry + Unbounded Counter, Internal Damage, Talisman Qi Blast, Azure Bow, and an integrated **Hi-Bit Dark Samurai** playable character.

## Key Features
- **Full Nine Sols Combat & Movement Controller (`yi_player.gd`):**
  - 4-hit melee combo with input buffering, air-stall (`attack_flow_gravity`), and cross-state charge attack.
  - Anti-spam Parry command queue, Perfect Deflect (`Parry_ABC`), Imperfect Block (Internal Damage), and hold-to-charge **Unbounded Counter**.
  - Talisman Dash & Qi Detonation, Azure Bow, Medicine Pipe healing, Wall Stick / Wall Jump, Double Jump, and Dash Roll.
- **Hi-Bit Dark Samurai Integration (`assets/sprites/dark_samurai/`):**
  - Packaged with both **Baked VFX (`Attack1–4`)** and **Clean Body (`AttackClean1–4`)** Wide Lunge sets, plus synced Sekiro Guard & Deflect animations.
  - Press **`V`** in-game (or toggle `use_baked_attack_vfx` in the Inspector) to switch live between baked VFX and clean-body attacks.
- **Custom 2D Shaders & Visuals:**
  - `pixel_lit_hitflash.gdshader` (6-band dynamic 2D lighting, white hit-flash, crimson telegraph, i-frames blink).
  - `taopunk_water.gdshader`, `parry_ripple.gdshader`, `parallax_haze.gdshader`, `bayer_transition.gdshader`.
- **Enemies & World:** Minion, Spearman, and Gunboy enemies across multi-layer ruins/chamber levels (`scenes/world/ruins_level.tscn`, `main_level.tscn`).

## Controls
| Key | Action |
| :--- | :--- |
| `A` / `D` | Move Left / Right |
| `W` / `S` | Look / Aim Up / Down |
| `Space` / `K` | Jump / Double Jump / Wall Jump |
| `J` / `Z` | 4-Hit Attack Combo (hold for Charge Attack) |
| `L` / `X` | Parry / Deflect (hold for Unbounded Counter) |
| `Shift` / `C` | Dash |
| `I` / `F` | Talisman Dash & Detonate (uses Qi) |
| `U` / `Q` | Azure Bow |
| `R` / `H` | Medicine Pipe Heal |
| `V` | Toggle Attack VFX (`Baked in Sprite` ↔ `Clean Body`) |

## Project Structure
```text
NineSolsPixel/
├── project.godot
├── assets/
│   ├── environment/         # Ruins, chambers, tilesets, parallax layers
│   ├── props/               # Root node, jade shrine, lanterns, gates
│   └── sprites/
│       └── dark_samurai/    # Packaged Hi-Bit Dark Samurai SpriteFrames & atlases
├── scenes/
│   ├── player/yi_player.tscn
│   ├── enemies/
│   └── world/ruins_level.tscn
├── scripts/                 # Player, enemies, autoloads (Events, HitFeel), world builders
├── shaders/                 # Pixel lighting, water, parry ripple, transitions
└── tools/                   # Asset prep & pixelcore level generators
```

## Running the Project
1. Open **Godot 4.3+** (tested on Godot 4.7.2).
2. Import `project.godot` and press **F5** (launches `scenes/world/ruins_level.tscn`).
