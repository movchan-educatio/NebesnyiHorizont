"""Regenerate every SFX WAV under Assets/Audio with layered premium synthesis.

Spec contract (read from each existing file before overwriting):
  * sample rate / channel count / exact frame count preserved
  * peak level preserved per file (the propeller loops use a deliberate
    idle->motor7 level gradient that Motor.gd mixing is tuned around)
Radio lines and the menu theme are never touched by this script.
All output is 44.1 kHz 16-bit PCM WAV, loops are made seamless.
"""

from __future__ import annotations

import os
import wave

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AUDIO_DIR = os.path.join(ROOT, "Assets", "Audio")
SFX_DIR = os.path.join(AUDIO_DIR, "SFX")
RNG = np.random.default_rng(20261214)


# --------------------------------------------------------------------- specs

def _read_spec(path: str) -> dict:
    with wave.open(path, "rb") as w:
        sr, ch, frames, sw = w.getframerate(), w.getnchannels(), w.getnframes(), w.getsampwidth()
        raw = w.readframes(frames)
    x = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
    if ch > 1:
        x = x.reshape(-1, ch)
    peak = float(np.max(np.abs(x))) if x.size else 0.0
    rms = float(np.sqrt(np.mean(x ** 2))) if x.size else 0.0
    return {"sr": sr, "ch": ch, "frames": frames, "sw": sw, "peak": peak, "rms": rms}


def _load_spec(path: str) -> tuple[np.ndarray, int]:
    with wave.open(path, "rb") as w:
        ch, sr, sw = w.getnchannels(), w.getframerate(), w.getsampwidth()
        raw = w.readframes(w.getnframes())
    arr = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
    if ch > 1:
        arr = arr.reshape(-1, ch)
    return arr, sr


SPECS: dict[str, dict] = {}


def _spec(rel: str) -> dict:
    return SPECS[rel]


# ------------------------------------------------------------------ primaries

def _bp(x: np.ndarray, lo: float, hi: float, order: int = 3) -> np.ndarray:
    nyq = 0.5 * SR
    sos = signal.butter(order, [max(10.0, lo) / nyq, min(nyq * 0.96, hi) / nyq], btype="band", output="sos")
    return signal.sosfiltfilt(sos, x) if x.size > 32 else x


def _lp(x: np.ndarray, cutoff: float, order: int = 3) -> np.ndarray:
    nyq = 0.5 * SR
    sos = signal.butter(order, min(nyq * 0.96, max(15.0, cutoff)) / nyq, btype="low", output="sos")
    return signal.sosfiltfilt(sos, x) if x.size > 32 else x


