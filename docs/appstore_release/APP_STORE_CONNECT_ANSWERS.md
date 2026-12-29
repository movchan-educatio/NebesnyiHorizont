# Чернетки відповідей для App Store Connect — Sky Horizon (v1.20.0 · Build 20)

> **Важливо:** Усі юридичні, вікові, податкові та приватні декларації нижче підготовлено максимально правдиво на базі фактичного коду й контенту проєкту. **Остаточне підтвердження й подання в App Store Connect виконує власник акаунта.**

---

## 1. Віковий рейтинг (Age Rating Questionnaire)

**Принцип:** відповідати 100% правдиво з урахуванням УСІХ режимів гри (включно з 20 тактичними місіями, 13 спецопераціями, піхотою, бронетехнікою, вибухами, скиданням боєприпасів і перехопленням цілей), нічого не приховуючи.

| Питання анкети Apple | Рекомендована правдива відповідь | Обґрунтування за фактичним контентом гри |
|---|---|---|
| **Cartoon or Fantasy Violence** | None *(або Infrequent/Mild — якщо оцінювати стилізовані ефекти; краще чесно вказати у Realistic Violence нижче)* | Контент — реалістичний/тактичний симулятор БПЛА, а не мультяшне насильство |
| **Realistic Violence** | **Frequent / Intense** *(або Infrequent / Mild — залежно від оцінки реалістичності; для уникнення затримки модерації з 20 бойовими місіями та 13 спецопераціями проти техніки й піхоти чесніше обрати **Frequent/Intense** або мінімум **Infrequent/Mild** з увагою до відсутності крові/розчленування)* | У бойових місіях (TAC-01..20) і спецопераціях (OP-01..13) гравець уражає ворожу бронетехніку, вертольоти, дрони й піхоту за допомогою БЧ, скидів і навісних модулів. **Крові, розчленування, тортур і графічного насильства немає** (піхота падає при ураженні, техніка горить). |
| **Prolonged Graphic or Sadistic Realistic Violence** | **None** | Немає крові, розчленування чи графічних сцен |
| **Profanity or Crude Humor** | **None** | Нецензурної лексики немає в жодній локалізації |
| **Mature / Suggestive Themes** | **None** | Немає |
| **Horror / Fear Themes** | **None** | Немає |
| **Medical / Treatment Information** | **None** | Немає |
| **Alcohol, Tobacco, or Drug Use or References** | **None** | Немає |
| **Simulated Gambling** | **None** | Немає рулеток, лутбоксів чи ставок; єдина IAP — пряма постійна покупка Full Version |
| **Sexual Content and Nudity / Graphic Sexual Content** | **None** | Немає |
| **Unrestricted Web Access** | **No** | У грі немає вбудованого браузера для довільного веб-серфінгу |
| **Gambling and Contests (real money)** | **No** | Немає |
| **Guns or Other Weapons / Military themes** *(нові уточнення Apple 2025–2026)* | **Yes (Simulated military drones / combat scenarios)** — за наявності такого пункту в актуальній формі Apple | Чесно відповідає тактичному режиму симулятора |
| **User-Generated Content / Messaging / Social** | **No** *(текстового/голосового чату немає; у LAN-кімнаті передається лише короткий позивний та 3D-позиція дрона)* | Мультиплеєр без текстового чату, без фото/відео, без публічних профілів |

**Очікуваний підсумковий рейтинг Apple:** **12+** (або **13+** / **16+** залежно від регіону та нової шкали Apple 2026: 4+, 9+, 13+, 16+, 18+). Не намагайтеся штучно занизити до 4+ чи 9+ — заниження гарантовано призведе до повернення на App Review (Guideline 1.1 / 2.3.6).

---

## 2. Конфіденційність застосунку (App Privacy / Nutrition Label)

### Аудит фактичної збірки
- **Сторонні рекламні / аналітичні SDK:** **0** (відсутні).
- **ATT (`NSUserTrackingUsageDescription`):** не потрібен, бо трекінгу немає (`NSPrivacyTracking = false`).
- **Privacy Manifest (`ios/PrivacyInfo.xcprivacy`):** автоматично копіюється та реєструється у `.app` на CI (`Verify App Store Archive Compliance` перевіряє його наявність у кожній збірці):
  - `NSPrivacyTracking = false`
  - `NSPrivacyTrackingDomains = []`
  - `NSPrivacyCollectedDataTypes = []`
  - `NSPrivacyAccessedAPITypes` (Godot 4.8 Required Reason APIs):
    1. `NSPrivacyAccessedAPICategoryFileTimestamp` → `C617.1`
    2. `NSPrivacyAccessedAPICategoryUserDefaults` → `CA92.1`
    3. `NSPrivacyAccessedAPICategorySystemBootTime` → `35F9.1`
    4. `NSPrivacyAccessedAPICategoryDiskSpace` → `E174.1`
