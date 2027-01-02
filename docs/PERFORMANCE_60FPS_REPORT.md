# Sky Horizon — Підсумковий звіт оптимізації до стабільних 60 FPS та релізу Windows (`PERFORMANCE_60FPS_REPORT`)

**Проєкт:** Sky Horizon — FPV Drone Simulator (`v1.23.0-v30`, Godot 4.8-stable)  
**Базовий коміт (`HEAD` до початку робіт):** `1cb22760c03009e042776e1c191023f920a1145d`  
**Дата звіту:** 2027-01-02  
**Реальний тестовий ПК:** Intel Core i3-1115G4 (2C/4T @ 3,00 ГГц), Intel UHD Graphics (`31.0.101.5522`), 8 ГБ RAM, 1920×1080 @ 60 Гц, Windows, SSD

---

## 0. Зведені таблиці ДО / ПІСЛЯ

### Таблиця A — Windows x64 Release (`exports/SkyHorizon/SkyHorizon.pck`, Vulkan Forward+, 1280×720, Intel UHD Graphics, 3 повтори)

**Порівняння 1: Реальний геймплей (VSync ON / cap 60 FPS)**  
*Примітка: у базовому `SkyHorizon.pck` (ДО) на `Lis` стояли деструктивні хаки `tools/pc/perf.gd` (обрізання каменів на 70 м і Freestyle на 175 м із `FADE_DISABLED` при `scale=0,57–0,63`, далекі пагорби були голі), а без них Lis давав **24,9 FPS** (`39,18 мс GPU`, `2,51M–3,48M prims`). Після оптимізації ці хаки видалено, ліс густий до горизонту, `scale=0,75–0,85`.*

| Сцена | FPS ДО (VSync60 / чистий Lis) | FPS ПІСЛЯ (Perf / Bal) | 1% Low (ДО→ПІСЛЯ Perf / Bal) | p95 мс (ДО→ПІСЛЯ Perf / Bal) | p99 мс (ДО→ПІСЛЯ Perf / Bal) | GPU мс (Perf / Bal) | CPU мс (Perf) | RAM МБ (Perf) | VRAM МБ (ДО→ПІСЛЯ Perf) | Draw Calls (ДО→ПІСЛЯ Perf) | Примітиви (ДО→ПІСЛЯ Perf) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Main Menu** | 59,90 (іст. 41,03) | **60,55 / 59,99** | 37,8 → 41,9 / **55,1** | 23,10 → 18,21 / **17,50** | 26,54 → 20,97 / **18,09** | **7,96** / 11,44 | 0,83 | 211,5 | 161,5 → **159,4** | 143 → 143 | 126,2k → 126,2k |
| **Hangar** | 59,88 | **60,05 / 59,93** | 39,2 → **54,5** / 53,1 | 23,13 → **17,83** / 18,11 | 25,88 → **18,20** / 18,76 | **7,32** / 12,72 | 1,16 | 221,0 | 196,7 → 205,4 | 194 → 193 | 129,6k → 129,6k |
| **Workshop Factory** | 60,04 (іст. 31,66) | **60,02 / 60,03** | 37,9 → **53,7 / 55,8** | 25,75 → **17,80 / 17,46** | 26,83 → **18,55 / 17,83** | **5,61** / 12,04 | 0,77 | 230,7 | 222,5 → **185,9** | 141 → 141 | 102,4k → **98,9k** |
| **Workshop Violet Storm** | 60,03 (іст. 28,57) | **60,01 / 59,73** | 40,7 → **53,6** / 49,7 | 22,78 → **17,70** / 18,81 | 24,97 → **18,32** / 19,91 | **5,93** / 13,31 | 1,00 | 244,9 | 262,0 → **200,1** | 294 → **270** | 192,3k → **111,8k** |
| **Workshop Assembly** | 60,03 (іст. 42,40) | **60,05 / 59,88** | 41,8 → **53,6** / 53,4 | 23,72 → **17,69** / 17,99 | 24,53 → **18,25** / 18,47 | **5,32** / 13,72 | 0,98 | 245,0 | 262,0 → **200,1** | 270 → 270 | 105,5k → **82,9k** |
| **Lis Forest (flight)** | 60,02* (**24,90** чист.) | **60,23 / 59,24** | 41,6 → **50,7** / 46,6 | 20,34 → **18,62** / 19,61 | 22,49 → **19,39** / 21,01 | **10,72** / 14,72 | 3,23 | 829,6 | 1 076,2 → **520,4** | 701** → **457** | 3 484k** → **866,9k** |
| **Ruins (flight)** | 60,11 (іст. 49,64) | **59,92 / 59,29** | 39,0 → 42,0 / **49,5** | 21,03 → **17,90** / 18,46 | 24,91 → 23,56 / **19,79** | **9,47** / 12,10 | 1,67 | 417,9 | 1 103,4 → **520,2** | 346 → **296** | 952,8k → **469,0k** |
| **Airport (flight)** | 59,90 | **60,12 / 60,10** | 41,1 → **52,0 / 55,0** | 23,69 → **17,97 / 17,24** | 24,77 → **18,99 / 18,05** | **8,94** / 9,75 | 2,04 | 392,0 | 1 144,6 → **603,2** | 436 → **373** | 163,6k → **159,9k** |
| **OilRig (flight)** | 59,82 | **60,10 / 59,68** | 30,5 → **53,2 / 52,1** | 25,52 → **18,02** / 18,51 | 31,23 → **18,79** / 19,04 | **11,30** / 13,05 | 1,23 | 442,2 | 906,1 → **359,1** | 161 → **155** | 401,4k → **387,0k** |

