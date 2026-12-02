# Звіт: виправлення багів піхотного режиму та дронів

**Проєкт:** `C:\Users\USER_UA\Desktop\GodotDrone_LOWSPEC`  
**Дата:** 02.12.2026  
**Рушій:** Godot 4.7.2.stable.official.ed1daf0bf  
**Статус:** усі заявлені пункти закрито; автоматичні QA-сцени проходять з `errors=0`.

---

## Короткий підсумок

| # | Проблема | Стан |
|---|----------|------|
| 1 | Піхота йде назад при русі стіком уперед | Виправлено |
| 2 | Кнопка-гамбургер вилітає / ламає рівень | Виправлено |
| 3 | Немає нормальної анімації перезарядки | Додано 3-фазну анімацію + індикатор |
| 4 | Коліматор/ADS не по центру | Виправлено, додано синтетичну точку |
| 5 | Немає поповнення боєзапасу | Додано (піхота + дрон) |
| 6 | Піхота інколи провалюється під карту | Виправлено |
| 7 | Немає нахилу (lean) | Додано (клавіші + тач) |
| 8 | Bodycam-ефект не схожий на бодікам | Додано повноцінний шейдер + OSD |
| 9 | Дрони занадто прості | Додано батарею, камеру, VTX |
| 10 | Диск розмиття не збігався з лопатями; лопаті зникали | Диск = реальна зметена площа; плавний кросфейд |
| 11 | Великий жовтий приціл багований | Вимкнено для підвісної зброї; біла тактична сітка |
| 12 | Дробовик/інша зброя обрізає корпус і пропелери | Виправлено |
| 13 | Батарея Grim-7M висіла над рамою | Посаджено в authored strap-cage |
| 14 | FPV обрізав корпус / камеру / пропелери | Хвостова лінза для 5"/7"; носова для 3" cinewhoop |
| 15 | VTX-антена висіла в повітрі | База закріплена на задній палубі |
| 16 | Кільця ДЖМІЛЬ-3 рвані, з тінню на диску | Двосторонній матовий матеріал без тіней |

---

## 1. Піхота йшла назад

**Симптом.** Якщо тягнути тач-стік угору, солдат ішов назад; у Тигрі — задній хід.

**Причина.** `FpsTouchHud._update_pad()` передавав `Vector2(v.x, -v.y)`, а `FpsPlayer` уже працює в екранній системі, де «вперед» = `-Y` (W = `-1`). Подвійна інверсія розвертала рух.

**Зроблено.** У `_update_pad()` тепер передається `Vector2(v.x, v.y)`.

**Перевірка.** QA-сцена рухає солдата стіком угору на 1.2 с:

```
[FPSQA] stick-up moved=(0.0, 0.0, -3.110954) along_fwd=3.110954
[FPSQA] PASS touch stick UP moves the soldier FORWARD (along=3.11)
```

---

## 2. Кнопка-гамбургер вилітала з гри

**Симптом.** Натискання кнопки меню на тач-HUD закривало/ламало рівень замість відкриття паузи.

**Причина.** У `InfantryDefenseLevel._spawn_player()` HUD був напряму під'єднаний:

```gdscript
hud.connect("menu_requested", exit_to_menu)
```

Сигнал `menu_requested` летів із середини обробника `_pointer_up`, `exit_to_menu()` звільняв рівень разом із HUD, і наступний код працював із щойно видаленими вузлами.

**Зроблено.** Прямий конект прибрано. `FpsTouchHud._request_menu()` викликає `open_pause_menu()` на рівні; пауза — окремий `CanvasLayer`, рівень живе далі.

**Перевірка.** QA відкриває меню, закриває його й перевіряє, що сцена не змінилася:

```
[FPSQA] PASS menu button keeps the level alive (no scene drop)
[FPSQA] PASS menu button shows the pause menu
[FPSQA] PASS pause menu closes and unpauses
```

Скріншот: `fixes_report/02_pause_menu.png`.

