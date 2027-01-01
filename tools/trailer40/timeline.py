"""Cut list for the 40-second trailer.

Cuts sit on the kick drum of midnight_altitude.mp3 (every 0.5 s, offset 0.04).
Shot keys: at, src (frame folder), in (seconds into the clip), speed, push
(zoom per second), punch (zoom hit on the cut), shake [(time, power)], flash,
sat, no_mark.
"""

FPS = 30
# Frame of each impact in the captured clip (see hits.py).
HIT = {"tank_fpv": 64, "bmp_fpv": 60, "heli_fpv": 43, "sam_fpv": 64, "shahed_fpv": 61}
EXT_HIT = 36


def shot(at, src, first, **extra):
    return dict(at=at, src=src, **{"in": first / FPS}, **extra)


def strike(at, src, impact, **extra):
    """A combat shot that starts at `at` and hits exactly at `impact`."""
    first = HIT.get(src, EXT_HIT) - (impact - at) * FPS
    return shot(at, src, first, shake=[(impact - at, 1.0)], punch=True, **extra)


SHOTS = [
    strike(0.00, "tank_ext", 0.60, no_mark=True, zoom=1.28),
    # freestyle
    shot(2.04, "run24", 50, punch=True, flash=True),
    shot(3.54, "heroLis", 12, punch=True),
    shot(4.54, "run40", 22, punch=True),
    shot(6.04, "run34", 43, punch=True),
    shot(7.54, "run50", 6, punch=True),
    shot(8.54, "run37", 4, punch=True),
    # combat
    shot(10.04, "hand", 108, flash=True, punch=True),
    shot(11.04, "catapult", 50, punch=True),
    strike(12.04, "tank_fpv", 13.54),
    strike(14.04, "apc_ext", 14.54),
    strike(15.54, "heli_fpv", 16.54),
    strike(17.04, "mlrs_ext", 17.54),
    strike(18.04, "shahed_fpv", 19.04),
    strike(19.54, "heli_ext", 20.04),
    strike(20.54, "launcher_ext", 21.04),
    strike(21.54, "sam_fpv", 22.04),
    strike(22.54, "truck_ext", 22.54),
    strike(23.04, "bmp_fpv", 23.54),
    # workshop
    shot(24.04, "hangar", 30, flash=True, no_mark=True),
    shot(25.04, "workshop", 28, punch=True, no_mark=True),
    shot(26.54, "exploded", 2, punch=True),
    # presets
    shot(28.04, "gal_galaxy", 6, flash=True, push=0.03),
    shot(29.04, "gal_crystal", 14, punch=True, push=0.03),
    shot(30.04, "gal_abyss", 14, punch=True, push=0.03),
    shot(31.04, "gal_violet_storm", 20, punch=True, push=0.03),
    shot(32.04, "presets", 0, punch=True),
    shot(34.04, "skin_liquid_mercury", 20, punch=True),
    shot(34.54, "skin_aurora_opal", 20, punch=True),
    # finale
    shot(35.04, "heroOilRig", 0, flash=True, push=0.03),
]


def title(at, to, lines, **extra):
    return dict(at=at, to=to, lines=lines, **extra)


def header(at, to, first, second, **extra):
    return title(at, to, [[(first, False)], [(second, True)]], size=124, **extra)


def caption(at, to, name, prefix="", size=46, y=0.86):
    return title(at, to, [[(prefix, True), (name, False)]], size=size, y=y, dim=0.0)


def kill(at, to, name):
    return caption(at, to, name, "ЗНИЩЕНО: ", y=0.84)


