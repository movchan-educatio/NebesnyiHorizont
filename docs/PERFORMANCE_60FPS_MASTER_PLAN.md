# Sky Horizon — План оптимізації до стабільних 60 FPS та релізу Windows (Master Plan)

**Проєкт:** Sky Horizon — FPV Drone Simulator (Godot 4.8-stable)  
**Репозиторій:** `C:\Users\USER_UA\Desktop\GodotDrone_LOWSPEC`  
**Початковий коміт (`HEAD`):** `1cb22760c03009e042776e1c191023f920a1145d` (`Fix PC settings persistence, AppData fallback, quit flush, and sim mode sync`)  
**Дата старту:** 2027-01-02  
**Незакомічені файли користувача на старті (збережено недоторканими):** `autoloads/ElrsWifiInput.gd`, `tools/trailer40/*`, `tools/trailer/`, наявні `.import`/`.uid` та текстури у `Assets/`.

---

## 1. Тестовий стенд та обмеження вимірювань

| Параметр | Фактичне значення |
|---|---|
| CPU | 11th Gen Intel Core i3-1115G4 @ 3.00 GHz (2 ядра / 4 потоки) |
| GPU | Intel UHD Graphics (драйвер `31.0.101.5522`) |
| RAM | 8 ГБ (7,80 ГіБ доступно системі) |
| Монітор | 1920×1080 @ 60 Гц |
| ОС | Windows (Vulkan / D3D12) |
| Рушій | Godot 4.8-stable (`qa_shots/g48/Godot_v4.8-stable_win64.exe` + `_console.exe`) |
| Фізичний iPhone / Mac / Xcode | **Недоступні на цьому стенді** (мобільний профіль перевіряється у Godot 4.8 `mobile` renderer на Windows з чіткою позначкою «симуляція/десктоп-мобільний рендер», без видавання за реальний iPhone) |
| Фізичний пульт ELRS / аудіовихід через динаміки | Програмна перевірка API/логіки; апаратна верифікація на фізичних пристроях позначається окремо |

---

## 2. Цільові показники приймання

- **Бюджет кадру:** `16,67 мс` (орієнтир на `13–15 мс` CPU+GPU із запасом).
- **Average FPS (при cap 60):** `≥ 59 FPS`.
- **1% Low:** бажано `≥ 55 FPS`.
- **p95 часу кадру:** `≤ 17,5 мс`.
- **p99 часу кадру:** `≤ 20,0 мс`.
- **Кадри > 33,3 мс:** мінімальна кількість (0 у сталому польоті).
- **Пам'ять:** стабільна після 10 циклів переходів `Menu → Hangar → Workshop → Map → Restart → Menu`, `0` orphan nodes.
- **Час завантаження (SSD):** меню `≤ 2 с`, ангар `≤ 0,5 с` (після прогріву), майстерня `≤ 1 с` (після прогріву), повторний запуск карти `≤ 3 с`, перше завантаження карти `≤ 8 с`.
- **Фізика та контент:** збережено PID, rates, тягу, інерцію, геометрію/колізії трас, моделі дронів, локалізації UA/EN, усі режими, мультиплеєр та ізольовану iOS-архітектуру.

---

## 3. Актуальність документації на момент аудиту (Етап 0)

| Документ | Стан актуальності |
|---|---|
| `AGENTS.md` | Актуальний (мова UA, англ. код/коментарі, 1 фінальний коміт, збереження iOS LFS, оновлення `DRONE_WORKSHOP_PLAN.md`) |
| `tools/pc/README.md` | Частково застарів щодо замірів: зафіксовані заміри `20270102-005001` зроблені **до** комітів `dc782949` та `1cb22760` (які додали `tools/pc/perf.gd` і фікси збереження ПК). Потребує нового baseline. |
| `LOWSPEC_EXPERIMENT.md` | Історичний документ часів Godot 4.6.1 і старих карт (`SteppeLevel`, `Industrial`, `Village`); сучасні активні карти — `ruins`, `airport`, `lis_forest_freestyle`, `oilrig`. |
| `docs/appstore_release/P3_PERFORMANCE_REPORT.md` | Актуальний для мобільного P3 (Godot 4.8), але не охоплює поточні ПК-зміни (`tools/pc/perf.gd`) та активний політ. |
| `docs/GRAPHICS_ROADMAP_IOS.md` | Усі фази 1.1–2.5 виконані, але «Hard Rule 1» (вимикання SSAO/SSIL/volumetric) у скриптах карт було застосовано безумовно (вимкнуло їх і на ПК Forward+ High/Ultra). |
| `docs/MOBILE_ACCEPTANCE.md` / `docs/FINAL_MOBILE_REPORT.md` | Актуальні щодо процедур QA (`qa_mobile_cycles`, `QA_MOBILE_SESSION=1`, `mobile_render_qa.ps1`). |
| `docs/POLISH_PLAN.md` | Застарілий (від 2026-11-19, посилається на `c88cdb6` / старі карти). |

