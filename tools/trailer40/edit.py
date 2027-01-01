"""Cuts captured frames to the beat of the in-game soundtrack, adds titles,
impact effects and a sound mix, then appends the end card.

    python edit.py --frames <dir> --end "<end card.mp4>" --out <trailer.mp4>
"""
import argparse
import subprocess
from pathlib import Path

import imageio_ffmpeg
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from timeline import SHOTS, TITLES, SFX, LOOPS

PROJECT = Path(__file__).resolve().parents[2]
FF = imageio_ffmpeg.get_ffmpeg_exe()
W, H, FPS = 1920, 1080, 30
SR = 44100
TOTAL = 40.0
MUSIC = PROJECT / "Assets/Audio/midnight_altitude.mp3"
AUDIO_DIR = PROJECT / "Assets/Audio"
FONT_BIG = str(PROJECT / "GUI/mobile/fonts/Unbounded-Bold.ttf")
FONT_MONO = str(PROJECT / "GUI/mobile/fonts/JetBrainsMono-Bold.ttf")
YELLOW = (255, 213, 0)
WHITE = (246, 246, 242)


def probe_duration(path):
    out = subprocess.run([FF, "-i", str(path)], capture_output=True, text=True,
                         encoding="utf-8", errors="replace").stderr
    stamp = out.split("Duration:")[1].split(",")[0].strip()
    h, m, s = stamp.split(":")
    return int(h) * 3600 + int(m) * 60 + float(s)


# ---------------------------------------------------------------- titles
def text_layer(lines, size, sub=None, y=0.5):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    font = ImageFont.truetype(FONT_BIG, size)
    sub_font = ImageFont.truetype(FONT_MONO, 34)
    line_h = int(size * 1.22)
    block = line_h * len(lines) + (70 if sub else 0)
    top = int(H * y - block / 2)
    for i, segments in enumerate(lines):
        width = sum(draw.textlength(t, font=font) for t, _ in segments)
        x = (W - width) / 2
        for text, accent in segments:
            draw.text((x, top + i * line_h), text, font=font,
                      fill=(YELLOW if accent else WHITE) + (255,))
            x += draw.textlength(text, font=font)
    if sub:
        width = draw.textlength(sub, font=sub_font)
        sy = top + line_h * len(lines) + 24
        draw.text(((W - width) / 2, sy), sub, font=sub_font, fill=WHITE + (255,))
        draw.rectangle([W / 2 - 60, sy - 14, W / 2 + 60, sy - 9], fill=YELLOW + (255,))
    alpha = layer.getchannel("A")
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    glow.putalpha(alpha.filter(ImageFilter.GaussianBlur(14)).point(lambda a: min(255, int(a * 1.5))))
    return Image.alpha_composite(glow, layer)


def watermark():
    mark = Image.open(PROJECT / "icon.png").convert("RGBA")
    arr = np.array(mark).astype(np.int16)
    background = (np.abs(arr[..., :3] - arr[4, 4, :3]).sum(-1) < 24)
    arr[..., 3][background] = 0
    mark = Image.fromarray(arr.astype(np.uint8)).resize((86, 86), Image.LANCZOS)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    # Bottom left stays clear of the in-game OSD and mission panel.
    layer.alpha_composite(mark, (42, H - 116))
    draw = ImageDraw.Draw(layer)
    font = ImageFont.truetype(FONT_BIG, 22)
    draw.text((140, H - 100), "НЕБЕСНИЙ", font=font, fill=WHITE + (235,))
    draw.text((140, H - 70), "ГОРИЗОНТ", font=font, fill=YELLOW + (235,))
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shadow.putalpha(layer.getchannel("A").filter(ImageFilter.GaussianBlur(6)))
    return Image.alpha_composite(shadow, layer)


def fade_layer(layer, alpha, scale=1.0):
    if abs(scale - 1.0) > 0.001:
        w, h = int(W * scale), int(H * scale)
        big = layer.resize((w, h), Image.BILINEAR)
        left, top = (w - W) // 2, (h - H) // 2
        layer = big.crop((left, top, left + W, top + H))
    if alpha < 0.999:
        layer = layer.copy()
        layer.putalpha(layer.getchannel("A").point(lambda a: int(a * alpha)))
    return layer


