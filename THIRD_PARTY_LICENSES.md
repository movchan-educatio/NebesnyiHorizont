# Third-Party Licenses & Assets — Sky Horizon (Nebesnyi Horizont)

All third-party assets shipped in the iOS / Apple App Store build carry commercial-friendly licenses (CC0 1.0 Universal, MIT, or CC-BY 4.0 without Non-Commercial restrictions). For the full per-asset Poly Haven CC0 prop, texture and sky inventory added in the visual upgrade pass, see [ASSETS_LICENSE_CREDITS.md](ASSETS_LICENSE_CREDITS.md).

## Engine & Build Tooling

| Asset / Tool | Author | Source URL | License | Local Path |
| :--- | :--- | :--- | :--- | :--- |
| Godot Engine 4.6.1 | Godot Engine contributors | https://godotengine.org/license | MIT | Runtime |
| Blender 5.2 (asset authoring) | Blender Foundation | https://www.blender.org/about/license/ | GPLv3 (tool only; exported GLBs are project-owned) | Build tooling |

## Existing PBR Textures, Skyboxes & VFX

| Asset | Author | Source URL | License | Local Path |
| :--- | :--- | :--- | :--- | :--- |
| Concrete034, Bricks075A, Metal032, RoofingTiles006 PBR maps | ambientCG | https://ambientcg.com/ | CC0 1.0 Universal | `res://Assets/handcrafted/cc0/`, `res://Assets/frontline/` |
| Kloofendal Sky & ground/ruins PBR sets | Poly Haven | https://polyhaven.com/ | CC0 1.0 Universal | `res://maps/oil_rig/textures/kloofendal_sky.png`, `res://maps/ruins/textures/`, `res://maps/lis_forest_freestyle/` |
| Stylized Explosion FX Vol.2 | Binbun3D | https://bun3d.com/ | CC0 1.0 Universal | `res://Assets/BinbunVFX_Vol2/` |

## Newly Added Assets (v1.21 iOS Release Pass)

| Asset | Author | Source URL | License | Local Path |
| :--- | :--- | :--- | :--- | :--- |
| Rain-on-Lens Mobile Shader (`rain_lens.gdshader`) | Sky Horizon Team (Original) | Local workspace (`shaders/`) | MIT / Project Original | `res://shaders/rain_lens.gdshader` |
| Mounted Drone Shotgun Pod (`drone_shotgun.glb`) | Sky Horizon Team (Blender 5.2 Original PBR) | Local workspace (`tools/build_drone_weapons.py`) | CC0 / Project Original | `res://Assets/weapons/drone_shotgun.glb` |
| Mounted Drone MG Pod (`drone_mg.glb`) | Sky Horizon Team (Blender 5.2 Original PBR) | Local workspace (`tools/build_drone_weapons.py`) | CC0 / Project Original | `res://Assets/weapons/drone_mg.glb` |
| Mounted Drone Launcher Pod (`drone_launcher.glb`) | Sky Horizon Team (Blender 5.2 Original PBR) | Local workspace (`tools/build_drone_weapons.py`) | CC0 / Project Original | `res://Assets/weapons/drone_launcher.glb` |
| Enemy MLRS Rocket Artillery Truck (`enemy_mlrs.glb`) | Sky Horizon Team (Blender 5.2 Original PBR) | Local workspace (`tools/build_new_enemies.py`) | CC0 / Project Original | `res://Assets/vehicles/enemy_mlrs.glb` |
| Enemy Twin-Barrel SPAAG (`enemy_spaag.glb`) | Sky Horizon Team (Blender 5.2 Original PBR) | Local workspace (`tools/build_new_enemies.py`) | CC0 / Project Original | `res://Assets/vehicles/enemy_spaag.glb` |
| Enemy Tactical Recon UAV (`enemy_recon_uav.glb`) | Sky Horizon Team (Blender 5.2 Original PBR) | Local workspace (`tools/build_new_enemies.py`) | CC0 / Project Original | `res://Assets/vehicles/enemy_recon_uav.glb` |

## Audio Assets (v1.21 iOS Release Pass)

| Asset / Category | Author | Source / Synthesis | License | Local Path |
| :--- | :--- | :--- | :--- | :--- |
| Tactical Menu Theme & UI SFX (`menu_theme_loop.wav`, `ui_*.wav`, `alert_*.wav`) | Sky Horizon Team (Original) | Project-original procedural / studio DSP synthesis | MIT / CC0 1.0 | `res://Assets/Audio/menu_theme_loop.wav`, `res://Assets/Audio/SFX/UI/` |
| Drone & Propeller Motors, Wind, Propwash (`motor*_loop.wav`, `idle_loop.wav`, `propwash_loop.wav`, `wind_loop.wav`) | Sky Horizon Team (Original) | Project-original multi-harmonic & aero-wash DSP (`combat/sfx.gd` + WAV pack) | MIT / CC0 1.0 | `res://Assets/Audio/SFX/Propellers/looped/`, `res://Assets/Audio/SFX/Drone/` |
| Vehicle Engines, Rotorcraft, Track Clatter, Explosions, Ballistics & Infantry Cues | Sky Horizon Team (Original) | Project-original 16-bit PCM DSP synthesis & tactical SFX WAVs (`combat/sfx.gd`) | MIT / CC0 1.0 | `res://combat/sfx.gd`, `res://Assets/Audio/SFX/Vehicles/`, `res://Assets/Audio/SFX/Combat/`, `res://Assets/Audio/SFX/Weapons/` |
| Radio Callouts UA/EN (`radio_01..04*.wav`) & Race / Weather Cues | Sky Horizon Team (Original) | Project-original voice recordings & synth loops | CC0 1.0 / Project Original | `res://Assets/Audio/radio/`, `res://Assets/Audio/SFX/Race/`, `res://Assets/Audio/SFX/Weather/` |