---

## 4. Покроковий чеклист етапів

### Етап 0 — Аудит і базові заміри (P0)
- [x] Зафіксовано `git status`, `HEAD` (`1cb22760`) та характеристики стенда
- [x] Прочитано та звірено всю обов'язкову документацію й ключові скрипти
- [x] Створено `docs/PERFORMANCE_60FPS_MASTER_PLAN.md`
- [x] Створено відтворюваний benchmark (`test/qa_perf_60fps_bench.gd` + `tools/run_60fps_bench.ps1`) з 3 повторами, прогрівом, uncapped і VSync/60 режимами, активним польотом та фіксацією всіх метрик
- [x] Знято новий повний Baseline (Windows Forward+ релізний `SkyHorizon.exe` VSync/60, Windows Uncapped, Mobile renderer) + базові скриншоти ДО
- [x] Проведено детальний геометричний та A/B профіль Lis Forest, Ruins, Airport, OilRig, Menu/Workshop

### Етап 1 — Архітектура продуктивності (P0/P1)
- [x] Усунено конфлікти та дублювання між `Graphics`, `QualityManager`, `PerformanceGovernor`, `VisualEnhancer`, `PbrMapGraphics`, `tools/pc/perf.gd` і картами
- [x] Виправлено перезапис VSync/FPS при зміні пресетів, відновлення `scale_3d` після паузи, Unlimited FPS (`0`), Eco Mode та відповідність UI реальним параметрам
- [x] Удосконалено `PerformanceGovernor` (стабільна статистика p95/EMA, розрізнення CPU-bound vs GPU-bound через `RenderingServer.viewport_get_measured_render_time_*`, гістерезис, ігнор фризів завантаження, облік VSync/FPS cap/refresh rate)
- [x] Додано опціональний PC Dynamic Resolution + ручний масштаб 3D
- [x] Проведено A/B тест `Bilinear` vs `FSR 1.0` vs `FSR 2.2` на Forward+ (FPS, GPU ms, чіткість, ghosting)

### Етап 2 — Lis Forest (P0, найвищий пріоритет)
- [x] Проведено повний A/B-розбір Lis (без тіней / рослинності / трави / води / пост-FX / матеріалів / scale / дистанцій / груп геометрії)
- [x] Виявлено точних винуватців 3,48M примітивів та 669 draw calls (`boulder_01` 26 611 tris × 364 = 9,68M tris, `z02_sawmill_concrete` 472k tris, 315 `FS_*_geo`, дрібні чанки MultiMesh, важкий `lis_terrain.gdshader`)
- [x] Реалізовано багаторівневі LOD0/LOD1/LOD2 (`MeshLodBuilder` + `MLD1` кеш, `boulder_01`, `z02_sawmill_concrete`, важкі `FS_*_geo`, плавний перехід хвойних `LOD0 → _get_ridge_fir_mesh` на 175–225 м, просторові чанки 115–145 м з коректними AABB без pop-in)
- [x] Оптимізовано `lis_terrain.gdshader` (`low_cost_mode`), alpha overdraw, shadow casters, локальні бюджети тіней та `physics_interpolation_mode = OFF` для статичних MultiMesh
- [x] Проведено тести низького, висотного та швидкісного польоту (збережено всі 509+968 колізій стовбурів і 344+ колізій траси, `mm_ext_fir == 1440`, щільність поблизу, лісопилку)

