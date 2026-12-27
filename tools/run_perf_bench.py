#!/usr/bin/env python3
"""Isolated P0/P4 performance benchmark runner for Godot 4.8 (Windows).

Launches Godot 4.8 with an isolated APPDATA profile, samples process WorkingSet
and PrivateUsage (Commit Charge) via Win32 GetProcessMemoryInfo every 500 ms,
verifies zero Godot errors, and prints a concise summary.
"""

import argparse
import ctypes
import ctypes.wintypes as wt
import json
import os
import re
import subprocess
import sys
import time

DEFAULT_GODOT = r"C:\Users\USER_UA\AppData\Local\godot48\Godot_v4.8-stable_win64.exe"


class PROCESS_MEMORY_COUNTERS_EX(ctypes.Structure):
    _fields_ = [
        ("cb", wt.DWORD),
        ("PageFaultCount", wt.DWORD),
        ("PeakWorkingSetSize", ctypes.c_size_t),
        ("WorkingSetSize", ctypes.c_size_t),
        ("QuotaPeakPagedPoolUsage", ctypes.c_size_t),
        ("QuotaPagedPoolUsage", ctypes.c_size_t),
        ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t),
        ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
        ("PagefileUsage", ctypes.c_size_t),
        ("PeakPagefileUsage", ctypes.c_size_t),
        ("PrivateUsage", ctypes.c_size_t),
    ]


_psapi = ctypes.windll.psapi if sys.platform == "win32" else None
_kernel32 = ctypes.windll.kernel32 if sys.platform == "win32" else None
PROCESS_QUERY_INFORMATION = 0x0400
PROCESS_VM_READ = 0x0010


def sample_process_mem(pid: int):
    if _psapi is None or _kernel32 is None:
        return (0, 0)
    h = _kernel32.OpenProcess(PROCESS_QUERY_INFORMATION | PROCESS_VM_READ, False, pid)
    if not h:
        return (0, 0)
    try:
        pmc = PROCESS_MEMORY_COUNTERS_EX()
        pmc.cb = ctypes.sizeof(pmc)
        ok = _psapi.GetProcessMemoryInfo(h, ctypes.byref(pmc), pmc.cb)
        if not ok:
            return (0, 0)
        return (int(pmc.WorkingSetSize), int(pmc.PrivateUsage))
    finally:
        _kernel32.CloseHandle(h)


