"""Build clean CC0 conifer needle card + pine atlas + bark textures from Poly Haven fir_tree_01."""

from pathlib import Path
from PIL import Image
import numpy as np

REPO_ROOT = Path(__file__).resolve().parent.parent
FIR_DIR = REPO_ROOT / "Assets" / "cc0_textures" / "fir_tree_01"
VEG_DIR = REPO_ROOT / "Assets" / "frontline" / "vegetation"


def _largest_connected_mask(binary: np.ndarray) -> np.ndarray:
    """Keep only the largest 8-connected foreground component in a boolean mask."""
    h, w = binary.shape
    visited = np.zeros_like(binary, dtype=bool)
    best_coords: list[tuple[int, int]] = []
    # Quick stride scan to find component seeds without pure-Python overhead on empty pixels
    ys, xs = np.where(binary)
    for sy, sx in zip(ys.tolist(), xs.tolist()):
        if visited[sy, sx]:
            continue
        comp: list[tuple[int, int]] = []
        stack = [(sy, sx)]
        visited[sy, sx] = True
        while stack:
            y, x = stack.pop()
            comp.append((y, x))
            y0, y1 = max(0, y - 1), min(h, y + 2)
            x0, x1 = max(0, x - 1), min(w, x + 2)
            for ny in range(y0, y1):
                for nx in range(x0, x1):
                    if binary[ny, nx] and not visited[ny, nx]:
                        visited[ny, nx] = True
                        stack.append((ny, nx))
        if len(comp) > len(best_coords):
            best_coords = comp
    out = np.zeros_like(binary, dtype=bool)
    if best_coords:
        cy = np.array([p[0] for p in best_coords], dtype=np.intp)
        cx = np.array([p[1] for p in best_coords], dtype=np.intp)
        out[cy, cx] = True
    return out


def _dilate_mask(mask: np.ndarray, radius: int = 2) -> np.ndarray:
    out = mask.copy()
    h, w = mask.shape
    for dy in range(-radius, radius + 1):
        for dx in range(-radius, radius + 1):
            if dy == 0 and dx == 0:
                continue
            y_src0 = max(0, -dy)
            y_src1 = min(h, h - dy)
            x_src0 = max(0, -dx)
            x_src1 = min(w, w - dx)
            out[y_src0 + dy:y_src1 + dy, x_src0 + dx:x_src1 + dx] |= mask[y_src0:y_src1, x_src0:x_src1]
    return out


def _extract_branch_rgba(
    diff_img: Image.Image,
    alpha_img: Image.Image,
    nor_img: Image.Image,
    arm_img: Image.Image,
    box: tuple[int, int, int, int],
) -> tuple[Image.Image, Image.Image, Image.Image]:
    """Crop a single branch strictly to its largest connected alpha island inside box."""
    d_crop = diff_img.crop(box).convert("RGB")
    a_crop = alpha_img.crop(box).convert("L")
    n_crop = nor_img.crop(box).convert("RGB")
    m_crop = arm_img.crop(box).convert("RGB")

    a_arr = np.array(a_crop)
    core = _largest_connected_mask(a_arr > 28)
    keep = _dilate_mask(core, radius=3)
    a_arr = np.where(keep, a_arr, 0).astype(np.uint8)
    a_crop = Image.fromarray(a_arr, mode="L")

    mask = a_arr > 28
    ys, xs = np.where(mask)
    if len(xs) > 0 and len(ys) > 0:
        x0 = max(0, int(xs.min()) - 4)
        y0 = max(0, int(ys.min()) - 4)
        x1 = min(a_arr.shape[1], int(xs.max()) + 5)
        y1 = min(a_arr.shape[0], int(ys.max()) + 5)
        d_crop = d_crop.crop((x0, y0, x1, y1))
        a_crop = a_crop.crop((x0, y0, x1, y1))
        n_crop = n_crop.crop((x0, y0, x1, y1))
        m_crop = m_crop.crop((x0, y0, x1, y1))

    # Boost green pine richness slightly for distant readability without clipping
    d_arr = np.array(d_crop, dtype=np.float32)
    d_arr[..., 0] = np.clip(d_arr[..., 0] * 0.90, 0, 255)
    d_arr[..., 1] = np.clip(d_arr[..., 1] * 1.04, 0, 255)
    d_arr[..., 2] = np.clip(d_arr[..., 2] * 0.88, 0, 255)
    d_crop = Image.fromarray(d_arr.astype(np.uint8), mode="RGB")

    rgba = d_crop.convert("RGBA")
    rgba.putalpha(a_crop)
    return rgba, n_crop, m_crop


