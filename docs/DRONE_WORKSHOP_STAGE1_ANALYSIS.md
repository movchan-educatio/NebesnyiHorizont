# Drone Workshop — Звіт Етапу 1: Попередній аналіз проєкту, моделей, матеріалів та технічний план

> **Дата:** 2026-12-25  
> **Джерело даних:** автоматичний аудит у Godot 4.8-stable (headless) усіх 16 моделей каталогу, 16 модульних GLB у `Assets/drone_parts/`, `Assets/Drones/drone_parts.glb`, аналіз текстур та кодової бази.  
> **Трекер:** [DRONE_WORKSHOP_PLAN.md](DRONE_WORKSHOP_PLAN.md)

---

## 1. Архітектура проєкту, рушій та рендерер

| Параметр | Фактичне значення у проєкті | Вплив на Drone Workshop |
|---|---|---|
| **Godot** | `4.8-stable` (`C:\Users\USER_UA\AppData\Local\godot48\Godot_v4.8-stable_win64_console.exe`; `project.godot`: `features=["4.8", "Mobile"]`; iOS CI: `4.8-stable`) | Повна підтримка сучасного Typed GDScript, `ShaderMaterial`, `SubViewport`, `Image.load_svg_from_string`, `Compositor`/ACES. |
| **Renderer (ПК)** | `forward_plus` | Підтримує всі PBR-ефекти, clearcoat, IBL/Sky, MSAA/FXAA, м'які тіні. |
| **Renderer (iOS/Android)** | `mobile` (Forward Mobile — Metal / Vulkan) | Підтримує PBR `StandardMaterial3D` та `ShaderMaterial`, normal maps, roughness/metallic, emission, alpha blend, IBL-відбиття, `SubViewport`. **Немає** SSAO/SSIL/SSR/SDFGI/Volumetric Fog (примусово вимкнені у `QualityManager`). |
| **Текстури та пам'ять** | `import_etc2_astc=true`, `scaling_3d/scale=0.85` (PC) / `0.75` (Mobile), `streaming=false` на mobile | Текстури майстерні тримати переважно 512–1024 px із mipmaps; звільняти кеші після виходу; не тримати одночасно завантаженими всі 16 GLB. |
| **Рівні графіки** | `QualityManager.Level` (`LOW`, `MEDIUM`, `HIGH`) + `eco_mode` у `autoloads/Graphics.gd` | Інтегруємо 3 рівні якості майстерні напряму з `QualityManager.level()` та `QualityManager.is_mobile_renderer()`. |
| **Експорт iOS** | `export_presets.cfg`: `include_filter` включає `*.glb, *.png, *.jpg, *.json, *.svg, *.wav, *.gdshader, *.tres` | Папка `res://workshop/` експортується автоматично без зміни `export_presets.cfg`. |
| **Збереження** | `user://config_G3/Menu.cfg` (`Global.menu_settings`), `Progress.cfg` (атомарний запис + `.bak` + `schema_version`), `QuadSettings.cfg` | Конфігурації та збірки `MY BUILDS` зберігати у `user://config_G3/workshop_builds.json` (з версіонуванням і `.bak`), залишаючи зворотну сумісність із `Global.menu_settings["freestyle_paint"]`. |
| **Фізика та ТТХ** | `drone/Drone.gd` (120 Hz фізика, 960 Hz FC, `dry_mass`, `battery_mass`, `payload_mass`, `twr`, `battery_mah`, реальна просадка напруги) + `DroneCatalog.PRESETS` | Косметика **не змінює** фізику. Панель ТТХ показує реальні параметри з `DroneCatalog.preset(idx)` (вага, TWR/тяга, швидкість/рейти, ємність та розрахунковий час польоту); функціональні деталі розширювано ізольовані. |
| **Аудіо** | `autoloads/Audio.gd` автоматично підключає кліки кнопок; є шини `Music`, `Engine`, `Wind`, `Combat`, `Ambience` | Підключимо існуючі UI-кліки та легкий feedback без конфлікту з бойовими шинами. |
| **Локалізація та UI** | `scripts/util/localization_manager.gd` (UA/EN), `GUI/ui/MenuUI.gd`, `GUI/mobile/VoltTheme.gd`, `GUI/mobile/SafeMargins.gd` | Усі рядки майстерні підтримують UA/EN; враховано `SafeMargins` для iPhone/Android (виріз/home indicator). |
| **Меню та точки входу** | ПК: `GUI/MainMenu.gd` + `GUI/DroneSelectScreen.gd`; Мобільний: `GUI/mobile/MobileMenu.gd` (вкладки `drone` + `styles`); Legacy-конструктор: `GUI/DroneBuilder.gd` + `DroneAssemblyBuilder.gd` | Додамо вхід у **Drone Workshop** і з ПК (`MainMenu` / `DroneSelectScreen`), і з мобільного меню (`MobileMenu`, замінивши/розширивши кнопку `СТИЛЬ / STUDIO`). |

