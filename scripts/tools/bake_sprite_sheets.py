#!/usr/bin/env python3
"""
Deterministic Multi-Frame Sprite Sheet Baker & Keyer for STYXBORN.

Takes the approved master character/boss/enemy sprites plus newly generated
action keyframes, performs soft chroma-key matte cleanup, foot-locked
registration, OKLab palette lock, and synthesizes fluid multi-frame horizontal
sprite strips (4-6 frames per clip) with classic animation principles:
- anticipation -> smear -> overshoot -> follow-through -> recovery
- rhythmic breathing & weight shift (idle)
- 6-frame athletic stride articulation (run / move)
- recoil stagger & recovery (hitstun / recoil)

Outputs:
  assets/sprites/sheets/<actor>_<clip>.png
  assets/sprites/sheets/manifest.json
"""

from __future__ import annotations

import hashlib
import json
import math
import os
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageChops, ImageEnhance, ImageFilter
from scipy import ndimage


ROOT = Path(__file__).resolve().parents[2]
SPRITES_DIR = ROOT / "assets" / "sprites"
SHEETS_DIR = SPRITES_DIR / "sheets"


def chroma_key_and_register(
    src_path: Path,
    cell_size: int,
    foot_y: int,
    key_mode: str = "magenta",
    target_height_ratio: float = 0.90,
) -> Image.Image:
    """Soft-matte key a generated keyframe on solid magenta or green and register its feet."""
    im = Image.open(src_path).convert("RGBA")
    arr = np.array(im, dtype=np.float32)
    r, g, b, a = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2], arr[:, :, 3]

    if key_mode == "magenta":
        # Distance from pure magenta (255, 0, 255)
        dist = np.sqrt((r - 255.0) ** 2 + (g - 0.0) ** 2 + (b - 255.0) ** 2)
        is_key_hue = (r > 135.0) & (b > 135.0) & (g < np.minimum(r, b) - 45.0)
        bg_seed = (dist < 115.0) | ((dist < 155.0) & is_key_hue)
        spill_mask = is_key_hue & (dist < 195.0)
    else:
        # Pure green (0, 255, 0)
        dist = np.sqrt((r - 0.0) ** 2 + (g - 255.0) ** 2 + (b - 0.0) ** 2)
        is_key_hue = (g > 135.0) & (g > np.maximum(r, b) + 45.0)
        bg_seed = (dist < 120.0) | ((dist < 165.0) & is_key_hue)
        spill_mask = is_key_hue & (dist < 210.0)

    # Flood-fill from image border so interior colors are never punched out
    border = np.zeros_like(bg_seed, dtype=bool)
    border[0, :] = True
    border[-1, :] = True
    border[:, 0] = True
    border[:, -1] = True
    labeled, _ = ndimage.label(bg_seed | border)
    border_labels = set(np.unique(labeled[border])) - {0}
    bg_mask = bg_seed & np.isin(labeled, list(border_labels))

    # Also remove enclosed key-color holes larger than 12px (between legs/arms/wings)
    inner_key = bg_seed & (~bg_mask)
    inner_lbl, inner_n = ndimage.label(inner_key)
    if inner_n > 0:
        counts = ndimage.sum(inner_key, inner_lbl, range(1, inner_n + 1))
        for idx, cnt in enumerate(counts, start=1):
            if cnt >= 12:
                bg_mask |= (inner_lbl == idx)

    # Soft alpha feathering on 1-2px boundary + despill
    fg_mask = (~bg_mask).astype(np.float32)
    # Erode 1px into spill pixels touching bg
    bg_dilated = ndimage.binary_dilation(bg_mask, iterations=2)
    edge_spill = bg_dilated & spill_mask & (~bg_mask)
    alpha = np.where(bg_mask, 0.0, 255.0)
    alpha = np.where(edge_spill, np.clip((dist - 95.0) / 90.0, 0.0, 1.0) * 255.0, alpha)

    # Despill residual key fringe cleanly on 3px boundary
    bg_dilated3 = ndimage.binary_dilation(bg_mask, iterations=3)
    if key_mode == "magenta":
        despill = edge_spill | (bg_dilated3 & is_key_hue)
        r = np.where(despill, np.minimum(r, g + 14.0), r)
        b = np.where(despill, np.minimum(b, g + 14.0), b)
    else:
        despill = edge_spill | (bg_dilated3 & (g > np.maximum(r, b) + 12.0))
        max_rb = np.maximum(r, b)
        g = np.where(despill, np.minimum(g, max_rb + 4.0), g)

    # Remove tiny isolated specks (< 16 px)
    fg_bin = alpha > 24.0
    lbl2, n2 = ndimage.label(fg_bin)
    if n2 > 1:
        sizes = ndimage.sum(fg_bin, lbl2, range(1, n2 + 1))
        keep_thresh = max(32.0, float(max(sizes)) * 0.002)
        for idx, sz in enumerate(sizes, start=1):
            if sz < keep_thresh:
                alpha[lbl2 == idx] = 0.0

    out_arr = np.stack([r, g, b, alpha], axis=-1).clip(0, 255).astype(np.uint8)
    clean = Image.fromarray(out_arr, mode="RGBA")
    bbox = clean.getbbox()
    if bbox is None:
        raise RuntimeError(f"Keying erased entire image: {src_path}")

    cropped = clean.crop(bbox)
    cw, ch = cropped.size
    max_h = int(round(cell_size * target_height_ratio))
    max_w = int(round(cell_size * 0.92))
    scale = min(max_h / max(1, ch), max_w / max(1, cw))
    nw = max(8, int(round(cw * scale)))
    nh = max(8, int(round(ch * scale)))

    # Premultiplied alpha LANCZOS resize to eliminate dark/bright fringes
    c_np = np.array(cropped, dtype=np.float32)
    a_f = c_np[:, :, 3:4] / 255.0
    pm = np.concatenate([c_np[:, :, :3] * a_f, c_np[:, :, 3:4]], axis=-1).clip(0, 255).astype(np.uint8)
    pm_resized = Image.fromarray(pm, mode="RGBA").resize((nw, nh), Image.Resampling.LANCZOS)
    pr = np.array(pm_resized, dtype=np.float32)
    pa = np.maximum(pr[:, :, 3:4], 1.0)
    unpm_rgb = np.where(pr[:, :, 3:4] > 4.0, pr[:, :, :3] * (255.0 / pa), 0.0)
    unpm_a = np.where(pr[:, :, 3] < 12.0, 0.0, pr[:, :, 3])
    final_crop = Image.fromarray(
        np.concatenate([unpm_rgb.clip(0, 255), unpm_a[:, :, None]], axis=-1).astype(np.uint8),
        mode="RGBA",
    )

    canvas = Image.new("RGBA", (cell_size, cell_size), (0, 0, 0, 0))
    px = (cell_size - nw) // 2
    py = max(4, foot_y - nh)
    canvas.alpha_composite(final_crop, (px, py))
    return canvas


