#!/usr/bin/env python3
"""Compare deterministic reference PNGs between --before and --after folders.

Reports dimension parity, mean absolute pixel diff (0..255), max pixel diff,
RMSE, % of pixels differing by more than 2/255, and a PASS/FAIL verdict.
Uses numpy when available, otherwise a pure-Pillow + struct fallback.
"""

import argparse
import json
import math
import os
import struct
import sys

try:
    import numpy as np
except ImportError:
    np = None

try:
    from PIL import Image, ImageChops
except ImportError:
    Image = None
    ImageChops = None


def parse_args(argv=None):
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--before", required=True, help="Baseline PNG directory")
    p.add_argument("--after", required=True, help="Candidate PNG directory")
    p.add_argument("--max-mean", type=float, default=2.0,
                   help="PASS threshold for mean absolute diff (0..255, default 2.0)")
    p.add_argument("--max-pct-gt2", type=float, default=1.0,
                   help="PASS threshold for %% pixels with channel diff > 2/255 (default 1.0)")
    p.add_argument("--json-out", default="", help="Optional path to write the JSON summary")
    return p.parse_args(argv)


def _png_names(folder):
    if not os.path.isdir(folder):
        return set()
    return {n for n in os.listdir(folder) if n.lower().endswith(".png")}


def _metrics_numpy(img_a, img_b):
    a = np.asarray(img_a, dtype=np.int16)
    b = np.asarray(img_b, dtype=np.int16)
    diff = np.abs(a - b)
    mean_abs = float(diff.mean())
    max_diff = int(diff.max()) if diff.size else 0
    rmse = float(math.sqrt(float(np.mean(diff.astype(np.float64) ** 2)))) if diff.size else 0.0
    pixel_diff = np.max(diff, axis=2)
    pct_gt2 = float(np.count_nonzero(pixel_diff > 2)) * 100.0 / float(pixel_diff.size) if pixel_diff.size else 0.0
    return mean_abs, max_diff, rmse, pct_gt2


def _metrics_struct(img_a, img_b):
    """Pure-Pillow + struct fallback, no numpy required."""
    diff = ImageChops.difference(img_a, img_b)
    width, height = diff.size
    pixel_count = width * height
    buf = diff.tobytes()
    total = 0
    total_sq = 0.0
    max_diff = 0
    over2 = 0
    for i in range(0, len(buf), 4):
        r, g, b, a = struct.unpack_from("BBBB", buf, i)
        m = r if r >= g else g
        if b > m:
            m = b
        if a > m:
            m = a
        total += r + g + b + a
        total_sq += r * r + g * g + b * b + a * a
        if m > max_diff:
            max_diff = m
        if m > 2:
            over2 += 1
    samples = float(len(buf))
    mean_abs = total / samples if samples else 0.0
    rmse = math.sqrt(total_sq / samples) if samples else 0.0
    pct_gt2 = over2 * 100.0 / float(pixel_count) if pixel_count else 0.0
    return mean_abs, max_diff, rmse, pct_gt2


def compare_pair(path_a, path_b):
    with Image.open(path_a) as raw_a, Image.open(path_b) as raw_b:
        w_a, h_a = raw_a.size
        w_b, h_b = raw_b.size
        if (w_a, h_a) != (w_b, h_b):
            return {
                "dimensions_match": False,
                "before_size": [w_a, h_a],
                "after_size": [w_b, h_b],
                "mean_abs_diff": None,
                "max_diff": None,
                "rmse": None,
                "pct_gt2": None,
            }
        img_a = raw_a.convert("RGBA")
        img_b = raw_b.convert("RGBA")
        if np is not None:
            mean_abs, max_diff, rmse, pct_gt2 = _metrics_numpy(img_a, img_b)
        else:
            mean_abs, max_diff, rmse, pct_gt2 = _metrics_struct(img_a, img_b)
    return {
        "dimensions_match": True,
        "before_size": [w_a, h_a],
        "after_size": [w_b, h_b],
        "mean_abs_diff": round(mean_abs, 4),
        "max_diff": max_diff,
        "rmse": round(rmse, 4),
        "pct_gt2": round(pct_gt2, 4),
    }


def main(argv=None):
    args = parse_args(argv)
    if Image is None:
        print("ERROR: Pillow is required (pip install pillow).", file=sys.stderr)
        return 2
    before_names = _png_names(args.before)
    after_names = _png_names(args.after)
    matched = sorted(before_names & after_names)
    only_before = sorted(before_names - after_names)
    only_after = sorted(after_names - before_names)

    rows = []
    for name in matched:
        try:
            m = compare_pair(os.path.join(args.before, name), os.path.join(args.after, name))
        except Exception as exc:
            m = {
                "dimensions_match": False,
                "error": str(exc),
                "mean_abs_diff": None,
                "max_diff": None,
                "rmse": None,
                "pct_gt2": None,
            }
        passed = bool(
            m["dimensions_match"]
            and m["mean_abs_diff"] is not None
            and m["mean_abs_diff"] <= args.max_mean
            and m["pct_gt2"] <= args.max_pct_gt2
        )
        rows.append({"name": name, "pass": passed, **m})

    header = "{:<32} {:>11} {:>10} {:>9} {:>9} {:>10} {:>6}".format(
        "IMAGE", "DIMS MATCH", "MEAN DIFF", "MAX DIFF", "RMSE", "% >2/255", "RESULT"
    )
    print(header)
    print("-" * len(header))
    for r in rows:
        dims = "yes" if r["dimensions_match"] else "NO"
        mean_s = "-" if r["mean_abs_diff"] is None else "{:.3f}".format(r["mean_abs_diff"])
        max_s = "-" if r["max_diff"] is None else "{}".format(r["max_diff"])
        rmse_s = "-" if r["rmse"] is None else "{:.3f}".format(r["rmse"])
        pct_s = "-" if r["pct_gt2"] is None else "{:.3f}".format(r["pct_gt2"])
        print("{:<32} {:>11} {:>10} {:>9} {:>9} {:>10} {:>6}".format(
            r["name"][:32], dims, mean_s, max_s, rmse_s, pct_s,
            "PASS" if r["pass"] else "FAIL"
        ))
    if not rows:
        print("(no matching PNG filenames)")

    summary = {
        "before": os.path.abspath(args.before),
        "after": os.path.abspath(args.after),
        "backend": "numpy" if np is not None else "struct/PIL",
        "threshold": {
            "max_mean_abs_diff": args.max_mean,
            "max_pct_pixels_gt2": args.max_pct_gt2,
        },
        "matched": len(rows),
        "passed": sum(1 for r in rows if r["pass"]),
        "failed": sum(1 for r in rows if not r["pass"]),
        "only_before": only_before,
        "only_after": only_after,
        "pass": len(rows) > 0 and all(r["pass"] for r in rows),
        "images": rows,
    }
    print()
    print(json.dumps(summary, indent=2, ensure_ascii=False))
    if args.json_out:
        with open(args.json_out, "w", encoding="utf-8") as f:
            json.dump(summary, f, indent=2, ensure_ascii=False)
            f.write("\n")
    return 0 if summary["pass"] else 1


if __name__ == "__main__":
    sys.exit(main())
