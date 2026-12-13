#!/usr/bin/env python3
"""
Batch-optimizes Godot *.import texture parameters for iOS App Store (Metal / ASTC & ETC2):
- Preserves CPU-read / 2D HUD / UI / icon assets uncompressed (compress/mode=0, mipmaps=false)
- Enables VRAM compression (compress/mode=2, mipmaps/generate=true) on all 3D world/model/VFX textures
- Caps maximum texture resolution (2048 sky/OilRig atlases, 1280 branding, 1024 vehicles/drones/terrain, 512 small props/VFX)
- Eliminates all 4K textures from the runtime game build
"""

from __future__ import annotations

import collections
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent

SKIP_PREFIXES = (
    ".godot/",
    "docs/",
    "qa_shots/",
    "tools/frames/",
    "tools/blender/",
)

UNCOMPRESSED_UI_PREFIXES = (
    "Assets/icons/",
    "Assets/HUD/",
    "Assets/GUI/",
    "Assets/ios_icons/",
    "HUD/",
    "GUI/",
    "fpv/",
)

UNCOMPRESSED_EXACT = {
    "Assets/Grid.png.import",
    "icon.png.import",
}

SMALL_PROP_KEYWORDS = (
    "decal",
    "particle",
    "smoke",
    "spark",
    "grass",
    "bush",
    "fern",
    "shrub",
    "rock",
    "boulder",
    "crate",
    "barrel",
    "barrier",
    "sandbag",
    "lamp",
    "pole",
    "sign",
    "trash",
    "debris",
)

SKY_KEYWORDS = (
    "sky_",
    "hdri",
    "panorama",
    "envmap",
    "cubemap",
)


def classify(rel_import: str) -> tuple[str, dict[str, str]] | None:
    for pref in SKIP_PREFIXES:
        if rel_import.startswith(pref):
            return None

    low = rel_import.lower()

    if rel_import in UNCOMPRESSED_EXACT or any(rel_import.startswith(p) for p in UNCOMPRESSED_UI_PREFIXES):
        return (
            "ui_uncompressed",
            {
                "compress/mode": "0",
                "mipmaps/generate": "false",
                "process/size_limit": "0",
            },
        )

    if rel_import.startswith("Assets/Branding/"):
        return (
            "branding_ui",
            {
                "compress/mode": "0",
                "mipmaps/generate": "false",
                "process/size_limit": "1280",
            },
        )

    # 3D world / model / VFX / sky textures -> VRAM compressed (ETC2/ASTC) + mipmaps
    size_limit = 1024
    bucket = "3d_1024"

    if any(k in low for k in SKY_KEYWORDS) or rel_import.startswith("maps/oil_rig/"):
        size_limit = 2048
        bucket = "3d_2048"
    elif (
        rel_import.startswith("Assets/cc0_props/")
        or rel_import.startswith("Assets/weapons/")
        or rel_import.startswith("Assets/Tracks/")
        or any(k in low for k in SMALL_PROP_KEYWORDS)
    ):
        size_limit = 512
        bucket = "3d_512"

    return (
        bucket,
        {
            "compress/mode": "2",
            "compress/high_quality": "false",
            "mipmaps/generate": "true",
            "mipmaps/limit": "-1",
            "process/size_limit": str(size_limit),
            "detect_3d/compress_to": "1",
        },
    )


def update_params_section(text: str, updates: dict[str, str]) -> tuple[str, bool]:
    # Split lines preserving line endings cleanly via \n normalize + write back \n
    lines = text.splitlines()
    out: list[str] = []
    in_params = False
    seen_keys: set[str] = set()
    changed = False

    def flush_missing() -> None:
        nonlocal changed
        for k, v in updates.items():
            if k not in seen_keys:
                out.append(f"{k}={v}")
                seen_keys.add(k)
                changed = True

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if in_params:
                flush_missing()
            in_params = stripped == "[params]"
            out.append(line)
            continue

        if in_params and "=" in line and not stripped.startswith(";"):
            key, val = line.split("=", 1)
            k = key.strip()
            if k in updates:
                seen_keys.add(k)
                desired = updates[k]
                if val.strip() != desired:
                    out.append(f"{k}={desired}")
                    changed = True
                else:
                    out.append(line)
                continue

        out.append(line)

    if in_params:
        flush_missing()

    new_text = "\n".join(out) + ("\n" if text.endswith("\n") or out else "")
    return new_text, changed


def main() -> None:
    counts = collections.Counter()
    modified = 0
    total_tex = 0

    for path in sorted(ROOT.rglob("*.import")):
        if ".godot" in path.parts:
            continue
        rel = path.relative_to(ROOT).as_posix()
        txt = path.read_text(encoding="utf-8", errors="ignore")
        if 'importer="texture"' not in txt:
            continue
        total_tex += 1
        res = classify(rel)
        if res is None:
            counts["skipped_non_game"] += 1
            continue
        bucket, updates = res
        counts[bucket] += 1
        new_txt, changed = update_params_section(txt, updates)
        if changed:
            path.write_text(new_txt, encoding="utf-8", newline="\n")
            modified += 1

    print(f"Total texture .import scanned: {total_tex}")
    print(f"Modified .import files: {modified}")
    for k, v in sorted(counts.items()):
        print(f"  {k}: {v}")


if __name__ == "__main__":
    main()
