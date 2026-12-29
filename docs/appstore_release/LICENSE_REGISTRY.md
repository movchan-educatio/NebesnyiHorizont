# Реєстр ліцензій — Sky Horizon (v1.20.0 · Build 20)

Повний аудит ліцензій на код, рушій, 3D-моделі, текстури, шрифти, аудіо, логотип і сторонні бібліотеки у збірці iOS (App Store).
Жодних GPL / LGPL-статичних / CC-NC / CC-SA-несумісних асетів у пакеті `.ipa` немає (`export_presets.cfg` виключає тестові й службові файли).

---

## 1. Рушій, фреймворки та сторонні бібліотеки

| Компонент | Автор / Джерело | Ліцензія | Комерційне використання в App Store | Шлях у репозиторії |
|---|---|---|---|---|
| **Godot Engine 4.8-stable** | Godot Engine contributors (`godotengine.org/license`) | **MIT** (вбудовані бібліотеки: mbedTLS Apache-2.0, FreeType FTL, HarfBuzz MIT, zlib, libpng, Jolt Physics MIT) | Дозволено (текст ліцензії вбудовано у грі через `Engine.get_license_text()`) | Runtime / iOS export template `4.8.stable` |
| **GD-Sync** | GD-Sync contributors (`addons/GD-Sync/LICENSE`) | **BSD-2-Clause** | Дозволено (повний текст ліцензії вбудовано в `GUI/mobile/MobileNotices.gd`) | `addons/GD-Sync/` |
| **Apple StoreKit 2 & GCController** | Apple Inc. | Apple SDK System Frameworks | Офіційні системні фреймворки iOS | `ios/store/SkyStore.swift`, `StoreBootstrap.m`, `autoloads/BluetoothControllerInput.gd` |

---

## 2. Шрифти (усі файли `*.ttf` у проєкті)

| Файл шрифту | Гарнітура | Автор / Джерело | Ліцензія | Вбудовування в iOS App |
|---|---|---|---|---|
| `GUI/mobile/fonts/Unbounded-Bold.ttf` | Unbounded | Studio Koto / Google Fonts | **SIL OFL 1.1** | Дозволено |
| `GUI/mobile/fonts/Manrope-Variable.ttf` | Manrope | Mikhail Sharanda / Google Fonts | **SIL OFL 1.1** | Дозволено |
| `GUI/mobile/fonts/JetBrainsMono-Bold.ttf` | JetBrains Mono | JetBrains s.r.o. | **SIL OFL 1.1** | Дозволено |
| `GUI/NotoSans-Regular.ttf` | Noto Sans | Google | **SIL OFL 1.1** | Дозволено |
| `GUI/NotoSerif-Regular.ttf` | Noto Serif | Google | **SIL OFL 1.1** | Дозволено |
| `HUD/B612Mono-Regular.ttf` | B612 Mono | PolarSys / Airbus / Intactile DESIGN | **SIL OFL 1.1** | Дозволено |
| `addons/GD-Sync/UI/Fonts/Outfit-Regular.ttf` | Outfit | Rodrigo Fuenzalida / Outfit.io | **SIL OFL 1.1** | Дозволено |

---

## 3. 3D-моделі, карти, текстури, небо та VFX

