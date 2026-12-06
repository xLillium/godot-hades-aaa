"""Post-process raw generated painterly art into clean chroma-keyed, despilled, registered RGBA game assets."""
import os
import sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / ".forge" / "raw"
ASSETS = ROOT / "assets"


def chroma_key_rgba(img: Image.Image, key_mode: str = "green", tolerance: float = 0.24, feather: float = 0.10) -> Image.Image:
    """Global + border-flood chroma-key with 2px despill so interior limb/weapon holes clear 100% cleanly."""
    rgba = img.convert("RGBA")
    arr = np.asarray(rgba, dtype=np.float32) / 255.0
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]

    if key_mode == "green":
        key_score = g - np.maximum(r, b)
        dist = np.sqrt((r - 0.0) ** 2 + (g - 1.0) ** 2 + (b - 0.0) ** 2)
        # Soft candidate for border/hole flood expansion
        bg_candidate = (key_score > 0.14) | (dist < 0.44)
        # Unmistakable pure chroma-key interior holes (between arms, whip loops, spear gaps)
        strong_seed = (g > 0.68) & (key_score > 0.34)
    elif key_mode == "magenta":
        key_score = np.minimum(r, b) - g
        dist = np.sqrt((r - 1.0) ** 2 + (g - 0.0) ** 2 + (b - 1.0) ** 2)
        bg_candidate = (key_score > 0.14) | (dist < 0.44)
        strong_seed = (r > 0.68) & (b > 0.68) & (key_score > 0.34)
    else:
        return rgba

    seed = strong_seed.copy()
    seed[0, :] |= bg_candidate[0, :]
    seed[-1, :] |= bg_candidate[-1, :]
    seed[:, 0] |= bg_candidate[:, 0]
    seed[:, -1] |= bg_candidate[:, -1]

    labeled, _ = ndimage.label(bg_candidate)
    seed_labels = np.unique(labeled[seed])
    seed_labels = seed_labels[seed_labels > 0]
    bg_mask = np.isin(labeled, seed_labels)

    # 2px despill & soft anti-aliased edge feathering
    dilated_1 = ndimage.binary_dilation(bg_mask, iterations=1)
    dilated_2 = ndimage.binary_dilation(bg_mask, iterations=2)
    edge_ring_1 = dilated_1 & (~bg_mask)
    edge_ring_2 = dilated_2 & (~bg_mask)

    alpha = np.where(bg_mask, 0.0, 1.0).astype(np.float32)

    if key_mode == "green":
        spill = np.clip(g - np.maximum(r, b), 0.0, 1.0)
        arr[:, :, 1] = np.where(edge_ring_2, np.minimum(g, np.maximum(r, b) * 0.92), g)
        alpha = np.where(edge_ring_1 & (spill > 0.03), np.clip(1.0 - spill * 3.0, 0.0, 1.0), alpha)
        # Also softly despill faint green bounce near key boundary on translucent glow (e.g. Zeus lightning)
        arr[:, :, 1] = np.where(edge_ring_1 & (spill > 0.08), np.maximum(r, b) * 0.85, arr[:, :, 1])
    elif key_mode == "magenta":
        spill = np.clip(np.minimum(r, b) - g, 0.0, 1.0)
        cap = np.maximum(g * 1.10, np.minimum(r, b) * 0.65)
        arr[:, :, 0] = np.where(edge_ring_2, np.minimum(r, cap + 0.10), r)
        arr[:, :, 2] = np.where(edge_ring_2, np.minimum(b, cap + 0.10), b)
        alpha = np.where(edge_ring_1 & (spill > 0.03), np.clip(1.0 - spill * 3.0, 0.0, 1.0), alpha)

    # Remove tiny isolated specks floating in background
    fg = alpha > 0.15
    fg_lbl, n_comp = ndimage.label(fg)
    if n_comp > 1:
        sizes = ndimage.sum(fg, fg_lbl, range(1, n_comp + 1))
        max_sz = float(np.max(sizes)) if len(sizes) else 0.0
        for idx, sz in enumerate(sizes, start=1):
            if sz < max(28.0, max_sz * 0.0025):
                alpha[fg_lbl == idx] = 0.0

    arr[:, :, 3] = alpha
    out = np.clip(arr * 255.0, 0, 255).astype(np.uint8)
    return Image.fromarray(out, mode="RGBA")