---

## 2. Аналіз наявної системи фарбування та причини візуальних дефектів

У проєкті вже існує базова система фарбування (`scripts/util/FreestylePaint.gd`, `scripts/util/PaintArtwork.gd`, `shaders/hull_graphics.gdshader`, сторінка `"styles"` у `MobileMenu.gd`). Аудит виявив **5 конкретних причин**, через які фарбування виглядало тьмяним або псувало матеріали:

1. **Штучне затемнення кольору на 36% (`FreestylePaint.gd:136`):**
   - `painted.albedo_color = color.darkened(0.36 if part != "motors" else 0.20)` перетворює білий (`#F5F7F8`) на брудний сірий (`#9D9E9F`).
2. **Руйнування PBR-альбедо у `hull_graphics.gdshader:79-83`:**
   - Для 13 дронів фарба накладається через `material_overlay` із формулою `ALBEDO = paint * 0.24` (втрата 76% яскравості!) та компенсується фейковою емісією `EMISSION = paint * 0.065`, із фіксованим `ROUGHNESS = 0.44` та `SPECULAR = 0.19`. Це робить поверхні плоскими й однаковими, незалежно від того, чи це карбон, глянцева фарба, метал або гума.
3. **Стирання текстури карбону (`FreestylePaint.gd:144`):**
   - При фарбуванні корпусу виконується `painted.albedo_texture = null`, через що карбон втрачає плетіння.
4. **Запечені кольорові текстури в `Uman_Freestyle_*` + подвійне затемнення в `DroneCatalog.apply_uman_drone_materials()`:**
   - Виміряно середні RGB текстур `Uman_Freestyle_5`:
     - `accent_new.png` — `(234, 80, 11)` (запечений оранжевий);
     - `motor.png` — `(38, 21, 45)` (темно-фіолетовий);
     - `prop.png` — `(220, 92, 12)` (оранжевий);
     - `carbon_new.png` — `(65, 66, 69)` (25% яскравості).
   - Додатково `DroneCatalog.apply_uman_drone_materials()` множить `albedo_color` на `0.28–0.78`, додає паразитний `emission = accent * 0.05` і **мутує спільний ресурс** `ArrayMesh.surface_set_material()`, що може протікати між екземплярами!
5. **Неповнота покриття та освітлення прев'ю:**
   - `FreestylePaint._tint()` працює лише для 3 дронів (`10..12`), без фарбування моторів/пропелерів на решті 13 дронів; відсутній вибір PBR-покриттів, 3D-редактор наклейок, текстові написи, LED-контролер, пресети, Undo/Redo та `MY BUILDS`.

### Що повторно використовуємо, покращуємо і створюємо заново

| Категорія | Компоненти | Рішення |
|---|---|---|
| **Повторно використовуємо** | `DroneCatalog.attach_model()`, `DronePropellerSystem`, `shaders/prop_blur_disc.gdshader`, `QualityManager`, `Progress`, `Audio`, `VoltTheme`, `SafeMargins`, `MenuUI`, `localization_manager.gd`, `PaintArtwork.gd` (SVG → mipmapped `ImageTexture`) | Залишаємо без дублювання; підключаємо єдиний `DroneCustomization.apply_to_model()` у `DroneCatalog.attach_model()`. |
| **Покращуємо / мігруємо** | `FreestylePaint.gd` (зворотна сумісність старих збережень `freestyle_paint`), `DroneCatalog.apply_uman_drone_materials()` (прибрати мутацію спільного `ArrayMesh` при кастомізації), `DroneSelectScreen.gd` (синхронізувати застосування конфігурації) | Старі збереження автоматично мігрують без втрати; тест `qa_freestyle_paint.gd` не зламається. |
| **Створюємо нове (`res://workshop/`)** | `WorkshopPreview` + `WorkshopCamera` + студійне освітлення (5 режимів), `DroneMaterialManager` + PBR-шейдер `customizable_surface.gdshader` (14 покриттів, нейтральні detail/normal карти, коректний sRGB/linear), `DroneStickerManager`, `DroneLiveryManager`, `DronePartsManager`, `DroneLEDController`, `DroneBuildManager`, `WorkshopHistory`, UI `DroneWorkshop` | Модульна, data-driven архітектура з typed GDScript і `Resource`. |

