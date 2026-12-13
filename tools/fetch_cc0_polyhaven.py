"""Fetch CC0 3D models, PBR textures, foliage maps, and sky panorama from Poly Haven API."""

import concurrent.futures
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
RAW_DIR = Path(
    "C:/Users/USER_UA/.gemini/antigravity/brain/4c945817-e564-49be-b300-b3a3f10a7d78/scratch/polyhaven_raw"
)
MANIFEST_PATH = Path(
    "C:/Users/USER_UA/.gemini/antigravity/brain/4c945817-e564-49be-b300-b3a3f10a7d78/scratch/polyhaven_manifest.json"
)
TEX_OUT_DIR = REPO_ROOT / "Assets" / "cc0_textures"

HEADERS = {"User-Agent": "SkyHorizonAssetPipeline/1.0"}

# (polyhaven_id, local_slug_lower, maps_used)
MODELS = [
    ("concrete_road_barrier", "concrete_road_barrier", "promzona_plavni, airport, ruins, lis_forest_freestyle"),
    ("concrete_road_barrier_02", "concrete_road_barrier_02", "promzona_plavni, airport, ruins"),
    ("modular_chainlink_fence", "modular_chainlink_fence", "promzona_plavni, airport"),
    ("Barrel_01", "barrel_01", "promzona_plavni, airport, oilrig"),
    ("Barrel_02", "barrel_02", "promzona_plavni, airport"),
    ("barrel_03", "barrel_03", "promzona_plavni, airport, ruins, lis_forest_freestyle, oilrig"),
    ("barrel_stove", "barrel_stove", "ruins, promzona_plavni"),
    ("wooden_barrels_01", "wooden_barrels_01", "lis_forest_freestyle, promzona_plavni"),
    ("propane_tank", "propane_tank", "promzona_plavni, airport, ruins, oilrig"),
    ("metal_jerrycan_green", "metal_jerrycan_green", "promzona_plavni, lis_forest_freestyle"),
    ("wooden_military_crate", "wooden_military_crate", "promzona_plavni, airport, ruins, lis_forest_freestyle"),
    ("old_military_crate", "old_military_crate", "promzona_plavni, ruins, lis_forest_freestyle"),
    ("wooden_crate_02", "wooden_crate_02", "promzona_plavni, lis_forest_freestyle, oilrig"),
    ("ammo_box", "ammo_box", "promzona_plavni, airport, ruins, lis_forest_freestyle"),
    ("plastic_crate_03", "plastic_crate_03", "oilrig, airport"),
    ("compost_bags", "compost_bags", "promzona_plavni, airport, lis_forest_freestyle"),
    ("portable_generator", "portable_generator", "promzona_plavni, airport, ruins, lis_forest_freestyle, oilrig"),
    ("utility_box_01", "utility_box_01", "airport, ruins, oilrig"),
    ("exterior_aircon_unit", "exterior_aircon_unit", "airport, ruins, oilrig, promzona_plavni"),
    ("modular_industrial_pipes_01", "modular_industrial_pipes_01", "promzona_plavni, oilrig"),
    ("industrial_storage_cart", "industrial_storage_cart", "oilrig, promzona_plavni"),
    ("steel_frame_shelves_01", "steel_frame_shelves_01", "promzona_plavni, ruins"),
    ("street_lamp_02", "street_lamp_02", "promzona_plavni, airport, ruins"),
    ("metal_trash_can", "metal_trash_can", "airport, ruins, promzona_plavni"),
    ("old_tyre", "old_tyre", "promzona_plavni, airport, ruins"),
    ("covered_car", "covered_car", "promzona_plavni, airport, ruins"),
    ("lifebuoy", "lifebuoy", "oilrig"),
    ("ocean_buoy", "ocean_buoy", "oilrig"),
    ("boulder_01", "boulder_01", "promzona_plavni, airport, lis_forest_freestyle"),
    ("rock_07", "rock_07", "promzona_plavni, airport, lis_forest_freestyle"),
    ("tree_stump_01", "tree_stump_01", "promzona_plavni, lis_forest_freestyle"),
]

