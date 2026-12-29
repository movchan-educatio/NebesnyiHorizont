# Sky Horizon — План 3 масштабних оновлень (v2.0 – v3.0) та трекер виконання

> **Базова версія:** `v1.20.0 · Build 20` (Godot 4.8, `forward_plus` + `mobile`).
> **Правило ведення файлу:** після завершення кожного етапу або підпункту позначати його `[x]`, оновлювати зведену таблицю та журнал прогресу.

---

## Зведений трекер оновлень

| Оновлення | Назва | Статус | Готовність | Примітка |
|---|---|---|---|---|
| **Оновлення 1 (v2.0)** | Engine Core, Workshop Pro & DVR Studio | ✅ Виконано (код) | `[x]` | MapRegistry, TerrainHeightQuery, RAM Lis −216 МБ піку, Workshop Pro, Betaflight 4.5 Lab, WindField, VRS, Fiber, DVR & Blackbox Studio (`59/59` QA PASS). Подальше стиснення GLB `Lis` <520 МБ та iPhone Metal — окрема асет-ітерація. |
| **Оновлення 2 (v2.1)** | Tactical Operations 2.0 & Dynamic Battlefield | ✅ Виконано (без карти №5) | `[x]` | `BattlefieldDirector` (РЛС→ППО + `GPUParticles3D` дим), `ArmorHitbox` + authored `cope_cage_*.glb`, C-UAS (`infantry_shotgun.glb` / `infantry_ew_rifle.glb`), мобільний РЕБ (`enemy_ew_truck.glb` + `ew_jammer_mast.glb`), `FriendlyRelayDrone` (`furia_a1sm.glb`), FHSS, Кар'єра 2.0, контракти, `OP-14`, `DayNightCycle` + FLIR (`49/49` + `qa_tactical_assets` `0` failures). |
| **Оновлення 3 (v2.2 / v3.0)** | Мультиплеєр та Ghost Racing | ✅ Виконано (очищено від Creator Hub / Pro Acro) | `[x]` | Мультиплеєр (`GD-Sync` + `wss://` релей + LAN, синхронізація `DW1-...`, 4 режими + VTX Spectator `F8`), `GhostRacingManager` (4 одночасні привиди + спліт-дельта + Game Center). `Creator Hub`, `3D-редактор трас/місій`, `Pro Acro Academy` та `FreestyleTrickEngine` повністю видалено за запитом користувача. |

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

### Фаза 2.1 — Тактичний ШІ 2.0 та модульні зони ураження броні
- [x] Створити координатор бою `combat/battlefield_director.gd` (`BattlefieldDirector`): передача цілевказання РЛС → ППО/бронетехніка/піхота із розривом каналу при знищенні РЛС, розгортання аерозольних димових завіс техніки на `GPUParticles3D` (`DestructionFx` cloud puff, блокують оптичний LOS, але прозорі для фізичного FLIR) та єдина шина подій BDA.
- [x] Створити систему модульної броні `combat/armor_hitbox.gd` (`ArmorHitbox`): зони ураження (`FRONT_GLACIS`, `SIDE_SKIRT`, `REAR_ENGINE`, `ROOF_HATCH`, `AMMO_RACK`, `OPTICS_RADAR`, `COPE_CAGE`), підтримка authored GLB вузла `CopeCage` (без процедурних примітивів), ефекти підсистем (`MOBILITY_KILL`, `AMMO_COOKOFF`, `OPTICS_DESTROYED`, `CAGE_BREACHED`) та UA/EN BDA-сповіщення.
- [x] Додати контрзаходи піхоти в `combat/enemy_infantry.gd`: клас `shotgun` (антидроновий дробовик ближньої дії з картечним розльотом) і клас `ew_rifle` (оператор антидронової РЕБ-рушниці з живим направленим променем глушіння); інтегрувати `BattlefieldDirector` і дим у `combat/vehicle.gd`, `combat/aa_gun.gd` та `combat/enemy_infantry.gd`.