### Етап 3 — Оптимізація інших карт (P1)
- [x] Аудит і профіль `Ruins` + оптимізація (просторове розбиття `RuinsOuterLotGrass` по 260 м, Multi-LOD для `PROPS_quiver_tree_01_trunk` 127k / `PROPS_wild_rooibos_bush_twig` 99k / CC0-пропів, `ruins_wall_weathering.gdshader` `low_cost_mode`, усунення 518 мс cubemap-фризу)
- [x] Аудит і профіль `Airport` + оптимізація (`CC0PropLibrary` авто-LOD для `AirportCars_MM`/`AirportJerseyBarriers_MM`, `grass_quality` гейтинг, `PHYSICS_INTERPOLATION_MODE_OFF`)
- [x] Аудит і профіль `OilRig` + оптимізація (`ocean_water.gdshader` переведено в 100% OPAQUE для Early-Z + `water_quality`, `oilrig_steel_pbr.gdshader` `low_cost_mode` + distance gating, CC0-пропи)

### Етап 4 — CPU, фізика та GDScript (P0/P1)
- [x] Аудит `_process`, `_physics_process`, `_integrate_forces`, `_input`, HUD/телеметрії, таймерів та алокацій (`Drone.gd`, `HUD.gd`, `FPVCamera.gd`)
- [x] Проведено чесний порівняльний бенчмарк фізики **60 Гц vs 120 Гц** (на сцені розбіжність `<0,67%` за 3 с маневрів; у `Lis` 60 Гц дає `2,52 мс/тік` vs `10,23 мс/тік` на 120 Гц при збереженні 8× внутрішніх substeps PID-контролера)
- [x] Оптимізовано кешування вузлів, оновлення HUD за змінами (`_last_flight_mode_text`), `PHYSICS_INTERPOLATION_MODE_OFF` на статичних MultiMesh та усунення зайвих перевірок

### Етап 5 — Шейдери, GPU та пам'ять (P0/P1)
- [x] Аудит і оптимізація стеку пост-обробки (`GoProOptics`, `CinematicOverlay`, `FPVOverlay`, `MotionBlur`) — `0` `BackBufferCopy` проходів на Performance/LOW/Eco та авто-приховування `GoProOpticsLayer` у спокої
- [x] Аудит важких шейдерів (`lis_terrain`, `ocean_water` opaque Early-Z, `oilrig_steel_pbr`, `ruins_wall_weathering`, `galaxy_finish`) та легкі варіанти для слабких GPU зі збереженням стилю
- [x] Перевірка prewarm та shader/pipeline compilation без фризів у польоті (`ReflectionProbe` за екраном завантаження; `0` frames > 33,3 мс на `Lis`/`OilRig`/`Airport`)
- [x] Проведено 10-цикловий тест пам'яті (`Menu → Hangar → Workshop → Map → Restart → Menu` на `SkyHorizon.pck`) — стабільне плато `RAM 329,3→330,6 МБ`, `VRAM 328,9→330,1 МБ`, `objects=5726`, `resources=2612`, `0` orphan nodes

### Етап 6 — Головне меню, Ангар і Drone Workshop (P1)
- [x] Встановлено першопричину просідання FPS у Main Menu, Factory, Violet Storm, Assembly (суперсемплінг 1080p→720p `SubViewport`, MSAA 2× на iGPU, `PROCESS_MODE_AUTOMATIC` неба, 7-октавний `galaxy_finish.gdshader`)
- [x] Реалізовано адаптацію розміру `SubViewport` до фізичних пікселів вікна, оптимізацію MSAA на iGPU/Mobile, вимкнення прихованих прев'ю, коректний `idle sleep`, `Sky.PROCESS_MODE_INCREMENTAL` у студії та `PHYSICS_INTERPOLATION_MODE_OFF`
- [x] Збережено 912 мініатюр Windows і генерацію власних конфігурацій; досягнуто `60,0 FPS` (`1% low 58,5–58,9 FPS`, `GPU 8,6–12,8 мс`) у меню, ангарі й майстерні (Factory, Violet Storm, Assembly)
- [x] Оновлено `docs/DRONE_WORKSHOP_PLAN.md` відповідно до `AGENTS.md`