TITLES = [
    title(0.66, 2.04, [[("НЕБЕСНИЙ", False)], [("ГОРИЗОНТ", True)]], size=132,
          sub="FPV-СИМУЛЯТОР ДЛЯ iPhone", y=0.28, dim=0.18),
    title(2.10, 3.54, [[("ФРІ", False), ("СТАЙЛ", True)]], size=120, y=0.76, dim=0.06),
    header(10.04, 11.90, "БОЙОВІ", "МІСІЇ", y=0.24, dim=0.08),
    kill(14.58, 15.50, "БТР-8"),
    kill(17.56, 18.04, "РСЗВ"),
    kill(20.06, 20.54, "ГЕЛІКОПТЕР"),
    kill(21.06, 21.54, "ПУСКОВА УСТАНОВКА"),
    kill(22.56, 23.04, "ВАНТАЖІВКА"),
    header(24.04, 25.10, "МАЙСТЕРНЯ", "ДРОНІВ", dim=0.42),
    title(26.66, 28.00, [[("ДО ОСТАННЬОГО ", False), ("ГВИНТИКА", True)]], size=62, y=0.88, dim=0.0),
    title(28.08, 29.90, [[("ТВІЙ ", False), ("СТИЛЬ", True)]], size=84, y=0.12, dim=0.0),
    caption(28.08, 29.04, "GALAXY"),
    caption(29.08, 30.04, "CRYSTAL"),
    caption(30.08, 31.04, "ABYSS"),
    caption(31.08, 32.04, "VIOLET STORM"),
    caption(32.04, 32.54, "UKRAINE"),
    caption(32.54, 33.04, "CYBERPUNK"),
    caption(33.04, 33.54, "RACING RED"),
    caption(33.54, 34.04, "ROYAL GOLD"),
    caption(34.04, 34.54, "РІДКА РТУТЬ"),
    caption(34.54, 35.04, "ПОЛЯРНЕ СЯЙВО"),
    title(35.10, 36.58, [[("ЗЛІТАЙ.", True)]], size=140,
          sub="НЕБЕСНИЙ ГОРИЗОНТ · iPhone", y=0.77, dim=0.08),
]


def sound(name, at, gain, **extra):
    return dict(file=f"SFX/{name}.wav", at=at, gain=gain, **extra)


def boom(at, heavy=False, duck=0.35):
    name = "explosion_heavy" if heavy else "explosion_main"
    return sound(f"Combat/{name}", at, 0.85, duck=duck)


FPV_HITS = (13.54, 16.54, 19.04, 22.04, 23.54)
EXT_HITS = (14.54, 17.54, 20.04, 21.04, 22.54)

SFX = [
    boom(0.60, heavy=True, duck=0.2),
    sound("Race/countdown_go", 2.00, 0.25),
    sound("Drone/esc_arm", 10.06, 0.5),
    sound("Weapons/weapon_rocket", 11.40, 0.45, len=0.9, fade=0.3),
    sound("Drone/mode_switch", 26.74, 0.6),
]
SFX += [boom(t, heavy=True) for t in FPV_HITS]
SFX += [boom(t) for t in EXT_HITS]
SFX += [sound("Combat/ew_static_loop", t + 0.02, 0.22, len=0.32, fade=0.1) for t in FPV_HITS]
SFX += [sound("Race/gate_pass", t, 0.35) for t in (2.74, 8.24, 9.02)]
SFX += [sound("UI/ui_click", t, 0.55) for t in (24.04, 25.44, 26.11)]
SFX += [sound("UI/ui_confirm", 28.04 + i, 0.35) for i in range(4)]
SFX += [sound("Drone/camera_switch", 32.04 + 0.5 * i, 0.4) for i in range(6)]


def motor(at, to, rate, gain=0.3, name="fpv_5in"):
    return dict(file=f"SFX/Propellers/classes/{name}.wav", at=at, to=to, gain=gain, rate=rate)


def strike_motor(at, to):
    return motor(at, to, [0.95, 1.5], 0.36, "tactical_7_10in")


LOOPS = [
    motor(0.0, 0.6, [0.9, 1.35], 0.4),
    motor(2.04, 3.54, [0.9, 1.15, 1.0]),
    motor(3.54, 4.54, [1.0, 0.85], 0.2),
    motor(4.54, 6.04, [1.0, 1.35, 1.05]),
    motor(6.04, 7.54, [0.85, 1.4]),
    motor(7.54, 8.54, [1.15, 1.3]),
    motor(8.54, 10.04, [1.0, 1.25, 1.1]),
    strike_motor(12.04, 13.54),
    strike_motor(15.54, 16.54),
    strike_motor(18.04, 19.04),
    strike_motor(21.54, 22.04),
    strike_motor(23.04, 23.54),
    dict(file="SFX/Drone/wind_loop.wav", at=2.04, to=10.04, gain=0.18, rate=[1.0, 1.1]),
    dict(file="SFX/Combat/fire_loop.wav", at=0.62, to=2.04, gain=0.35, rate=[1.0, 1.0]),
]
