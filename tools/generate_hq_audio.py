"""Generate high-quality 44.1 kHz 16-bit PCM WAV assets and repair loop seams.

Repairs click/seam discontinuities in existing propeller loops, explosions, and
English radio clips, then synthesizes a layered 44.1 kHz SFX library under
Assets/Audio/SFX/ for UI, drone, weapons, combat, vehicles, weather, and race.
"""

from __future__ import annotations

import os
import wave
import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFX_DIR = os.path.join(ROOT, "Assets", "Audio", "SFX")
RNG = np.random.default_rng(20261206)


def _butter_bp(x: np.ndarray, lo: float, hi: float, order: int = 3, sr: int = SR) -> np.ndarray:
    nyq = 0.5 * sr
    sos = signal.butter(order, [max(10.0, lo) / nyq, min(nyq * 0.96, hi) / nyq], btype="band", output="sos")
    return signal.sosfiltfilt(sos, x) if x.size > 32 else x


def _butter_lp(x: np.ndarray, cutoff: float, order: int = 3, sr: int = SR) -> np.ndarray:
    nyq = 0.5 * sr
    sos = signal.butter(order, min(nyq * 0.96, max(15.0, cutoff)) / nyq, btype="low", output="sos")
    return signal.sosfiltfilt(sos, x) if x.size > 32 else x


def _butter_hp(x: np.ndarray, cutoff: float, order: int = 2, sr: int = SR) -> np.ndarray:
    nyq = 0.5 * sr
    sos = signal.butter(order, max(10.0, min(nyq * 0.9, cutoff)) / nyq, btype="high", output="sos")
    return signal.sosfiltfilt(sos, x) if x.size > 32 else x


def _pink_noise(n: int) -> np.ndarray:
    white = RNG.standard_normal(n + 256)
    b = [0.049922035, -0.095993537, 0.050612699, -0.004408786]
    a = [1.0, -2.494956002, 2.017265875, -0.522189400]
    pink = signal.lfilter(b, a, white)[256:]
    pink -= np.mean(pink)
    std = np.std(pink)
    return pink / (std + 1e-9)


