"""Eliminate plastic roughness and flat untextured tiles in Oil Rig 2048x2048 PBR atlases."""

from pathlib import Path
from PIL import Image
import numpy as np

REPO_ROOT = Path(__file__).resolve().parent.parent
OILRIG_TEX = REPO_ROOT / "maps" / "oil_rig" / "textures"
CC0_TEX = REPO_ROOT / "Assets" / "cc0_textures"

# 4x4 grid (each tile 512x512 on 2048x2048 atlas)
FLAT_PAINT_TILES = [(1, 0), (2, 0), (2, 1), (0, 3), (1, 3)]
ORANGE_TILE = (3, 0)


def _tile_slice(col: int, row: int, tile: int = 512):
    return slice(row * tile, (row + 1) * tile), slice(col * tile, (col + 1) * tile)


def _load_tile_set(name: str) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    diff = np.array(
        Image.open(CC0_TEX / name / f"{name}_diff.jpg").convert("RGB").resize((512, 512), Image.Resampling.LANCZOS),
        dtype=np.float32,
    )
    nor = np.array(
        Image.open(CC0_TEX / name / f"{name}_nor_gl.jpg").convert("RGB").resize((512, 512), Image.Resampling.BILINEAR),
        dtype=np.float32,
    )
    arm = np.array(
        Image.open(CC0_TEX / name / f"{name}_arm.jpg").convert("RGB").resize((512, 512), Image.Resampling.BILINEAR),
        dtype=np.float32,
    )
    return diff, nor, arm


def upgrade_structures():
    alb_path = OILRIG_TEX / "atlas_structures_albedo.png"
    nor_path = OILRIG_TEX / "atlas_structures_normal.png"
    orm_path = OILRIG_TEX / "atlas_structures_orm.png"

    alb = np.array(Image.open(alb_path).convert("RGB"), dtype=np.float32)
    nor = np.array(Image.open(nor_path).convert("RGB"), dtype=np.float32)
    orm = np.array(Image.open(orm_path).convert("RGB"), dtype=np.float32)

    rust_diff, rust_nor, rust_arm = _load_tile_set("rusty_painted_metal")
    conc_diff, conc_nor, conc_arm = _load_tile_set("hangar_concrete_floor")

    # Centered luminance ratios from CC0 scans for preserving panel seam lines while adding weathered detail
    rust_luma = rust_diff.mean(axis=2, keepdims=True)
    rust_detail = rust_luma / max(float(rust_luma.mean()), 1.0)
    conc_luma = conc_diff.mean(axis=2, keepdims=True)
    conc_detail = conc_luma / max(float(conc_luma.mean()), 1.0)

    for col, row in FLAT_PAINT_TILES:
        ys, xs = _tile_slice(col, row)
        base_tile = alb[ys, xs]
        # Blend subtle surface grime and concrete/paint wear without wiping out horizontal seam lines
        alb[ys, xs] = np.clip(base_tile * (0.76 + 0.24 * conc_detail) + (rust_diff - rust_luma) * 0.12, 0, 255)
        nor[ys, xs] = np.clip(nor[ys, xs] * 0.45 + conc_nor * 0.55, 0, 255)
        orm[ys, xs, 0] = np.minimum(orm[ys, xs, 0], np.clip(conc_arm[..., 0] * 0.96, 140, 255))
        orm[ys, xs, 1] = np.clip(conc_arm[..., 1] * 0.85 + 36.0, 178, 240)
        orm[ys, xs, 2] = 0.0

    # Replace blinding flat neon orange #FF5500 at (3, 0) with weathered offshore safety-orange steel
    ys, xs = _tile_slice(*ORANGE_TILE)
    safety_orange = np.array([196.0, 74.0, 30.0], dtype=np.float32).reshape(1, 1, 3)
    rust_patina = np.clip((1.05 - rust_detail) * 1.4, 0.0, 0.35)
    rust_tint = np.array([108.0, 58.0, 34.0], dtype=np.float32).reshape(1, 1, 3)
    alb[ys, xs] = np.clip(
        safety_orange * (0.78 + 0.26 * rust_detail) * (1.0 - rust_patina) + rust_tint * rust_patina,
        0,
        255,
    )
    nor[ys, xs] = np.clip(rust_nor * 0.65 + np.array([128.0, 128.0, 255.0]) * 0.35, 0, 255)
    orm[ys, xs, 0] = np.clip(rust_arm[..., 0], 150, 255)
    orm[ys, xs, 1] = np.clip(rust_arm[..., 1] * 0.65 + 78.0, 158, 226)
    orm[ys, xs, 2] = np.where(rust_patina[..., 0] > 0.22, 48.0, 12.0)

    # Global roughness floor across the whole atlas: stop low-G wet-plastic look on all tiles
    dielectric = orm[..., 2] < 64.0
    metal = ~dielectric
    orm[..., 1] = np.where(dielectric, np.clip(orm[..., 1], 168.0, 242.0), np.clip(orm[..., 1], 118.0, 212.0))
    orm[..., 2] = np.where(orm[..., 2] < 28.0, 0.0, orm[..., 2])

    Image.fromarray(alb.astype(np.uint8), mode="RGB").save(alb_path, "PNG", optimize=True)
    Image.fromarray(nor.astype(np.uint8), mode="RGB").save(nor_path, "PNG", optimize=True)
    Image.fromarray(orm.astype(np.uint8), mode="RGB").save(orm_path, "PNG", optimize=True)
    print(
        f"Updated structures ORM: mean R={orm[...,0].mean():.1f}, G={orm[...,1].mean():.1f}, B={orm[...,2].mean():.1f}"
    )


def upgrade_deck_orm():
    orm_path = OILRIG_TEX / "atlas_deck_orm.png"
    orm = np.array(Image.open(orm_path).convert("RGB"), dtype=np.float32)
    dielectric = orm[..., 2] < 64.0
    orm[..., 1] = np.where(dielectric, np.clip(orm[..., 1], 172.0, 242.0), np.clip(orm[..., 1], 122.0, 215.0))
    orm[..., 2] = np.where(orm[..., 2] < 24.0, 0.0, orm[..., 2])
    Image.fromarray(orm.astype(np.uint8), mode="RGB").save(orm_path, "PNG", optimize=True)
    print(
        f"Updated deck ORM: mean R={orm[...,0].mean():.1f}, G={orm[...,1].mean():.1f}, B={orm[...,2].mean():.1f}"
    )


def main():
    upgrade_structures()
    upgrade_deck_orm()


if __name__ == "__main__":
    main()
