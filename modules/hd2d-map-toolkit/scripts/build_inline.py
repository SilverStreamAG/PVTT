#!/usr/bin/env python3
"""Rebuild standalone index.html by inlining all 44 HD-pixel assets into src/dnd5r_bg3_hd2d_toolkit.html."""
import os
import base64

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC_HTML = os.path.join(ROOT, "src", "dnd5r_bg3_hd2d_toolkit.html")
OUT_HTML = os.path.join(ROOT, "index.html")
BIOME_DIR = os.path.join(ROOT, "assets", "biomes")
HERO_DIR = os.path.join(ROOT, "assets", "heroes")


def to_data_uri(path: str) -> str:
    with open(path, "rb") as f:
        return "data:image/png;base64," + base64.b64encode(f.read()).decode("ascii")


REPLACEMENTS = {
    "__ASSET_TEX_GRASS__":        os.path.join(BIOME_DIR, "tex_grass.png"),
    "__ASSET_TEX_DIRT__":         os.path.join(BIOME_DIR, "tex_dirt.png"),
    "__ASSET_TEX_SAND__":         os.path.join(BIOME_DIR, "tex_sand.png"),
    "__ASSET_TEX_SANDSTONE__":    os.path.join(BIOME_DIR, "tex_sandstone.png"),
    "__ASSET_TEX_WOOD__":         os.path.join(BIOME_DIR, "tex_wood.png"),
    "__ASSET_TEX_MAHOGANY__":     os.path.join(BIOME_DIR, "tex_mahogany.png"),
    "__ASSET_TEX_DUNGEON__":      os.path.join(BIOME_DIR, "tex_dungeon.png"),
    "__ASSET_TEX_SNOWSTONE__":    os.path.join(BIOME_DIR, "tex_snowstone.png"),
    "__ASSET_TEX_MARBLE__":       os.path.join(BIOME_DIR, "tex_marble.png"),
    "__ASSET_TEX_CLIFF__":        os.path.join(BIOME_DIR, "tex_cliff.png"),
    "__ASSET_TEX_PLASTER_WALL__": os.path.join(BIOME_DIR, "tex_plaster_wall.png"),
    "__ASSET_TEX_CRYPT_WALL__":   os.path.join(BIOME_DIR, "tex_crypt_wall.png"),
    "__ASSET_ARCH_DOOR_WOOD__":   os.path.join(BIOME_DIR, "arch_door_wood.png"),
    "__ASSET_ARCH_DOOR_IRON__":   os.path.join(BIOME_DIR, "arch_door_iron.png"),
    "__ASSET_ARCH_WIN_TAVERN__":  os.path.join(BIOME_DIR, "arch_win_tavern.png"),
    "__ASSET_ARCH_WIN_STONE__":   os.path.join(BIOME_DIR, "arch_win_stone.png"),
    "__ASSET_SURF_FIRE__":        os.path.join(BIOME_DIR, "surf_fire.png"),
    "__ASSET_SURF_OIL__":         os.path.join(BIOME_DIR, "surf_oil.png"),
    "__ASSET_SURF_ICE__":         os.path.join(BIOME_DIR, "surf_ice.png"),
    "__ASSET_DECAL_RUG__":        os.path.join(BIOME_DIR, "decal_rug.png"),
    "__ASSET_DECAL_LEAVES__":     os.path.join(BIOME_DIR, "decal_leaves.png"),
    "__ASSET_DECAL_LILY__":       os.path.join(BIOME_DIR, "decal_lily.png"),
    "__ASSET_PROP_PINE__":        os.path.join(BIOME_DIR, "prop_pine.png"),
    "__ASSET_PROP_MAPLE__":       os.path.join(BIOME_DIR, "prop_maple.png"),
    "__ASSET_PROP_GINKGO__":      os.path.join(BIOME_DIR, "prop_ginkgo.png"),
    "__ASSET_PROP_BOULDER__":     os.path.join(BIOME_DIR, "prop_boulder.png"),
    "__ASSET_PROP_LANTERN__":     os.path.join(BIOME_DIR, "prop_lantern.png"),
    "__ASSET_PROP_SHRINE__":      os.path.join(BIOME_DIR, "prop_shrine.png"),
    "__ASSET_PROP_PALM__":        os.path.join(BIOME_DIR, "prop_palm.png"),
    "__ASSET_PROP_OBELISK__":     os.path.join(BIOME_DIR, "prop_obelisk.png"),
    "__ASSET_PROP_TABLE__":       os.path.join(BIOME_DIR, "prop_table.png"),
    "__ASSET_PROP_BAR__":         os.path.join(BIOME_DIR, "prop_bar.png"),
    "__ASSET_PROP_BARRELS__":     os.path.join(BIOME_DIR, "prop_barrels.png"),
    "__ASSET_PROP_BOOKSHELF__":   os.path.join(BIOME_DIR, "prop_bookshelf.png"),
    "__ASSET_PROP_HEARTH__":      os.path.join(BIOME_DIR, "prop_hearth.png"),
    "__ASSET_PROP_RAILING__":     os.path.join(BIOME_DIR, "prop_railing.png"),
    "__ASSET_PROP_PILLAR__":      os.path.join(BIOME_DIR, "prop_pillar.png"),
    "__ASSET_PROP_BRAZIER__":     os.path.join(BIOME_DIR, "prop_brazier.png"),
    "__ASSET_PROP_ALTAR__":       os.path.join(BIOME_DIR, "prop_altar.png"),
    "__ASSET_PROP_CHEST__":       os.path.join(BIOME_DIR, "prop_chest.png"),
    "__ASSET_PROP_RUBBLE__":      os.path.join(BIOME_DIR, "prop_rubble.png"),
    "__ASSET_PROP_GATE__":        os.path.join(BIOME_DIR, "prop_gate.png"),
    "__ASSET_FIGHTER_8F__":       os.path.join(HERO_DIR, "fighter_8f_hd.png"),
    "__ASSET_WIZARD_8F__":        os.path.join(HERO_DIR, "wizard_8f_hd.png"),
}


def main() -> None:
    with open(SRC_HTML, "r", encoding="utf-8") as f:
        html = f.read()
    for placeholder, img_path in REPLACEMENTS.items():
        if placeholder not in html:
            raise ValueError(f"Missing placeholder in source HTML: {placeholder}")
        html = html.replace(placeholder, to_data_uri(img_path))
    with open(OUT_HTML, "w", encoding="utf-8") as f:
        f.write(html)
    print(f"Built {OUT_HTML} ({os.path.getsize(OUT_HTML):,} bytes)")


if __name__ == "__main__":
    main()
