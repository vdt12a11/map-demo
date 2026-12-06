import json, os, glob

base = r"d:\Gaming\Asset\Nine sol\Assets_1"
sa_dir = os.path.join(base, "SpriteAtlas")

for stem in [
    "HoHoYee_Run",
    "StealthGameMonster_Minion_idle",
    "StealthGameMonster_Minion_Walking",
    "StealthGameMonster_Minion_ForwardAttack",
    "StealthGameMonster_SpearMan_idle",
    "StealthGameMonster_GunBoy_idle",
]:
    with open(os.path.join(sa_dir, stem + "_pc_atlas.json"), "r", encoding="utf-8") as f:
        a = json.load(f)
    names = a.get("m_PackedSpriteNamesToIndex", [])
    rdm = a.get("m_RenderDataMap", [])
    settings = set(e["Value"].get("m_SettingsRaw", 0) for e in rdm)
    texs = glob.glob(os.path.join(base, "Texture2D", f"*-{stem}_master_atlas-*.png"))
    print(f"=== {stem} (n={len(names)}, rdm={len(rdm)}, settings={settings}, texs={len(texs)}) ===")
    for t in texs:
        from PIL import Image
        im = Image.open(t)
        print(f"  TEX: {os.path.basename(t)} size={im.size}")
    for n, e in zip(names[:14], rdm[:14]):
        v = e["Value"]
        tr = v["m_TextureRect"]
        tro = v["m_TextureRectOffset"]
        raw = v.get("m_SettingsRaw", 0)
        print(f"  {n:46s} rect=({tr['m_X']:.0f},{tr['m_Y']:.0f},{tr['m_Width']:.0f}x{tr['m_Height']:.0f}) off=({tro['m_X']:.0f},{tro['m_Y']:.0f}) raw={raw}")
