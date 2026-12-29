# Third-Party Licenses & Assets — Sky Horizon

All third-party assets shipped in the iOS / Apple App Store build carry commercial-friendly licenses (CC0 1.0 Universal, MIT, BSD-2-Clause, SIL OFL 1.1, CC BY 4.0, or Royalty-Free Commercial without Non-Commercial/copyleft restrictions). For the complete audited release registry, see [docs/appstore_release/LICENSE_REGISTRY.md](docs/appstore_release/LICENSE_REGISTRY.md) and [ASSETS_LICENSE_CREDITS.md](ASSETS_LICENSE_CREDITS.md).

## Engine, Libraries, Fonts & Build Tooling

| Asset / Tool | Author | Source URL | License | Local Path |
| :--- | :--- | :--- | :--- | :--- |
| Godot Engine 4.8 | Godot Engine contributors | https://godotengine.org/license | MIT | Runtime |
| GD-Sync Multiplayer Plugin | GD-Sync contributors | `addons/GD-Sync/LICENSE` | BSD-2-Clause | `res://addons/GD-Sync/` |
| UI & HUD Fonts (Unbounded, Manrope, JetBrains Mono, Noto Sans, Noto Serif, B612 Mono, Outfit) | Respective open-source type foundries / Google Fonts / JetBrains | https://openfontlicense.org/ | SIL Open Font License 1.1 | `res://GUI/mobile/fonts/`, `res://GUI/`, `res://HUD/`, `res://addons/GD-Sync/UI/Fonts/` |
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

## Weapon Asset Audit (v1.22 iOS Release Pass)

No third-party weapon audio or models were imported in this pass. The two
candidate GitHub packs were checked and rejected because they are **GPL-3.0**,
not CC0/MIT:

| Candidate | Author | Source URL | License | Result |
| :--- | :--- | :--- | :--- | :--- |
| ValTrainer audio pack | idoraz1 | https://github.com/idoraz1/ValTrainer | GPL-3.0 | Rejected — copyleft, incompatible with the App Store asset policy |
| VS-ModernArsenal sound pack | jeffreyhockema | https://github.com/jeffreyhockema/VS-ModernArsenal | GPL-3.0 | Rejected — copyleft, incompatible with the App Store asset policy |
| OpenGameArt "The Free Firearm Sound Library" | N/A | https://opengameart.org/ | CC0 (per page) | Not downloaded — the site returned HTTP 403 to automated requests |

The four shipped one-shots remain the project-original DSP/Blender assets
already credited above. They were re-normalized in place (peak exactly
−1.0 dBFS, 44.1 kHz, mono, 16-bit, < 0.1 ms onset, 3 ms de-click fade-out):

| Asset | Local Path | Source | License |
| :--- | :--- | :--- | :--- |
| `weapon_mg.wav`, `weapon_shotgun.wav`, `weapon_gl40.wav`, `weapon_reload.wav` | `res://Assets/Audio/SFX/Weapons/` | Sky Horizon Team (Original DSP synthesis) | MIT / CC0 1.0 |

The three weapon pods are project-original Blender 5.2 models
(`tools/build_drone_weapons.py` family) and keep their existing node sets:
`shotgun_pod.glb` — `MuzzlePoint`, `Barrel_Assembly`, `Shell_Red_0..3`;
`mg_pod.glb` — `MuzzlePoint`, `Barrel_Assembly`, `Ammo_Belt`;
`gl40_pod.glb` — `MuzzlePoint`, `Barrel_Assembly`, `Cylinder_Drum`,
`Recoil_Buffer`, `Grenade_0..3`. No external model was downloaded in that pass.

## CC0 Weapon Pods (Poly Pizza pass, feature/opencode-work)

The mounted drone pods now use free CC0 GLB models downloaded directly
from Poly Pizza (`static.poly.pizza`), cleaned with
`tools/build_cc0_weapons.py` (barrel rotated to Godot -Z, authored length
matched to the legacy pods, `MuzzlePoint` baked at the barrel tip,
scale/origin normalised). No textures are shipped except the GL40
palette JPG; materials are opaque base-colour factors only (3-5 material
slots per gun), which keeps draw calls and iOS Mobile Renderer cost low.

| Asset | Author | Source URL | License | Local Path |
| :--- | :--- | :--- | :--- | :--- |
| Shotgun Short Stock (`weapon_shotgun.glb`) | Quaternius | https://poly.pizza/m/MHv3uOV6ja (Ultimate Guns Pack: https://poly.pizza/bundle/Ultimate-Guns-Pack-cpgUfI4t2F) | CC0 1.0 Universal | `res://Assets/Models/Weapons/weapon_shotgun.glb` |
| Assault Rifle (`weapon_mg.glb`) | Quaternius | https://poly.pizza/m/Bgvuu4CUMV (Ultimate Guns Pack: https://poly.pizza/bundle/Ultimate-Guns-Pack-cpgUfI4t2F) | CC0 1.0 Universal | `res://Assets/Models/Weapons/weapon_mg.glb` |
| Grenade Launcher (`weapon_gl40.glb`) | CreativeTrio | https://poly.pizza/m/phmPZCnGOA | CC0 1.0 Universal | `res://Assets/Models/Weapons/weapon_gl40.glb` |

Poly Pizza serves the models as CC0 and credits Quaternius / CreativeTrio
on each model page. The legacy project-original pods under
`res://Assets/weapons/` are no longer mounted by `DroneWeapons` specs.
The premium detail pass (`tools/build_cc0_weapons_detail.py`) adds
project-modeled detail parts, and the worn gunmetal/polymer surface
textures (`tex_gunmetal_*`, `tex_polymer_*` in the same folder) are
project-generated by `tools/generate_weapon_textures.py` (project
original, same license terms as the other project-original assets).

## Drone Motor & Aircraft Audio Classes (`Assets/Audio/SFX/Propellers/classes/`)
- **Chinook helicopter flying over Greenwich in London.ogg** (used for `heavy_hex.wav` and `waterjet.wav`) — Wikimedia Commons, License: **CC0 1.0 Universal (Public Domain)** (`https://commons.wikimedia.org/wiki/File:Chinook_helicopter_flying_over_Greenwich_in_London.ogg`)
- **Propeller plane and birds singing.ogg** (used for `vtol_wing_prop.wav`) — Wikimedia Commons, License: **Public Domain** (`https://commons.wikimedia.org/wiki/File:Propeller_plane_and_birds_singing.ogg`)
- **WWS SaabJ35DDrakenstartengineandtaxiing.ogg** (used for `jet_turbine.wav`) — Wikimedia Commons, License: **CC BY 4.0** (`https://commons.wikimedia.org/wiki/File:WWS_SaabJ35DDrakenstartengineandtaxiing.ogg`)
- **Sonniss GDC Game Audio Bundle** (used for `micro_3in.wav`, `fpv_5in.wav`, `tactical_7_10in.wav`) — Royalty-Free Commercial License (`https://sonniss.com/gameaudiogdc`)
