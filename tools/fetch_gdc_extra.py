"""Extra Sonniss sources: alarms, UI confirm, real wind, ratchet clicks."""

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

WANT = [
    ("gdc-2023-game-audio-bundle", "futuristic interface", "simple alarm medium"),
    ("gdc-2023-game-audio-bundle", "futuristic interface", "confirm access granted"),
    ("gdc-2023-game-audio-bundle", "wind and rain interior", "rooftop, soft"),
    ("gdc-2023-game-audio-bundle", "nuts and bolts", "ratchet clicking"),
    ("gdc-2023-game-audio-bundle", "ktm 250", "freestyle"),
    ("gdc-2023-game-audio-bundle", "pure nature ambiences", "campfire"),
    ("gdc-2023-game-audio-bundle", "fireworks", "display_multi"),
]

_meta: dict[str, list] = {}


def meta(ident: str) -> list:
    if ident not in _meta:
        m = json.load(urllib.request.urlopen(f"https://archive.org/metadata/{ident}", timeout=300))
        _meta[ident] = m.get("files", [])
    return _meta[ident]


def fetch(job) -> None:
    ident, folder, needle = job
    name = None
    for f in meta(ident):
        n = f["name"]
        if n.lower().endswith(".wav") and folder in n.lower() and needle in n.lower():
            name = n
            break
    if not name:
        print(f"[MISS] {needle}", flush=True)
        return
    local = os.path.join(CACHE, name.split("/")[-1])
    if os.path.exists(local) and os.path.getsize(local) > 1024:
        print(f"[skip] {os.path.basename(local)}", flush=True)
        return
    url = f"https://archive.org/download/{ident}/" + urllib.parse.quote(name)
    tmp = local + ".part"
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=900) as r, open(tmp, "wb") as fh:
            while True:
                chunk = r.read(1 << 20)
                if not chunk:
                    break
                fh.write(chunk)
        os.replace(tmp, local)
        print(f"[ok] {os.path.getsize(local)/1e6:7.2f}MB {os.path.basename(local)}", flush=True)
    except Exception as exc:  # noqa: BLE001
        print(f"[FAIL] {needle}: {type(exc).__name__}: {exc}", flush=True)


with ThreadPoolExecutor(max_workers=5) as pool:
    list(pool.map(fetch, WANT))

print("[EXTRA_DONE]", flush=True)