![Пауза через кнопку-гамбургер](fixes_report/02_pause_menu.png)

---

## 3. Перезарядка

**Було.** Зброя просто опускалася вниз; не було видно роботи затвора/патронів і прогресу.

**Зроблено.**
- Трифазна поза в `FpsWeaponRig.update_rig()`: плавний захід у нахил, «прокачування» помпи, плавне повернення.
- Анімація рухомих частин зброї (`wp_steel_bolt`, `wp_shell_red`, `wp_brass`) — затвор відходить, гільза/патрон виходить.
- Стан частин відновлюється при зміні зброї (`_restore_reload_parts`), щоб затвор не «застрягав» висунутим.
- У HUD з'явився індикатор `ПЕРЕЗАРЯДКА N%` з прогрес-баром під прицілом.

**Перевірка.**

```
[FPSQA] PASS weapon rig found animated reload parts
[FPSQA] PASS reload plays a staged animation (t=0.14 left=1.20)
[FPSQA] PASS reload visibly dips the weapon
[FPSQA] PASS reload completes and refills the magazine
```

Скріншот: `fixes_report/06_reload.png`.

![Перезарядка: нахил зброї, помпа, індикатор 38%](fixes_report/06_reload.png)

---

## 4. Коліматор і ADS

**Було.** Фіксований `ADS_OFFSET = (-0.04, 0.015, 0.02)` не збігався з реальним центром оптики: при прицілюванні вікно коліматора йшло вбік/вгору, а 2D-хрестик HUD малювався поверх нього.

**Зроблено.**
- `ADS_OFFSET` обчислюється з центру `wp_optic_glass` конкретної зброї (`_compute_ads_offset`), з відкатом на `wp_reticle_dot` для MANPADS.
- У вікно оптики додано синтетичну точку + кільце (`CollimatorReticle`), бо в authored-GLB точка була LED-емітером унизу корпусу, а не прицільною міткою.
- 2D-хрестик HUD ховається, поки `ads_active` (окрім моменту влучання), щоб не накладатися на коліматор.
- FOV плавно переходить 78° → 54°.

**Перевірка.**

```
[FPSQA] ads_offset=(-0.1265, 0.0865, 0.02) glass=(0.1265, -0.0865, -0.5385)
[FPSQA] PASS ADS offset centres the collimator window (err=0.0000)
[FPSQA] PASS optic has a synthetic collimator dot
[FPSQA] PASS ADS moves the optic to centre + zooms (pos=(-0.1265, 0.0865, 0.02) fov=54.0)
```

Скріншот: `fixes_report/03_ads.png` — точка в центрі вікна, HUD-хрестика немає.

![ADS: коліматор по центру, HUD-хрестик прихований](fixes_report/03_ads.png)

---

## 5. Поповнення боєзапасу

**Зроблено.**
- `FpsPlayer.refill_ammo()` — повні магазини + резерв, скидання перегріву й таймера перезарядки.
- Кнопка `+` у панелі набоїв (правий верх) — масштабується разом із панеллю, не «плаває».
- Клавіша `F` у піхотному режимі.
- Для дрона: `DroneWeaponController.refill_ammo()` + `BigLevel.refill_combat_ammo()` на `F` (перезарядка підвісної зброї без респавну).

**Перевірка.**

```
[FPSQA] PASS rifle consumed a round before refill (mag=29)
[FPSQA] PASS refill restores rifle magazine + reserve (30/120)
[FPSQA] PASS refill control sits inside the ammo panel
```

---

## 6. Провалювання під карту

**Причина.** `CharacterBody3D` міг зісковзнути з тонкого/стрімінгового меша або з краю схилу; `is_on_floor()` ставав `false`, а аналітична висота террейну була нижчою за тіло.