---

## 3. Повний аудит 16 моделей дронів та модульних деталей

### Зведена таблиця 16 дронів (`DroneCatalog.PRESETS`)

| # | ID | Назва | Файл GLB | `_mobile` | Меші | Трикутники | UV1 | UV2 | Текстури | Півоти | Габарити AABB (м) |
|---:|---|---|---|:---:|---:|---:|---:|---:|---:|---:|---|
| 0 | `grim7` | «ГРІМ-7» | `ua_norm/grim7.glb` | Ні | 27 | 64 766 | 23/27 | 1 | 14 | 4 | `0.41 × 0.14 × 0.36` |
| 1 | `grim7m` | «ГРІМ-7М» | `ua_norm/grim7m.glb` | Ні | 27 | 98 112 | 23/27 | 0 | 14 | 4 | `0.39 × 0.22 × 0.40` |
| 2 | `strila8` | «СТРІЛА-8» | `ua_norm/strila8.glb` | Ні | 102 | 96 135 | 98/102 | 84 | 11 | 4 | `0.37 × 0.15 × 0.36` |
| 3 | `quad5` | «КВАД-5» | `ua_norm/quad5_custom.glb` | Ні | **375** | **383 440** | 371/375 | 8 | 15 | 4 | `0.34 × 0.12 × 0.26` |
| 4 | `sokil_vtol` | «СОКІЛ» VTOL | `ua_norm/pisun_vtol.glb` | Ні | 26 | 32 158 | 26/26 | 0 | 9 | 4 | `0.45 × 0.43 × 0.44` |
| 5 | `military_fpv` | Тактичний БПЛА | `ua_norm/tactical_uav.glb` | Ні | 114 | 96 639 | 110/114 | 84 | 17 | 4 | `0.37 × 0.15 × 0.36` |
| 6 | `baba_yaga` | «АТЛАНТ-6» | `ua_norm/baba_yaga.glb` | Ні | **492** | 50 020 | 492/492 | 0 | 20 | 6 | `2.32 × 1.62 × 2.65` |
| 7 | `leleka100` | «АЛЬБАТРОС-100» | `ua_norm/leleka_100.glb` | **Так** | 125 | 23 272 | 126/126 | 0 | 19 | 1 | `2.01 × 0.46 × 1.45` |
| 8 | `furia` | «КРЕЧЕТ» R1 | `ua_norm/furia_a1sm.glb` | **Так** | 76 | 17 398 | 77/77 | 0 | 17 | 1 | `2.00 × 0.34 × 1.27` |
| 9 | `chaklun_jet` | «ВИХОР JET» | `ua_norm/chaklun_jet.glb` | **Так** | 46 | 16 290 | 46/46 | 0 | 14 | 1 | `1.50 × 0.47 × 1.94` |
| 10 | `freestyle_3` | «ДЖМІЛЬ-3» | `UmanFPV/Uman_Freestyle_3.glb` | Ні | 41 | 12 884 | **41/41** | 0 | 11 | 4 | `0.20 × 0.06 × 0.20` |
| **11** | **`freestyle_5`** ⭐ | **«СОКІЛ-5»** | **`UmanFPV/Uman_Freestyle_5.glb`** | Ні | **40** | **10 372** | **40/40** | 0 | 11 | 4 | `0.27 × 0.07 × 0.26` |
| 12 | `freestyle_7` | «БУРЕВІЙ-7» | `UmanFPV/Uman_Freestyle_7.glb` | Ні | 42 | 10 492 | **42/42** | 0 | 11 | 4 | `0.41 × 0.09 × 0.34` |
| 13 | `wraith` | «ПРИВИД-0» | `enemy_drones/KT0_Wraith.glb` | Ні | 200 | 19 264 | 172/201 | 0 | 0 | 4 | `0.47 × 0.22 × 0.59` |
| 14 | `komar` | «КОМАР-3» | `enemy_drones/KT3_Komar.glb` | Ні | **563** | 40 500 | 538/563 | 0 | 0 | 4 | `0.25 × 0.11 × 0.25` |
| 15 | `shmel` | «ДЖМІЛЬ-5» | `enemy_drones/KT5_Shmel.glb` | Ні | **523** | 33 184 | 498/523 | 0 | 0 | 4 | `0.31 × 0.17 × 0.33` |

