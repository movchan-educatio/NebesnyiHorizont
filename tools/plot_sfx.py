"""Render a spectrogram contact sheet for a set of WAVs.

Usage:
  python tools/plot_sfx.py out.png Assets/Audio/SFX/Combat/*.wav
  python tools/plot_sfx.py out.png --props
"""

from __future__ import annotations

import glob
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import soundfile as sf
from scipy import signal

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def load(path: str) -> tuple[np.ndarray, int]:
    x, sr = sf.read(path, always_2d=True, dtype="float64")
    return x.mean(axis=1), int(sr)


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args:
        print("usage: plot_sfx.py out.png file1.wav ... | --props")
        return
    out = args[0]
    paths: list[str] = []
    if "--props" in sys.argv:
        paths = sorted(glob.glob(os.path.join(ROOT, "Assets/Audio/SFX/Propellers/looped/*.wav")))
    else:
        for a in args[1:]:
            paths.extend(sorted(glob.glob(a if os.path.isabs(a) else os.path.join(ROOT, a))))
    if not paths:
        print("no files matched")
        return

    cols = 4
    rows = (len(paths) + cols - 1) // cols
    fig, axes = plt.subplots(rows, cols, figsize=(4.2 * cols, 2.5 * rows), facecolor="#0b1014")
    axes = np.atleast_1d(axes).ravel()
    for ax, p in zip(axes, paths):
        x, sr = load(p)
        ax.set_facecolor("#0b1014")
        if len(x) < 64:
            continue
        f, t, S = signal.spectrogram(x, sr, nperseg=min(2048, len(x)), noverlap=min(1536, len(x) // 2))
        ax.pcolormesh(t, f, 10 * np.log10(S + 1e-12), shading="auto", cmap="magma",
                      vmin=-120, vmax=-20)
        ax.set_ylim(0, min(12000, sr / 2))
        ax.set_title(os.path.basename(p), color="#c3d0d9", fontsize=8)
        ax.tick_params(colors="#5f7383", labelsize=6)
        for sp in ax.spines.values():
            sp.set_color("#22303a")
    for ax in axes[len(paths):]:
        ax.axis("off")
    fig.tight_layout()
    fig.savefig(out, dpi=110, facecolor=fig.get_facecolor())
    print(f"[PLOT] {out} files={len(paths)}")


if __name__ == "__main__":
    main()
