import os
import sys
from collections import deque
from pathlib import Path
import numpy as np
from PIL import Image

BRAIN = Path(
    r"C:\Users\OG\.t3\userdata\providers\antigravity\ac0a3dfd6dddb20962cecff6ee5fe65e19d3923be20e52c5ab52ff877f7e4c32\antigravity-acp\brain\587d0740-96e9-4d11-8c1d-f8cc0e142c9a"
)
ROOT = Path(r"C:\Users\OG\.t3\projects\godot-hades-aaa")


def chroma_key_neon_green(img: Image.Image, preserve_ivy: bool = False) -> Image.Image:
    """Remove flat #00FF00 neon green background using border flood + strict interior pure-neon holes + 2px despill."""
    rgba = img.convert("RGBA")
    arr = np.array(rgba, dtype=np.int16)
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    h, w = r.shape
    max_rb = np.maximum(r, b)
    green_excess = g - max_rb

    # Strict neon green mask (preserves natural muted/olive/emerald ivy greens!).
    if preserve_ivy:
        bg_candidate = (g >= 185) & (green_excess >= 105)
        strong_neon = (g >= 210) & (green_excess >= 135) & (r <= 85) & (b <= 85)
    else:
        bg_candidate = (g >= 150) & (green_excess >= 65)
        strong_neon = (g >= 195) & (green_excess >= 110) & (r <= 105) & (b <= 105)

    bg = np.zeros((h, w), dtype=bool)
    q = deque()

    # Seed borders
    for x in range(w):
        if bg_candidate[0, x]:
            bg[0, x] = True
            q.append((0, x))
        if bg_candidate[h - 1, x]:
            bg[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if bg_candidate[y, 0]:
            bg[y, 0] = True
            q.append((y, 0))
        if bg_candidate[y, w - 1]:
            bg[y, w - 1] = True
            q.append((y, w - 1))

    # Seed interior pure-neon holes (e.g., between legs, inside whip loops, under arms)
    ys, xs = np.where(strong_neon & (~bg))
    for y, x in zip(ys.tolist(), xs.tolist()):
        bg[y, x] = True
        q.append((y, x))

    # Flood fill contiguous bg_candidate pixels
    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not bg[ny, nx] and bg_candidate[ny, nx]:
                bg[ny, nx] = True
                q.append((ny, nx))

    alpha = np.where(bg, 0, 255).astype(np.uint8)

    # 2px soft fringe + green despill around border of bg
    out = arr.copy()
    out[:, :, 3] = alpha

    # Compute 1px and 2px border pixels adjacent to bg
    pad = np.pad(bg, 1, mode="constant", constant_values=True)
    adj1 = (~bg) & (pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:])
    pad2 = np.pad(adj1 | bg, 1, mode="constant", constant_values=True)
    adj2 = (~bg) & (~adj1) & (pad2[:-2, 1:-1] | pad2[2:, 1:-1] | pad2[1:-1, :-2] | pad2[1:-1, 2:])

    # Despill green channel on fringe pixels
    for mask, soften in ((adj1, True), (adj2, False)):
        mr, mg, mb = out[:, :, 0], out[:, :, 1], out[:, :, 2]
        m_rb = np.maximum(mr, mb)
        spill = mask & (mg > m_rb + 12)
        if preserve_ivy:
            # Only despill bright neon fringe on ivy assets
            spill = spill & (mg > 155)
        out[:, :, 1] = np.where(spill, np.minimum(mg, m_rb + 8), mg)
        if soften:
            # Feather soft anti-aliased fringe where pixel was mostly neon green
            soft_edge = mask & (green_excess > 35) & (g > 120)
            new_a = np.clip(255 - (green_excess - 35) * 3, 25, 220)
            out[:, :, 3] = np.where(soft_edge, new_a, out[:, :, 3])

    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")


def crop_and_fit(img: Image.Image, target_w: int, target_h: int, bottom_margin: int = 10, center_y: bool = False) -> Image.Image:
    """Trim transparent bounds and fit neatly onto target canvas (bottom-aligned for actors/props or centered for icons)."""
    bbox = img.getbbox()
    if bbox is None:
        return Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    cropped = img.crop(bbox)
    cw, ch = cropped.size
    pad_x = max(8, int(target_w * 0.04))
    pad_top = max(8, int(target_h * 0.04))
    avail_w = target_w - 2 * pad_x
    avail_h = target_h - pad_top - bottom_margin
    scale = min(avail_w / max(1, cw), avail_h / max(1, ch))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    ox = (target_w - nw) // 2
    oy = (target_h - nh) // 2 if center_y else (target_h - bottom_margin - nh)
    canvas.paste(resized, (ox, oy), resized)
    return canvas