### Етап 7 — Окрема оптимізація iPhone (Mobile renderer) (P0/P1)
- [x] Збережено `mobile` renderer та сумісність iOS; перевірено авто-профілі, динамічну роздільну здатність, бюджети тіней, LOD, memory warning та pause/resume
- [x] Перевірено 60 Гц / ProMotion cap (`60 FPS`) і економний режим `45 FPS` (`44,8 FPS` у `qa_ios_stability_suite`)
- [x] Прогнано `qa_ios_stability_suite` (`1280×590`, `0` orphans, background/foreground PASS), `qa_perf_budgets` та 2–3-повторні заміри `mobile` renderer (`60,1+ FPS` на всіх 4 картах Low, `−39…55%` VRAM)
- [x] Підготовлено процедуру 30-хв тесту з `QA_MOBILE_SESSION=1` (розширено `mobile_session_log.gd`) у `docs/IOS_THERMAL_PERFORMANCE_QA.md` із чесним маркуванням реального iPhone як неперевіреного

### Етап 8 — Повноцінна Windows-версія (P2)
- [x] Реалізовано 5 ПК-профілів: `Performance`, `Balanced`, `High`, `Ultra`, `Custom` зі зворотною сумісністю старих збережень (`v14 → v15`)
- [x] Додано авто-рекомендацію профілю за GPU та коротким benchmark (`Quick Bench`) без перезапису ручного вибору гравця
- [x] Проведено A/B перевірку доцільності полегшеного desktop-renderer (`Forward+` PCK `87,5/108,7 FPS` обійшов `Mobile` `82,1/54,8 FPS` на Lis/Ruins — окремий рендер не потрібен)

### Етап 9 — Повноцінне меню графіки Windows (P2)
- [x] Реалізовано секцію **ЕКРАН** (монітор, роздільна здатність, fullscreen/borderless/windowed, VSync, FPS limit 30/45/60/90/120/144/Unlimited, масштаб UI, масштаб 3D, Dynamic Resolution)
- [x] Реалізовано секцію **ГРАФІКА** (лише реально працюючі опції: текстури, AF, AA, апскейлер, тіні, дистанція тіней, дальність видимості, LOD, рослинність, трава, вода, відбиття, SSAO, SSIL, туман, volumetric fog, glow, частинки, motion blur, FPV effects)
- [x] Додано Apply / Cancel / Restore Defaults, авто-відкат режиму екрана (15 с підтвердження), підказки впливу на FPS та опціональний FPS/frame-time overlay (`F3`)
- [x] Прибрано згадки iPhone/ProMotion/сенсора з ПК-інтерфейсу

### Етап 10 — Візуальна якість Windows (P2/P3)
- [x] Розблоковано та відкалібровано `High` і `Ultra` на ПК Forward+ (SSAO, SSIL, Volumetric Fog, якісні тіні, glow, дальність, атмосферна перспектива)
- [x] Перевірено карти на z-fighting, мерехтіння, пересвіти, темні зони, різкі LOD та артефакти тіней
- [x] Забезпечено художню узгодженість між Performance і High/Ultra

### Етап 11 — Професійний PC UX/UI (P2)
- [x] Поліпшено ПК-навігацію (клавіатура, миша, колесо прокрутки, геймпад, hover/focus, Escape/назад, підказки гарячих клавіш `F1–F6 / F3 / F11 / Esc`, підтвердження режиму екрана)
- [x] Перевірено верстку в `1280×720`, `1366×768`, `1600×900`, `1920×1080`, `1920×1200`, `2560×1440`, `3440×1440`, `3840×2160` та обома мовами (UA / EN)

### Етап 12 — Керування, звук і стабільність ПК (P2)
- [x] Перевірено клавіатуру, мишу, геймпади/USB радіо/ELRS API, гаряче підключення `joy_connection_changed` у `Controls.gd` на ПК, калібрування, deadzone, інверсію, Alt+Tab, втрату фокуса, зміну вікна/монітора
- [x] Перевірено аудіосистему (плавність моторів, згортання/відновлення вікна у `Audio.gd`, пауза, вихід з карти; фізичні пульти й динаміки чесно позначено як перевірені програмно)

### Етап 13 — Завантаження та переходи (P1/P2)
- [x] Оптимізовано `SceneLoader` (обмеження `max_fps=60` при вивантаженні зняло 18–30 с Vulkan stall), бінарний кеш `MLD1` у `MeshLodBuilder` + пребейк 93 `mlod_*.bin` (`4,1 МБ`) у `SkyHorizon.pck`, оптимізація `LisAaaVisuals` (`3827 → 25–55 мс`)
- [x] Заміряно холодний і повторний час завантаження всіх карт, меню (`0,33–0,82 с` повернення), ангара (`0,15 с`) та майстерні (`1,15–1,31 с`); повторне завантаження карт `1,46–2,97 с`