# ---------------------------------------------------------------- picture
def vignette():
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    r = np.sqrt(((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2)
    return np.clip(1.0 - 0.34 * np.clip(r - 0.62, 0, None) ** 1.5, 0, 1)[..., None]


def tone_curve(contrast, lift):
    x = np.linspace(0, 1, 256)
    s = x * x * (3 - 2 * x)
    y = x * (1 - contrast) + s * contrast + lift * (1 - x)
    return np.clip(y * 255, 0, 255).astype(np.uint8)


class Footage:
    def __init__(self, root):
        self.root = Path(root)
        self.cache = {}

    def files(self, name):
        if name not in self.cache:
            found = sorted((self.root / name).glob("*.jpg"))
            if not found:
                raise SystemExit(f"missing frames for shot '{name}'")
            self.cache[name] = found
        return self.cache[name]

    def frame(self, name, index):
        files = self.files(name)
        # Nearest frame only: cuts sit between frames, and blending would ghost.
        index = max(0, min(round(index), len(files) - 1))
        image = Image.open(files[index]).convert("RGB")
        if image.size != (W, H):
            image = image.resize((W, H), Image.LANCZOS)
        return image


def render_picture(args, silent_path):
    footage = Footage(args.frames)
    vig = vignette()
    curve = tone_curve(0.22, 0.006)
    mark = watermark()
    layers = [(t, text_layer(t["lines"], t.get("size", 92), t.get("sub"), t.get("y", 0.5)))
              for t in TITLES]
    end_len = probe_duration(args.end)
    main_frames = int(round((TOTAL - end_len) * FPS))
    rng = np.random.default_rng(7)

    enc = subprocess.Popen(
        [FF, "-y", "-v", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
         "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "18",
         "-maxrate", "18M", "-bufsize", "36M",
         "-pix_fmt", "yuv420p", "-color_primaries", "bt709", "-color_trc", "bt709",
         "-colorspace", "bt709", str(silent_path)], stdin=subprocess.PIPE)

    for n in range(main_frames):
        t = n / FPS
        shot = next((s for s in reversed(SHOTS) if s["at"] <= t + 1e-6), SHOTS[0])
        local = t - shot["at"]
        image = footage.frame(shot["src"], (shot.get("in", 0.0) + local * shot.get("speed", 1.0)) * FPS)

        zoom = shot.get("zoom", 1.0) + shot.get("push", 0.0) * local
        dx = dy = 0.0
        if shot.get("punch"):
            zoom += 0.09 * np.exp(-local * 11)
        for hit, power in shot.get("shake", []):
            age = local - hit
            if 0 <= age < 0.6:
                amp = 26 * power * np.exp(-age * 7)
                dx += rng.uniform(-amp, amp)
                dy += rng.uniform(-amp, amp)
                zoom += 0.035 * power * np.exp(-age * 7)
        if zoom > 1.001 or dx or dy:
            zoom = max(zoom, 1.0 + 2 * max(abs(dx) / W, abs(dy) / H))
            cw, ch = W / zoom, H / zoom
            left = min(max((W - cw) / 2 + dx, 0), W - cw)
            top = min(max((H - ch) / 2 + dy, 0), H - ch)
            image = image.resize((W, H), Image.BICUBIC, box=(left, top, left + cw, top + ch))

        arr = curve[np.asarray(image)].astype(np.float32)
        grey = arr @ np.array([0.2126, 0.7152, 0.0722], np.float32)
        arr = grey[..., None] + (arr - grey[..., None]) * shot.get("sat", 1.1)
        arr *= vig
        for hit, power in shot.get("shake", []):
            age = local - hit
            if 0 <= age < 0.25:
                arr += (255 - arr) * (0.5 * power * (1 - age / 0.25) ** 2)
        if shot.get("flash") and local < 0.2:
            arr += (255 - arr) * (1 - local / 0.2) ** 2
        if t < 0.3:
            arr *= t / 0.3
        frame = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).convert("RGBA")

        dim = 0.0
        for title, layer in layers:
            if title["at"] <= t < title["to"]:
                a = min(1.0, (t - title["at"]) / 0.18, (title["to"] - t) / 0.22)
                dim = max(dim, title.get("dim", 0.18) * a)
        if dim > 0:
            frame = Image.blend(frame, Image.new("RGBA", (W, H), (0, 0, 0, 255)), dim)
        if not shot.get("no_mark"):
            frame.alpha_composite(mark)
        for title, layer in layers:
            if title["at"] <= t < title["to"]:
                age = t - title["at"]
                a = min(1.0, age / 0.18, (title["to"] - t) / 0.22)
                scale = 1.0 + 0.16 * np.exp(-age * 14) + 0.012 * age
                frame.alpha_composite(fade_layer(layer, a, scale))
        enc.stdin.write(frame.convert("RGB").tobytes())
        if n % 150 == 0:
            print(f"frame {n}/{main_frames}", flush=True)

    end = subprocess.Popen(
        [FF, "-v", "error", "-i", str(args.end), "-vf", f"scale={W}:{H}:flags=lanczos,fps={FPS}",
         "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], stdout=subprocess.PIPE)
    written = main_frames
    last = None
    while written < int(TOTAL * FPS):
        raw = end.stdout.read(W * H * 3)
        if len(raw) == W * H * 3:
            last = raw
        enc.stdin.write(last)
        written += 1
    end.kill()
    enc.stdin.close()
    if enc.wait() != 0:
        raise SystemExit("video encode failed")
    return main_frames / FPS


# ---------------------------------------------------------------- sound
def load_audio(path):
    raw = subprocess.run([FF, "-v", "error", "-i", str(path), "-ac", "2", "-ar", str(SR),
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).copy()


def resample(data, rate):
    if abs(rate - 1.0) < 1e-3:
        return data
    idx = np.arange(0, len(data) - 1, rate)
    return np.stack([np.interp(idx, np.arange(len(data)), data[:, c]) for c in (0, 1)], 1).astype(np.float32)


def place(mix, data, at, gain, fade_in=0.004, fade_out=0.05):
    start = int(at * SR)
    if start >= len(mix):
        return
    data = data[:len(mix) - start].copy()
    n_in = min(len(data), int(fade_in * SR))
    n_out = min(len(data), int(fade_out * SR))
    if n_in:
        data[:n_in] *= np.linspace(0, 1, n_in)[:, None]
    if n_out:
        data[-n_out:] *= np.linspace(1, 0, n_out)[:, None]
    mix[start:start + len(data)] += data * gain


def render_sound(args, end_at, wav_path):
    n = int(TOTAL * SR)
    music = np.zeros((n, 2), np.float32)
    fx = np.zeros((n, 2), np.float32)
    place(music, load_audio(MUSIC), 0.0, 1.0)
    times = np.arange(n) / SR
    duck = np.ones(n, np.float32)
    for entry in SFX:
        name, at, gain = entry["file"], entry["at"], entry.get("gain", 1.0)
        data = resample(load_audio(AUDIO_DIR / name), entry.get("rate", 1.0))
        if "len" in entry:
            data = data[:int(entry["len"] * SR)]
        place(fx, data, at, gain, fade_out=entry.get("fade", 0.08))
        if entry.get("duck"):
            env = 1 - entry["duck"] * np.clip(1 - (times - at) / 0.7, 0, 1) * (times >= at)
            duck = np.minimum(duck, env.astype(np.float32))
    for loop in LOOPS:
        src = load_audio(AUDIO_DIR / loop["file"])
        length = int((loop["to"] - loop["at"]) * SR)
        steps = np.linspace(0, 1, length)
        rate = np.interp(steps, np.linspace(0, 1, len(loop["rate"])), loop["rate"])
        pos = np.cumsum(rate) % (len(src) - 1)
        data = np.stack([np.interp(pos, np.arange(len(src)), src[:, c]) for c in (0, 1)], 1)
        place(fx, data.astype(np.float32), loop["at"], loop["gain"],
              fade_in=loop.get("fade", 0.08), fade_out=loop.get("fade", 0.08))
    duck *= np.interp(times, [0, end_at - 0.3, end_at + 0.4, TOTAL - 0.4, TOTAL],
                      [1, 1, 0.35, 0.12, 0]).astype(np.float32)
    end_audio = np.zeros((n, 2), np.float32)
    place(end_audio, load_audio(args.end), end_at, 1.0, fade_out=0.15)
    mix = music * duck[:, None] * 0.9 + fx + end_audio
    mix = np.tanh(mix * 1.15) / np.tanh(1.15)
    # Headroom for the inter-sample overshoot of the AAC encoder.
    mix *= 0.68 / max(1e-6, np.abs(mix).max())
    pcm = (np.clip(mix, -1, 1) * 32767).astype("<i2").tobytes()
    subprocess.run([FF, "-y", "-v", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    str(wav_path)], input=pcm, check=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--frames", required=True)
    ap.add_argument("--end", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--work", default=str(PROJECT / "qa_shots/trailer_work"))
    args = ap.parse_args()
    silent = Path(args.work) / "silent.mp4"
    wav = Path(args.work) / "mix.wav"
    end_at = render_picture(args, silent)
    render_sound(args, end_at, wav)
    subprocess.run([FF, "-y", "-v", "error", "-i", str(silent), "-i", str(wav), "-c:v", "copy",
                    "-c:a", "aac", "-b:a", "256k", "-t", str(TOTAL), "-movflags", "+faststart",
                    args.out], check=True)
    print("written", args.out)


if __name__ == "__main__":
    main()
