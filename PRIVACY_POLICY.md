# Політика конфіденційності / Privacy Policy — Sky Horizon

**Статус / Status** — Проєкт / Draft
**Версія застосунку / App Version:** 1.20.0 (Build 20)

---

## Українська

**Проєкт для перевірки перед релізом.** У сольних режимах можна грати офлайн без облікового запису та пульта.

### Дані на пристрої
Гра зберігає налаштування графіки, звуку, інтерфейсу, керування й калібрування, прогрес, рекорди та вибрані оформлення. Для повторів можуть зберігатися траєкторії польотів. Якщо ви вибрали позивний, він зберігається в налаштуваннях меню.

### Покупка на iOS
Apple обробляє оплату повної версії. Гра отримує ціну й перевіряє право доступу через StoreKit. Вона не зберігає реквізити картки та не передає транзакції на сервер розробника.

### Додаткові мережеві функції
Для з’єднання з пультом через ELRS Wi-Fi гра отримує локальні пакети керування через UDP 11000 і надсилає HTTP-запити до пульта. Якщо це підключення збережене як увімкнене, гра може спробувати запустити його при наступному старті. Сенсорне керування доступне окремо.

У проєкт інтегровано GD-Sync для гри в локальній мережі або через онлайн-сервіс. Під час підключення передаються позивний і вибрана модель дрона. Дані кімнати включають карту й режим гри. Уникайте персональних даних у позивному. Перед публікацією потрібно перевірити доступність цих режимів у збірці, отримувачів даних, строки зберігання й порядок видалення.

## English

**Draft for release verification.** Solo modes allow offline play without an account or controller.

### On-device data
The game saves graphics, audio, interface, control and calibration preferences, progress, personal records and cosmetic choices. Replays may store flight paths. If you choose a callsign, it is saved in menu preferences.

### In-app purchase on iOS
Apple processes payments for the Full Version. The game uses StoreKit for pricing and entitlement verification. It does not store card details or send transactions to a developer server.

### Optional networking
ELRS Wi-Fi uses local control packets on UDP port 11000 and HTTP requests to the transmitter. If you previously enabled this connection, the game may try to start it on launch. Touch controls work independently.

The project integrates GD-Sync for local or online multiplayer. When connected, the client shares your callsign and drone selection. Lobby data includes the map and game mode. Avoid personal details in your callsign. Availability in the release build, recipients, retention periods and deletion procedures still require verification.

## Підтримка / Support
[GitHub Issues](https://github.com/movchan-educatio/NebesnyiHorizont/issues)