### Фаза 2.2 — РЕБ 2.0, Контракти та Кар'єра 2.0
- [x] Розширити `combat/reb_system.gd` (РЕБ 2.0): трекінг динамічних рухомих глушників (мобільна станція РЕБ `ew_truck` на чистому authored `ural_4320.glb` із автоматичним зняттям купола після знищення, плюс антидронові рушниці піхоти), двопроменевий LOS через ретранслятор і активний стрибок частоти **FHSS** (`trigger_frequency_hop`, клавіша `U`, 5 діапазонів, придушення РЕБ на 65% з кулдауном).
- [x] Створити дружній висотний дрон-ретранслятор `combat/relay_drone.gd` (`FriendlyRelayDrone`) на базі authored GLB **`furia_a1sm.glb`** (`furia_a1sm_mobile.glb` для iOS/мобільних) для мостування радіосигналу над перешкодами (`Home → Relay → Drone`).
- [x] Створити `scripts/career/career_progression.gd` (`CareerProgression`): **15 звань** (від Курсанта до Маршала «Небесний Горизонт») та **24 тактичні медалі** з атомарним збереженням `.bak`; інтегрувати в `autoloads/Global.gd`.
- [x] Створити `scripts/career/contract_manager.gd` (`ContractManager` — детермінований генератор 3 щоденних контрактів із прогресом і виплатами) та `combat/recon_strike_chain.gd` (`ReconStrikeChain` + спецоперація `OP-14: РОЗВІДКА → УДАР / RECON -> STRIKE` у `BigLevel`, `MissionCatalog`, `MainMenu` та `MobileMenu`).

### Фаза 2.3 — Цикл доби й фізичний FLIR (карта №5 відкладена до authored 3D-асету)
- [ ] Карта №5 (видалено процедурну чернетку ГЕС за рішенням користувача; буде додано лише на базі повноцінної authored 3D-карти рівня проєкту).
- [x] Створити систему циклу доби `scripts/level/day_night_cycle.gd` (`DayNightCycle`: Світанок / День / Сутінки / Ніч + плавна прогресія, клавіша `F6` і кнопка в `PauseMenu.gd`).
- [x] Реалізувати фізичний тепловізійний прохід FLIR: `shaders/thermal_signature.gdshader`, `scripts/level/thermal_vision_system.gd` (`ThermalVisionSystem`) та оновлений `shaders/tactical_vision.gdshader` — реальна калібрована LWIR-радіація техніки/піхоти в повній темряві й крізь димові завіси зі збереженням оклюзії твердих стін та чистим відновленням матеріалів.

### Фаза 2.4 — Автоматичне QA та регресія (Godot 4.8)
- [x] Створити комплексний автотест `test/qa_v21_tactical_ops.tscn` / `.gd` для всіх підсистем v2.1 (`49/49 PASS`, `0` помилок, `0` orphans, перевірено authored GLB `furia_a1sm.glb` і `GPUParticles3D` дим).
- [x] Прогнати повну регресію у Godot 4.8: `qa_v20_engine_core` (`55/55 PASS`), `qa_mobile_menus_smoke` (`21/21 PASS`), `qa_mobile_safe_area` (`0` failures), `qa_full_version` (`0` failures).

---

## Оновлення 3 (v2.2 / v3.0) — «COMPETITIVE FPV, MULTIPLAYER 2.0 & CREATOR HUB»

