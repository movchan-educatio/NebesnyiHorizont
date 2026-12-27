# Sky Horizon · Повна версія

Один безкоштовний застосунок для iOS і одна постійна покупка для каталогу 1.0. Поточну технічну версію експорту 1.20.0 (20) збережено. Перед поданням узгодити номер версії з записом застосунку в App Store Connect.

## Параметри для App Store Connect

| Поле | Значення |
|---|---|
| Bundle ID | `com.nebesnyihorizont.game` |
| Product ID | `com.nebesnyihorizont.game.full_version` |
| Reference Name | Sky Horizon Full Version 1.0 |
| Тип | Non-Consumable |
| Ціна застосунку | Free |
| Базова ціна покупки | США, $3.99 |
| Українська назва | Повна версія |
| Український опис | Усі дрони, карти, місії та стилі версії 1.0 |
| English display name | Full Version |
| English description | All drones, maps, missions and styles in 1.0 |

Зберігати Product ID під час оновлень. Користувач із чинним правом зберігає весь каталог 1.0. Код не перевіряє версію збірки або дату покупки. Нові платні продукти не налаштовані.

[Скріншот для перевірки англійською](full_version/review-en.png) знято у Godot, 1334 × 750. [Безкоштовний каталог](full_version/free.png), [пропозиція](full_version/offer.png), [підтвердження](full_version/active.png) і [огляд стилю](full_version/preview.png) зняті українською. Усі зображення є кадрами гри на Windows. Ціна і стан покупки тестові. Перемикач тестових сценаріїв приховано параметром `--capture-offer`. Перед поданням звірити кадр із підписаною збіркою на iPhone та вимогами Apple до [метаданих](https://developer.apple.com/help/app-store-connect/reference/in-app-purchases-and-subscriptions/in-app-purchase-information/) і [розмірів](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/).

### Review Notes · English

Sky Horizon is free to play. Tap **Full Version** in the upper right of the main menu, then tap **Unlock** to display Apple's confirmation sheet. The same offer appears when you select a locked map. The single non-consumable unlocks all available drones, maps, campaign missions, special operations and cosmetic styles in the 1.0 catalog. There are no subscriptions or individual style purchases. Use **Restore purchases** on that same screen with the original Apple Account. No game account or external controller is required. Free play includes QUAD-5, BUMBLE-3, Ruins, TAC-01, TAC-02 and Factory. Other finishes can be previewed in the workshop before purchase.

## Розподіл доступу

- У Free доступні FPV 5″ (КВАД-5, `quad5`), Freestyle 3″ (ДЖМІЛЬ-3, `freestyle_3`), Руїни, TAC-01 «Зачистка опорного сектора» й TAC-02 «Удар по бронеколоні». Навчання та вільний політ залишаються доступними на Руїнах. Нового таймера, реклами або змін графіки немає.
- Майстерня показує всі 17 стилів. У Free зберігається Factory. Платні варіанти можна оглянути, а спроба застосування, експорту дизайну, збереження збірки або тестового польоту з таким дизайном відкриває пропозицію.
- Full відкриває каталог одразу, без монет і вимоги послідовно проходити місії. Обмеження сумісності дронів та карт із режимами залишилися. Наявні записи прогресу не перетворюються на покупку.
- Правила доступу зосереджені у `autoloads/FullVersion.gd`. Windows без спеціального прапорця використовує попередню систему прогресу. Реальний магазин активний лише на iOS.

## Тест у Windows без списань

Запустити [RUN_FULL_VERSION_TEST.bat](../../RUN_FULL_VERSION_TEST.bat) з Godot 4.8 у `qa_shots/g48` або командою `godot` у PATH. Для перевірки в редакторі передати аргументи гри `-- --full-version-test`. Файл запуску ізолює APPDATA. Прапорець без ізоляції використовує звичайний профіль гри.

У меню **Повна версія** вибрати тестовий результат у верхньому списку та натиснути **Відкрити**. «Перевстановити» скидає тільки локальне право тестового клієнта. «Відновити покупки» читає тестовий обліковий запис. «Повернення» відкликає право. Щоб вийти з очікування схвалення, обрати інший результат. У тесті немає доступу до платіжних API Apple.

Автоматичний тест запускається з кореня проєкту в PowerShell. Обидва запуски мають використовувати один новий профіль.

```powershell
$godot = ".\qa_shots\g48\Godot_v4.8-stable_win64_console.exe"
$env:APPDATA = Join-Path (Get-Location) ("qa_shots/full_qa/" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $env:APPDATA | Out-Null
$env:QA_SIMULATE_IOS = "1"
& $godot --headless --audio-driver Dummy --path . test/qa_full_version.tscn -- --full-version-test
& $godot --headless --audio-driver Dummy --path . test/qa_full_version.tscn -- --full-version-test --restart
```

Для графічної перевірки задати новий профіль, `$env:FULL_SHOTS = $env:APPDATA`, замінити `--headless` на `--rendering-method mobile --rendering-driver d3d12 --resolution 1334x750`. Додаткові аргументи після `--` включають `--en`, `--capture-offer`, `--workshop`. Останній аргумент послідовно перевіряє всі стилі на 3D-моделі.

## Перемикач на тестовому iPhone

У спеціальній непідписаній IPA відкрийте **Повна версія → TEST · FULL → Продовжити**. Для повторної перевірки замків виберіть **TEST · FREE**. Режим зберігається в окремому тестовому профілі магазину. Жодна кнопка цієї збірки не викликає платіж Apple. Для тесту справжнього StoreKit потрібна стандартна збірка.

Тестовий варіант створюється вручну через `workflow_dispatch` із непорожнім `phone_qa_cert` (Base64 відкритого сертифіката PEM). Перед імпортом одноразова робоча копія на macOS отримує адаптер з `test/LocalStore.gd`. CI перевіряє маркер у пакеті, пропускає підпис, StoreKit, TestFlight та GitHub Release і на одну добу зберігає тільки зашифрований файл CMS. Приватний ключ залишайте на ПК поза Git. Звичайний push і ручний запуск з порожнім полем збирають версію зі StoreKit.

## Mac та Xcode до підключення магазину

1. Використати Godot 4.8 і шаблони iOS цієї ж версії. Експортувати Xcode-проєкт і додати вихідні файли StoreKit до цілі застосунку. Для скрипта потрібен Ruby з `xcodeproj` 1.27.0.

```sh
mkdir -p build/ios
godot --headless --path . --export-debug iOS build/ios/SkyHorizon.xcodeproj
ruby tools/install_storekit.rb build/ios/SkyHorizon.xcodeproj --local
open build/ios/SkyHorizon.xcodeproj
```

2. Перевірити в Build Phases наявність `SkyStore.swift` і `StoreBootstrap.m` у Compile Sources, StoreKit.framework у Link Binary та In-App Purchase у Signing & Capabilities. Мінімальна версія iOS 15. Замінити шаблонний Team ID для запуску на пристрої. За відсутності підпису використати сумісний симулятор, якщо його підтримує експортований шаблон Godot. Окремо перевірити на iPhone.
3. У **Product → Scheme → Edit Scheme → Run → Options → StoreKit Configuration** вибрати `SkyHorizon.storekit`. Перевірити один продукт і дві локалізації. Файл має бути посиланням проєкту поза Copy Bundle Resources. [Налаштування StoreKit Testing](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode).
4. У **Debug → StoreKit → Manage Transactions** очистити локальні тестові транзакції. Виконати сценарії з таблиці нижче, включно з Fail Transactions, Ask to Buy, схваленням і Refund. Змінити storefront і перевірити локалізовану ціну. Перед Sandbox повернути StoreKit Configuration у **None**.
5. Для будь-якого наступного експорту повторити скрипт. Для архіву запускати без `--local`. Workflow iOS робить це автоматично та перевіряє архів на тестові файли. Простого експорту з Godot без скрипта недостатньо.

Swift обмінюється з Godot командами й станом у пам’яті процесу через змінні середовища на головному потоці. Сеанс і порядковий номер зв’язують команду з відповіддю. У разі відсутності мосту з’являється повідомлення про недоступність магазину. Перевірити на Mac саме цей шлях, зміни стану після повернення з фону та відсутність помилок Swift.

Ціну надає [Product.displayPrice](https://developer.apple.com/documentation/storekit/product/displayprice). На запуску та після повернення у гру Swift читає [Transaction.currentEntitlements](https://developer.apple.com/documentation/storekit/transaction/currententitlements) незалежно від отримання ціни. Слухач оновлень обробляє підтвердження та відкликання. [AppStore.sync()](https://developer.apple.com/documentation/storekit/appstore/sync()) викликається лише вручну. На iOS немає окремого збереженого прапорця Full. Офлайн-доступ спирається на локальні транзакції StoreKit. Для першого отримання прав після перевстановлення може знадобитися мережа.

## Після оформлення членства

1. В App Store Connect власник акаунта приймає Paid Apps Agreement у Business та заповнює банківські й податкові відомості. Дочекатися статусу Active. Перевірити Bundle ID, команду та профіль підпису з In-App Purchase. [Інструкція Apple](https://developer.apple.com/help/app-store-connect/configure-in-app-purchase-settings/overview-for-configuring-in-app-purchases/).
2. Додати **один** Non-Consumable у картці цього безкоштовного застосунку. Внести параметри з таблиці, доступність, податкову категорію, знімок та Review Notes. Вибрати США і $3.99, переглянути еквіваленти Apple для регіонів і підтвердити. Не задавати вручну валюту за мовою гри. [Регіональні ціни](https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/set-a-price-for-an-in-app-purchase/).
3. Створити Sandbox Apple Account, встановити підписану development-збірку з вимкненою локальною конфігурацією. Перевірити отримання реальних метаданих та повторити таблицю у [Sandbox](https://developer.apple.com/documentation/storekit/testing-in-app-purchases-with-sandbox). Не використовувати бойовий магазин для перевірок.
4. Після погодження завантажити збірку в TestFlight і повторити перевірки на iPhone, зокрема перехід зі старої збірки на нову. Перевірити, що тестового списку й локального продукту немає. Першу покупку додати до подання разом із новою версією гри.

## Матриця перевірок

| Сценарій | Результат у Windows з тестовим магазином | Повторити з Apple |
|---|---|---|
| Чистий запуск | Free без автоматичного вікна | Порожня історія |
| Каталог | Два дрони, Руїни, TAC-01 і TAC-02, Factory | Запустити обидві місії |
| Пропозиція | Замки, склад, тестова ціна, UA та EN | Реальний displayPrice |
| Покупка | Full без перезапуску, збереження Ice | Перевірена транзакція |
| Скасування й помилка | Доступ не надано, також перевірено pending | Скасування, відмова, Ask to Buy |
| Перезапуск | Другий процес зберігає Full | Перезапуск і оновлення збірки |
| Перевстановлення | Імітація очищення локального стану, відновлення з тестового акаунта | Видалення та встановлення на iPhone |
| Офлайн | Відмова нової покупки, придбане право збережено | Авіарежим і холодний старт |
| Повторна покупка | Лише одна тестова транзакція | Повторне відкриття та інший пристрій |
| Повернення | Після імітації відкликання доступ Free | Refund через менеджер транзакцій |

### Перевірки та змінені файли

Godot 4.8 на Windows успішно перевірив 281 робочий скрипт і 21 сцену меню. Остаточний графічний запуск з Direct3D 12 та окремий процес перезапуску завершилися з кодом 0. Перевірено також формування команди мосту з Godot, відкидання застарілої відповіді та отримання рядка ціни у євро на штучних даних. Статично звірено Product ID, тип, ціну й довжину локалізацій у конфігурації Xcode.

На Intel UHD Graphics два прогони майстерні на Vulkan зависли під час виходу після успішних перевірок і збереження кадрів. Тестові процеси завершено вручну. Тому Windows-скрипт використовує Direct3D 12. У графічному журналі є повідомлення про недоступне сховище кореневих сертифікатів Windows та попередження інтерполяції діорами й камери мініатюр. Ці запуски не перевіряють реальне мережеве з’єднання з Apple.

| Частина | Файли |
|---|---|
| Право на каталог | `project.godot`, `autoloads/{FullVersion,Progress,DroneCatalog,Global}.gd` |
| Вибір і повторний запуск | `GUI/mobile/{MobileMenu,FullVersionOffer,MultiplayerLobbyModal}.gd`, `GUI/ui/MenuUI.gd`, `autoloads/MultiplayerManager.gd`, `sceneries/BigLevel.gd`, `scripts/util/mission_drone_switcher.gd` |
| Оформлення | `scripts/util/FreestylePaint.gd`, `workshop/scripts/{drone_workshop,drone_build_manager,drone_customization,workshop_presets_editor,workshop_quick_editor}.gd` |
| Apple | `scripts/store/AppleStore.gd`, `ios/store/{SkyStore.swift,StoreBootstrap.m,SkyHorizon.storekit}`, `tools/install_storekit.rb`, `export_presets.cfg`, `.github/workflows/ios.yml` |
| Перевірки | `test/LocalStore.gd`, `test/qa_full_version.gd`, `test/qa_full_version.tscn`, `RUN_FULL_VERSION_TEST.bat` |
| Інформація для користувача й релізу | `GUI/mobile/MobileNotices.gd`, `PRIVACY_POLICY.md`, цей документ і `docs/ios/full_version/` |

Жоден рядок у колонці Apple ще не підтверджено. Середовище Windows не має Xcode. Налаштування магазину, підпис, завантаження, платежі та публікація не виконувалися.