- **Локальна мережа (`NSLocalNetworkUsageDescription`):** використовується лише для опційного ELRS Wi-Fi (`UDP 11000` + локальний HTTP до передавача) та локального Wi-Fi мультиплеєра (LAN). Дані не надсилаються розробнику.
- **Bluetooth (`NSBluetoothAlwaysUsageDescription`):** використовується лише для опційних геймпадів через Apple `GCController`. Дані не збираються.
- **StoreKit 2:** платежі обробляє Apple; розробник не має бекенду і не збирає платіжні дані.
- **GD-Sync Cloud:** `addons/GD-Sync/keys.cfg` відсутній у релізній збірці, тому мультиплеєр працює виключно у локальному Wi-Fi (LAN) режимі без підключення до зовнішніх хмарних серверів.

### Рекомендовані відповіді у формі App Privacy (App Store Connect)
- **Do you or your third-party partners collect data from this app?** → **No, we do not collect data from this app** *(за умови, що релізна збірка залишається без GD-Sync cloud API-ключів — лише LAN Wi-Fi + локальні збереження + StoreKit 2)*.
- **Примітка для власника:** якщо у майбутньому оновленні ви додасте хмарні API-ключі GD-Sync для онлайн-серверів, перед таким релізом необхідно буде оновити App Privacy (вказати Gameplay Content / User ID / IP для серверної маршрутизації GD-Sync) та `PrivacyInfo.xcprivacy`!

---

## 3. Шифрування та експортна відповідність (Export Compliance)

- У `export_presets.cfg` уже встановлено:
  ```xml
  <key>ITSAppUsesNonExemptEncryption</key>
  <false/>
  ```
- **Відповідь в App Store Connect:**
  - *Does your app use encryption?* → **Yes (only standard OS encryption / Apple StoreKit / HTTPS)** або автоматично зчитується з `ITSAppUsesNonExemptEncryption = NO` як **Exempt / Standard OS encryption only** (не потребує окремої декларації ERN / CCATS).
  - Власної криптографії або нестандартних алгоритмів шифрування в застосунку немає.

---

## 4. Права на контент (Content Rights)

- *Does your app contain, show, or access third-party content?* → **Yes** (CC0 3D props/textures, MIT Godot, BSD-2-Clause GD-Sync, CC BY 4.0 / Sonniss royalty-free audio, SIL OFL 1.1 fonts).
- *Do you have all necessary rights?* → **Yes** — повний реєстр підтверджено в `docs/appstore_release/LICENSE_REGISTRY.md`.

---

## 5. Статус продавця в ЄС (EU Digital Services Act — Trader Status)

> ⚠️ **Юридичне рішення приймає виключно власник акаунта!**

- З 17 лютого 2025 року Apple вимагає заповнити статус продавця (DSA) для поширення застосунків у країнах ЄС (оскільки в застосунку є внутрішньоігрова покупка Full Version за ~$3.99, Apple у більшості випадків розглядає розробника з комерційними IAP як **Trader** за нормами ЄС).
- Якщо власник обирає **Trader** (фізична особа-підприємець або компанія):
  - Apple відобразить у європейському App Store ім'я/назву, адресу, телефон та email продавця після верифікації документів.
- Якщо власник є приватною особою і вирішує декларувати **Non-Trader** (або тимчасово виключити країни ЄС із доступності до оформлення):
  - Зважити юридичні вимоги DSA для застосунку з платною IAP і проконсультуватися за потреби з юристом/бухгалтером.

---

## 6. Дозволи в `Info.plist` та Entitlements

| Ключ у `Info.plist` / Capabilities | Значення | Навіщо потрібен |
|---|---|---|
| `NSLocalNetworkUsageDescription` | `Connect to ExpressLRS radio controllers and local Wi-Fi multiplayer sessions.` | Опційні ELRS Wi-Fi пульти (UDP 11000) та локальна гра по Wi-Fi (LAN) |
| `NSBluetoothAlwaysUsageDescription` | `Connect to Bluetooth gamepads and RC transmitters for drone flight control.` | Опційні Bluetooth-геймпади (Xbox, PlayStation, MFi) через `GCController` |
| `GCSupportsControllerUserInteraction` | `true` | Офіційна декларація підтримки ігрових контролерів Apple |
| `GCSupportedGameControllers` | `ExtendedGamepad` | Профіль контролерів iOS |
| `NSAppTransportSecurity -> NSAllowsLocalNetworking` | `true` | Дозвіл локального HTTP-обміну з ELRS передавачем (`10.0.0.1`) без ослаблення глобального ATS |
| `ITSAppUsesNonExemptEncryption` | `false` | Експортна відповідність |
| `UIRequiresFullScreen` | `true` | Повноекранна ландшафтна орієнтація на iPhone та iPad |
| `com.apple.InAppPurchase` (Capability) | enabled (`tools/install_storekit.rb`) | Одноразова покупка StoreKit 2 (`com.nebesnyihorizont.game.full_version`) |
| Камера / Мікрофон / Фото / Геолокація / Push | **Вимкнено (не запитуються)** | Не використовуються |