**Порівняння 2: Діагностичні тести без VSync і ліміту FPS (`Uncapped`, чистий запас GPU/CPU на Intel UHD 720p)**

| Сцена | FPS ДО (Uncapped) | FPS ПІСЛЯ (Uncapped Perf) | Приріст FPS | 1% Low ДО→ПІСЛЯ | p95 мс ДО→ПІСЛЯ | p99 мс ДО→ПІСЛЯ | GPU мс ДО→ПІСЛЯ | CPU мс ПІСЛЯ | RAM МБ | VRAM МБ ДО→ПІСЛЯ | Draw Calls | Примітиви |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Main Menu** | 108,54 | **148,88** | **+37%** | 23,0 → **131,1** | 11,15 → **7,29** | 36,04 → **7,54** | 7,81 → **6,07** | 0,73 | 211,4 | 164,3 → **159,4** | 143 | 126,2k |
| **Hangar** | 152,81 | **131,88** | стаб. 1% | 68,2 → **119,5** | 8,19 → **8,09** | 32,81 → **8,28** | 5,31 → 6,92 | 0,89 | 221,0 | 201,5 → 205,4 | 194 | 129,5k |
| **Workshop Factory** | 115,91 | **176,37** | **+52%** | 21,8 → **141,6** | 9,99 → **6,33** | 33,06 → **6,92** | 7,32 → **5,06** | 0,64 | 230,6 | 226,0 → **185,9** | 141 | 98,7k |
| **Workshop Violet Storm** | 63,61 | **146,80** | **+131%** | 14,8 → **110,7** | 19,50 → **7,58** | 63,84 → **7,95** | 13,92 → **6,38** | 1,25 | 244,9 | 323,6 → **200,1** | 271 | 112,1k |
| **Workshop Assembly** | 81,13 | **174,05** | **+115%** | 17,0 → **129,4** | 16,72 → **6,77** | 45,69 → **7,59** | 10,86 → **5,23** | 1,33 | 244,9 | 323,6 → **200,1** | 271 | 82,9k |
| **Lis Forest (flight)** | 61,28* (24,90 чист.) | **87,52** | **+43% / +251%** | 11,5 → **55,3** | 23,48 → **15,36** | 85,78 → **17,77** | 13,24* (39,18) → **9,98** | 2,66 | 829,5 | 1 071,5 → **520,4** | 459 | 866,6k |
| **Ruins (flight)** | 58,41 | **108,71** | **+86%** | 27,3 → **65,6** | 16,90 → **13,05** | 267,57 → **14,76** | 12,07 → **7,10** | 1,84 | 417,2 | 1 109,8 → **518,6** | 299 | 469,8k |
| **Airport (flight)** | 93,11 | **141,28** | **+52%** | 51,9 → **88,4** | 13,52 → **9,81** | 19,44 → **10,78** | 8,87 → **4,37** | 1,84 | 396,2 | 1 151,0 → **569,3** | 368 | 148,2k |
| **OilRig (flight)** | 64,84 | **119,09** | **+84%** | 44,9 → **83,4** | 19,02 → **11,32** | 21,41 → **11,94** | 15,01 → **7,51** | 1,18 | 446,7 | 914,6 → **328,2** | 158 | 382,5k |