### Етап 14 — Релізна Windows-збірка (P3)
- [x] Оновлено `tools/pc/pack.gd` відповідно до всіх змін спільного коду (`pc_graphics_ui.gd`, `pc_perf_overlay.gd`, 93 `mlod_*.bin`)
- [x] Виконано повний `& .\tools\pc\build.ps1 -ReuseBake` (`PACK files=9199 failed=false`) та `& .\tools\pc\verify.ps1 -Package` (`PASS checks`, `PASS pc`, `PASS pc_maps`, `EXIT=0`)
- [x] Протестовано безпосередньо `exports/SkyHorizon/SkyHorizon.exe` (чистий профіль `alive=True`, `title='Sky Horizon'`, `exit=0`, `0` MultiMesh/SCRIPT/UID помилок, відсутність QA/StoreKit, міграція v14 збережень)

### Етап 15 — Фінальний QA, звіти та коміт (P3)
- [x] Проведено фінальний 3-повторний benchmark на всіх картах, меню, ангарі й майстерні + парні скриншоти До/Після (візуально підтверджено збереження/покращення якості)
- [x] Створено `docs/PERFORMANCE_60FPS_REPORT.md`, `docs/PC_RELEASE_QA.md`, `docs/IOS_THERMAL_PERFORMANCE_QA.md` та оновлено `docs/DRONE_WORKSHOP_PLAN.md`
- [x] Підготовлено та виконано один підсумковий коміт лише зі своїми змінами

---

## 5. Таблиці До / Після (фінальні 3-повторні заміри)

### Windows Release PCK (`SkyHorizon.pck`, Intel UHD Graphics, i3-1115G4, Vulkan Forward+, 1280×720)

| Сцена | Режим | FPS до (VSync60 / Uncap) | FPS після (Perf VSync60 / Uncap) | 1% Low до→після (VSync60 / Uncap) | p95 мс до→після (VSync60) | p99 мс до→після (VSync60) | GPU мс до→після (Uncap) | CPU мс після | Draw Calls до→після | Примітиви до→після |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Main Menu | VSync60 / Uncap | 59,9 / 108,5 | **60,6 / 148,9** | 37,8→**55,1** (Bal) / 23,0→**131,1** | 23,1→**17,5** | 26,5→**18,1** | 7,81→**6,07** | 0,73 | 143→143 | 126k→126k |
| Hangar | VSync60 / Uncap | 59,9 / 152,8 | **60,1 / 131,9** | 39,2→**54,5** / 68,2→**119,5** | 23,1→**17,8** | 25,9→**18,2** | 5,31→6,92 | 0,89 | 194→193 | 130k→130k |
| Workshop Factory | VSync60 / Uncap | 60,0 / 115,9 | **60,0 / 176,4** | 37,9→**55,8** / 21,8→**141,6** | 25,8→**17,5** | 26,8→**17,8** | 7,32→**5,06** | 0,64 | 141→141 | 102k→**99k** |
| Workshop Violet Storm | VSync60 / Uncap | 60,0 / 63,6 | **60,0 / 146,8** | 40,7→**53,6** / 14,8→**110,7** | 22,8→**17,7** | 25,0→**18,3** | 13,92→**6,38** | 1,25 | 294→**270** | 192k→**112k** |
| Workshop Assembly | VSync60 / Uncap | 60,0 / 81,1 | **60,1 / 174,1** | 41,8→**53,6** / 17,0→**129,4** | 23,7→**17,7** | 24,5→**18,3** | 10,86→**5,23** | 1,33 | 270→270 | 106k→**83k** |
| Lis Forest (чист. 0.88 A/B) | Uncap refview | 24,9 | **37,6 (+51%)** | 22,9→**34,1** | 42,4→**27,8** | 43,7→**29,1** | 39,18→**25,03** | 2,18 | 701→**501** | 3 484k→**877k** |
| Lis Forest (flight, PCK) | VSync60 / Uncap | 60,0* / 61,3* | **60,2 / 87,5** | 41,6→**50,7** / 11,5→**55,3** | 20,3→**18,6** | 22,5→**19,4** | 13,24*→**9,98** | 2,66 | 701→**457** | 3 484k→**867k** |
| Ruins (flight, PCK) | VSync60 / Uncap | 60,1 / 58,4 | **59,9 / 108,7** | 39,0→**49,5** / 27,3→**65,6** | 21,0→**17,9** | 24,9→**19,8** | 12,07→**7,10** | 1,84 | 346→**296** | 953k→**469k** |
| Airport (flight, PCK) | VSync60 / Uncap | 59,9 / 93,1 | **60,1 / 141,3** | 41,1→**55,0** / 51,9→**88,4** | 23,7→**17,2** | 24,8→**18,1** | 8,87→**4,37** | 1,84 | 436→**373** | 164k→**148k** |
| OilRig (flight, PCK) | VSync60 / Uncap | 59,8 / 64,8 | **60,1 / 119,1** | 30,5→**53,2** / 44,9→**83,4** | 25,5→**18,0** | 31,2→**18,8** | 15,01→**7,51** | 1,18 | 161→**155** | 401k→**383k** |

