"""Verify every rewritten SFX against the original contract manifest.

Checks, per file: sample rate, channel count, exact frame count, peak amplitude.
Also reports which protected files (radio, menu theme) are still byte-identical.

Usage: python tools/verify_audio_contract.py
Exit code 0 when everything matches.
"""

from __future__ import annotations

import hashlib
import json
import os
import sys
import wave

import numpy as np

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AUDIO = os.path.join(ROOT, "Assets", "Audio")
MANIFEST = r"C:\Users\USER_UA\AppData\Local\Temp\opencode\audio_backup_pre_premium\backup_manifest.json"

PROTECTED = ("radio/", "menu_theme")


def read_wav(path: str) -> tuple[int, int, int, np.ndarray]:
    with wave.open(path, "rb") as w:
        sr, ch, n, sw = w.getframerate(), w.getnchannels(), w.getnframes(), w.getsampwidth()
        raw = w.readframes(n)
    if sw != 2:
        raise ValueError(f"{path}: expected 16-bit, got {sw * 8}-bit")
    x = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
    return sr, ch, n, x


def main() -> int:
    raw = json.load(open(MANIFEST, encoding="utf-8"))
    man: dict[str, dict] = {}
    for k, v in raw.items():
        key = k.replace("\\", "/")
        rel = key.split("Assets/Audio/", 1)[1]
        man[rel] = v

    checked = bad = protected = protected_bad = 0
    for rel, ref in sorted(man.items()):
        path = os.path.join(AUDIO, rel.replace("/", os.sep))
        is_protected = any(rel.startswith(p) or p in rel for p in PROTECTED)
        if not os.path.exists(path):
            print(f"MISSING  {rel}")
            bad += 1
            continue
        if is_protected:
            protected += 1
            sha = hashlib.sha256(open(path, "rb").read()).hexdigest()
            if sha != ref["sha256"]:
                print(f"CHANGED  {rel}  (protected file must stay identical)")
                protected_bad += 1
            continue
        sr, ch, frames, x = read_wav(path)
        peak = float(np.max(np.abs(x))) if x.size else 0.0
        problems = []
        if sr != ref["sr"]:
            problems.append(f"sr {sr}!={ref['sr']}")
        if ch != ref["ch"]:
            problems.append(f"ch {ch}!={ref['ch']}")
        if frames != ref["frames"]:
            problems.append(f"frames {frames}!={ref['frames']}")
        if abs(peak - ref["peak"]) > 0.012:
            problems.append(f"peak {peak:.3f}!={ref['peak']:.3f}")
        checked += 1
        if problems:
            bad += 1
            print(f"BAD      {rel}: {', '.join(problems)}")

    rms = 0.0
    print(f"\nSFX checked={checked} problems={bad} | protected={protected} changed={protected_bad}")
    print("[VERIFY_OK]" if bad == 0 and protected_bad == 0 else "[VERIFY_FAIL]")
    return 0 if bad == 0 and protected_bad == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