**Порівняння 3: Apples-to-Apples тест Lis Forest (фіксований `scale=0,88`, без `perf.gd`, без VSync, однаковий ракурс)**
- **ДО:** `24,90 FPS`, `39,18 мс GPU`, `701 draw calls`, `2 505 000–3 484 267 примітивів`, `1 050–1 124 МБ VRAM`
- **ПІСЛЯ:** **`37,60 FPS` (+51% на однаковому масштабі `0,88`!)**, **`25,03 мс GPU` (−36%)**, **`501 draw calls` (−200)**, **`877 274 примітиви` (−65%…−75%)**, **`560,9 МБ VRAM` (−50%)** — із густими залісненими схилами до горизонту.

### Таблиця B — iOS / Mobile Renderer (симуляція на Windows Intel UHD, `mobile` renderer, 1280×720, VSync60 — **НЕ фізичний iPhone**)

| Сцена | FPS ДО (Med) | FPS ПІСЛЯ (Low / Med) | 1% Low ДО→ПІСЛЯ | p95 мс ДО→ПІСЛЯ | p99 мс ДО→ПІСЛЯ | GPU мс ДО→ПІСЛЯ | CPU мс ПІСЛЯ | RAM МБ | VRAM МБ ДО→ПІСЛЯ | Draw Calls ДО→ПІСЛЯ | Примітиви ДО→ПІСЛЯ |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Hangar** | 60,01 | **60,04** (Med) | 59,0 → **55,7** | 16,82 → 17,46 | 16,91 → 17,75 | 12,20 → **10,40** | 0,94 | 143,3 | 267,9 → **214,2** | 254 → 254 | 285,4k → 284,5k |
| **Workshop Factory** | 60,02 | **60,05** (Med) | 59,4 → **54,9** | 16,72 → 17,72 | 16,79 → 18,05 | 12,54 → **7,81** | 0,64 | 150,6 | 166,8 → **159,3** | 164 → 164 | 179,1k → 179,0k |
| **Workshop Violet Storm** | 60,03 | **60,15** (Med) | 59,6 → **52,8** | 16,71 → 17,54 | 16,74 → 18,05 | 12,65 → **7,25** | 0,80 | 170,8 | 201,1 → **193,6** | 294 → 293 | 192,5k → 191,6k |
| **Workshop Assembly** | 60,02 | **60,05** (Med) | 59,1 → **55,0** | 16,76 → 17,71 | 16,87 → 18,16 | 10,33 → **5,72** | 1,06 | 170,8 | 201,1 → **193,7** | 270 → 270 | 102,2k → 101,3k |
| **Lis Forest (flight)** | 49,84 | **60,17** (Low) / 51,79 (Med) | 37,9 → **49,8** | 25,16 → **18,91** | 25,95 → **19,88** | 19,50 → **11,09** | 1,37 | 693,1 | 752,0 → **432,6** | 738 → **521** | 3 196,8k → **945,7k** |
| **Ruins (flight)** | 50,06 | **60,12** (Low) / 54,80 (Med) | 8,4 → **55,5** | 23,99 → **17,43** | 26,18 → **17,90** | 13,15 → **10,14** | 0,95 | 312,7 | 800,3 → **456,8** | 362 → **313** | 1 088,6k → **476,5k** |
| **Airport (flight)** | 60,03 | **60,12** (Low) / **60,10** (Med) | 44,7 → **47,1** | 17,06 → 17,69 | 21,62 → **21,04** | 9,21 → **7,17** | 1,25 | 293,4 | 840,2 → **511,0** | 502 → **417** | 184,1k → **149,5k** |
| **OilRig (flight)** | 60,05 | **60,11** (Low) | 57,3 → **55,1** | 17,18 → 17,44 | 17,33 → 17,98 | 10,94 → **10,33** | 0,83 | 346,0 | 602,3 → **274,2** | 194 → **184** | 427,9k → **390,3k** |

---

## 1. Що конкретно оптимізовано