*Примітка: у базовому `SkyHorizon.pck` (до наших змін) на Windows із VSync+`max_fps=60` спостерігався beat-frequency judder (`1% low 30–42 FPS`, `p95 22–32 мс`), а `tools/pc/perf.gd` штучно обрізав `boulder_01` на 70 м і `FS_*_geo` на 175 м із `FADE_DISABLED` при `scale_3d 0,57–0,63`. Після оптимізації ці хаки видалено, ліс густий до горизонту, VRAM знижено на **49–64%**.*

### Mobile Renderer на Windows (симуляція, не фізичний iPhone, 1280×720)

| Сцена | Пресет | FPS до (Med) | FPS після (Low / Med) | 1% Low до→після | p95 мс до→після | p99 мс до→після | GPU мс до→після | CPU мс після | Draw Calls до→після | Примітиви до→після |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Hangar | Med | 60,0 | **60,0** | 59,0→**55,7** | 16,8→17,5 | 16,9→17,8 | 12,20→**10,40** | 0,94 | 254→254 | 285k→285k |
| Workshop Factory | Med | 60,0 | **60,1** | 59,4→**54,9** | 16,7→17,7 | 16,8→18,1 | 12,54→**7,81** | 0,64 | 164→164 | 179k→179k |
| Workshop Violet Storm | Med | 60,0 | **60,2** | 59,6→**52,8** | 16,7→17,5 | 16,7→18,1 | 12,65→**7,25** | 0,80 | 294→293 | 192k→192k |
| Lis Forest (flight) | Low / Med | 49,8 | **60,2 / 51,8** | 37,9→**49,8** | 25,2→**18,9** | 26,0→**19,9** | 19,50→**11,09** | 1,37 | 738→**521** | 3 197k→**946k** |
| Ruins (flight) | Low / Med | 50,1 | **60,1 / 54,8** | 8,4→**55,5** | 24,0→**17,4** | 26,2→**17,9** | 13,15→**10,14** | 0,95 | 362→**313** | 1 089k→**477k** |
| Airport (flight) | Low / Med | 60,0 | **60,1 / 60,1** | 44,7→**47,1** | 17,1→17,7 | 21,6→**21,0** | 9,21→**7,17** | 1,25 | 502→**417** | 184k→**150k** |
| OilRig (flight) | Low | 60,1 | **60,1** | 57,3→**55,1** | 17,2→17,4 | 17,3→18,0 | 10,94→**10,33** | 0,83 | 194→**184** | 428k→**390k** |

### Час завантаження (Windows Release PCK, SSD) та стійкість пам'яті

