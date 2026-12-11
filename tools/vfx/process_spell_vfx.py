#!/usr/bin/env python3
"""
PVTT Spell VFX Post-Processing & 5ft-Grid QA Compositor
- Slices 2x4 (or RxC) AI-generated black-bg sprite sheets
- Lifts black floor to remove compression noise
- Aligns frames by 3/4 isometric ground ellipse center (exact concentric match!)
- Downscales with Nearest-neighbor to crisp pixel resolution (64/96/128 px)
- Exports solid-core high-opacity RGBA strip (for Godot BLEND_MODE_MIX — rich dense flames)
  and ADD strip, manifest JSON, and an accurate D&D 5r 5ft-grid QA preview GIF.
"""

import argparse
import json
import math
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw


def clean_black(cell_arr: np.ndarray, floor: int = 14) -> np.ndarray:
    lum = cell_arr.max(axis=2)
    out = cell_arr.copy()
    out[lum < floor] = 0
    out = np.clip(out - floor, 0, 255)
    scale = 255.0 / (255.0 - floor)
    return np.clip(np.round(out * scale), 0, 255).astype(np.uint8)


def build_solid_core_rgba(pix_rgb: np.ndarray, solid_knee: float = 72.0) -> np.ndarray:
    """
    Converts black-background pixel VFX into a dense, rich, solid-core RGBA sprite:
    - Flame body & dark-red smoke (lum >= solid_knee) reach ~95-100% opacity so floor
      planks do NOT bleed through the fire.
    - Soft outer glow (0 < lum < solid_knee) tapers smoothly to 0 alpha without dark fringes.
    """
    lum = pix_rgb.max(axis=2).astype(np.float32)
    # Steep opacity ramp so crimson flames & smoke are dense/opaque, not ghostly
    alpha_f = np.clip(lum / solid_knee, 0.0, 1.0) ** 0.72
    alpha_u8 = np.clip(np.round(alpha_f * 255.0), 0, 255).astype(np.uint8)

    rgba = np.zeros((pix_rgb.shape[0], pix_rgb.shape[1], 4), dtype=np.uint8)
    # Gently boost RGB only in the faint glow tail (lum < solid_knee) to prevent black fringe
    # while preserving true rich crimson/orange/gold colors in the solid body!
    boost = np.where(lum > 0, np.clip(1.0 / np.maximum(alpha_f, 0.25), 1.0, 1.45), 0.0)
    for ch in range(3):
        rgba[:, :, ch] = np.clip(np.round(pix_rgb[:, :, ch].astype(np.float32) * boost), 0, 255).astype(np.uint8)
    rgba[:, :, 3] = alpha_u8
    return rgba


def draw_iso_aoe_grid(
    width: int,
    height: int,
    center_x: float,
    center_y: float,
    tile_w: float,
    tile_h: float,
    radius_tiles: float,
    fill_rgba=(215, 70, 40, 52),
    outline_rgba=(243, 207, 138, 175),
) -> Image.Image:
    """Draws D&D 5r isometric 5ft tactical grid cells inside a circular AoE radius."""
    overlay = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay, "RGBA")

    r_ceil = int(math.ceil(radius_tiles)) + 1
    for gx in range(-r_ceil, r_ceil + 1):
        for gy in range(-r_ceil, r_ceil + 1):
            cx_g = gx + 0.5
            cy_g = gy + 0.5
            if math.hypot(cx_g, cy_g) <= radius_tiles:
                corners = []
                for dx, dy in [(0, 0), (1, 0), (1, 1), (0, 1)]:
                    ix = gx + dx
                    iy = gy + dy
                    sx = center_x + (ix - iy) * (tile_w * 0.5)
                    sy = center_y + (ix + iy) * (tile_h * 0.5)
                    corners.append((sx, sy))
                draw.polygon(corners, fill=fill_rgba, outline=outline_rgba)

    rx = radius_tiles * tile_w * 0.7071
    ry = radius_tiles * tile_h * 0.7071
    draw.ellipse(
        [center_x - rx, center_y - ry, center_x + rx, center_y + ry],
        outline=(243, 207, 138, 225),
        width=2,
    )
    return overlay