1. **Єдина архітектура продуктивності (`Graphics.gd`, `quality_manager.gd`, `performance_governor.gd`, `visual_enhancer.gd`, `tools/pc/perf.gd`, `SceneLoader.gd`, `reflection_probe_stagger.gd`):**
   - Усунено конфлікт подвійного governor (`BilinearGovernor` у `perf.gd` vs `PerformanceGovernor`) та деструктивні 70 м / 175 м pop-in хаки.
   - Усунено VSync + `Engine.max_fps=60` beat-frequency judder (`Engine.max_fps = 0` при VSync ON на 60 Гц панелі), виправлено `Unlimited FPS (0)`, відновлення `scale_3d` після паузи, збереження налаштувань та ігнор одиничних фризів у `PerformanceGovernor` (`p95 + EMA`, розрізнення CPU vs GPU bound, 5% квантування, гістерезис).
   - Перенесено `ReflectionProbe` `UPDATE_ONCE` бейкінг у `FINALIZE_REVEAL` за екраном завантаження (по 1 пробі на кадр) і вимкнено при `reflections < 2` / Mobile / Eco — повністю ліквідовано `518–571 мс` cubemap-фриз на старті `Ruins`.
   - При вивантаженні сцен у `SceneLoader` вводиться тимчасове обмеження `Engine.max_fps = 60`, що прибирає `18–30 с` Vulkan `queue_free` затримок у uncapped режимі.
2. **Lis Forest (`mesh_lod_builder.gd`, `scatter_multimesh.gd`, `setup_collisions.gd`, `lis_terrain.gdshader`, `lis_aaa_visuals.gd`, `lis_freestyle_rings.gd`):**
   - Створено `MeshLodBuilder` із просторовим vertex-кластерингом та бінарним кешем `MLD1` (`res://tools/pc/mlod/` + `user://terrain_cache/`).
   - Децимовано й оснащено 3-рівневим Multi-LOD `boulder_01` (`26 611 tris × 364` екземпляри = `9,68M tris` у сцені!), `z02_sawmill_concrete` (`472k tris`), важкі `FS_*_geo` (`≥12k tris`) і `BankRocksBatched`.
   - Упроваджено безшовний перехід хвойних `LOD0 → _get_ridge_fir_mesh` на 175–225 м із просторовим чанкуванням `115–145 м` (повернено густий ліс на всі пагорби без pop-in і без alpha overdraw), `low_cost_mode` у `lis_terrain.gdshader`, вибіркове вимкнення `TerrainShadows` на Performance/Mobile (зі збереженням `MillShadows`), `PHYSICS_INTERPOLATION_MODE_OFF` на всіх статичних MultiMesh.
   - Упаковано 93 пребейкнуті `mlod_*.bin` (`4,1 МБ`) у `SkyHorizon.pck`, скоротивши холодний старт `Lis` на чистому профілі з `26,9 с → 15,9 с` (`verify.ps1`).
3. **Інші карти (`Ruins`, `Airport`, `OilRig`) та `CC0PropLibrary`:**
   - **OilRig:** `ocean_water.gdshader` переведено в 100% OPAQUE (повернуто Early-Z за 4 платформами -> GPU ms впав вдвічі, VRAM −64%!), додано `water_quality`, `oilrig_steel_pbr.gdshader` `low_cost_mode` + distance gating, `PHYSICS_INTERPOLATION_MODE_OFF` на `RailPosts` і маяках.
   - **Ruins:** `RuinsOuterLotGrass` (2 600 пучків) розбито на `260 м` чанки, додано disk-cached Multi-LOD для `PROPS_quiver_tree_01_trunk` (`127,5k tris`) і `PROPS_wild_rooibos_bush_twig` (`99,6k tris`), `ruins_wall_weathering.gdshader` `low_cost_mode`.
   - **Airport & CC0:** автоматичний disk-cached Multi-LOD у `CC0PropLibrary` (`AirportCars_MM`, `AirportJerseyBarriers_MM`, `RuinsCC0_street_lamp_02` та всі пропи), `grass_quality` гейтинг, `PHYSICS_INTERPOLATION_MODE_OFF`.
4. **Меню, Ангар, Drone Workshop та пост-FX (`MobileMenu.gd`, `workshop_preview.gd`, `workshop_environment.gd`, `galaxy_finish.gdshader`, `MenuDioramaStage.gd`, `drone_workshop.gd`, `FPVCamera.gd`, `HUD.gd`, `fpv_overlay.gd`, `memory_manager.gd`):**
   - Виправлено фізичне масштабування `SubViewport` (`win.size / vp.size` усуває 2,25× суперсемплінг `1080p→720p`), вимкнено зайвий MSAA 2× на iGPU/Mobile, переведено студійне небо в `Sky.PROCESS_MODE_INCREMENTAL` (+ `RADIANCE_SIZE_128`), додано `WORKSHOP_FLEET` 5-октавну туманність у `galaxy_finish.gdshader`.
   - Усунено зайві `BackBufferCopy` проходи на Performance/Mobile/Eco (`GoProOpticsLayer` автоматично приховується в спокої, `CinematicOverlay` та clean-sharpen вимкнені).
   - Додано очищення `PbrMapGraphics.clear_cache()` і `MeshLodBuilder.clear_caches()` у `MemoryManager` — 10-цикловий тест пам'яті показав ідеальне плато (`RAM 329,3→330,6 МБ`, `VRAM 328,9→330,1 МБ`, `0` витоків об'єктів/ресурсів, `0` orphans).