### Аудит модульних деталей

- **`Assets/drone_parts/*.glb` (16 файлів: 4 рами, 2 мотори, 3 пропелери, 2 батареї, 2 камери, 3 підвіси):** 12–600 трикутників кожен, 1 меш, 1 матеріал, **UV1 відсутні на всіх 16 файлах (`uv1=0`)**.
- **`Assets/Drones/drone_parts.glb` (`motor_bell` + `prop_p0..prop_p15`):** 236–972 трикутників, **UV1 відсутні на всіх 17 мешах (`uv1=False`)**.

---

## 4. Вибір еталонної моделі та перелік моделей, які потребують доопрацювання

### ⭐ Еталонна пілотна модель (Етапи 2–6): `freestyle_5` («СОКІЛ-5», індекс 11)

Обрана першою для доведення до ідеальної візуальної якості:
- Лише **40 мешів / 10 372 трикутників** (ідеально для LOWSPEC 60 FPS);
- **100% чисті UV1** у межах `[0.01..0.99]`;
- **13 чітко розділених матеріалів/вузлів:** рама (`_carbon`), акцент/верх (`_accent`), корпус камери/пластик (`_dark`), метал/стійки (`_metal`), 4 окремі дзвони моторів (`motor_*_bell`), 4 окремі пропелери (`propeller_*_blades`) та їхні кінчики (`propeller_*_tips`), батарея (`_battery`), тканинні ремінці (`Upgrade_U5_Strap*`), антена (`AntMount`/`VTXCap`), окремі LED (`_led`), а також повністю ізольовані **незафарбовувані** оптика камери (`_lens`), мідні обмотки (`_copper`) і дроти (`_wire`, `XT60`).
- Ідентичну структуру мають `freestyle_3` (10, додатково `_duct`) та `freestyle_7` (12, додатково `GPSFin`/`GPSPuck`) — перенесення на них буде миттєвим.

### Перелік моделей, які потребують доопрацювання або спецобробки

| Пріоритет | Моделі | Виявлені проблеми | План вирішення |
|---|---|---|---|
| **Високий** | `quad5_custom.glb` (idx 3) | **383 440 трикутників / 375 мешів** (дуже важка для мобільного LOWSPEC), знеособлені `Object_*`, UV `[-2.28..4.3]`. | Мапити зони за назвою матеріалу (`carbon_fiber`, `red_anodized`, `motor_bell_bronze`, `battery_wrap`, `damper_rubber`, `led_*`, ізолювати `copper_windings`); запланувати оптимізований `quad5_custom_mobile.glb` для Етапу 7. |
| **Високий** | `KT3_Komar` (14), `KT5_Shmel` (15), `KT0_Wraith` (13) | 200–563 дрібних мешів (сотні draw calls на шліци гвинтів), 0 текстур, **25–29 основних панелей БЕЗ UV1** (`Frame_TopPlate`, `Frame_BottomPlate`, `Prop_*_Blade_*`, `Canopy`). | Для матеріалів та візерунків використовувати **object-space / triplanar** проєкцію в шейдері (працює без UV1!); для наклейок — object-space проєкцію поверхні; у Етапі 7 розглянути батчинг гвинтів у `_mobile.glb`. |
| **Середній** | `grim7m.glb` (idx 1) | Злиті `Object_3..7` під одним UUID-матеріалом; `Object_2` має magenta `#ff00ff`; UV з негативною V `[0..-1]`. | Прибрати/замінити magenta-матеріал `Object_2`; для фарбування застосовувати object-space маскування + ізоляцію оптики/БЧ. |
| **Середній** | `grim7.glb` (idx 0) | Пошкоджені кириличні назви вузлів (`*_carbon_0`, `*_pg7l_0`), UV на карбоні `[-3.31..4.21]`, пропелери без UV1. | Класифікувати за суфіксами матеріалів (`carbon`, `Material.001`, `Upgrade_Grim7_*`) + triplanar деталізація. |
| **Середній** | `strila8.glb` (idx 2), `tactical_uav.glb` (idx 5) | 72+ меші на одному запеченому атласі `DRONE` (`1024×1024`). | Розділити зони фарбування за префіксами назв мешів (`frame_*`, `batt_*`, `ant_*`, `cam_*`) із десатурацією базової текстури перед тонуванням у шейдері. |
| **Середній** | `baba_yaga.glb` (idx 6) | 492 меші, 204 меші з UV поза `[0..1]`. | Семантичні матеріали вже чудові (`Carbon_Weave`, `Military_Green`, `Olive_Drab`, `Alloy_Panel`, `Safety_Orange`, `Lens_Glass`, `Nav_Red/Green`); використовувати triplanar + окреме об'єднання дрібних мешів для mobile у Етапі 7. |
| **Низький** | `Assets/drone_parts/*.glb` та `drone_parts.glb` | 0 UV1 на всіх 33 мешах. | Triplanar PBR-матеріали (`customizable_surface.gdshader`) повністю вирішують карбон/метал/пластик/прозорість без UV1; для наклейок на модульних рамах підготувати object-space проєкцію або UV-доробку у Blender. |