TEXTURE_SETS = [
    ("container_side", "promzona_plavni, airport, ruins"),
    ("hangar_concrete_floor", "promzona_plavni, airport, ruins, lis_forest_freestyle, oilrig"),
    ("rusty_painted_metal", "promzona_plavni, airport, oilrig"),
    ("corrugated_iron_02", "promzona_plavni, ruins"),
    ("asphalt_04", "ruins, airport"),
    ("brown_mud_leaves_01", "lis_forest_freestyle, ruins"),
]


def fetch_json(url: str) -> dict:
    for attempt in range(4):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=45) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except Exception as exc:
            if attempt == 3:
                raise RuntimeError(f"Failed JSON {url}: {exc}") from exc
            time.sleep(1.2 * (attempt + 1))
    return {}


def download_file(url: str, dest: Path, min_bytes: int = 16) -> Path:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists() and dest.stat().st_size >= min_bytes:
        return dest
    for attempt in range(4):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=60) as resp:
                data = resp.read()
            if len(data) < min_bytes:
                raise RuntimeError(f"Downloaded too small ({len(data)} B) from {url}")
            tmp = dest.with_suffix(dest.suffix + ".part")
            tmp.write_bytes(data)
            tmp.replace(dest)
            return dest
        except Exception as exc:
            if attempt == 3:
                raise RuntimeError(f"Failed download {url}: {exc}") from exc
            time.sleep(1.5 * (attempt + 1))
    return dest


def save_resized_image(src: Path, dest: Path, max_dim: int = 1024, as_png: bool = False) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(src) as img:
        w, h = img.size
        if w > max_dim or h > max_dim:
            scale = min(max_dim / float(w), max_dim / float(h))
            nw = max(1, int(round(w * scale)))
            nh = max(1, int(round(h * scale)))
            img = img.resize((nw, nh), Image.Resampling.LANCZOS)
        if as_png:
            if img.mode not in ("RGBA", "L", "RGB"):
                img = img.convert("RGBA")
            img.save(dest, format="PNG", optimize=True)
        else:
            if img.mode != "RGB":
                img = img.convert("RGB")
            img.save(dest, format="JPEG", quality=88, optimize=True)


def extract_authors(info: dict) -> list[str]:
    authors = info.get("authors", {})
    if isinstance(authors, dict):
        return [str(k) for k in authors.keys()]
    if isinstance(authors, list):
        return [str(x) for x in authors]
    return ["Poly Haven Contributor"]


def fetch_model(asset_id: str, slug: str, maps_used: str) -> dict:
    info = fetch_json(f"https://api.polyhaven.com/info/{asset_id}")
    files = fetch_json(f"https://api.polyhaven.com/files/{asset_id}")
    gltf_block = files.get("gltf", {}).get("1k", {}).get("gltf", {})
    if not gltf_block or "url" not in gltf_block:
        raise RuntimeError(f"Missing 1k gltf for {asset_id}")

    model_dir = RAW_DIR / "models" / slug
    gltf_url = gltf_block["url"]
    gltf_name = Path(gltf_url.split("?")[0]).name
    gltf_dest = model_dir / gltf_name

    tasks = [(gltf_url, gltf_dest)]
    include = gltf_block.get("include", {})
    for rel_path, meta in include.items():
        inc_url = meta.get("url")
        if inc_url:
            tasks.append((inc_url, model_dir / rel_path))

    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        futs = [pool.submit(download_file, u, p) for u, p in tasks]
        for f in futs:
            f.result()

    return {
        "id": asset_id,
        "slug": slug,
        "name": info.get("name", asset_id),
        "authors": extract_authors(info),
        "url": f"https://polyhaven.com/a/{asset_id}",
        "license": "CC0 1.0 Universal",
        "local_path": f"res://Assets/cc0_props/{slug}.glb",
        "maps_used": maps_used,
    }


def pick_map_entry(files: dict, key_candidates: list[str], prefer_ext: tuple[str, ...]) -> tuple[str, str] | None:
    for k in key_candidates:
        block = files.get(k, {}).get("1k", {})
        if not isinstance(block, dict):
            continue
        for ext in prefer_ext:
            entry = block.get(ext)
            if isinstance(entry, dict) and "url" in entry:
                return entry["url"], ext
    return None


