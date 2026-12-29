# Покрокова інструкція після придбання Apple Developer Program — Sky Horizon

Ця інструкція описує точну послідовність дій, яку власник проєкту має виконати відразу після оплати членства **Apple Developer Program** ($99/рік), щоб дійти від підготовленого репозиторію до публікації в Apple App Store.

---

## Крок 1. Юридичні, банківські та податкові угоди (День 1)

1. Увійти в **App Store Connect** (`https://appstoreconnect.apple.com`) → **Business**.
2. Прийняти **Paid Apps Agreement** (обов'язково навіть для безкоштовного застосунку, оскільки є внутрішньоігрова покупка Full Version!).
3. Заповнити банківські реквізити (IBAN/SWIFT) та податкові форми (W-8BEN / місцевий податковий номер).
4. Заповнити **EU Digital Services Act (DSA) Trader Status** (див. чернетку в `docs/appstore_release/APP_STORE_CONNECT_ANSWERS.md`, розділ 5).
5. Дочекатися статусу **Active** для Paid Apps Agreement (без цього StoreKit 2 не поверне ціну `displayPrice`).

---

## Крок 2. Реєстрація Bundle ID та сертифікатів підпису

1. Відкрити **Apple Developer Portal** (`https://developer.apple.com/account`) → **Certificates, Identifiers & Profiles**:
   - **Identifiers → + → App IDs → App:**
     - Description: `Sky Horizon`
     - Bundle ID (Explicit): `com.nebesnyihorizont.game`
     - Capabilities: увімкнути **In-App Purchase** (StoreKit 2).
   - **Certificates → + → Apple Distribution:**
     - Створити CSR на Mac (або OpenSSL), завантажити сертифікат, експортувати `.p12` із надійним паролем.
   - **Profiles → + → App Store Connect:**
     - Обрати App ID `com.nebesnyihorizont.game` та щойно створений **Apple Distribution Certificate**.
     - Завантажити `.mobileprovision`.
2. Записати свій 10-символьний **Team ID** (видний у Membership Details).

---

## Крок 3. Увімкнення публічних сторінок Privacy Policy та Support URL

1. У GitHub-репозиторії `movchan-educatio/NebesnyiHorizont` відкрити **Settings → Pages**:
   - Source: **Deploy from a branch**
   - Branch: `main`, Folder: `/docs` → **Save**.
2. Перевірити у браузері без авторизації (режим інкогніто), що обидві сторінки повертають **HTTP 200** і відображають **Sky Horizon**:
   - `https://movchan-educatio.github.io/NebesnyiHorizont/privacy.html`
   - `https://movchan-educatio.github.io/NebesnyiHorizont/support.html`
3. Додати реальний email підтримки власника у `docs/privacy.html`, `docs/support.html` та `PRIVACY_POLICY.md`.

---

## Крок 4. Налаштування GitHub Secrets і Team ID у репозиторії

1. Закодувати файли підпису в Base64 (локально, **ніколи не комітити в Git!**):
   - `IOS_P12_BASE64`: Base64 від `.p12`
   - `IOS_P12_PASSWORD`: пароль до `.p12`
   - `IOS_MOBILEPROVISION_BASE64`: Base64 від `.mobileprovision`
   - `IOS_TEAM_ID`: 10-символьний Team ID
   - *(Опційно для автозавантаження в TestFlight прямо з CI)*: створити ключ у **App Store Connect → Users and Access → Integrations → App Store Connect API** (роль App Manager) і додати секрети `APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_API_KEY_BASE64`.
2. Додати всі секрети в **GitHub → Repository → Settings → Secrets and variables → Actions**.
3. Оновити в `export_presets.cfg`:
   - Замінити `application/app_store_team_id="ABCDE12345"` на реальний 10-символьний Team ID.
   - За потреби узгодити `application/short_version` (`1.0` або `1.20.0`) і `application/version` (`20` або `21`).

---

## Крок 5. Створення картки застосунку та IAP в App Store Connect

1. **Apps → + → New App:**
   - Platform: **iOS**
   - Name: `Sky Horizon` *(або `Sky Horizon — FPV Drone Sim` якщо коротке ім'я зайняте)*
   - Primary Language: Ukrainian або English (U.S.) + додати другу локалізацію
   - Bundle ID: `com.nebesnyihorizont.game`
   - SKU: `SKYHORIZON001`
2. Скопіювати готові тексти UA / EN, категорії, ключові слова, рекламний текст і Review Notes із **`docs/appstore_release/APP_STORE_METADATA.md`**.
3. Завантажити готові скріншоти з **`docs/appstore_release/screenshots/`**:
   - **iPhone 6.9″ Display (Landscape):** `2868 × 1320` (файли `iphone_6.9/*.png`)
   - **iPad 13″ Display (Landscape):** `2752 × 2064` (файли `ipad_13/*.png`)
4. **Monetization → In-App Purchases → + → Non-Consumable:**
   - Reference Name: `Sky Horizon Full Version 1.0`
   - Product ID: `com.nebesnyihorizont.game.full_version` *(має співпадати символ-у-символ із `FullVersion.gd` та `SkyStore.swift`!)*
   - Price Schedule: Base US **$3.99** (автоматичні регіональні еквіваленти Apple)
   - Localizations:
     - **uk:** Назва `Повна версія`, Опис `Усі дрони, карти, місії та стилі версії 1.0`
     - **en-US:** Display Name `Full Version`, Description `All drones, maps, missions and styles in 1.0`
   - Review Screenshot: завантажити скріншот модального вікна Full Version з реального iPhone (після Кроку 6)
   - Review Notes: скопіювати з `docs/ios/FULL_VERSION.md`.
5. Заповнити **Age Rating**, **App Privacy**, **Content Rights** та **Export Compliance** за чернетками у **`docs/appstore_release/APP_STORE_CONNECT_ANSWERS.md`** (остаточне підтвердження — власником).

---

## Крок 6. Підписана збірка CI та TestFlight

1. Зробити `git push origin main` (або запустити workflow `.github/workflows/ios.yml` вручну через `workflow_dispatch` з **порожнім** полем `phone_qa_cert`!).
2. Переконатися в логах GitHub Actions (`macos-26` + **Xcode 26+**):
   - `Signing secrets detected: building signed IPA.`
   - `StoreKit 2 sources added to SkyHorizon`
   - `App Store compliance checks PASSED` (перевірено: немає `.storekit`, немає `LocalStore.gdc`, немає `phone_qa_only.json`, є `PrivacyInfo.xcprivacy` з 4 Required Reason APIs, нова 1024×1024 RGB іконка + `AppIcon` у `.app`).
3. Завантажити підписаний `.ipa` у TestFlight (автоматично через `altool` або через Apple Transporter на Mac).

---

## Крок 7. Обов'язкове тестування на реальному iPhone та iPad перед App Review

Встановити підписану збірку через **TestFlight** і пройти весь протокол із `docs/MOBILE_ACCEPTANCE.md`:

1. **Іконка та запуск:** перевірити нову іконку Sky Horizon на домашньому екрані iPhone (Dark, Light, Tinted), відсутність чорних екранів і зависань.
2. **Офлайн (Авіарежим):** чистий запуск без інтернету, Школа пілота, Вільний політ на Руїнах, перемикання UA/EN, збереження налаштувань після перезапуску.
3. **StoreKit 2 (Sandbox / TestFlight):**
   - Чистий старт → Free-каталог (`QUAD-5`, `BUMBLE-3`, Руїни, TAC-01/02, Factory).
   - Переконатися, що **немає** жодних тестових перемикачів `TEST · FREE/FULL`.
   - Натиснути **Full Version** → перевірити реальний локалізований `displayPrice` у валюті регіону.
   - Перевірити: **Скасування (Cancel)** → **Покупка (Buy)** → миттєве відкриття всіх 16 дронів, 4 карт, 20 місій, 13 спецоперацій та 17 стилів Майстерні → **Перезапуск в авіарежимі** (доступ зберігається) → **Видалення та перевстановлення → Restore purchases** → **Ask to Buy / Refund** (у Sandbox).
4. **Дозволи iOS:**
   - Відмова від Local Network та Bluetooth не ламає сольну гру й сенсорні стіки.
   - За наявності Bluetooth-геймпада (Xbox/PS/MFi) або ELRS-пульта — перевірити спарювання й калібрування.
5. **30-хвилинний сеанс на реальному iPhone** (`docs/MOBILE_ACCEPTANCE.md`):
   - По 6 хв на Ruins, Airport, Lis, OilRig + 6 хв перемикань, згортання у фон, дзвінок/блокування екрана й перевірка відновлення аудіо.
   - Зафіксувати FPS, p95/p99, споживання RAM, нагрівання (`thermalState`) та відсутність Jetsam/крашів.
6. **iPhone з Dynamic Island + iPad:** перевірити safe area в обох ландшафтних орієнтаціях (лівий/правий поворот), читабельність UA та EN.
7. Зняти фінальний скріншот вікна покупки на реальному iPhone для In-App Purchase Review Screenshot.

---

## Крок 8. Подання на App Review

1. На сторінці версії в App Store Connect:
   - Прив'язати перевірений TestFlight build.
   - У розділі **In-App Purchases and Subscriptions** обов'язково прикріпити першу покупку `com.nebesnyihorizont.game.full_version` до цієї версії застосунку!
   - Перевірити App Review Notes та контактні дані (телефон + email для зв'язку з модератором).
2. Натиснути **Add for Review → Submit to App Review**.
3. Відстежувати статус у App Store Connect (типово 24–48 годин).
