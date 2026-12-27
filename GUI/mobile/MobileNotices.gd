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
		+ "ПОКУПКИ НА iOS\nApple обробляє оплату. Гра перевіряє право на повну версію через StoreKit і не зберігає реквізити картки.\n\n"
		+ "ЛОКАЛЬНА МЕРЕЖА\nELRS Wi-Fi приймає дані керування через UDP 11000 і надсилає HTTP-запити до пульта. Збережене підключення може запускатися разом із грою.\n\n"
		+ "МЕРЕЖЕВА ГРА\nДля локальної або онлайн-гри використовується GD-Sync. При підключенні передаються позивний та вибрана модель дрона. Дані кімнати включають карту й режим гри. Уникайте персональних даних у позивному.\n\n"
		+ "АВТОРИ ТА ЛІЦЕНЗІЇ\n"
	)
	if is_en:
		legal_txt = (
			"SOLO PLAY\nPreferences, calibration, progress, cosmetic choices and records are stored on this device. You can play solo offline with touch controls.\n\n"
			+ "PURCHASES ON iOS\nApple processes payments. The game checks Full Version access through StoreKit and does not store card details.\n\n"
			+ "LOCAL NETWORK\nELRS Wi-Fi receives control data on UDP port 11000 and sends HTTP requests to the transmitter. A saved connection may start when the game launches.\n\n"
			+ "MULTIPLAYER\nLocal or online sessions use GD-Sync. When connected, the client shares your callsign and drone selection. Lobby data includes the map and game mode. Avoid personal details in your callsign.\n\n"
			+ "CREDITS AND LICENSES\n"
		)
	var credits := "© 2026 Nebesnyi Horizont\n"
	credits += "Tools" if is_en else "Інструменти"
	credits += "  ·  Godot Engine 4.8, Blender, Python 3, NumPy, Pillow\n\n"
	credits += "CC0 1.0 Universal\n"
	credits += "• ambientCG  ·  Concrete034, Bricks075A, Metal032, RoofingTiles006\n"
	credits += "• Poly Haven  ·  kloofendal_sky, " + ("terrain textures" if is_en else "текстури місцевості") + "\n"
	credits += "• Binbun3D  ·  Stylized Explosion FX Vol.2\n\n"
	return legal_txt + credits + "Godot Engine  /  MIT\n" + Engine.get_license_text() + "\n\nGD-Sync\n" + SYNC_NOTICE