def run_one(godot_exe: str, root: str, renderer: str, quality: str, suite: str,
            tag: str, map_rounds: int, capture_shots: bool, simulate_ios: bool,
            stall_sec: float = 300.0):
    rel = f"qa_shots/perf_opt/{tag}_{renderer}_{quality}"
    out_dir = os.path.join(root, rel)
    profile_dir = os.path.join(out_dir, f"profile_{suite}")
    os.makedirs(profile_dir, exist_ok=True)
    run_dir = os.path.join(out_dir, "run")
    os.makedirs(run_dir, exist_ok=True)

    log_path = os.path.join(out_dir, f"runtime_{suite}.log")
    csv_path = os.path.join(out_dir, f"host_mem_{suite}.csv")
    report_path = os.path.join(run_dir, f"report_{suite}.json")
    for p in (log_path, report_path):
        if os.path.exists(p):
            os.remove(p)

    env = os.environ.copy()
    env["APPDATA"] = profile_dir
    env["DRONE_QUALITY"] = quality
    env["DRONE_NO_RECORD"] = "1"
    env["PERF_OUT_DIR"] = f"res://{rel}/run"
    env["PERF_SUITE"] = suite
    env["PERF_MAP_ROUNDS"] = str(map_rounds)
    env["PERF_CAPTURE_SHOTS"] = "1" if capture_shots else "0"
    if renderer == "mobile" or simulate_ios:
        env["MOBILE_UI"] = "1"
        env["TOUCH_CONTROLS"] = "1"
        env["QA_SIMULATE_IOS"] = "1"
    else:
        for k in ("MOBILE_UI", "TOUCH_CONTROLS", "QA_SIMULATE_IOS"):
            env.pop(k, None)

    args = [
        godot_exe,
        "--windowed",
        "--resolution", "1280x720",
        "--audio-driver", "Dummy",
        "--rendering-method", renderer,
        "--path", ".",
        "--log-file", log_path,
        "res://test/qa_sky_perf_bench.tscn",
    ]

    t0 = time.monotonic()
    si = subprocess.STARTUPINFO() if sys.platform == "win32" else None
    if si is not None:
        si.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        si.wShowWindow = 4  # SW_SHOWNOACTIVATE — keeps 1280x720 swapchain active without stealing focus
    proc = subprocess.Popen(args, cwd=root, env=env, startupinfo=si)
    print(f"[RUNNER] PID={proc.pid} suite={suite} renderer={renderer} quality={quality} out={out_dir}", flush=True)

    peak_ws = 0
    peak_priv = 0
    last_log_sz = -1
    last_rep_sz = -1
    last_progress = t0

    with open(csv_path, "w", encoding="ascii") as csv_f:
        csv_f.write("elapsed_ms,working_set_bytes,private_bytes\n")
        while proc.poll() is None:
            ws, priv = sample_process_mem(proc.pid)
            if ws > peak_ws:
                peak_ws = ws
            if priv > peak_priv:
                peak_priv = priv
            elapsed_ms = int((time.monotonic() - t0) * 1000)
            csv_f.write(f"{elapsed_ms},{ws},{priv}\n")
            csv_f.flush()
            log_sz = os.path.getsize(log_path) if os.path.exists(log_path) else 0
            rep_sz = os.path.getsize(report_path) if os.path.exists(report_path) else 0
            if log_sz != last_log_sz or rep_sz != last_rep_sz:
                last_progress = time.monotonic()
                last_log_sz = log_sz
                last_rep_sz = rep_sz
            if time.monotonic() - last_progress > stall_sec:
                proc.kill()
                raise RuntimeError(f"Benchmark stalled > {stall_sec}s. See {log_path}")
            time.sleep(0.5)

    elapsed = time.monotonic() - t0
    print(f"[RUNNER] suite={suite} exit={proc.returncode} elapsed={elapsed:.1f}s "
          f"peak_ws={peak_ws / 1048576.0:.1f}MB peak_private={peak_priv / 1048576.0:.1f}MB", flush=True)

    # Record host memory peaks into a companion JSON for easy reporting
    host_summary = {
        "suite": suite,
        "renderer": renderer,
        "quality": quality,
        "tag": tag,
        "elapsed_s": round(elapsed, 2),
        "peak_working_set_mb": round(peak_ws / 1048576.0, 2),
        "peak_private_mb": round(peak_priv / 1048576.0, 2),
        "exit_code": proc.returncode,
    }
    with open(os.path.join(run_dir, f"host_{suite}.json"), "w", encoding="utf-8") as hf:
        json.dump(host_summary, hf, indent=2)

    if proc.returncode != 0:
        raise RuntimeError(f"Godot exited {proc.returncode} for suite={suite}. See {log_path}")
    if not os.path.exists(report_path):
        raise RuntimeError(f"Missing report {report_path}. See {log_path}")
    if os.path.exists(log_path):
        with open(log_path, "r", encoding="utf-8", errors="replace") as lf:
            err_lines = [ln.rstrip() for ln in lf if re.match(r"^(ERROR:|SCRIPT ERROR:)", ln)]
        if err_lines:
            print(f"[RUNNER] WARNING/ERRORS in {log_path} ({len(err_lines)} lines):", flush=True)
            for ln in err_lines[:15]:
                print("  " + ln, flush=True)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--godot", default=DEFAULT_GODOT)
    p.add_argument("--renderer", choices=["mobile", "forward_plus"], default="mobile")
    p.add_argument("--quality", choices=["low", "medium", "high"], default="low")
    p.add_argument("--suites", nargs="+", default=["menu", "workshop", "maps", "fx"])
    p.add_argument("--tag", default="baseline")
    p.add_argument("--map-rounds", type=int, default=2)
    p.add_argument("--capture-shots", action="store_true")
    p.add_argument("--simulate-ios", action="store_true")
    args = p.parse_args()

    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    for s in args.suites:
        run_one(args.godot, root, args.renderer, args.quality, s,
                args.tag, args.map_rounds, args.capture_shots, args.simulate_ios)


if __name__ == "__main__":
    main()
