# D&D 5r Isometric Pixel Art Prototype (Godot 4.3+)

## Quickstart
1. Extract this folder and open `project.godot` in **Godot 4.3+**.
2. Pixel-perfect defaults are pre-configured:
   - `default_texture_filter = 0` (Nearest)
   - Viewport `480x270` scaled cleanly to `1280x720`
   - `snap_2d_transforms_to_pixel = true`
3. Press **F5** to run `scenes/main.tscn` (`Fighter` + `Wizard` + `VFXManager`).

## Included Assets (`assets/sprites/`)
- `fighter_sheet.png` (48x48 cells: Idle 4f, Walk 4f, Longsword Slash 6f)
- `wizard_sheet.png` (48x48 cells: Idle 4f, Walk 4f, Magic Missile Cast 5f, Fireball Cast 6f)
- `vfx_slash.png`, `vfx_magic_missile.png`, `vfx_fireball.png` + `sprites_manifest.json`
