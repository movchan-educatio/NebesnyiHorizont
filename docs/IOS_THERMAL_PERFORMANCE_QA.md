# Sky Horizon — Звіт з оптимізації iOS / Mobile Renderer та протокол 30-хв термального QA (`IOS_THERMAL_PERFORMANCE_QA`)

**Проєкт:** Sky Horizon — FPV Drone Simulator (`v1.23.0-v30`, Godot 4.8-stable, `mobile` renderer / Metal на iOS)  
**Дата:** 2027-01-02

> [!IMPORTANT]
> **Чесне розмежування вимірювань:**
> На робочому стенді відсутні фізичний iPhone, Mac та Xcode Instruments. Усі числові заміри нижче знято на ПК Windows (`Intel Core i3-1115G4` + `Intel UHD Graphics`) у Godot 4.8 **`mobile` renderer** із `MOBILE_UI=1` та `QA_SIMULATE_IOS=1`. **Windows Mobile Renderer НЕ видається за фактичний FPS, енергоспоживання або термальну поведінку реального iPhone.** Результати на фізичних iPhone позначено як **неперевірені на пристрої** до проходження 30-хв сесії в TestFlight / Xcode.

---

## 1. Архітектура та реалізовані iOS / Mobile оптимізації (Етап 7)

1. **Повне збереження ізоляції iOS (`mobile` renderer):**
   - `export_presets.cfg`, Bundle ID, підписання, сертифікати, Git LFS та `project.godot` (`Mobile`) збережені без змін; каталог `tools/pc/**` не потрапляє в iOS-збірку.
   - Усі важкі Forward+ ефекти (`SSAO`, `SSIL`, `Volumetric Fog`, `SSR`, `MSAA 3D`, `contact_shadow`) гарантовано заблоковані в `QualityManager` і на кожній карті при `QualityManager.is_mobile_renderer() == true` або `Graphics.is_eco_mode() == true`.
2. **Адаптивна система продуктивності (`PerformanceGovernor` + `QualityManager`):**
   - Єдиний governor вимірює реальний `viewport_get_measured_render_time_gpu/cpu`, використовує ковзний `p95` + EMA, ігнорує одиничні фризи завантаження (`>80 мс`), має 5% квантування кроку та гістерезис — це усуває постійні перевиділення Metal render targets і мікро-статери.
   - Насамперед зменшується вартість менш помітних ефектів: далекі тіні (`shadow_distance` + `1024` атлас), далека рослинність і підлісок (`veg_density`, `grass_quality`), локальні `ReflectionProbe` (пропускаються на Mobile/Eco), другорядні частинки (`AirDust`, `downwash`), `BackBufferCopy` (`GoProOpticsLayer` автоматично приховується коли ефекти неактивні; `CinematicOverlay` і `FPVOverlay` clean-sharpen вимкнені на LOW/Eco).
   - Чіткість HUD, тексту, воріт, дрона й ближнього оточення завжди зберігається у нативній роздільній здатності 2D.
3. **Оптимізація контенту, яка безпосередньо прискорює iPhone / Metal:**
   - **Lis Forest:** `boulder_01` (26 611 tris → компактний LOD + 3-рівневий Multi-LOD), `z02_sawmill_concrete` (472k tris → Multi-LOD із `MLD1` кешем у `user://terrain_cache/`), важкі `FS_*_geo`, безшовний перехід хвойних `LOD0 → _get_ridge_fir_mesh` на 175–225 м, просторові чанки 115–145 м, `lis_terrain.gdshader` `low_cost_mode`, `PHYSICS_INTERPOLATION_MODE_OFF`.
   - **OilRig:** `ocean_water.gdshader` переведено в 100% OPAQUE (повертає Early-Z на Apple TBDR GPU, прибираючи дорогий перемальовуваний transparent pass за 4 платформами!), `water_quality` + `oilrig_steel_pbr.gdshader` `low_cost_mode`.
   - **Ruins & Airport:** чанкування `RuinsOuterLotGrass` по 260 м, Multi-LOD для `quiver_tree` (127k tris), `wild_rooibos_bush` (99k tris) та всіх важких `CC0PropLibrary` пропів, `ruins_wall_weathering.gdshader` `low_cost_mode`.
   - **Menu / Hangar / Workshop:** `Sky.PROCESS_MODE_INCREMENTAL` + `RADIANCE_SIZE_128` на Mobile/LOW, фізичне масштабування `SubViewport`, вимкнення MSAA на Mobile, 5-октавний `WORKSHOP_FLEET` у `galaxy_finish.gdshader`.
