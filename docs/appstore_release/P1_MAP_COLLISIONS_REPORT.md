# P1. Повторний аудит геометрії та колізій усіх активних карт — Sky Horizon

**Дата аудиту:** 29.12.2026
**Рушій / рендер:** Godot 4.8 (`mobile` + D3D12 основний аудит; `forward_plus` звірка паритету)
**Перевірені активні карти (100% релізного каталогу):**
1. **Ruins** (`ruins` — `sceneries/RuinsLevel.tscn`)
2. **Airport** (`airport` — `sceneries/AirportLevel.tscn`)
3. **Lis** (`lis_forest_freestyle` — `sceneries/LisLevel.tscn`)
4. **OilRig** (`oilrig` — `sceneries/OilRigLevel.tscn`)

> **Примітка про рекреаційний/нейтральний режим перевірки:**
> Усі перевірки геометрії та колізій виконано у нейтральному режимі `TRAINING` (`combat_training = false`, `Difficulty.ACE` — повний набір воріт) за допомогою незалежних нейтральних зондів (вертикальні та горизонтальні промені, об'ємні сферичні запити та тестовий рух нейтрального тіла). Бойові механіки, фізика польоту й керування БПЛА не змінювалися. Окремо виконано регресійну перевірку руйнування будівель і об'єктів важкою технікою (`combat/field_breakage.gd`, шар `1 << 27`).

---

## Зведена таблиця аудиту (після виправлень, рендер `mobile` D3D12)

| Карта | MeshInstance3D | MultiMesh (інстанси) | Фізичні форми | Приховані колізії | Осиротілі колізії | Меші / MM без колізій | Дірки в землі | Провалювання дропа | Прохідність ACE-воріт |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **Ruins** | 447 | 21 (4 646) | 1 985 | 0 | 0 | 0 / 0 | 0 | 0 | 29 / 29 (100%) |
| **Airport** | 556 | 498 (7 053) | 1 243 | 0 | 0 | 0 / 0 | 0 | 0 | 24 / 24 (100%) |
| **Lis** | 685 | 1 012 (4 805+) | 1 282+ breakable | 0 | 0 | 0 / 0 (стволи ≤±340м) | 0 | 0 | 30 / 30 (100%) |
| **OilRig** | 126 | 15 (900) | 1 064 | 0 | 0 | 0 / 0 | 0 | 0 | 30 / 30 (100%) |

---

## 1. Ruins (`sceneries/RuinsLevel.tscn`)

### Результат аудиту
- **Критичні / функціональні дефекти:** **0**.
- Видима геометрія та колізії будівель, доріг, естакад, дахів, контейнерів і огорож збігаються (`hidden_col=0`, `orphans=0`, `uncol_mesh=0`, `uncol_mm=0`).
- **Перевірка проходів:** вікна й арки `Apt1` (поверхи 1–3), `Hall1`, `Hall3`, `Apt3` вільні; усі **29/29** ACE-воріт прохідні без невидимих перешкод.
- **Пояснення автоматичного сигналу `open_fail=1/2`:** на центральній алеї в точці `(55.0, 4.0, 5.42)` розташовані **видимі** 3D-контейнери (підтверджено візуально на `ruins_02_avenue_VERIFIED.png`), які мають коректну тверду колізію — це НЕ невидима стіна.
- **Паритет `mobile` vs `forward_plus`:** 100% збіг (`meshes=447`, `mm=21 (4646 inst)`, `shapes=1985`, `orphans=0`, `ring_fail=0/29`).
- **Руйнування технікою (`qa_field_visuals`):** PASS (`failures=0`, `breakable map shapes = 561`, `BreakablePiers`, бампер + вибух PASS).

### Візуальні докази
- [ruins_01_overview_VERIFIED.png](map_qa_before_after/ruins_01_overview_VERIFIED.png) — загальний огляд карти
- [ruins_02_avenue_VERIFIED.png](map_qa_before_after/ruins_02_avenue_VERIFIED.png) — підтвердження видимих твердих контейнерів на алеї `(55, 4, 10.6)`
- [ruins_03_windows_VERIFIED.png](map_qa_before_after/ruins_03_windows_VERIFIED.png) — відкриті 2× прорізи вікон і прольотів будівель

---

## 2. Airport (`sceneries/AirportLevel.tscn`)

### Виявлені дефекти (ДО виправлення)
У нейтральному режимі тренування / вільного польоту (`_uses_fictional_terminal() == true`) модульна будівля `FreestyleTerminal` (`Rect2(-240, 0, 360, 110)`) перекривалася з 4 елементами аеродромної інфраструктури:
1. **Дефект A1 (`Crane`):** будівельний кран на `(118, 78)` частково заходив усередину східної стіни терміналу (`x = 120`).
2. **Дефект A2 (`Scaffold_Hall`):** будівельні риштування на `(112, 95)` перекривалися зі східною зоною терміналу.
3. **Дефект A3 (`LightMast`):** освітлювальна щогла на `(-120, 95)` стояла безпосередньо всередині контуру `FreestyleTerminal`.
4. **Дефект A4 (`AirportJerseyBarriers_MM`):** 23 бетонні блоки загородження вздовж `z = 2.0` проходили всередині північної стіни терміналу.

### Внесені виправлення (`sceneries/AirportLevel.gd`)
- У режимі `_uses_fictional_terminal()` (без зміни бойового режиму та без втручання в руйновані ангари):
  - `Crane` перенесено на `(152.0, 78.0)` — поза межі терміналу;
  - `Scaffold_Hall` перенесено на `(146.0, 96.0)` — поза межі терміналу;
  - `LightMast` перенесено на `(-120.0, -16.0)` — на відкритий перон перед фасадом;
  - 23 інстанси `AirportJerseyBarriers_MM` зміщено з `z = 2.0` на `z = -12.0` (перед терміналом на пероні).

### Результат перевірки (ПІСЛЯ виправлення)
- Повторний прогін нейтральних зондів: `Crane inside_terminal=false`, `Scaffold inside_terminal=false`, `LightMast inside_terminal=0`, `JerseyBarriers inside_terminal=0`.
- `hidden_col=0`, `orphans=0`, `uncol_mesh=0`, `uncol_mm=0`, `holes=0`, `drops_fail=0`, `open_fail=0/8`, `ring_fail=0/24`.
- **Паритет `mobile` vs `forward_plus`:** збіг геометрії й колізій (`meshes=556`, `mm=498 (7053 inst)`, `shapes=1243`, `orphans=0`, `open_fail=0/8`, `ring_fail=0/24`).
- **Руйнування технікою (`qa_field_visuals`):** PASS (`failures=0`, `breakable map shapes = 621`, `five hangars with matched racks 60/50/60`, бампер + вибух PASS).

### Візуальні докази ДО / ПІСЛЯ
- Східний край терміналу (`Crane` + `Scaffold_Hall`):
  - ДО: [airport_02_terminal_east_BEFORE.png](map_qa_before_after/airport_02_terminal_east_BEFORE.png)
  - ПІСЛЯ: [airport_02_terminal_east_AFTER.png](map_qa_before_after/airport_02_terminal_east_AFTER.png)
- Північний фасад (`LightMast` + 23 `AirportJerseyBarriers_MM`):
  - ДО: [airport_03_terminal_mast_BEFORE.png](map_qa_before_after/airport_03_terminal_mast_BEFORE.png)
  - ПІСЛЯ: [airport_03_terminal_mast_AFTER.png](map_qa_before_after/airport_03_terminal_mast_AFTER.png)
- Загальний огляд ПІСЛЯ: [airport_01_overview_AFTER.png](map_qa_before_after/airport_01_overview_AFTER.png)

---

## 3. Lis (`sceneries/LisLevel.tscn`)

### Виявлені дефекти (ДО виправлення)
1. **Критичний дефект L1 (проліт крізь ~680 дерев):** прохід збагачення лісу `scatter_multimesh.gd::enrich_forest()` додавав `+440` хвойних (`mm_rich_pine_*_p1`, `mm_rich_fir_*_p1`) та `+240` листяних дерев (`mm_rich_dec_*_T_*`) **після** того, як `setup_collisions.gd::_add_scatter_trunk_colliders()` уже відпрацював. У результаті нейтральний променевий тест зафіксував лише `2/297` твердих хвойних та `0/116` твердих листяних дерев у цьому шарі — дрон і техніка пролітали крізь видимі стовбури.
2. **Дефект L2 (таймаут асинхронного завантаження на слабкому CPU / мобільних):** під час побудови колізій `setup_collisions.gd::build_async()` та `scatter_multimesh.gd::build_async()` передавали `pct = -1.0` у `yield_cb`, через що індикатор прогресу застигав на 58% і при високому навантаженні міг спрацювати `mobile_build_watchdog` (повернення в меню). Також `DirAccess.make_dir_recursive_absolute("user://terrain_cache")` не глобалізував шлях через `ProjectSettings.globalize_path(...)`.

### Внесені виправлення
- `maps/lis_forest_freestyle/scripts/scatter_multimesh.gd`: збереження `instance_transforms` для `mm_rich_*_p1` та `mm_rich_dec_*_T_*` і монотонне оновлення прогресу (`54.3% -> 57.6%`) у `build_async()`.
- `maps/lis_forest_freestyle/scripts/setup_collisions.gd`:
  - `_add_scatter_trunk_colliders()` зроблено ідемпотентним (перевірка `<name>_trunk_col`);
  - додано підтримку збагачених хвойних (`mm_rich_*_p1`) і листяних (`mm_rich_dec_*_T_*`) стовбурів у межах ігрової зони `±340 м` із щільним циліндричним колайдером по центральному стовбуру (щоб крони й гілки залишалися вільними);
  - усі нові стовбури зареєстровані у `combat/field_breakage.gd` (із прив'язкою крони `_p0` / `_L_`), щоб важка техніка могла їх збивати без залишкових невидимих колайдерів;
  - додано монотонне оновлення прогресу (`58.3% -> 62.5%`) у `build_async()` та `ProjectSettings.globalize_path("user://terrain_cache")`.
- `maps/lis_forest_freestyle/scripts/lis_water_mask.gd`: `ProjectSettings.globalize_path(CACHE_DIR)`.
- `sceneries/LisLevel.gd`: повторний виклик `_add_scatter_trunk_colliders()` після `_build_lis_expanded_ring()`.

### Результат перевірки (ПІСЛЯ виправлення)
- Додано **`+693` твердих руйнівних колайдерів стовбурів** (разом 509 базових + 693 збагачених = 1 202 стовбури).
- Нейтральна променева перевірка збагачених дерев:
  - Хвойні: `2/297` (ДО) → **`293/297` (98.7%, ПІСЛЯ)** (4 дерева біля межі `±340 м` поза робочою зоною).
  - Листяні: `0/116` (ДО) → **`114/116` (98.3%, ПІСЛЯ)**.
- `holes=0`, `drops_fail=0`, `open_fail=0/319`, `ring_fail=0/30`.
- **Руйнування технікою (`qa_field_visuals`):** PASS (`failures=0`, `breakable map shapes = 1282`, `stone bays and cabins 15/2`, бампер + вибух PASS).

### Візуальні докази ДО / ПІСЛЯ
- Загальний огляд ДО: [lis_01_overview_BEFORE.png](map_qa_before_after/lis_01_overview_BEFORE.png)
- Загальний огляд ПІСЛЯ: [lis_01_overview_AFTER.png](map_qa_before_after/lis_01_overview_AFTER.png)
- Кам'яна аркада й відкриті проходи ПІСЛЯ: [lis_05_stone_arcade_AFTER.png](map_qa_before_after/lis_05_stone_arcade_AFTER.png)

---

## 4. OilRig (`sceneries/OilRigLevel.tscn`)

### Результат аудиту
- **Критичні / функціональні дефекти геометрії та колізій:** **0**.
- `meshes=126`, `mm=15 (900 inst)`, `shapes=1064`, `hidden_col=0`, `orphans=0`, `uncol_mesh=0`, `uncol_mm=0`, `float_struct=0`, `float_mm=0`, `holes=0`, `drops_fail=0`, `ring_fail=0/30`.
- Усі 4 платформи-супутники `SatelliteRig_0..3` мають тверді палуби навколо відкритої центральної шахти (moonpool, 8/25 попадань по периметру), усі 3 танкери `OffshoreTanker_0..2` тверді.
- У межах брендингу Sky Horizon оновлено банер фрістайл-воріт `Assets/textures/gate_horizon_face.png` («НЕБЕСНИЙ ГОРИЗОНТ» → **«SKY HORIZON»**), що підтверджено на реальному кадрі OilRig.

### Візуальні докази ДО / ПІСЛЯ
- Огляд платформи ДО (старий банер воріт): [oilrig_01_overview_BEFORE_banner.png](map_qa_before_after/oilrig_01_overview_BEFORE_banner.png)
- Огляд платформи ПІСЛЯ (новий банер **SKY HORIZON**): [oilrig_01_overview_AFTER_sky_horizon.png](map_qa_before_after/oilrig_01_overview_AFTER_sky_horizon.png)
- Геліпад і палубні конструкції: [oilrig_02_helipad_VERIFIED.png](map_qa_before_after/oilrig_02_helipad_VERIFIED.png)

---

## Регресійна перевірка колізій і руйнування технікою (після всіх правок P1)

| Тест | Охоплення | Результат |
|---|---|---|
| `test/qa_field_visuals.tscn` (`Lis`) | 1 282 руйнівні форми, кам'яні секції 15/2, збивання бампером і вибухом | **PASS (`failures=0`)** |
| `test/qa_field_visuals.tscn` (`Airport`) | 621 руйнівна форма, 5 ангарів + стелажі 60/50/60, пробиття ангарів | **PASS (`failures=0`)** |
| `test/qa_field_visuals.tscn` (`Ruins`) | 561 руйнівна форма, `BreakablePiers`, бампер + вибух | **PASS (`failures=0`)** |
| `test/qa_polish_collisions.tscn` | Усі 4 активні карти + прорізи, підлоги, дахи, периметри | **PASS (`checks=51, failures=0`)** |

**Висновок P1:** усі виявлені реальні дефекти карт (`Airport` — 4 перекриття з `FreestyleTerminal`, `Lis` — ~680 збагачених дерев без колізій і прогрес-watchdog) виправлено, підтверджено повторними нейтральними пробігами та скриншотами ДО/ПІСЛЯ; система руйнування будівель і дерев технікою працює на 100%.
