# Політика конфіденційності / Privacy Policy — Sky Horizon

**Останнє оновлення / Last Updated:** 29.12.2026
**Версія застосунку / App Version:** 1.20.0 (Build 20)
**Bundle ID:** `com.nebesnyihorizont.game`

---

## Українська

**Sky Horizon** — 3D-симулятор польотів FPV-дронів для iPhone та iPad. Усі сольні режими (Школа пілота, Тренування/Фрістайл, Кампанія, Спецоперації, Майстерня дронів) працюють повністю офлайн без облікового запису, реєстрації чи зовнішнього пульта.

### 1. Дані, що зберігаються лише на пристрої
Застосунок зберігає локально у захищеному контейнері пристрою:
- налаштування графіки, звуку, мови, інтерфейсу HUD та параметрів польоту (Rates/Expo);
- профілі калібрування сенсорних стіків, Bluetooth-контролерів та ELRS Wi-Fi;
- ігровий прогрес, рекорди трас, косметичні збірки Майстерні та локальні повтори (траєкторії польоту);
- обраний позивний (callsign), якщо користувач ввів його у налаштуваннях мультиплеєра.

Ці дані не передаються розробнику й видаляються разом із застосунком.

### 2. Внутрішньоігрова покупка (StoreKit 2)
Оплата разового постійного розблокування **Full Version** (`com.nebesnyihorizont.game.full_version`) обробляється виключно Apple через системний фреймворк **StoreKit 2**. Застосунок отримує лише локалізовану ціну (`Product.displayPrice`) та перевірене право доступу (`Transaction.currentEntitlements`). Розробник не отримує й не зберігає платіжні реквізити, банківські картки або історію рахунку Apple ID.

### 3. Bluetooth-контролери (`GCController`)
Застосунок підтримує опційні Bluetooth-геймпади та контролери (Xbox, PlayStation DualSense/DualShock, MFi) через стандартний системний фреймворк Apple `GCController`. Дозвіл Bluetooth використовується виключно для прийому сигналів керування дроном; жодні Bluetooth-ідентифікатори чи телеметрія не збираються, не зберігаються на серверах і не передаються третім сторонам. Сенсорне керування повністю працездатне без підключення контролера.

### 4. Локальна мережа та пульти ExpressLRS Wi-Fi
Для бездротового підключення FPV-пультів ExpressLRS по Wi-Fi застосунок (лише коли користувач активує ELRS у налаштуваннях) приймає пакети протоколу CRSF по локальному порту `UDP 11000` та надсилає локальні HTTP-запити до передавача у тій самій Wi-Fi-мережі. Дані не виходять за межі локальної мережі.

### 5. Локальний / мережевий мультиплеєр (GD-Sync)
У застосунок інтегровано бібліотеку **GD-Sync** для локальної гри по Wi-Fi (LAN) та (за наявності серверної конфігурації) онлайн-кімнат.
- У релізній конфігурації за замовчуванням використовується **локальний Wi-Fi (LAN)** без підключення до зовнішніх хмарних серверів.
- Під час активної сесії між учасниками кімнати передаються лише обраний позивний, модель дрона, карта, режим гри та стан польоту в реальному часі.
- Не використовуйте персональні дані (ім'я, email, телефон) у позивному.

### 6. Відсутність відстеження та сторонньої реклами
- Застосунок **не містить** рекламних SDK, аналітичних трекерів, брокерів даних або крос-додаткового відстеження (`NSPrivacyTracking = false`).
- Застосунок **не збирає** персональні дані для ідентифікації користувача, контакти, геолокацію, фото, камеру або мікрофон.

### 7. Контакти та підтримка
З питань конфіденційності, видалення даних або технічної підтримки:
- Сторінка підтримки: `https://movchan-educatio.github.io/NebesnyiHorizont/support.html`
- GitHub Issues: `https://github.com/movchan-educatio/NebesnyiHorizont/issues`
- Email підтримки: *(заповнюється власником перед публікацією в App Store Connect)*

---

## English

**Sky Horizon** is a 3D FPV drone flight simulator for iPhone and iPad. All solo modes (Flight School, Free Flight / Freestyle, Tactical Campaign, Special Operations, and Drone Workshop) work completely offline without an account, sign-in, or external controller.

### 1. Data Stored Only on Your Device
The app stores the following locally inside the device's app container:
- graphics, audio, language, HUD layout, and flight rate (Rates/Expo) preferences;
- calibration profiles for touch sticks, Bluetooth controllers, and ExpressLRS Wi-Fi radios;
- game progress, course records, Workshop cosmetic builds, and local flight replays;
- optional multiplayer callsign entered by the user.

This data is never transmitted to the developer and is removed when you uninstall the app.

### 2. In-App Purchase (StoreKit 2)
Payment for the one-time permanent **Full Version** unlock (`com.nebesnyihorizont.game.full_version`) is processed exclusively by Apple via **StoreKit 2**. The app only reads localized pricing (`Product.displayPrice`) and verified entitlements (`Transaction.currentEntitlements`). The developer never receives or stores payment card details or Apple Account billing data.

### 3. Bluetooth Controllers (`GCController`)
The app supports optional Bluetooth game controllers (Xbox, PlayStation DualSense/DualShock, MFi) via Apple's standard `GCController` framework. Bluetooth access is used solely to read flight control inputs; no Bluetooth identifiers or telemetry are collected, stored remotely, or shared with third parties. On-screen touch controls remain fully functional without any controller.

### 4. Local Network & ExpressLRS Wi-Fi Transmitters
When explicitly enabled by the user for wireless ExpressLRS RC transmitters, the app listens for local CRSF packets on `UDP port 11000` and sends local HTTP requests to the transmitter on the same Wi-Fi network. No traffic leaves the local network.

### 5. Local / Network Multiplayer (GD-Sync)
The app includes **GD-Sync** for local Wi-Fi (LAN) sessions and (when cloud keys are configured) online lobbies.
- In the release build without cloud keys, multiplayer operates in **Local Wi-Fi (LAN)** mode only, without external cloud servers.
- During an active session, only your chosen callsign, selected drone preset, map, game mode, and real-time flight telemetry are shared with peers in the room.
- Please do not include personal information (real name, email, phone number) in your callsign.

### 6. No Tracking or Third-Party Advertising
- Sky Horizon contains **no** ad SDKs, third-party analytics trackers, data brokers, or cross-app tracking (`NSPrivacyTracking = false`).
- The app does **not** access contacts, location, photos, camera, or microphone.

### 7. Contact & Support
For privacy inquiries or technical support:
- Support Page: `https://movchan-educatio.github.io/NebesnyiHorizont/support.html`
- GitHub Issues: `https://github.com/movchan-educatio/NebesnyiHorizont/issues`
- Support Email: *(to be filled in by the app owner before App Store Connect submission)*