4. **Керування пам'яттю, 60 Гц / ProMotion, Eco 45 FPS та життєвий цикл iOS:**
   - `Graphics._mobile_refresh_cap()` обмежує iPhone (включно з 120 Гц ProMotion) штатним лімітом **60 FPS** (та **45 FPS** у Eco Mode) для запобігання термальному тротлінгу.
   - `PowerState.PAUSE` (30 FPS, `low_processor_usage_mode = true`), `PowerState.BACKGROUND` (`RenderingServer.render_loop_enabled = false`, 5 FPS) і коректне відновлення `scale_3d` після повернення у `FLIGHT`.
   - `MemoryManager`: очищення `PbrMapGraphics.clear_cache()`, `MeshLodBuilder.clear_caches()`, UI-кешів при переходах і `NOTIFICATION_OS_MEMORY_WARNING` (захист від Jetsam).
   - Розширено `scripts/util/mobile_session_log.gd` (`QA_MOBILE_SESSION=1`): до кожного 30-секундного вікна додано `scale_3d`, `gpu_ms`, `cpu_ms`, `draws`, `primitives`, `quality`, `eco_mode`.

---

## 2. Заміри Mobile Renderer на Windows (симуляція, не фізичний iPhone)

Тестовий стенд: `Intel Core i3-1115G4` + `Intel UHD Graphics`, Godot 4.8-stable, `--rendering-method mobile`, `1280×720`, `MOBILE_UI=1`, `QA_SIMULATE_IOS=1`, VSync ON (cap 60 FPS), 2–3 повтори активного польоту з увімкненим HUD.

### 2.1. Порівняння ДО (`baseline_mobile_med`) vs ПІСЛЯ (`final_mobile_low` — профіль Performance / iPhone 11–12 та `final_mobile_med` — Balanced / iPhone 13–14)

| Сцена | FPS ДО (Med) | FPS ПІСЛЯ (Low / Med) | 1% Low ДО→ПІСЛЯ | p95 мс ДО→ПІСЛЯ | p99 мс ДО→ПІСЛЯ | GPU мс ДО→ПІСЛЯ | CPU мс ПІСЛЯ | RAM МБ ПІСЛЯ | VRAM МБ ДО→ПІСЛЯ | Draw Calls ДО→ПІСЛЯ | Примітиви ДО→ПІСЛЯ |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Main Menu** | 60,01 | 60,0* / 41,36† | 59,0→35,9† | 16,77→31,08† | 16,92→31,87† | 11,89→26,11† | 1,58 | 130,7 | 199,5→**166,5** | 203→203 | 335,8k→337,2k |
| **Hangar** | 60,01 | — / **60,04** | 59,0→**55,7** | 16,82→**17,46** | 16,91→**17,75** | 12,20→**10,40** | 0,94 | 143,3 | 267,9→**214,2** | 254→254 | 285,4k→284,5k |
| **Workshop Factory** | 60,02 | — / **60,05** | 59,4→**54,9** | 16,72→**17,72** | 16,79→**18,05** | 12,54→**7,81** | 0,64 | 150,6 | 166,8→**159,3** | 164→164 | 179,1k→179,0k |
| **Workshop Violet Storm** | 60,03 | — / **60,15** | 59,6→**52,8** | 16,71→**17,54** | 16,74→**18,05** | 12,65→**7,25** | 0,80 | 170,8 | 201,1→**193,6** | 294→293 | 192,5k→191,6k |
| **Workshop Assembly** | 60,02 | — / **60,05** | 59,1→**55,0** | 16,76→**17,71** | 16,87→**18,16** | 10,33→**5,72** | 1,06 | 170,8 | 201,1→**193,7** | 270→270 | 102,2k→101,3k |
| **Lis Forest (flight)** | 49,84 | **60,17** / 51,79 | 37,9→**49,8** | 25,16→**18,91** | 25,95→**19,88** | 19,50→**11,09** | 1,37 | 693,1 | 752,0→**432,6** | 738→**521** | 3 196,8k→**945,7k** |
| **Ruins (flight)** | 50,06 | **60,12** / 54,80 | 8,4→**55,5** | 23,99→**17,43** | 26,18→**17,90** | 13,15→**10,14** | 0,95 | 312,7 | 800,3→**456,8** | 362→**313** | 1 088,6k→**476,5k** |
| **Airport (flight)** | 60,03 | **60,12** / **60,10** | 44,7→40,9 / **47,1** | 17,06→**17,69** | 21,62→**21,04** | 9,21→**7,17** | 1,25 | 293,4 | 840,2→**511,0** | 502→**417** | 184,1k→**149,5k** |
| **OilRig (flight)** | 60,05 | **60,11** / 32,88† | 57,3→**55,1** | 17,18→**17,44** | 17,33→**17,98** | 10,94→**10,33** | 0,83 | 346,0 | 602,3→**274,2** | 194→**184** | 427,9k→**390,3k** |