def measure_ground_ring_center_y(frame_rgb: np.ndarray, threshold: int = 40) -> tuple[float, float, float]:
    """
    Finds the exact vertical center (ring_cy), horizontal radius (rx), and vertical radius (ry)
    of the 3/4 isometric ground shockwave ellipse from its leftmost/rightmost tips.
    """
    lum = frame_rgb.max(axis=2)
    ys, xs = np.where(lum > threshold)
    x_min, x_max = int(xs.min()), int(xs.max())
    y_bot = int(ys.max())
    left_ys = np.where(lum[:, x_min : min(x_min + 4, frame_rgb.shape[1])].max(axis=1) > threshold)[0]
    right_ys = np.where(lum[:, max(0, x_max - 3) : x_max + 1].max(axis=1) > threshold)[0]
    ring_cy = float(np.median(np.concatenate([left_ys, right_ys])))
    rx = (x_max - x_min) / 2.0
    ry = max(1.0, y_bot - ring_cy)
    return ring_cy, rx, ry


def process_iso_spell_sheet(
    src_path: Path,
    out_dir: Path,
    spell_id: str,
    name_zh: str,
    aoe_shape: str = "sphere",
    aoe_radius_ft: int = 20,
    target_px: int = 128,
    rows: int = 2,
    cols: int = 4,
    fps: int = 12,
    tavern_path: Path | None = None,
    tile_px_w: float = 82.0,
    tile_px_h: float = 41.0,
) -> dict:
    out_dir.mkdir(parents=True, exist_ok=True)
    im = Image.open(src_path).convert("RGB")
    W, H = im.size
    arr = np.array(im, dtype=np.int16)
    arr[H - 90 : H, W - 90 : W] = 0

    cell_w = W // cols
    cell_h = H // rows
    raw_cells = []
    stats = []

    for r in range(rows):
        for c in range(cols):
            cell = clean_black(arr[r * cell_h : (r + 1) * cell_h, c * cell_w : (c + 1) * cell_w], floor=14)
            ys, xs = np.where(cell.max(axis=2) > 20)
            bx0, bx1 = int(xs.min()), int(xs.max())
            by0, by1 = int(ys.min()), int(ys.max())
            cx = (bx0 + bx1) / 2.0
            raw_cells.append(cell)
            stats.append((cx, by0, by1, bx1 - bx0 + 1, by1 - by0 + 1))

    # Measure exact ellipse center on Frames 1..5 (all have ground rings!)
    ring_centers = {}
    for idx in range(min(5, len(raw_cells))):
        rcy, rx, ry = measure_ground_ring_center_y(raw_cells[idx], threshold=35)
        ring_centers[idx] = (rcy, rx, ry)

    r2_ring_cy = ring_centers[cols][0] if cols in ring_centers else stats[cols][2] - 80.0
    max_w = max(s[3] for s in stats)
    max_h = max(s[4] for s in stats)
    crop_sz = int(math.ceil(max(max_w, max_h) * 1.12))

    # Place EVERY frame's true ground-ellipse CENTER at exact uv_y = 0.74 of the square frame!
    anchor_uv_y = 0.74
    target_center_y = int(round(crop_sz * anchor_uv_y))

    ring_width_ratio = round((ring_centers[2][1] * 2.0) / float(crop_sz), 3)

    frames_rgb = []
    frames_rgba = []
    for idx, (cell, (cx, by0, by1, bw, bh)) in enumerate(zip(raw_cells, stats)):
        if idx in ring_centers:
            src_cy = ring_centers[idx][0]
        else:
            # Frames 6-8 (rising smoke/sparks): keep locked to Row 2's ground-ring center
            src_cy = r2_ring_cy
        src_cx = cx if idx < (rows * cols - 2) else stats[cols][0]

        canvas = np.zeros((crop_sz, crop_sz, 3), dtype=np.uint8)
        sx0 = int(round(src_cx)) - crop_sz // 2
        sy0 = int(round(src_cy)) - target_center_y
        ox0, oy0 = max(0, sx0), max(0, sy0)
        ox1, oy1 = min(cell.shape[1], sx0 + crop_sz), min(cell.shape[0], sy0 + crop_sz)
        dx0, dy0 = ox0 - sx0, oy0 - sy0
        canvas[dy0 : dy0 + (oy1 - oy0), dx0 : dx0 + (ox1 - ox0)] = cell[oy0:oy1, ox0:ox1]

        pix = np.array(
            Image.fromarray(canvas, mode="RGB").resize((target_px, target_px), Image.Resampling.NEAREST),
            dtype=np.uint8,
        )
        frames_rgb.append(pix)
        frames_rgba.append(build_solid_core_rgba(pix, solid_knee=72.0))

    n_frames = rows * cols
    add_name = f"vfx_{spell_id}_iso_add_{target_px}x{target_px}_{n_frames}f.png"
    rgba_name = f"vfx_{spell_id}_iso_rgba_{target_px}x{target_px}_{n_frames}f.png"
    Image.fromarray(np.concatenate(frames_rgb, axis=1), mode="RGB").save(out_dir / add_name)
    Image.fromarray(np.concatenate(frames_rgba, axis=1), mode="RGBA").save(out_dir / rgba_name)

    manifest = {
        "spell_id": spell_id,
        "name_zh": name_zh,
        "ruleset": "dnd5r_2024",
        "perspective": "3/4_isometric_2to1",
        "aoe_shape": aoe_shape,
        "aoe_radius_ft": aoe_radius_ft,
        "aoe_diameter_ft": aoe_radius_ft * 2,
        "aoe_diameter_tiles": (aoe_radius_ft * 2) / 5.0,
        "phases": {
            "impact": {
                "texture_rgba": f"res://assets/vfx/spells/{spell_id}/{rgba_name}",
                "texture_additive": f"res://assets/vfx/spells/{spell_id}/{add_name}",
                "cell": [target_px, target_px],
                "frames": n_frames,
                "fps": fps,
                "blend_mode": "mix",
                "texture_filter": "nearest",
                "anchor_uv": [0.5, anchor_uv_y],
                "ring_width_ratio": ring_width_ratio,
                "hitstop_sec": 0.05,
                "camera_shake_frame": 2,
                "light_flash": {
                    "color": "#F3CF8A",
                    "peak_energy": 2.4,
                    "radius_tiles": aoe_radius_ft / 5.0,
                },
            }
        },
    }
    (out_dir / f"{spell_id}_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")

    if tavern_path and tavern_path.exists():
        tavern = Image.open(tavern_path).convert("RGB")
        tw, th = tavern.size
        vw, vh = 860, 560
        cx0 = max(0, (tw - vw) // 2)
        cy0 = max(0, (th - vh) // 2 + 10)
        bg_pil = tavern.crop((cx0, cy0, cx0 + vw, cy0 + vh))

        radius_tiles = aoe_radius_ft / 5.0
        impact_x, impact_y = vw // 2 - 10, int(vh * 0.62)

        grid_overlay = draw_iso_aoe_grid(vw, vh, impact_x, impact_y, tile_px_w, tile_px_h, radius_tiles)

        # Match exact horizontal diameter of the 20ft-radius iso ellipse
        ellipse_diam_px = 2.0 * radius_tiles * tile_px_w * 0.7071
        disp_w = int(round(ellipse_diam_px / ring_width_ratio))
        # Match vertical perspective gently so ground ring aligns tightly with 2:1 floor ellipse
        # (measured ring aspect is ~0.36 vs floor 0.50 -> +18% vertical lift keeps pixels crisp while hugging ellipse)
        disp_h = int(round(disp_w * 1.18))
        print(f"5r 20ft-radius (8 tiles): ellipse_diam={ellipse_diam_px:.1f}px -> disp={disp_w}x{disp_h}px, anchor_uv_y={anchor_uv_y}")

        yy, xx = np.mgrid[0:vh, 0:vw]
        dist_iso = np.sqrt(((xx - impact_x) / 1.0) ** 2 + ((yy - impact_y) / 0.52) ** 2)
        light_falloff = np.clip(1.0 - dist_iso / (ellipse_diam_px * 0.72), 0.0, 1.0) ** 1.8
        warm_rgb = np.array([255.0, 175.0, 80.0], dtype=np.float32)

        light_energies = [0.18, 0.34, 0.48, 0.38, 0.24, 0.14, 0.06, 0.02]
        shake_offsets = [(0, 0), (2, -2), (-5, 4), (4, -3), (-2, 1), (0, 0), (0, 0), (0, 0)]

        # Place anchor_uv (0.5, anchor_uv_y) EXACTLY on (impact_x, impact_y)!
        base_x0 = impact_x - disp_w // 2
        base_y0 = impact_y - int(round(disp_h * anchor_uv_y))

        bg_with_grid = Image.alpha_composite(bg_pil.convert("RGBA"), grid_overlay).convert("RGB")
        bg_grid_arr = np.array(bg_with_grid, dtype=np.float32)
        bg_plain_arr = np.array(bg_pil, dtype=np.float32)

        gif_frames = [bg_with_grid]

        for i in range(n_frames):
            base_arr = bg_grid_arr.copy() if i < 5 else bg_plain_arr.copy()
            e = light_energies[i]
            base_arr = np.clip(base_arr + light_falloff[:, :, None] * warm_rgb[None, None, :] * e, 0, 255)

            # High-opacity solid-core RGBA alpha-blend (BLEND_MODE_MIX)
            f_rgba = np.array(
                Image.fromarray(frames_rgba[i], mode="RGBA").resize((disp_w, disp_h), Image.Resampling.NEAREST),
                dtype=np.float32,
            )
            f_rgb_add = np.array(
                Image.fromarray(frames_rgb[i], mode="RGB").resize((disp_w, disp_h), Image.Resampling.NEAREST),
                dtype=np.float32,
            )

            sx, sy = shake_offsets[i]
            x0, y0 = base_x0 + sx, base_y0 + sy
            vx0, vy0 = max(0, x0), max(0, y0)
            vx1, vy1 = min(vw, x0 + disp_w), min(vh, y0 + disp_h)
            fx0, fy0 = vx0 - x0, vy0 - y0
            fx1, fy1 = fx0 + (vx1 - vx0), fy0 + (vy1 - vy0)

            if vx1 > vx0 and vy1 > vy0:
                dst = base_arr[vy0:vy1, vx0:vx1]
                src_rgb = f_rgba[fy0:fy1, fx0:fx1, :3]
                src_a = f_rgba[fy0:fy1, fx0:fx1, 3:4] / 255.0
                # Dense opaque flame blend (MIX)
                blended = src_rgb * src_a + dst * (1.0 - src_a)
                # Subtle 18% additive bloom only on hottest incandescent core (>190)
                hot = np.clip((f_rgb_add[fy0:fy1, fx0:fx1] - 185.0) * 0.25, 0.0, 255.0)
                base_arr[vy0:vy1, vx0:vx1] = np.clip(blended + hot, 0, 255)

            gif_frames.append(Image.fromarray(base_arr.astype(np.uint8), mode="RGB"))

        gif_frames.append(bg_pil)

        durations = [420, 80, 75, 100, 100, 85, 85, 85, 95, 380]
        gif_frames[0].save(
            out_dir / f"vfx_{spell_id}_5r_8tiles_preview.gif",
            save_all=True,
            append_images=gif_frames[1:],
            duration=durations,
            loop=0,
            optimize=True,
        )
        gif_frames[3].save(out_dir / f"vfx_{spell_id}_5r_8tiles_peak_qa.png")

    return manifest


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--spell-id", default="fireball")
    ap.add_argument("--name-zh", default="火球术")
    ap.add_argument("--radius-ft", type=int, default=20)
    ap.add_argument("--target-px", type=int, default=128)
    ap.add_argument("--tavern", type=Path, default=None)
    args = ap.parse_args()
    process_iso_spell_sheet(
        src_path=args.src,
        out_dir=args.out,
        spell_id=args.spell_id,
        name_zh=args.name_zh,
        aoe_radius_ft=args.radius_ft,
        target_px=args.target_px,
        tavern_path=args.tavern,
    )