def trim_and_fit(img: Image.Image, target_size: tuple[int, int], margin: int = 12, anchor_bottom: bool = False) -> Image.Image:
    alpha = img.getchannel("A")
    bbox = alpha.getbbox()
    if bbox is None:
        return img.resize(target_size, Image.Resampling.LANCZOS)
    cropped = img.crop(bbox)
    tw, th = target_size
    avail_w = max(1, tw - margin * 2)
    avail_h = max(1, th - margin * 2)
    scale = min(avail_w / cropped.width, avail_h / cropped.height)
    nw = max(1, int(round(cropped.width * scale)))
    nh = max(1, int(round(cropped.height * scale)))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    ox = (tw - nw) // 2
    oy = (th - margin - nh) if anchor_bottom else (th - nh) // 2
    canvas.paste(resized, (ox, oy), resized)
    return canvas


def slice_grid(img: Image.Image, rows: int, cols: int, inset_frac: float = 0.025) -> list[Image.Image]:
    w, h = img.size
    cw = w / cols
    ch = h / rows
    ix = int(round(cw * inset_frac))
    iy = int(round(ch * inset_frac))
    cells = []
    for r in range(rows):
        for c in range(cols):
            x0 = int(round(c * cw)) + ix
            y0 = int(round(r * ch)) + iy
            x1 = int(round((c + 1) * cw)) - ix
            y1 = int(round((r + 1) * ch)) - iy
            cells.append(img.crop((x0, y0, x1, y1)))
    return cells