def fetch_texture_set(asset_id: str, maps_used: str) -> dict:
    info = fetch_json(f"https://api.polyhaven.com/info/{asset_id}")
    files = fetch_json(f"https://api.polyhaven.com/files/{asset_id}")

    raw_tex_dir = RAW_DIR / "textures" / asset_id
    out_dir = TEX_OUT_DIR / asset_id
    out_dir.mkdir(parents=True, exist_ok=True)

    wanted = {
        "diff": (["Diffuse", "diff", "albedo"], ("jpg", "png"), False),
        "nor_gl": (["nor_gl", "NormalGL"], ("jpg", "png"), False),
        "arm": (["arm", "ARM"], ("jpg", "png"), False),
    }
    saved_paths = []
    for suffix, (keys, exts, is_png) in wanted.items():
        found = pick_map_entry(files, keys, exts)
        if not found:
            raise RuntimeError(f"Missing {suffix} in texture set {asset_id}")
        url, ext = found
        raw_p = download_file(url, raw_tex_dir / f"{asset_id}_{suffix}.{ext}")
        out_ext = "png" if is_png else "jpg"
        out_p = out_dir / f"{asset_id}_{suffix}.{out_ext}"
        save_resized_image(raw_p, out_p, max_dim=1024, as_png=is_png)
        saved_paths.append(f"res://Assets/cc0_textures/{asset_id}/{out_p.name}")

    return {
        "id": asset_id,
        "name": info.get("name", asset_id),
        "authors": extract_authors(info),
        "url": f"https://polyhaven.com/a/{asset_id}",
        "license": "CC0 1.0 Universal",
        "local_path": f"res://Assets/cc0_textures/{asset_id}/",
        "files": saved_paths,
        "maps_used": maps_used,
    }


def fetch_foliage_maps() -> list[dict]:
    entries = []
    # 1. fir_tree_01 (NO .bin!)
    info_fir = fetch_json("https://api.polyhaven.com/info/fir_tree_01")
    files_fir = fetch_json("https://api.polyhaven.com/files/fir_tree_01")
    fir_raw = RAW_DIR / "textures" / "fir_tree_01"
    fir_out = TEX_OUT_DIR / "fir_tree_01"
    fir_specs = [
        ("twig_diff", ("png", "jpg"), True, "twig_diff.png"),
        ("twig_alpha", ("png", "jpg"), True, "twig_alpha.png"),
        ("twig_nor_gl", ("jpg", "png"), False, "twig_nor_gl.jpg"),
        ("twig_arm", ("jpg", "png"), False, "twig_arm.jpg"),
        ("bark_diff", ("jpg", "png"), False, "bark_diff.jpg"),
        ("bark_nor_gl", ("jpg", "png"), False, "bark_nor_gl.jpg"),
        ("bark_arm", ("jpg", "png"), False, "bark_arm.jpg"),
    ]
    fir_files = []
    for key, exts, is_png, out_name in fir_specs:
        found = pick_map_entry(files_fir, [key], exts)
        if not found:
            raise RuntimeError(f"Missing {key} for fir_tree_01")
        url, ext = found
        raw_p = download_file(url, fir_raw / f"{key}.{ext}")
        out_p = fir_out / out_name
        save_resized_image(raw_p, out_p, max_dim=1024, as_png=is_png)
        fir_files.append(f"res://Assets/cc0_textures/fir_tree_01/{out_name}")
    entries.append({
        "id": "fir_tree_01",
        "name": info_fir.get("name", "Fir Tree 01 (Foliage & Bark Maps)"),
        "authors": extract_authors(info_fir),
        "url": "https://polyhaven.com/a/fir_tree_01",
        "license": "CC0 1.0 Universal",
        "local_path": "res://Assets/cc0_textures/fir_tree_01/",
        "files": fir_files,
        "maps_used": "lis_forest_freestyle, promzona_plavni, airport",
    })

    # 2. tree_small_02 (NO .bin!)
    info_tree = fetch_json("https://api.polyhaven.com/info/tree_small_02")
    files_tree = fetch_json("https://api.polyhaven.com/files/tree_small_02")
    tree_raw = RAW_DIR / "textures" / "tree_small_02"
    tree_out = TEX_OUT_DIR / "tree_small_02"
    tree_specs = [
        ("leaves_diff", ("png", "jpg"), True, "leaves_diff.png"),
        ("leaves_alpha", ("png", "jpg"), True, "leaves_alpha.png"),
        ("leaves_nor_gl", ("jpg", "png"), False, "leaves_nor_gl.jpg"),
        ("leaves_arm", ("jpg", "png"), False, "leaves_arm.jpg"),
    ]
    tree_files = []
    for key, exts, is_png, out_name in tree_specs:
        found = pick_map_entry(files_tree, [key], exts)
        if not found:
            raise RuntimeError(f"Missing {key} for tree_small_02")
        url, ext = found
        raw_p = download_file(url, tree_raw / f"{key}.{ext}")
        out_p = tree_out / out_name
        save_resized_image(raw_p, out_p, max_dim=1024, as_png=is_png)
        tree_files.append(f"res://Assets/cc0_textures/tree_small_02/{out_name}")
    entries.append({
        "id": "tree_small_02",
        "name": info_tree.get("name", "Tree Small 02 (Leaf Maps)"),
        "authors": extract_authors(info_tree),
        "url": "https://polyhaven.com/a/tree_small_02",
        "license": "CC0 1.0 Universal",
        "local_path": "res://Assets/cc0_textures/tree_small_02/",
        "files": tree_files,
        "maps_used": "promzona_plavni, airport",
    })
    return entries


