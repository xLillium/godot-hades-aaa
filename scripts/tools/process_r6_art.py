from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage

from process_r5_art import chroma_key_neon_green, crop_and_fit, extract_black_vfx_alpha, slice_grid

BRAIN = Path(
    r"C:\Users\OG\.t3\userdata\providers\antigravity\ac0a3dfd6dddb20962cecff6ee5fe65e19d3923be20e52c5ab52ff877f7e4c32\antigravity-acp\brain\587d0740-96e9-4d11-8c1d-f8cc0e142c9a"
)
ROOT = Path(r"C:\Users\OG\.t3\projects\godot-hades-aaa")


def extract_4_sprites_by_components(path: Path) -> list[Image.Image]:
    """Chroma-key full sheet first, then extract the 4 largest connected sprites sorted into TL, TR, BL, BR."""
    im = Image.open(path).convert("RGBA")
    keyed = chroma_key_neon_green(im, preserve_ivy=False)
    arr = np.array(keyed)
    mask = arr[:, :, 3] > 20
    # Slight dilation so small detached highlights (if any) stay grouped with their figure
    dilated = ndimage.binary_dilation(mask, iterations=5)
    labeled, num = ndimage.label(dilated)
    comps = []
    for idx in range(1, num + 1):
        ys, xs = np.where((labeled == idx) & mask)
        if len(xs) < 1500:
            continue
        cy = float(np.mean(ys))
        cx = float(np.mean(xs))
        comps.append((len(xs), cy, cx, idx, int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))
    comps.sort(key=lambda t: t[0], reverse=True)
    top4 = comps[:4]
    # Sort into top row (2 smallest cy) then bottom row (2 largest cy), each left-to-right by cx
    top4.sort(key=lambda t: t[1])
    row1 = sorted(top4[:2], key=lambda t: t[2])
    row2 = sorted(top4[2:4], key=lambda t: t[2])
    ordered = row1 + row2
    results = []
    for _area, _cy, _cx, comp_idx, x0, y0, x1, y1 in ordered:
        sub = arr[y0:y1, x0:x1].copy()
        sub_label = labeled[y0:y1, x0:x1]
        sub[sub_label != comp_idx, 3] = 0
        results.append(Image.fromarray(sub, "RGBA"))
    return results


def pad_athena_headroom(portrait_path: Path) -> None:
    """Add clean transparent headroom above Athena's crest plume so it never flat-crops at the top."""
    im = Image.open(portrait_path).convert("RGBA")
    w, h = im.size
    # Scale Athena slightly to 91% and anchor bottom-center so the top plume gets ~54px of clean headroom
    scale = 0.91
    nw = int(round(w * scale))
    nh = int(round(h * scale))
    resized = im.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ox = (w - nw) // 2
    oy = h - nh
    canvas.paste(resized, (ox, oy), resized)
    canvas.save(portrait_path)


def main() -> None:
    sprites = ROOT / "assets" / "sprites"
    icons = ROOT / "assets" / "icons"
    portraits = ROOT / "assets" / "portraits"

    # 1. Unified 4-pose Master Kaelen sheet (replaces ALL Kaelen hero sprites so silhouette is 100% consistent!)
    poses = extract_4_sprites_by_components(BRAIN / "sheet_kaelen_master_r6_1796588446738.jpg")
    assert len(poses) == 4, f"Expected 4 Kaelen poses, got {len(poses)}"
    idle_img, windup_img, lunge_img, dash_img = poses

    idle_fit = crop_and_fit(idle_img, 256, 256, bottom_margin=10)
    windup_fit = crop_and_fit(windup_img, 256, 256, bottom_margin=10)
    lunge_fit = crop_and_fit(lunge_img, 256, 256, bottom_margin=10)
    dash_fit = crop_and_fit(dash_img, 256, 256, bottom_margin=10)

    idle_fit.save(sprites / "hero_kaelen.png")
    windup_fit.save(sprites / "hero_kaelen_windup.png")
    lunge_fit.save(sprites / "hero_kaelen_lunge.png")
    lunge_fit.save(sprites / "hero_kaelen_slash.png")
    dash_fit.save(sprites / "hero_kaelen_dash.png")
    dash_fit.save(sprites / "hero_kaelen_recover.png")
    print("updated unified Master Kaelen 6 sprite files from 4 connected-component poses")

    # 2. Broad Forward-Aligned Calligraphic Hades Slash Crescent (updates vfx_slash_sleek.png & vfx_slash_painterly.png)
    slash_img = extract_black_vfx_alpha(BRAIN / "vfx_slash_hades_r6_1796588398264.jpg", 512)
    slash_img.save(sprites / "vfx_slash_sleek.png")
    slash_img.save(sprites / "vfx_slash_painterly.png")
    print("updated broad forward-aligned Hades calligraphic slash crescent")

    # 3. 2 Extra Passive Boon Icons (Athenian Owl + Scales of Strategy)
    extra_cells = slice_grid(BRAIN / "sheet_extra_boon_icons_r6_1796588406097.jpg", 2, 1, inset=0.02)
    for cell, fname in zip(extra_cells, ("slot_passive_owl.png", "slot_passive_scales.png")):
        keyed = chroma_key_neon_green(cell, preserve_ivy=False)
        fitted = crop_and_fit(keyed, 256, 256, bottom_margin=8, center_y=True)
        fitted.save(icons / fname)
        print(f"wrote {icons / fname}")

    # 4. Add clean headroom above Athena's helmet plume
    pad_athena_headroom(portraits / "portrait_athena.png")
    print("padded Athena portrait headroom")

    print("R6_ART_PROCESSED_OK")


if __name__ == "__main__":
    main()
