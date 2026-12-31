"""Generate location recordings once, then master seamless Vorbis loops with FFmpeg."""
import argparse
import array
import math
import getpass
import http.client
import json
import os
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "Assets/Audio/SFX/Ambience/Spatial"
CACHE = ROOT / ".godot/eleven_ambience"
BEDS = ("forest", "airport", "ruins", "oilrig", "altitude")
SHOTS = ("bird_1", "bird_2", "bird_3", "bird_4", "metal_1", "metal_2", "metal_3", "gull")
# Lengths in seconds. Keep locomotive timbres separate for station stops.
CUES = {
    "bird_1": (4, "One European robin, two delicate varied phrases then quiet, clear outdoor close mic."),
    "bird_2": (4, "Single blackbird gives a short liquid fluted call from a pine branch then pauses."),
    "bird_3": (3, "One great tit calling from a branch, quick two note calls, then quiet."),
    "bird_4": (5, "One chaffinch, quick descending chirrup with an intricate flourish, quiet tail."),
    "metal_1": (5, "A loaded steel roof truss slowly flexes in wind, one dull resonant groan then settles."),
    "metal_2": (4, "An old corrugated hangar panel twists, two short rusty squeaks and a soft clunk."),
    "metal_3": (6, "Tension builds in heavy steel guy cables, restrained low metallic creak, natural decay."),
    "gull": (5, "One distant herring gull calling twice over open sea, soft and clear, then silence."),
    "canopy": (19, "Breeze swells and recedes in pine needles and birch leaves overhead, crisp papery detail, no birds."),
    "train_rails": (15, "Onboard freight bogie steady moderate speed, rhythmic double clacks over rail joints, subtle flange rasp. Constant tempo, no horn or pass-by."),
    "train_body": (18, "Heavy steam locomotive running gear at steady power, deep sustained boiler rumble, gentle steam hiss, weighty iron resonance. No whistle, no track clacks, no pitch sweep."),
    "fire": (14, "Small open oil drum fire, dry timber crackling, intermittent tiny ember snaps over a continuous gentle flame flutter."),
    "flare": (16, "Powerful continuous offshore gas flare heard from the nozzle platform, deep rolling combustion roar with turbulent air hiss."),
    "forest": (25, "Wide stereo pine valley air at dawn, still distant woods, faint creek below, very slow airy swells, no close birds."),
    "airport": (24, "Wide stereo abandoned airport apron, grass beside concrete, remote hollow air through open sheds, no aircraft."),
    "ruins": (24, "Wide stereo winter air across empty ruined warehouses, light gusts moving through broken windows, distant urban hush."),
    "oilrig": (25, "Wide stereo open ocean under an offshore platform, slow swells rolling around pilings, far machinery drone, no gulls."),
    "altitude": (20, "Wide stereo high altitude air, soft smooth muffled broad wind pressure, steady, no microphone buffeting or whistles."),
}


def request(key, cue):
    seconds, prompt = CUES[cue]
    payload = dict(text="Realistic isolated field recording. " + prompt +
                   " Clean location sound, no speech or music.", duration_seconds=seconds,
                   loop=cue not in SHOTS, model_id="eleven_text_to_sound_v2", prompt_influence=0.42)
    conn = http.client.HTTPSConnection("api.elevenlabs.io", timeout=120)
    try:
        conn.request("POST", "/v1/sound-generation?output_format=mp3_44100_128",
                     json.dumps(payload), {"xi-api-key": key, "Content-Type": "application/json"})
        response = conn.getresponse()
        data = response.read()
        if response.status != 200 or not response.getheader("Content-Type", "").startswith("audio/"):
            try:
                reason = json.loads(data)["detail"]["status"]
            except (KeyError, ValueError, TypeError):
                reason = "unexpected response"
            raise SystemExit(f"{cue}: ElevenLabs HTTP {response.status} ({reason})")
        return data
    finally:
        conn.close()