def _hp(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    nyq = 0.5 * SR
    sos = signal.butter(order, max(10.0, min(nyq * 0.9, cutoff)) / nyq, btype="high", output="sos")
    return signal.sosfiltfilt(sos, x) if x.size > 32 else x


def _white(n: int) -> np.ndarray:
    return RNG.standard_normal(n)


def _pink(n: int) -> np.ndarray:
    white = RNG.standard_normal(n + 256)
    b = [0.049922035, -0.095993537, 0.050612699, -0.004408786]
    a = [1.0, -2.494956002, 2.017265875, -0.522189400]
    pink = signal.lfilter(b, a, white)[256:]
    pink -= np.mean(pink)
    return pink / (np.std(pink) + 1e-9)


def _t(frames: int) -> np.ndarray:
    return np.arange(frames, dtype=np.float64) / SR


def _tone(t: np.ndarray, parts: list[tuple[float, float]]) -> np.ndarray:
    out = np.zeros_like(t)
    for f, a in parts:
        out += np.sin(2.0 * np.pi * f * t) * a
    return out


def _sweep(t: np.ndarray, f0: float, f1: float, decay: float, amp: float, tau: float | None = None) -> np.ndarray:
    """Sine with exponential pitch fall f0->f1 (rate tau, default 1/decay-ish)."""
    rate = tau if tau is not None else decay * 0.55
    freq = f1 + (f0 - f1) * np.exp(-t * rate)
    phase = 2.0 * np.pi * np.cumsum(freq) / SR
    return np.sin(phase) * np.exp(-t * decay) * amp


def _long(frames: int, cf_sec: float) -> int:
    """Material length so _loopify (which discards one crossfade) lands on frames."""
    return frames + int(cf_sec * SR)


def _loopify(x: np.ndarray, cf_sec: float = 0.05) -> np.ndarray:
    x = np.asarray(x, dtype=np.float64)
    x = x - np.mean(x, axis=0, keepdims=True)
    cf = min(int(cf_sec * SR), x.shape[0] // 4)
    if cf < 32:
        return x
    theta = np.linspace(0.0, np.pi * 0.5, cf, endpoint=False)
    fi = np.sin(theta)
    fo = np.cos(theta)
    if x.ndim == 2:
        fi = fi[:, None]
        fo = fo[:, None]
    head = x[:cf] * fi + x[-cf:] * fo
    return np.concatenate([head, x[cf:-cf]], axis=0)


def _fades(x: np.ndarray, fi_ms: float = 1.5, fo_ms: float = 10.0) -> np.ndarray:
    x = np.array(x, dtype=np.float64, copy=True)
    fi = min(int(fi_ms * 0.001 * SR), x.shape[0] // 4)
    fo = min(int(fo_ms * 0.001 * SR), x.shape[0] // 4)
    if fi > 0:
        w = np.linspace(0.0, 1.0, fi)
        x[:fi] *= w[:, None] if x.ndim == 2 else w
    if fo > 0:
        w = np.linspace(1.0, 0.0, fo)
        x[-fo:] *= w[:, None] if x.ndim == 2 else w
    return x


def _save(path: str, samples: np.ndarray, peak_target: float) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    arr = np.asarray(samples, dtype=np.float64)
    arr = arr - np.mean(arr, axis=0, keepdims=True)
    pk = float(np.max(np.abs(arr))) if arr.size else 0.0
    if pk > 1e-8 and peak_target > 0:
        arr = arr * (peak_target / pk)
    arr = np.clip(arr, -0.95, 0.95)
    pcm = np.round(arr * 32767.0).astype(np.int16)
    ch = 1 if pcm.ndim == 1 else pcm.shape[1]
    with wave.open(path, "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def _burst(frames_out: int, sig: np.ndarray, at_sec: float, amp: float = 1.0) -> np.ndarray:
    out = np.zeros(frames_out)
    idx = int(at_sec * SR)
    n = min(sig.size, frames_out - idx)
    if n > 0 and idx >= 0:
        out[idx:idx + n] += sig[:n] * amp
    return out


def _snapped_freq(freq: float, frames: int) -> float:
    dur = frames / SR
    return max(1, int(round(freq * dur))) / dur


# ------------------------------------------------------------------- recipes

def _click_microswitch(frames: int) -> np.ndarray:
    t = _t(frames)
    body = _tone(t, [(1650, 0.5), (3400, 0.25)]) * np.exp(-t * 150.0)
    spring = _tone(t, [(4200, 0.14), (6100, 0.07)]) * np.exp(-t * 320.0)
    thump = _tone(t, [(240, 0.6)]) * np.exp(-t * 95.0)
    tick = _bp(_white(frames), 1400, 6200) * np.exp(-t * 190.0) * 0.4
    return _fades(body + spring + thump + tick, 0.5, 4.0)


def _stereo(mono_frames: int, make: callable, looped: bool = False) -> np.ndarray:
    frames = _long(mono_frames, 0.045) if looped else mono_frames
    left = make(frames)
    right = make(frames)
    out = np.column_stack([left, right])
    return _loopify(out, 0.045) if looped else out


def _propeller(frames: int, base_freq: float, wash_amp: float, looped: bool) -> np.ndarray:
    dur = frames / SR
    f = _snapped_freq(base_freq, frames)
    total = _long(frames, 0.045) if looped else frames
    tt = _t(total)
    amps = [1.0, 0.55, 0.32, 0.20, 0.13, 0.09, 0.06, 0.04]
    phases = [k * 0.7 for k in range(len(amps))]
    am_cycles = max(1, int(round(f * dur * 0.5)))
    am = 0.90 + 0.10 * np.sin(2.0 * np.pi * am_cycles * tt / dur)
    channels = []
    for ch_i in range(2):
        tone = np.zeros(total)
        for k, a in enumerate(amps, start=1):
            tone += np.sin(2.0 * np.pi * f * k * tt + phases[k - 1] + ch_i * 0.9) * a
        lo = max(80.0, f * 2.0)
        hi = min(9000.0, f * 22.0)
        wash = _bp(_pink(total), lo, hi) * wash_amp
        wash_hi = _bp(_white(total), max(lo, 900.0), 9000.0) * wash_amp * 0.25
        channels.append((tone * 0.72 + wash + wash_hi) * am)
    out = np.column_stack(channels)
    if looped:
        return _loopify(out, 0.045)
    return _fades(out, 4.0, 4.0)


def _explosion(frames: int, heavy: bool) -> np.ndarray:
    t = _t(frames)
    f0, f1 = (48.0, 26.0) if heavy else (58.0, 32.0)
    sub_decay = 2.6 if heavy else 3.2
    sub = _sweep(t, f0 * 1.6, f1, sub_decay, 0.95, tau=14.0)
    body_decay = 1.9 if heavy else 2.2
    body = _bp(_pink(frames), 45 if heavy else 60, 260 if heavy else 300) * np.exp(-t * body_decay) * 1.15
    body *= (1.0 - np.exp(-t * 90.0))
    crack = _hp(_white(frames), 1200 if heavy else 1500) * np.exp(-t * 48.0) * 1.2
    mid = _bp(_pink(frames), 250 if heavy else 300, 1200 if heavy else 1400) * np.exp(-t * (4.2 if heavy else 5.0)) * 0.7
    debris = np.zeros(frames)
    for _ in range(24 if heavy else 18):
        pos = float(RNG.uniform(0.05, 1.7))
        seg_len = int(0.03 * SR)
        lt = _t(seg_len)
        burst = _bp(_white(seg_len), 800, 5000) * np.exp(-lt * 60.0) * float(RNG.uniform(0.15, 0.5)) * np.exp(-pos * 0.8)
        debris += _burst(frames, burst, pos)
    tail = np.where(t > 0.15, _bp(_pink(frames), 120, 900), 0.0) * np.exp(-np.maximum(t - 0.15, 0.0) * 1.6) * 0.35
    return _fades(np.tanh((sub + body + crack + mid + debris + tail) * 1.15), 2.0, 35.0)


def _shotgun(frames: int) -> np.ndarray:
    t = _t(frames)
    punch = _sweep(t, 150.0, 54.0, 14.0, 0.95)
    punch += _tone(t, [(112, 0.45)]) * np.exp(-t * 11.0)
    crack = _hp(_white(frames), 1200) * np.exp(-t * 48.0) * 1.15
    boom_tail = _bp(_pink(frames), 120, 1400) * np.exp(-t * 6.5) * 0.95
    pump_seg = _t(int(0.16 * SR))
    pump = _burst(frames, _bp(_white(pump_seg.size), 1400, 4500) * np.exp(-pump_seg * 38.0) * 0.28, 0.34)
    mech_seg = _t(int(0.08 * SR))
    mech = _burst(frames, _bp(_white(mech_seg.size), 1800, 6000) * np.exp(-mech_seg * 90.0) * 0.2, 0.50)
    return _fades(np.tanh((punch + crack + boom_tail + pump + mech) * 1.3), 1.0, 18.0)


def _rifle(frames: int, pitch: float) -> np.ndarray:
    t = _t(frames)
    body = _sweep(t, 180.0 * pitch, 65.0, 24.0, 0.65)
    snap = _bp(_white(frames), 900 * pitch, 6200) * np.exp(-t * 40.0) * 1.15
    tail = _bp(_pink(frames), 180, 1400) * np.exp(-t * 13.0) * 0.45
    mech = _tone(t, [(2400 * pitch, 0.12)]) * np.exp(-t * 160.0)
    return _fades(np.tanh((body + snap + tail + mech) * 1.2), 0.8, 10.0)


def _esc_beeps(frames: int, notes: list[tuple[float, float, float]]) -> np.ndarray:
    t = _t(frames)
    sig = np.zeros(frames)
    for t0, t1, freq in notes:
        lt = np.maximum(t - t0, 0.0)
        mask = (t >= t0) & (t < t1)
        env = (1.0 - np.exp(-lt * 320.0)) * np.exp(-lt * (18.0 if t1 - t0 < 0.15 else 9.5))
        tone = (_tone(lt, [(freq, 0.65), (freq * 2.0, 0.22), (freq * 3.0, 0.10), (freq * 4.02, 0.05)])
                + np.sin(2.0 * np.pi * freq * lt * 1.003) * 0.18)
        tick_seg = _t(int(0.02 * SR))
        tick = _burst(frames, _bp(_white(tick_seg.size), 2000, 7000) * np.exp(-tick_seg * 260.0) * 0.18, t0)
        sig += np.where(mask, tone * env, 0.0) + tick
    return _fades(sig, 1.0, 12.0)


def _crash(frames: int) -> np.ndarray:
    t = _t(frames)
    thud = _tone(t, [(58, 0.85), (96, 0.45)]) * np.exp(-t * 8.5)
    crunch = _bp(_white(frames), 280, 3600) * np.exp(-t * 14.0) * 0.9
    snap = _bp(_white(frames), 1800, 7500) * np.exp(-t * 42.0) * 1.1
    spin = _sweep(t, 1150.0, 180.0, 6.5, 0.28, tau=6.0)
    splinters = np.zeros(frames)
    for _ in range(14):
        pos = float(RNG.uniform(0.02, 0.85))
        seg_len = int(0.025 * SR)
        lt = _t(seg_len)
        burst = _bp(_white(seg_len), 1500, 7000) * np.exp(-lt * 90.0) * float(RNG.uniform(0.2, 0.6)) * np.exp(-pos * 1.2)
        splinters += _burst(frames, burst, pos)
    tb = np.maximum(t - 0.26, 0.0)
    bounce = np.where(t >= 0.26, (_tone(tb, [(72, 0.4)]) + _bp(_white(frames), 400, 2400) * 0.35) * np.exp(-tb * 14.0), 0.0)
    return _fades(np.tanh((thud + crunch + snap + spin + splinters + bounce) * 1.25), 1.5, 25.0)


def _engine_loop(frames: int, base: float, harmonics: list[float], clatter_band: tuple[float, float], clatter_amp: float) -> np.ndarray:
    dur = frames / SR
    f = _snapped_freq(base, frames)
    total = _long(frames, 0.05)
    tt = _t(total)
    tone = np.zeros(total)
    for k, a in enumerate(harmonics, start=1):
        tone += np.sin(2.0 * np.pi * f * k * tt) * a
    am_cycles = max(1, int(round(f * dur * 0.5)))
    am = 0.90 + 0.10 * np.sin(2.0 * np.pi * am_cycles * tt / dur)
    clatter = _bp(_pink(total), clatter_band[0], clatter_band[1]) * clatter_amp * am
    return _loopify(tone + clatter, 0.05)


# --------------------------------------------------------------------- target

def _targets() -> dict[str, callable]:
    """relpath (forward slashes) -> recipe(frames) -> samples."""
    P = "Assets/Audio/SFX"
    targets: dict[str, callable] = {}

    def add(rel: str, fn: callable) -> None:
        targets[rel] = fn

    # UI ---------------------------------------------------------------------
    add("Assets/Audio/SFX/UI/ui_click.wav", lambda n: _click_microswitch(n))
    add("Assets/Audio/SFX/UI/ui_hover.wav", lambda n: _fades(
        (_tone(_t(n), [(1250, 0.4)]) + _bp(_white(n), 900, 3400) * 0.25) * np.exp(-_t(n) * 210.0), 0.5, 3.0))
    def _toggle(n: int, up: bool) -> np.ndarray:
        t = _t(n)
        f0, f1 = (620.0, 1100.0) if up else (960.0, 540.0)
        freq = f0 + (f1 - f0) * (t / max(t[-1], 1e-9))
        chirp = np.sin(2.0 * np.pi * np.cumsum(freq) / SR) * np.exp(-t * 38.0) * 0.6
        harm = np.sin(2.0 * np.pi * np.cumsum(freq * 2.0) / SR) * np.exp(-t * 60.0) * 0.12
        tick = _bp(_white(n), 1800, 4800) * np.exp(-t * 170.0) * 0.28
        return _fades(chirp + harm + tick, 1.0, 5.0)
    add("Assets/Audio/SFX/UI/ui_toggle_on.wav", lambda n: _toggle(n, True))
    add("Assets/Audio/SFX/UI/ui_toggle_off.wav", lambda n: _toggle(n, False))
    def _back(n: int) -> np.ndarray:
        t = _t(n)
        freq = 420.0 - 190.0 * (t / max(t[-1], 1e-9))
        s = np.sin(2.0 * np.pi * np.cumsum(freq) / SR) * np.exp(-t * 48.0) * 0.65
        tick = _bp(_white(n), 1200, 4000) * np.exp(-t * 150.0) * 0.2
        return _fades(s + tick, 1.0, 5.0)
    add("Assets/Audio/SFX/UI/ui_back.wav", _back)
    def _confirm(n: int) -> np.ndarray:
        t = _t(n)
        n1 = _tone(t, [(880, 0.55), (1760, 0.16)]) * np.exp(-t * 20.0)
        t2 = np.maximum(t - 0.075, 0.0)
        n2 = np.where(t >= 0.075, _tone(t2, [(1318.5, 0.6), (2637, 0.16)]) * np.exp(-t2 * 16.0), 0.0)
        return _fades(n1 + n2, 1.5, 10.0)
    add("Assets/Audio/SFX/UI/ui_confirm.wav", _confirm)
    add("Assets/Audio/SFX/UI/ui_error.wav", lambda n: _fades(
        _tone(_t(n), [(185, 0.6), (277, 0.35), (370, 0.18)]) * np.exp(-_t(n) * 16.0), 1.5, 8.0))
    add("Assets/Audio/menu_click.wav", lambda n: _stereo(n, _click_microswitch))

    # Drone ------------------------------------------------------------------
    add("Assets/Audio/SFX/Drone/esc_arm.wav", lambda n: _esc_beeps(n, [
        (0.00, 0.08, 1046.5), (0.085, 0.165, 1174.7), (0.17, 0.25, 1318.5),
        (0.31, 0.42, 784.0), (0.43, 0.64, 1568.0)]))
    add("Assets/Audio/SFX/Drone/esc_disarm.wav", lambda n: _esc_beeps(n, [
        (0.0, 0.14, 1318.5), (0.15, 0.35, 880.0)]))
    def _mode_switch(n: int) -> np.ndarray:
        t = _t(n)
        s = _tone(t, [(1480, 0.55), (2960, 0.2)]) * np.exp(-t * 42.0)
        t2 = np.maximum(t - 0.04, 0.0)
        s += np.where(t >= 0.04, _tone(t2, [(1975, 0.55), (3950, 0.15)]) * np.exp(-t2 * 42.0), 0.0)
        tick = _bp(_white(n), 1600, 6000) * np.exp(-t * 200.0) * 0.25
        return _fades(s + tick, 0.8, 6.0)
    add("Assets/Audio/SFX/Drone/mode_switch.wav", _mode_switch)
    def _camera_switch(n: int) -> np.ndarray:
        t = _t(n)
        relay = _bp(_white(n), 700, 4800) * np.exp(-t * 140.0) * 0.5
        blip = _tone(t, [(1680, 0.45), (3360, 0.15)]) * np.exp(-t * 36.0)
        return _fades(relay + blip, 0.8, 8.0)
    add("Assets/Audio/SFX/Drone/camera_switch.wav", _camera_switch)
    add("Assets/Audio/SFX/Drone/drone_crash.wav", _crash)
    def _wind(n: int) -> np.ndarray:
        dur = n / SR
        tt = _t(_long(n, 0.05))
        pink = _pink(tt.size)
        x = (_bp(pink, 65.0, 340.0) * 1.15 + _bp(pink, 280.0, 1150.0) * 0.55
             + _bp(pink, 1100.0, 3200.0) * 0.20)
        swirl = 0.88 + 0.12 * np.sin(2.0 * np.pi * tt / dur)
        return _loopify(x * swirl, 0.05)
    add("Assets/Audio/SFX/Drone/wind_loop.wav", _wind)
    def _propwash(n: int) -> np.ndarray:
        raw = _pink(_long(n, 0.05))
        return _loopify(_bp(raw, 110.0, 480.0) * 1.0 + _bp(raw, 480.0, 2100.0) * 0.58, 0.05)
    add("Assets/Audio/SFX/Drone/propwash_loop.wav", _propwash)

    # Propellers (stereo; peak gradient per stage preserved via spec) ----------
    stage_freq = {"idle": 46.0, "motor1": 58.0, "motor2": 70.0, "motor3": 85.0,
                  "motor4": 102.0, "motor5": 123.0, "motor6": 147.0, "motor7": 176.0}
    stage_wash = {"idle": 0.10, "motor1": 0.16, "motor2": 0.22, "motor3": 0.30,
                  "motor4": 0.38, "motor5": 0.46, "motor6": 0.54, "motor7": 0.62}
    for name, freq in stage_freq.items():
        wash = stage_wash[name]
        add(f"{P}/Propellers/looped/{name}_loop.wav",
            (lambda f_, w_: (lambda n: _propeller(n, f_, w_, True)))(freq, wash))
        add(f"{P}/Propellers/{name}.wav",
            (lambda f_, w_: (lambda n: _propeller(n, f_, w_, False)))(freq, wash))

    # Weapons ----------------------------------------------------------------
    add("Assets/Audio/SFX/Weapons/weapon_shotgun.wav", _shotgun)
    def _mg(n: int) -> np.ndarray:
        t = _t(n)
        thump = _sweep(t, 255.0, 65.0, 22.0, 0.75)
        crack = _bp(_white(n), 800, 5800) * np.exp(-t * 36.0) * 1.25
        tail = _bp(_pink(n), 180, 1200) * np.exp(-t * 12.0) * 0.55
        mech = _tone(t, [(2900, 0.10)]) * np.exp(-t * 180.0)
        return _fades(np.tanh((thump + crack + tail + mech) * 1.3), 0.8, 12.0)
    add("Assets/Audio/SFX/Weapons/weapon_mg.wav", _mg)
    def _gl40(n: int) -> np.ndarray:
        t = _t(n)
        f_tube = 155.0 * np.exp(-t * 18.0) + 52.0
        thump = (np.sin(2.0 * np.pi * np.cumsum(f_tube) / SR) * 0.95
                 + np.sin(2.0 * np.pi * np.cumsum(f_tube * 2.0) / SR) * 0.30) * np.exp(-t * 9.5)
        whoosh = _bp(_pink(n), 240, 2200) * np.exp(-t * 11.0) * 0.75
        return _fades(np.tanh((thump + whoosh) * 1.2), 1.5, 18.0)
    add("Assets/Audio/SFX/Weapons/weapon_gl40.wav", _gl40)
    def _reload(n: int) -> np.ndarray:
        t = _t(n)
        c1 = _bp(_white(n), 950, 4800) * np.exp(-t * 70.0) * 0.75
        slap = _tone(t, [(640, 0.30), (1820, 0.16)]) * np.exp(-t * 55.0)
        bolt = np.zeros(n)
        seg = int(0.13 * SR)
        lt = _t(seg)
        bolt_sig = (_tone(lt, [(640, 0.45), (1820, 0.25)])
                    + _bp(_white(seg), 1600, 6200) * 0.65) * np.exp(-lt * 55.0)
        bolt += _burst(n, bolt_sig, 0.16)
        latch_seg = int(0.08 * SR)
        latch = _burst(n, _bp(_white(latch_seg), 2000, 6500) * np.exp(-_t(latch_seg) * 110.0) * 0.45, 0.30)
        t2 = np.maximum(t - 0.16, 0.0)
        sweep = np.where(t >= 0.16, _sweep(t2, 900.0, 2000.0, 40.0, 0.22), 0.0)
        return _fades((c1 + slap + bolt + latch + sweep) * 0.9, 1.0, 12.0)
    add("Assets/Audio/SFX/Weapons/weapon_reload.wav", _reload)
    def _ammo(n: int) -> np.ndarray:
        t = _t(n)
        latch = _bp(_white(n), 1400, 5600) * np.exp(-t * 85.0) * 0.65
        n1 = _tone(t, [(987.8, 0.45), (1975.5, 0.15)]) * np.exp(-t * 16.0)
        t2 = np.maximum(t - 0.09, 0.0)
        n2 = np.where(t >= 0.09, _tone(t2, [(1318.5, 0.55), (2637.0, 0.18)]) * np.exp(-t2 * 12.0), 0.0)
        return _fades(latch + n1 + n2, 1.0, 14.0)
    add("Assets/Audio/SFX/Weapons/ammo_refill.wav", _ammo)
    def _payload(n: int) -> np.ndarray:
        t = _t(n)
        click = _bp(_white(n), 1200, 4600) * np.exp(-t * 95.0) * 0.75
        fw = 740.0 * np.exp(-t * 2.2) + 280.0
        whistle = np.sin(2.0 * np.pi * np.cumsum(fw) / SR) * (1.0 - np.exp(-t * 40.0)) * np.exp(-t * 4.5) * 0.28
        harm = np.sin(2.0 * np.pi * np.cumsum(fw * 2.0) / SR) * (1.0 - np.exp(-t * 40.0)) * np.exp(-t * 5.5) * 0.08
        air = _bp(_pink(n), 500, 3000) * np.exp(-t * 5.0) * 0.12
        return _fades(click + whistle + harm + air, 1.0, 16.0)
    add("Assets/Audio/SFX/Weapons/payload_drop.wav", _payload)
    def _aa(n: int) -> np.ndarray:
        t = _t(n)
        thud = _tone(t, [(62, 0.9), (124, 0.5)]) * np.exp(-t * 11.0)
        crack = _bp(_white(n), 420, 4800) * np.exp(-t * 22.0) * 1.1
        tail = _bp(_pink(n), 120, 950) * np.exp(-t * 6.5) * 0.75
        mech = _tone(t, [(2100, 0.10)]) * np.exp(-t * 140.0)
        return _fades(np.tanh((thud + crack + tail + mech) * 1.25), 1.0, 16.0)
    add("Assets/Audio/SFX/Weapons/aa_cannon.wav", _aa)

    # Combat -----------------------------------------------------------------
    add("Assets/Audio/SFX/Combat/enemy_rifle_1.wav", lambda n: _rifle(n, 1.0))
    add("Assets/Audio/SFX/Combat/enemy_rifle_2.wav", lambda n: _rifle(n, 0.91))
    def _whiz(n: int) -> np.ndarray:
        t = _t(n)
        dur = n / SR
        fw = 2800.0 * np.exp(-t * 9.5) + 420.0
        whiz = np.sin(2.0 * np.pi * np.cumsum(fw) / SR) * np.sin(np.pi * t / dur) * 0.35
        air = _bp(_white(n), 1400, 6800) * np.sin(np.pi * t / dur) * 0.55
        return _fades(whiz + air, 2.0, 10.0)
    add("Assets/Audio/SFX/Combat/bullet_whiz.wav", _whiz)
    def _armor(n: int, heavy: bool) -> np.ndarray:
        t = _t(n)
        if heavy:
            metal = _tone(t, [(310, 0.45), (595, 0.32), (980, 0.20)]) * np.exp(-t * 11.0)
            impact = _bp(_pink(n), 180, 3200) * np.exp(-t * 20.0) * 0.9
        else:
            metal = _tone(t, [(540, 0.40), (1120, 0.25)]) * np.exp(-t * 18.0)
            impact = _bp(_pink(n), 420, 4600) * np.exp(-t * 28.0) * 0.8
        spark = _hp(_white(n), 3000) * np.exp(-t * 130.0) * 0.5
        return _fades(np.tanh((metal + impact + spark) * 1.2), 0.8, 14.0)
    add("Assets/Audio/SFX/Combat/armor_hit_heavy.wav", lambda n: _armor(n, True))
    add("Assets/Audio/SFX/Combat/armor_hit_light.wav", lambda n: _armor(n, False))
    def _cookoff(n: int) -> np.ndarray:
        t = _t(n)
        hiss = _bp(_pink(n), 350, 3200) * (1.0 - np.exp(-t * 14.0)) * np.exp(-t * 1.9) * 0.55
        pops = np.zeros(n)
        for pt in [0.06, 0.24, 0.41, 0.68, 0.95]:
            seg_len = int(0.032 * SR)
            lt = _t(seg_len)
            pop = (_tone(lt, [(95, 0.6)]) + _bp(_white(seg_len), 500, 4200) * 0.7) * np.exp(-lt * 55.0)
            pops += _burst(n, pop, pt)
        return _fades(np.tanh((hiss + pops) * 1.15), 1.5, 20.0)
    add("Assets/Audio/SFX/Combat/cookoff.wav", _cookoff)
    def _fire(n: int) -> np.ndarray:
        total = _long(n, 0.05)
        pink = _pink(total)
        roar = _bp(pink, 75.0, 420.0) * 1.25 + _bp(pink, 420.0, 1650.0) * 0.38
        crackle = np.zeros(total)
        for _ in range(36):
            pos = float(RNG.uniform(0.002, total / SR - 0.02))
            seg_len = int(0.008 * SR)
            lt = _t(seg_len)
            burst = _bp(_white(seg_len), 1200, 4500) * np.exp(-lt * 48.0) * float(RNG.uniform(0.18, 0.48))
            crackle += _burst(total, burst, pos)
        return _loopify(roar + crackle, 0.05)
    add("Assets/Audio/SFX/Combat/fire_loop.wav", _fire)
    def _ew(n: int) -> np.ndarray:
        tt = _t(_long(n, 0.05))
        raw = _pink(tt.size)
        snow = _bp(raw, 450.0, 5200.0) * 0.75 + _bp(raw, 120.0, 420.0) * 0.35
        hum_f = _snapped_freq(50.0, n)
        hum = np.sin(2.0 * np.pi * hum_f * tt) * 0.06
        return _loopify(snow + hum, 0.05)
    add("Assets/Audio/SFX/Combat/ew_static_loop.wav", _ew)
    def _alert_lock(n: int) -> np.ndarray:
        t = _t(n)
        gate = np.where((t % 0.14) < 0.07, 1.0, 0.0)
        s = (np.sin(2.0 * np.pi * 1380.0 * t) * 0.9 + np.sin(2.0 * np.pi * 2760.0 * t) * 0.25) * gate * 0.45
        return _fades(s, 2.0, 14.0)
    add("Assets/Audio/SFX/Combat/alert_lock.wav", _alert_lock)
    def _alert_danger(n: int) -> np.ndarray:
        t = _t(n)
        s = _tone(t, [(880, 0.5), (1320, 0.2)]) * (0.5 + 0.5 * np.sin(2.0 * np.pi * 8.0 * t)) * np.exp(-t * 3.0)
        return _fades(s, 2.0, 14.0)
    add("Assets/Audio/SFX/Combat/alert_danger.wav", _alert_danger)
    def _alert_destroy(n: int) -> np.ndarray:
        t = _t(n)
        s = _tone(t, [(1046.5, 0.5), (1568.0, 0.35)]) * np.exp(-t * 11.0)
        tick = _bp(_white(n), 1800, 6000) * np.exp(-t * 140.0) * 0.2
        return _fades(s + tick, 2.0, 14.0)
    add("Assets/Audio/SFX/Combat/alert_destroy.wav", _alert_destroy)
    def _alert_victory(n: int) -> np.ndarray:
        t = _t(n)
        s = _tone(t, [(523.25, 0.4)]) * np.exp(-t * 6.0)
        s += np.where(t >= 0.14, _tone(np.maximum(t - 0.14, 0.0), [(659.25, 0.4)]) * np.exp(-np.maximum(t - 0.14, 0.0) * 6.0), 0.0)
        s += np.where(t >= 0.28, _tone(np.maximum(t - 0.28, 0.0), [(784.0, 0.45), (1046.5, 0.28)]) * np.exp(-np.maximum(t - 0.28, 0.0) * 4.5), 0.0)
        return _fades(s, 2.0, 14.0)
    add("Assets/Audio/SFX/Combat/alert_victory.wav", _alert_victory)
    add("Assets/Audio/SFX/Combat/explosion_main.wav", lambda n: _explosion(n, False))
    add("Assets/Audio/SFX/Combat/explosion_heavy.wav", lambda n: _explosion(n, True))
    def _target_hit(n: int) -> np.ndarray:
        t = _t(n)
        ping = _tone(t, [(920, 0.55), (1840, 0.22)]) * np.exp(-t * 13.0)
        ring = _tone(t, [(460, 0.20), (1380, 0.14)]) * np.exp(-t * 9.0)
        thump = _sweep(t, 240.0, 120.0, 18.0, 0.32)
        click = _bp(_white(n), 2000, 6200) * np.exp(-t * 120.0) * 0.5
        tail = _bp(_pink(n), 400, 3200) * np.exp(-t * 10.0) * 0.35
        return _fades(ping + ring + thump + click + tail, 0.8, 10.0)
    add("Assets/Audio/SFX/Combat/target_hit.wav", _target_hit)
    def _target_kill(n: int) -> np.ndarray:
        t = _t(n)
        thump = _sweep(t, 180.0, 70.0, 16.0, 0.6)
        crack = _bp(_white(n), 1000, 5000) * np.exp(-t * 60.0) * 0.4
        n1 = _tone(t, [(880, 0.5), (1760, 0.15)]) * np.exp(-t * 14.0)
        t2 = np.maximum(t - 0.09, 0.0)
        n2 = np.where(t >= 0.09, _tone(t2, [(1318.5, 0.55), (2637, 0.16)]) * np.exp(-t2 * 11.0), 0.0)
        return _fades(np.tanh((thump + crack + n1 + n2) * 1.15), 1.0, 14.0)
    add("Assets/Audio/SFX/Combat/target_kill.wav", _target_kill)

    # Vehicles ---------------------------------------------------------------
    add("Assets/Audio/SFX/Vehicles/engine_diesel_loop.wav",
        lambda n: _engine_loop(n, 38.0, [0.42, 0.34, 0.22, 0.12], (220, 950), 0.20))
    add("Assets/Audio/SFX/Vehicles/engine_truck_loop.wav",
        lambda n: _engine_loop(n, 52.0, [0.36, 0.28, 0.18], (280, 1250), 0.18))
    def _track(n: int) -> np.ndarray:
        tt = _t(_long(n, 0.05))
        pink = _pink(tt.size)
        x = _bp(pink, 140, 680) * 0.65 + _bp(pink, 700, 2400) * 0.32
        pulse_f = _snapped_freq(3.5, n)
        x *= 0.85 + 0.15 * np.sin(2.0 * np.pi * pulse_f * tt)
        return _loopify(x, 0.05)
    add("Assets/Audio/SFX/Vehicles/track_clatter_loop.wav", _track)

    # Weather ----------------------------------------------------------------
    def _rain(n: int) -> np.ndarray:
        total = _long(n, 0.06)
        pink = _pink(total)
        sheet = _bp(pink, 260, 1800) * 0.62 + _bp(pink, 1800, 6800) * 0.42
        drops = np.zeros(total)
        for _ in range(95):
            pos = float(RNG.uniform(0.003, total / SR - 0.01))
            seg_len = int(0.006 * SR)
            lt = _t(seg_len)
            f_drop = float(RNG.uniform(1600, 4200))
            drop = (np.sin(2.0 * np.pi * f_drop * lt) * 0.15
                    + _bp(_white(seg_len), 1400, 6200) * 0.35) * np.exp(-lt * 75.0)
            drops += _burst(total, drop * float(RNG.uniform(0.15, 0.45)), pos)
        return _loopify(sheet + drops, 0.06)
    add("Assets/Audio/SFX/Weather/rain_ambient_loop.wav", _rain)
    def _thunder(n: int) -> np.ndarray:
        t = _t(n)
        crack = _bp(_white(n), 320, 4400) * np.exp(-t * 16.0) * 0.85
        rumble_raw = _lp(_pink(n), 160.0)
        swell = 0.65 + 0.35 * np.sin(2.0 * np.pi * 1.4 * t) * np.exp(-t * 0.4)
        sub = (_tone(t, [(36, 0.32), (52, 0.28), (74, 0.18)]) + rumble_raw * 1.4) * swell * (1.0 - np.exp(-t * 12.0)) * np.exp(-t * 0.95)
        return _fades(np.tanh((crack + sub) * 1.15), 2.0, 45.0)
    add("Assets/Audio/SFX/Weather/thunder_clap.wav", _thunder)

    # Race -------------------------------------------------------------------
    add("Assets/Audio/SFX/Race/gate_pass.wav", lambda n: _fades(
        _tone(_t(n), [(1046.5, 0.45), (1568.0, 0.35), (2093.0, 0.2)]) * np.exp(-_t(n) * 14.0), 1.0, 12.0))
    def _tick(n: int) -> np.ndarray:
        t = _t(n)
        tone = _tone(t, [(660.0, 0.55), (1320.0, 0.16)]) * np.exp(-t * 22.0)
        tick = _bp(_white(n), 2000, 6000) * np.exp(-t * 160.0) * 0.25
        return _fades(tone + tick, 1.0, 8.0)
    add("Assets/Audio/SFX/Race/countdown_tick.wav", _tick)
    add("Assets/Audio/SFX/Race/countdown_go.wav", lambda n: _fades(
        _tone(_t(n), [(1318.5, 0.55), (1975.5, 0.28), (2637.0, 0.18)]) * np.exp(-_t(n) * 9.0), 1.0, 16.0))

    return targets


# ---------------------------------------------------------------------- main

def main() -> None:
    targets = _targets()
    for rel in targets:
        path = os.path.join(ROOT, *rel.split("/"))
        assert os.path.exists(path), f"Missing target: {rel}"
        SPECS[rel] = _read_spec(path)

    written: list[str] = []
    for rel, recipe in sorted(targets.items()):
        path = os.path.join(ROOT, *rel.split("/"))
        spec = SPECS[rel]
        assert spec["sr"] == SR and spec["sw"] == 2, f"Unexpected source format: {rel} {spec}"
        samples = recipe(spec["frames"])
        if spec["ch"] == 1:
            samples = np.asarray(samples).reshape(-1)
        elif samples.ndim == 1:
            samples = np.column_stack([samples, samples])
        _save(path, samples, spec["peak"])
        written.append(rel)

    # Verify: format/duration/peak preserved, loops seamless, levels sane.
    warnings = 0
    for rel in written:
        path = os.path.join(ROOT, *rel.split("/"))
        spec = SPECS[rel]
        arr, sr = _load_spec(path)
        ch = 1 if arr.ndim == 1 else arr.shape[1]
        assert sr == SR and ch == spec["ch"], f"Format drift: {rel}"
        assert arr.shape[0] == spec["frames"], f"Duration drift: {rel} {arr.shape[0]} != {spec['frames']}"
        assert np.all(np.isfinite(arr)), f"Non-finite samples: {rel}"
        peak = float(np.max(np.abs(arr)))
        assert peak <= 0.96, f"Clipped peak {peak}: {rel}"
        assert abs(peak - spec["peak"]) <= 0.03, f"Peak drift {spec['peak']:.3f} -> {peak:.3f}: {rel}"
        rms = float(np.sqrt(np.mean(arr ** 2)))
        delta_db = 20.0 * np.log10(max(rms, 1e-9) / max(spec["rms"], 1e-9))
        if abs(delta_db) > 7.0:
            warnings += 1
            print(f"[WARN] RMS drift {delta_db:+.1f} dB: {rel} (old peak {spec['peak']:.3f})")
        if rel.endswith("_loop.wav"):
            pcm = np.round(arr * 32767.0).astype(np.int32)
            jump = int(np.max(np.abs(pcm[0] - pcm[-1])))
            steps = np.max(np.abs(np.diff(pcm, axis=0)), axis=1) if pcm.ndim > 1 else np.abs(np.diff(pcm))
            p99 = int(np.percentile(steps, 99.5))
            assert jump <= max(300, int(p99 * 1.2)), f"Loop seam jump={jump} p99={p99}: {rel}"
        print(f"[OK] {rel} dur={spec['frames']/SR:.2f}s peak={peak:.3f} rms_delta={delta_db:+.1f}dB")
    print(f"[PREMIUM_DONE] regenerated={len(written)} rms_warnings={warnings}")


if __name__ == "__main__":
    main()