**Зроблено.**
- `floor_snap_length` збільшено 0.55 → 0.7.
- Коли `is_on_floor() == false`, додатковий промінь униз (`_ground_probe_y`) шукає реальну колізію; береться вища з аналітичної та фізичної поверхонь.
- Поріг корекції −0.1 → −0.25, щоб не смикати солдата на дрібних нерівностях.
- Якщо тіло все ж опустилося нижче `spawn_safe_pos.y - 22`, воно повертається на безпечну точку спавну.

**Перевірка.**

```
[FPSQA] fall recovery y=0.33 ground=0.35
[FPSQA] PASS soldier under the map is snapped back to ground
```

---

## 7. Нахил (lean)

**Зроблено.**
- `FpsPlayer.set_lean(-1/0/+1)`; голова зміщується на 0.34 м убік і нахиляється на 10°, капсула/тіло лишаються на місці.
- Клавіші `Z` / `C` (вільні в піхотному режимі; `Q/E` зайняті взаємодією з технікою).
- Дві тач-кнопки ліворуч від ADS, з іконкою «солдат біля стіни»; додані в `HudLayoutManager` (`fps_lean_l` / `fps_lean_r`), тому їх можна перетягувати й масштабувати в редакторі HUD.
- При вході в техніку нахил скидається.

**Перевірка.**

```
[FPSQA] PASS lean left offsets + rolls the head (x=-0.34 rz=0.17)
[FPSQA] PASS lean right mirrors the lean
[FPSQA] PASS lean buttons fit inside the viewport
```

Скріншоти: `fixes_report/04_lean_left.png`, `fixes_report/05_lean_right.png`.

![Нахил вліво](fixes_report/04_lean_left.png)

![Нахил вправо](fixes_report/05_lean_right.png)

---

## 8. Bodycam-ефект

**Було.** Ефект був косметичним і не читався як нагрудна камера.

**Зроблено.**
- Новий шейдер `shaders/bodycam.gdshader`: бочкоподібна дисторсія ширококутного об'єктива, хроматичні аберації, заокруглена вінʼєтка, сенсорний шум, інтерлейс-лінії/скан-лінії, холодний «відео»-грейд.
- OSD `BodycamOverlay` (шар 11, під тач-HUD): блимаючий `REC`, таймкод, ID пристрою, дата/час, заряд/пам'ять, кутові рамки видошукача.
- `BackBufferCopy(COPY_MODE_VIEWPORT)` перед лінзою, інакше canvas-шейдер читав порожній буфер і давав чорний екран.
- Ефект «смикається»/глітчить при отриманні шкоди; при ADS дисторсія м'якшає.
- На LOW-якості вимикаються хрома й активна смуга, щоб не втрачати FPS.

**Перевірка.**

```
[FPSQA] PASS bodycam lens layer is mounted
[FPSQA] PASS bodycam renders under the touch HUD controls
```

Скріншоти: `fixes_report/01_hip.png`, `03_ads.png` — видно скан-лінії, вінʼєтку, викривлення країв і OSD.

![Піхота: bodycam-лінза, OSD, скан-лінії](fixes_report/01_hip.png)

---

## 9. Деталізація дронів

**Було.** UA-квадрокоптери виглядали як голі примітиви: корпус + пропелери, без батареї/камери/VTX.

**Зроблено.** `DroneCatalog._add_airframe_details()` додає runtime-деталі лише тим пресетам, у чиїх GLB немає обладнання: `grim7`, `grim7m`, `strila8`, `quad5`, `military_fpv`, `pisun_vtol`. У `freestyle_3/5/7` батарея, камера й VTX уже є в моделі, тому дублікати не створюються.
- LiPo-батарея з кришкою-етикеткою, стяжками, XT60-роз'ємом і дротами;
- FPV-камера: корпус, об'єктив, бленда, кронштейни;
- VTX-антена з базою.

Позиції рахуються з локальних AABB. Для Grim-7M батарея сідає всередину authored `Upgrade_Grim7M_Strap*` cage: розміри беруться з клітки, а не з найвищої точки шасі. VTX-антена ставиться на задню палубу — база лежить на рамі, стрижень входить у базу. Це прибрало і «плаваючу» батарею, і антену в повітрі.

