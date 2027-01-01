# 40-second trailer

Gameplay, combat strikes, Drone Workshop and paint presets, cut to
`Assets/Audio/midnight_altitude.mp3` and closed with a supplied end clip.

```powershell
./tools/trailer40/capture.ps1
python tools/trailer40/edit.py --frames qa_shots/trailer_work/frames `
    --end "<end clip.mp4>" --out "<trailer.mp4>"
```

Run from the project root. Python needs NumPy, Pillow and imageio-ffmpeg.
Frames, logs and the isolated APPDATA stay in `qa_shots/trailer_work`.
Use `-Jobs combat,studio` to recapture selected jobs. Freestyle routes come
from `paths.json`.

- `timeline.py`: cut list, captions and sound cues.
- `sheet.py`: contact sheet of captured shots.
- `hits.py`: frame of each FPV impact, copied into `timeline.HIT`.