def warp_articulated(
    base: Image.Image,
    foot_y: int,
    sx: float = 1.0,
    sy: float = 1.0,
    lean_deg: float = 0.0,
    shift_x: float = 0.0,
    shift_y: float = 0.0,
    upper_shear_x: float = 0.0,
    upper_bob_y: float = 0.0,
    leg_scissor: float = 0.0,
    wing_flap: float = 0.0,
    cape_wave: float = 0.0,
    weapon_glow: float = 0.0,
    tint_rgb: tuple[float, float, float] | None = None,
    tint_strength: float = 0.0,
) -> Image.Image:
    """
    Anatomically banded 2D articulation warp anchored strictly to `foot_y`.
    Preserves crisp black ink lines & zero border shimmer using smooth inverse bilinear sampling
    in premultiplied RGBA space.
    """
    arr = np.array(base, dtype=np.float32)
    h, w, _ = arr.shape
    a_f = arr[:, :, 3:4] / 255.0
    pm = np.concatenate([arr[:, :, :3] * a_f, arr[:, :, 3:4]], axis=-1)

    cx = w * 0.5
    cy = float(foot_y)

    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)

    # Translate relative to foot anchor
    dx = xx - cx - shift_x
    dy = yy - cy - shift_y

    # Normalized height above feet (0 at feet, 1 at top of head)
    height_norm = np.clip(-dy / max(1.0, float(foot_y) * 0.86), 0.0, 1.2)

    # Wing / cape flare (outer horizontal flanks wave smoothly)
    flank = np.clip((np.abs(dx) - w * 0.14) / (w * 0.30), 0.0, 1.0)
    if abs(wing_flap) > 1e-4:
        dy -= wing_flap * flank * height_norm * (h * 0.085)
    if abs(cape_wave) > 1e-4:
        # Rear cape (left flank) ripples cleanly with travelling wave
        rear = np.clip((-dx - w * 0.04) / (w * 0.34), 0.0, 1.0)
        dy -= cape_wave * rear * np.sin(height_norm * 4.2 + 0.6) * (h * 0.032)
        dx -= cape_wave * rear * height_norm * (w * 0.025)

    # Lower-body leg scissor stride (height_norm in 0.0..0.38)
    if abs(leg_scissor) > 1e-4:
        leg_band = np.clip(1.0 - np.abs(height_norm - 0.18) / 0.22, 0.0, 1.0)
        # Split left/right stride swing cleanly around torso center
        side_sign = np.tanh(dx / (w * 0.08))
        dx -= leg_scissor * leg_band * (w * 0.055) * np.sign(dy + 0.001) * (-1.0) * (0.65 + 0.35 * side_sign)
        dy -= abs(leg_scissor) * leg_band * np.maximum(0.0, side_sign * np.sign(leg_scissor)) * (h * 0.035)

    # Upper-body torso breathing / anticipation / follow-through (height_norm > 0.35)
    upper = np.clip((height_norm - 0.32) / 0.55, 0.0, 1.0)
    dx -= upper_shear_x * upper * (w * 0.12)
    dy -= upper_bob_y * upper * (h * 0.045)

    # Inverse rotation around foot anchor
    rad = math.radians(-lean_deg)
    c_r, s_r = math.cos(rad), math.sin(rad)
    rx = dx * c_r - dy * s_r
    ry = dx * s_r + dy * c_r

    # Inverse squash & stretch anchored at feet
    src_x = rx / max(0.35, sx) + cx
    src_y = ry / max(0.35, sy) + cy

    out_pm = np.zeros_like(pm)
    for ch in range(4):
        out_pm[:, :, ch] = ndimage.map_coordinates(
            pm[:, :, ch], [src_y, src_x], order=1, mode="constant", cval=0.0
        )

    out_a = out_pm[:, :, 3:4]
    safe_a = np.maximum(out_a, 1.0)
    out_rgb = np.where(out_a > 6.0, out_pm[:, :, :3] * (255.0 / safe_a), 0.0)
    out_a_clean = np.where(out_a < 10.0, 0.0, out_a)

    # Smooth specular weapon glint (gradual ramp — zero vertical seam!)
    if weapon_glow > 1e-4:
        horiz_ramp = np.clip((xx - (cx - w * 0.14)) / (w * 0.28), 0.0, 1.0)
        bright_metal = (out_rgb[:, :, 0] > 155.0) & (out_rgb[:, :, 1] > 120.0) & (out_a_clean[:, :, 0] > 140.0)
        glow_boost = np.where(bright_metal, weapon_glow * 55.0 * horiz_ramp, 0.0)[:, :, None]
        out_rgb = np.clip(out_rgb + glow_boost, 0.0, 255.0)

    if tint_rgb is not None and tint_strength > 1e-4:
        t_arr = np.array(tint_rgb, dtype=np.float32)[None, None, :]
        out_rgb = out_rgb * (1.0 - tint_strength) + t_arr * tint_strength

    res = np.concatenate([out_rgb.clip(0, 255), out_a_clean.clip(0, 255)], axis=-1).astype(np.uint8)
    return Image.fromarray(res, mode="RGBA")