Заміри для Grim-7M:

```
strap_box P=(-0.0386,-0.0006,-0.0213) S=(0.0772,0.0752,0.0725)
pack_box  P=(-0.0355, 0.0010,-0.0376) S=(0.0710,0.0676,0.1051)
pack bottom=0.0010  strap bottom=-0.0006
pack top   =0.0687  strap top   =0.0746
```

**Перевірка.**

```
[DRONEQA] PASS runtime battery / camera / VTX detail exists (12 parts)
[DRONEQA] PASS airframe has a battery pack
[DRONEQA] PASS airframe has an FPV camera lens
[DRONEQA] PASS VTX antenna rod is seated in its base
[DRONEQA] PASS VTX antenna base sits on the deck
```

Скріншоти: `fixes_report/drone_battery_seated.png`, `drone_vtx_antenna.png`.

![Батарея всередині strap-cage, антена на задній палубі](fixes_report/drone_battery_seated.png)

![VTX-антена: база на рамі, стрижень у базі](fixes_report/drone_vtx_antenna.png)

---

## 10. Розмиття пропелерів: диск = реальна зметена площа

**Було.** На низьких обертах було видно 3D-лопаті, а вище ~0.15–0.25 газу лопаті зникали й лишався тільки диск. Диск мав радіус ≈55–77% від реального радіуса лопатей, тому кінчики стирчали за нього (найпомітніше на БУРЕВІЙ-7), а на СОКІЛ-5 внутрішня кромка різала дзвін мотора. Диск був `CylinderMesh` із різким краєм — звідси прямі горизонтальні «зрізи».

**Причина.** Радіус спирався на `prop_d`, а не на вершини лопатей; альфа вмикалася стрибком без кросфейду з лопатями; циліндр мав hard edge і малював тінь.

**Зроблено.**
- Диск — плоский `ArrayMesh`-аннулус (56 сегментів) з радіальною альфою: окреме кільце точно на радіусі кінчика лопатей має альфу 1.0, а плавне згасання до 0 відбувається лише у 7% halo за кінчиками. Прямих зрізів немає.
- Зовнішній радіус береться з реальних вершин лопатей (`_blade_tip_radius()`) + 7% запасу; внутрішній — за межами дзвона мотора (`_hub_radius() * 1.04`), тому диск не ріже ні дзвін, ні корінь лопаті.
- Диск лежить на площині лопатей (+1.5 мм), `cast_shadow = OFF`, `depth_draw = DISABLED`, двосторонній.
- Кросфейд: до 350 RPM видно тільки лопаті; 350–900 RPM лопаті плавно гаснуть, диск плавно проявляється; вище 900 RPM лопатей немає, лишається диск + дзвін/гайка мотора.

**Перевірка.** `qa_prop_disc` перевіряє всі чотири дрони (288 PASS, failures=0): радіус диска = радіус лопатей, альфа 1.0 на кінчику, внутрішній отвір поза дзвіном, лопаті видимі на холостих/нулі, диск видимий на повних обертах, дзвін лишається.

```
[PROP_DISC] PASS freestyle_7 disc radius 0.0783 matches blade tip 0.0732
[PROP_DISC] PASS freestyle_7 disc is opaque at the blade tip (alpha 1.00)
[PROP_DISC] PASS freestyle_7 disc starts outside the hub (0.0182..0.0783)
[PROP_DISC] PASS freestyle_7 full RPM hides the 3D blades
[PROP_DISC] PASS freestyle_7 motor bell stays visible at full RPM
[PROP_DISC] failures=0
```

Скріншоти: `fixes_report/prop_disarmed_grid.png` (лопаті), `prop_fullrpm_grid.png` (диски, лопаті сховані, дзвони видимі).

![Знеструмлені дрони: 3D-лопаті, дисків немає](fixes_report/prop_disarmed_grid.png)

![Повні оберти: диск замість лопатей, дзвони моторів лишаються](fixes_report/prop_fullrpm_grid.png)

