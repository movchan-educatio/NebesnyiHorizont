# Sky Horizon — План 3 масштабних оновлень (v2.0 – v3.0) та трекер виконання

> **Базова версія:** `v1.20.0 · Build 20` (Godot 4.8, `forward_plus` + `mobile`).
> **Правило ведення файлу:** після завершення кожного етапу або підпункту позначати його `[x]`, оновлювати зведену таблицю та журнал прогресу.

---

## Зведений трекер оновлень

| Оновлення | Назва | Статус | Готовність | Примітка |
|---|---|---|---|---|
| **Оновлення 1 (v2.0)** | Engine Core, Workshop Pro & DVR Studio | ✅ Виконано (код) | `[x]` | MapRegistry, TerrainHeightQuery, RAM Lis −216 МБ піку, Workshop Pro, Betaflight 4.5 Lab, WindField, VRS, Fiber, DVR & Blackbox Studio (`59/59` QA PASS). Подальше стиснення GLB `Lis` <520 МБ та iPhone Metal — окрема асет-ітерація. |
| **Оновлення 2 (v2.1)** | Tactical Operations 2.0 & Dynamic Battlefield | ⬜ Очікує | `[ ]` | Тактичний ШІ 2.0, зони ураження броні, контрзаходи, РЕБ 2.0 + ретранслятор, контракти, карта №5 ГЕС + FLIR |
| **Оновлення 3 (v2.2 / v3.0)** | Competitive FPV, Multiplayer 2.0 & Creator Hub | ⬜ Очікує | `[ ]` | Онлайн/LAN 4 режими + синхронізація Workshop, Freestyle Trick Engine, Acro Academy, редактор трас/місій із кодами |

---

## Оновлення 1 (v2.0) — «ENGINE CORE, WORKSHOP PRO & DVR STUDIO»

### Фаза 1.1 — Ядро, `MapRegistry`, розв'язування залежностей та RAM `Lis`
- [x] Створити єдиний реєстр карт `scripts/util/map_registry.gd` (`MapRegistry`) із канонічними ID (`ruins`, `airport`, `lis_forest_freestyle`, `oilrig`) та нормалізацією аліасів (`lis`, `oil_rig`).
- [x] Підключити `MapRegistry` у `autoloads/MultiplayerManager.gd`, `GUI/mobile/MultiplayerLobbyModal.gd`, `scripts/util/memory_manager.gd` (виправити розбіжність ID карт із `FullVersion` та `Progress`).
- [x] Створити легковаговий фасад `scripts/util/terrain_height_query.gd` (`TerrainHeightQuery`) без `preload` 10,3k-рядкового `frontline_terrain.gd`; перевести `combat/vehicle.gd`, `combat/enemy_infantry.gd`, `combat/ballistics.gd`, `combat/ambient_battle.gd`, `combat/chaos_battle.gd`.
- [x] Оптимізувати споживання RAM карти `Lis` (`scatter_multimesh.gd`, `setup_collisions.gd`, `LisLevel.gd`): звільнення тимчасових JSON-буферів, `CACHE_MODE_IGNORE` для `proto_*.glb` та очищення кешів форм після збірки (пік `1 016 → 800,7 МБ`, холодне завантаження `13,2 → 7,9 с`, `0` orphans; подальше стиснення <520 МБ потребує переекспорту `structures.glb`/`freestyle_protos.glb` у Blender).
- [x] Винести просторову систему вітру (`scripts/level/wind_field_system.gd`) та DVR-рекордер (`scripts/replay/dvr_flight_recorder.gd`) з моноліту `BigLevel.gd`.

### Фаза 1.2 — «WORKSHOP PRO» (Функціональна інженерія + Betaflight 4.5 Lab)
- [x] Створити `workshop/scripts/drone_engineering_spec.gd` (`DroneEngineeringSpec`): функціональні рівні моторів, пропелерів, батарей LiPo/Li-Ion, відео/зв'язку (вкл. оптоволокно), розрахунок TWR / маси / часу польоту / CoG, режим `STOCK / CUSTOM`, персистентність із `.bak` та перевірка `FullVersion`.
- [x] Створити `workshop/scripts/betaflight_tuning.gd` (`BetaflightTuning`) та розширити `drone/FlightController.gd`: незалежні PID по осях Roll/Pitch/Yaw, TPA, D-Min, Anti-Gravity, Feedforward, Horizon, Actual/Betaflight/Quick Rates, 4 пресети, по-дронові профілі та CRC16-код обміну `BF1-...`.
- [x] Створити UI `workshop/scripts/workshop_tuning_editor.gd` і додати вкладку `ТЮНІНГ PRO / TUNING PRO` у `Drone Workshop` (+ інтеграція Betaflight 4.5 Pro Lab у `QuadSettingsMenu.gd`).
- [x] Підключити живе застосування `DroneEngineeringSpec` і `BetaflightTuning` у `Drone.gd` та `RebSystem.gd` під час польоту.