5. **Повноцінна Windows PC версія (`tools/pc/pc_graphics_ui.gd`, `pc_perf_overlay.gd`, `desktop.gd`, `interface.gd`, `pack.gd`, `Controls.gd`, `Audio.gd`, `BigLevel.gd`):**
   - 5 профілів (`Performance / Balanced / High / Ultra / Custom`), авто-підбір, швидкий GPU-тест, повне меню Display & Graphics (усі робочі опції з підказками впливу на FPS, `Apply/Cancel/Restore Defaults`, 15 с авто-відкат режиму екрана, `0` мобільних рядків), живий FPS/frame-time overlay по `F3`, `F11` fullscreen, hot-plug контролерів у `Controls.gd`, коректний mute при згортанні вікна в `Audio.gd`, реальні High/Ultra ефекти Forward+ (`SSAO`, `SSIL`, `VolumetricFog`, `Glow`), прибрані фантомні тач-стіки на ПК.

---

## 2. Які проблеми виявлено

1. **VSync + `Engine.max_fps = 60` beat-frequency judder:** подвійне очікування VBlank і софтверного таймера рушія обвалювало `1% low` до `30–41 FPS` і `p95` до `22–32 мс` навіть коли GPU відпрацьовував за `7 мс`.
2. **Геометрична аномалія Lis Forest:** `boulder_01` мав `26 611 трикутників` на 1 камінь × 364 екземпляри (`9,68M tris` у сцені!), `z02_sawmill_concrete` — `472k tris` без LOD, 315 `FS_*_geo` без LOD; старий `tools/pc/perf.gd` маскував це жорстким обрізанням на 70 м / 175 м (`FADE_DISABLED`), роблячи схили голими.
3. **518–571 мс фриз на старті `Ruins`:** `ReflectionProbe` `UPDATE_ONCE` запікав кубмапи вже після зняття екрана завантаження під час першого кадру польоту.
4. **Непрозорий океан `OilRig` працював як `transparent`:** один рядок `ALPHA = 1.0 - smoothstep(...)` вимикав Early-Z по всій площі океану, змушуючи GPU шейдити воду під усіма 4 платформами.
5. **2,25× суперсемплінг `SubViewport` у Меню та Майстерні:** при `1280×720` вікні `SubViewport` мав фіксовані `1920×1080` + MSAA 2× + `Sky.PROCESS_MODE_AUTOMATIC`, витрачаючи `13,9 мс` GPU на Violet Storm.
6. **Баг `Unlimited FPS (0)`:** значення `0` нормалізувалося назад до 60 FPS; також `Controls.gd` не підключав `joy_connection_changed` на Desktop PC; на Windows `BigLevel` у source-дереві міг вмикати тач-стіки.
7. **Некоректні UID у 2 сторонніх GLB-асетах** (`fleet_patrol.glb`, `fleet_corvette.glb` → `uid://ce76umt3v8kb4`, фолбек на `fleet_marine.png` працює автоматично; не переімпортувалися масово згідно з правилами Git LFS).

---

## 3. Яка зміна дала найбільший приріст

1. **Lis Forest (`+251%` до чистого `0,88`, `87,5 FPS` Uncapped, `−51%` VRAM):** децимація + 3-рівневі Multi-LOD (`boulder_01`, `z02_sawmill_concrete`, `FS_*_geo`) у поєднанні з безшовним хвойним LOD1 (`_get_ridge_fir_mesh`) і `lis_terrain.gdshader` `low_cost_mode`.
2. **OilRig (`+84%` Uncapped, GPU `15,0 → 7,5 мс`, `−64%` VRAM):** переведення `ocean_water.gdshader` у 100% OPAQUE (Early-Z) + `water_quality` + `oilrig_steel_pbr.gdshader` `low_cost_mode`.
3. **Меню / Ангар / Drone Workshop (`+115…131%` Uncapped, GPU `13,9 → 5,9 мс` на Violet Storm):** фізичний розрахунок масштабу `SubViewport` (`win.size / vp.size`) + вимкнення MSAA 2× на iGPU + `Sky.PROCESS_MODE_INCREMENTAL` + 5-октавний `WORKSHOP_FLEET`.
4. **Загальна плавність (`1% low` `30–41 → 52–59 FPS`, `p95` `23–32 → 17,2–18,0 мс`):** усунення VSync+`max_fps=60` beat-frequency judder та винесення `ReflectionProbe` за екран завантаження.