### Фаза 3.1 — Мультиплеєр 2.0 (Cloud + `wss://` Релей + LAN, `DW1-...`, 4 режими + VTX Spectator)
- [x] Створити клієнт `scripts/multiplayer/ws_relay_client.gd` (`WsRelayClient`) для `wss://` релея `server/mp_relay/server.js` із підтримкою кімнат, keepalive, реконекту та синхронізації дизайну `DW1-...`.
- [x] Розширити `autoloads/MultiplayerManager.gd` та `GUI/mobile/MultiplayerLobbyModal.gd`: 3 транспорти (`GD-Sync Cloud`, `WSS Relay`, `Local Wi-Fi LAN`), 4 канонічні режими (`Free-Roam + VTX Spectator`, `FPV Racing League`, `Co-op Tactical Strike`, `Aerial Intercept PvP`) і передача коду дизайну Майстерні `DW1-...`.
- [x] Розширити `scripts/util/multiplayer_session_bridge.gd`: декодування й застосування `DW1-...` на 3D-моделях інших гравців (`DroneCustomization`), синхронізація подій усіх 4 режимів і живий **VTX Spectator (`F8`)** із перемиканням FPV-камери на дрони пілотів.

### Фаза 3.2 — Freestyle Trick Engine + Pro Acro Academy + Ghost Racing 2.0
- [x] Створити `scripts/freestyle/freestyle_trick_engine.gd` (`FreestyleTrickEngine`): детектор 10 автентичних FPV-трюків (`Barrel Roll`, `Snap Flip`, `Flat Spin`, `Inverted Yaw Spin`, `Power Loop`, `Split-S`, `Matty Flip`, `Juicy Flick`, `Dive Pullout`, `Low Proximity Run`), комбо-множник `×1..×8`, скидання при краші та двомовний HUD.
- [x] Створити `scripts/freestyle/acro_academy.gd` (`ProAcroAcademy`): 10 послідовних уроків Acro (UA/EN) із живим 2D **Ghost Stick Tutor** (цільові vs реальні стіки Mode-2) та атомарним збереженням `.bak`.
- [x] Створити `scripts/replay/ghost_racing_manager.gd` (`GhostRacingManager`): до 4 одночасних привидів (`Gold`, `Silver`, `PB`, `Imported Rival FPVGHOST1:`), спліт-дельта часу в реальному часі та інтеграція Apple Game Center у `autoloads/Global.gd`.

### Фаза 3.3 — 3D-редактор трас і місій + Creator Hub
- [x] Створити `scripts/creator/creator_item_codec.gd` (`CreatorItemCodec`): компактні коди з контрольною сумою CRC16 (`SH-TRK-...` для трас, `SH-MSN-...` для тактичних місій), 28 виключно authored 3D-об'єктів (ворота, фрістайл-конструкції, тактична техніка/піхота/РЕБ/ретранслятор), локальна бібліотека `.bak` і 6 пресетів **«Вітрини тижня»** по 4 активних authored-картах.
- [x] Створити `scripts/creator/track_mission_editor.gd` (`TrackMissionEditor`): інтерактивний 3D-редактор (ПК + мобільні сенсорні кнопки) з Undo/Redo, живим плейтестом і спавнером 100% authored асетів (`0` 3D-примітивів).
- [x] Створити модальний `scripts/creator/creator_hub.gd` (`CreatorHub`: Вітрина тижня, Імпорт коду з живою перевіркою CRC16, Мої проєкти) і підключити всі системи в `BigLevel.gd`, `PauseMenu.gd`, `MainMenu.gd`, `MobileMenu.gd` (`v1.22.0-v30`).

### Фаза 3.4 — Автоматичне QA та повна регресія (Godot 4.8)
- [x] Створити та пройти `test/qa_v30_competitive_creator.tscn` / `.gd` (`63/63 PASS`, `0` помилок, `0` orphans, `84` authored GLB ArrayMesh / `0` примітивів).
- [x] Прогнати повну регресію у Godot 4.8: `qa_v21_tactical_ops` (`49/49`), `qa_tactical_assets` (`0` failures), `qa_v20_engine_core` (`55/55`), `qa_mobile_menus_smoke` (`21/21`), `qa_mobile_safe_area` (`0`), `qa_full_version` (`0`), `qa_workshop_stage6` (`0`), `qa_polish_collisions` (`51/51`), `qa_mission_damage` (`Ruins PASS`, `errors=0`) та `node --check server/mp_relay/server.js`.