---

## 11. Великий жовтий приціл

**Було.** Поверх цілі в FPV висів великий бурштиновий круг (CCIP) навіть тоді, коли замість БЧ стояла підвісна зброя; у дробовика додатково малювалося жовте кільце, яке виглядало як «залиплий» приціл.

**Зроблено.**
- `BombSight` ховається, коли `_has_mounted_weapon()` (у всіх шляхах: setup, refresh, switch).
- Власний приціл підвісної зброї перемальовано в білу тактичну сітку; жовте кільце дробовика прибрано.
- Сітка поважає налаштування `crosshair` (можна вимкнути в HUD).

**Перевірка.**

```
[DRONEQA] PASS CCIP / amber bomb reticle is hidden with a pod mounted
```

Скріншот: `fixes_report/drone_fpv_shotgun.png` — жовтого круга немає, лише білий хрестик.

![FPV з дробовиком: без жовтого CCIP-прицілу](fixes_report/drone_fpv_shotgun.png)

---

## 12. Обрізання корпусу/пропелерів при підвісній зброї

**Причина.** У FPV для бойових дронів викликався `_configure_model_for_camera(..., only_payload=true)`, який лишав тільки БЧ/носові деталі. З підвісною зброєю це обрізало корпус, а при виході з FPV функція лише ховала меші й ніколи не повертала їх назад — частини дрона лишалися невидимими.

**Зроблено.**
- `only_payload` тепер `false`, коли `_has_mounted_weapon()` — корпус лишається цілим.
- При виході з FPV (`is_fpv == false`) усі меші, які раніше ховалися, знову показуються.
- Пропелери, як і раніше, ховаються тільки в FPV (щоб не різали ближню площину), а в зовнішньому вигляді повертаються.
- Підвісна зброя примусово видима у FPV.

**Перевірка.**

```
[DRONEQA] PASS airframe body is not cropped to the warhead (46 meshes)
[DRONEQA] PASS mounted weapon visual is visible
```

Скріншоти: `fixes_report/drone_fpv_shotgun.png`, `drone_detail_front.png`, `drone_detail_rear.png`.

---

## 13. FPV-кадр: весь апарат без обрізання

**Було.** Носова лінза стояла всередині камери/батареї, а пропелери перетинали ближню площину. У FPV було видно лише стовбур дробовика; корпус, камера й гвинти різалися краєм кадру. Окремо на ДЖМІЛЬ-3 хвостова лінза ставила чотири кільця на пів кадру й зрізала їх нижнім краєм, а праве кільце мало темний «інвертований» клин.

**Зроблено.**
- Для 5"/7" і апаратів із підвісною зброєю — хвостова лінза: `_apply_chase_fpv_camera()` ставить її низько над корпусом і позаду нього (`+0.12·extent` по висоті, `+0.40·extent` по довжині) та дивиться вперед. У кадрі повний апарат: корпус, батарея, камера, усі пропелери.
- Для 3" cinewhoop ДЖМІЛЬ-3 — носова лінза `(0, 0.05, -0.075)`, preset pitch `-8°` (+3° у грі → `-5°`). Вона над площиною передніх кілець: задні кільця й корпус за лінзою, у кадрі лише дві передні кромки в нижніх кутах, як в Avata/O3.
- `fpv_tail_cam: false` у пресеті; `_use_chase_fpv()` поважає цей прапорець і не повертає хвостову камеру.
- `_uman_hide_chassis()` лишає ціле кільцеве кільце (всі чотири дуги) плюс передні мотори/гвинти; решта корпусу не потрапляє в кадр.
- `_local_airframe_bounds()` виключає підвісну зброю, щоб довгий стовбур не відсував камеру на пів карти. Важкі бомбардувальники й літаки зберігають власні камери.
- Перемикання FPV/третя особа та монтаж зброї повторно застосовують камеру.

**Перевірка.** `qa_fpv_framing` проєктує кожну вершину кожного видимого меша у екранні координати (25/25 PASS, errors=0):