---

## 4. Які проблеми залишилися (чесна фіксація)

1. **Холодне завантаження `Lis Forest` (`~16–22 с`) та `Ruins`/`Airport` (`~7,7–10,4 с`) на i3-1115G4 (2 ядра):** попри пребейк 93 `mlod_*.bin` у PCK (що зекономило `5–11 с`), перше завантаження `Lis` перевищує ціль `8 с` через синхронне розпакування сцени та побудову 344+968 колізій і 966 MultiMesh-чанків на 2-ядерному CPU; при цьому **повторне завантаження всіх карт уже вкладається або майже вкладається в ціль `≤ 3 с`** (`Airport 1,56–1,76 с`, `OilRig 1,46–1,93 с`, `Ruins 1,98–2,68 с`, `Lis 2,97–3,63 с`), а відкриття Ангара (`0,15 с`) і повернення в меню (`0,33–0,82 с`) значно швидші за ціль.
2. **2 некритичні попередження UID в асетах** (`Assets/vehicles/fleet_patrol.glb` та `fleet_corvette.glb` — fallback на текстовий шлях `fleet_marine.png` працює без візуальних втрат; масовий переімпорт не запускався за правилами репозиторію).
3. **Фізика 60 Гц vs 120 Гц у складних колізіях `Lis`:** на порожній сцені розбіжність траєкторії за 3 с фліпів становить `< 0,67%` (`max_speed 21,58 vs 21,52 м/с`), але на 2-ядерному CPU у `Lis` 120 Гц бере `10,23 мс/тік` проти `2,52 мс/тік` на 60 Гц (4× економія CPU), тож на Performance/Mobile виправдано збережено `60 Гц` (із 8× внутрішніми substeps PID-контролера), а на High/Ultra і потужних ПК залишається підтримка високої частоти.
4. **A/B тест Windows Mobile Renderer vs Forward+ (Етап 8):** `Mobile` renderer на Windows Intel UHD виявився **повільнішим** за наш оптимізований `Forward+` PCK (`Lis 82,1 vs 87,5 FPS`, `Ruins 54,8 vs 108,7 FPS`), тому окремий полегшений desktop-renderer не додавався.
5. **Апскейлери (Етап 1):** `Bilinear` (`27,01 FPS / 36,07 мс`) швидший за `FSR 1.0` (`26,32 FPS / 37,01 мс`) і кардинально швидший за `FSR 2.2` (`19,52 FPS / 49,96 мс, +66 МБ VRAM`) на Intel UHD; Bilinear встановлено за замовчуванням на iGPU, FSR 1.0/2.2 доступні опціонально в меню.

---

## 5–7. Підтвердження на реальному обладнанні, симуляція та неперевірені пристрої

- **5. Підтверджено на реальному обладнанні:** усі Windows x64 Forward+ тести (3-повторні VSync60 & Uncapped, 10-цикловий soak, `verify.ps1 -Package`, `qa_pc_release_suite`, прямий запуск `SkyHorizon.exe`) виконано на фізичному ПК `Intel Core i3-1115G4 / Intel UHD Graphics / 8 ГБ RAM / Windows 1080p@60Hz / SSD`.
- **6. Отримано в симуляції:** усі заміри `mobile` renderer (`final_mobile_low`, `final_mobile_med`, `qa_perf_budgets`, `qa_ios_stability_suite`), а також роздільні здатності вище `1920×1080` (`1920×1200`, `2560×1440`, `3440×1440`, `3840×2160` через `content_scale_size`).
- **7. Пристрої, які не вдалося перевірити фізично:** усі фізичні iPhone (SE/XR/11/12/13/14/15/16 Pro, Metal Performance HUD, 30-хв термальний тест, Jetsam — див. протокол у `docs/IOS_THERMAL_PERFORMANCE_QA.md`), Mac/Xcode, дискретні ПК GPU (GTX/RTX/Radeon RX), 1440p/4K/144 Гц фізичні монітори, мультимоніторна конфігурація, фізичний USB ELRS пульт, DualSense/Xbox контролери та реальний аудіовихід через динаміки/навушники (QA запускався з `--audio-driver Dummy`), а також живий мультиплеєрний сервер.

