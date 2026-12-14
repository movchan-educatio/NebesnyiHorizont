"""Pull the specific Sonniss GDC 2023 recordings we need (parallel, resumable).

Source archive: https://archive.org/details/gdc-2023-game-audio-bundle
License: Sonniss GDC bundle - royalty free, commercial use, no attribution.
Files land in %TEMP%/opencode/gdc_cache/.
"""

from __future__ import annotations

import json
import os
import sys
import threading
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

IDENT = "gdc-2023-game-audio-bundle"
BASE = "Sonniss.com - GDC 2023 - Game Audio Bundle/"
CACHE = r"C:\Users\USER_UA\AppData\Local\Temp\opencode\gdc_cache"
INDEX = r"C:\Users\USER_UA\AppData\Local\Temp\opencode\gdc_index.json"

WANT = [
    # explosions / impacts
    "BluezoneCorp - Detonation - Explosion/Bluezone_BC0277_explosion_urban_004_02.wav",
    "BluezoneCorp - Detonation - Explosion/Bluezone_BC0277_explosion_mortar_002_01.wav",
    "344 Audio - Epic Impacts Vol. 1/Impact 038.wav",
    "344 Audio - Epic Impacts Vol. 1/Impact 045.wav",
    "344 Audio - Epic Impacts Vol. 1/Impact 021.wav",
    "344 Audio - Epic Impacts Vol. 1/Impact 059.wav",
    # guns
    "Pole Position Production - Glock 17/Glock 17 - FIRING - Take 1 - 20m In Front - AB - MKH8020.wav",
    "Pole Position Production - The Black Powder Guns Library/Rifled Flintlock Pistol M1820 - FIRING - Close - MS Decoded - VP88.wav",
    "Gladestock Studios - Naval Warfare/GS broadside 001.wav",
    "Gladestock Studios - Naval Warfare/GS cannonball impact 005.wav",
    "BluezoneCorp - Detonation - Explosion/Bluezone_BC0277_weapon_smoke_grenade_launcher_003.wav",
    "BluezoneCorp - Detonation - Explosion/Bluezone_BC0277_cartridge_case_handling_018.wav",
    # engines / tracks
    "Pole Position Production - Strv 121 - Leopard 2A4 1989/Strv 121 - t9 - ONBRD - FAST - Drive Various - EXHAUST - Center - DPA4062.wav",
    "Dramatic Cat - Mercedes-Benz Unimog - 437. U2450 4x4/VEHTruck_Unimog ONBOARD Steady 2400 rpm EXHAUST_DRCA_UNIM_MKH8040.wav",
    "InspectorJ - Essentials 04 Chains/CHAINMvmt_InsJ_Chains_Metal_Movement_Distant_Moderate_02-01.wav",
    "Justsoundeffects - Metal Movements/METLMvmt_Metal Rattle 11_JSE_MM_Mono.wav",
    # weather / fire
    "InspectorJ - Essentials 06 Rain/RAINVege_InsJ_Ambience_Rain_Moderate_02_LOOP.wav",
    "InspectorJ - Essentials 01 Thunder/THUN_InsJ_Thunder_Very-Close_Rain_03.wav",
    "InspectorJ - Essentials 03 Fireworks/FRWKComr_InsJ_Fireworks_Multi_Close_01-04-Crackle.wav",
    # UI
    "344 Audio - Organic User Interface/UIMisc_User Interface Vocalisation, Robotic, Futuristic,_344 Audio_Organic User Interface_12.wav",
    "344 Audio - Organic User Interface/UIMisc_User Interface Vocalisation, Robotic, Futuristic,_344 Audio_Organic User Interface_16.wav",
    "344 Audio - Organic User Interface/UIMisc_User Interface Vocalisation, Robotic, Futuristic,_344 Audio_Organic User Interface_33.wav",
    "Shapeforms Audio - Future UI/FUI Ease Into Position.wav",
    "Shapeforms Audio - Future UI/FUI Navigation Swipe-2.wav",
    "Shapeforms Audio - Future UI/FUI Hologram Ping Tone Echoed-2.wav",
    "Shapeforms Audio - Future UI/Short Rising Flutter.wav",
    "CB Sound Design - Essential Sounds Vol.01 Coins/handling_coins_7.wav",
    "CB Sound Design - Essential Sounds Vol.01 Coins/many_coins_12.wav",
    "CB Sound Design - Whoosh And Push/W_a_P_Sci_Fi_Hit_3.wav",
    "CB Sound Design - Whoosh And Push/W_a_P_Epic_Whoosh_8.wav",
    # debris / metal hits
    "Eneas Mentzel - Debris & Rubble/DESTRCrsh_Smashing a ceramics tile on concrete  exterior_Eneas Mentzel_Debris & Rubble_04.wav",
    "Sound Design Tiedemann - Metal Gears Cast Iron/outer_cogwheel_single_hammer_impacts_NTG2 + C417_12.wav",
    "Sound Design Tiedemann - Metal Gears Cast Iron/outer_cogwheel_multiple_hammer_impacts_double-pull downs_AMK_ C417_07.wav",
    # EW static
    "Rogue Waves - Glitch Grains/UIGlitch_Radio Static-LW Radio Static_RogueWaves_GlitchGrains_11.wav",
    # drone textures
    "BluezoneCorp - Combat Drone/Bluezone_BC0288_combat_drone_texture_scan_001_03.wav",
]

_lock = threading.Lock()
_done = 0
_failed: list[str] = []


def fetch(rel: str) -> None:
    global _done
    name = BASE + rel
    local = os.path.join(CACHE, name.split("/")[-1])
    if os.path.exists(local) and os.path.getsize(local) > 1024:
        with _lock:
            _done += 1
        print(f"[skip] {os.path.basename(local)}", flush=True)
        return
    url = f"https://archive.org/download/{IDENT}/" + urllib.parse.quote(name)
    tmp = local + ".part"
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=300) as r, open(tmp, "wb") as f:
            while True:
                chunk = r.read(1 << 20)
                if not chunk:
                    break
                f.write(chunk)
        os.replace(tmp, local)
        with _lock:
            _done += 1
            print(f"[{_done:02d}/{len(WANT)}] {os.path.getsize(local)/1e6:6.2f}MB {os.path.basename(local)}", flush=True)
    except Exception as exc:  # noqa: BLE001
        with _lock:
            _failed.append(rel)
            print(f"[FAIL] {rel}: {type(exc).__name__}: {exc}", flush=True)


def main() -> None:
    os.makedirs(CACHE, exist_ok=True)
    t0 = time.time()
    with ThreadPoolExecutor(max_workers=6) as pool:
        list(pool.map(fetch, WANT))
    got = [f for f in os.listdir(CACHE) if f.lower().endswith(".wav")]
    total = sum(os.path.getsize(os.path.join(CACHE, f)) for f in got)
    print(f"[DL_DONE] files={len(got)} bytes={total/1e6:.1f}MB elapsed={time.time()-t0:.0f}s failed={len(_failed)}", flush=True)
    if _failed:
        print("[DL_FAILED]", json.dumps(_failed, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()