### Фаза 1.3 — Аеродинаміка 2.0 + FPV DVR & Blackbox Replay Studio
- [x] Реалізувати просторові вітрові поля та турбулентність за конструкціями (`WindFieldSystem`: OilRig, Airport, Ruins, Lis).
- [x] Додати фізику **Vortex Ring State (VRS)** у `drone/Drone.gd` (нестабільність на різкому вертикальному спуску + вихід горизонтальним маневром + телеметрія `vrs_intensity`).
- [x] Поглибити модель оптоволоконного кабелю в `combat/reb_system.gd`: накопичена довжина траєкторії котушки, перевірка зачеплень/перегинів, натяг `fiber_tension` та обрив.
- [x] Створити 60 Гц кільцевий рекордер `scripts/replay/dvr_flight_recorder.gd` із маркерами подій та стисненим форматом `.shdvr`.
- [x] Створити `scripts/replay/blackbox_hud.gd` (осцилограф Roll/Pitch/Yaw Gyro vs Setpoint, газ, вольтаж, LQ, VRS, дуальні стіки) та `scripts/replay/dvr_replay_studio.gd` (таймлайн, `0.25x–2x`, 6 камер, 360° орбіта, FOV, фото-експорт, збереження/завантаження кліпів).
- [x] Додати вхід у **DVR Replay Studio** із `PauseMenu.gd` та `BigLevel.gd`.

### Фаза 1.4 — Автоматичне QA та регресія (Godot 4.8)
- [x] Створити комплексний автотест `test/qa_v20_engine_core.tscn` / `.gd` для всіх нових підсистем v2.0 (`59/59 PASS`, `0` помилок, `0` orphans).
- [x] Прогнати регресію у Godot 4.8: `qa_full_version` (`0` failures), `qa_mobile_menus_smoke` (`21/21 PASS`), `qa_mobile_safe_area` (`0` failures), `qa_workshop_stage6` (`0` failures), `qa_polish_collisions` (`51/51 PASS`) та замір RAM `Lis`.

---

## Оновлення 2 (v2.1) — «TACTICAL OPERATIONS 2.0 & DYNAMIC BATTLEFIELD»

- [ ] **2.1 Тактичний ШІ 2.0:** `BattlefieldDirector` (передача цілевказання РЛС → ППО/піхота), димові завіси техніки, антидронові рушниці/дробовики, «мангали» на техніці, модульні зони ураження броні (`ArmorHitbox` + BDA).
- [ ] **2.2 РЕБ 2.0, Контракти та Кар'єра 2.0:** мобільна машина РЕБ, дружній дрон-ретранслятор LOS, частотний стрибок, процедурний генератор щоденних контрактів, ланцюжки «Розвідка → Удар», 15 звань та 24 медалі.
- [ ] **2.3 Карта №5 «Гірська ГЕС / Каньйон» + Цикл доби й фізичний FLIR:** вертикальний Dam Dive, тунелі водоскидів, ≤ 450 МБ RAM, реальний thermal signature pass крізь дим і ніч.

---

## Оновлення 3 (v2.2 / v3.0) — «COMPETITIVE FPV, MULTIPLAYER 2.0 & CREATOR HUB»

- [ ] **3.1 Мультиплеєр 2.0 (Cloud + LAN):** стабільний `wss://`/GD-Sync релей, синхронізація дизайну `DW1-...`, 4 режими (FPV Racing League, Co-op Tactical Strike, Aerial Intercept PvP, Free-Roam + VTX Spectator).
- [ ] **3.2 Freestyle Trick Engine + Pro Acro Academy + Ghost Racing 2.0:** детектор FPV-трюків і комбо-множник, 10 уроків Acro з Ghost Stick Tutor, мульти-привиди та Apple Game Center.
- [ ] **3.3 In-Game Track & Mission Editor + Creator Hub:** 3D-редактор воріт і тактичних місій на ПК/мобільних, компактні CRC-коди `SH-TRK-...` / `SH-MSN-...`, вітрина тижня.

---

## Журнал прогресу

| Дата | Фаза | Результат |
|---|---|---|
| 2026-12-29 | Ініціалізація | Затверджено план 3 масштабних оновлень, створено трекер `docs/ROADMAP_V2_PLAN.md`, старт Оновлення 1 (v2.0). |
| 2026-12-29 | Оновлення 1 (v2.0) ✅ | Реалізовано `MapRegistry`, `TerrainHeightQuery` (розв'язано 5 бойових скриптів від `frontline_terrain.gd`), оптимізацію RAM `Lis` (`1016 → 800,7 МБ` пік, завантаження `−20..−40%`), `Workshop Pro` (`DroneEngineeringSpec` + `BetaflightTuning` + `BF1-...` + `WorkshopTuningEditor` + `QuadSettingsMenu` Lab), `WindFieldSystem`, VRS у `Drone.gd`, фізику котушки оптоволокна у `RebSystem`, 60 Гц `DvrFlightRecorder` (`.shdvr`), `BlackboxHud` і 6-камерну `DvrReplayStudio`. Усі тести Godot 4.8 пройшли з `0` failures (`qa_v20_engine_core` 59/59, `qa_full_version`, `qa_mobile_menus_smoke` 21/21, `qa_mobile_safe_area`, `qa_workshop_stage6`, `qa_polish_collisions` 51/51). |
