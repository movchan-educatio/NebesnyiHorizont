"""Rebuild Assets/Audio SFX from real studio recordings (Sonniss GDC bundles).

Every target keeps the exact contract of the file it replaces:
  * sample rate 44100, channel count, exact frame count
  * peak amplitude (the propeller idle->motor7 gradient is load-bearing)

Recipes pick a slice out of a 96 kHz/24-bit field recording, then resample,
filter, loop-crossfade and normalise into that contract.

Usage:
  python tools/pack_recorded_sfx.py            # write every recipe
  python tools/pack_recorded_sfx.py --only UI  # substring filter
  python tools/pack_recorded_sfx.py --dry      # measure only, write nothing
"""

from __future__ import annotations

import json
import os
import sys
import traceback
import wave
from dataclasses import dataclass, field

import numpy as np
import soundfile as sf
from scipy import signal
from scipy.ndimage import uniform_filter1d

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

SR = 44100
VERBOSE = "--trace" in sys.argv
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AUDIO_DIR = os.path.join(ROOT, "Assets", "Audio")
CACHE = r"C:\Users\USER_UA\AppData\Local\Temp\opencode\gdc_cache"
MANIFEST = r"C:\Users\USER_UA\AppData\Local\Temp\opencode\audio_backup_pre_premium\backup_manifest.json"
CURRENT_MANIFEST = os.path.join(CACHE, "..", "current_specs.json")


# --------------------------------------------------------------------- contract

def load_manifest() -> dict[str, dict]:
    raw = json.load(open(MANIFEST, encoding="utf-8"))
    out: dict[str, dict] = {}
    for k, v in raw.items():
        key = k.replace("\\", "/")
        if "Assets/Audio/" not in key:
            continue
        rel = key.split("Assets/Audio/", 1)[1]
        out[rel] = v
    return out


MAN = load_manifest()


def spec(rel: str) -> dict:
    if rel not in MAN:
        raise KeyError(f"no contract for {rel}")
    return MAN[rel]


# ---------------------------------------------------------------------- loading

_file_cache: dict[str, tuple[np.ndarray, int]] = {}


def load_src(name: str) -> tuple[np.ndarray, int]:
    if name in _file_cache:
        return _file_cache[name]
    path = os.path.join(CACHE, name)
    if not os.path.exists(path):
        raise FileNotFoundError(path)
    x, sr = sf.read(path, always_2d=True, dtype="float64")
    _file_cache[name] = (x, int(sr))
    return x, int(sr)


def env(x: np.ndarray, sr: int, win_ms: float = 4.0) -> np.ndarray:
    n = max(1, int(sr * win_ms / 1000.0))
    if n == 1:
        return np.abs(x)
    return uniform_filter1d(np.abs(x), size=n, mode="nearest")


def transients(x: np.ndarray, sr: int, rel: float = 0.35, gap: float = 0.30) -> list[int]:
    e = env(x, sr, 3.0)
    pk, _ = signal.find_peaks(e, height=float(e.max()) * rel, distance=max(1, int(gap * sr)))
    return [int(p) for p in pk]


def best_steady(x: np.ndarray, sr: int, dur: float, block: float = 0.25) -> int:
    """Start sample of the most stationary `dur`-second window (low RMS variance)."""
    n_block = max(1, int(block * sr))
    n_win = max(1, int(dur * sr))
    if len(x) <= n_win:
        return 0
    mono = x.mean(axis=1) if x.ndim == 2 else x
    n = len(mono) // n_block
    if n < 3:
        return 0
    blocks = mono[: n * n_block].reshape(n, n_block)
    rms = np.sqrt(np.mean(blocks ** 2, axis=1))
    per_win = max(1, int(round(dur / block)))
    if len(rms) <= per_win:
        return 0
    # rolling std over the window, penalise quiet windows slightly
    best_i, best_score = 0, np.inf
    for i in range(0, len(rms) - per_win + 1):
        seg = rms[i:i + per_win]
        score = float(np.std(seg) / (np.mean(seg) + 1e-9))
        if score < best_score:
            best_score, best_i = score, i
    return best_i * n_block


