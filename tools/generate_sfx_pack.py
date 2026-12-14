#!/usr/bin/env python3
"""Studio-grade DSP Sound Effects Generator for Sky Horizon (Nebesnyi Horizont).

Generates all 60 WAV assets (44.1 kHz, 16-bit mono PCM) expected by
combat/sfx.gd, drone/Motor.gd, and autoloads/Audio.gd with multi-layered
physical modeling, convolution reverb, soft-clip saturation, and seamless
circular crossfade looping.
"""

import os
import wave
import numpy as np
from scipy import signal

SR = 44100
RNG = np.random.default_rng(20261214)


def write_wav(rel_path: str, samples: np.ndarray, target_peak: float = 0.88) -> None:
    os.makedirs(os.path.dirname(rel_path), exist_ok=True)
    x = np.asarray(samples, dtype=np.float64)
    x = np.nan_to_num(x, nan=0.0, posinf=0.0, neginf=0.0)
    # Remove DC offset
    x = x - np.mean(x)
    peak = float(np.max(np.abs(x))) if x.size > 0 else 0.0
    if peak > 1e-9:
        x = x * (target_peak / peak)
    x = np.clip(x, -1.0, 1.0)
    pcm = (x * 32767.0).astype("<i2")
    with wave.open(rel_path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def butter_filter(x: np.ndarray, cutoff, btype: str = "low", order: int = 4) -> np.ndarray:
    nyq = 0.5 * SR
    if isinstance(cutoff, (tuple, list)):
        wn = [max(1e-4, min(0.999, c / nyq)) for c in cutoff]
    else:
        wn = max(1e-4, min(0.999, cutoff / nyq))
    sos = signal.butter(order, wn, btype=btype, output="sos")
    return signal.sosfilt(sos, x)


def soft_clip(x: np.ndarray, drive: float = 1.5) -> np.ndarray:
    return np.tanh(x * drive) / np.tanh(drive)


def outdoor_reverb(x: np.ndarray, decay_s: float = 0.45, wet: float = 0.28,
                   lp_hz: float = 3800.0) -> np.ndarray:
    ir_len = int(SR * decay_s)
    t = np.arange(ir_len) / SR
    ir = RNG.standard_normal(ir_len) * np.exp(-t * (5.5 / max(decay_s, 0.05)))
    # Add a few early outdoor reflections
    for delay_ms, gain in [(18, 0.45), (37, 0.30), (68, 0.22), (112, 0.14)]:
        idx = int(SR * delay_ms / 1000.0)
        if idx < ir_len:
            ir[idx] += gain
    ir = butter_filter(ir, lp_hz, "low", order=2)
    ir = ir / (np.sqrt(np.sum(ir ** 2)) + 1e-9)
    conv = signal.fftconvolve(x, ir, mode="full")[: len(x) + ir_len // 2]
    dry = np.zeros_like(conv)
    dry[: len(x)] = x
    return dry * (1.0 - wet) + conv * wet


def make_seamless_loop(x: np.ndarray, xfade_s: float = 0.12) -> np.ndarray:
    """Overlap-add crossfade tail onto head for a click-free seamless loop."""
    xf = min(int(SR * xfade_s), len(x) // 4)
    if xf < 16:
        return x
    body = x[:-xf].copy()
    tail = x[-xf:]
    # Equal-power cosine fade
    fade_out = np.cos(np.linspace(0.0, 0.5 * np.pi, xf))
    fade_in = np.sin(np.linspace(0.0, 0.5 * np.pi, xf))
    body[:xf] = body[:xf] * fade_in + tail * fade_out
    return body


def exp_env(n: int, attack_s: float, decay_s: float) -> np.ndarray:
    t = np.arange(n) / SR
    att = np.minimum(1.0, t / max(attack_s, 1e-5))
    dec = np.exp(-np.maximum(0.0, t - attack_s) / max(decay_s, 1e-5))
    return att * dec


def tone_burst(freqs, dur_s: float, attack_s: float = 0.004, release_s: float = 0.02,
               harmonics=(1.0, 0.25, 0.08)) -> np.ndarray:
    n = int(SR * dur_s)
    t = np.arange(n) / SR
    if isinstance(freqs, (tuple, list)):
        f_inst = np.linspace(freqs[0], freqs[1], n)
    else:
        f_inst = np.full(n, float(freqs))
    phase = 2.0 * np.pi * np.cumsum(f_inst) / SR
    y = np.zeros(n)
    for k, amp in enumerate(harmonics, 1):
        y += amp * np.sin(k * phase)
    att = np.minimum(1.0, t / max(attack_s, 1e-5))
    rel = np.minimum(1.0, (dur_s - t) / max(release_s, 1e-5))
    return y * np.clip(att, 0, 1) * np.clip(rel, 0, 1)


def fade_ends(x: np.ndarray, fade_in_s: float = 0.002, fade_out_s: float = 0.015) -> np.ndarray:
    y = x.copy()
    fi = min(int(SR * fade_in_s), len(y) // 4)
    fo = min(int(SR * fade_out_s), len(y) // 2)
    if fi > 1:
        y[:fi] *= np.linspace(0.0, 1.0, fi)
    if fo > 1:
        y[-fo:] *= np.linspace(1.0, 0.0, fo)
    return y


# =============================================================================
# 1. UI SOUNDS (7)
# =============================================================================
def gen_ui():
    base = "Assets/Audio/SFX/UI"

    # ui_click: crisp tactile avionics micro-switch
    n = int(SR * 0.055)
    t = np.arange(n) / SR
    click = butter_filter(RNG.standard_normal(n), (1800, 6200), "band") * np.exp(-t / 0.0045)
    body = np.sin(2 * np.pi * 320 * t) * np.exp(-t / 0.009)
    ping = np.sin(2 * np.pi * 2450 * t) * np.exp(-t / 0.007)
    write_wav(f"{base}/ui_click.wav", fade_ends(click * 0.9 + body * 0.45 + ping * 0.35, 0.0005, 0.008), 0.78)

    # ui_hover: ultra-clean subtle tick
    n = int(SR * 0.035)
    t = np.arange(n) / SR
    tick = butter_filter(RNG.standard_normal(n), (2600, 5500), "band") * np.exp(-t / 0.003)
    sine = np.sin(2 * np.pi * 3100 * t) * np.exp(-t / 0.005)
    write_wav(f"{base}/ui_hover.wav", fade_ends(tick * 0.5 + sine * 0.35, 0.0005, 0.006), 0.48)

    # ui_toggle_on: rising avionics switch
    s1 = tone_burst(920, 0.045, 0.002, 0.015, (1.0, 0.2))
    s2 = tone_burst(1380, 0.065, 0.002, 0.030, (1.0, 0.18, 0.06))
    y = np.zeros(int(SR * 0.115))
    y[: len(s1)] += s1 * 0.75
    y[int(SR * 0.035): int(SR * 0.035) + len(s2)] += s2
    write_wav(f"{base}/ui_toggle_on.wav", fade_ends(y, 0.001, 0.015), 0.75)

    # ui_toggle_off: falling avionics switch
    s1 = tone_burst(1150, 0.045, 0.002, 0.015, (1.0, 0.2))
    s2 = tone_burst(720, 0.065, 0.002, 0.030, (1.0, 0.18))
    y = np.zeros(int(SR * 0.115))
    y[: len(s1)] += s1 * 0.75
    y[int(SR * 0.035): int(SR * 0.035) + len(s2)] += s2
    write_wav(f"{base}/ui_toggle_off.wav", fade_ends(y, 0.001, 0.015), 0.72)

    # ui_back: clean descending sweep
    y = tone_burst((820, 460), 0.085, 0.002, 0.03, (1.0, 0.15))
    write_wav(f"{base}/ui_back.wav", fade_ends(y, 0.001, 0.015), 0.70)

    # ui_confirm: 3-note tactical confirmation
    y = np.zeros(int(SR * 0.22))
    for i, f in enumerate([660, 880, 1320]):
        st = int(SR * i * 0.045)
        b = tone_burst(f, 0.095, 0.002, 0.045, (1.0, 0.22, 0.07))
        y[st: st + len(b)] += b
    write_wav(f"{base}/ui_confirm.wav", fade_ends(y, 0.001, 0.02), 0.80)

    # ui_error: low double-pulse warning buzz
    y = np.zeros(int(SR * 0.25))
    for i, st_s in enumerate([0.0, 0.115]):
        st = int(SR * st_s)
        n = int(SR * 0.095)
        t = np.arange(n) / SR
        buzz = (signal.sawtooth(2 * np.pi * 220 * t) + 0.7 * signal.sawtooth(2 * np.pi * 238 * t))
        buzz = butter_filter(buzz, (160, 1600), "band") * exp_env(n, 0.003, 0.055)
        y[st: st + n] += buzz
    write_wav(f"{base}/ui_error.wav", fade_ends(y, 0.001, 0.02), 0.80)


# =============================================================================
# 2. DRONE & ESC SOUNDS (7)
# =============================================================================
def gen_drone():
    base = "Assets/Audio/SFX/Drone"

    # esc_arm: authentic BLHeli / Betaflight 5-beep startup + arm
    y = np.zeros(int(SR * 0.56))
    notes = [(0.00, 1046.5, 0.070), (0.08, 1174.7, 0.070), (0.16, 1318.5, 0.080),
             (0.28, 784.0, 0.090), (0.38, 1568.0, 0.145)]
    for st_s, f, dur in notes:
        st = int(SR * st_s)
        # Motor-bell timbre: strong 1st, 3rd, 5th harmonics (square-ish PWM drive)
        b = tone_burst(f, dur, 0.002, 0.012, (1.0, 0.12, 0.32, 0.06, 0.14))
        b = butter_filter(b, (400, 6800), "band")
        y[st: st + len(b)] += b
    write_wav(f"{base}/esc_arm.wav", fade_ends(y, 0.001, 0.02), 0.82)

    # esc_disarm: descending 2-tone ESC disarm + quick motor spin-down
    y = np.zeros(int(SR * 0.36))
    for st_s, f, dur in [(0.0, 1318.5, 0.085), (0.10, 784.0, 0.135)]:
        st = int(SR * st_s)
        b = tone_burst(f, dur, 0.002, 0.018, (1.0, 0.12, 0.28, 0.05))
        y[st: st + len(b)] += butter_filter(b, (350, 6000), "band")
    # Subtle spin-down whirr
    n = len(y)
    t = np.arange(n) / SR
    f_down = 280 * np.exp(-t * 4.5) + 45
    whirr = np.sin(2 * np.pi * np.cumsum(f_down) / SR) * np.exp(-t * 6.5) * 0.22
    write_wav(f"{base}/esc_disarm.wav", fade_ends(y + whirr, 0.001, 0.02), 0.80)

    # mode_switch: TX toggle switch clack + crisp telemetry chirp
    n = int(SR * 0.15)
    t = np.arange(n) / SR
    sw = butter_filter(RNG.standard_normal(n), (1500, 5800), "band") * np.exp(-t / 0.004)
    c1 = tone_burst(1760, 0.045, 0.002, 0.015, (1.0, 0.15))
    c2 = tone_burst(2349, 0.055, 0.002, 0.020, (1.0, 0.15))
    y = sw * 0.9
    y[int(SR * 0.02): int(SR * 0.02) + len(c1)] += c1 * 0.55
    y[int(SR * 0.07): int(SR * 0.07) + len(c2)] += c2 * 0.65
    write_wav(f"{base}/mode_switch.wav", fade_ends(y, 0.001, 0.015), 0.78)

    # camera_switch: VTX/relay click + soft high-tech blip
    n = int(SR * 0.12)
    t = np.arange(n) / SR
    relay = butter_filter(RNG.standard_normal(n), (1200, 4800), "band") * np.exp(-t / 0.005)
    blip = tone_burst((1400, 2100), 0.055, 0.002, 0.02, (1.0, 0.1))
    y = relay * 0.85
    y[int(SR * 0.015): int(SR * 0.015) + len(blip)] += blip * 0.55
    write_wav(f"{base}/camera_switch.wav", fade_ends(y, 0.001, 0.012), 0.76)

    # drone_crash: carbon crunch + prop snap + ground thud + brief VTX static
    n = int(SR * 0.72)
    t = np.arange(n) / SR
    thud = np.sin(2 * np.pi * np.cumsum(140 * np.exp(-t * 14) + 36) / SR) * np.exp(-t / 0.09)
    crunch = butter_filter(RNG.standard_normal(n), (450, 4200), "band") * exp_env(n, 0.002, 0.11)
    # 3 sharp prop snaps
    snaps = np.zeros(n)
    for ms, amp in [(6, 1.0), (24, 0.75), (52, 0.55)]:
        st = int(SR * ms / 1000.0)
        sn = int(SR * 0.025)
        st_t = np.arange(sn) / SR
        s_burst = butter_filter(RNG.standard_normal(sn), (1800, 7500), "band") * np.exp(-st_t / 0.004)
        snaps[st: st + sn] += s_burst * amp
    vtx_glitch = butter_filter(RNG.standard_normal(n), (2200, 6500), "band") * np.exp(-np.maximum(0, t - 0.04) / 0.18) * 0.18
    y = soft_clip(thud * 1.1 + crunch * 0.9 + snaps * 0.95 + vtx_glitch, 1.8)
    y = outdoor_reverb(y, 0.25, 0.20, 3200.0)[:n]
    write_wav(f"{base}/drone_crash.wav", fade_ends(y, 0.001, 0.05), 0.90)

    # wind_loop: organic aerodynamic rushing wind (2.5s seamless loop)
    dur = 2.65
    n = int(SR * dur)
    t = np.arange(n) / SR
    white = RNG.standard_normal(n)
    low_rush = butter_filter(white, (75, 290), "band", order=3) * (0.75 + 0.25 * np.sin(2 * np.pi * 0.4 * t))
    mid_whistle = butter_filter(RNG.standard_normal(n), (360, 1050), "band", order=3) * (0.65 + 0.35 * np.sin(2 * np.pi * 0.8 * t + 1.1))
    air_hiss = butter_filter(RNG.standard_normal(n), (1100, 3400), "band", order=2) * 0.32
    y = make_seamless_loop(low_rush * 1.15 + mid_whistle * 0.65 + air_hiss, 0.18)
    write_wav(f"{base}/wind_loop.wav", y, 0.82)

    # propwash_loop: turbulent vortex flutter (2.0s seamless loop)
    dur = 2.15
    n = int(SR * dur)
    t = np.arange(n) / SR
    flutter = 0.55 + 0.45 * np.sin(2 * np.pi * 21.0 * t + 0.6 * np.sin(2 * np.pi * 2.5 * t))
    turb = butter_filter(RNG.standard_normal(n), (140, 1450), "band", order=3) * flutter
    sub_chop = butter_filter(RNG.standard_normal(n), (55, 165), "band", order=3) * (0.6 + 0.4 * np.sin(2 * np.pi * 16.0 * t))
    y = make_seamless_loop(turb * 0.95 + sub_chop * 0.85, 0.15)
    write_wav(f"{base}/propwash_loop.wav", y, 0.84)


# =============================================================================
# 3. PROPELLER CLASSES (7) + STEPPED RPM LOOPS (8)
# =============================================================================
def synth_multirotor(dur_s: float, bpf_hz: float, n_motors: int, detune_hz: float,
                     harm_profile: list, air_band: tuple, air_gain: float,
                     whine_hz: float = 0.0, whine_gain: float = 0.0,
                     drive: float = 1.45) -> np.ndarray:
    xfade = 0.14
    n = int(SR * (dur_s + xfade))
    t = np.arange(n) / SR
    y = np.zeros(n)
    # Multi-motor phase-beating harmonics
    for m in range(n_motors):
        offset = (m - (n_motors - 1) / 2.0) * detune_hz
        # Subtle organic RPM micro-flutter
        f_mod = (bpf_hz + offset) * (1.0 + 0.004 * np.sin(2 * np.pi * (1.7 + m * 0.43) * t + m))
        ph = 2 * np.pi * np.cumsum(f_mod) / SR + m * 1.37
        for k, amp in enumerate(harm_profile, 1):
            y += (amp / n_motors) * np.sin(k * ph)
    # Aerodynamic blade chop noise modulated by BPF
    chop_env = 0.72 + 0.28 * np.sin(2 * np.pi * bpf_hz * t)
    air = butter_filter(RNG.standard_normal(n), air_band, "band", order=3) * chop_env * air_gain
    y = y + air
    if whine_hz > 0.0 and whine_gain > 0.0:
        w_ph = 2 * np.pi * whine_hz * t
        y += whine_gain * (np.sin(w_ph) + 0.35 * np.sin(1.5 * w_ph))
    y = soft_clip(y, drive)
    return make_seamless_loop(y, xfade)


def gen_propellers():
    cdir = "Assets/Audio/SFX/Propellers/classes"
    ldir = "Assets/Audio/SFX/Propellers/looped"

    # 7 distinct aircraft classes
    write_wav(f"{cdir}/micro_3in.wav", synth_multirotor(
        1.8, 340.0, 4, 5.5, [0.85, 0.70, 0.52, 0.36, 0.24, 0.16, 0.10, 0.06],
        (900, 5200), 0.34, whine_hz=3200.0, whine_gain=0.08, drive=1.5), 0.84)

    write_wav(f"{cdir}/fpv_5in.wav", synth_multirotor(
        2.0, 215.0, 4, 4.2, [0.95, 0.82, 0.62, 0.44, 0.30, 0.20, 0.14, 0.09, 0.05],
        (550, 4200), 0.40, whine_hz=2150.0, whine_gain=0.07, drive=1.65), 0.86)

    write_wav(f"{cdir}/tactical_7_10in.wav", synth_multirotor(
        2.0, 138.0, 4, 2.8, [1.0, 0.85, 0.58, 0.38, 0.24, 0.15, 0.09, 0.05],
        (320, 2800), 0.42, whine_hz=1520.0, whine_gain=0.05, drive=1.55), 0.86)

    write_wav(f"{cdir}/heavy_hex.wav", synth_multirotor(
        2.2, 82.0, 6, 1.9, [1.0, 0.90, 0.68, 0.42, 0.25, 0.15, 0.08],
        (160, 1650), 0.48, whine_hz=920.0, whine_gain=0.04, drive=1.70), 0.88)

    write_wav(f"{cdir}/vtol_wing_prop.wav", synth_multirotor(
        2.0, 118.0, 2, 1.6, [1.0, 0.72, 0.50, 0.32, 0.18, 0.10],
        (380, 3100), 0.45, whine_hz=1280.0, whine_gain=0.04, drive=1.40), 0.84)

    # jet_turbine: roaring broadband exhaust + compressor turbine whine
    xf = 0.15
    n = int(SR * (2.2 + xf))
    t = np.arange(n) / SR
    roar = butter_filter(RNG.standard_normal(n), (140, 2600), "band", order=3) * 0.95
    sub = butter_filter(RNG.standard_normal(n), (55, 180), "band", order=2) * 0.65
    turb = (np.sin(2 * np.pi * 3650 * t) * 0.22 + np.sin(2 * np.pi * 5475 * t) * 0.11 +
            np.sin(2 * np.pi * 1825 * t) * 0.14) * (0.92 + 0.08 * np.sin(2 * np.pi * 1.5 * t))
    write_wav(f"{cdir}/jet_turbine.wav", make_seamless_loop(soft_clip(roar + sub + turb, 1.4), xf), 0.86)

    # waterjet: naval USV pressurized water spray + low engine hum
    n = int(SR * (2.0 + xf))
    t = np.arange(n) / SR
    hum = (np.sin(2 * np.pi * 92 * t) + 0.6 * np.sin(2 * np.pi * 184 * t) + 0.3 * np.sin(2 * np.pi * 276 * t)) * 0.45
    spray = butter_filter(RNG.standard_normal(n), (420, 4200), "band", order=3) * (0.75 + 0.25 * np.sin(2 * np.pi * 2.2 * t))
    cav = butter_filter(RNG.standard_normal(n), (120, 480), "band", order=2) * 0.55
    write_wav(f"{cdir}/waterjet.wav", make_seamless_loop(soft_clip(hum + spray * 0.85 + cav, 1.3), xf), 0.84)

    # 8 stepped RPM loops for drone/Motor.gd
    rpm_specs = [
        ("idle_loop.wav", 92.0, 1.8, 0.22, 1.25),
        ("motor1_loop.wav", 132.0, 2.4, 0.28, 1.35),
        ("motor2_loop.wav", 174.0, 3.0, 0.34, 1.45),
        ("motor3_loop.wav", 218.0, 3.6, 0.38, 1.55),
        ("motor4_loop.wav", 268.0, 4.3, 0.42, 1.60),
        ("motor5_loop.wav", 322.0, 5.0, 0.46, 1.65),
        ("motor6_loop.wav", 382.0, 5.8, 0.50, 1.70),
        ("motor7_loop.wav", 448.0, 6.6, 0.54, 1.75),
    ]
    for fname, bpf, det, air_g, drv in rpm_specs:
        y = synth_multirotor(
            1.45, bpf, 4, det,
            [1.0, 0.80, 0.58, 0.38, 0.25, 0.16, 0.10, 0.06],
            (max(200, bpf * 1.8), min(5800, bpf * 14.0)), air_g,
            whine_hz=bpf * 9.5, whine_gain=0.05, drive=drv
        )
        write_wav(f"{ldir}/{fname}", y, 0.84)


# =============================================================================
# 4. WEAPONS (7)
# =============================================================================
def gen_weapons():
    base = "Assets/Audio/SFX/Weapons"

    # weapon_shotgun: heavy 12ga boom + sharp crack + outdoor reverb
    n = int(SR * 0.55)
    t = np.arange(n) / SR
    crack = butter_filter(RNG.standard_normal(n), (1200, 8500), "band") * np.exp(-t / 0.012)
    boom = np.sin(2 * np.pi * np.cumsum(165 * np.exp(-t * 22) + 48) / SR) * np.exp(-t / 0.065)
    blast = butter_filter(RNG.standard_normal(n), (140, 2600), "band") * np.exp(-t / 0.055)
    y = soft_clip(crack * 1.15 + boom * 1.25 + blast * 1.1, 2.2)
    y = outdoor_reverb(y, 0.42, 0.32, 3400.0)
    write_wav(f"{base}/weapon_shotgun.wav", fade_ends(y, 0.0005, 0.06), 0.92)

    # weapon_mg: tight 7.62mm punch + bolt snap
    n = int(SR * 0.22)
    t = np.arange(n) / SR
    crack = butter_filter(RNG.standard_normal(n), (1600, 9000), "band") * np.exp(-t / 0.008)
    punch = np.sin(2 * np.pi * np.cumsum(240 * np.exp(-t * 45) + 75) / SR) * np.exp(-t / 0.025)
    body = butter_filter(RNG.standard_normal(n), (260, 3200), "band") * np.exp(-t / 0.022)
    bolt = butter_filter(RNG.standard_normal(n), (2800, 6800), "band") * np.exp(-np.maximum(0, t - 0.032) / 0.006) * (t >= 0.032) * 0.4
    y = soft_clip(crack * 1.1 + punch * 1.0 + body * 0.9 + bolt, 2.0)
    y = outdoor_reverb(y, 0.22, 0.22, 4000.0)
    write_wav(f"{base}/weapon_mg.wav", fade_ends(y, 0.0005, 0.04), 0.90)

    # weapon_gl40: signature hollow 40mm THOOMP
    n = int(SR * 0.48)
    t = np.arange(n) / SR
    tube_f = 195 * np.exp(-t * 14) + 88
    thoomp = np.sin(2 * np.pi * np.cumsum(tube_f) / SR) * exp_env(n, 0.004, 0.095)
    pop = butter_filter(RNG.standard_normal(n), (180, 1400), "band") * np.exp(-t / 0.035)
    ring = np.sin(2 * np.pi * 420 * t) * np.exp(-t / 0.055) * 0.35
    y = soft_clip(thoomp * 1.35 + pop * 0.85 + ring, 1.8)
    y = outdoor_reverb(y, 0.36, 0.28, 2800.0)
    write_wav(f"{base}/weapon_gl40.wav", fade_ends(y, 0.001, 0.05), 0.90)

    # weapon_reload: 3-stage mechanical mag out -> mag in -> bolt rack
    y = np.zeros(int(SR * 0.62))
    stages = [
        (0.02, 0.08, (900, 3800), 620, 0.65),
        (0.20, 0.09, (600, 3200), 420, 0.85),
        (0.38, 0.14, (1400, 6200), 1180, 1.0),
    ]
    for st_s, dur_s, band, f_ring, amp in stages:
        st = int(SR * st_s)
        sn = int(SR * dur_s)
        tt = np.arange(sn) / SR
        clack = butter_filter(RNG.standard_normal(sn), band, "band") * np.exp(-tt / 0.014)
        metal = np.sin(2 * np.pi * f_ring * tt) * np.exp(-tt / 0.022) * 0.45
        y[st: st + sn] += (clack + metal) * amp
    write_wav(f"{base}/weapon_reload.wav", fade_ends(soft_clip(y, 1.5), 0.001, 0.03), 0.84)

    # ammo_refill: latch click + belt rattle + positive tactical chime
    y = np.zeros(int(SR * 0.50))
    for i, ms in enumerate([10, 55, 105, 160]):
        st = int(SR * ms / 1000.0)
        sn = int(SR * 0.045)
        tt = np.arange(sn) / SR
        y[st: st + sn] += butter_filter(RNG.standard_normal(sn), (1400 + i * 250, 5500), "band") * np.exp(-tt / 0.009) * 0.7
    c1 = tone_burst(784, 0.09, 0.002, 0.03, (1.0, 0.2))
    c2 = tone_burst(1175, 0.14, 0.002, 0.06, (1.0, 0.2))
    y[int(SR * 0.21): int(SR * 0.21) + len(c1)] += c1 * 0.6
    y[int(SR * 0.29): int(SR * 0.29) + len(c2)] += c2 * 0.75
    write_wav(f"{base}/ammo_refill.wav", fade_ends(y, 0.001, 0.03), 0.82)

    # payload_drop: servo latch release + short falling air whoosh
    n = int(SR * 0.34)
    t = np.arange(n) / SR
    servo = np.sin(2 * np.pi * np.linspace(1400, 950, int(SR * 0.05)) * np.arange(int(SR * 0.05)) / SR) * 0.5
    latch = butter_filter(RNG.standard_normal(n), (1800, 6000), "band") * np.exp(-np.maximum(0, t - 0.04) / 0.008) * (t >= 0.04)
    whoosh = butter_filter(RNG.standard_normal(n), (300, 1800), "band") * np.exp(-np.maximum(0, t - 0.05) / 0.11) * (t >= 0.05) * 0.45
    y = latch * 0.9 + whoosh
    y[: len(servo)] += servo * np.linspace(1.0, 0.2, len(servo))
    write_wav(f"{base}/payload_drop.wav", fade_ends(y, 0.001, 0.03), 0.82)

    # aa_cannon: heavy 23mm/30mm autocannon
    n = int(SR * 0.45)
    t = np.arange(n) / SR
    boom = np.sin(2 * np.pi * np.cumsum(135 * np.exp(-t * 18) + 42) / SR) * np.exp(-t / 0.085)
    snap = butter_filter(RNG.standard_normal(n), (600, 5200), "band") * np.exp(-t / 0.022)
    tail = butter_filter(RNG.standard_normal(n), (90, 950), "band") * np.exp(-t / 0.09)
    y = soft_clip(boom * 1.3 + snap * 1.1 + tail * 0.9, 2.3)
    y = outdoor_reverb(y, 0.45, 0.35, 2600.0)
    write_wav(f"{base}/aa_cannon.wav", fade_ends(y, 0.0005, 0.06), 0.92)


# =============================================================================
# 5. COMBAT & EXPLOSIONS (16)
# =============================================================================
def gen_combat():
    base = "Assets/Audio/SFX/Combat"

    # explosion_main: punchy tactical explosion
    n = int(SR * 1.35)
    t = np.arange(n) / SR
    shock = butter_filter(RNG.standard_normal(n), (900, 7500), "band") * np.exp(-t / 0.015)
    sub = np.sin(2 * np.pi * np.cumsum(110 * np.exp(-t * 8.5) + 32) / SR) * np.exp(-t / 0.22)
    fireball = butter_filter(RNG.standard_normal(n), (65, 900), "band") * exp_env(n, 0.008, 0.34)
    debris = butter_filter(RNG.standard_normal(n), (1200, 4800), "band") * np.exp(-np.maximum(0, t - 0.06) / 0.42) * (t >= 0.06) * 0.32
    y = soft_clip(shock * 1.2 + sub * 1.4 + fireball * 1.25 + debris, 2.4)
    y = outdoor_reverb(y, 0.75, 0.38, 2200.0)[: int(SR * 1.65)]
    write_wav(f"{base}/explosion_main.wav", fade_ends(y, 0.0005, 0.12), 0.94)

    # explosion_heavy: massive warhead / ammo-rack blast
    n = int(SR * 1.95)
    t = np.arange(n) / SR
    shock = butter_filter(RNG.standard_normal(n), (700, 6800), "band") * np.exp(-t / 0.022)
    sub = np.sin(2 * np.pi * np.cumsum(92 * np.exp(-t * 5.2) + 26) / SR) * np.exp(-t / 0.38)
    roar = butter_filter(RNG.standard_normal(n), (45, 720), "band") * exp_env(n, 0.015, 0.58)
    # Shrapnel & secondary crackles
    shrap = butter_filter(RNG.standard_normal(n), (1400, 5600), "band") * np.exp(-np.maximum(0, t - 0.08) / 0.68) * (t >= 0.08) * 0.38
    y = soft_clip(shock * 1.25 + sub * 1.55 + roar * 1.35 + shrap, 2.6)
    y = outdoor_reverb(y, 1.05, 0.42, 1800.0)[: int(SR * 2.35)]
    write_wav(f"{base}/explosion_heavy.wav", fade_ends(y, 0.0005, 0.18), 0.95)

    # target_hit: crisp double-transient hitmarker
    n = int(SR * 0.11)
    t = np.arange(n) / SR
    t1 = np.sin(2 * np.pi * 2350 * t) * np.exp(-t / 0.009)
    t2 = np.sin(2 * np.pi * 3900 * t) * np.exp(-np.maximum(0, t - 0.014) / 0.008) * (t >= 0.014)
    snap = butter_filter(RNG.standard_normal(n), (2200, 7500), "band") * np.exp(-t / 0.005)
    write_wav(f"{base}/target_hit.wav", fade_ends(t1 * 0.8 + t2 * 0.7 + snap * 0.6, 0.0005, 0.015), 0.86)

    # target_kill: hitmarker + deep confirm thump + ascending chime
    y = np.zeros(int(SR * 0.34))
    n_h = int(SR * 0.12)
    th = np.arange(n_h) / SR
    y[:n_h] += np.sin(2 * np.pi * 2400 * th) * np.exp(-th / 0.01) * 0.7
    y[:n_h] += np.sin(2 * np.pi * np.cumsum(190 * np.exp(-th * 22) + 65) / SR) * np.exp(-th / 0.05) * 0.85
    ch = tone_burst((880, 1320), 0.22, 0.004, 0.09, (1.0, 0.25, 0.08))
    y[int(SR * 0.05): int(SR * 0.05) + len(ch)] += ch * 0.75
    write_wav(f"{base}/target_kill.wav", fade_ends(y, 0.0005, 0.04), 0.88)

    # enemy_rifle_1 & enemy_rifle_2: two AK-style rifle shots
    for idx, (f0, dur, rev) in enumerate([(260, 0.26, 0.28), (225, 0.28, 0.32)], 1):
        n = int(SR * dur)
        t = np.arange(n) / SR
        crack = butter_filter(RNG.standard_normal(n), (1500, 8800), "band") * np.exp(-t / 0.009)
        body = np.sin(2 * np.pi * np.cumsum(f0 * np.exp(-t * 40) + 72) / SR) * np.exp(-t / 0.028)
        blast = butter_filter(RNG.standard_normal(n), (280, 3400), "band") * np.exp(-t / 0.026)
        y = outdoor_reverb(soft_clip(crack * 1.1 + body + blast * 0.9, 2.0), rev, 0.26, 3600.0)
        write_wav(f"{base}/enemy_rifle_{idx}.wav", fade_ends(y, 0.0005, 0.04), 0.88)

    # bullet_whiz: supersonic crack + Doppler zip
    n = int(SR * 0.26)
    t = np.arange(n) / SR
    crack = butter_filter(RNG.standard_normal(n), (2400, 9500), "band") * np.exp(-t / 0.006)
    f_zip = 4400 * np.exp(-t * 11.5) + 650
    zip_s = np.sin(2 * np.pi * np.cumsum(f_zip) / SR) * exp_env(n, 0.012, 0.075)
    air = butter_filter(RNG.standard_normal(n), (800, 4200), "band") * exp_env(n, 0.015, 0.065)
    write_wav(f"{base}/bullet_whiz.wav", fade_ends(crack * 0.9 + zip_s * 0.65 + air * 0.55, 0.0005, 0.03), 0.86)

    # armor_hit_heavy: steel clang + ricochet ping
    n = int(SR * 0.52)
    t = np.arange(n) / SR
    impact = butter_filter(RNG.standard_normal(n), (300, 4800), "band") * np.exp(-t / 0.018)
    clang = (np.sin(2 * np.pi * 410 * t) * np.exp(-t / 0.14) +
             0.7 * np.sin(2 * np.pi * 685 * t) * np.exp(-t / 0.11) +
             0.5 * np.sin(2 * np.pi * 1120 * t) * np.exp(-t / 0.08))
    ric = np.sin(2 * np.pi * np.cumsum(3100 * np.exp(-t * 5.0) + 1200) / SR) * np.exp(-t / 0.12) * 0.35
    write_wav(f"{base}/armor_hit_heavy.wav", fade_ends(soft_clip(impact * 1.1 + clang * 0.8 + ric, 1.8), 0.0005, 0.05), 0.90)

    # armor_hit_light: sharper sheet-metal punch
    n = int(SR * 0.34)
    t = np.arange(n) / SR
    impact = butter_filter(RNG.standard_normal(n), (700, 6200), "band") * np.exp(-t / 0.012)
    ping = (np.sin(2 * np.pi * 780 * t) * np.exp(-t / 0.075) +
            0.6 * np.sin(2 * np.pi * 1490 * t) * np.exp(-t / 0.055))
    write_wav(f"{base}/armor_hit_light.wav", fade_ends(soft_clip(impact + ping * 0.75, 1.6), 0.0005, 0.04), 0.88)

    # cookoff: pressurized propellant hiss + popping secondary rounds
    n = int(SR * 1.45)
    t = np.arange(n) / SR
    hiss = butter_filter(RNG.standard_normal(n), (600, 4600), "band") * exp_env(n, 0.04, 0.55)
    rumble = butter_filter(RNG.standard_normal(n), (60, 320), "band") * exp_env(n, 0.03, 0.50)
    pops = np.zeros(n)
    for st_s, amp in [(0.12, 0.8), (0.31, 1.0), (0.48, 0.7), (0.69, 0.95), (0.94, 0.6)]:
        st = int(SR * st_s)
        sn = int(SR * 0.09)
        tt = np.arange(sn) / SR
        p = butter_filter(RNG.standard_normal(sn), (300, 5200), "band") * np.exp(-tt / 0.016)
        pops[st: st + sn] += p * amp
    write_wav(f"{base}/cookoff.wav", fade_ends(soft_clip(hiss * 0.8 + rumble * 0.9 + pops, 2.0), 0.005, 0.12), 0.90)

    # fire_loop: roaring flame bed + organic crackles (2.2s seamless)
    xf = 0.16
    n = int(SR * (2.2 + xf))
    t = np.arange(n) / SR
    roar = butter_filter(RNG.standard_normal(n), (55, 340), "band", order=3) * (0.75 + 0.25 * np.sin(2 * np.pi * 1.8 * t))
    mid = butter_filter(RNG.standard_normal(n), (350, 1400), "band", order=2) * 0.35
    crackles = np.zeros(n)
    for _ in range(42):
        idx = int(RNG.integers(0, n - 400))
        cn = int(RNG.integers(120, 380))
        ct = np.arange(cn) / SR
        c = butter_filter(RNG.standard_normal(cn), (1800, 7500), "band") * np.exp(-ct / 0.003)
        crackles[idx: idx + cn] += c * float(RNG.uniform(0.35, 0.95))
    write_wav(f"{base}/fire_loop.wav", make_seamless_loop(roar * 1.1 + mid + crackles * 0.55, xf), 0.84)

    # ew_static_loop: FPV analog jamming (50 Hz sync hum + RF snow + sweep bursts)
    n = int(SR * (2.0 + xf))
    t = np.arange(n) / SR
    snow = butter_filter(RNG.standard_normal(n), (800, 6800), "band", order=2) * 0.65
    hum = (np.sin(2 * np.pi * 50 * t) + 0.55 * np.sin(2 * np.pi * 150 * t) + 0.3 * np.sin(2 * np.pi * 250 * t)) * 0.45
    sweep_f = 900 + 650 * signal.sawtooth(2 * np.pi * 3.5 * t)
    jam = np.sin(2 * np.pi * np.cumsum(sweep_f) / SR) * (0.5 + 0.5 * signal.square(2 * np.pi * 7.0 * t)) * 0.35
    write_wav(f"{base}/ew_static_loop.wav", make_seamless_loop(soft_clip(snow + hum + jam, 1.6), xf), 0.80)

    # alert_lock: crisp double-beep lock
    y = np.zeros(int(SR * 0.30))
    for st_s in [0.0, 0.11]:
        st = int(SR * st_s)
        b = tone_burst(1680, 0.075, 0.002, 0.015, (1.0, 0.18))
        y[st: st + len(b)] += b
    write_wav(f"{base}/alert_lock.wav", fade_ends(y, 0.001, 0.015), 0.82)

    # alert_danger: urgent RWR warble
    y = np.zeros(int(SR * 0.46))
    for i, f in enumerate([1050, 1480, 1050, 1480]):
        st = int(SR * i * 0.105)
        b = tone_burst(f, 0.085, 0.002, 0.012, (1.0, 0.28, 0.12))
        y[st: st + len(b)] += b
    write_wav(f"{base}/alert_danger.wav", fade_ends(y, 0.001, 0.02), 0.84)

    # alert_destroy: crisp tactical confirmation chord
    y = np.zeros(int(SR * 0.42))
    for i, f in enumerate([659.25, 987.77, 1318.5]):
        st = int(SR * i * 0.075)
        b = tone_burst(f, 0.22, 0.003, 0.08, (1.0, 0.22, 0.08))
        y[st: st + len(b)] += b
    write_wav(f"{base}/alert_destroy.wav", fade_ends(y, 0.001, 0.04), 0.84)

    # alert_victory: uplifting 4-note military triumph chord
    y = np.zeros(int(SR * 0.92))
    for st_s, f, dur in [(0.0, 523.25, 0.22), (0.14, 659.25, 0.22), (0.28, 783.99, 0.28), (0.44, 1046.5, 0.44)]:
        st = int(SR * st_s)
        b = tone_burst(f, dur, 0.005, 0.12, (1.0, 0.28, 0.12, 0.05))
        y[st: st + len(b)] += b
    y = outdoor_reverb(y, 0.35, 0.20, 4500.0)[: len(y)]
    write_wav(f"{base}/alert_victory.wav", fade_ends(y, 0.002, 0.08), 0.86)


# =============================================================================
# 6. VEHICLES (3), WEATHER (2), RACE (3)
# =============================================================================
def gen_vehicles_weather_race():
    # Vehicles
    vdir = "Assets/Audio/SFX/Vehicles"
    xf = 0.16

    # engine_diesel_loop: heavy armored V12 diesel chug
    n = int(SR * (2.0 + xf))
    t = np.arange(n) / SR
    pulse = 0.55 + 0.45 * np.sin(2 * np.pi * 38.0 * t)
    y = (np.sin(2 * np.pi * 38 * t) + 0.85 * np.sin(2 * np.pi * 76 * t) +
         0.55 * np.sin(2 * np.pi * 114 * t) + 0.30 * np.sin(2 * np.pi * 152 * t))
    grit = butter_filter(RNG.standard_normal(n), (90, 950), "band") * pulse * 0.55
    turbo = np.sin(2 * np.pi * 1850 * t) * 0.05
    write_wav(f"{vdir}/engine_diesel_loop.wav", make_seamless_loop(soft_clip(y * 0.75 + grit + turbo, 1.8), xf), 0.86)

    # engine_truck_loop: military truck diesel
    y = (np.sin(2 * np.pi * 54 * t) + 0.75 * np.sin(2 * np.pi * 108 * t) +
         0.45 * np.sin(2 * np.pi * 162 * t) + 0.25 * np.sin(2 * np.pi * 216 * t))
    clatter = butter_filter(RNG.standard_normal(n), (180, 1400), "band") * (0.6 + 0.4 * np.sin(2 * np.pi * 27 * t)) * 0.48
    write_wav(f"{vdir}/engine_truck_loop.wav", make_seamless_loop(soft_clip(y * 0.7 + clatter, 1.6), xf), 0.84)

    # track_clatter_loop: metallic tank track links + gravel
    clank = np.zeros(n)
    step = int(SR / 11.0)
    for pos in range(0, n - 600, step):
        cn = 520
        ct = np.arange(cn) / SR
        c = butter_filter(RNG.standard_normal(cn), (650, 3800), "band") * np.exp(-ct / 0.008)
        ring = np.sin(2 * np.pi * 540 * ct) * np.exp(-ct / 0.015) * 0.4
        clank[pos: pos + cn] += (c + ring) * float(RNG.uniform(0.75, 1.0))
    gravel = butter_filter(RNG.standard_normal(n), (120, 1100), "band") * 0.45
    write_wav(f"{vdir}/track_clatter_loop.wav", make_seamless_loop(soft_clip(clank * 0.9 + gravel, 1.5), xf), 0.84)

    # Weather
    wdir = "Assets/Audio/SFX/Weather"
    n = int(SR * (2.5 + xf))
    rain_bed = butter_filter(RNG.standard_normal(n), (450, 6200), "band", order=2) * 0.72
    low_pat = butter_filter(RNG.standard_normal(n), (140, 480), "band", order=2) * 0.35
    write_wav(f"{wdir}/rain_ambient_loop.wav", make_seamless_loop(rain_bed + low_pat, xf), 0.78)

    # thunder_clap: crack + rolling low rumble
    n = int(SR * 2.5)
    t = np.arange(n) / SR
    crack = butter_filter(RNG.standard_normal(n), (450, 4200), "band") * np.exp(-t / 0.045)
    roll_mod = 0.65 + 0.35 * np.sin(2 * np.pi * 2.1 * t + 0.8 * np.sin(2 * np.pi * 0.7 * t))
    rumble = butter_filter(RNG.standard_normal(n), (28, 165), "band", order=3) * exp_env(n, 0.03, 0.85) * roll_mod
    y = outdoor_reverb(soft_clip(crack * 0.95 + rumble * 1.45, 2.0), 1.1, 0.42, 1200.0)[:n]
    write_wav(f"{wdir}/thunder_clap.wav", fade_ends(y, 0.002, 0.25), 0.92)

    # Race
    rdir = "Assets/Audio/SFX/Race"
    n = int(SR * 0.30)
    t = np.arange(n) / SR
    whoosh = butter_filter(RNG.standard_normal(n), (500, 3800), "band") * exp_env(n, 0.025, 0.07) * 0.45
    c1 = tone_burst(880, 0.12, 0.003, 0.05, (1.0, 0.2))
    c2 = tone_burst(1318.5, 0.16, 0.003, 0.07, (1.0, 0.2))
    c3 = tone_burst(1760, 0.18, 0.003, 0.08, (1.0, 0.15))
    y = whoosh.copy()
    y[int(SR * 0.01): int(SR * 0.01) + len(c1)] += c1 * 0.65
    y[int(SR * 0.055): int(SR * 0.055) + len(c2)] += c2 * 0.70
    y[int(SR * 0.10): int(SR * 0.10) + len(c3)] += c3 * 0.75
    write_wav(f"{rdir}/gate_pass.wav", fade_ends(y, 0.001, 0.03), 0.86)

    write_wav(f"{rdir}/countdown_tick.wav", fade_ends(tone_burst(880, 0.15, 0.002, 0.04, (1.0, 0.22, 0.06)), 0.001, 0.02), 0.82)
    go = tone_burst(1760, 0.36, 0.003, 0.10, (1.0, 0.25, 0.08)) + 0.55 * tone_burst(880, 0.36, 0.003, 0.10, (1.0, 0.15))
    write_wav(f"{rdir}/countdown_go.wav", fade_ends(go, 0.001, 0.04), 0.88)


def main():
    gen_ui()
    gen_drone()
    gen_propellers()
    gen_weapons()
    gen_combat()
    gen_vehicles_weather_race()
    print("Generated full 60-file SFX pack!")


if __name__ == "__main__":
    main()