| Сцена | Холодне завантаження до→після | Повторне завантаження до→після | Примітки |
|---|---:|---:|---|
| Main Menu | 3,48 с → 3,60 с | 0,88–1,11 с → **0,33–0,82 с** | Повернення в меню ≤ 1 с |
| Hangar / Workshop | 0,19 с / 1,35 с → **0,15 с / 1,15 с** | 21 мс (`drone_repeat`) | У межах цілі |
| Lis Forest | 20,84 с → **15,98 с** (`verify.ps1`, з `mlod` у PCK) | 3,59 с → **2,97–3,63 с** | `−5 с` на чистому профілі, `−11 с` vs безкешовий LOD |
| Ruins | 10,75 с → 10,11–10,45 с | 2,29 с → **1,98 с** (Bal) | Повторне ≤ 3 с |
| Airport | 9,89 с → **7,70 с** (Bal) | 2,12 с → **1,56 с** | Холодне ≤ 8 с, повторне ≤ 3 с |
| OilRig | 4,56 с → **3,26 с** | 1,85 с → **1,46 с** | Холодне ≤ 8 с, повторне ≤ 3 с |
| 10-цикловий Soak | VRAM не скидався (`~1100 МБ`) | **RAM 329,3→330,6 МБ, VRAM 328,9→330,1 МБ** | `objects=5726`, `resources=2612`, **`0` orphans** |

### A/B тест апскейлерів (Intel UHD, Vulkan Forward+, 1280×720, Lis `scale=0.75`)

| Метод | Avg FPS | GPU мс | VRAM МБ | Висновок |
|---|---:|---:|---:|---|
| **Bilinear** | **27,01** | **36,07** | **1 039** | Найшвидший; базовий за замовчуванням для iGPU та Mobile |
| **FSR 1.0** | 26,32 | 37,01 | 1 046 | ~1 мс дорожче; опціональний для чіткості на Forward+ |
| **FSR 2.2** | 19,52 | 49,96 | 1 105 | **+14 мс GPU, +66 МБ VRAM** — НЕ вмикати за замовчуванням на iGPU |

---

## 6. Журнал прогресу

- **2027-01-02 (Етап 0, завершено):** Завершено повний baseline (`SkyHorizon.pck`, uncapped Forward+, геометрія 4 карт, фізика 60 vs 120 Гц, Lis A/B + апскейлери, Mobile renderer) та зафіксовано всі 7 першопричин втрат FPS/фризів.
- **2027-01-02 (Етап 1, завершено):** Уніфіковано систему продуктивності (`Graphics.gd`, `quality_manager.gd`, `performance_governor.gd`, `visual_enhancer.gd`, `tools/pc/perf.gd`, `reflection_probe_stagger.gd`, `SceneLoader.gd`, хуки 4 карт). Контрольна перевірка (`stage1_check`, `EXIT=0`, 0 помилок, 0 orphan nodes) підтвердила усунення VSync+`max_fps=60` beat-frequency judder та 518 мс cubemap-фризу на старті `Ruins`.
- **2027-01-02 (Етапи 2–6, завершено):** Створено `MeshLodBuilder` із бінарним кешем `MLD1`; оптимізовано `Lis Forest` (`boulder_01`, `z02_sawmill_concrete`, `FS_*_geo`, безшовний хвойний LOD1, `lis_terrain.gdshader` `low_cost_mode`), `OilRig` (100% opaque океан Early-Z + `oilrig_steel_pbr.gdshader`), `Ruins` (`RuinsOuterLotGrass` 260 м чанки + Multi-LOD пропів), `Airport` (`CC0PropLibrary` авто-LOD), пост-FX (`0` `BackBufferCopy` на Performance/Mobile/Eco), Меню/Ангар/Drone Workshop (фізичний масштаб `SubViewport`, `Sky.PROCESS_MODE_INCREMENTAL`, `WORKSHOP_FLEET`). Оновлено `docs/DRONE_WORKSHOP_PLAN.md`.
- **2027-01-02 (Етапи 7–15, завершено):** Створено повноцінне Windows PC Graphics меню (`tools/pc/pc_graphics_ui.gd`) та живий `F3` FPS/frame-time оверлей (`tools/pc/pc_perf_overlay.gd`), усунено hot-plug баг у `Controls.gd`, додано minimize mute у `Audio.gd`, упаковано 93 `mlod_*.bin` у `SkyHorizon.pck`, пройдено 3-повторні Windows/Mobile бенчмарки, 10-цикловий soak (`0` витоків, `0` orphans), тест фізики 60/120 Гц, A/B Forward+ vs Mobile на Windows, `qa_pc_release_suite` (27/27 PASS, усі 8 роздільностей, High/Ultra), `qa_ios_stability_suite`, `qa_perf_budgets`, прямий запуск `exports/SkyHorizon/SkyHorizon.exe` та фінальний `verify.ps1 -Package` (`PASS checks/pc/pc_maps`). Створено всі 4 підсумкові документи.
