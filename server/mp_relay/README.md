# Sky Horizon — Безкоштовний WebSocket Relay-сервер

Легкий сервер для онлайн-мультиплеєра «Небесний горизонт» (iOS + PC) через `wss://`. Працює через Wi-Fi та мобільний 4G/5G без відкриття портів.

## Безкоштовний деплой на Render.com (2 хвилини)
1. Зайдіть на [render.com](https://render.com) та увійдіть через GitHub.
2. Натисніть **New + → Blueprint** (або **Web Service**), оберіть репозиторій `NebesnyiHorizont` і вкажіть Root Directory `server/mp_relay` (якщо Web Service: Build Command `npm install`, Start Command `npm start`, Plan **Free**).
3. Після деплою Render видасть адресу виду `https://sky-horizon-mp-relay.onrender.com`.
4. У грі відкрийте **ONLINE**, вставте адресу з `wss://` замість `https://`:
   `wss://sky-horizon-mp-relay.onrender.com`
5. Натисніть **ПІДКЛЮЧИТИСЯ** — і створюйте або заходьте в кімнату за 4-значним кодом.

## Локальний запуск (Wi-Fi / LAN)
```bash
cd server/mp_relay
npm install
npm start
```
У грі підключайтеся за адресою `ws://<IP-вашого-ПК>:8080`.