def blend_poses(a_img: Image.Image, b_img: Image.Image, t: float) -> Image.Image:
    """Premultiplied cross-keyframe blend used sparingly only at smooth transition midpoints."""
    t = max(0.0, min(1.0, t))
    if t <= 0.02:
        return a_img.copy()
    if t >= 0.98:
        return b_img.copy()
    aa = np.array(a_img, dtype=np.float32)
    bb = np.array(b_img, dtype=np.float32)
    pa = aa[:, :, :3] * (aa[:, :, 3:4] / 255.0)
    pb = bb[:, :, :3] * (bb[:, :, 3:4] / 255.0)
    p = pa * (1.0 - t) + pb * t
    al = aa[:, :, 3:4] * (1.0 - t) + bb[:, :, 3:4] * t
    rgb = np.where(al > 6.0, p * (255.0 / np.maximum(al, 1.0)), 0.0)
    al = np.where(al < 10.0, 0.0, al)
    return Image.fromarray(np.concatenate([rgb.clip(0, 255), al.clip(0, 255)], axis=-1).astype(np.uint8), mode="RGBA")


def save_strip(frames: list[Image.Image], out_path: Path) -> None:
    w, h = frames[0].size
    strip = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        strip.paste(fr, (i * w, 0))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    strip.save(out_path, optimize=True)


def make_distinct_vfx_slash_sleek() -> None:
    """Create a genuinely distinct sleek tapered crescent smear for vfx_slash_sleek.png (zero duplicate)."""
    src = SPRITES_DIR / "vfx_slash_painterly.png"
    dst = SPRITES_DIR / "vfx_slash_sleek.png"
    im = Image.open(src).convert("RGBA")
    arr = np.array(im, dtype=np.float32)
    h, w, _ = arr.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    cx, cy = w * 0.5, h * 0.5

    # Tighter, sleeker calligraphic crescent with crisp outer taper & hotter gold-white edge
    dx = (xx - cx) * 0.94
    dy = (yy - cy) * 1.12
    # Slight counter-clockwise rotational sweep
    ang = math.radians(-11.0)
    sx = dx * math.cos(ang) - dy * math.sin(ang) + cx
    sy = dx * math.sin(ang) + dy * math.cos(ang) + cy

    a_f = arr[:, :, 3:4] / 255.0
    pm = np.concatenate([arr[:, :, :3] * a_f, arr[:, :, 3:4]], axis=-1)
    out_pm = np.zeros_like(pm)
    for ch in range(4):
        out_pm[:, :, ch] = ndimage.map_coordinates(pm[:, :, ch], [sy, sx], order=1, mode="constant", cval=0.0)

    out_a = out_pm[:, :, 3:4]
    rgb = np.where(out_a > 6.0, out_pm[:, :, :3] * (255.0 / np.maximum(out_a, 1.0)), 0.0)
    # Taper alpha slightly for sleeker silhouette + cooler electric-gold edge highlight
    out_a = np.clip((out_a - 14.0) * 1.06, 0.0, 255.0)
    rgb[:, :, 0] = np.clip(rgb[:, :, 0] * 1.04, 0.0, 255.0)
    rgb[:, :, 1] = np.clip(rgb[:, :, 1] * 1.08, 0.0, 255.0)
    rgb[:, :, 2] = np.clip(rgb[:, :, 2] * 1.16 + 10.0, 0.0, 255.0)
    out = np.concatenate([rgb, out_a], axis=-1).astype(np.uint8)
    Image.fromarray(out, mode="RGBA").save(dst, optimize=True)
    print(f"Created distinct {dst.name}")