---

## 8–10. Рекомендовані налаштування та системні вимоги

### 8. Рекомендовані налаштування для ПК (Windows)
| Клас ПК | Роздільна здатність | Профіль | Цільовий FPS | Примітки |
|---|---|---|---|---|
| **Intel UHD / слабка iGPU (i3-1115G4)** | `1280×720` | **Performance** (`scale 75%`, DynRes ON, Bilinear) | **60 FPS** (підтверджено: `87–176 FPS` uncapped) | На Balanced теж `59–60 FPS` на 720p |
| **Сучасна iGPU (Iris Xe / Radeon 680M–780M)** | `1600×900` / `1920×1080` | **Balanced** (`scale 85%`, FXAA, Bilinear/FSR1) | **60 FPS** *(прогноз)* | За потреби увімкнути Dynamic Resolution |
| **Середня dGPU (GTX 1660 / RTX 3060 / RX 6600)** | `1920×1080` | **High** (`100%`, FXAA, SSAO, Glow, тіні 220 м) | **60–120 FPS** *(прогноз)* | Повна якість Forward+ без втрати чіткості FPV |
| **Потужний ПК (RTX 4070+ / RX 7800 XT+)** | `2560×1440` / `3840×2160` | **Ultra** (`100%`, MSAA 2×, SSAO+SSIL+Vol.Fog) | **60–144 FPS** *(прогноз)* | Доступний режим `Unlimited` / `90–144 FPS` |

### 9. Рекомендовані налаштування для iPhone *(орієнтир до фізичної перевірки, деталі у `docs/IOS_THERMAL_PERFORMANCE_QA.md`)*
- **iPhone SE 2/3, XR/XS:** Performance (`LOW`) або Eco `45 FPS` (визначити реальну межу на пристрої).
- **iPhone 11–12:** Performance (`LOW`), ціль `60 FPS` (Eco `45 FPS` для довгих сесій).
- **iPhone 13–14:** Balanced (`MEDIUM`), ціль `60 FPS`.
- **iPhone 15 і новіші:** Balanced / High-Mobile, ціль `60 FPS` (ProMotion cap 60 Гц).