def fetch_sky() -> dict:
    asset_id = "kloofendal_48d_partly_cloudy_puresky"
    info = fetch_json(f"https://api.polyhaven.com/info/{asset_id}")
    files = fetch_json(f"https://api.polyhaven.com/files/{asset_id}")
    tm = files.get("tonemapped", {})
    url = tm.get("url")
    if not url:
        url = files.get("hdri", {}).get("2k", {}).get("hdr", {}).get("url")
    if not url:
        raise RuntimeError(f"Missing sky download for {asset_id}")
    raw_p = download_file(url, RAW_DIR / "sky" / Path(url.split("?")[0]).name)
    out_p = TEX_OUT_DIR / f"{asset_id}.jpg"
    out_p.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(raw_p) as img:
        w, h = img.size
        if w > 2048 or h > 1024:
            img = img.resize((2048, 1024), Image.Resampling.LANCZOS)
        if img.mode != "RGB":
            img = img.convert("RGB")
        img.save(out_p, format="JPEG", quality=90, optimize=True)
    return {
        "id": asset_id,
        "name": info.get("name", asset_id),
        "authors": extract_authors(info),
        "url": f"https://polyhaven.com/a/{asset_id}",
        "license": "CC0 1.0 Universal",
        "local_path": f"res://Assets/cc0_textures/{asset_id}.jpg",
        "maps_used": "airport, lis_forest_freestyle",
    }


def main() -> int:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    TEX_OUT_DIR.mkdir(parents=True, exist_ok=True)

    manifest = {
        "models": [],
        "textures": [],
        "procedural_cc0_derived": [
            {
                "id": "shipping_container_cc0",
                "name": "20ft ISO Corrugated Shipping Container (derived from container_side)",
                "authors": ["Sky Horizon Team", "Dimitrios Savva (container_side CC0)"],
                "url": "https://polyhaven.com/a/container_side",
                "license": "CC0 1.0 Universal",
                "local_path": "res://Assets/cc0_props/shipping_container_cc0.glb",
                "maps_used": "promzona_plavni, airport, ruins",
            }
        ],
    }

    print(f"[FETCH] Downloading {len(MODELS)} CC0 3D models...")
    for idx, (aid, slug, maps_used) in enumerate(MODELS, 1):
        print(f"  [{idx:02d}/{len(MODELS)}] model {aid} -> {slug}")
        manifest["models"].append(fetch_model(aid, slug, maps_used))

    print(f"[FETCH] Downloading {len(TEXTURE_SETS)} CC0 PBR texture sets...")
    for idx, (aid, maps_used) in enumerate(TEXTURE_SETS, 1):
        print(f"  [{idx:02d}/{len(TEXTURE_SETS)}] texture {aid}")
        manifest["textures"].append(fetch_texture_set(aid, maps_used))

    print("[FETCH] Downloading foliage CC0 maps (fir_tree_01, tree_small_02)...")
    manifest["textures"].extend(fetch_foliage_maps())

    print("[FETCH] Downloading sky panorama...")
    manifest["textures"].append(fetch_sky())

    MANIFEST_PATH.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(f"[FETCH] Done! Manifest saved to {MANIFEST_PATH}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
