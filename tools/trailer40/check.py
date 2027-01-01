"""Checks the finished trailer: stream info, contact sheets and loudness."""
import subprocess
import sys
from pathlib import Path

import imageio_ffmpeg
import numpy as np
from PIL import Image, ImageDraw, ImageFont

FF = imageio_ffmpeg.get_ffmpeg_exe()
video, out = sys.argv[1], Path(sys.argv[2])
info = subprocess.run([FF, "-i", video], capture_output=True, text=True, errors="replace").stderr
print("\n".join(line.strip() for line in info.split("\n") if "Duration" in line or "Stream" in line))

W, H = 480, 270
raw = subprocess.run([FF, "-v", "error", "-i", video, "-vf", f"scale={W}:{H}", "-f", "rawvideo",
                      "-pix_fmt", "rgb24", "-"], capture_output=True, check=True).stdout
frames = np.frombuffer(raw, np.uint8).reshape(-1, H, W, 3)
print("frames", len(frames))
font = ImageFont.truetype("arial.ttf", 20)
times = [0.25 + 0.5 * i for i in range(80)]
for page in range(4):
    sheet = Image.new("RGB", (W * 4, H * 5))
    draw = ImageDraw.Draw(sheet)
    for n, t in enumerate(times[page * 20:(page + 1) * 20]):
        x, y = (n % 4) * W, (n // 4) * H
        sheet.paste(Image.fromarray(frames[min(int(t * 30), len(frames) - 1)]), (x, y))
        draw.rectangle([x, y, x + 74, y + 26], fill="black")
        draw.text((x + 6, y + 2), f"{t:.2f}", font=font, fill="yellow")
    sheet.save(out / f"final_{page}.jpg", quality=88)

pcm = subprocess.run([FF, "-v", "error", "-i", video, "-ac", "1", "-ar", "8000", "-f", "f32le", "-"],
                     capture_output=True, check=True).stdout
audio = np.frombuffer(pcm, np.float32)
print("peak", round(float(np.abs(audio).max()), 3))
print("rms per second", [round(float(20 * np.log10(np.sqrt((audio[i:i + 8000] ** 2).mean()) + 1e-6)))
                         for i in range(0, len(audio), 8000)])