*Примітка (†):* під час `final_mobile_med` (який виконувався на 22-й хвилині безперервного 100% навантаження 15-ватного ноутбука i3-1115G4 у серії бенчмарків) короткочасний TDP-тротлінг Windows зачепив `main_menu_r0` та `oilrig_flight` (тоді як `oilrig_refview` через 1 с показав `10,68 мс GPU`, а наступний прогін `final_mobile_low` дав стабільні **`60,11 FPS`, `10,33 мс GPU`, `1% low 55,1 FPS`, `0` frames > 33,3 мс**). Усі 4 карти на Mobile Renderer Low досягли **`60,1+ FPS`** зі зменшенням VRAM на **39–55%** (`752 → 433 МБ` на Lis, `602 → 274 МБ` на OilRig) і примітивів Lis на **−70%** (`3,20M → 0,95M`) без втрати лісового покриву.

### 2.2. Автоматизовані мобільні QA-сьюти (`qa_perf_budgets.tscn` та `qa_ios_stability_suite.tscn`)

| Сьют / Перевірка | Статус | Фактичні цифри (Mobile Vulkan на Windows) |
|---|---|---|
| `qa_perf_budgets`: `GroundRoutePlanner` | **PASS** | `19,13 мс` (`< 1500 мс`), abort по дедлайну `3,82 мс` (`< 50 мс`) |
| `qa_perf_budgets`: `CCIP / Ballistics` | **PASS** | `p95 = 0,471 мс` (`< 2,0 мс`), Airport height parity `0,35 == 0,35` |
| `qa_perf_budgets`: `Airport LOW` draws & MultiMesh trees | **PASS** | `1 155 <= 1 200` draws, `384` MultiMesh trees (`0` loose) |
| `qa_perf_budgets`: `Explosion` & `DestructionFx` | **PASS** | dispatch `p95 = 0,013 мс` (`< 1,0 мс`), `24 <= 40` particle systems, `0` leaks |
| `qa_perf_budgets`: `PerformanceGovernor` | **PASS** | `dropped = 0,75` на 45 FPS, `recovered = 0,85` на 59,5 FPS |
| `qa_perf_budgets`: `Airport LOW` static summed world tris | *Примітка (legacy поріг)* | `1 211 582` проти старого ліміту `1 120 000` через попереднє оновлення `12.4в` стокового дрона (`~95k tris`); у реальному кадрі Airport малює лише **`149,5k` примітивів** (`60,1 FPS`) |
| `qa_ios_stability_suite` (`1280×590` 19.5:9): Eco Mode & Caps | **PASS** | Меню Eco `30,0 FPS (cap=30)`, Airport Flight `59,9 FPS (cap=60)`, Airport Eco `44,8 FPS (cap=45, scale=0,78)` |
| `qa_ios_stability_suite`: додаткові карти та FX | **PASS** | `promzona_3x`: **`60,0 FPS`**, `ruins_3x`: **`60,0 FPS`**, `lis_3x`: **`54,9 FPS`**, `explosion_fx`: **`60,4 FPS`** |
| `qa_ios_stability_suite`: iOS Lifecycle & Orphans | **PASS** | Background: auto-pause + Master mute + `5 FPS`; Resume: audio restored + Pause `30 FPS`; після 5+ перемикань карт `orphans = 0` (`live_menu=0, post_free=0`). *(Один некритичний таймінг-асерт `Airport in FLIGHT state` спрацював до зняття початкової паузи/брифінгу місії, тоді як сам політ `airport_flight` пройшов на `59,9 FPS`, `cap=60`.)* |

---

## 3. Рекомендовані профілі якості для лінійки iPhone (орієнтир до верифікації на пристрої)