def process_all() -> None:
    for sub in ["portraits", "sprites", "icons", "tiles"]:
        (ASSETS / sub).mkdir(parents=True, exist_ok=True)

    portraits = [
        ("portrait_kaelen.png", "green"),
        ("portrait_zeus.png", "green"),
        ("portrait_athena.png", "green"),
        ("portrait_ares.png", "green"),
        ("portrait_artemis.png", "magenta"),
        ("portrait_poseidon.png", "magenta"),
        ("portrait_nyxara.png", "green"),
        ("portrait_charon.png", "green"),
    ]
    for fname, mode in portraits:
        src = RAW / fname
        if src.exists():
            keyed = chroma_key_rgba(Image.open(src), key_mode=mode)
            fitted = trim_and_fit(keyed, (512, 640), margin=12, anchor_bottom=True)
            fitted.save(ASSETS / "portraits" / fname)
            print(f"OK portrait: {fname}")

    for src_name, dst_name, mode, size in [
        ("sprite_hero_kaelen.png", "hero_kaelen.png", "green", (256, 256)),
        ("sprite_boss_nyxara.png", "boss_nyxara.png", "green", (384, 384)),
    ]:
        src = RAW / src_name
        if src.exists():
            keyed = chroma_key_rgba(Image.open(src), key_mode=mode)
            fitted = trim_and_fit(keyed, size, margin=10, anchor_bottom=True)
            fitted.save(ASSETS / "sprites" / dst_name)
            print(f"OK sprite: {dst_name}")

    enemies_sheet = RAW / "sheet_enemies_6.png"
    if enemies_sheet.exists():
        cells = slice_grid(Image.open(enemies_sheet), 2, 3)
        names = [
            "enemy_cinder_skull.png",
            "enemy_stygian_brute.png",
            "enemy_wraith_weaver.png",
            "enemy_aegis_hoplite.png",
            "enemy_ashen_bombardier.png",
            "enemy_shade_stalker.png",
        ]
        for cell, name in zip(cells, names):
            keyed = chroma_key_rgba(cell, key_mode="green")
            fitted = trim_and_fit(keyed, (256, 256), margin=10, anchor_bottom=True)
            fitted.save(ASSETS / "sprites" / name)
            print(f"OK enemy: {name}")

    props_sheet = RAW / "sheet_tartarus_props.png"
    if props_sheet.exists():
        cells = slice_grid(Image.open(props_sheet), 2, 2)
        names = [
            ("prop_pillar_tartarus.png", (256, 384)),
            ("prop_brazier.png", (192, 256)),
            ("prop_urn_cluster.png", (192, 192)),
            ("prop_exit_door.png", (320, 384)),
        ]
        for cell, (name, sz) in zip(cells, names):
            keyed = chroma_key_rgba(cell, key_mode="magenta")
            fitted = trim_and_fit(keyed, sz, margin=8, anchor_bottom=True)
            fitted.save(ASSETS / "sprites" / name)
            print(f"OK prop: {name}")

    crests_sheet = RAW / "sheet_god_crests.png"
    if crests_sheet.exists():
        cells = slice_grid(Image.open(crests_sheet), 2, 3)
        names = [
            "crest_zeus.png",
            "crest_athena.png",
            "crest_ares.png",
            "crest_artemis.png",
            "crest_poseidon.png",
            "crest_duo.png",
        ]
        for cell, name in zip(cells, names):
            keyed = chroma_key_rgba(cell, key_mode="magenta")
            fitted = trim_and_fit(keyed, (192, 192), margin=8, anchor_bottom=False)
            fitted.save(ASSETS / "icons" / name)
            print(f"OK icon: {name}")

    tile_src = RAW / "tile_tartarus_stone.png"
    if tile_src.exists():
        img = Image.open(tile_src).convert("RGB").resize((512, 512), Image.Resampling.LANCZOS)
        img.save(ASSETS / "tiles" / "tile_tartarus_stone.png")
        print("OK tile: tile_tartarus_stone.png")

    title_src = RAW / "title_backdrop_tartarus.png"
    if title_src.exists():
        img = Image.open(title_src).convert("RGB").resize((1920, 1080), Image.Resampling.LANCZOS)
        img.save(ASSETS / "tiles" / "title_backdrop_tartarus.png")
        print("OK keyart: title_backdrop_tartarus.png")

    biome_props = RAW / "sheet_biome_props.png"
    if biome_props.exists():
        cells = slice_grid(Image.open(biome_props), 2, 2)
        names = [
            ("prop_pillar_asphodel.png", (256, 384)),
            ("prop_pillar_sanctum.png", (256, 384)),
            ("prop_hub_mirror_shrine.png", (320, 384)),
            ("prop_fg_statue.png", (288, 384)),
        ]
        for cell, (name, sz) in zip(cells, names):
            keyed = chroma_key_rgba(cell, key_mode="magenta")
            fitted = trim_and_fit(keyed, sz, margin=8, anchor_bottom=True)
            fitted.save(ASSETS / "sprites" / name)
            print(f"OK biome prop: {name}")

    exp_src = RAW / "vfx_explosion_painterly.png"
    if exp_src.exists():
        keyed = chroma_key_rgba(Image.open(exp_src), key_mode="green")
        fitted = trim_and_fit(keyed, (512, 512), margin=10, anchor_bottom=False)
        fitted.save(ASSETS / "sprites" / "vfx_explosion_painterly.png")
        print("OK vfx: vfx_explosion_painterly.png")

    poses_sheet = RAW / "sheet_hero_boss_poses.png"
    if poses_sheet.exists():
        cells = slice_grid(Image.open(poses_sheet), 2, 2)
        names = [
            ("hero_kaelen_slash.png", (288, 256), True),
            ("hero_kaelen_dash.png", (288, 256), True),
            ("boss_nyxara_attack.png", (384, 384), True),
            ("prop_boon_orb.png", (192, 192), False),
        ]
        for cell, (name, sz, anchor_b) in zip(cells, names):
            keyed = chroma_key_rgba(cell, key_mode="green")
            fitted = trim_and_fit(keyed, sz, margin=10, anchor_bottom=anchor_b)
            fitted.save(ASSETS / "sprites" / name)
            print(f"OK pose: {name}")

    for tile_name in ["tile_asphodel_lava.png", "tile_styx_abyss.png", "tile_sanctum_marble.png"]:
        tsrc = RAW / tile_name
        if tsrc.exists():
            img = Image.open(tsrc).convert("RGB").resize((512, 512), Image.Resampling.LANCZOS)
            img.save(ASSETS / "tiles" / tile_name)
            print(f"OK biome tile: {tile_name}")

    shades_sheet = RAW / "sheet_shades_and_basalt.png"
    if shades_sheet.exists():
        cells = slice_grid(Image.open(shades_sheet), 2, 2)
        names = [
            ("enemy_wraith_weaver.png", (256, 256), True),
            ("enemy_shade_stalker.png", (256, 256), True),
            ("prop_cliff_basalt.png", (288, 224), True),
            ("vfx_radiance_burst.png", (512, 512), False),
        ]
        for cell, (name, sz, anchor_b) in zip(cells, names):
            keyed = chroma_key_rgba(cell, key_mode="green")
            fitted = trim_and_fit(keyed, sz, margin=8, anchor_bottom=anchor_b)
            fitted.save(ASSETS / "sprites" / name)
            print(f"OK r4 sprite: {name}")

    slash_src = RAW / "vfx_slash_painterly.png"
    if slash_src.exists():
        keyed = chroma_key_rgba(Image.open(slash_src), key_mode="green")
        fitted = trim_and_fit(keyed, (512, 512), margin=8, anchor_bottom=False)
        fitted.save(ASSETS / "sprites" / "vfx_slash_painterly.png")
        print("OK vfx: vfx_slash_painterly.png")


if __name__ == "__main__":
    process_all()
    print("ART_PROCESSING_DONE")