---

## 5. Універсальна карта зон фарбування (Paint Zones)

Кожен `MeshInstance3D` (і слот поверхні) класифікується централізовано у `DronePartClassifier` на одну із зон:

### Кастомізовані зони (`ZoneID`)

| ZoneID | Призначення | Приклади вузлів (`freestyle_5` / `shmel` / `quad5` / інші) |
|---|---|---|
| `frame` | Основна рама / карбонові пластини / промені | `*_carbon`, `Carbon_Weave`, `Arm_*`, `Frame_TopPlate`, `Frame_BottomPlate`, `carbon_fiber`, `frame_*` |
| `body_primary` | Основний корпус / верхня пластина / фюзеляж | `*_accent`, `Composite_White`, `Military_Green`, `pisun_fuselage`, `Wing_*`, `ArmourPanel_*` |
| `body_secondary` | Додаткові панелі / нижній корпус / композит | `Composite_Grey`, `Composite_Dark`, `Olive_Drab`, `Plastic_Stealth` |
| `accent` | Акцентні елементи / TPU-бампери / декоративні смуги | `Accent_*`, `Safety_Orange`, `red_anodized`, `Upgrade_*_TPU`, `Arm_AccentStripe_*`, `damper_rubber` |
| `prop_guards` | Захисні кільця / дакти пропелерів | `*_duct`, `Duct_*` |
| `motors` | Корпуси / дзвони моторів (всі або окремо FL/FR/BL/BR) | `motor_*_bell`, `NewMotorBell`, `Motor_*_Bell`, `Aluminum_Bell`, `motor_bell_bronze`, `*_MotorBell` |
| `propellers_front` | Передні пропелери (`FL`, `FR`) | `propeller_FL_*`, `propeller_FR_*`, `NewPropMesh` під переднім півотом, `Prop_00/01_*` |
| `propellers_rear` | Задні пропелери (`BL`, `BR`) | `propeller_BL_*`, `propeller_BR_*`, `NewPropMesh` під заднім півотом, `Prop_02/03_*` |
| `propellers_tips` | Кінчики лопатей | `propeller_*_tips`, `*_Tip_*` |
| `battery` | Термоусадка батареї | `*_battery`, `Battery_Wrap`, `battery_wrap`, `batt_low*` |
| `battery_strap` | Тканинні ремінці батареї | `*_Strap*` (крім `Buckle`), `Battery_Strap_*`, `strap` |
| `camera_housing` | Корпус, рамка, візор та захист камери | `FPV_Camera_Body/Hood/Visor`, `Cam_Hood`, `*_CamBall`, `Upgrade_*_CamCheek/CamGuard/CamArmor`, `*_dark` |
| `antenna` | Антена VTX / ELRS та ковпачок | `*_AntMount`, `*_VTXCap`, `*_ELRS_*`, `*_Antenna*`, `antenna_mount` |
| `landing_gear` | Шасі, лижі, ніжки, колеса | `Skid_*`, `*_GearLeg*`, `*_SkidBrace*`, `*_SkidRail*`, `*_Wheel*` |
| `hardware` | Стійки, пряжки, металеві болти та кріплення | `*_metal`, `*_Buckle`, `*_Standoff*`, `Machined_Alloy`, `Alloy_Panel`, `Steel`, `Gun_Steel` |
| `leds` | LED-підсвічування (керується `DroneLEDController`) | `*_led`, `ArmLED_*`, `ArmGlow_*`, `BellyGlow`, `CameraGlowRing`, `Nav_Red`, `Nav_Green`, `LED_*`, `led_*` |