| Категорія | Джерело / Автор | Ліцензія | Шлях у репозиторії |
|---|---|---|---|
| **32 пропси оточення** (бар'єри, бочки, ящики, огорожі, генератори, контейнери, буї, авто, валуни тощо) | Poly Haven (повний список авторів у `ASSETS_LICENSE_CREDITS.md`) | **CC0 1.0 Universal** | `Assets/cc0_props/*.glb` |
| **PBR-текстури та HDRI-небо** (`container_side`, `hangar_concrete_floor`, `rusty_painted_metal`, `corrugated_iron_02`, `asphalt_04`, `brown_mud_leaves_01`, `fir_tree_01`, `tree_small_02`, `kloofendal_48d_partly_cloudy_puresky`) | Poly Haven | **CC0 1.0 Universal** | `Assets/cc0_textures/`, `maps/oil_rig/textures/`, `maps/ruins/textures/` |
| **PBR-текстури будівель** (`Concrete034`, `Bricks075A`, `Metal032`, `RoofingTiles006`) | ambientCG (`ambientcg.com`) | **CC0 1.0 Universal** | `Assets/handcrafted/cc0/`, `Assets/frontline/` |
| **Навісні модулі** (`weapon_shotgun.glb`, `weapon_mg.glb`, `weapon_gl40.glb`) | Poly Pizza — Quaternius, CreativeTrio (`poly.pizza`) | **CC0 1.0 Universal** | `Assets/Models/Weapons/` |
| **Stylized Explosion FX Vol.2** | Binbun3D (`bun3d.com`) | **CC0 1.0 Universal** | `Assets/BinbunVFX_Vol2/` |
| **Флот дронів (16 моделей), фрістайл-конструкції (60 GLB), 4 активні карти, техніка, піхота, шейдери, Майстерня дронів** | Власна розробка Sky Horizon (Blender 5.2 — GPLv3 лише як інструмент авторингу; створені файли належать автору) | **Project Original / Proprietary** | `Assets/Drones/`, `Assets/UmanFPV/`, `Assets/Props/Freestyle/`, `maps/`, `shaders/`, `workshop/` |

---

## 4. Аудіо

| Асет / Пакет | Джерело / Автор | Ліцензія | Шлях |
|---|---|---|---|
| `heavy_hex.wav`, `waterjet.wav` (похідні від *Chinook helicopter flying over Greenwich in London.ogg*) | Wikimedia Commons | **CC0 1.0 Universal (Public Domain)** | `Assets/Audio/SFX/Propellers/classes/` |
| `vtol_wing_prop.wav` (похідний від *Propeller plane and birds singing.ogg*) | Wikimedia Commons | **Public Domain** | `Assets/Audio/SFX/Propellers/classes/` |
| `jet_turbine.wav` (похідний від *WWS SaabJ35DDrakenstartengineandtaxiing.ogg*) | Wikimedia Commons | **CC BY 4.0** *(атрибуцію додано в `MobileNotices.gd`, `CREDITS.md` та `THIRD_PARTY_LICENSES.md`)* | `Assets/Audio/SFX/Propellers/classes/` |
| `micro_3in.wav`, `fpv_5in.wav`, `tactical_7_10in.wav` | Sonniss GDC Game Audio Bundle (`sonniss.com/gameaudiogdc`) | **Royalty-Free Commercial License** | `Assets/Audio/SFX/Propellers/classes/` |
| Музика меню, UI SFX, вибухи, постріли, вітер, пропвош, двигуни техніки, тривоги | Власний процедурний DSP-синтез Sky Horizon (`combat/sfx.gd`) | **Project Original** | `Assets/Audio/`, `combat/sfx.gd` |

---

## 5. Логотип, іконка та брендинг

| Елемент | Походження | Статус |
|---|---|---|
| Іконка **Sky Horizon** (`app_icon_1024x1024.png`, `Assets/ios_icons/*`, `icon.png`, `icon.ico`) | Оригінальний логотип власника (чорний фон, жовто-білий шеврон, білий силует квадрокоптера та символ пульта), відмайстрений у 1024×1024 RGB без сторонніх товарних знаків | **Project Original** |
| Назва застосунку **Sky Horizon** | Власна назва проєкту (без використання чужих торгових марок DJI / Betaflight / Xbox / PlayStation як частини назви) | **Потребує перевірки доступності імені в App Store Connect під час створення запису (🔒)** |

---

## 6. Юридична примітка для власника перед поданням

- Переконатися, що файли `Assets/Audio/radio/*` виключені з iOS-пакета (підтверджено в `export_presets.cfg`: `Assets/Audio/radio/*`).
- Перевірити наявність усіх атрибуцій у вбудованому екрані **Налаштування → Система → Конфіденційність та ліцензії** (`GUI/mobile/MobileNotices.gd` — оновлено, включає Godot MIT, GD-Sync BSD-2-Clause, CC0, CC BY 4.0, Sonniss, SIL OFL 1.1).
- Жодних сторонніх рекламних, трекінгових чи комерційних пропрієтарних SDK у бінарнику немає.
