# Sky Horizon — просторовий звук та VFX

## Аудіо

ElevenLabs Sound Effects v2 згенерував 18 записів тривалістю 236 секунд до обробки. За [ставкою для заданої тривалості](https://elevenlabs.io/docs/overview/capabilities/sound-effects) оцінка становить 9 440 кредитів. Фактичне списання за обліковим записом не перевірялося.

| Карта | Джерела |
| --- | --- |
| Руїни | Зимовий фон, скрип крана й металу біля чотирьох бочок, потріскування вогню. На локомотиві окремо звучать корпус і колеса. Гул до 320 м, колеса до 210 м, зі зниженням темпу перед зупинкою. |
| Ліс | Фон долини, шелест крон до 90 м, чотири різні пташині фрази. Позиції прив’язані до дерев у MultiMesh. |
| Аеропорт | Фон перону й три варіанти скрипу металу на п’яти ангарах. |
| Нафтова платформа | Фон моря й машин, крики чайки, скрип конструкцій, гул двох факелів до 185 м. |
| Спільні джерела | Висотний вітер від 10 до 95 м над поверхнею, полум’я на місцях пошкоджень до 72 м, окремий тепловоз у старій долині. |

Використано наявну шину `Ambience`. Просторовий мікшер оновлює список джерел кожні 180 мс. Одночасно працюють до п’яти просторових петель, один одноразовий 3D-звук та до двох стереофонів. Голоси бойових ефектів і двигунів обліковуються окремо.

- OGG Vorbis, 44,1 кГц, 13 моно та 5 стерео. Десять петель із перехресним затуханням і вісім окремих фраз.
- Загалом 2 533 178 байтів OGG, після імпорту Godot 2 642 718 байтів на диску. Звук використовує оперативну пам’ять. Ці числа не є заміром VRAM.
- Шість змінених шейдерів займають 15 171 байт вихідного коду. Нових растрових VFX-асетів на диску немає. Перевикористано атлас вогню 256 × 32 та невеликі маски. Для кривих і градієнтів додано спільні текстури шириною 64 відліки.

## Візуальні ефекти

Вогонь має гаряче ядро, плавну зміну кадрів атласу, язики та жаринки. Для палаючих уламків діє ліміт трьох додаткових джерел світла без тіней. Короткі спалахи руйнування мають окремий ліміт три. Збережено освітлення карт, налаштування AO, контактних тіней і потокового завантаження текстур.

Оновлено розсіювання диму, турбулентність і стики димових труб, рух пилу й бризок, сніг, спалахи та ударні хвилі, іскри, обертання уламків після відскоку, сліди пошкоджень, вихлоп і Trail3D. Шейдери полум’я й диму включено до прогріву відповідних карт. Сторонні демонстраційні сцени Binbun не використовуються в основному шляху вибухів і залишилися без змін.

## Перевірка

```powershell
godot --headless --path . --rendering-method mobile res://tools/ci_script_check.tscn -- --all-scripts
godot --headless --path . --rendering-method mobile res://test/qa_spatial_ambience.tscn
godot --path . --rendering-method mobile --audio-driver Dummy res://test/qa_smoke_visual.tscn
```

Godot 4.8 stable перевірив 745 скриптів, сім сцен рівнів, шість шейдерів і всі аудіоресурси. Додатково перевірено зупинку та видалення потяга, перемикання слухача, відсікання далеких звуків і ліміт голосів. У старій сцені оновлено параметри GridShader та формат сіток. Для перевірених поверхонь пропелера, прототипу й воріт збігаються масиви геометрії, матеріали та межі.

Окремий запуск на ПК з Vulkan Mobile показав обмеження доступу до кешу Godot та системних сертифікатів Windows. Повне завантаження карт у пісочниці також повідомляло про недоступність запису кешу рельєфу. Цільові 60 FPS і 256 МБ VRAM вимагають профілювання на iPhone 14 з Metal. Для порівняння потрібні однакові маршрути до та після змін із низьким прольотом крізь дим, серією вибухів, рухом потяга та прольотом біля факелів. Бюджет кадру становить 16,67 мс.

## Повторна генерація

Для `tools/eleven_ambience.py` потрібні Python 3 і FFmpeg з libvorbis у PATH або змінній `FFMPEG`. Запуск без параметрів виводить оцінку без платних запитів. Параметр `--generate` створює відсутні записи з ключем `ELEVENLABS_API_KEY`. Замість змінної можна додати `--prompt-key` для прихованого введення. Параметр `--remaster` обробляє локальні оригінали з `.godot/eleven_ambience` без викликів API. Оригінали й секрети не зберігаються в Git.

## Змінені файли

```text
Assets/Audio/SFX/Ambience/Spatial/airport.ogg
Assets/Audio/SFX/Ambience/Spatial/airport.ogg.import
Assets/Audio/SFX/Ambience/Spatial/altitude.ogg
Assets/Audio/SFX/Ambience/Spatial/altitude.ogg.import
Assets/Audio/SFX/Ambience/Spatial/bird_1.ogg
Assets/Audio/SFX/Ambience/Spatial/bird_1.ogg.import
Assets/Audio/SFX/Ambience/Spatial/bird_2.ogg
Assets/Audio/SFX/Ambience/Spatial/bird_2.ogg.import
Assets/Audio/SFX/Ambience/Spatial/bird_3.ogg
Assets/Audio/SFX/Ambience/Spatial/bird_3.ogg.import
Assets/Audio/SFX/Ambience/Spatial/bird_4.ogg
Assets/Audio/SFX/Ambience/Spatial/bird_4.ogg.import
Assets/Audio/SFX/Ambience/Spatial/canopy.ogg
Assets/Audio/SFX/Ambience/Spatial/canopy.ogg.import
Assets/Audio/SFX/Ambience/Spatial/fire.ogg
Assets/Audio/SFX/Ambience/Spatial/fire.ogg.import
Assets/Audio/SFX/Ambience/Spatial/flare.ogg
Assets/Audio/SFX/Ambience/Spatial/flare.ogg.import
Assets/Audio/SFX/Ambience/Spatial/forest.ogg
Assets/Audio/SFX/Ambience/Spatial/forest.ogg.import
Assets/Audio/SFX/Ambience/Spatial/gull.ogg
Assets/Audio/SFX/Ambience/Spatial/gull.ogg.import
Assets/Audio/SFX/Ambience/Spatial/metal_1.ogg
Assets/Audio/SFX/Ambience/Spatial/metal_1.ogg.import
Assets/Audio/SFX/Ambience/Spatial/metal_2.ogg
Assets/Audio/SFX/Ambience/Spatial/metal_2.ogg.import
Assets/Audio/SFX/Ambience/Spatial/metal_3.ogg
Assets/Audio/SFX/Ambience/Spatial/metal_3.ogg.import
Assets/Audio/SFX/Ambience/Spatial/oilrig.ogg
Assets/Audio/SFX/Ambience/Spatial/oilrig.ogg.import
Assets/Audio/SFX/Ambience/Spatial/ruins.ogg
Assets/Audio/SFX/Ambience/Spatial/ruins.ogg.import
Assets/Audio/SFX/Ambience/Spatial/train_body.ogg
Assets/Audio/SFX/Ambience/Spatial/train_body.ogg.import
Assets/Audio/SFX/Ambience/Spatial/train_rails.ogg
Assets/Audio/SFX/Ambience/Spatial/train_rails.ogg.import
Assets/Gate/GateMesh.tscn
Assets/GridShader.tres
combat/battlefield_director.gd
combat/destruction_fx.gd
combat/explosion.gd
combat/field_effect.gd
combat/hit_fx.gd
combat/payload.gd
combat/sfx.gd
combat/tracer.gd
combat/vehicle.gd
combat/weapon_fx.gd
docs/SPATIAL_AUDIO_VFX.md
drone/Drone.gd
drone/Propeller.tscn
drone/dev_prototype_drone.tscn
maps/oil_rig/scripts/oilrig_aaa_visuals.gd
maps/oil_rig/shaders/flame.gdshader
sceneries/AirportLevel.gd
sceneries/BigLevel.gd
sceneries/Level.tscn
sceneries/RuinsLevel.gd
scripts/util/fixed_wing_catapult.gd
scripts/util/frontline_terrain.gd
scripts/util/living_world.gd
scripts/util/map_ambience_player.gd
scripts/util/particle_profiles.gd
scripts/util/particle_profiles.gd.uid
scripts/util/shader_prewarmer.gd
scripts/util/valley_scene_builder.gd
scripts/util/visual_enhancer.gd
scripts/util/winter_snow_system.gd
scripts/util/world_detail.gd
shaders/airport_heat_haze.gdshader
shaders/downwash_ripple.gdshader
shaders/ruins_barrel_fire.gdshader
shaders/ruins_plume_fx.gdshader
shaders/shockwave_ring.gdshader
test/qa_calibration_touch.gd
test/qa_controls_fix.gd
test/qa_fiber_cable.gd
test/qa_inversion.gd
test/qa_ios_bugfix_verify.gd
test/qa_mobile_map_views.gd
test/qa_spatial_ambience.gd
test/qa_spatial_ambience.gd.uid
test/qa_spatial_ambience.tscn
test/test_release_readiness.gd
tools/ci_script_check.gd
tools/eleven_ambience.py
tools/flag_profile.gd
tools/flag_visibility.gd
tools/hall_collision_audit.gd
```