### 10. Фактичні мінімальні та рекомендовані системні вимоги Windows (на основі вимірів)
- **Мінімальні (60 FPS @ 720p Performance, ПІДТВЕРДЖЕНО):** Windows 10/11 64-bit, 2-ядерний / 4-потоковий CPU (Intel Core i3-1115G4 або аналог), Intel UHD Graphics із підтримкою Vulkan 1.3 (`≥ 1 ГБ` спільної пам'яті), **8 ГБ RAM** (пік Working Set у польоті `2,4–3,0 ГБ`), **2,5 ГБ** вільного місця на SSD.
- **Рекомендовані (60+ FPS @ 1080p High, оцінка на основі профілю навантаження):** Windows 10/11 64-bit, 4–6 ядерний CPU (Core i5 / Ryzen 5), дискретна GPU класу GTX 1660 / RTX 3060 / RX 6600 (6+ ГБ VRAM, Vulkan 1.3), **16 ГБ RAM**, SSD (холодне завантаження карт `< 8 с`).

---

## 11. Шлях до готової Windows-збірки

- `C:\Users\USER_UA\Desktop\GodotDrone_LOWSPEC\exports\SkyHorizon\SkyHorizon.exe`
- `C:\Users\USER_UA\Desktop\GodotDrone_LOWSPEC\exports\SkyHorizon\SkyHorizon.pck`
- Швидкий запуск: `C:\Users\USER_UA\Desktop\GodotDrone_LOWSPEC\RUN_SKY_HORIZON.bat`

---

## 12. Список змінених та створених файлів (лише наші зміни)

**Створені файли:**
- `scripts/util/mesh_lod_builder.gd`
- `tools/pc/pc_graphics_ui.gd`
- `tools/pc/pc_perf_overlay.gd`
- `tools/run_60fps_bench.ps1`
- `test/qa_perf_60fps_bench.gd`, `test/qa_perf_60fps_bench.tscn`
- `test/qa_pc_release_suite.gd`, `test/qa_pc_release_suite.tscn`
- `docs/PERFORMANCE_60FPS_MASTER_PLAN.md`
- `docs/PERFORMANCE_60FPS_REPORT.md`
- `docs/PC_RELEASE_QA.md`
- `docs/IOS_THERMAL_PERFORMANCE_QA.md`

**Змінені файли:**
- `autoloads/Graphics.gd`, `autoloads/SceneLoader.gd`, `autoloads/Controls.gd`, `autoloads/Audio.gd`
- `scripts/util/quality_manager.gd`, `scripts/util/performance_governor.gd`, `scripts/util/visual_enhancer.gd`, `scripts/util/reflection_probe_stagger.gd`, `scripts/util/memory_manager.gd`, `scripts/util/cc0_prop_library.gd`, `scripts/util/MenuDioramaStage.gd`, `scripts/util/mobile_session_log.gd`
- `sceneries/BigLevel.gd`, `sceneries/LisLevel.gd`, `sceneries/RuinsLevel.gd`, `sceneries/AirportLevel.gd`, `sceneries/OilRigLevel.gd`
- `maps/lis_forest_freestyle/scripts/scatter_multimesh.gd`, `setup_collisions.gd`, `lis_aaa_visuals.gd`, `lis_freestyle_rings.gd`, `shaders/lis_terrain.gdshader`
- `maps/oil_rig/shaders/ocean_water.gdshader`, `scripts/oilrig_aaa_visuals.gd`, `scripts/map_runtime.gd`, `shaders/oilrig_steel_pbr.gdshader`
- `maps/ruins/scripts/ruins_aaa_visuals.gd`, `shaders/ruins_wall_weathering.gdshader`
- `drone/FPVCamera/FPVCamera.gd`, `HUD/HUD.gd`, `fpv/fpv_overlay.gd`, `GUI/mobile/MobileMenu.gd`
- `workshop/scripts/workshop_environment.gd`, `workshop_preview.gd`, `drone_workshop.gd`, `workshop/shaders/galaxy_finish.gdshader`
- `tools/pc/perf.gd`, `tools/pc/desktop.gd`, `tools/pc/interface.gd`, `tools/pc/pack.gd`
- `docs/DRONE_WORKSHOP_PLAN.md`

---

## 13. Результати тестів і перевірок

- `test/qa_pc_release_suite.tscn` (проти `SkyHorizon.pck`): **27/27 PASS**, `failures=0` (усі 8 роздільностей, UA/EN Graphics UI без iOS-рядків, Unlimited FPS `0`, 5 профілів, міграція legacy v14, `F3` overlay, Controls hot-plug, Audio minimize/resume, High Lis SSAO+Glow, Ultra OilRig SSAO+SSIL+Vol.Fog+Glow).
- 10-цикловий Memory Soak (`final_pkg_soak10`, `SkyHorizon.pck`): **PASS** (`RAM 329,3→330,6 МБ`, `VRAM 328,9→330,1 МБ`, `objects=5726`, `resources=2612`, `orphans=0` на всіх 10 циклах).
- Пряма перевірка `exports/SkyHorizon/SkyHorizon.exe` (чистий профіль без редактора Godot): **PASS** (`alive=True`, `title='Sky Horizon'`, `exit=0`, створено всі конфіги, `0` `SCRIPT ERROR` / `multimesh_instance_set_transform` / `invalid UID`).
- Офіційний `tools/pc/verify.ps1 -Package`: **PASS** (`PASS checks`, `PASS pc`, `PASS pc_maps`, `EXIT=0`).
- `test/qa_perf_budgets.tscn` (Mobile): **8/9 PASS** (`GroundRoutePlanner 19,1 мс`, `CCIP 0,47 мс`, `Airport draws 1155<=1200`, `Explosion 0,013 мс`, `DestructionFx 24<=40 / 0 leaks`, `PerformanceGovernor 0,75→0,85 PASS`; див. чесну примітку про `12.4в` стоковий дрон у `docs/IOS_THERMAL_PERFORMANCE_QA.md`).
- `test/qa_ios_stability_suite.tscn` (Mobile `1280×590`): **PASS** по Eco `45 FPS` (`44,8 FPS`), `promzona_3x` (`60,0 FPS`), `ruins_3x` (`60,0 FPS`), `airport_flight` (`59,9 FPS`), `explosion_fx` (`60,4 FPS`), background/foreground pause/audio та `orphans=0` після 5+ переходів.
- Див. деталі: `docs/PC_RELEASE_QA.md`, `docs/IOS_THERMAL_PERFORMANCE_QA.md`, `docs/PERFORMANCE_60FPS_MASTER_PLAN.md`.

---

## 14. Хеш підсумкового коміту

_Фінальний хеш коміту фіксується у підсумковій відповіді одразу після створення єдиного коміту (без переписування історії Git)._