```
[FPVFRAME] quad5        screen=(740,511)-(1168,792)   PASS
[FPVFRAME] freestyle_3  nose cam=(0,0.05,-0.075) pitch=-5.0
[FPVFRAME]   closest=0.0329 near=0.0120              PASS
[FPVFRAME] freestyle_5  screen=(673,501)-(1223,699)   PASS
[FPVFRAME] freestyle_7  screen=(709,501)-(1201,676)   PASS
[FPVFRAME] grim7m       screen=(776,541)-(1152,774)   PASS
[FPVFRAME] errors=0
```

Для 5"/7"/Grim-7M: камера поза корпусом і позаду нього, жоден меш не за лінзою, nearest > near, увесь апарат у кадрі. Для ДЖМІЛЬ-3: лінза поза кільцевим мешем і над ним, nearest > near, апарат лишається в нижній смузі кадру.

Скріншоти: `fixes_report/drone_fpv_shotgun.png`, `fpv_freestyle_3.png`, `fpv_freestyle_5.png`, `fpv_freestyle_7.png`.

![FPV Grim-7M із дробовиком: повний апарат, антена закріплена](fixes_report/drone_fpv_shotgun.png)

![FPV 3-дюймового cinewhoop: кільця й гвинти цілі](fixes_report/fpv_freestyle_3.png)

![FPV 5-дюймового фрістайлу: корпус і пропелери цілі](fixes_report/fpv_freestyle_5.png)

![FPV 7-дюймового фрістайлу: жодного обрізання по краях](fixes_report/fpv_freestyle_7.png)

---

## 14. Кільця ДЖМІЛЬ-3: подвійні грані, без тіней

**Було.** Праве кільце виглядало розірваним: ззовні зникала стінка, а зсередини був темний металевий клин, схожий на інвертовану нормаль. Тінь від кілець лягала на диск і читалася як вирізаний сектор.

**Причина.** Матеріал кілець успадковував `cull_back` і високу металевість/спекуляр з GLB. Тонка відкрита оболонка під кутом показувала лише одну грань, а `cast_shadow` малював смугу на диску.

**Зроблено.** У `DroneCatalog.apply_uman_drone_materials()` для мешів з `duct` у назві (пресет `freestyle_3`): `cull_mode = CULL_DISABLED`, `shading_mode = PER_PIXEL`, `metallic = 0`, `roughness ≥ 0.78`, `metallic_specular ≤ 0.12`, `cast_shadow = OFF`. Колір і текстура лишаються авторськими.

**Перевірка.** `qa_fpv_airframes` у грі: кільцевий меш вимірюється, лінза поза ним і над ним, передні кільця потрапляють у нижні кути, задні — ні.

```
[FPVSHIP] PASS cinewhoop lens is outside the duct mesh: freestyle_3
[FPVSHIP] PASS cinewhoop lens sits above the duct cage: freestyle_3
[FPVSHIP] PASS duct rims stay in the bottom band: freestyle_3
[FPVSHIP] errors=0
```

Скріншот: `fixes_report/fpv_freestyle_3.png` — чистий горизонт, лише дві передні кромки внизу.

![FPV ДЖМІЛЬ-3: носова лінза, лише передні кромки кілець](fixes_report/fpv_freestyle_3.png)

---

## Автоматичні перевірки

### Піхотний режим

Команда:

```powershell
& "C:\Users\USER_UA\Desktop\Godot_v4.7.2-stable_win64_console.exe" --headless --path . res://test/qa_fps_bugs.tscn
```

Результат: **21/21 PASS, errors=0** (рух, меню, bodycam, lean, refill, ADS, reload, падіння, межі HUD).

### Дрон з підвісною зброєю

```powershell
& "C:\Users\USER_UA\Desktop\Godot_v4.7.2-stable_win64_console.exe" --path . --resolution 1600x900 res://test/qa_drone_mounted.tscn
```

