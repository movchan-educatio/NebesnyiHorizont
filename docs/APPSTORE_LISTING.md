# App Store draft — Nebesnyi Horizont (1.20.0, build 20, Godot 4.8)

## 1. General App Metadata
- **Bundle Display Name (`CFBundleDisplayName`):** `NebesnyiHorizont`
- **Bundle Identifier (`CFBundleIdentifier`):** `com.nebesnyihorizont.game`
- **Marketing Version (`CFBundleShortVersionString`):** `1.20.0`
- **Build Number (`CFBundleVersion`):** `20`
- **Primary Category:** Games → Simulation / Action
- **Age rating pending.** Complete the Apple questionnaire using actual frequency and intensity of violence and weapon use across all modes.
- **Copyright:** `© 2026 Nebesnyi Horizont. All Rights Reserved.`
- **Blocked (HTTP 404) — Privacy Policy URL:** `https://movchan-educatio.github.io/NebesnyiHorizont/privacy.html` *(source file: `docs/privacy.html`, mirror: `PRIVACY_POLICY.md`)*
- **Blocked (HTTP 404) — Support URL:** `https://movchan-educatio.github.io/NebesnyiHorizont/support.html` *(or `https://github.com/movchan-educatio/NebesnyiHorizont/issues`)*
- **Marketing URL (Optional):** `https://github.com/movchan-educatio/NebesnyiHorizont`
- **Export Compliance:** `ITSAppUsesNonExemptEncryption = false` (No custom cryptography; standard Apple OS HTTPS/networking only)
- **App Privacy pending.** Verify the archive, third-party SDKs, network traffic and retention before answering. The source manifest alone cannot establish Data Not Collected.

---

## 2. Ukrainian App Store Listing (UK)

### Назва (Title)
**Небесний горизонт — Симулятор FPV**

### Підзаголовок (Subtitle, до 30 символів)
**Школа пілота та тренажер БПЛА**

### Промо-текст (Promotional Text, до 170 символів)
Опануйте пілотування FPV-дронів у режимах ACRO, HORIZON та ANGLE! Школа пілота, траси з воротами, 4 карти, тактичні місії та підключення пульта через ELRS Wi-Fi.

### Опис (Description)
**«Небесний горизонт»** — це мобільний 3D-симулятор і тренажер оператора FPV-дронів, створений для тренування моторики стіків, точного проходження перешкод і виконання тактичних вильотів на iPhone та iPad.

**Основні можливості:**
• **Школа пілота (10 модулів):** покроковий інтерактивний курс від першого запуску двигунів і зависання до слалому, прольоту крізь вікно та м'якої посадки.
• **4 карти:** Покинутий аеропорт, Індустріальні руїни, Лісовий масив та Нафтова платформа з воротами тренування та повторами.
• **Тактичні кампанії та спецоперації:** розвідка секторів, супровід колони, доставка вантажу, прорив крізь перешкоди РЕБ і перехоплення повітряних цілей.
• **Ангар із різними типами БПЛА:** легкі 5-дюймові квадрокоптери, 7–10-дюймові платформи, важкий нічний гексакоптер із системою скидання, крила розвідки та реактивний перехоплювач.
• **Реалістична фізика та FPV Rates:** точне налаштування RC Rate, Super Rate, Expo, кута нахилу FPV-камери, маси батареї, вітру та зон радіоелектронної протидії.
• **Підтримка апаратури керування (ELRS Wi-Fi та USB/Bluetooth):** вбудований приймач протоколу CRSF по Wi-Fi (UDP 11000) для підключення зовнішніх пультів керування без кабелів, а також сенсорне керування з плаваючими стіками.
• **На iOS** доступні сенсорні стики й налаштування графіки.

### Ключові слова (Keywords, до 100 символів)
`fpv,дрон,симулятор,бпла,тренажер,квадрокоптер,elrs,acro,політ,школа пілота,drone,simulator`

---

## 3. English App Store Listing (EN-US)

### App Name (Title)
**Nebesnyi Horizont — FPV Sim**

### Subtitle (up to 30 characters)
**FPV Drone Trainer & Missions**

### Promotional Text (up to 170 characters)
Master FPV drone flight in ACRO, HORIZON, and ANGLE modes! Complete Flight School, time-trial gates across 4 maps, tactical missions, and ELRS Wi-Fi radio support.

### Description
**Nebesnyi Horizont** is a 3D FPV drone flight simulator and operator trainer engineered for iPhone and iPad. Practice stick control, precision obstacle navigation, and tactical scenarios offline anywhere.

**Key Features:**
• **10-Module Flight School:** Guided interactive lessons covering arming, altitude hold, yaw control, slalom gates, precision window pass, braking, and landing.
• **4 Distinct 3D Environments:** Fly through Abandoned Airport, Industrial Ruins, Pine Forest, and Offshore Oil Rig with sequential checkpoint rings.
• **Tactical Campaign & Special Operations:** Execute reconnaissance, convoy escort, cargo delivery, electronic-warfare (EW) navigation, and aerial target interception.
• **Diverse Aircraft Fleet:** From agile 5-inch freestyle quads and 7–10-inch tactical platforms to a 6-rotor heavy night hexacopter with wind-compensated payload release, fixed-wing recon UAVs, and a jet interceptor.
• **Authentic Flight Physics & FPV Rates:** Customize RC Rate, Super Rate, Expo, camera tilt angle, battery sag, wind turbulence, and link limits.
• **ELRS Wi-Fi & Controller Support:** Built-in CRSF-over-UDP (port 11000) receiver for wireless ExpressLRS RC transmitters, alongside Bluetooth/USB gamepads and customizable dual touch sticks.
• **On iOS** use touch sticks and adjust graphics settings.

### Keywords (up to 100 characters)
`fpv,drone,simulator,uav,quadcopter,trainer,acro,elrs,flight,racing,pilot,rc,rates,wings`

---

## 4. App Review Notes (For Apple App Store Reviewer)

- **No Account / Login Required:** All modes (Flight School, Training, Campaign, Special Ops, Hangar, Settings) are immediately playable offline with on-screen Touch Controls.
- **Why Local Network Permission is Requested (`NSLocalNetworkUsageDescription`):**
  Check GD-Sync LAN and online sessions for callsign, drone preset and lobby metadata. The optional ELRS input uses local UDP port 11000 and HTTP /udpcontrol requests to the transmitter. Verify discovery, prompt timing and offline play with permission denied on a fresh installation.
- [Release checks and TestFlight script](MOBILE_ACCEPTANCE.md)
