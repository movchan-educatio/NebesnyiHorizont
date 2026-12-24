# Мобільна перевірка 1.20.0 (20)

**Реліз заблоковано.** Windows, Godot 4.8 stable, Intel UHD, ізольований профіль, імітація iOS і сенсорного UI, звук через Dummy. Вимірів на Apple немає.

## P0 · Стабільність

✅ Завантаження Airport, Ruins, Lis та OilRig, повернення в меню, повторний старт і програмні події паузи та відновлення. Виправлено випадок, коли завантажувач показував незавершену сцену після тайм-ауту. Тест зупинки побудови перевірив одноразове повернення в меню та звільнення сцени.

⏳ [360 вимірів](mobile_qa_build20.csv) у трьох серіях по 30 циклів, чотири карти за цикл. Порівняння static_bytes у меню після тієї самої карти між циклами 3 і 30. Перші два цикли виключено через прогрів.

| Режим на ПК | Приріст | Висновок |
|---|---:|---|
| Vulkan Mobile | 8,54–8,70 МіБ | Перевищення порогу на 4 картах |
| D3D12 Mobile | 9,04–9,06 МіБ | Перевищення порогу на 4 картах |
| Headless | 236 КіБ | Поріг пройдено, 119 повідомлень про null material у dummy |

Початковий тест на 10 циклів показував лише 2,08–2,42 МіБ. У графічних серіях зростання триває після прогріву. У меню Vulkan стабільні 5 254 ресурси, 1 457 вузлів, 0 вузлів поза деревом, 52 таймери, 3 SubViewport, 21 кешований матеріал GLB та 8 діорам. Лічильники не виключають накопичення відкладених викликів або внутрішніх виділень рушія. Потрібен профіль виділень між однаковими поверненнями з послідовним вимкненням діорам і SubViewport у тестовому режимі. Джерело приросту не встановлено.

Піковий робочий набір процесу Windows для Vulkan становив 2,27 ГіБ, приватна пам’ять 2,61 ГіБ за секундними пробами. Це окремі метрики від static_bytes. Після прогріву завантаження Airport тривало 6,03–14,07 с, Ruins 4,89–5,34 с, Lis 6,23–10,38 с, OilRig 2,41–5,84 с. Окремо на холодному профілі повторний запуск Ruins зайняв 167,4 с. Прямий вихід із тестової сцени термінала раніше зависав. Остання перевірка з поверненням у меню завершилась штатно.

⬜ На iPhone провести [30-хвилинну перевірку](../MOBILE_ACCEPTANCE.md) з Instruments, FPS, часом кадру, пам’яттю, нагрівом, перериваннями та журналами збоїв. Локальний журнал QA_MOBILE_SESSION перевірено синтетичними подіями.

## P1–P4 · Мобільні зміни

- ✅ Спрощені старт і вибір карти, підказка першого польоту, два HUD, перемикання мов і відновлення параметрів між процесами. Розміри вікон ПК 1280×590, 1024×768 і 960×540.
- ⬜ На iPhone та iPad перевірити обидві орієнтації, Dynamic Island, контраст, поля, обрізання перекладів і зручність дотику.
- ✅ Термінал Airport отримав фасадні та внутрішні деталі, вивіску й 144 панелі MultiMesh. Перевірено 320 об’єктів декору на чотирьох картах, окремо 67 конструкцій та 144 панелі за світовими габаритами й ланцюгами опори. Відірваних елементів термінала не знайдено.
- ⬜ Точну геометрію всіх об’єктів, оклюзію і зміну кількості викликів малювання на Metal ще слід перевірити.
- ✅ Екран часу, рекорду і винагороди. Три автономні сенсорні мініігри «Орбіта», «Слалом», «Вісімка» з локальним прогресом і кольорами в окремому touch_arenas.cfg. Активних польотних карт залишається чотири.
- ✅ Винесено шість модулів UI. Зміни BigLevel обмежено показом результатів. Польотне керування, бойові функції та тактичну логіку не змінено.

## P5 · Публікація

✅ Оновлено опис, версію, локальні повідомлення та [план підписання](APPSTORE_SIGNING.md). Під час перевірки обидві опубліковані адреси privacy і support повертали HTTP 404.

⬜ Підтвердити обробку позивного й метаданих лобі в GD-Sync, локальний обмін ELRS, зберігання даних і відповіді щодо зброї та насильства. Звірити [правила Apple](https://developer.apple.com/app-store/review/guidelines/), [анкету рейтингу](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/), [App Privacy](https://developer.apple.com/app-store/app-privacy-details/) та [вимоги до подання](https://developer.apple.com/app-store/submitting/). Потрібні дійсний Team ID замість ABCDE12345, підписаний архів Xcode, скриншоти пристрою та TestFlight.

## Контроль

✅ git diff --check, Godot 4.8 ci_script_check (219 скриптів, 0 помилок), watchdog, session, картки, HUD, запис і читання налаштувань двома процесами, touch layout, арени, підпис польоту, результати, 21 перевірка меню і перемикання мов. Помилки довгих серій наведено в P0.

Локальна галерея qa_shots/mobile_review.html містить 40 кадрів із Godot, зокрема пари до і після для старту, вибору карти й трьох ракурсів термінала. Значення на екранах результатів тестові. Каталог qa_shots залишається локальним.

## Змінені файли від початку робіт

```text
GUI/mobile/ArcadeSummary.gd
GUI/mobile/FlightCaption.gd
GUI/mobile/HudPresets.gd
GUI/mobile/MobileMenu.gd
GUI/mobile/MobileNotices.gd
GUI/mobile/StartHint.gd
GUI/mobile/TouchArenas.gd
PRIVACY_POLICY.md
README.md
autoloads/Graphics.gd
autoloads/SceneLoader.gd
docs/APPSTORE_LISTING.md
docs/MOBILE_ACCEPTANCE.md
docs/ios/APPSTORE_SIGNING.md
docs/privacy.html
maps/airport_new/scripts/freestyle_terminal.gd
sceneries/BigLevel.gd
scripts/util/mobile_build_watchdog.gd
scripts/util/mobile_session_log.gd
test/qa_flight_caption.gd
test/qa_flight_caption.tscn
test/qa_mobile_arcade.gd
test/qa_mobile_arcade.tscn
test/qa_mobile_cycles.gd
test/qa_mobile_cycles.tscn
test/qa_mobile_hud_preferences.gd
test/qa_mobile_hud_shots.gd
test/qa_mobile_hud_shots.tscn
test/qa_mobile_menu_cards.gd
test/qa_mobile_menus_smoke.gd
test/qa_mobile_session.gd
test/qa_mobile_session.tscn
test/qa_mobile_start.gd
test/qa_mobile_start.tscn
test/qa_mobile_watchdog.gd
test/qa_mobile_watchdog.tscn
test/qa_touch_arenas.gd
test/qa_touch_arenas.tscn
test/qa_visual_decor.gd
test/test_language_switch.gd
tools/mobile_render_qa.ps1
docs/ios/MOBILE_QA_BUILD20.md
docs/ios/mobile_qa_build20.csv
```