def _equal_power_loop(x: np.ndarray, cf_sec: float = 0.045, sr: int = SR) -> np.ndarray:
    x = np.asarray(x, dtype=np.float64)
    if x.ndim == 1:
        x = x - np.mean(x)
    else:
        x = x - np.mean(x, axis=0, keepdims=True)
    cf = min(int(cf_sec * sr), x.shape[0] // 4)
    if cf < 32:
        return x
    theta = np.linspace(0.0, np.pi * 0.5, cf, endpoint=False)
    fade_in = np.sin(theta)
    fade_out = np.cos(theta)
    if x.ndim == 2:
        fade_in = fade_in[:, None]
        fade_out = fade_out[:, None]
    head = x[:cf] * fade_in + x[-cf:] * fade_out
    out = np.concatenate([head, x[cf:-cf]], axis=0)
    return out


def _apply_edge_fades(x: np.ndarray, fade_in_ms: float = 3.0, fade_out_ms: float = 8.0, sr: int = SR) -> np.ndarray:
    x = np.array(x, dtype=np.float64, copy=True)
    fi = min(int(fade_in_ms * 0.001 * sr), x.shape[0] // 4)
    fo = min(int(fade_out_ms * 0.001 * sr), x.shape[0] // 4)
    if fi > 0:
        w = np.linspace(0.0, 1.0, fi)
        x[:fi] *= w[:, None] if x.ndim == 2 else w
    if fo > 0:
        w = np.linspace(1.0, 0.0, fo)
        x[-fo:] *= w[:, None] if x.ndim == 2 else w
    return x


def _save_wav(path: str, samples: np.ndarray, sr: int = SR, peak_target: float | None = 0.88) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    arr = np.asarray(samples, dtype=np.float64)
    if peak_target is not None:
        arr = arr - np.mean(arr, axis=0, keepdims=True)
        pk = float(np.max(np.abs(arr)))
        if pk > 1e-8:
            arr = arr * (peak_target / pk)
    arr = np.clip(arr, -0.95, 0.95)
    pcm = np.round(arr * 32767.0).astype(np.int16)
    ch = 1 if pcm.ndim == 1 else pcm.shape[1]
    with wave.open(path, "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())


def _load_wav(path: str) -> tuple[np.ndarray, int]:
    with wave.open(path, "rb") as w:
        ch = w.getnchannels()
        sr = w.getframerate()
        sw = w.getsampwidth()
        raw = w.readframes(w.getnframes())
    if sw != 2:
        raise ValueError(f"Unsupported sample width {sw} in {path}")
    arr = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
    if ch > 1:
        arr = arr.reshape(-1, ch)
    return arr, sr


# ------------------------------------------------------------------ repairs

def repair_existing_assets() -> list[str]:
    repaired: list[str] = []
    prop_dir = os.path.join(SFX_DIR, "Propellers", "looped")
    for name in ["idle_loop.wav"] + [f"motor{i}_loop.wav" for i in range(1, 8)]:
        p = os.path.join(prop_dir, name)
        if not os.path.exists(p):
            continue
        arr, sr = _load_wav(p)
        fixed = _equal_power_loop(arr, cf_sec=0.045, sr=sr)
        # Preserve original dynamic balance (~ -3 dB peak ceiling)
        pk = float(np.max(np.abs(fixed)))
        target = min(pk, 0.71) if pk > 0.71 else pk
        _save_wav(p, fixed, sr=sr, peak_target=target if pk > 1e-6 else None)
        repaired.append(p)

    # One-shots with hard initial PCM steps
    for rel in [
        os.path.join("Combat", "explosion_main.wav"),
        os.path.join("Combat", "explosion_heavy.wav"),
        os.path.join("Combat", "target_hit.wav"),
        os.path.join("Combat", "target_kill.wav"),
    ]:
        p = os.path.join(SFX_DIR, rel)
        if not os.path.exists(p):
            continue
        arr, sr = _load_wav(p)
        if float(np.max(np.abs(arr[0]))) > 0.004 or float(np.max(np.abs(arr[-1]))) > 0.004:
            arr = _apply_edge_fades(arr, fade_in_ms=3.5, fade_out_ms=10.0, sr=sr)
            _save_wav(p, arr, sr=sr, peak_target=min(float(np.max(np.abs(arr))), 0.90))
            repaired.append(p)

    # Radio English clips with hard start/end clicks
    radio_dir = os.path.join(ROOT, "Assets", "Audio", "radio")
    if os.path.isdir(radio_dir):
        for fn in sorted(os.listdir(radio_dir)):
            if not fn.endswith(".wav"):
                continue
            p = os.path.join(radio_dir, fn)
            arr, sr = _load_wav(p)
            if float(np.max(np.abs(arr[0]))) > 0.004 or float(np.max(np.abs(arr[-1]))) > 0.004:
                arr = _apply_edge_fades(arr, fade_in_ms=4.0, fade_out_ms=12.0, sr=sr)
                _save_wav(p, arr, sr=sr, peak_target=min(float(np.max(np.abs(arr))), 0.90))
                repaired.append(p)

    # Menu click & menu theme end-click
    mt = os.path.join(ROOT, "Assets", "Audio", "menu_theme.wav")
    if os.path.exists(mt):
        arr, sr = _load_wav(mt)
        if float(np.max(np.abs(arr[-1]))) > 0.005:
            arr = _apply_edge_fades(arr, fade_in_ms=2.0, fade_out_ms=40.0, sr=sr)
            _save_wav(mt, arr, sr=sr, peak_target=float(np.max(np.abs(arr))))
            repaired.append(mt)
    return repaired


# ------------------------------------------------------------------ synth helpers

def _t(dur: float) -> np.ndarray:
    return np.linspace(0.0, dur, int(dur * SR), endpoint=False)


def _tone(freqs_and_amps: list[tuple[float, float]], t: np.ndarray) -> np.ndarray:
    out = np.zeros_like(t)
    for f, a in freqs_and_amps:
        out += np.sin(2.0 * np.pi * f * t) * a
    return out


# ------------------------------------------------------------------ SFX packs

def gen_ui_pack() -> list[str]:
    d = os.path.join(SFX_DIR, "UI")
    paths: list[str] = []

    # Tactile microswitch click (0.045 s)
    t = _t(0.045)
    body = _tone([(1650, 0.5), (3400, 0.25)], t) * np.exp(-t * 150.0)
    thump = _tone([(240, 0.6)], t) * np.exp(-t * 95.0)
    tick = _butter_bp(RNG.standard_normal(t.size), 1400, 6200) * np.exp(-t * 190.0) * 0.4
    p = os.path.join(d, "ui_click.wav")
    _save_wav(p, _apply_edge_fades(body + thump + tick, 0.5, 4.0), peak_target=0.72)
    paths.append(p)

    # Subtle damped hover tick (0.028 s)
    t = _t(0.028)
    s = (_tone([(1250, 0.4)], t) + _butter_bp(RNG.standard_normal(t.size), 900, 3400) * 0.25) * np.exp(-t * 210.0)
    p = os.path.join(d, "ui_hover.wav")
    _save_wav(p, _apply_edge_fades(s, 0.5, 3.0), peak_target=0.45)
    paths.append(p)

    # Toggle ON (ascending clean switch chirp)
    t = _t(0.085)
    f = 620.0 + 480.0 * (t / 0.085)
    s = np.sin(2.0 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 36.0) * 0.6
    s += _butter_bp(RNG.standard_normal(t.size), 1800, 4800) * np.exp(-t * 160.0) * 0.25
    p = os.path.join(d, "ui_toggle_on.wav")
    _save_wav(p, _apply_edge_fades(s, 1.0, 5.0), peak_target=0.68)
    paths.append(p)

    # Toggle OFF
    t = _t(0.085)
    f = 960.0 - 420.0 * (t / 0.085)
    s = np.sin(2.0 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 40.0) * 0.55
    s += _butter_lp(RNG.standard_normal(t.size), 1200) * np.exp(-t * 150.0) * 0.2
    p = os.path.join(d, "ui_toggle_off.wav")
    _save_wav(p, _apply_edge_fades(s, 1.0, 5.0), peak_target=0.62)
    paths.append(p)

    # Back button
    t = _t(0.075)
    f = 420.0 - 190.0 * (t / 0.075)
    s = np.sin(2.0 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 48.0) * 0.65
    p = os.path.join(d, "ui_back.wav")
    _save_wav(p, _apply_edge_fades(s, 1.0, 5.0), peak_target=0.62)
    paths.append(p)

    # Confirm chime (0.24 s crisp dual note)
    t = _t(0.24)
    n1 = _tone([(880, 0.55), (1760, 0.16)], t) * np.exp(-t * 20.0)
    t2 = np.maximum(t - 0.075, 0.0)
    n2 = np.where(t >= 0.075, _tone([(1318.5, 0.6), (2637, 0.16)], t2) * np.exp(-t2 * 16.0), 0.0)
    p = os.path.join(d, "ui_confirm.wav")
    _save_wav(p, _apply_edge_fades(n1 + n2, 1.5, 10.0), peak_target=0.72)
    paths.append(p)

    # Error buzz-thud
    t = _t(0.18)
    s = (_tone([(185, 0.6), (277, 0.35), (370, 0.18)], t) * np.exp(-t * 16.0))
    p = os.path.join(d, "ui_error.wav")
    _save_wav(p, _apply_edge_fades(s, 1.5, 8.0), peak_target=0.68)
    paths.append(p)
    return paths


def gen_drone_pack() -> list[str]:
    d = os.path.join(SFX_DIR, "Drone")
    paths: list[str] = []

    # BLHeli_S 5-tone ESC arm startup chime (stator coil harmonic texture + magnetic tick)
    t = _t(0.72)
    notes = [(0.00, 0.08, 1046.5), (0.085, 0.165, 1174.7), (0.17, 0.25, 1318.5), (0.31, 0.42, 784.0), (0.43, 0.64, 1568.0)]
    sig = np.zeros_like(t)
    for t0, t1, freq in notes:
        mask = (t >= t0) & (t < t1)
        lt = np.maximum(t - t0, 0.0)
        env = (1.0 - np.exp(-lt * 320.0)) * np.exp(-lt * (18.0 if t1 - t0 < 0.15 else 9.5))
        tone = np.sin(2.0 * np.pi * freq * lt) * 0.65 + np.sin(2.0 * np.pi * freq * 2.0 * lt) * 0.22 + np.sin(2.0 * np.pi * freq * 3.0 * lt) * 0.10
        sig += np.where(mask, tone * env, 0.0)
    p = os.path.join(d, "esc_arm.wav")
    _save_wav(p, _apply_edge_fades(sig, 1.0, 12.0), peak_target=0.78)
    paths.append(p)

    # ESC disarm descending 2-tone
    t = _t(0.38)
    sig = np.zeros_like(t)
    for t0, t1, freq in [(0.0, 0.14, 1318.5), (0.15, 0.35, 880.0)]:
        mask = (t >= t0) & (t < t1)
        lt = np.maximum(t - t0, 0.0)
        env = (1.0 - np.exp(-lt * 260.0)) * np.exp(-lt * 13.0)
        tone = np.sin(2.0 * np.pi * freq * lt) * 0.7 + np.sin(2.0 * np.pi * freq * 2.0 * lt) * 0.18
        sig += np.where(mask, tone * env, 0.0)
    p = os.path.join(d, "esc_disarm.wav")
    _save_wav(p, _apply_edge_fades(sig, 1.0, 10.0), peak_target=0.72)
    paths.append(p)

    # Flight mode switch
    t = _t(0.11)
    s = (_tone([(1480, 0.55), (2960, 0.2)], t) * np.exp(-t * 42.0))
    t2 = np.maximum(t - 0.04, 0.0)
    s += np.where(t >= 0.04, _tone([(1975, 0.55)], t2) * np.exp(-t2 * 42.0), 0.0)
    p = os.path.join(d, "mode_switch.wav")
    _save_wav(p, _apply_edge_fades(s, 0.8, 6.0), peak_target=0.68)
    paths.append(p)

    # VTX Camera mode switch (crisp relay + digital blip)
    t = _t(0.14)
    relay = _butter_bp(RNG.standard_normal(t.size), 700, 4800) * np.exp(-t * 140.0) * 0.5
    blip = _tone([(1680, 0.45), (3360, 0.15)], t) * np.exp(-t * 36.0)
    p = os.path.join(d, "camera_switch.wav")
    _save_wav(p, _apply_edge_fades(relay + blip, 0.8, 8.0), peak_target=0.70)
    paths.append(p)

    # Drone impact/crash (carbon crunch + body thud + gravel scatter + blade chirp)
    t = _t(1.15)
    thud = _tone([(58, 0.85), (96, 0.45)], t) * np.exp(-t * 8.5)
    crunch = _butter_bp(RNG.standard_normal(t.size), 280, 3600) * np.exp(-t * 14.0) * 0.9
    snap = _butter_bp(RNG.standard_normal(t.size), 1800, 7500) * np.exp(-t * 42.0) * 1.1
    f_spin = 1150.0 * np.exp(-t * 6.0) + 180.0
    spin = np.sin(2.0 * np.pi * np.cumsum(f_spin) / SR) * np.exp(-t * 6.5) * 0.28
    # Light secondary bounce at 0.26s
    tb = np.maximum(t - 0.26, 0.0)
    bounce = np.where(t >= 0.26, (_tone([(72, 0.4)], tb) + _butter_bp(RNG.standard_normal(t.size), 400, 2400) * 0.35) * np.exp(-tb * 14.0), 0.0)
    p = os.path.join(d, "drone_crash.wav")
    _save_wav(p, _apply_edge_fades(np.tanh((thud + crunch + snap + spin + bounce) * 1.25), 1.5, 25.0), peak_target=0.88)
    paths.append(p)

    # Seamless 3.0s airflow wind loop (sculpted pink airflow, zero 23 Hz flutter or seam pop)
    dur = 3.05
    n = int(dur * SR)
    pink = _pink_noise(n)
    low_air = _butter_bp(pink, 65.0, 340.0) * 1.15
    mid_air = _butter_bp(pink, 280.0, 1150.0) * 0.55
    hi_air = _butter_bp(pink, 1100.0, 3200.0) * 0.20
    # Integer harmonic slow organic swirl so loop crossfades seamlessly
    tt = np.linspace(0.0, dur, n, endpoint=False)
    swirl = 0.88 + 0.12 * np.sin(2.0 * np.pi * 1.0 * tt / dur)
    wind = _equal_power_loop((low_air + mid_air + hi_air) * swirl, cf_sec=0.05)
    p = os.path.join(d, "wind_loop.wav")
    _save_wav(p, wind, peak_target=0.68)
    paths.append(p)

    # Seamless 2.5s propwash loop (smooth turbulent air without 23 Hz harsh tremolo)
    dur = 2.55
    n = int(dur * SR)
    raw = _pink_noise(n)
    wash_lo = _butter_bp(raw, 110.0, 480.0) * 1.0
    wash_hi = _butter_bp(raw, 480.0, 2100.0) * 0.58
    propwash = _equal_power_loop(wash_lo + wash_hi, cf_sec=0.05)
    p = os.path.join(d, "propwash_loop.wav")
    _save_wav(p, propwash, peak_target=0.65)
    paths.append(p)

    return paths


def gen_weapons_pack() -> list[str]:
    d = os.path.join(SFX_DIR, "Weapons")
    paths: list[str] = []

    # 12G Shotgun blast
    t = _t(0.72)
    punch = _tone([(54, 0.9), (112, 0.55)], t) * np.exp(-t * 14.0)
    crack = _butter_hp(RNG.standard_normal(t.size), 1200) * np.exp(-t * 48.0) * 1.15
    boom_tail = _butter_bp(_pink_noise(t.size), 120, 1400) * np.exp(-t * 6.5) * 0.95
    tp = np.maximum(t - 0.34, 0.0)
    pump = np.where(t >= 0.34, _butter_bp(RNG.standard_normal(t.size), 1400, 4500) * np.exp(-tp * 38.0) * 0.28, 0.0)
    p = os.path.join(d, "weapon_shotgun.wav")
    _save_wav(p, _apply_edge_fades(np.tanh((punch + crack + boom_tail + pump) * 1.3), 1.0, 18.0), peak_target=0.90)
    paths.append(p)

    # 7.62 MG crisp bark
    t = _t(0.32)
    f_snap = 190.0 * np.exp(-t * 45.0) + 65.0
    thump = np.sin(2.0 * np.pi * np.cumsum(f_snap) / SR) * np.exp(-t * 22.0) * 0.75
    crack = _butter_bp(RNG.standard_normal(t.size), 800, 5800) * np.exp(-t * 36.0) * 1.25
    tail = _butter_bp(_pink_noise(t.size), 180, 1200) * np.exp(-t * 12.0) * 0.55
    p = os.path.join(d, "weapon_mg.wav")
    _save_wav(p, _apply_edge_fades(np.tanh((thump + crack + tail) * 1.3), 0.8, 12.0), peak_target=0.88)
    paths.append(p)

    # 40mm GL "THOOMP"
    t = _t(0.68)
    f_tube = 155.0 * np.exp(-t * 18.0) + 52.0
    thump = (np.sin(2.0 * np.pi * np.cumsum(f_tube) / SR) * 0.95 + np.sin(2.0 * np.pi * 2.0 * np.cumsum(f_tube) / SR) * 0.30) * np.exp(-t * 9.5)
    whoosh = _butter_bp(_pink_noise(t.size), 240, 2200) * np.exp(-t * 11.0) * 0.75
    p = os.path.join(d, "weapon_gl40.wav")
    _save_wav(p, _apply_edge_fades(np.tanh((thump + whoosh) * 1.2), 1.5, 18.0), peak_target=0.90)
    paths.append(p)

    # Metallic weapon reload clack
    t = _t(0.42)
    c1 = _butter_bp(RNG.standard_normal(t.size), 950, 4800) * np.exp(-t * 70.0) * 0.75
    t2 = np.maximum(t - 0.16, 0.0)
    c2 = np.where(t >= 0.16, (_tone([(640, 0.45), (1820, 0.25)], t2) + _butter_bp(RNG.standard_normal(t.size), 1600, 6200) * 0.65) * np.exp(-t2 * 55.0), 0.0)
    p = os.path.join(d, "weapon_reload.wav")
    _save_wav(p, _apply_edge_fades(c1 + c2, 1.0, 12.0), peak_target=0.78)
    paths.append(p)

    # Auto ammo refill tactical lock-and-load + positive cadence chime
    t = _t(0.40)
    latch = _butter_bp(RNG.standard_normal(t.size), 1400, 5600) * np.exp(-t * 85.0) * 0.65
    n1 = _tone([(987.8, 0.45), (1975.5, 0.15)], t) * np.exp(-t * 16.0)
    t2 = np.maximum(t - 0.09, 0.0)
    n2 = np.where(t >= 0.09, _tone([(1318.5, 0.55), (2637.0, 0.18)], t2) * np.exp(-t2 * 12.0), 0.0)
    p = os.path.join(d, "ammo_refill.wav")
    _save_wav(p, _apply_edge_fades(latch + n1 + n2, 1.0, 14.0), peak_target=0.78)
    paths.append(p)

    # Payload release unlatch + whistle drop
    t = _t(0.55)
    click = _butter_bp(RNG.standard_normal(t.size), 1200, 4600) * np.exp(-t * 95.0) * 0.75
    fw = 740.0 * np.exp(-t * 2.2) + 280.0
    whistle = np.sin(2.0 * np.pi * np.cumsum(fw) / SR) * (1.0 - np.exp(-t * 40.0)) * np.exp(-t * 4.5) * 0.28
    p = os.path.join(d, "payload_drop.wav")
    _save_wav(p, _apply_edge_fades(click + whistle, 1.0, 16.0), peak_target=0.78)
    paths.append(p)

    # AA heavy autocannon bark
    t = _t(0.48)
    thud = _tone([(62, 0.9), (124, 0.5)], t) * np.exp(-t * 11.0)
    crack = _butter_bp(RNG.standard_normal(t.size), 420, 4800) * np.exp(-t * 22.0) * 1.1
    tail = _butter_bp(_pink_noise(t.size), 120, 950) * np.exp(-t * 6.5) * 0.75
    p = os.path.join(d, "aa_cannon.wav")
    _save_wav(p, _apply_edge_fades(np.tanh((thud + crack + tail) * 1.25), 1.0, 16.0), peak_target=0.88)
    paths.append(p)

    return paths


def gen_combat_pack() -> list[str]:
    d = os.path.join(SFX_DIR, "Combat")
    paths: list[str] = []

    for idx, pitch_shift in [(1, 1.0), (2, 0.91)]:
        t = _t(0.28)
        f = 180.0 * pitch_shift * np.exp(-t * 42.0) + 65.0
        body = np.sin(2.0 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 24.0) * 0.65
        snap = _butter_bp(RNG.standard_normal(t.size), 900 * pitch_shift, 6200) * np.exp(-t * 40.0) * 1.15
        tail = _butter_bp(_pink_noise(t.size), 180, 1400) * np.exp(-t * 13.0) * 0.45
        p = os.path.join(d, f"enemy_rifle_{idx}.wav")
        _save_wav(p, _apply_edge_fades(np.tanh((body + snap + tail) * 1.2), 0.8, 10.0), peak_target=0.84)
        paths.append(p)

    # Bullet supersonic whiz-by
    t = _t(0.24)
    fw = 2800.0 * np.exp(-t * 9.5) + 420.0
    whiz = np.sin(2.0 * np.pi * np.cumsum(fw) / SR) * np.sin(np.pi * t / 0.24) * 0.35
    air = _butter_bp(RNG.standard_normal(t.size), 1400, 6800) * np.sin(np.pi * t / 0.24) * 0.55
    p = os.path.join(d, "bullet_whiz.wav")
    _save_wav(p, _apply_edge_fades(whiz + air, 2.0, 10.0), peak_target=0.72)
    paths.append(p)

    # Armor hit heavy & light
    t = _t(0.45)
    metal_h = _tone([(310, 0.45), (595, 0.32), (980, 0.2)], t) * np.exp(-t * 11.0)
    impact_h = _butter_bp(_pink_noise(t.size), 180, 3200) * np.exp(-t * 20.0) * 0.9
    p = os.path.join(d, "armor_hit_heavy.wav")
    _save_wav(p, _apply_edge_fades(np.tanh((metal_h + impact_h) * 1.2), 0.8, 14.0), peak_target=0.86)
    paths.append(p)

    t = _t(0.28)
    metal_l = _tone([(540, 0.4), (1120, 0.25)], t) * np.exp(-t * 18.0)
    impact_l = _butter_bp(_pink_noise(t.size), 420, 4600) * np.exp(-t * 28.0) * 0.8
    p = os.path.join(d, "armor_hit_light.wav")
    _save_wav(p, _apply_edge_fades(np.tanh((metal_l + impact_l) * 1.15), 0.8, 10.0), peak_target=0.82)
    paths.append(p)

    # Ammo cookoff secondary pops + jet hiss
    t = _t(1.4)
    hiss = _butter_bp(_pink_noise(t.size), 350, 3200) * (1.0 - np.exp(-t * 14.0)) * np.exp(-t * 1.9) * 0.55
    pops = np.zeros_like(t)
    for pt in [0.06, 0.24, 0.41, 0.68, 0.95]:
        idx = int(pt * SR)
        if idx + 1400 < t.size:
            lt = _t(1400.0 / SR)
            pop = (_tone([(95, 0.6)], lt) + _butter_bp(RNG.standard_normal(lt.size), 500, 4200) * 0.7) * np.exp(-lt * 35.0)
            pops[idx : idx + lt.size] += pop
    p = os.path.join(d, "cookoff.wav")
    _save_wav(p, _apply_edge_fades(np.tanh((hiss + pops) * 1.15), 1.5, 20.0), peak_target=0.85)
    paths.append(p)

    # Fire loop (2.8s seamless roaring combustion, smooth micro-pops only — NO 1-sample clicks)
    dur = 2.85
    n = int(dur * SR)
    pink = _pink_noise(n)
    roar = _butter_bp(pink, 75.0, 420.0) * 1.25 + _butter_bp(pink, 420.0, 1650.0) * 0.38
    soft_crackle = np.zeros(n)
    for _ in range(36):
        pos = int(RNG.integers(100, n - 500))
        ct = _t(360.0 / SR)
        burst = _butter_bp(RNG.standard_normal(ct.size), 1200, 4500) * np.exp(-ct * 48.0) * float(RNG.uniform(0.18, 0.48))
        soft_crackle[pos : pos + ct.size] += burst
    fire = _equal_power_loop(roar + soft_crackle, cf_sec=0.05)
    p = os.path.join(d, "fire_loop.wav")
    _save_wav(p, fire, peak_target=0.68)
    paths.append(p)

    # EW analog static loop (2.4s smooth RF hiss, ZERO hard pops)
    dur = 2.45
    n = int(dur * SR)
    raw = _pink_noise(n)
    tt = np.linspace(0.0, dur, n, endpoint=False)
    snow = _butter_bp(raw, 450.0, 5200.0) * 0.75 + _butter_bp(raw, 120.0, 420.0) * 0.35
    hum = np.sin(2.0 * np.pi * round(50.0 * dur) / dur * tt) * 0.06
    ew = _equal_power_loop(snow + hum, cf_sec=0.05)
    p = os.path.join(d, "ew_static_loop.wav")
    _save_wav(p, ew, peak_target=0.58)
    paths.append(p)

    # Alerts
    for name, fn_gen in [
        ("alert_lock.wav", lambda: np.sin(2.0 * np.pi * np.where((_t(0.32) % 0.14) < 0.07, 1380.0, 0.0) * _t(0.32)) * 0.45 * np.where((_t(0.32) % 0.14) < 0.07, 1.0, 0.0)),
        ("alert_danger.wav", lambda: (_tone([(880, 0.5), (1320, 0.2)], _t(0.42)) * (0.5 + 0.5 * np.sin(2.0 * np.pi * 8.0 * _t(0.42))) * np.exp(-_t(0.42) * 3.0))),
        ("alert_destroy.wav", lambda: (_tone([(1046.5, 0.5), (1568.0, 0.35)], _t(0.34)) * np.exp(-_t(0.34) * 11.0))),
        ("alert_victory.wav", lambda: (
            _tone([(523.25, 0.4)], _t(0.65)) * np.exp(-_t(0.65) * 6.0)
            + np.where(_t(0.65) >= 0.14, _tone([(659.25, 0.4)], np.maximum(_t(0.65) - 0.14, 0.0)) * np.exp(-np.maximum(_t(0.65) - 0.14, 0.0) * 6.0), 0.0)
            + np.where(_t(0.65) >= 0.28, _tone([(784.0, 0.45), (1046.5, 0.28)], np.maximum(_t(0.65) - 0.28, 0.0)) * np.exp(-np.maximum(_t(0.65) - 0.28, 0.0) * 4.5), 0.0)
        )),
    ]:
        p = os.path.join(d, name)
        _save_wav(p, _apply_edge_fades(fn_gen(), 2.0, 14.0), peak_target=0.72)
        paths.append(p)

    return paths


def gen_vehicles_pack() -> list[str]:
    d = os.path.join(SFX_DIR, "Vehicles")
    paths: list[str] = []

    # Heavy diesel tank/APC loop (2.2s, rounded integer frequencies for seamless crossfade)
    dur = 2.25
    n = int(dur * SR)
    tt = np.linspace(0.0, dur, n, endpoint=False)
    base_f = 38.0
    rumble = (
        np.sin(2.0 * np.pi * base_f * tt) * 0.42
        + np.sin(2.0 * np.pi * base_f * 2.0 * tt) * 0.34
        + np.sin(2.0 * np.pi * base_f * 3.0 * tt) * 0.22
        + np.sin(2.0 * np.pi * base_f * 4.0 * tt) * 0.12
    )
    clatter = _butter_bp(_pink_noise(n), 220, 950) * (0.20 + 0.06 * np.sin(2.0 * np.pi * base_f * 0.5 * tt))
    diesel = _equal_power_loop(rumble + clatter, cf_sec=0.05)
    p = os.path.join(d, "engine_diesel_loop.wav")
    _save_wav(p, diesel, peak_target=0.70)
    paths.append(p)

    # Lighter truck diesel loop
    dur = 2.05
    n = int(dur * SR)
    tt = np.linspace(0.0, dur, n, endpoint=False)
    base_f = 52.0
    trk = (
        np.sin(2.0 * np.pi * base_f * tt) * 0.36
        + np.sin(2.0 * np.pi * base_f * 2.0 * tt) * 0.28
        + np.sin(2.0 * np.pi * base_f * 3.0 * tt) * 0.18
        + _butter_bp(_pink_noise(n), 280, 1250) * 0.18
    )
    p = os.path.join(d, "engine_truck_loop.wav")
    _save_wav(p, _equal_power_loop(trk, cf_sec=0.05), peak_target=0.66)
    paths.append(p)

    # Track clatter loop (subtle damped steel tread roll, NO harsh 14 Hz pulse)
    dur = 2.05
    n = int(dur * SR)
    pink = _pink_noise(n)
    roll = _butter_bp(pink, 140, 680) * 0.65 + _butter_bp(pink, 700, 2400) * 0.32
    p = os.path.join(d, "track_clatter_loop.wav")
    _save_wav(p, _equal_power_loop(roll, cf_sec=0.05), peak_target=0.60)
    paths.append(p)
    return paths


def gen_weather_pack() -> list[str]:
    d = os.path.join(SFX_DIR, "Weather")
    paths: list[str] = []

    # Rain ambient loop (3.5s seamless outdoor rainfall + soft canopy patters)
    dur = 3.55
    n = int(dur * SR)
    pink = _pink_noise(n)
    sheet = _butter_bp(pink, 260, 1800) * 0.62 + _butter_bp(pink, 1800, 6800) * 0.42
    drops = np.zeros(n)
    for _ in range(95):
        pos = int(RNG.integers(100, n - 450))
        dt = _t(260.0 / SR)
        f_drop = float(RNG.uniform(1600, 4200))
        drop = (np.sin(2.0 * np.pi * f_drop * dt) * 0.15 + _butter_bp(RNG.standard_normal(dt.size), 1400, 6200) * 0.35) * np.exp(-dt * 75.0)
        drops[pos : pos + dt.size] += drop * float(RNG.uniform(0.15, 0.45))
    rain = _equal_power_loop(sheet + drops, cf_sec=0.06)
    p = os.path.join(d, "rain_ambient_loop.wav")
    _save_wav(p, rain, peak_target=0.66)
    paths.append(p)

    # Thunderclap (3.6s crack + rolling sub-bass)
    t = _t(3.6)
    crack = _butter_bp(RNG.standard_normal(t.size), 320, 4400) * np.exp(-t * 16.0) * 0.85
    rumble_raw = _butter_lp(_pink_noise(t.size), 160.0)
    swell = 0.65 + 0.35 * np.sin(2.0 * np.pi * 1.4 * t) * np.exp(-t * 0.4)
    sub = (_tone([(36, 0.32), (52, 0.28), (74, 0.18)], t) + rumble_raw * 1.4) * swell * (1.0 - np.exp(-t * 12.0)) * np.exp(-t * 0.95)
    p = os.path.join(d, "thunder_clap.wav")
    _save_wav(p, _apply_edge_fades(np.tanh((crack + sub) * 1.15), 2.0, 45.0), peak_target=0.88)
    paths.append(p)
    return paths


def gen_race_pack() -> list[str]:
    d = os.path.join(SFX_DIR, "Race")
    paths: list[str] = []

    t = _t(0.24)
    gate = (_tone([(1046.5, 0.45), (1568.0, 0.35), (2093.0, 0.2)], t) * np.exp(-t * 14.0))
    p = os.path.join(d, "gate_pass.wav")
    _save_wav(p, _apply_edge_fades(gate, 1.0, 12.0), peak_target=0.72)
    paths.append(p)

    t = _t(0.16)
    tick = _tone([(660.0, 0.55), (1320.0, 0.16)], t) * np.exp(-t * 22.0)
    p = os.path.join(d, "countdown_tick.wav")
    _save_wav(p, _apply_edge_fades(tick, 1.0, 8.0), peak_target=0.70)
    paths.append(p)

    t = _t(0.36)
    go = _tone([(1318.5, 0.55), (1975.5, 0.28), (2637.0, 0.18)], t) * np.exp(-t * 9.0)
    p = os.path.join(d, "countdown_go.wav")
    _save_wav(p, _apply_edge_fades(go, 1.0, 16.0), peak_target=0.76)
    paths.append(p)
    return paths


def verify_all(paths: list[str]) -> None:
    for p in paths:
        arr, sr = _load_wav(p)
        assert arr.size > 0, f"Empty WAV: {p}"
        assert not np.any(np.isnan(arr)) and not np.any(np.isinf(arr)), f"NaN/Inf in {p}"
        pk = float(np.max(np.abs(arr)))
        assert pk <= 0.96, f"Clipped peak {pk} in {p}"
        if p.endswith("_loop.wav"):
            pcm = np.round(arr * 32767.0).astype(np.int32)
            jump = int(np.max(np.abs(pcm[0] - pcm[-1])))
            body_steps = np.max(np.abs(np.diff(pcm, axis=0)), axis=1) if pcm.ndim > 1 else np.abs(np.diff(pcm))
            p99_step = int(np.percentile(body_steps, 99.5))
            assert jump <= max(200, int(p99_step * 1.15)), (
                f"Loop seam jump={jump} exceeds p99_step={p99_step} in {p}"
            )
    print(f"[AUDIO_VERIFIED] {len(paths)} files checked cleanly.")


def main() -> None:
    repaired = repair_existing_assets()
    generated: list[str] = []
    generated.extend(gen_ui_pack())
    generated.extend(gen_drone_pack())
    generated.extend(gen_weapons_pack())
    generated.extend(gen_combat_pack())
    generated.extend(gen_vehicles_pack())
    generated.extend(gen_weather_pack())
    generated.extend(gen_race_pack())
    verify_all(repaired + generated)
    print(f"[AUDIO_GEN_DONE] repaired={len(repaired)} generated={len(generated)}")


if __name__ == "__main__":
    main()
