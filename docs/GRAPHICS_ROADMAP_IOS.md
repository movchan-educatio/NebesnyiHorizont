# Sky Horizon — AAA Mobile Graphics Roadmap (iOS Metal, 60 FPS)

Target: **Godot 4.7** | Renderer: **`mobile` (Apple Metal)** | Hardware: **iPhone 14+ (stable 60 FPS, low thermal throttling)**
Visual bar: GoPro Hero 12 / Uncrashed / Tryp FPV / Warzone Mobile level realism.

---

## Hard Rules for AI Agents (Read First)

1. **iOS Mobile Only:** Do NOT add PC/`Forward+` profiles. Never enable `SDFGI`, `SSIL`, `SSR`, `VolumetricFog`, or heavy `SSAO`.
2. **One Task Per Session:** Execute **ONLY** the single requested `[ ]` stage below, then mark it `[x]` with commit hash and stop. Do not scan unrelated files or refactor `BigLevel.gd` broadly.
3. **Preserve Authored Assets:** Never overwrite authored UV textures on `.glb` models with global triplanar overrides or white snow washes.
4. **iOS Export Safety:** Latin filenames/node names only. Ensure any new `.jpg`/`.png`/`.tres`/`.gdshader` assets are included in `export_presets.cfg` and use `ASTC` VRAM compression.
5. **Performance Budget:** All new particles/VFX must use object pooling and shader prewarm on level load (zero first-shot stutters).
6. **Verification:** Run Godot 4.7 headless script compile check on modified files + capture 1 concise before/after preview (19.5:9 phone aspect) when visual changes are made.

---

## Phase 1 — Global Systems (Shared Across All 5 Maps)

- [x] **1.1 GoPro Optics & Cinematic Post-Processing** (`6b445931`)
  - Target files: `drone/FPVCamera/FPVCamera.gd`, `scripts/util/quality_manager.gd`, `default_env.tres` (and a lightweight 1-pass camera overlay shader < 0.3 ms on Metal).
  - Configure `AgX` Filmic tonemapping + high-threshold selective `Glow/Bloom` (sun specular, fire, tracers, industrial lights only).
  - Add dynamic **Sun Lens Flare / Anamorphic Glare** occluded by geometry raycast.
  - Add subtle edge chromatic aberration (outer 8%) + dynamic speed vignette during dives.
  - Add brief water-droplet / dust lens effect when flying low over water, in rain, or through explosion smoke.

- [x] **1.2 Next-Gen Mobile Terrain Shader + Puddles + Downwash Grass** (`4a727d0e`)
  - Target files: `Assets/terrain_pbr_lite.gdshader` (or active terrain shader), `scripts/util/frontline_terrain.gd`, `Assets/tree_wind.gdshader` / grass shader.
  - 4-layer PBR splatting (grass, dry soil/road, rock via `slope blending`, wet shore) + 2-scale **World-Space Macro Variation** to eliminate tiling from 30–200 m altitude.
  - **Procedural Puddle Mask** on flat asphalt/concrete/dirt (`roughness = 0.04`, darker albedo, sky/probe reflections, subtle ripples).
  - **Interactive Rotor Downwash Grass:** pass global uniform `drone_world_pos` and `drone_throttle` into grass `MultiMesh` vertex shader so grass bends radially under the drone below 6 m + wind sway, with clean `visibility_range_end` fade.

- [x] **1.3 Cinematic Flight & Combat VFX (Pooled)** (`a7a1da6a`)
  - Target files: `combat/explosion.gd`, `combat/weapon_fx.gd`, `combat/tracer.gd`, `drone/Drone.gd`.
  - **Rotor Downwash VFX:** pooled dust plume over dirt/concrete and water spray ripples when hovering/flying < 4 m.
  - **Realistic Explosions:** short dynamic flash light (0.25 s illuminating nearby surfaces), spark burst, shockwave ring, tall dark smoke column (30–50 m), and persistent **scorch/crater decal** on the ground.
  - **In-Frame Polish:** realistic translucent motion-blur propeller discs with sun glint + faint barrel heat smoke after bursts.

---

## Phase 2 — Per-Map AAA Visual Pass (60 FPS Budget)

- [x] **2.1 Ruins (`sceneries/RuinsLevel.gd`)** (`8da2479f`)
  - Dramatic low warm sun + cool shadow fill + crisp close-range `PSSM` shadows (0–180 m) for flickering light through broken walls/arches.
  - Fake volumetric **God Rays / Light Shafts** (additive depth-faded meshes) streaming through broken roofs and windows.
  - Ground dirt gradient on lower 1.2 m of walls, soot decals above windows, pooled brick/rebar rubble (`MultiMesh`), 2–3 `ReflectionProbe`s.
  - Muted cinematic AgX color grade (avoid oversaturated orange brick on Metal).

- [x] **2.2 Airport (`sceneries/AirportLevel.gd`)** (`2bbbd40b`)
  - Crisp runway markings with dark tire skid decals at touchdown zones, concrete expansion cracks, oil stains near hangars.
  - Sun **God Rays** through open hangar gates, 2–3 `ReflectionProbe`s (inside hangars + wet apron), subtle horizon heat haze/aerial perspective.
  - High contrast between matte concrete (`roughness 0.85`), painted metal hangars (`0.38`), and glass/puddles (`0.06–0.12`).

- [x] **2.3 Promzona / Plavni (`sceneries/BigLevel.gd`, `scripts/util/frontline_terrain.gd`)** (`ab7148fe`)
  - Rich river reflection + wet shoreline transition, subtle morning **Height Fog / Ground Mist** hovering over water and lowlands.
  - Dense batched shoreline reeds and dry grass (`MultiMesh`), rusted streaks and damp stains on industrial slabs, 2 `ReflectionProbe`s.

- [x] **2.4 Forest / Lis (`sceneries/LisLevel.gd`)** (`055557d4`)
  - Cool alpine sky fill in shadowed valleys + blue aerial perspective between distant ridges.
  - Batched forest floor undergrowth (ferns, rocks, fallen logs via `MultiMesh` with fade), dirt trails, subtle **God Rays** filtering through canopy gaps.

- [x] **2.5 Oil Rig (`sceneries/OilRigLevel.gd`, `maps/oil_rig/shaders/ocean_water.gdshader`)** (`7a1fe3d6`)
  - Deep North Sea ocean with white foam rings around rig pilings and Fresnel sky reflections.
  - Wet industrial steel deck with oil/water puddle reflections (`ReflectionProbe`), weathered rust (`roughness 0.88`) vs painted metal (`0.38`), warm industrial floodlights and red navigation beacons with selective bloom.

---

## Quick Session Prompt (Copy-Paste Into New Clean Chat)

```text
Прочитай docs/GRAPHICS_ROADMAP_IOS.md і виконай ТІЛЬКИ наступний незакритий пункт [ ].
Дотримуйся всіх Hard Rules (тільки iOS mobile renderer, без сканування зайвих файлів).
Після перевірки в Godot 4.7 headless познач пункт як [x] у docs/GRAPHICS_ROADMAP_IOS.md і закоміть зміни.
```