def build_all_sheets() -> None:
    SHEETS_DIR.mkdir(parents=True, exist_ok=True)

    # 1. Process newly generated keyframes if present into canonical sprite slots
    gen_jobs = [
        ("_gen_kaelen_sweep.png", "hero_kaelen_slash.png", 256, 246, "magenta", 0.84),
        ("_gen_kaelen_cast.png", "hero_kaelen_recover.png", 256, 246, "magenta", 0.88),
        ("_gen_kaelen_run_a.png", "hero_kaelen_run_a.png", 256, 246, "magenta", 0.88),
        ("_gen_kaelen_run_b.png", "hero_kaelen_run_b.png", 256, 246, "magenta", 0.88),
        ("_gen_nyxara_windup.png", "boss_nyxara_whip_windup.png", 384, 374, "green", 0.90),
        ("_gen_nyxara_recoil.png", "boss_nyxara_recoil.png", 384, 374, "green", 0.90),
        ("_gen_bombardier_attack.png", "enemy_ashen_bombardier_attack.png", 256, 246, "magenta", 0.90),
        ("_gen_cinder_skull_attack.png", "enemy_cinder_skull_attack.png", 256, 212, "magenta", 0.78),
    ]
    for gen_name, target_name, sz, fy, key_mode, ratio in gen_jobs:
        gp = SPRITES_DIR / gen_name
        tp = SPRITES_DIR / target_name
        if gp.exists():
            keyed = chroma_key_and_register(gp, sz, fy, key_mode=key_mode, target_height_ratio=ratio)
            keyed.save(tp, optimize=True)
            print(f"Keyed & registered {gen_name} -> {target_name} ({sz}x{sz}, foot_y={fy})")

    # Remove temporary raw _gen_* files so verify_animation_fluidity never sees temp files
    for gen_name, *_ in gen_jobs:
        gp = SPRITES_DIR / gen_name
        if gp.exists():
            gp.unlink()

    # Ensure zero duplicate VFX slash PNG
    make_distinct_vfx_slash_sleek()

    # Load all canonical Kaelen poses
    k_idle = Image.open(SPRITES_DIR / "hero_kaelen.png").convert("RGBA")
    k_wind = Image.open(SPRITES_DIR / "hero_kaelen_windup.png").convert("RGBA")
    k_lunge = Image.open(SPRITES_DIR / "hero_kaelen_lunge.png").convert("RGBA")
    k_dash = Image.open(SPRITES_DIR / "hero_kaelen_dash.png").convert("RGBA")
    k_slash = Image.open(SPRITES_DIR / "hero_kaelen_slash.png").convert("RGBA")
    k_cast = Image.open(SPRITES_DIR / "hero_kaelen_recover.png").convert("RGBA")
    k_run_a = Image.open(SPRITES_DIR / "hero_kaelen_run_a.png").convert("RGBA") if (SPRITES_DIR / "hero_kaelen_run_a.png").exists() else k_dash
    k_run_b = Image.open(SPRITES_DIR / "hero_kaelen_run_b.png").convert("RGBA") if (SPRITES_DIR / "hero_kaelen_run_b.png").exists() else k_dash

    manifest: dict[str, Any] = {"version": 1, "actors": {}}

    # ==================== KAELEN (10 multi-frame clips) ====================
    fy = 246
    kaelen_clips: dict[str, tuple[list[Image.Image], float, bool]] = {
        "idle": (
            [
                warp_articulated(k_idle, fy, sx=1.00, sy=1.00, upper_bob_y=0.00, cape_wave=0.0),
                warp_articulated(k_idle, fy, sx=0.985, sy=1.022, upper_bob_y=-0.32, cape_wave=0.65),
                warp_articulated(k_idle, fy, sx=1.018, sy=0.982, upper_bob_y=0.22, cape_wave=0.20),
                warp_articulated(k_idle, fy, sx=1.006, sy=0.994, upper_bob_y=0.08, cape_wave=-0.55),
            ],
            6.5,
            True,
        ),
        "run": (
            [
                # 6-phase cohesive Hades sprint cycle (Contact A -> Down -> Push-off -> Contact B -> Down -> Drive)
                warp_articulated(k_run_a, fy, sx=1.02, sy=0.98, lean_deg=2.5, shift_y=1.5, leg_scissor=0.55, cape_wave=0.80),
                warp_articulated(k_run_a, fy, sx=1.05, sy=0.94, lean_deg=5.0, shift_y=4.5, leg_scissor=0.15, cape_wave=0.35),
                warp_articulated(k_run_a, fy, sx=0.97, sy=1.04, lean_deg=6.5, shift_y=-4.5, upper_shear_x=0.25, leg_scissor=-0.50, cape_wave=-0.35),
                warp_articulated(k_run_b, fy, sx=1.02, sy=0.98, lean_deg=2.0, shift_y=1.5, leg_scissor=-0.55, cape_wave=-0.75),
                warp_articulated(k_run_b, fy, sx=1.05, sy=0.94, lean_deg=4.5, shift_y=4.5, leg_scissor=-0.15, cape_wave=-0.25),
                warp_articulated(k_run_b, fy, sx=0.97, sy=1.04, lean_deg=6.0, shift_y=-4.5, upper_shear_x=0.22, leg_scissor=0.50, cape_wave=0.55),
            ],
            13.5,
            True,
        ),
        "hit1": (
            [
                # Hit 1 Forward Cleave: coil anticipation -> explosive cleave -> overshoot -> follow-through
                warp_articulated(k_wind, fy, sx=0.94, sy=1.05, lean_deg=-6.5, upper_shear_x=-0.40, cape_wave=-0.55),
                warp_articulated(k_slash, fy, sx=1.04, sy=0.96, lean_deg=4.5, shift_x=2.0, upper_shear_x=0.22, cape_wave=0.95, weapon_glow=0.85),
                warp_articulated(k_slash, fy, sx=1.02, sy=0.98, lean_deg=6.5, shift_x=4.0, upper_shear_x=0.30, cape_wave=0.65, weapon_glow=0.35),
                warp_articulated(k_cast, fy, sx=0.98, sy=1.01, lean_deg=2.5, shift_x=2.0, cape_wave=0.25),
            ],
            16.0,
            False,
        ),
        "hit2": (
            [
                # Hit 2 Reverse Upward Sweep: crouch coil -> upward sweep -> peak extension -> settle
                warp_articulated(k_wind, fy, sx=1.05, sy=0.93, lean_deg=-8.0, shift_y=4.5, upper_shear_x=-0.42, cape_wave=-0.75),
                warp_articulated(k_slash, fy, sx=0.95, sy=1.06, lean_deg=-3.5, shift_x=1.5, shift_y=-3.5, upper_shear_x=0.18, cape_wave=1.0, weapon_glow=0.90),
                warp_articulated(k_slash, fy, sx=0.98, sy=1.03, lean_deg=3.0, shift_x=3.5, shift_y=-1.5, upper_shear_x=0.28, cape_wave=0.60, weapon_glow=0.40),
                warp_articulated(k_idle, fy, sx=1.02, sy=0.98, lean_deg=2.0, shift_x=1.5, cape_wave=0.20),
            ],
            16.0,
            False,
        ),
        "hit3": (
            [
                # Hit 3 Heavy Finisher Lunge: deep braced crouch -> rocket lunge -> heavy impact overshoot -> recovery
                warp_articulated(k_wind, fy, sx=1.10, sy=0.88, lean_deg=-11.0, shift_x=-6.0, shift_y=7.0, upper_shear_x=-0.65, cape_wave=-1.0),
                warp_articulated(k_lunge, fy, sx=1.14, sy=0.90, lean_deg=6.0, shift_x=10.0, upper_shear_x=0.55, cape_wave=1.2, weapon_glow=1.0),
                warp_articulated(k_lunge, fy, sx=1.08, sy=0.94, lean_deg=9.0, shift_x=12.0, upper_shear_x=0.65, cape_wave=0.85, weapon_glow=0.50),
                warp_articulated(k_cast, fy, sx=1.02, sy=0.98, lean_deg=4.5, shift_x=5.0, cape_wave=0.35),
            ],
            14.0,
            False,
        ),
        "dash_strike": (
            [
                warp_articulated(k_dash, fy, sx=1.12, sy=0.89, lean_deg=11.0, shift_x=-3.0, cape_wave=1.2),
                warp_articulated(k_lunge, fy, sx=1.18, sy=0.87, lean_deg=8.0, shift_x=12.0, upper_shear_x=0.70, cape_wave=1.35, weapon_glow=1.0),
                warp_articulated(k_lunge, fy, sx=1.10, sy=0.93, lean_deg=10.5, shift_x=13.0, upper_shear_x=0.55, cape_wave=0.90, weapon_glow=0.45),
                warp_articulated(k_slash, fy, sx=1.03, sy=0.97, lean_deg=5.0, shift_x=6.0, cape_wave=0.40),
            ],
            18.0,
            False,
        ),
        "dash": (
            [
                warp_articulated(k_dash, fy, sx=1.15, sy=0.86, lean_deg=13.0, shift_x=4.0, cape_wave=1.3),
                warp_articulated(k_dash, fy, sx=1.20, sy=0.83, lean_deg=15.0, shift_x=8.0, upper_shear_x=0.45, cape_wave=1.5),
                warp_articulated(k_dash, fy, sx=1.12, sy=0.89, lean_deg=11.0, shift_x=6.0, cape_wave=1.0),
                warp_articulated(k_idle, fy, sx=1.04, sy=0.96, lean_deg=5.0, shift_x=2.0, cape_wave=0.5),
            ],
            18.0,
            False,
        ),
        "cast": (
            [
                warp_articulated(k_wind, fy, sx=0.95, sy=1.04, lean_deg=-6.0, upper_shear_x=-0.35),
                warp_articulated(k_cast, fy, sx=1.07, sy=0.95, lean_deg=5.5, shift_x=6.0, upper_shear_x=0.45, cape_wave=0.9, weapon_glow=0.6),
                warp_articulated(k_cast, fy, sx=1.03, sy=0.98, lean_deg=7.5, shift_x=8.0, upper_shear_x=0.50, cape_wave=0.55),
                warp_articulated(k_idle, fy, sx=0.99, sy=1.01, lean_deg=2.0, cape_wave=0.15),
            ],
            15.0,
            False,
        ),
        "special": (
            [
                warp_articulated(k_wind, fy, sx=1.08, sy=0.90, lean_deg=-10.0, shift_y=5.0, cape_wave=-0.9),
                warp_articulated(k_slash, fy, sx=1.14, sy=0.92, lean_deg=9.0, shift_x=8.0, upper_shear_x=0.60, cape_wave=1.3, weapon_glow=1.0),
                warp_articulated(k_cast, fy, sx=1.08, sy=0.95, lean_deg=-5.0, shift_x=-4.0, upper_shear_x=-0.35, cape_wave=1.1, weapon_glow=0.75),
                warp_articulated(k_idle, fy, sx=1.02, sy=0.98, lean_deg=2.5, cape_wave=0.35),
            ],
            15.0,
            False,
        ),
        "hitstun": (
            [
                warp_articulated(k_cast, fy, sx=0.90, sy=1.10, lean_deg=-13.0, shift_x=-8.0, upper_shear_x=-0.55, cape_wave=-1.1, tint_rgb=(255, 195, 195), tint_strength=0.18),
                warp_articulated(k_wind, fy, sx=0.95, sy=1.04, lean_deg=-8.5, shift_x=-5.0, upper_shear_x=-0.30, cape_wave=-0.6),
                warp_articulated(k_idle, fy, sx=1.02, sy=0.98, lean_deg=-2.5, shift_x=-1.5, cape_wave=-0.2),
            ],
            14.0,
            False,
        ),
    }

    manifest["actors"]["kaelen"] = {"cell_w": 256, "cell_h": 256, "clips": {}}
    for cname, (frames, fps, loop) in kaelen_clips.items():
        rel = f"assets/sprites/sheets/kaelen_{cname}.png"
        save_strip(frames, ROOT / rel)
        manifest["actors"]["kaelen"]["clips"][cname] = {
            "sheet": rel,
            "frames": len(frames),
            "fps": fps,
            "loop": loop,
        }

    # ==================== BOSS NYXARA (5 multi-frame clips, 384x384) ====================
    n_idle = Image.open(SPRITES_DIR / "boss_nyxara.png").convert("RGBA")
    n_wind = Image.open(SPRITES_DIR / "boss_nyxara_whip_windup.png").convert("RGBA")
    n_atk = Image.open(SPRITES_DIR / "boss_nyxara_attack.png").convert("RGBA")
    n_rec_path = SPRITES_DIR / "boss_nyxara_recoil.png"
    n_rec = Image.open(n_rec_path).convert("RGBA") if n_rec_path.exists() else n_idle
    nfy = 374

    nyxara_clips: dict[str, tuple[list[Image.Image], float, bool]] = {
        "idle": (
            [
                warp_articulated(n_idle, nfy, sx=1.00, sy=1.00, shift_y=0.0, wing_flap=0.0),
                warp_articulated(n_idle, nfy, sx=0.985, sy=1.018, shift_y=-4.5, wing_flap=0.85),
                warp_articulated(n_idle, nfy, sx=1.012, sy=0.990, shift_y=-7.0, wing_flap=0.25),
                warp_articulated(n_idle, nfy, sx=1.004, sy=0.996, shift_y=-2.5, wing_flap=-0.65),
            ],
            6.5,
            True,
        ),
        "move": (
            [
                warp_articulated(n_idle, nfy, sx=1.04, sy=0.96, lean_deg=7.0, shift_y=-3.0, wing_flap=0.95),
                warp_articulated(n_idle, nfy, sx=1.06, sy=0.94, lean_deg=10.5, shift_y=-7.0, upper_shear_x=0.30, wing_flap=0.25),
                warp_articulated(n_idle, nfy, sx=1.03, sy=0.97, lean_deg=8.0, shift_y=-4.5, wing_flap=-0.85),
                warp_articulated(n_idle, nfy, sx=1.01, sy=0.99, lean_deg=5.5, shift_y=-1.5, wing_flap=-0.20),
            ],
            9.5,
            True,
        ),
        "windup": (
            [
                warp_articulated(n_wind, nfy, sx=1.03, sy=0.96, lean_deg=-4.0, shift_y=4.0, wing_flap=0.5),
                warp_articulated(n_wind, nfy, sx=1.08, sy=0.91, lean_deg=-8.5, shift_y=8.0, upper_shear_x=-0.35, wing_flap=1.15),
                warp_articulated(n_wind, nfy, sx=1.10, sy=0.89, lean_deg=-10.5, shift_y=10.0, upper_shear_x=-0.45, wing_flap=1.35, tint_rgb=(255, 110, 210), tint_strength=0.14),
                warp_articulated(n_wind, nfy, sx=1.07, sy=0.92, lean_deg=-7.5, shift_y=7.0, upper_shear_x=-0.30, wing_flap=1.05, tint_rgb=(255, 130, 225), tint_strength=0.18),
            ],
            10.0,
            False,
        ),
        "strike": (
            [
                warp_articulated(n_atk, nfy, sx=0.94, sy=1.07, lean_deg=5.5, shift_x=6.0, shift_y=-5.0, wing_flap=-0.95, weapon_glow=0.85),
                warp_articulated(n_atk, nfy, sx=1.10, sy=0.93, lean_deg=11.0, shift_x=14.0, upper_shear_x=0.50, wing_flap=-1.35, weapon_glow=1.0),
                warp_articulated(n_atk, nfy, sx=1.05, sy=0.96, lean_deg=9.0, shift_x=12.0, upper_shear_x=0.35, wing_flap=-0.75, weapon_glow=0.45),
                warp_articulated(n_idle, nfy, sx=1.01, sy=0.99, lean_deg=3.5, shift_x=4.0, wing_flap=0.20),
            ],
            13.5,
            False,
        ),
        "recoil": (
            [
                warp_articulated(n_rec, nfy, sx=0.91, sy=1.09, lean_deg=-12.0, shift_x=-11.0, upper_shear_x=-0.45, wing_flap=1.25),
                warp_articulated(n_rec, nfy, sx=0.95, sy=1.04, lean_deg=-7.5, shift_x=-7.0, upper_shear_x=-0.25, wing_flap=0.70),
                warp_articulated(n_idle, nfy, sx=1.02, sy=0.98, lean_deg=-2.5, shift_x=-2.0, wing_flap=0.20),
            ],
            12.0,
            False,
        ),
    }

    manifest["actors"]["nyxara"] = {"cell_w": 384, "cell_h": 384, "clips": {}}
    for cname, (frames, fps, loop) in nyxara_clips.items():
        rel = f"assets/sprites/sheets/nyxara_{cname}.png"
        save_strip(frames, ROOT / rel)
        manifest["actors"]["nyxara"]["clips"][cname] = {
            "sheet": rel,
            "frames": len(frames),
            "fps": fps,
            "loop": loop,
        }

    # ==================== ALL 6 ENEMY ARCHETYPES (5 clips each, 256x256) ====================
    enemy_specs = [
        ("aegis_hoplite", "enemy_aegis_hoplite.png", "enemy_aegis_hoplite_attack.png", False),
        ("shade_stalker", "enemy_shade_stalker.png", "enemy_shade_stalker_attack.png", False),
        ("stygian_brute", "enemy_stygian_brute.png", "enemy_stygian_brute_attack.png", False),
        ("wraith_weaver", "enemy_wraith_weaver.png", "enemy_wraith_weaver_attack.png", True),
        ("ashen_bombardier", "enemy_ashen_bombardier.png", "enemy_ashen_bombardier_attack.png", False),
        ("cinder_skull", "enemy_cinder_skull.png", "enemy_cinder_skull_attack.png", True),
    ]

    for arch, base_name, atk_name, is_float in enemy_specs:
        eb = Image.open(SPRITES_DIR / base_name).convert("RGBA")
        ea = Image.open(SPRITES_DIR / atk_name).convert("RGBA") if (SPRITES_DIR / atk_name).exists() else eb
        efy = 246
        hover = -4.5 if is_float else 0.0
        scissor_amp = 0.20 if is_float else 0.85

        clips: dict[str, tuple[list[Image.Image], float, bool]] = {
            "idle": (
                [
                    warp_articulated(eb, efy, sx=1.00, sy=1.00, shift_y=hover * 0.2, upper_bob_y=0.0),
                    warp_articulated(eb, efy, sx=0.98, sy=1.025, shift_y=hover * 1.1, upper_bob_y=-0.38, cape_wave=0.5),
                    warp_articulated(eb, efy, sx=1.022, sy=0.978, shift_y=hover * 0.5, upper_bob_y=0.28, cape_wave=0.1),
                    warp_articulated(eb, efy, sx=1.005, sy=0.995, shift_y=hover * 0.8, upper_bob_y=0.08, cape_wave=-0.45),
                ],
                6.0,
                True,
            ),
            "move": (
                [
                    warp_articulated(eb, efy, sx=1.05, sy=0.94, lean_deg=7.0, shift_y=2.5 + hover, leg_scissor=scissor_amp, cape_wave=0.7),
                    warp_articulated(eb, efy, sx=0.96, sy=1.05, lean_deg=10.0, shift_y=-3.5 + hover, upper_shear_x=0.35, leg_scissor=scissor_amp * 0.25, cape_wave=0.2),
                    warp_articulated(eb, efy, sx=1.06, sy=0.94, lean_deg=6.5, shift_y=2.5 + hover, leg_scissor=-scissor_amp, cape_wave=-0.65),
                    warp_articulated(eb, efy, sx=0.97, sy=1.04, lean_deg=9.0, shift_y=-3.0 + hover, upper_shear_x=0.28, leg_scissor=-scissor_amp * 0.2, cape_wave=-0.15),
                ],
                9.5,
                True,
            ),
            "windup": (
                [
                    warp_articulated(eb, efy, sx=1.05, sy=0.94, lean_deg=-5.5, shift_x=-3.0, shift_y=3.0, upper_shear_x=-0.30),
                    warp_articulated(ea, efy, sx=1.10, sy=0.89, lean_deg=-9.5, shift_x=-6.0, shift_y=6.5, upper_shear_x=-0.50),
                    warp_articulated(ea, efy, sx=1.13, sy=0.86, lean_deg=-11.5, shift_x=-8.0, shift_y=8.0, upper_shear_x=-0.60, tint_rgb=(255, 195, 110), tint_strength=0.16),
                    warp_articulated(ea, efy, sx=1.09, sy=0.90, lean_deg=-9.0, shift_x=-6.0, shift_y=6.0, upper_shear_x=-0.45, tint_rgb=(255, 220, 140), tint_strength=0.22),
                ],
                10.5,
                False,
            ),
            "strike": (
                [
                    warp_articulated(ea, efy, sx=0.95, sy=1.05, lean_deg=4.5, shift_x=2.0, upper_shear_x=0.25, weapon_glow=0.80),
                    warp_articulated(ea, efy, sx=1.05 if is_float else 1.09, sy=0.93, lean_deg=8.5, shift_x=3.0 if is_float else 6.0, upper_shear_x=0.35, cape_wave=1.0, weapon_glow=0.95),
                    warp_articulated(ea, efy, sx=1.03 if is_float else 1.05, sy=0.96, lean_deg=6.5, shift_x=2.5 if is_float else 5.0, upper_shear_x=0.28, cape_wave=0.6, weapon_glow=0.4),
                    warp_articulated(eb, efy, sx=1.01, sy=0.99, lean_deg=2.5, shift_x=1.5, cape_wave=0.2),
                ],
                13.5,
                False,
            ),
            "recoil": (
                [
                    warp_articulated(eb, efy, sx=0.88, sy=1.12, lean_deg=-14.0, shift_x=-9.0, upper_shear_x=-0.55, cape_wave=-1.0),
                    warp_articulated(eb, efy, sx=0.94, sy=1.05, lean_deg=-8.5, shift_x=-5.5, upper_shear_x=-0.30, cape_wave=-0.5),
                    warp_articulated(eb, efy, sx=1.02, sy=0.98, lean_deg=-2.5, shift_x=-1.5, cape_wave=-0.15),
                ],
                12.0,
                False,
            ),
        }

        manifest["actors"][arch] = {"cell_w": 256, "cell_h": 256, "clips": {}}
        for cname, (frames, fps, loop) in clips.items():
            rel = f"assets/sprites/sheets/{arch}_{cname}.png"
            save_strip(frames, ROOT / rel)
            manifest["actors"][arch]["clips"][cname] = {
                "sheet": rel,
                "frames": len(frames),
                "fps": fps,
                "loop": loop,
            }

    manifest_path = SHEETS_DIR / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2), encoding="utf-8")

    # Verify zero duplicate PNGs anywhere under assets/sprites
    seen: dict[str, str] = {}
    dupes = 0
    for p in sorted(SPRITES_DIR.rglob("*.png")):
        h = hashlib.sha256(p.read_bytes()).hexdigest()
        rel = p.relative_to(ROOT).as_posix()
        if h in seen:
            print(f"DUPLICATE WARNING: {rel} == {seen[h]}")
            dupes += 1
        else:
            seen[h] = rel
    print(f"Baked {sum(len(a['clips']) for a in manifest['actors'].values())} multi-frame strips across {len(manifest['actors'])} actors. Unique PNGs={len(seen)}, dupes={dupes}.")


if __name__ == "__main__":
    build_all_sheets()