def resample(x: np.ndarray, sr: int) -> np.ndarray:
    if sr == SR:
        return x
    g = int(np.gcd(int(sr), SR))
    return signal.resample_poly(x, SR // g, sr // g, axis=0)


def hp(x: np.ndarray, f: float, order: int = 2) -> np.ndarray:
    if f <= 0:
        return x
    nyq = SR / 2
    sos = signal.butter(order, min(0.95, max(0.001, f / nyq)), btype="high", output="sos")
    return signal.sosfiltfilt(sos, x, axis=0)


def lp(x: np.ndarray, f: float, order: int = 2) -> np.ndarray:
    if f <= 0:
        return x
    nyq = SR / 2
    sos = signal.butter(order, min(0.95, max(0.001, f / nyq)), btype="low", output="sos")
    return signal.sosfiltfilt(sos, x, axis=0)


def peq(x: np.ndarray, f: float, gain_db: float, q: float = 1.0) -> np.ndarray:
    if gain_db == 0.0 or f <= 0:
        return x
    a = 10 ** (gain_db / 40.0)
    w0 = 2 * np.pi * min(f, SR / 2 * 0.95) / SR
    alpha = np.sin(w0) / (2 * q)
    b = [1 + alpha * a, -2 * np.cos(w0), 1 - alpha * a]
    den = [1 + alpha / a, -2 * np.cos(w0), 1 - alpha / a]
    return signal.lfilter(b, den, x, axis=0)


def loopify_s(x: np.ndarray, cf: int) -> np.ndarray:
    cf = min(int(cf), max(1, len(x) // 3))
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


def loopify(x: np.ndarray, cf_sec: float) -> np.ndarray:
    return loopify_s(x, int(cf_sec * SR))


def fade(x: np.ndarray, in_ms: float, out_ms: float) -> np.ndarray:
    x = np.array(x, copy=True)
    if in_ms > 0:
        n = min(int(in_ms * SR / 1000), len(x) // 3)
        if n > 1:
            w = np.linspace(0.0, 1.0, n) ** 2
            x[:n] *= w[:, None] if x.ndim == 2 else w
    if out_ms > 0:
        n = min(int(out_ms * SR / 1000), len(x) // 2)
        if n > 1:
            w = np.linspace(1.0, 0.0, n) ** 2
            x[-n:] *= w[:, None] if x.ndim == 2 else w
    return x


def fit(x: np.ndarray, frames: int, out_ms: float = 60.0) -> np.ndarray:
    if len(x) > frames:
        x = fade(x, 0.0, out_ms)[:frames]
    if len(x) < frames:
        pad = np.zeros((frames - len(x),) + x.shape[1:], dtype=x.dtype)
        x = np.concatenate([x, pad], axis=0)
    return x


def to_channels(x: np.ndarray, ch: int, width: float = 0.0, spread_ms: float = 0.0) -> np.ndarray:
    if x.ndim == 2 and x.shape[1] == 1:
        x = x.mean(axis=1)
    if ch == 1:
        return x if x.ndim == 1 else x.mean(axis=1)
    if x.ndim == 2 and x.shape[1] == ch:
        return x
    if x.ndim == 2:
        x = x.mean(axis=1)
    left = x
    right = x
    if spread_ms > 0:
        d = int(spread_ms * SR / 1000)
        right = np.concatenate([np.zeros(d), x[:-d]]) if d < len(x) else x
    if width > 0:
        mid = 0.5 * (left + right)
        side = 0.5 * (left - right) + width * 0.15 * np.gradient(left)
        left, right = mid + side, mid - side
    out = np.column_stack([left, right])
    if out.shape[0] < x.shape[0]:
        out = np.column_stack([x, x])
    return out


_RNG = np.random.default_rng(20261214)
_IR_CACHE: dict[tuple[float, int], np.ndarray] = {}


def make_ir(decay: float, seed: int) -> np.ndarray:
    key = (round(decay, 4), seed)
    if key in _IR_CACHE:
        return _IR_CACHE[key]
    rng = np.random.default_rng(seed)
    n = max(64, int(decay * SR))
    t = np.arange(n) / SR
    ir = rng.standard_normal(n) * np.exp(-t * (6.9 / max(0.02, decay)))
    ir = lp(ir, 6500.0)
    ir = hp(ir, 120.0)
    pre = int(0.008 * SR)
    if pre < n:
        ir[:pre] = 0.0
    ir /= (np.sqrt(np.sum(ir ** 2)) + 1e-12)
    _IR_CACHE[key] = ir
    return ir


def reverb(x: np.ndarray, mix: float, decay: float) -> np.ndarray:
    """Small-room reverb: the space that makes one-shots read as recorded."""
    if mix <= 0:
        return x
    if x.ndim == 1:
        wet = signal.fftconvolve(x, make_ir(decay, 11))[: len(x)]
        return x * (1.0 - 0.35 * mix) + wet * mix
    out = np.empty_like(x)
    for c in range(x.shape[1]):
        wet = signal.fftconvolve(x[:, c], make_ir(decay, 11 + c))[: len(x)]
        out[:, c] = x[:, c] * (1.0 - 0.35 * mix) + wet * mix
    return out


def compress(x: np.ndarray, threshold_db: float = -18.0, ratio: float = 3.0,
             attack_ms: float = 3.0, release_ms: float = 140.0) -> np.ndarray:
    """Linked-channel RMS compressor: raises density without touching the peak."""
    mono = x.mean(axis=1) if x.ndim == 2 else x
    e = env(mono, SR, 1.0)
    thr = 10 ** (threshold_db / 20.0)
    target = np.ones_like(e)
    over = e > thr
    target[over] = (thr / np.maximum(e[over], 1e-9)) ** (1.0 - 1.0 / ratio)
    a = float(np.exp(-1.0 / max(1.0, SR * attack_ms / 1000.0)))
    r = float(np.exp(-1.0 / max(1.0, SR * release_ms / 1000.0)))
    gain = np.empty_like(target)
    cur = 1.0
    for i in range(len(target)):
        t = target[i]
        cur = (a if t < cur else r) * cur + (1.0 - (a if t < cur else r)) * t
        gain[i] = cur
    if x.ndim == 2:
        gain = gain[:, None]
    return x * gain


def match_loudness(y: np.ndarray, target_rms: float, peak_target: float,
                   tol: float = 0.7) -> tuple[np.ndarray, float]:
    """Soft-limit the transient until the body reaches the old mix level (within 6 dB).

    A static tanh curve is used on purpose: it compresses the single-sample peak
    hardest and the decaying body least, which raises RMS *at the same peak*.
    """
    def rms_of(v: np.ndarray) -> float:
        return float(np.sqrt(np.mean(v ** 2)))

    pk = float(np.max(np.abs(y))) if y.size else 0.0
    if target_rms <= 0 or pk <= 1e-9 or rms_of(y) <= 0:
        return y, 0.0
    z = y / pk
    # after write() the file peak becomes peak_target, so this is the RMS the
    # normalised signal must have to land on the old mix level (-3 dB tolerance)
    goal = max(target_rms / max(peak_target, 1e-6) * tol, rms_of(z))
    best, best_err = z, abs(np.log(max(rms_of(z), 1e-9) / goal))
    drive = 0.0
    for g in (1.0, 1.5, 2.0, 3.0, 4.0, 6.0, 8.0, 12.0):
        w = np.tanh(z * g) / np.tanh(g)
        err = abs(np.log(max(rms_of(w), 1e-9) / goal))
        if err < best_err:
            best, best_err, drive = w, err, g
    return best * pk, drive


def write(rel: str, x: np.ndarray, frames: int, ch: int, peak: float, dry: bool) -> dict:
    x = np.asarray(x, dtype=np.float64)
    if x.ndim == 2 and x.shape[1] == 1:
        x = x[:, 0]
    if ch == 1 and x.ndim == 2:
        x = x.mean(axis=1)
    if x.ndim == 1 and ch == 2:
        x = np.column_stack([x, x])
    if len(x) != frames:
        raise RuntimeError(f"{rel}: {len(x)} samples for {frames} frames")
    if (x.ndim == 2 and x.shape[1] != ch) or (x.ndim == 1 and ch != 1):
        raise RuntimeError(f"{rel}: channel layout {x.shape} != {ch}")
    x = x - np.mean(x, axis=0, keepdims=True)
    pk = float(np.max(np.abs(x))) if x.size else 0.0
    if pk > 1e-9:
        x = x * (peak / pk)
    x = np.clip(x, -0.999, 0.999)
    pcm = np.round(x * 32767.0).astype(np.int16)
    path = os.path.join(AUDIO_DIR, rel.replace("/", os.sep))
    if not dry:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with wave.open(path, "wb") as w:
            w.setnchannels(ch)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
    # loop seam: boundary step compared with the median sample-to-sample step
    step = float(np.max(np.abs(x[0] - x[-1])))
    diffs = np.abs(np.diff(x, axis=0))
    typical = float(np.median(diffs)) if diffs.size else 0.0
    seam_ratio = step / (typical + 1e-9)
    return {
        "frames": len(pcm),
        "peak": float(np.max(np.abs(x))),
        "rms": float(np.sqrt(np.mean(x ** 2))),
        "seam": seam_ratio,
        "dc": float(np.mean(x)),
    }


# ---------------------------------------------------------------------- recipes

@dataclass
class R:
    src: str
    mode: str = "one"            # one | loop
    start: float | None = None   # explicit slice start in source seconds
    dur: float | None = None     # slice length in source seconds
    transient: dict = field(default_factory=dict)  # {rel, index, pre, post, gap}
    steady: float | None = None  # pick most stationary window of this length
    rate: float = 1.0            # varispeed (source played faster if >1)
    hp: float = 0.0
    lp: float = 0.0
    gains: list = field(default_factory=list)       # [(freq, db, q), ...]
    gain_db: float = 0.0
    in_ms: float = 1.0
    out_ms: float = 25.0
    cf: float = 0.05             # loop crossfade seconds
    width: float = 0.0
    spread_ms: float = 0.0
    layers: list = field(default_factory=list)      # [(R, gain_db), ...]
    trim_silence: bool = True
    reverse: bool = False
    drive: float = 0.0           # soft saturation amount (0 = off), fattens one-shots
    loudness: bool = True        # compress one-shots up to the old mix RMS
    verb: float = 0.0            # reverb send (0..1)
    verb_decay: float = 0.45     # reverb tail seconds
    note: str = ""


def slice_src(r: R, need_sec: float | None = None) -> np.ndarray:
    x, sr = load_src(r.src)
    mono = x.mean(axis=1) if x.ndim == 2 else x
    if r.transient:
        idxs = transients(mono, sr, r.transient.get("rel", 0.35), r.transient.get("gap", 0.3))
        k = int(r.transient.get("index", 0))
        if not idxs:
            raise RuntimeError(f"no transient in {r.src}")
        k = max(0, len(idxs) + k) if k < 0 else min(k, len(idxs) - 1)
        pre = r.transient.get("pre", 0.01)
        post = r.transient.get("post", 0.5)
        a = max(0, idxs[k] - int(pre * sr))
        b = min(len(x), idxs[k] + int(post * sr))
        if VERBOSE:
            print(f'    [transient] {os.path.basename(r.src)}: {len(idxs)} hits, '
                  f'picked #{k} at {idxs[k]/sr:.3f}s of {len(x)/sr:.2f}s')
    elif r.steady:
        want = max(r.steady, need_sec or 0.0)
        a = best_steady(x, sr, min(want, len(x) / sr))
        b = min(len(x), a + int((want + 0.4) * sr))
    else:
        a = int((r.start or 0.0) * sr)
        dur = r.dur if r.dur is not None else need_sec
        b = len(x) if dur is None else min(len(x), a + int(dur * sr))
    y = x[a:b]
    if r.trim_silence and not r.steady:
        y = _trim(mono[a:b], y, sr)
    return y


def _trim(mono: np.ndarray, y: np.ndarray, sr: int) -> np.ndarray:
    e = env(mono, sr, 5.0)
    thr = max(1e-4, float(e.max()) * 10 ** (-55 / 20))
    nz = np.nonzero(e > thr)[0]
    if nz.size == 0:
        return y
    pad = int(0.003 * sr)
    a = max(0, int(nz[0]) - pad)
    b = min(len(y), int(nz[-1]) + pad)
    return y[a:b]


def render_one(r: R, ch: int, need_sec: float | None = None) -> np.ndarray:
    y = slice_src(r, need_sec)
    if r.reverse:
        y = y[::-1].copy()
    if r.rate != 1.0:
        idx = np.arange(0, len(y), r.rate)
        if y.ndim == 2:
            y = np.column_stack([np.interp(idx, np.arange(len(y)), y[:, c]) for c in range(y.shape[1])])
        else:
            y = np.interp(idx, np.arange(len(y)), y)
    _, sr = load_src(r.src)
    y = resample(y, sr)
    if r.hp:
        y = hp(y, r.hp)
    if r.lp:
        y = lp(y, r.lp)
    for f, g, q in r.gains:
        y = peq(y, f, g, q)
    if r.drive > 0:
        g = 1.0 + 6.0 * r.drive
        y = np.tanh(y * g) / np.tanh(g)
    if r.gain_db:
        y *= 10 ** (r.gain_db / 20.0)
    y = to_channels(y, ch, r.width, r.spread_ms)
    return y


def build(rel: str, r: R, dry: bool) -> dict:
    sp = spec(rel)
    frames, ch, peak = int(sp["frames"]), int(sp["ch"]), float(sp["peak"])
    need = frames / SR + (r.cf if r.mode == "loop" else 0.0) + 0.05
    if r.mode == "loop":
        y = render_one(r, ch, need)
        if len(y) < frames + int(r.cf * SR):
            raise RuntimeError(f"source too short for loop: {len(y)} < {frames + int(r.cf * SR)}")
        y = loopify(y, r.cf)
    else:
        y = render_one(r, ch, need)
        y = fade(y, r.in_ms, r.out_ms)
    y = fit(y, frames, max(40.0, r.out_ms))
    if r.layers:
        for lr, ldb in r.layers:
            ly = render_one(lr, ch, need)
            ly = fade(ly, lr.in_ms, lr.out_ms)
            ly = fit(ly, frames, 80.0)
            lpk = float(np.max(np.abs(ly))) or 1.0
            y = y + ly * (10 ** (ldb / 20.0)) / lpk
    if r.mode == "one" and r.verb > 0:
        y = reverb(y, r.verb, r.verb_decay)
    if r.loudness:
        y, _ratio = match_loudness(y, float(sp["rms"]), peak)
    stats = write(rel, y, frames, ch, peak, dry)
    return {**stats, "rel": rel, "target_peak": peak, "target_rms": float(sp["rms"])}


# ------------------------------------------------------------------------ table

UI = "SFX/UI/"
RECIPES: dict[str, R] = {
    # --- UI: real interface recordings, cut at the transient ------------------
    "SFX/UI/ui_click.wav": R("Ratchet Clicking, Spin Once To Slow, Spin Twice To Slow, Spin Intermittent.wav", transient={"rel": 0.30, "index": 1, "pre": 0.002, "post": 0.15}, hp=500, lp=13000, out_ms=8),
    "SFX/UI/ui_hover.wav": R("FUI Navigation Swipe-2.wav", hp=200, lp=12000, out_ms=10),
    "SFX/UI/ui_toggle_on.wav": R("UIMisc_User Interface Vocalisation, Robotic, Futuristic,_344 Audio_Organic User Interface_16.wav", lp=14000, out_ms=35),
    "SFX/UI/ui_toggle_off.wav": R("UIMisc_User Interface Vocalisation, Robotic, Futuristic,_344 Audio_Organic User Interface_16.wav", reverse=True, lp=12000, out_ms=35),
    "SFX/UI/ui_back.wav": R("W_a_P_Sci_Fi_Hit_3.wav", hp=120, out_ms=30),
    "SFX/UI/ui_confirm.wav": R("FUI Hologram Ping Tone Echoed-2.wav", hp=80, out_ms=90),
    "SFX/UI/ui_error.wav": R("UIMisc_User Interface Vocalisation, Robotic, Futuristic,_344 Audio_Organic User Interface_33.wav", lp=9000, out_ms=45),
    "menu_click.wav": R("Ratchet Clicking, Spin Once To Slow, Spin Twice To Slow, Spin Intermittent.wav", transient={"rel": 0.30, "index": 0, "pre": 0.003, "post": 0.20}, hp=180, lp=10000, out_ms=14, width=0.7),

    # --- Drone ---------------------------------------------------------------
    "SFX/Drone/mode_switch.wav": R("Bluezone_BC0277_cartridge_case_handling_018.wav", transient={"rel": 0.5, "index": 1, "pre": 0.005, "post": 0.1}, hp=400, out_ms=8),
    "SFX/Drone/camera_switch.wav": R("Bluezone_BC0277_cartridge_case_handling_018.wav", transient={"rel": 0.35, "index": 0, "pre": 0.004, "post": 0.12}, hp=300, out_ms=10),
    "SFX/Drone/drone_crash.wav": R("Quadcopter DKII Take Off Fly Around Crash Int 01.wav", transient={"rel": 0.5, "index": -1, "pre": 0.06, "post": 1.6}, lp=15000, out_ms=120),
    "SFX/Drone/wind_loop.wav": R("Wind, Interior, Rooftop, Soft, Whoosh.wav", mode="loop", steady=3.0, cf=0.08, lp=9000, hp=60, gains=[(400, 2.0, 0.7)]),
    "SFX/Drone/propwash_loop.wav": R("Quadcopter YTG Fly By Slow Ext 2.wav", mode="loop", steady=2.4, cf=0.08, lp=7000, hp=50, gains=[(180, 3.0, 0.8)]),

    # --- Weapons -------------------------------------------------------------
    "SFX/Weapons/weapon_shotgun.wav": R("Rifled Flintlock Pistol M1820 - FIRING - Close - MS Decoded - VP88.wav", transient={"rel": 0.6, "index": 0, "pre": 0.006, "post": 0.85}, lp=15000, out_ms=40),
    "SFX/Weapons/weapon_mg.wav": R("Glock 17 - FIRING - Take 1 - 20m In Front - AB - MKH8020.wav", transient={"rel": 0.5, "index": 2, "pre": 0.004, "post": 0.4}, lp=18000, out_ms=25),
    "SFX/Weapons/weapon_gl40.wav": R("Bluezone_BC0277_weapon_smoke_grenade_launcher_003.wav", transient={"rel": 0.45, "index": 0, "pre": 0.01, "post": 0.8}, lp=15000, out_ms=40),
    "SFX/Weapons/weapon_reload.wav": R("Ratchet Clicking, Spin Once To Slow, Spin Twice To Slow, Spin Intermittent.wav", transient={"rel": 0.4, "index": 1, "pre": 0.01, "post": 0.5}, hp=250, out_ms=30),
    "SFX/Weapons/ammo_refill.wav": R("Ratchet Clicking, Spin Once To Slow, Spin Twice To Slow, Spin Intermittent.wav", transient={"rel": 0.35, "index": 3, "pre": 0.01, "post": 0.45}, hp=300, out_ms=30),
    "SFX/Weapons/payload_drop.wav": R("W_a_P_Epic_Whoosh_8.wav", hp=120, rate=0.9, out_ms=60),
    "SFX/Weapons/aa_cannon.wav": R("GS broadside 001.wav", transient={"rel": 0.5, "index": 0, "pre": 0.008, "post": 0.55}, lp=16000, out_ms=25, verb=0.26, verb_decay=0.7),

    # --- Combat --------------------------------------------------------------
    "SFX/Combat/explosion_main.wav": R("Bluezone_BC0277_explosion_urban_004_02.wav", lp=17000, out_ms=160, verb=0.30, verb_decay=0.9,
                                       layers=[(R("GS cannonball impact 005.wav", lp=14000, out_ms=120), -12.0)]),
    "SFX/Combat/explosion_heavy.wav": R("Bluezone_BC0277_explosion_urban_004_02.wav", rate=0.82, lp=16000, out_ms=260, verb=0.30, verb_decay=1.2,
                                        layers=[(R("Impact 038.wav", rate=0.8, lp=12000, out_ms=200), -6.0),
                                                (R("GS cannonball impact 005.wav", rate=0.75, lp=12000, out_ms=200), -10.0)]),
    "SFX/Combat/target_hit.wav": R("outer_cogwheel_single_hammer_impacts_NTG2 + C417_12.wav", hp=180, out_ms=20, verb=0.12, verb_decay=0.22),
    "SFX/Combat/target_kill.wav": R("Impact 045.wav", lp=17000, out_ms=70, verb=0.20, verb_decay=0.4,
                                    layers=[(R("METLMvmt_Metal Rattle 11_JSE_MM_Mono.wav", transient={"rel": 0.5, "index": 0, "pre": 0.005, "post": 0.5}, hp=300), -8.0)]),
    "SFX/Combat/enemy_rifle_1.wav": R("Glock 17 - FIRING - Take 1 - 20m In Front - AB - MKH8020.wav", transient={"rel": 0.45, "index": 5, "pre": 0.004, "post": 0.35}, lp=14000, out_ms=30, verb=0.24, verb_decay=0.45),
    "SFX/Combat/enemy_rifle_2.wav": R("Glock 17 - FIRING - Take 1 - 20m In Front - AB - MKH8020.wav", transient={"rel": 0.45, "index": 9, "pre": 0.004, "post": 0.35}, rate=1.06, lp=12000, out_ms=30, verb=0.26, verb_decay=0.55),
    "SFX/Combat/bullet_whiz.wav": R("W_a_P_Sci_Fi_Hit_3.wav", hp=900, lp=15000, out_ms=25),
    "SFX/Combat/armor_hit_heavy.wav": R("GS cannonball impact 005.wav", lp=13000, rate=1.2, out_ms=60, verb=0.18, verb_decay=0.45),
    "SFX/Combat/armor_hit_light.wav": R("DESTRCrsh_Smashing a ceramics tile on concrete  exterior_Eneas Mentzel_Debris & Rubble_04.wav", hp=300, lp=16000, out_ms=25, verb=0.14, verb_decay=0.25),
    "SFX/Combat/cookoff.wav": R("FRWKComr_InsJ_Fireworks_Multi_Close_01-04-Crackle.wav", transient={"rel": 0.5, "index": 0, "pre": 0.02, "post": 1.5}, hp=120, out_ms=90, verb=0.18, verb_decay=0.6),
    "SFX/Combat/fire_loop.wav": R("Campfire.wav", mode="loop", steady=2.8, cf=0.12, hp=90, lp=11000),
    "SFX/Combat/ew_static_loop.wav": R("UIGlitch_Radio Static-LW Radio Static_RogueWaves_GlitchGrains_11.wav", mode="loop", steady=2.4, cf=0.06, hp=300, lp=9000),
    "SFX/Combat/alert_lock.wav": R("SCIAlrm_Simple Alarm Medium 07_JSE_FI.wav", lp=15000, out_ms=35),
    "SFX/Combat/alert_danger.wav": R("SCIAlrm_Simple Alarm Medium 07_JSE_FI.wav", rate=0.82, lp=12000, out_ms=45),
    "SFX/Combat/alert_destroy.wav": R("SCIAlrm_Simple Alarm Medium 07_JSE_FI.wav", rate=1.28, lp=14000, out_ms=30),
    "SFX/Combat/alert_victory.wav": R("UIAlert_Confirm Access Granted 02_JSE_FI.wav", out_ms=90, verb=0.15, verb_decay=0.4),

    # --- Vehicles ------------------------------------------------------------
    "SFX/Vehicles/engine_diesel_loop.wav": R("Strv 121 - t9 - ONBRD - FAST - Drive Various - EXHAUST - Center - DPA4062.wav", mode="loop", steady=2.2, cf=0.07, lp=9000, hp=35, gains=[(90, 4.0, 0.8)]),
    "SFX/Vehicles/engine_truck_loop.wav": R("VEHTruck_Unimog ONBOARD Steady 2400 rpm EXHAUST_DRCA_UNIM_MKH8040.wav", mode="loop", steady=2.0, cf=0.07, lp=8000, hp=40, gains=[(110, 3.5, 0.9)]),
    "SFX/Vehicles/track_clatter_loop.wav": R("CHAINMvmt_InsJ_Chains_Metal_Movement_Distant_Moderate_02-01.wav", mode="loop", steady=2.0, cf=0.06, hp=180, lp=12000,
                                             layers=[(R("METLMvmt_Metal Rattle 11_JSE_MM_Mono.wav", mode="loop", steady=2.0, cf=0.06, hp=250), -9.0)]),

    # --- Weather -------------------------------------------------------------
    "SFX/Weather/rain_ambient_loop.wav": R("RAINVege_InsJ_Ambience_Rain_Moderate_02_LOOP.wav", mode="loop", steady=3.4, cf=0.10, hp=150, lp=13000),
    "SFX/Weather/thunder_clap.wav": R("THUN_InsJ_Thunder_Very-Close_Rain_03.wav", transient={"rel": 0.5, "index": 0, "pre": 0.05, "post": 3.8}, lp=12000, out_ms=200, verb=0.22, verb_decay=1.1),

    # --- Race ----------------------------------------------------------------
    "SFX/Race/countdown_tick.wav": R("FUI Hologram Ping Tone Echoed-2.wav", rate=1.35, hp=200, out_ms=40),
    "SFX/Race/countdown_go.wav": R("UIAlert_Confirm Access Granted 02_JSE_FI.wav", rate=1.15, out_ms=80),
    "SFX/Race/gate_pass.wav": R("W_a_P_Epic_Whoosh_8.wav", hp=400, rate=1.4, out_ms=40),
}

# kept as-is (BLHeli ESC beeps are literally square-wave tones; the synth is exact)
KEEP = {
    "SFX/Drone/esc_arm.wav",
    "SFX/Drone/esc_disarm.wav",
}


# ------------------------------------------------------------------ propellers

PROP_SRC = "Quadcopter YTG Start Idle Take Off Maneuver Land Onboard Ext.wav"
PROP_CF = 0.09  # raw files are exactly 90 ms longer than the looped ones

_windows: dict[str, list[tuple[float, float, float]]] = {}


def blade_freq(seg: np.ndarray, sr: int) -> float:
    """Dominant rotor repetition rate (Hz) via normalised autocorrelation."""
    y = seg - float(np.mean(seg))
    if len(y) > sr:
        y = y[:sr]
    if len(y) < 512:
        return 0.0
    y = y * np.hanning(len(y))
    ac = signal.fftconvolve(y, y[::-1], mode="full")[len(y) - 1:]
    if ac[0] <= 0:
        return 0.0
    ac = ac / ac[0]
    # 30..260 Hz covers every RPM the game maps; a wider window picks up
    # harmonics and near-silent noise windows as absurd 500 Hz "blade rates".
    lo = max(1, int(sr / 260))
    hi = min(len(ac) - 2, int(sr / 30))
    if hi <= lo + 2:
        return 0.0
    i = int(np.argmax(ac[lo:hi])) + lo
    a, b, c = ac[i - 1], ac[i], ac[i + 1]
    den = a - 2 * b + c
    off = 0.5 * (a - c) / den if abs(den) > 1e-12 else 0.0
    return float(sr / (i + off))


def prop_windows(src: str) -> list[tuple[float, float, float]]:
    """(time, blade_hz, rms) for every 1 s slice, 0.25 s hop."""
    if src in _windows:
        return _windows[src]
    x, sr = load_src(src)
    mono = x.mean(axis=1) if x.ndim == 2 else x
    dur = len(mono) / sr
    rows: list[tuple[float, float, float]] = []
    for t in np.arange(0.0, max(0.0, dur - 1.0), 0.25):
        seg = mono[int(t * sr):int((t + 1.0) * sr)]
        rms = float(np.sqrt(np.mean(seg ** 2)))
        f = blade_freq(seg, sr)
        if 25.0 < f < 900.0 and rms > 0:
            rows.append((float(t), f, rms))
    _windows[src] = rows
    return rows


# Blade-pass frequencies the game mix was tuned around (see the old synth
# generator).  Keeping this curve means Motor.gd's crossfade timing, the pitch
# climb with throttle and the per-stage peak gradient all stay untouched.
PROP_HZ = {"idle": 46.0, "motor1": 58.0, "motor2": 70.0, "motor3": 85.0,
           "motor4": 102.0, "motor5": 123.0, "motor6": 147.0, "motor7": 176.0}

_anchor: tuple[float, float, float] | None = None


def prop_anchor(rows: list[tuple[float, float, float]]) -> tuple[float, float, float]:
    """Steadiest high-RPM plateau: the cleanest take to varispeed down from."""
    global _anchor
    if _anchor is not None:
        return _anchor
    if not rows:
        raise RuntimeError("no usable propeller windows")
    rms_med = float(np.median([r[2] for r in rows]))
    rms_hi = float(np.max([r[2] for r in rows]))
    good = [r for r in rows if r[2] > rms_hi * 0.45]
    if not good:
        good = list(rows)
    f_max = max(r[1] for r in good)
    band = [r for r in good if r[1] >= 0.65 * f_max] or good
    best, best_score = band[0], np.inf
    for i, r in enumerate(rows):
        if r not in band:
            continue
        prev = rows[i - 1] if i > 0 else r
        nxt = rows[i + 1] if i + 1 < len(rows) else r
        dev = (abs(prev[1] - r[1]) + abs(nxt[1] - r[1])) / (r[1] + 1e-6)
        level = abs(np.log(r[2] / max(rms_med, 1e-9)))
        score = dev + 0.10 * level
        if score < best_score:
            best, best_score = r, score
    _anchor = best
    return best


def prop_build(name: str, stage: int, dry: bool) -> dict:
    raw_rel = f"SFX/Propellers/{name}.wav"
    loop_rel = f"SFX/Propellers/looped/{name}_loop.wav"
    srsp, lsp = spec(raw_rel), spec(loop_rel)
    frames, ch = int(srsp["frames"]), int(srsp["ch"])
    x, sr = load_src(PROP_SRC)
    rows = prop_windows(PROP_SRC)
    anchor = prop_anchor(rows)
    target = PROP_HZ[name]
    rate = max(0.20, min(2.0, target / anchor[1]))
    need_out = frames + int(0.30 * SR)
    src_need = int(need_out * rate * sr / SR) + 64
    a = int(anchor[0] * sr)
    a = max(0, min(a, len(x) - src_need))
    seg = x[a:a + src_need]
    seg = resample(seg, sr)
    if rate != 1.0:
        idx = np.arange(0.0, len(seg) / rate, 1.0)
        if seg.ndim == 2:
            seg = np.column_stack([np.interp(idx, np.arange(len(seg)), seg[:, c])
                                   for c in range(seg.shape[1])])
        else:
            seg = np.interp(idx, np.arange(len(seg)), seg)
    # light stage voicing: quiet, dark idle -> open, bright full throttle
    if stage <= 1:
        seg = lp(seg, 4200)
        seg = hp(seg, 42)
        seg = peq(seg, 95, 3.5, 0.8)
    elif stage <= 4:
        seg = lp(seg, 9000)
        seg = hp(seg, 45)
        seg = peq(seg, 120, 2.0, 0.8)
    else:
        seg = lp(seg, 16000)
        seg = hp(seg, 50)
        seg = peq(seg, 150, 1.5, 0.9)
    mat = seg.mean(axis=1) if (ch == 1 and seg.ndim == 2) else seg
    mat = fit(mat, frames, 0.0)
    # Keep the old idle->motor7 density gradient: peaks are fixed by contract,
    # so a touch of soft saturation compensates where the real take is peakier.
    mat, _ = match_loudness(mat, float(srsp["rms"]), float(srsp["peak"]), tol=0.95)
    stats_raw = write(raw_rel, mat, frames, ch, float(srsp["peak"]), dry)
    cf_n = len(mat) - int(lsp["frames"])
    if cf_n < 64:
        raise RuntimeError(f"raw/loop frame mismatch for {name}: cf={cf_n}")
    looped = loopify_s(mat, cf_n)
    looped = fit(looped, int(lsp["frames"]), 0.0)
    stats_loop = write(loop_rel, looped, int(lsp["frames"]), ch, float(lsp["peak"]), dry)
    return {"stage": stage, "raw": stats_raw, "loop": stats_loop,
            "t": anchor[0], "hz": anchor[1], "target": target, "rate": rate}


def build_propellers(dry: bool) -> int:
    problems = 0
    for stage in range(8):
        name = "idle" if stage == 0 else f"motor{stage}"
        try:
            st = prop_build(name, stage, dry)
            raw = st["raw"]["rms"]
            lp_ = st["loop"]["rms"]
            print(f'{"Propellers/" + name:48s} stage={st["stage"]} t={st["t"]:5.1f}s '
                  f'src={st["hz"]:5.1f}Hz -> {st["target"]:5.1f}Hz x{st["rate"]:.2f} '
                  f'raw_rms={raw:.4f} loop_rms={lp_:.4f} '
                  f'seam={st["loop"]["seam"]:.2f}x', flush=True)
        except Exception as exc:  # noqa: BLE001
            problems += 1
            print(f'Propellers/{name:36s} ERROR {type(exc).__name__}: {exc}', flush=True)
    return problems


def main() -> None:
    dry = "--dry" in sys.argv
    only = None
    if "--only" in sys.argv:
        only = sys.argv[sys.argv.index("--only") + 1]
    verbose = "--trace" in sys.argv
    rels = [r for r in RECIPES if only is None or only.lower() in r.lower()]
    rels.sort()
    problems = rms_warn = 0
    if "--props" in sys.argv:
        problems += build_propellers(dry)
    for rel in rels:
        try:
            st = build(rel, RECIPES[rel], dry)
            d_rms = 20 * np.log10(max(st["rms"], 1e-9) / max(st["target_rms"], 1e-9))
            loop = RECIPES[rel].mode == "loop"
            flag = ""
            if abs(d_rms) >= 6:
                flag = "  <-- RMS SHIFT"
                rms_warn += 1
            if loop and st["seam"] > 300:
                flag += "  <-- SEAM"
                rms_warn += 1
            print(f'{rel:48s} {st["frames"]:7d}f pk={st["peak"]:.3f} rms={st["rms"]:.3f} '
                  f'dRMS={d_rms:+5.1f}dB seam={st["seam"]:6.0f}x{flag}', flush=True)
        except Exception as exc:  # noqa: BLE001
            problems += 1
            print(f"{rel:48s} ERROR {type(exc).__name__}: {exc}", flush=True)
            if verbose:
                traceback.print_exc()
    print(f"[PACK_DONE] written={0 if dry else len(rels)} errors={problems} warnings={rms_warn} dry={dry}")


if __name__ == "__main__":
    main()
