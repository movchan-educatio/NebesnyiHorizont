"""Fetch real quadcopter / rotor recordings from the Sonniss GDC bundles.

Resolves exact archive.org file names from metadata (folders contain en-dashes).
"""

from __future__ import annotations

import json
import os
import sys
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

CACHE = r"C:\Users\USER_UA\AppData\Local\Temp\opencode\gdc_cache"
os.makedirs(CACHE, exist_ok=True)

# (bundle identifier, folder substring (lowercase), file substring (lowercase))
WANT = [
    ("sonniss-gdc-2018-game-audio-bundle-normalized", "audio shade", "eh8s"),
    ("sonniss-gdc-2018-game-audio-bundle-normalized", "audio shade", "dkii"),
    ("sonniss-gdc-2018-game-audio-bundle-normalized", "audio shade", "fly by slow"),
    ("sonniss-gdc-2018-game-audio-bundle-normalized", "audio shade", "start idle take off"),
    ("sonniss-gdc-2016-game-audio-bundle-normalized", "shapingwaves", "coilmic"),
    ("sonniss-gdc-2026-game-audio-bundle-normalized", "toy quadcopter", "flying sustained"),
    ("sonniss-gdc-2020-game-audio-bundle-normalized", "pmsfx", "source_rotors_propeller"),
]

_meta_cache: dict[str, list] = {}


def meta(ident: str) -> list:
    if ident not in _meta_cache:
        m = json.load(urllib.request.urlopen(f"https://archive.org/metadata/{ident}", timeout=240))
        _meta_cache[ident] = m.get("files", [])
    return _meta_cache[ident]


def resolve(ident: str, folder: str, needle: str) -> str | None:
    for f in meta(ident):
        n = f["name"]
        if not n.lower().endswith(".wav"):
            continue
        if folder not in n.lower() or needle not in n.lower():
            continue
        return n
    return None


def fetch(job) -> None:
    ident, folder, needle = job
    name = resolve(ident, folder, needle)
    if not name:
        print(f"[MISS] {ident} :: {needle}", flush=True)
        return
    local = os.path.join(CACHE, name.split("/")[-1])
    if os.path.exists(local) and os.path.getsize(local) > 1024:
        print(f"[skip] {os.path.basename(local)}", flush=True)
        return
    url = f"https://archive.org/download/{ident}/" + urllib.parse.quote(name)
    tmp = local + ".part"
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=600) as r, open(tmp, "wb") as fh:
            while True:
                chunk = r.read(1 << 20)
                if not chunk:
                    break
                fh.write(chunk)
        os.replace(tmp, local)
        print(f"[ok] {os.path.getsize(local)/1e6:7.2f}MB {os.path.basename(local)}", flush=True)
    except Exception as exc:  # noqa: BLE001
        print(f"[FAIL] {needle}: {type(exc).__name__}: {exc}", flush=True)


with ThreadPoolExecutor(max_workers=4) as pool:
    list(pool.map(fetch, WANT))

got = sorted(f for f in os.listdir(CACHE) if f.lower().endswith(".wav"))
print(f"[ROTORS_DONE] cache_files={len(got)}")