---

## Журнал прогресу

| Дата | Фаза | Результат |
|---|---|---|
| 2026-12-29 | Ініціалізація | Затверджено план 3 масштабних оновлень, створено трекер `docs/ROADMAP_V2_PLAN.md`, старт Оновлення 1 (v2.0). |
| 2026-12-29 | Оновлення 1 (v2.0) ✅ | Реалізовано `MapRegistry`, `TerrainHeightQuery` (розв'язано 5 бойових скриптів від `frontline_terrain.gd`), оптимізацію RAM `Lis` (`1016 → 800,7 МБ` пік, завантаження `−20..−40%`), `Workshop Pro` (`DroneEngineeringSpec` + `BetaflightTuning` + `BF1-...` + `WorkshopTuningEditor` + `QuadSettingsMenu` Lab), `WindFieldSystem`, VRS у `Drone.gd`, фізику котушки оптоволокна у `RebSystem`, 60 Гц `DvrFlightRecorder` (`.shdvr`), `BlackboxHud` і 6-камерну `DvrReplayStudio`. Усі тести Godot 4.8 пройшли з `0` failures (`qa_v20_engine_core` 59/59, `qa_full_version`, `qa_mobile_menus_smoke` 21/21, `qa_mobile_safe_area`, `qa_workshop_stage6`, `qa_polish_collisions` 51/51). |
| 2026-12-29 | Оновлення 2 (v2.1) ✅ | Реалізовано Тактичний ШІ 2.0 (`BattlefieldDirector`, РЛС→ППО/піхота, димові завіси, `ArmorHitbox` із 3D-«мангалами» й BDA, C-UAS дробовик і РЕБ-рушниця), РЕБ 2.0 (мобільна станція `ew_truck`, `FriendlyRelayDrone` LOS, FHSS `U`), Кар'єру 2.0 (15 звань + 24 медалі у `CareerProgression`), процедурні щоденні контракти (`ContractManager`), ланцюжок `OP-14` «Розвідка → Удар» (`ReconStrikeChain`), `DayNightCycle` (`F6` + PauseMenu) та фізичний FLIR (`ThermalVisionSystem` + `thermal_signature.gdshader` крізь дим і ніч). Процедурну карту №5 видалено на вимогу користувача (залишено 4 активні authored-карти). Інтегровано 7 authored Blender GLB від Астри (`enemy_ew_truck.glb`, `cope_cage_*.glb`, `ew_jammer_mast.glb`, `infantry_shotgun.glb`, `infantry_ew_rifle.glb`). Усі тести Godot 4.8 пройшли з `0` failures. |
| 2026-12-29 | Оновлення 3 (v2.2 / v3.0) ✅ | Реалізовано Мультиплеєр 2.0 (`WsRelayClient` `wss://` + GD-Sync Cloud/LAN, синхронізація дизайну Workshop `DW1-...`, 4 режими гри та живий VTX Spectator `F8`), `FreestyleTrickEngine` (10 FPV-трюків + комбо `×1..×8`), `ProAcroAcademy` (10 уроків Acro + 2D Ghost Stick Tutor), `GhostRacingManager` (4 одночасні привиди + спліт-дельта + Apple Game Center хуки), 3D-редактор трас і тактичних місій (`TrackMissionEditor` + `CreatorItemCodec` `SH-TRK-...`/`SH-MSN-...` на 28 authored асетах) та `CreatorHub` із 6 пресетами «Вітрини тижня». Усі 10 тестів Godot 4.8 + `node --check` пройшли з `0` failures (`qa_v30_competitive_creator` `63/63 PASS`, `0` orphans). |
| 2026-12-29 | Очищення UI, HUD і меню | Повністю видалено Creator Hub, 3D-редактор трас/місій, Pro Acro Academy і FreestyleTrickEngine; режим Мультиплеєр перейменовано й інтегровано в меню разом із Майстернею; очищено меню паузи та виправлено накладання елементів HUD. |