def master(ffmpeg, raw, cue, dest):
    stereo = cue in BEDS
    channels = 2 if stereo else 1
    args = [ffmpeg, "-nostdin", "-hide_banner", "-v", "error"]
    # Decode first to count actual frames including codec delay compensation.
    pcm = subprocess.check_output(args + ["-i", str(raw), "-ar", "44100", "-ac",
                                         str(channels), "-f", "f32le", "-"])
    length = len(pcm) / (44100 * 4 * channels)
    if length < CUES[cue][0] * 0.85:
        raise ValueError(f"{cue}: truncated input")
    samples = array.array("f", pcm)
    if cue == "fire":
        # Keep the discrete snaps but give them a soft continuous combustion bed.
        roar = array.array("f", subprocess.check_output(args + ["-i", str(CACHE / "flare.mp3"),
                           "-ar", "44100", "-ac", "1", "-f", "f32le", "-"]))
        for i in range(len(samples)):
            samples[i] += roar[i] * 0.065
    if cue not in SHOTS:
        # Overlap end with beginning in frame space, preserving stereo phase.
        frames = round((0.055 if cue == "train_rails" else 0.24) * 44100)
        overlap = frames * channels
        for i in range(overlap):
            t = (i // channels) / (frames - 1)
            samples[i] = samples[-overlap + i] * math.sqrt(1 - t) + samples[i] * math.sqrt(t)
        del samples[-overlap:]
    length = len(samples) / (44100 * channels)
    rms = math.sqrt(sum(x * x for x in samples) / len(samples))
    if rms < 1e-6:
        raise ValueError(f"{cue}: silent input")
    target = -23 if stereo or cue in ("fire", "train_rails") else -19
    gain = target - 20 * math.log10(rms)
    # Limit transient peaks before Vorbis. Short guards cover codec boundary errors.
    start, end = (0.015, 0.14) if cue in SHOTS else (0.002, 0.002)
    graph = (f"volume={gain:.2f}dB,alimiter=limit=0.62:level=false:latency=true,"
             f"afade=t=in:d={start},afade=t=out:st={length-end}:d={end}")
    source = ["-f", "f32le", "-ar", "44100", "-ac", str(channels), "-i", "pipe:0"]
    temp = dest.with_suffix(".part")
    subprocess.run(args + source + ["-filter_complex", graph,
                   "-c:a", "libvorbis", "-q:a", "4", "-f", "ogg", "-y", str(temp)],
                   input=samples.tobytes(), check=True)
    temp.replace(dest)
    print(f"{cue}: {channels}ch, {dest.stat().st_size} bytes", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--generate", action="store_true", help="Bill missing cues to ElevenLabs")
    parser.add_argument("--remaster", action="store_true", help="Use existing cached MP3s without API requests")
    parser.add_argument("--prompt-key", action="store_true", help="Read key without echo")
    args = parser.parse_args()
    ffmpeg = os.getenv("FFMPEG") or shutil.which("ffmpeg")
    if not ffmpeg:
        parser.error("Set FFMPEG to a binary with libvorbis")
    if args.remaster:
        OUT.mkdir(parents=True, exist_ok=True)
        for cue in CUES:
            master(ffmpeg, CACHE / (cue + ".mp3"), cue, OUT / (cue + ".ogg"))
        return
    missing = [k for k in CUES if not (OUT / (k + ".ogg")).exists()]
    if "fire" in missing and "flare" not in missing and not (CACHE / "flare.mp3").exists():
        parser.error("The fire mix requires the cached flare recording")
    cost = sum(CUES[k][0] * 40 for k in missing if not (CACHE / (k + ".mp3")).exists())
    print(f"{len(missing)} missing cues. Estimated credits: {cost}", flush=True)
    if not args.generate or not missing:
        return
    if cost > 20000:
        parser.error("Credit limit exceeded")
    key = getpass.getpass("ElevenLabs key: ") if args.prompt_key else os.getenv("ELEVENLABS_API_KEY")
    if cost and not key:
        parser.error("Set ELEVENLABS_API_KEY or use --prompt-key")
    CACHE.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    for cue in sorted(missing, key=lambda k: k == "fire"):
        raw = CACHE / (cue + ".mp3")
        if not raw.exists():
            raw.write_bytes(request(key, cue))
        master(ffmpeg, raw, cue, OUT / (cue + ".ogg"))


if __name__ == "__main__":
    main()