### Захищені зони (НІКОЛИ не фарбуються фарбою та не приймають наклейки)

| ProtectedID | Що ізолюється | Правило |
|---|---|---|
| `protected_lens` | Лінзи камер, скло, оптика (`*lens*`, `*glass*`, `*optic*`, `*irst*`, `*seeker*`) | Окремий фізичний матеріал темного оптичного скла з контрольованим антибліковим відблиском. |
| `protected_copper` | Мідні обмотки моторів, латунні контакти (`*copper*`, `*winding*`, `*solder*`) | Незмінний реалістичний металічний мідний матеріал. |
| `protected_tech` | Плати FC/ESC, чипи, дроти живлення, XT60 (`*pcb*`, `*chip*`, `*mosfet*`, `*wire*`, `*lead*`, `*xt60*`) | Залишаються заводськими для технічної достовірності. |

---

## 6. Короткий технічний план реалізації (Етапи 2–8)

1. **Етап 2 (3D-студія та навігація):** створити `res://workshop/scenes/drone_workshop.tscn` + `workshop_preview.tscn`, орбітальну камеру з інерцією/pinch-zoom/8 швидкими ракурсами/автофокусом на зони/raycast-кліком по деталях, предметне студійне освітлення (`Key` / `Fill` / `Rim` / `IBL`) + 5 пресетів освітлення (`STUDIO`, `DAYLIGHT`, `SUNSET`, `NIGHT`, `OUTDOOR`), нейтральний градієнтний фон і м'яку контактну тінь, та підключити вхід із `MainMenu`, `DroneSelectScreen` і `MobileMenu`.
2. **Етап 3 (Фарбування та PBR-матеріали):** створити єдиний параметризований шейдер `customizable_surface.gdshader` (працює на `forward_plus` і `mobile`, трипланарний + UV1 режим, жодного `* 0.24` чи `.darkened(0.36)`, збереження normal/AO/weave через нейтральну модуляцію яскравості, 14 PBR-покриттів: Matte/Satin/Gloss/Metallic/Anodized/Carbon/Forged/ABS/TPU/Translucent/Brushed/Chrome/Pearlescent/Fabric), професійну палітру з 6 категорій, HSV/RGB/HEX Color Picker і незалежні зони фарбування. Перевірити візуально на `freestyle_5`!
3. **Етап 4 (Наклейки та лівреї):** векторна бібліотека 18 стилів `LIVERIES` + 15 категорій наклейок (у т.ч. `Custom Text` з UA+EN шрифтами та обведенням), покриття вінілу (Matte/Gloss/Metallic/Reflective), 3D-позиціонування/масштаб/поворот/симетрія/шари, кешування скомпонованих текстур для польоту без зайвих shader pass.
4. **Етап 5 (Модульні деталі та LED):** пропелери (2/3/4/5 лопатей, 7 матеріалів включно з напівпрозорими, `Spin Preview` у 4 режимах + `prop_blur_disc`), мотори, батареї, рами/аксесуари/камера (з кутом нахилу та FPV-прев'ю), перевірка сумісності та `DroneLEDController` (6 зон, 7 анімаційних режимів через emission).
5. **Етап 6 (Пресети, Random Design, MY BUILDS, Undo/Redo, інтеграція з грою):** 12 готових пресетів з 3D-мініатюрами, розумний генератор 60/30/10 з блокуванням зон і «правилом красивого дрона», `MY BUILDS` (`user://config_G3/workshop_builds.json` з версіонуванням і міграцією `freestyle_paint`), `WorkshopHistory`, застосування єдиної конфігурації в `DroneCatalog.attach_model()` для всіх сцен без витоку спільних `Resource`.
6. **Етап 7 (LOWSPEC-оптимізація, UI polish, QA):** інтеграція 3 рівнів `QualityManager`, висувні панелі для вузьких екранів, мікроанімації 100–600 ms, аудіо-feedback, автотести + скриншот-перевірка всіх 9 візуальних комбінацій у різних режимах освітлення, профілювання FPS/VRAM/draw calls.
7. **Етап 8 (Преміальні функції):** `Photo Mode`, `Exploded View (ASSEMBLY)`, `Before / After`, `Wear & Dirt` + `CLEAN DRONE`, `Favorites`, `Design Code` (імпорт/експорт з валідацією), `Quick Customization` та додаткові стилі оточення майстерні.
