# Sky Horizon — Звіт приймального QA релізної Windows-збірки (`PC_RELEASE_QA`)

**Проєкт:** Sky Horizon — FPV Drone Simulator (`v1.23.0-v30`, Godot 4.8-stable, Vulkan Forward+)  
**Цільовий артефакт:** `exports/SkyHorizon/SkyHorizon.exe` + `exports/SkyHorizon/SkyHorizon.pck`  
**Дата перевірки:** 2027-01-02  
**Тестовий ПК:** Intel Core i3-1115G4 (2C/4T, 3,00 ГГц), Intel UHD Graphics (`31.0.101.5522`), 8 ГБ RAM, 1920×1080 @ 60 Гц, Windows, SSD

---

## 1. Цілісність збірки та ізоляція платформ

| Перевірка | Статус | Фактичні дані |
|---|---|---|
| Пайплайн пакування (`tools/pc/build.ps1 -ReuseBake` / `pack.gd`) | **PASS** | `PACK files=9199 failed=false` |
| Артефакти релізу | **PASS** | `exports/SkyHorizon/SkyHorizon.exe` (`104 544 768` Б — офіційний шаблон Godot 4.8-stable x86_64 SHA-256 перевірено), `exports/SkyHorizon/SkyHorizon.pck` (`1 543 446 464` Б) |
| Нові PC-скрипти та пребейк LOD у PCK | **PASS** | `tools/pc/pc_graphics_ui.gd`, `tools/pc/pc_perf_overlay.gd` та 93 бінарних `tools/pc/mlod/mlod_*.bin` (`4,1 МБ`) упаковано у PCK |
| Ізоляція від мобільного експорту (`export_presets.cfg`) | **PASS** | `tools/**` виключено з iOS-експорту; `project.godot` та iOS підписання/LFS не змінювались; Windows-варіанти формуються лише у `pack.gd` |
| Збереження 912 мініатюр Windows (`portraits/0..2/`) | **PASS** | `304 × 3 = 912` PNG + `finish_256.raw` упаковано; `WorkshopThumbnailRenderer` (`gallery.gd`) не перерендерює статичні картки |
| Відсутність StoreKit / мобільних покупок на Windows | **PASS** | `FullVersion.enabled == false`, `FullVersion.backend == null` (`qa_pc_release_suite` + `verify.ps1 -Package`) |
| Відсутність службових QA-сцен у пакеті | **PASS** | Каталог `test/` не включений у `ROOTS` у `pack.gd`; запуск гри відкриває `res://tools/pc/desktop.tscn` |
| Назва, опис, версія, іконка | **PASS** | `Sky Horizon` / `Sky Horizon — Tactical FPV Drone Simulator` / `1.23.0-v30` / `icon.png` + `DisplayServer.set_icon()` у `interface.gd` |
| Відсутність згадок iPhone / ProMotion / сенсора на ПК | **PASS** | Автоматична перевірка всіх `Label` і `OptionButton` у вкладці графіки UA & EN: `0` мобільних рядків; тач-стіки вимкнені у польоті (`touch_enabled=false`) |

---

## 2. Повноцінні Windows-профілі графіки та меню (`tools/pc/pc_graphics_ui.gd`)

### Профілі Windows (`autoloads/Graphics.gd` + `scripts/util/quality_manager.gd`)

| Профіль | Призначення | 3D Scale | Dynamic Res | AA / Upscaler | Тіні / Дист. | SSAO / SSIL / Vol.Fog / Glow |
|---|---|---:|---|---|---|---|
| **Performance** (`performance`) | Intel UHD / слабка iGPU (ціль 60 FPS @ 720p) | `75%` | Увімк. (iGPU) | Вимк. / Bilinear | Low / `75 м` | Off / Off / Off / Off |
| **Balanced** (`balanced`) | Сучасна iGPU / початкова dGPU (900p–1080p) | `85–90%` | Залежно від GPU | FXAA / Bilinear–FSR1 | Medium / `120–160 м` | dGPU / Off / Off / dGPU |
| **High** (`high`) | Дискретні відеокарти середнього рівня (1080p 60+) | `100%` | Вимк. | FXAA / FSR1 | High / `220 м` | **On** / Off / Off / **On** |
| **Ultra** (`ultra`) | Потужні ПК (1440p / 4K / High Refresh) | `100%` | Вимк. | MSAA 2× / FSR1 | Ultra / `300 м` | **On** / **On** / **On** / **On** |
| **Custom** (`custom`) | Індивідуальне налаштування будь-якої опції | `50–100%` | Опціонально | Off/FXAA/MSAA 2×/4× | Off–Ultra / `75–300 м` | Повний ручний контроль |

### Результати функціональних перевірок меню графіки та UX (`test/qa_pc_release_suite.gd`)

| Тест | Результат | Подробиці |
|---|---|---|
| Авто-підбір GPU (`recommended_pc_profile()`) | **PASS** | На Intel UHD рекомендує `performance`; не перезаписує ручний вибір (`pc_profile_manual`) |
| Швидкий тест GPU (`Quick Bench`) | **PASS** | 24-кадровий замір `viewport_get_measured_render_time_gpu` без мутації збережень до `Apply` |
| Unlimited FPS (`fps_limit = 0`) | **PASS** | `Engine.max_fps == 0` у рантаймі; після `save` + `load` зберігається `0` (виправлено баг нормалізації до 60) |
| Apply / Cancel / Restore Defaults + 15 с авто-відкат екрана | **PASS** | `PcDisplayConfirmDialog` з таймером 15 с та відкатом по `Esc` або закінченню часу |
| Міграція старого `Graphics.cfg` (`defaults_version=14`) | **PASS** | Збережено `fps_limit=120`, `resolution=85`, коректно оновлено до `v15` (`profile=balanced`) |
| Живий FPS / frame-time overlay (`F3` / налаштування) | **PASS** | `PcPerfOverlay` показує FPS, 1% low, p95, GPU/CPU ms, 3D scale, DC, TRI, VRAM + графік 90 кадрів; 0 навантаження коли прихований |
| Реальний рендер `High` (Lis) | **PASS** | `ssao=true, ssil=false, glow=true, vol_fog=false, scale_3d=1.0, touch_enabled=false` |
| Реальний рендер `Ultra` (OilRig) | **PASS** | `ssao=true, ssil=true, glow=true, vol_fog=true, scale_3d=1.0, touch_enabled=false` |