Результат: **16/16 PASS, errors=0** (корпус, підвіс, CCIP, деталі, антена, пропелери, зовнішній вигляд).

### FPV-кадрування (5 пресетів)

```powershell
$env:FPV_FRAME_DIR = "...\fpv_frames"
& "...Godot_v4.7.2-stable_win64_console.exe" --path . --resolution 1280x720 res://test/qa_fpv_framing.tscn
```

Результат: **25/25 PASS, errors=0** — для `quad5`, `freestyle_5/7`, `grim7m` камера поза корпусом і позаду нього, жоден меш не за лінзою, весь апарат у кадрі; для `freestyle_3` носова лінза поза кільцевим мешем, над ним, апарат лишається в нижній смузі.

### FPV у грі (Uman, 3"/5"/7")

```powershell
$env:FPV_AIRFRAME_DIR = "...\fpv_airframes"
& "...Godot_v4.7.2-stable_win64_console.exe" --path . --resolution 1600x900 res://test/qa_fpv_airframes.tscn
```

Результат: **21/21 PASS, errors=0** — 5"/7" з хвостовою лінзою (корпус і пропелери видимі), 3" з носовою (лише передні кромки кілець).

### Пропелерний диск і кросфейд

```powershell
& "...Godot_v4.7.2-stable_win64_console.exe" --headless --path . res://test/qa_prop_disc.tscn
& "...Godot_v4.7.2-stable_win64_console.exe" --headless --path . res://test/qa_prop_animation.tscn
& "...Godot_v4.7.2-stable_win64_console.exe" --headless --path . res://test/qa_prop_visibility.tscn
```

Результат: `qa_prop_disc` — **288 PASS, failures=0** (4 дрони: радіус, альфа на кінчику, отвір, кросфейд, дзвін); `qa_prop_animation` — **7/7 PASS**; `qa_prop_visibility` — **29/29 PASS** (подвійні грані, читабельний тон, FPV-видимість).

### Скріншоти

```powershell
$env:FPS_SHOT_DIR = "...\fps_shots"
& "...Godot_v4.7.2-stable_win64_console.exe" --path . --resolution 1600x900 res://test/qa_fps_shots.tscn
```

---

## Змінені файли

| Файл | Що змінено |
|------|------------|
| `combat/fps_bodycam/fps_player.gd` | рух, lean, refill, ADS-бленд, анти-падіння, `F` |
| `combat/fps_bodycam/fps_touch_hud.gd` | стік, меню, lean-кнопки, `+`, індикатор перезарядки, хрестик |
| `combat/fps_bodycam/fps_weapon_rig.gd` | ADS-офсет, коліматор, анімація перезарядки |
| `sceneries/InfantryDefenseLevel.gd` | bodycam-шар, прибраний прямий `exit_to_menu` |
| `sceneries/BigLevel.gd` | видимість корпусу/пропелерів, CCIP, хвостова/носова FPV-камера (`fpv_tail_cam`), rearm |
| `autoloads/DroneCatalog.gd` | runtime-деталі; носова камера й `fpv_tail_cam: false` для ДЖМІЛЬ-3; двосторонній матовий матеріал кілець без тіней |
| `scripts/util/DronePropellerSystem.gd` | радіальний диск за реальним радіусом лопатей, кросфейд лопатей, диск без тіней |
| `scripts/util/bodycam_overlay.gd` | новий OSD/лінза |
| `shaders/bodycam.gdshader` | новий bodycam-шейдер |
| `combat/drone_weapon_controller.gd` | `refill_ammo()` |
| `scripts/util/hud_layout_manager.gd` | lean-елементи HUD |

Нові QA-сцени: `test/qa_fps_bugs.tscn`, `test/qa_fps_shots.tscn`, `test/qa_drone_mounted.tscn`, `test/qa_fpv_framing.tscn`, `test/qa_fpv_airframes.tscn`, `test/qa_prop_disc.tscn`, `test/qa_prop_visual.tscn`.