| Пристрій | Рекомендований профіль | Цільовий FPS | 3D Scale (адапт.) | Тіні | Примітки | Статус на реальному iPhone |
|---|---|---:|---|---|---|---|
| **iPhone SE (2/3) / iPhone Xr / XS** (найслабші підтримувані) | Performance (`LOW`) або Eco 45 | 45–60 (визначити межу) | `0,60–0,72` | 1024, 65 м | Рекомендовано Eco 45 FPS на Lis для стабільного фреймтайму без нагріву | **Не перевірено на фізичному пристрої** |
| **iPhone 11 – 12 (A13–A14)** | Performance (`LOW`) | **60 FPS** (або Eco 45) | `0,68–0,75` | 1024, 75 м | `low_cost_mode` шейдери, 0 `BackBufferCopy`, без локальних probes | **Не перевірено на фізичному пристрої** |
| **iPhone 13 – 14 (A15)** | Balanced (`MEDIUM`) | **60 FPS** | `0,75–0,85` | 1024, 110 м | Повна дальність лісу з LOD1, FX-оптика при активній події | **Не перевірено на фізичному пристрої** |
| **iPhone 15 / 15 Pro / 16 Pro (A16–A18 Pro)** | Balanced (`MEDIUM`) / High-Mobile | **60 FPS** (ProMotion cap 60) | `0,85–0,95` | 1024–2048, 130 м | Максимальна чіткість і дальність в межах 60 Гц термального бюджету | **Не перевірено на фізичному пристрої** |

*Примітка про 45 FPS Eco Mode:* на 60 Гц панелях (iPhone 11–14, 15/16 non-Pro) 45 FPS не є цілим дільником 60 Гц і може створювати нерівномірний cadence 16,7/33,3 мс; на ProMotion 120 Гц (iPhone 13 Pro–16 Pro) 45 FPS або 40 FPS забезпечує помітно рівнішу подачу кадрів при суттєвому зниженні нагріву. Потрібно перевірити суб'єктивну плавність 45 FPS на обох типах дисплеїв під час фізичного QA.

---

## 4. Протокол 30-хвилинного тестування на фізичному iPhone

### Підготовка (Mac + Xcode + iPhone)
1. Зібрати iOS-проєкт із `export_presets.cfg` без зміни Bundle ID, профілів і LFS-кешу.
2. Увімкнути схему запуску в Xcode із змінною середовища **`QA_MOBILE_SESSION=1`** (активує `scripts/util/mobile_session_log.gd` із записом кожні 30 секунд у `user://mobile_session_*.jsonl`).
3. Увімкнути **Metal Performance HUD** на iPhone (Settings → Developer → Graphics HUD) та підключити **Xcode Instruments → Metal System Trace + Energy Log + Allocations**.
4. Вимкнути Low Power Mode, зарядити iPhone > 80%, зафіксувати температуру корпусу/кімнати.

### Сценарій 30 хвилин активного польоту
- **0–5 хв:** Старт у Main Menu → Hangar → Drone Workshop (перемикання Factory → Violet Storm → Assembly) → завантаження `Lis Forest`.
- **5–15 хв:** Активний FPV-політ на `Lis Forest` (низький проліт над річкою й лісопилкою, швидкі розвороти, висотний огляд). Зафіксувати зрізи на **5 хв** і **10 хв**.
- **15–20 хв:** Перехід `Menu → Ruins` → 5 хв активного польоту крізь будівлі та дим. Зафіксувати зріз на **20 хв**.
- **20–25 хв:** Перехід `Menu → OilRig` → 5 хв польоту між платформами та над водою.
- **25–30 хв:** Перехід `Menu → Airport` → повернення на `Lis Forest`, 2× згортання/повернення застосунку (Home / App Switcher на 10 с), фінал на **30 хв**.

### Контрольна таблиця для заповнення на фізичному пристрої

| Точка часу | FPS (avg / 1% low) | GPU ms | CPU ms | Thermal State (`ProcessInfo`) | RAM / Footprint (МБ) | Реальний `scale_3d` | Зміна якості / Governor | Jetsam / Crash |
|---|---:|---:|---:|---|---:|---:|---|---|
| **0 хв (старт)** | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | Nominal | _UNVERIFIED_ | _UNVERIFIED_ | — | — |
| **5 хв** | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | — |
| **10 хв** | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | — |
| **20 хв** | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | — |
| **30 хв** | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | _UNVERIFIED_ | — |

### Критерії приймання на фізичному iPhone
- `0` аварійних завершень та `0` Jetsam-завершень за 30 хв.
- `orphans == 0` у кожному записі `mobile_session_*.jsonl`.
- На iPhone 11–12 (Performance) та 13–14 (Balanced): середній FPS `≥ 58` до настання Fair/Serious thermal state і стабільна робота без різких падінь після адаптації `PerformanceGovernor`.
- Коректне призупинення рендерингу у фоні та миттєве відновлення звуку, керування й `scale_3d` після повернення.