---

## 3. Перевірка верстки в усіх 8 роздільностях і двох локалізаціях (UA / EN)

Перевірено в `qa_pc_release_suite.gd` (на `main`, `play`, `drone`, `settings`) та `tools/pc/qa.gd` (`1024×768`, `1680×720`, `1920×1080`) на вихід за межі екрана (`visible_rect.encloses`), перекриття панелей і обрізання тексту:

| Роздільна здатність | Співвідношення | Результат | Примітка |
|---|---:|---|---|
| `1280×720` | 16:9 | **PASS** | Нативне вікно на тестовому екрані |
| `1366×768` | 16:9 | **PASS** | Нативне вікно |
| `1600×900` | 16:9 | **PASS** | Нативне вікно |
| `1920×1080` | 16:9 | **PASS** | Нативний екран 1080p |
| `1920×1200` | 16:10 | **PASS** | Симуляція пропорції у `content_scale_size` на 1080p-моніторі |
| `2560×1440` | 16:9 | **PASS** | Симуляція пропорції у `content_scale_size` на 1080p-моніторі |
| `3440×1440` | 21:9 | **PASS** | Ultrawide із центральними полями `_read_mobile_safe_area()` (`gutter`) |
| `3840×2160` | 16:9 (4K) | **PASS** | Симуляція пропорції у `content_scale_size` на 1080p-моніторі |

---

## 4. Керування, гарячі клавіші, звук і стабільність вікна (Етап 12)

| Підсистема | Перевірено програмно | Потребує ручної перевірки на фізичному обладнанні |
|---|---|---|
| Клавіатура та миша (`Tab`, `F1–F6`, `F3`, `F11`, `Esc`, `WASD`, `Space`, `M`, `R`, `B`, `H`, колесо скролу, кліки) | **PASS** (`qa.gd` + `qa_pc_release_suite.gd`) | — |
| Геймпад / USB FPV-пульт / ELRS API (`Controls.gd` hot-plug `joy_connection_changed`, deadzone, інверсія, збереження прив'язок) | **PASS** (сигнал hot-plug підключено безумовно на ПК; `RB`/`B` навігація перевірена) | Фізичне підключення реального USB ELRS / Radiomaster / DualSense контролера |
| Аудіосистема (`Audio.gd`: soft limiter, Engine EQ/Compressor, `on_app_backgrounded/resumed` при `MODE_MINIMIZED`, збереження гучності `0.37`) | **PASS** (`audio_minimize_resume` + `Audio.master_volume` persistence) | Реальне прослуховування через фізичні динаміки / навушники (у QA використано `--audio-driver Dummy`) |
| Згортання / Alt+Tab / перемикання Fullscreen–Windowed–Borderless | **PASS** (`Graphics._notification` дроселює лише при `MODE_MINIMIZED`; не ламає фонове вікно) | Перетягування між двома фізичними моніторами (на стенді 1 монітор) |

---

## 5. Пряма перевірка `exports/SkyHorizon/SkyHorizon.exe` та фінальний `verify.ps1 -Package`

| Перевірка | Статус | Фактичний результат |
|---|---|---|
| Прямий запуск `exports/SkyHorizon/SkyHorizon.exe` (чистий `%APPDATA%`, без редактора Godot) | **PASS** | `alive=True`, заголовок вікна `'Sky Horizon'`, Working Set `1 072,9 МБ`, коректне завершення `exit=0` по `WM_CLOSE_REQUEST` |
| Автостворення локальних збережень на чистому профілі | **PASS** | Створено `highscores.sav`, `Audio.cfg`, `GameSettings.cfg`, `Graphics.cfg`, `Menu.cfg`, `Quad.cfg`, Vulkan pipeline cache |
| Аудит логу `SkyHorizon.exe` (`exe.log`) | **PASS** | **`0` `SCRIPT ERROR`**, **`0` `multimesh_instance_set_transform`**, **`0` `invalid UID`** |
| Офіційний `tools/pc/verify.ps1 -Package` (повний релізний PCK) | **PASS** | `PASS checks`, `PASS pc`, `PASS pc_maps`, `FINAL_VERIFY_EXIT=0` (`qa_shots/pc_parity/20270102-104725`) |
| Візуальна перевірка `gfx.png` фінального пакета | **PASS** | Усі 5 профілів, бейджі `НИЗ/СЕР/ВИС`, чистий стан без хибного `"Є незбережені зміни"`, 0 мобільних рядків, 0 обрізань |
| 10-цикловий тест пам'яті (`Menu→Hangar→Workshop→Map→Restart→Menu` × 10) | **PASS** | Плато `RAM 329,3→330,6 МБ`, `VRAM 328,9→330,1 МБ`, `objects=5726`, `resources=2612`, **`orphans=0`** на всіх 10 циклах |