def slice_grid(path: Path, cols: int, rows: int, inset: float = 0.02):
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    cw = w / cols
    ch = h / rows
    cells = []
    for r in range(rows):
        for c in range(cols):
            x0 = int(round((c + inset) * cw))
            y0 = int(round((r + inset) * ch))
            x1 = int(round((c + 1 - inset) * cw))
            y1 = int(round((r + 1 - inset) * ch))
            cells.append(im.crop((x0, y0, x1, y1)))
    return cells


def extract_black_vfx_alpha(path: Path, size: int = 512) -> Image.Image:
    """Extract clean luminous alpha from pure-black background VFX arc without darkening glow."""
    im = Image.open(path).convert("RGB").resize((size, size), Image.Resampling.LANCZOS)
    arr = np.array(im, dtype=np.float32) / 255.0
    lum = np.max(arr, axis=2)
    # Smoothly map dark background noise (<0.04) to 0 alpha and bright leading edge (>=0.55) to full alpha
    alpha = np.clip((lum - 0.035) / 0.52, 0.0, 1.0)
    # Un-premultiply RGB lightly so semi-transparent fiery wisps keep vivid orange-gold saturation
    safe_a = np.maximum(alpha, 0.08)[:, :, None]
    rgb = np.clip(arr / np.power(safe_a, 0.65), 0.0, 1.0)
    out = np.zeros((size, size, 4), dtype=np.uint8)
    out[:, :, :3] = (rgb * 255.0).astype(np.uint8)
    out[:, :, 3] = (alpha * 255.0).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def process_portrait(path: Path, out_path: Path, target_w: int = 512, target_h: int = 640) -> None:
    """Process lit Athena portrait into clean RGBA with soft feathered dark backdrop removal matching existing portraits."""
    im = Image.open(path).convert("RGBA")
    # Center-crop to 4:5 portrait ratio
    w, h = im.size
    target_ratio = target_w / target_h
    cur_ratio = w / h
    if cur_ratio > target_ratio:
        nw = int(round(h * target_ratio))
        x0 = (w - nw) // 2
        im = im.crop((x0, 0, x0 + nw, h))
    else:
        nh = int(round(w / target_ratio))
        y0 = max(0, (h - nh) // 3)
        im = im.crop((0, y0, w, y0 + nh))
    im = im.resize((target_w, target_h), Image.Resampling.LANCZOS)

    # Flood-fill remove flat dark navy backdrop outside Athena's silhouette so she floats cleanly in Boon modal
    arr = np.array(im, dtype=np.int16)
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    from scipy import ndimage
    # Strictly match ONLY the cool navy-slate backdrop (never eat Athena's pure-black ink outlines!)
    bg_samples = np.vstack([arr[0:12, 0:12, :3].reshape(-1, 3), arr[0:12, -12:, :3].reshape(-1, 3)])
    bg_med = np.median(bg_samples, axis=0)
    dist = np.sqrt((r - bg_med[0]) ** 2 + (g - bg_med[1]) ** 2 + (b - bg_med[2]) ** 2)
    is_bg = dist < 16.0
    # Also mark the faint dark horizontal frieze strip strictly outside Athena's silhouette band (left/right margins)
    frieze_band = np.zeros((target_h, target_w), dtype=bool)
    frieze_band[220:360, :110] = True
    frieze_band[220:360, 415:] = True
    shoulder_bg = np.zeros((target_h, target_w), dtype=bool)
    shoulder_bg[340:520, :125] = True
    shoulder_bg[550:, 435:] = True
    is_bg = is_bg | (frieze_band & (dist < 42.0)) | (shoulder_bg & (dist < 26.0))

    visited = np.zeros((target_h, target_w), dtype=bool)
    q = deque()
    for x in range(target_w):
        if is_bg[0, x]:
            visited[0, x] = True
            q.append((0, x))
    for y in range(target_h):
        if is_bg[y, 0]:
            visited[y, 0] = True
            q.append((y, 0))
        if is_bg[y, target_w - 1]:
            visited[y, target_w - 1] = True
            q.append((y, target_w - 1))
    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < target_h and 0 <= nx < target_w and not visited[ny, nx] and is_bg[ny, nx]:
                visited[ny, nx] = True
                q.append((ny, nx))

    fg = ~visited
    # Keep ONLY the largest connected component (Athena's silhouette) and fill any interior holes (e.g. shield interior)
    labeled, num = ndimage.label(fg)
    if num > 0:
        sizes = ndimage.sum(fg, labeled, range(1, num + 1))
        main_label = int(np.argmax(sizes)) + 1
        fg = labeled == main_label
    fg = ndimage.binary_fill_holes(fg)

    # Soft 1.5px edge feather via distance transform
    edge_dist = ndimage.distance_transform_edt(fg)
    alpha = np.clip(edge_dist / 1.8, 0.0, 1.0) * 255.0
    # Feather bottom edge slightly so bust blends cleanly into modal frame
    fade_h = 32
    for dy in range(fade_h):
        row_idx = target_h - 1 - dy
        alpha[row_idx, :] *= dy / float(fade_h)
    arr[:, :, 3] = np.clip(alpha, 0, 255)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(arr.astype(np.uint8), "RGBA").save(out_path)


def main() -> None:
    sprites = ROOT / "assets" / "sprites"
    icons = ROOT / "assets" / "icons"
    tiles = ROOT / "assets" / "tiles"
    portraits = ROOT / "assets" / "portraits"

    # 1. Hero & Boss Action Poses (2x2)
    hero_cells = slice_grid(BRAIN / "sheet_hero_action_poses_1796586691708.jpg", 2, 2, inset=0.015)
    hero_targets = [
        ("hero_kaelen_windup.png", 256, 256),
        ("hero_kaelen_lunge.png", 256, 256),
        ("hero_kaelen_recover.png", 256, 256),
        ("boss_nyxara_whip_windup.png", 384, 384),
    ]
    for cell, (fname, tw, th) in zip(hero_cells, hero_targets):
        keyed = chroma_key_neon_green(cell, preserve_ivy=False)
        fitted = crop_and_fit(keyed, tw, th, bottom_margin=10)
        fitted.save(sprites / fname)
        print(f"wrote {sprites / fname}")

    # 2. Enemy Action Poses (2x2)
    enemy_cells = slice_grid(BRAIN / "sheet_enemy_action_poses_1796586718204.jpg", 2, 2, inset=0.015)
    enemy_targets = [
        ("enemy_stygian_brute_attack.png", 256, 256),
        ("enemy_shade_stalker_attack.png", 256, 256),
        ("enemy_wraith_weaver_attack.png", 256, 256),
        ("enemy_aegis_hoplite_attack.png", 256, 256),
    ]
    for cell, (fname, tw, th) in zip(enemy_cells, enemy_targets):
        keyed = chroma_key_neon_green(cell, preserve_ivy=False)
        fitted = crop_and_fit(keyed, tw, th, bottom_margin=10)
        fitted.save(sprites / fname)
        print(f"wrote {sprites / fname}")

    # 3. Biome Landmarks (2x2)
    land_cells = slice_grid(BRAIN / "sheet_biome_landmarks_r5_1796586681963.jpg", 2, 2, inset=0.015)
    land_targets = [
        ("prop_asphodel_ribs.png", 384, 384, False),
        ("prop_sanctum_parapet.png", 384, 384, True),
        ("prop_sanctum_brazier.png", 256, 256, True),
        ("prop_fg_ruin_statue.png", 384, 384, False),
    ]
    for cell, (fname, tw, th, keep_ivy) in zip(land_cells, land_targets):
        keyed = chroma_key_neon_green(cell, preserve_ivy=keep_ivy)
        fitted = crop_and_fit(keyed, tw, th, bottom_margin=8)
        fitted.save(sprites / fname)
        print(f"wrote {sprites / fname}")

    # 4. Bright Asphodel Magma Tile (overwrite tile_asphodel_lava.png seamlessly!)
    magma = Image.open(BRAIN / "tile_asphodel_magma_bright_1796586659140.jpg").convert("RGB")
    magma = magma.resize((512, 512), Image.Resampling.LANCZOS)
    magma.save(tiles / "tile_asphodel_lava.png")
    print(f"updated {tiles / 'tile_asphodel_lava.png'}")

    # 5. Distinct Boon Slot Icons (3x2)
    slot_cells = slice_grid(BRAIN / "sheet_boon_slot_icons_1796586665392.jpg", 3, 2, inset=0.015)
    slot_names = [
        "slot_attack.png",
        "slot_special.png",
        "slot_dash.png",
        "slot_cast.png",
        "slot_call.png",
        "slot_passive.png",
    ]
    for cell, fname in zip(slot_cells, slot_names):
        keyed = chroma_key_neon_green(cell, preserve_ivy=False)
        fitted = crop_and_fit(keyed, 256, 256, bottom_margin=8, center_y=True)
        fitted.save(icons / fname)
        print(f"wrote {icons / fname}")

    # 6. Lit Athena Portrait (upgrade portrait_athena.png)
    process_portrait(
        BRAIN / "portrait_athena_lit_1796586673839.jpg",
        portraits / "portrait_athena.png",
        512,
        640,
    )
    print(f"updated {portraits / 'portrait_athena.png'}")

    # 7. Sleek White-Hot Calligraphic Slash Smear (vfx_slash_sleek.png)
    slash = extract_black_vfx_alpha(BRAIN / "vfx_slash_sleek_r5_1796586698925.jpg", 512)
    slash.save(sprites / "vfx_slash_sleek.png")
    print(f"wrote {sprites / 'vfx_slash_sleek.png'}")

    print("R5_ART_PROCESSED_OK")


if __name__ == "__main__":
    main()
