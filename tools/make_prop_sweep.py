"""Build qa_prop_sweep.wav: idle -> motor7 in one continuous audition file.

Each stage keeps the peak level it has in the game, so the sweep demonstrates
both the RPM climb and the loudness gradient Motor.gd mixes with.

Usage: python tools/make_prop_sweep.py
"""

from __future__ import annotations

import os
import sys
import wave

import numpy as np

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASE = os.path.join(ROOT, "Assets", "Audio", "SFX", "Propellers", "looped")
NAMES = ["idle", "motor1", "motor2", "motor3", "motor4", "motor5", "motor6", "motor7"]


def read(path: str) -> tuple[np.ndarray, int]:
    with wave.open(path, "rb") as w:
        sr, ch, n = w.getframerate(), w.getnchannels(), w.getnframes()
        raw = w.readframes(n)
    x = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
    return x.reshape(-1, ch), sr


def main() -> None:
    chunks: list[np.ndarray] = []
    sr = 44100
    for name in NAMES:
        path = os.path.join(BASE, f"{name}_loop.wav")
        x, sr = read(path)
        # 1.6 s of each stage, faded at both ends so the splice is click-free
        n = min(len(x), int(1.6 * sr))
        seg = x[:n].copy()
        f = int(0.012 * sr)
        w = np.linspace(0.0, 1.0, f)[:, None] ** 2
        seg[:f] *= w
        seg[-f:] *= w[::-1]
        chunks.append(seg)
        chunks.append(np.zeros((int(0.12 * sr), x.shape[1])))
    out = np.concatenate(chunks, axis=0)
    path = os.path.join(ROOT, "qa_prop_sweep.wav")
    pcm = np.clip(out, -0.999, 0.999)
    with wave.open(path, "wb") as w:
        w.setnchannels(out.shape[1])
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(np.round(pcm * 32767.0).astype(np.int16).tobytes())
    print(f"[SWEEP] {path} {len(out)/sr:.1f}s")


if __name__ == "__main__":
    main()