def _fit_into_card(
    rgba: Image.Image,
    nor: Image.Image,
    arm: Image.Image,
    card_size: tuple[int, int],
    fill_ratio_w: float = 0.90,
    fill_ratio_h: float = 0.92,
    bottom_margin: int = 8,
) -> tuple[Image.Image, Image.Image, Image.Image]:
    cw, ch = card_size
    bw, bh = rgba.size
    scale = min((cw * fill_ratio_w) / float(bw), (ch * fill_ratio_h) / float(bh))
    nw = max(16, int(round(bw * scale)))
    nh = max(16, int(round(bh * scale)))

    r_res = rgba.resize((nw, nh), Image.Resampling.LANCZOS)
    n_res = nor.resize((nw, nh), Image.Resampling.BILINEAR)
    m_res = arm.resize((nw, nh), Image.Resampling.BILINEAR)

    px = (cw - nw) // 2
    py = max(4, ch - nh - bottom_margin)

    out_rgba = Image.new("RGBA", (cw, ch), (42, 62, 32, 0))
    # Fill RGB behind transparent areas with foliage color so mipmaps never darken edges
    rgb_bg = Image.new("RGB", (cw, ch), (48, 66, 36))
    rgb_bg.paste(r_res.convert("RGB"), (px, py), r_res.split()[3])
    alpha_canvas = Image.new("L", (cw, ch), 0)
    alpha_canvas.paste(r_res.split()[3], (px, py))
    out_rgba = rgb_bg.convert("RGBA")
    out_rgba.putalpha(alpha_canvas)

    out_nor = Image.new("RGB", (cw, ch), (128, 128, 255))
    out_nor.paste(n_res, (px, py))

    out_arm = Image.new("RGB", (cw, ch), (220, 215, 0))
    out_arm.paste(m_res, (px, py))
    return out_rgba, out_nor, out_arm


def main():
    diff = Image.open(FIR_DIR / "twig_diff.png").convert("RGB")
    alpha = Image.open(FIR_DIR / "twig_alpha.png").convert("L")
    nor = Image.open(FIR_DIR / "twig_nor_gl.jpg").convert("RGB")
    arm = Image.open(FIR_DIR / "twig_arm.jpg").convert("RGB")

    # Verified clean spruce spray subregions inside twig_diff / twig_alpha (1024x1024)
    boxes = {
        "tl": (165, 40, 470, 395),
        "tr": (605, 36, 968, 392),
        "bl": (308, 388, 672, 798),
        "br": (620, 420, 985, 818),
    }
    extracted = {k: _extract_branch_rgba(diff, alpha, nor, arm, b) for k, b in boxes.items()}

    # 1. Hero branch card for proto_fir_dense in lis_forest_freestyle (triangular spray filling [0..1] card UV)
    hero_rgba, hero_nor, hero_arm = _fit_into_card(
        *extracted["bl"], card_size=(512, 512), fill_ratio_w=0.92, fill_ratio_h=0.94, bottom_margin=6
    )
    hero_rgba.save(FIR_DIR / "lis_fir_branch_card.png", "PNG", optimize=True)
    hero_nor.save(FIR_DIR / "lis_fir_branch_nor.jpg", "JPEG", quality=88, optimize=True)
    hero_arm.save(FIR_DIR / "lis_fir_branch_arm.jpg", "JPEG", quality=88, optimize=True)

    # 2. 2x2 Quadrant pine_atlas.png (512x512 RGBA) matching Assets/frontline/vegetation/pine_atlas.png UVs
    atlas_rgb = Image.new("RGB", (512, 512), (46, 64, 34))
    atlas_alpha = Image.new("L", (512, 512), 0)
    quads = [("tl", (0, 0)), ("tr", (256, 0)), ("bl", (0, 256)), ("br", (256, 256))]
    for key, (qx, qy) in quads:
        q_rgba, _, _ = _fit_into_card(
            *extracted[key], card_size=(256, 256), fill_ratio_w=0.90, fill_ratio_h=0.92, bottom_margin=4
        )
        q_a = q_rgba.split()[3]
        atlas_rgb.paste(q_rgba.convert("RGB"), (qx, qy), q_a)
        atlas_alpha.paste(q_a, (qx, qy))
    pine_atlas = atlas_rgb.convert("RGBA")
    pine_atlas.putalpha(atlas_alpha)
    pine_atlas.save(VEG_DIR / "pine_atlas.png", "PNG", optimize=True)

    # 3. Replace frontline pine bark albedo + normal with Poly Haven fir_tree_01 bark (512x512 PNG)
    bark_diff = Image.open(FIR_DIR / "bark_diff.jpg").convert("RGB").resize((512, 512), Image.Resampling.LANCZOS)
    bark_nor = Image.open(FIR_DIR / "bark_nor_gl.jpg").convert("RGB").resize((512, 512), Image.Resampling.BILINEAR)
    bark_diff.save(VEG_DIR / "bark_albedo.png", "PNG", optimize=True)
    bark_nor.save(VEG_DIR / "bark_normal.png", "PNG", optimize=True)

    print("Built foliage textures:")
    for out in (
        FIR_DIR / "lis_fir_branch_card.png",
        FIR_DIR / "lis_fir_branch_nor.jpg",
        FIR_DIR / "lis_fir_branch_arm.jpg",
        VEG_DIR / "pine_atlas.png",
        VEG_DIR / "bark_albedo.png",
        VEG_DIR / "bark_normal.png",
    ):
        print(f"  {out.relative_to(REPO_ROOT)} ({out.stat().st_size / 1024:.1f} KB)")


if __name__ == "__main__":
    main()
