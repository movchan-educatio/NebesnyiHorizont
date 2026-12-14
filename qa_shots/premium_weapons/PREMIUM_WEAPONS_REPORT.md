# Преміум-моделі зброї — фотофіксація та статус QA

Дата: 14.12.2026 · Гілка: `feature/opencode-work` (commits `7e685d9`, `05cb32f`)

## Нові моделі (заміна CC0-підходу)

| Підвіс | Модель | Джерело |
|---|---|---|
| Дробовик | `Assets/Models/Weapons/weapon_shotgun.glb` | `blunderbuss_lod0.glb` |
| Кулемет | `Assets/Models/Weapons/weapon_mg.glb` | `rotary_mg_lod0.glb` |
| Гранатомёт 40 мм | `Assets/Models/Weapons/weapon_launcher.glb` | `grenade_launcher_lod0.glb` |
| Ракета | `Assets/Models/Weapons/weapon_rocket.glb` | `rocket_rail_lod0.glb` |

Стара зброя (`weapon_gl40.glb`, `tex_*.png`) видалена. Додано 4-й підвіс `rocket`
у `combat/drone_weapons.gd` + поведінка в `combat/drone_weapon_controller.gd`.

## Скріншоти

### У грі (FPV, з HUD)
- `01_fpv_shotgun.png` — дробовик 12G
- `02_fpv_mg.png` — кулемет 7.62
- `03_fpv_launcher.png` — гранатомёт 40MM (HUD: «ГРАНАТОМЕТ 40MM 4/4»)
- `04_fpv_rocket.png` — ракета

### У меню / ангарі (турнат + п'єдестал)
- `05_hangar_shotgun.png`
- `06_hangar_mg.png`
- `07_hangar_launcher.png` — після виправлення нахилу
- `08_hangar_rocket.png`

## Виправлення гармати (відгук користувача)

1. **Нахил**: преміум-модель гранатомёту авторськи зігнута донизу (muzzle-offset
   `(0, −0.205, −0.179)`, тобто ~49° вниз). Додано `mount_pitch: 34°` +
   `mount_lift: 0.012` у специфікаціях (`combat/drone_weapons.gd`) та
   pod-local корекцію в `autoloads/DroneCatalog.gd` (і для 3-ї особи, і для FPV).
2. **Провалювання під платформу**: при зміні підвісу в ангарі модель не
   перепримірялася. Додано `_refit_hangar_model()` у
   `GUI/mobile/MobileMenu.gd` після кожної заміни підвісу.
3. **AppStore-аудит 32 комбінацій**: `fpv_scale` 0.27 → 0.268 (ліміт аудиту
   `<= 0.27` і плаваюча точка). Аудит тепер 77/77.