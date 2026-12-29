extends RefCounted

# Keep notices available when the export excludes Markdown and plaintext files.
const SYNC_NOTICE := """
Copyright (c) 2023-present GD-Sync.
All rights reserved.

Redistribution and use in source form, with or without modification,
are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice,
   this list of conditions and the following disclaimer.

2. Neither the name of GD-Sync nor the names of its contributors may be used
   to endorse or promote products derived from this software without specific
   prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY
EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES
OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT
SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT,
INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED
TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR
BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN
ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
SUCH DAMAGE.
"""


static func content(is_en: bool) -> String:
	var legal_txt := (
		"СОЛЬНА ГРА\nНалаштування, калібрування, прогрес, оформлення та рекорди зберігаються на пристрої. Для сольної гри можна використовувати сенсорні стики офлайн.\n\n"
		+ "ПОКУПКИ НА iOS\nApple обробляє оплату повної версії. Гра перевіряє право доступу через StoreKit і не зберігає реквізити картки.\n\n"
		+ "BLUETOOTH-КОНТРОЛЕРИ\nОпційна підтримка геймпадів (Xbox, PlayStation, MFi) через системний Apple GCController. Дані Bluetooth не збираються та не передаються на сервери.\n\n"
		+ "ЛОКАЛЬНА МЕРЕЖА\nELRS Wi-Fi приймає дані керування через UDP 11000 і надсилає HTTP-запити до пульта. Збережене підключення може запускатися разом із грою.\n\n"
		+ "МЕРЕЖЕВА ГРА\nДля локальної гри по Wi-Fi (LAN) або онлайн-сесій використовується GD-Sync. При підключенні передаються позивний та вибрана модель дрона. Дані кімнати включають карту й режим гри. Уникайте персональних даних у позивному.\n\n"
		+ "АВТОРИ ТА ЛІЦЕНЗІЇ\n"
	)
	if is_en:
		legal_txt = (
			"SOLO PLAY\nPreferences, calibration, progress, cosmetic choices and records are stored on this device. You can play solo offline with touch controls.\n\n"
			+ "PURCHASES ON iOS\nApple processes payments for Full Version. The game verifies access through StoreKit and does not store card details.\n\n"
			+ "BLUETOOTH CONTROLLERS\nOptional gamepad support (Xbox, PlayStation, MFi) via Apple's system GCController framework. No Bluetooth data is collected or transmitted.\n\n"
			+ "LOCAL NETWORK\nELRS Wi-Fi receives control data on UDP port 11000 and sends HTTP requests to the transmitter. A saved connection may start when the game launches.\n\n"
			+ "MULTIPLAYER\nLocal Wi-Fi (LAN) or online sessions use GD-Sync. When connected, the client shares your callsign and drone selection. Lobby data includes the map and game mode. Avoid personal details in your callsign.\n\n"
			+ "CREDITS AND LICENSES\n"
		)
	var credits := "© 2026 Sky Horizon\n"
	credits += "Tools" if is_en else "Інструменти"
	credits += "  ·  Godot Engine 4.8 (MIT), Blender, Python 3, NumPy, Pillow\n\n"
	credits += "CC0 1.0 Universal\n"
	credits += "• Poly Haven  ·  3D props, PBR textures & Kloofendal sky\n"
	credits += "• ambientCG  ·  Concrete034, Bricks075A, Metal032, RoofingTiles006\n"
	credits += "• Poly Pizza (Quaternius, CreativeTrio)  ·  CC0 3D mounts\n"
	credits += "• Binbun3D  ·  Stylized Explosion FX Vol.2\n"
	credits += "• Wikimedia Commons (CC0 / Public Domain)  ·  Helicopter & prop aircraft audio\n\n"
	credits += "CC BY 4.0 & Commercial Audio\n"
	credits += "• Wikimedia Commons (CC BY 4.0)  ·  Saab J35D Draken jet engine recording\n"
	credits += "• Sonniss GDC Game Audio Bundle  ·  Royalty-Free Commercial License\n\n"
	credits += "Fonts (SIL Open Font License 1.1)\n"
	credits += "• Unbounded, Manrope, JetBrains Mono, Noto Sans, Noto Serif, B612 Mono, Outfit\n\n"
	return legal_txt + credits + "Godot Engine  /  MIT\n" + Engine.get_license_text() + "\n\nGD-Sync  /  BSD-2-Clause\n" + SYNC_NOTICE
