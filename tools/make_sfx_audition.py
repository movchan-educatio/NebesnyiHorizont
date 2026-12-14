"""Build qa_real_sfx.html: A/B player for every rewritten SFX.

Left player  = the previous synthetic build  (qa_audio_before/)
Right player = the new recorded build        (Assets/Audio/)

Usage: python tools/make_sfx_audition.py
"""

from __future__ import annotations

import json
import os
import sys

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST = r"C:\Users\USER_UA\AppData\Local\Temp\opencode\audio_backup_pre_premium\backup_manifest.json"

GROUPS = [
    ("UI", "UI"),
    ("Drone", "Дрон / ESC"),
    ("Propellers", "Пропелери — лупи"),
    ("Weapons", "Зброя"),
    ("Combat", "Бій"),
    ("Vehicles", "Техніка"),
    ("Weather", "Погода"),
    ("Race", "Гонки"),
]

NOTES = {
    "Propellers/looped/idle_loop.wav": "найнижчі оберти, реальний запис квадрокоптера",
    "Propellers/looped/motor7_loop.wav": "повний газ — та сама модель, інший RPM",
    "Combat/explosion_main.wav": "BluezoneCorp Detonation (urban explosion)",
    "Combat/explosion_heavy.wav": "urban + Impact 038 + ядро гармати",
    "Weapons/weapon_shotgun.wav": "Black Powder Flintlock, студійний близький мікрофон",
    "Weapons/weapon_mg.wav": "Pole Position Glock 17, 20 м",
    "Combat/enemy_rifle_1.wav": "Glock 17, інший постріл з тієї ж сесії",
    "Vehicles/engine_diesel_loop.wav": "Strv 121 / Leopard 2A4, борт, вихлоп",
    "Vehicles/engine_truck_loop.wav": "Mercedes Unimog, 2400 об/хв, стаціонарно",
    "Weather/rain_ambient_loop.wav": "InspectorJ, справжній дощ (записаний як LOOP)",
    "Weather/thunder_clap.wav": "InspectorJ, дуже близький грім",
    "Combat/fire_loop.wav": "справжнє багаття",
    "Combat/ew_static_loop.wav": "Rogue Waves, радіостатичний шум",
    "Drone/wind_loop.wav": "запис вітру на даху",
    "Drone/drone_crash.wav": "Audio Shade, реальне падіння квадрокоптера",
    "Drone/propwash_loop.wav": "проліт квадрокоптера повз мікрофон",
}


def main() -> None:
    raw = json.load(open(MANIFEST, encoding="utf-8"))
    rels = []
    for k in raw:
        key = k.replace("\\", "/")
        rel = key.split("Assets/Audio/", 1)[1]
        if rel.startswith("radio/") or "menu_theme" in rel:
            continue
        rels.append(rel)

    cards: dict[str, list[str]] = {}
    for rel in sorted(rels):
        parts = rel.split("/")
        if parts[0] == "SFX":
            group = parts[1]
            name = "/".join(parts[2:])
        else:
            group, name = "Menu", parts[-1]
        note = NOTES.get(rel, "")
        old = f"qa_audio_before/{rel}"
        new = f"Assets/Audio/{rel}"
        cards.setdefault(group, []).append(f"""
      <div class="row">
        <div class="label">{name}<span class="note">{note}</span></div>
        <div class="ab">
          <div><span class="tag old">було</span><audio controls preload="none" src="{old}"></audio></div>
          <div><span class="tag new">стало</span><audio controls preload="none" src="{new}"></audio></div>
        </div>
      </div>""")

    sections = []
    for key, title in GROUPS + [("Menu", "Меню")]:
        if key not in cards:
            continue
        sections.append(f'<h2>{title} <span class="count">{len(cards[key])}</span></h2>'
                        f'<div class="grid">{"".join(cards[key])}</div>')

    html = f"""<!doctype html>
<html lang="uk"><head><meta charset="utf-8">
<title>Sky Horizon — реальні SFX, A/B</title>
<style>
  :root {{ color-scheme: dark; }}
  body {{ margin:0; padding:26px 30px 70px; background:#0a0f13; color:#d7e1e8;
         font:14px/1.5 "Segoe UI",system-ui,sans-serif; }}
  h1 {{ font-size:19px; letter-spacing:.09em; text-transform:uppercase; color:#f0b429; margin:0 0 6px; }}
  .sub {{ color:#7f919e; margin:0 0 22px; max-width:900px; }}
  h2 {{ font-size:12px; letter-spacing:.14em; text-transform:uppercase; color:#58a6ff;
        margin:26px 0 10px; border-bottom:1px solid #1c2831; padding-bottom:6px; }}
  .count {{ color:#4d6273; letter-spacing:0; }}
  .grid {{ display:flex; flex-direction:column; gap:6px; }}
  .row {{ display:grid; grid-template-columns:260px 1fr; gap:12px; align-items:center;
          background:#0f171e; border:1px solid #1a242c; border-radius:7px; padding:6px 10px; }}
  .label {{ font-family:Consolas,monospace; font-size:12px; color:#c3d0d9; }}
  .note {{ display:block; font-family:"Segoe UI",sans-serif; font-size:10.5px; color:#6d8090; }}
  .ab {{ display:grid; grid-template-columns:1fr 1fr; gap:8px; }}
  .ab div {{ display:flex; align-items:center; gap:8px; }}
  .tag {{ font-size:10px; letter-spacing:.08em; text-transform:uppercase; width:44px; flex:none; }}
  .tag.old {{ color:#5f7383; }}
  .tag.new {{ color:#f0b429; }}
  audio {{ width:100%; height:30px; }}
  .banner {{ background:#121b22; border-left:3px solid #3fb950; padding:9px 13px; border-radius:4px;
             color:#a9b8c4; font-size:12.5px; margin-bottom:10px; }}
  .sweepbox {{ background:#121b22; border:1px solid #23323d; border-radius:8px; padding:14px 16px; margin:0 0 18px; }}
  .sweeptitle {{ color:#f0b429; font-size:12.5px; letter-spacing:.06em; text-transform:uppercase; margin-bottom:8px; }}
  .sweepbox audio {{ width:100%; height:34px; }}
  .sweepnote {{ color:#6d8090; font-size:11.5px; margin-top:7px; }}
</style></head><body>
<h1>Sky Horizon — реальні записи замість синтезу</h1>
<p class="sub">62 файли. Ліворуч — попередній синтезований варіант, праворуч — новий, зібраний зі студійних записів
Sonniss GDC (royalty-free, без атрибуції). Тривалість, канали й піковий рівень кожного файлу збережені точно.</p>
<div class="sweepbox">
  <div class="sweeptitle">Пропелери одним файлом: idle → motor7, з тими самими рівнями, що й у грі</div>
  <audio controls preload="none" src="qa_prop_sweep.wav"></audio>
  <div class="sweepnote">Саме цю сходинку Motor.gd кросфейдить за обертами. Слухайте, чи рівень росте монотонно й без «сходинок» тембру.</div>
</div>
<div class="banner">Слухайте в навушниках: у пострілів і вибухів є низький «панч», який динамік ноутбука не передає.
ESC-біп при армі/дизармі лишився синтезованим — це буквально квадратні тони BLHeli.</div>
{"".join(sections)}
</body></html>"""

    out = os.path.join(ROOT, "qa_real_sfx.html")
    open(out, "w", encoding="utf-8").write(html)
    print(f"[AUDITION] {out} files={len(rels)}")


if __name__ == "__main__":
    main()
