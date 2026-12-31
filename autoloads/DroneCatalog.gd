## Drone catalogue: a set of ready-made quads (racer, freestyle, cinematic,
## long-range, micro, combat bomber). Picking one changes the real flight model
## (mass, motors, propellers, rates) and the payload capacity.
##
## The 3D models in res://Assets/Drones/ua_norm/ were normalised in Blender:
## real-world scale, nose along -Z (Godot forward), origin at the visual centre
## and textures capped at 2K. Because of that they skip the runtime auto-fit.
extends Node

const FreestylePaint := preload("res://scripts/util/FreestylePaint.gd")
const DroneCustomizationScript := preload("res://workshop/scripts/drone_customization.gd")

const DronePropellerSystem = preload("res://scripts/util/DronePropellerSystem.gd")
const DroneAssemblyBuilderScript = preload("res://scripts/util/DroneAssemblyBuilder.gd")
const GlbMaterialUtilsScript = preload("res://scripts/util/glb_material_utils.gd")
const DroneWeaponsScript = preload("res://combat/drone_weapons.gd")

signal preset_changed(index: int)

var custom_presets: Dictionary = {}

## Switching drones used to spend 100-800 ms in ResourceLoader.load() on every
## press because the PackedScene was only a temporary local reference and its
## cache entry was dropped when the preview instance was freed.  Keep the
## PackedScenes alive and prefetch them on a worker thread so a switch is an
## instantiate() (about 2 ms) instead of a synchronous GLB/scene parse.
var _model_scene_cache: Dictionary = {}
var _model_scene_lru: Array[String] = []
var _model_prefetch_queue: Array[int] = []
var _model_prefetch_active := ""
var _model_prefetch_failed: Dictionary = {}

static var _grim7_split_cache: Dictionary = {}
static var _grim7m_split_cache: Dictionary = {}
static var _carbon_checker_tex: Texture2D = null
static var _model_mat_caches: Dictionary = {} # source_glb -> {pbr: {}, carbon: {}, uman: {}, comp: {}}


static func _get_model_mat_bucket(source_glb: String, subkey: String) -> Dictionary:
	var k := source_glb if not source_glb.is_empty() else "_default"
	if not _model_mat_caches.has(k):
		_model_mat_caches[k] = {"pbr": {}, "carbon": {}, "uman": {}, "comp": {}}
	return (_model_mat_caches[k] as Dictionary)[subkey] as Dictionary


const PRESETS := [
	{
		"id": "grim7",
		"parts_profile": 5,
		"audio_kind": 6,
		"prop_tint": Color(0.17, 0.18, 0.20),
		"motor_tint": Color(0.14, 0.15, 0.17),
		"body_prop_tint": Color(0.20, 0.20, 0.22),
		"name": "«ГРІМ-7»",
		"name_en": "GRIM-7",
		"tag": "ТАКТИЧНИЙ 8–10\"",
		"tag_en": "TACTICAL 8–10\"",
		"desc": "Важкий тактичний дрон дальньої дії",
		"desc_en": "Heavy long-range tactical quad",
		"info": "Важкий квадрокоптер дальньої дії, рама 8–10 дюймів. Потужна батарея на верхній деці та видовжене корисне навантаження з хвостовим оперенням під днищем зміщують центр мас: дрон інертний у віражах і тренує точний захід на ціль.",
		"info_en": "Heavy long-range tactical quad on an 8–10-inch frame. Top-mounted battery and weighted underbody payload shift the center of mass, creating realistic inertia in turns and precision approach training.",
		"dry": 0.90, "batt": 0.50, "kv": 1350, "torque": 2800.0, "rpm": 23000.0,
		"prop_d": 8.0, "prop_p": 4.5, "blades": 3, "rate": 600, "motor_size": 2808,
		"payload": 3, "payload_mass": 1.30, "combat": true, "has_drop": false,
		"kamikaze": true,
		"twr": 3.5,
		"battery_chemistry": 1, "battery_mah": 5000.0,
		"battery_resistance": 0.032, "battery_max_current": 90.0,
		"cog_offset": Vector3(0.0, -0.055, -0.015),
		"dimensions": Vector3(0.36, 0.14, 0.36),
		"drag_area": Vector3(0.032, 0.035, 0.020),
		"model": "res://Assets/Drones/ua_norm/grim7.glb",
		"model_size": 0.391, "model_fit": false,
		"fpv_quad_ufds": true, "fpv_show_airframe": true, "fpv_cam_near": 0.015,
		"fpv_cam_pos": Vector3(-0.0145, 0.044, -0.090), "fpv_cam_pitch": -10.0,
		"fpv_fov": 100.0,
		"fpv_warhead_offset": Vector3(0.0, 0.0, -0.056),
	},
	{
		"id": "grim7m",
		"parts_profile": 6,
		"audio_kind": 7,
		"prop_tint": Color(0.17, 0.18, 0.20),
		"motor_tint": Color(0.14, 0.15, 0.17),
		"body_prop_tint": Color(0.20, 0.20, 0.22),
		"name": "«ГРІМ-7М»",
		"name_en": "GRIM-7M",
		"tag": "ТАКТИЧНИЙ + СКИД",
		"tag_en": "TACTICAL + DROP",
		"desc": "Тактичний дрон із системою скидання",
		"desc_en": "Tactical quad with a payload-release system",
		"info": "Модифікована комплектація: велика акумуляторна збірка зверху з ременем, силовід XT60, виносна антена VTX та нижня захисна дуга-лижа. Обладнаний системою скидання тренувального вантажу під рамою.",
		"info_en": "Upgraded long-range configuration with a top-strapped battery pack, XT60 lead, elevated VTX antenna, and lower skid guard. Equipped with an underframe payload-release mechanism.",
		"dry": 0.88, "batt": 0.48, "kv": 1400, "torque": 2600.0, "rpm": 20500.0,
		"prop_d": 8.0, "prop_p": 4.3, "blades": 3, "rate": 620, "motor_size": 2808,
		"payload": 4, "payload_mass": 0.80, "combat": true, "has_drop": true,
		"drop_name": "2x Скид-М (800г)",
		"drop_name_en": "2× Training Payloads (800 g)",
		"twr": 3.5,
		"battery_chemistry": 1, "battery_mah": 5000.0,
		"battery_resistance": 0.032, "battery_max_current": 90.0,
		"cog_offset": Vector3(0.0, -0.048, 0.0),
		"dimensions": Vector3(0.36, 0.14, 0.36),
		"drag_area": Vector3(0.030, 0.032, 0.018),
		"model": "res://Assets/Drones/ua_norm/grim7m.glb",
		"model_size": 0.420, "model_fit": false,
		"fpv_quad_ufds": true, "fpv_show_airframe": true, "fpv_cam_near": 0.015,
		"fpv_cam_pos": Vector3(0.0, 0.056, -0.086), "fpv_cam_pitch": 4.0,
	},
	{
		"id": "strila8",
		"parts_profile": 7,
		"audio_kind": 8,
		"prop_tint": Color(0.68, 0.19, 0.02),
		"motor_tint": Color(0.20, 0.16, 0.12),
		"body_prop_tint": Color(0.22, 0.23, 0.25),
		"name": "«СТРІЛА-8»",
		"name_en": "STRILA-8",
		"tag": "ПЕРЕХОПЛЮВАЧ 8\"",
		"tag_en": "INTERCEPTOR 8\"",
		"desc": "Важкий FPV із виносним підвісом",
		"desc_en": "Heavy tactical FPV with underbody mount",
		"info": "Важкий тактичний дрон із нижнім підвісом та переднім сенсором контакту. Під днищем — видовжене навантаження, зверху вертикально орієнтований акумулятор. Високий момент інерції по осі рискання.",
		"info_en": "Heavy tactical quad featuring an underbody payload mount, forward contact sensor loop, and upright top-mounted battery pack for high-inertia precision flying.",
		"dry": 1.00, "batt": 0.60, "kv": 1100, "torque": 4200.0, "rpm": 23500.0,
		"prop_d": 8.5, "prop_p": 4.6, "blades": 3, "rate": 580, "motor_size": 3115,
		"payload": 4, "payload_mass": 1.40, "combat": true, "has_drop": false,
		"kamikaze": true,
		"twr": 4.2,
		"battery_chemistry": 1, "battery_mah": 5000.0,
		"battery_resistance": 0.032, "battery_max_current": 90.0,
		"cog_offset": Vector3(0.0, -0.060, -0.025),
		"dimensions": Vector3(0.38, 0.15, 0.38),
		"drag_area": Vector3(0.034, 0.038, 0.022),
		"model": "res://Assets/Drones/ua_norm/strila8.glb",
		"model_size": 0.376, "model_fit": false,
		"fpv_quad_ufds": true, "fpv_show_airframe": true, "fpv_cam_near": 0.015,
		"fpv_cam_pos": Vector3(0.0, 0.048, -0.048), "fpv_cam_pitch": -8.0,
	},
	{
		"id": "quad5",
		"parts_profile": 9,
		"audio_kind": 0,
		"prop_tint": Color(0.10, 0.48, 0.24),
		"motor_tint": Color(0.10, 0.18, 0.12),
		"body_prop_tint": Color(0.20, 0.22, 0.24),
		"name": "«КВАД-5»",
		"name_en": "QUAD-5",
		"tag": "ШВИДКІСНИЙ FPV 5\"",
		"tag_en": "AGILE FPV 5\"",
		"desc": "Маневрений 5\" FPV на карбоновій X-рамі",
		"desc_en": "Agile 5\" carbon X-frame tactical FPV",
		"info": "Швидкісний 5-дюймовий FPV-дрон на посиленій карбоновій рамі. Збалансований центр ваги, верхнє розташування LiPo 6S, миттєвий відгук на стіки та тяга 6.5:1 для фрістайлу, перехоплення й тренування.",
		"info_en": "Agile 5-inch FPV quad on a reinforced carbon X-frame. Balanced center of gravity, top-mounted 6S LiPo, crisp stick response, and a 6.5:1 thrust-to-weight ratio for training and interception.",
		"dry": 0.41, "batt": 0.24, "kv": 2450, "torque": 1450.0, "rpm": 34000.0,
		"prop_d": 5.0, "prop_p": 4.5, "blades": 4, "rate": 800, "motor_size": 2207,
		"payload": 1, "payload_mass": 0.18, "combat": true, "has_drop": true,
		"kamikaze": true,
		"drop_name": "Осколково-кумулятивна БЧ (180г)",
		"drop_name_en": "Frag-HEAT warhead (180g)",
		"twr": 6.5,
		"cog_offset": Vector3(0.0, 0.008, 0.0),
		"dimensions": Vector3(0.22, 0.08, 0.22),
		"drag_area": Vector3(0.012, 0.014, 0.006),
		"model": "res://Assets/Drones/ua_norm/quad5_custom.glb",
		"model_size": 0.225, "model_fit": false, "model_yaw": PI * 0.5,
		"fpv_quad_ufds": true, "fpv_show_airframe": true, "fpv_cam_near": 0.015,
		"fpv_cam_pos": Vector3(0.0, 0.064, -0.048), "fpv_cam_pitch": -4.0,
	},
	{
		"id": "sokil_vtol",
		"parts_profile": 3,
		"audio_kind": 1,
		"prop_tint": Color(0.18, 0.25, 0.16),
		"motor_tint": Color(0.18, 0.22, 0.16),
		"body_prop_tint": Color(0.22, 0.28, 0.22),
		"name": "«СОКІЛ» VTOL",
		"name_en": "SOKIL VTOL",
		"tag": "VTOL 7\"",
		"tag_en": "VTOL 7\"",
		"desc": "Вертикальний зліт, тактичний VTOL",
		"desc_en": "Vertical-takeoff tactical VTOL tailsitter",
		"info": "Тактичний FPV-дрон на витягнутій карбоновій деці з подовженим центральним відсіком. Злітає вертикально й переходить у горизонтальний політ; батарея 6S і швидкі безщіткові мотори з реалістичним балансом навантаження.",
		"info_en": "Tactical VTOL tailsitter on an extended carbon frame with a central bay. Lifts off vertically and transitions into forward flight; powered by a 6S battery and high-RPM brushless motors.",
		"dry": 0.75, "batt": 0.40, "kv": 1300, "torque": 2200.0, "rpm": 27000.0,
		"prop_d": 7.0, "prop_p": 5.0, "blades": 2, "rate": 500, "motor_size": 2806,
		"payload": 2, "payload_mass": 0.65, "combat": true, "has_drop": false,
		"kamikaze": true,
		"twr": 3.6,
		"battery_chemistry": 1, "battery_mah": 5000.0,
		"battery_resistance": 0.030, "battery_max_current": 90.0,
		"cog_offset": Vector3(0.0, -0.040, -0.020),
		"dimensions": Vector3(0.32, 0.12, 0.38),
		"drag_area": Vector3(0.025, 0.028, 0.015),
		"model": "res://Assets/Drones/ua_norm/pisun_vtol.glb",
		"model_size": 0.450, "model_fit": false,
		"model_pitch": 0.0,
		"is_vtol": true,
		"fpv_show_airframe": true, "fpv_cam_near": 0.020,
		"fpv_cam_pos": Vector3(0.0, 0.255, 0.025), "fpv_cam_pitch": -6.0,
	},
	{
		"id": "military_fpv",
		"parts_profile": 11,
		"audio_kind": 9,
		"prop_tint": Color(0.24, 0.29, 0.20),
		"motor_tint": Color(0.16, 0.19, 0.15),
		"body_prop_tint": Color(0.22, 0.26, 0.19),
		"no_ukraine_mark": true,
		"name": "Тактичний БПЛА (Полігон / Скид)",
		"name_en": "Tactical UAV (Range / Drop)",
		"tag": "ТАКТИЧНИЙ БПЛА 8–10″",
		"tag_en": "TACTICAL UAV 8–10\"",
		"desc": "Важкий тактичний дрон із корисним навантаженням",
		"desc_en": "Heavy tactical quad with underbody payload",
		"info": "Важкий квадрокоптер 8–10 дюймів із навантаженням під днищем. Збільшена маса та інерція, центр мас зміщений вниз і вперед, помірна тягооснащеність та реалістичний аеродинамічний опір.",
		"info_en": "Heavy 8–10-inch tactical platform with an underbody payload. Increased mass and forward-shifted center of gravity provide realistic handling and approach momentum.",
		"dry": 1.4, "batt": 0.8, "kv": 1100, "torque": 5500.0, "rpm": 18000.0,
		"prop_d": 10.0, "prop_p": 5.5, "blades": 3, "rate": 550, "motor_size": 3115,
		"payload": 1, "payload_mass": 2.1, "combat": true, "has_drop": false,
		"kamikaze": true,
		"twr": 3.1,
		"battery_chemistry": 1, "battery_mah": 6000.0,
		"battery_resistance": 0.025, "battery_max_current": 90.0,
		"cog_offset": Vector3(0.0, -0.100, -0.050),
		"dimensions": Vector3(0.45, 0.18, 0.45),
		"drag_area": Vector3(0.050, 0.060, 0.035),
		"model": "res://Assets/Drones/ua_norm/tactical_uav.glb",
		"model_size": 0.450, "model_fit": false,
		"fpv_quad_ufds": true, "fpv_show_airframe": true, "fpv_cam_near": 0.015,
		"fpv_cam_pos": Vector3(0.0, 0.048, -0.048), "fpv_cam_pitch": -8.0,
	},
	{
		"id": "baba_yaga",
		"parts_profile": 12,
		"audio_kind": 5,
		"prop_tint": Color(0.10, 0.12, 0.09),
		"motor_tint": Color(0.12, 0.14, 0.11),
		"no_ukraine_mark": true,
		"name": "«АТЛАНТ-6»",
		"name_en": "ATLAS-6",
		"tag": "ВАЖКИЙ ГЕКСАКОПТЕР 6×",
		"tag_en": "HEAVY HEX 6×",
		"desc": "Нічний важкий БПЛА: 6 моторів, 20 кг, супутниковий зв'язок",
		"desc_en": "Heavy night hexacopter: 6 motors, 20 kg, satellite relay",
		"info": "Важка шестимоторна платформа нічних тренувальних вильотів. Несе до 20 кг корисного навантаження. Два тепловізійні канали, захищені GNSS-антени та супутниковий канал зв'язку зберігають стабільну телеметрію в умовах РЕБ. З повним навантаженням летить близько 40 км/год, після скиду — до 80 км/год; приціл скидання з поправкою на вітер.",
		"info_en": "Heavy six-rotor platform for night training sorties. Carries up to 20 kg payload with dual thermal channels, protected GNSS antennas, and a protected satellite telemetry link in jamming zones. Cruises near 40 km/h loaded and up to 80 km/h after release with a wind-compensated drop sight.",
		"dry": 26.0, "batt": 12.0, "kv": 120, "torque": 12000.0, "rpm": 5600.0,
		"prop_d": 28.0, "prop_p": 8.0, "blades": 3, "rate": 260, "motor_size": 8318,
		"payload": 4, "payload_mass": 12.8, "combat": true, "has_drop": true,
		"drop_name": "4× тренувальні контейнери",
		"drop_name_en": "4× training payloads",
		"heavy_bomber": true, "fpv_show_airframe": true,
		"max_speed_loaded": 11.11, "max_speed_empty": 22.22,
		"twr": 2.65,
		"battery_chemistry": 1, "battery_mah": 30000.0,
		"battery_resistance": 0.018, "battery_max_current": 180.0,
		"cog_offset": Vector3(0.0, -0.20, 0.0),
		"dimensions": Vector3(2.80, 0.95, 1.55),
		"drag_area": Vector3(0.28, 0.58, 0.40),
		"model": "res://Assets/Drones/ua_norm/baba_yaga.glb",
		"model_size": 2.80, "model_fit": false,
		"fpv_cam_near": 0.030,
		"fpv_cam_pos": Vector3(0.0, 0.420, -0.260), "fpv_cam_pitch": 4.0,
		"bomb_cam_pos": Vector3(0.0, 0.82, 0.10), "bomb_cam_pitch": -78.0,
	},
	{
		"id": "leleka100",
		"parts_profile": 13,
		"audio_kind": 3,
		"prop_tint": Color(0.24, 0.26, 0.28),
		"motor_tint": Color(0.22, 0.23, 0.24),
		"pusher": true,
		"composite_base": true,
		"no_ukraine_mark": true,
		"name": "«АЛЬБАТРОС-100»",
		"name_en": "ALBATROSS-100",
		"tag": "РОЗВІДУВАЛЬНИЙ БПЛА 2 м",
		"tag_en": "RECON UAV 2 m",
		"desc": "Оперативно-тактичний БАК, день/ніч",
		"desc_en": "Operational tactical fixed-wing UAV, day/night",
		"info": "Оперативно-тактичний розвідувальний безпілотник: високоплан із двома хвостовими балками, штовхаючим гвинтом, гіростабілізованою денною/тепловізійною оптикою та захищеними каналами зв'язку й GNSS. Крейсерська швидкість 65–80 км/год.",
		"info_en": "Operational tactical recon UAV: high-wing twin-boom airframe with pusher prop, gyrostabilized day/thermal optics, and protected telemetry and GNSS links. Cruises at 65–80 km/h.",
		"dry": 4.6, "batt": 1.2, "kv": 380, "torque": 2200.0, "rpm": 7500.0,
		"prop_d": 14.0, "prop_p": 8.0, "blades": 2, "rate": 260, "motor_size": 2814,
		"payload": 1, "payload_mass": 1.5, "combat": true, "has_drop": false,
		"kamikaze": true, "fixed_wing": true,
		"max_speed_loaded": 18.1, "max_speed_empty": 22.2,
		"twr": 2.6,
		"battery_chemistry": 1, "battery_mah": 6000.0,
		"battery_resistance": 0.025, "battery_max_current": 80.0,
		"cog_offset": Vector3(0.0, -0.01, 0.0),
		"dimensions": Vector3(2.0, 0.55, 1.2),
		"drag_area": Vector3(0.050, 0.030, 0.035),
		"model": "res://Assets/Drones/ua_norm/leleka_100.glb",
		"model_size": 2.0, "model_fit": false,
		"fpv_show_airframe": true, "fpv_cam_near": 0.025,
		"fpv_cam_pos": Vector3(0.0, 0.255, -0.260), "fpv_cam_pitch": -5.0,
	},
	{
		"id": "furia",
		"parts_profile": 14,
		"audio_kind": 10,
		"prop_tint": Color(0.42, 0.45, 0.46),
		"motor_tint": Color(0.20, 0.21, 0.22),
		"pusher": true,
		"composite_base": true,
		"no_ukraine_mark": true,
		"name": "«КРЕЧЕТ» R1",
		"name_en": "KESTREL R1",
		"tag": "ЛІТАЮЧЕ КРИЛО 2 м",
		"tag_en": "FLYING WING 2 m",
		"desc": "Тактичне літаюче крило, 130 км/год",
		"desc_en": "Tactical flying wing, 130 km/h",
		"info": "Тактичне літаюче крило розмахом 2 м зі штовхаючим гвинтом та денною/нічною оптикою наведення. Крейсерська швидкість 65 км/год, максимальна до 130 км/год.",
		"info_en": "Tactical flying wing with a 2 m wingspan, pusher prop, and day/night guidance optics. Cruises at 65 km/h with a top speed of 130 km/h.",
		"dry": 4.2, "batt": 1.3, "kv": 420, "torque": 2000.0, "rpm": 7950.0,
		"prop_d": 13.0, "prop_p": 7.0, "blades": 2, "rate": 250, "motor_size": 2812,
		"payload": 1, "payload_mass": 1.2, "combat": true, "has_drop": false,
		"kamikaze": true, "fixed_wing": true,
		"max_speed_loaded": 18.1, "max_speed_empty": 36.1,
		"twr": 2.7,
		"battery_chemistry": 1, "battery_mah": 7000.0,
		"battery_resistance": 0.025, "battery_max_current": 85.0,
		"cog_offset": Vector3(0.0, 0.0, 0.0),
		"dimensions": Vector3(2.0, 0.35, 0.9),
		"drag_area": Vector3(0.045, 0.025, 0.030),
		"model": "res://Assets/Drones/ua_norm/furia_a1sm.glb",
		"model_size": 2.0, "model_fit": false,
		"fpv_show_airframe": true, "fpv_cam_near": 0.025,
		"fpv_cam_pos": Vector3(0.0, 0.245, -0.140), "fpv_cam_pitch": -5.0,
	},
	{
		"id": "chaklun_jet",
		"parts_profile": 15,
		"audio_kind": 4,
		"prop_tint": Color(0.10, 0.11, 0.12),
		"motor_tint": Color(0.10, 0.11, 0.12),
		"composite_base": true,
		"no_ukraine_mark": true,
		"name": "«ВИХОР JET»",
		"name_en": "VORTEX JET",
		"tag": "РЕАКТИВНИЙ ПЕРЕХОПЛЮВАЧ",
		"tag_en": "JET INTERCEPTOR",
		"desc": "320 км/год, перехоплення повітряних цілей",
		"desc_en": "320 km/h aerial target interceptor",
		"info": "Реактивний дрон-перехоплювач для повітряних цілей на тренувальному полігоні. Довжина 1,65 м, розмах 1,5 м, злітна маса 10,4 кг. Крейсерська 220 км/год, максимальна 320 км/год, політ 40–60 хвилин, стеля 6000 м, катапультний запуск.",
		"info_en": "Jet interceptor platform for high-speed aerial target training. Length 1.65 m, wingspan 1.5 m, takeoff mass 10.4 kg. Cruises at 220 km/h with a 320 km/h top speed and 6000 m ceiling.",
		"dry": 8.8, "batt": 1.6, "kv": 0, "torque": 8000.0, "rpm": 15000.0,
		"prop_d": 14.0, "prop_p": 10.0, "blades": 4, "rate": 240, "motor_size": 5010,
		"payload": 1, "payload_mass": 1.6, "combat": true, "has_drop": false,
		"kamikaze": true, "fixed_wing": true, "is_jet": true, "interceptor": true,
		"max_speed_loaded": 61.1, "max_speed_empty": 88.9,
		"twr": 3.3,
		"battery_chemistry": 1, "battery_mah": 5000.0,
		"battery_resistance": 0.022, "battery_max_current": 100.0,
		"cog_offset": Vector3(0.0, -0.02, 0.0),
		"dimensions": Vector3(1.5, 0.4, 1.65),
		"drag_area": Vector3(0.030, 0.025, 0.022),
		"model": "res://Assets/Drones/ua_norm/chaklun_jet.glb",
		"model_size": 1.65, "model_fit": false,
		"fpv_show_airframe": true, "fpv_cam_near": 0.025,
		"fpv_cam_pos": Vector3(0.0, 0.145, -0.575), "fpv_cam_pitch": -5.0,
	},
	# --- Фрістайл-дрони ТІЛЬКИ для карти Умань ---------------------------------
	# Моделі з Assets/UmanFPV (оригінальні, CC0-безпечні для App Store).
	# combat:false + uman_only:true — жодних бойових режимів і місій.
	# fpv_show_airframe:true + зсув камери назад — у польоті видно обертові гвинти.
	{
		"id": "freestyle_3", "parts_profile": 0, "audio_kind": 11,
		"prop_tint": Color(0.07, 0.09, 0.09),
		"motor_tint": Color(0.12, 0.14, 0.16),
		"body_prop_tint": Color(0.10, 0.12, 0.12),
		"name": "«ДЖМІЛЬ-3»", "name_en": "BUMBLE-3",
		"tag": "ФРІСТАЙЛ 3\" CINEWHOOP", "tag_en": "FREESTYLE 3\" CINEWHOOP",
		"desc": "Компактний 3\" cinewhoop з захисними кільцями",
		"desc_en": "Compact 3\" cinewhoop with ducted prop guards",
		"info": "Малий захищений квадрокоптер для польотів між деревами, альтанками та перешкодами. Легкий, тихий і маневрений; передні гвинти видно в камері завдяки зміщеній рамі.",
		"info_en": "Small ducted quad for threading trees, arches, and tight park lines. Light, quiet and agile; front propellers stay visible in the FPV view.",
		"dry": 0.18, "batt": 0.10, "kv": 14000, "torque": 420.0, "rpm": 42000.0,
		"prop_d": 3.0, "prop_p": 3.0, "blades": 3, "rate": 1000, "motor_size": 1104,
		"payload": 0, "payload_mass": 0.0, "combat": false, "has_drop": false,
		"kamikaze": false, "twr": 7.0,
		"battery_chemistry": 1, "battery_mah": 1300.0,
		"battery_resistance": 0.045, "battery_max_current": 60.0,
		"cog_offset": Vector3(0.0, 0.005, 0.0),
		"dimensions": Vector3(0.147, 0.06, 0.147),
		"drag_area": Vector3(0.008, 0.009, 0.005),
		"model": "res://Assets/UmanFPV/drones/Uman_Freestyle_3.glb",
		"model_size": 0.147, "model_fit": false,
		"fpv_cam_near": 0.012,
		"fpv_cam_pos": Vector3(0.0, 0.042, -0.026), "fpv_cam_pitch": 14.5,
		"fpv_quad_ufds": true, "fpv_show_airframe": true,
		"keep_native_props": true, "keep_authored_colors": true,
		"preserve_native_rotor_materials": true, "uman_only": true,
	},
	{
		"id": "freestyle_5", "parts_profile": 9, "audio_kind": 12,
		"prop_tint": Color(0.10, 0.48, 0.24),
		"motor_tint": Color(0.10, 0.18, 0.12),
		"body_prop_tint": Color(0.20, 0.22, 0.24),
		"name": "«СОКІЛ-5»", "name_en": "FALCON-5",
		"tag": "ФРІСТАЙЛ 5\"", "tag_en": "FREESTYLE 5\"",
		"desc": "Класичний 5\" freestyle, клітка камери",
		"desc_en": "Classic 5\" freestyle quad with a camera cage",
		"info": "Універсальний фрістайл-квадрокоптер із відкритими гвинтами. Оптимальний для трюків на набережній і в парку: чутливі стіки, виразний шум моторів і видимі обертові пропелери.",
		"info_en": "Versatile freestyle quad with exposed props. Ideal for tricks along the waterfront and in the park: crisp sticks, strong motor sound and clearly visible spinning propellers.",
		"dry": 0.38, "batt": 0.24, "kv": 2450, "torque": 1450.0, "rpm": 34000.0,
		"prop_d": 5.0, "prop_p": 4.5, "blades": 3, "rate": 850, "motor_size": 2207,
		"payload": 0, "payload_mass": 0.0, "combat": false, "has_drop": false,
		"kamikaze": false, "twr": 6.5,
		"battery_chemistry": 1, "battery_mah": 1500.0,
		"battery_resistance": 0.035, "battery_max_current": 100.0,
		"cog_offset": Vector3(0.0, 0.008, 0.0),
		"dimensions": Vector3(0.22, 0.09, 0.22),
		"drag_area": Vector3(0.012, 0.014, 0.006),
		"model": "res://Assets/UmanFPV/drones/Uman_Freestyle_5.glb",
		"model_size": 0.22, "model_fit": false,
		"fpv_cam_near": 0.015,
		"fpv_cam_pos": Vector3(0.0, 0.054, -0.052), "fpv_cam_pitch": 16.0,
		"fpv_quad_ufds": true, "fpv_show_airframe": true,
		"keep_native_props": true, "keep_authored_colors": true,
		"preserve_native_rotor_materials": true, "uman_only": true,
	},
	{
		"id": "freestyle_7", "parts_profile": 6, "audio_kind": 13,
		"prop_tint": Color(0.17, 0.18, 0.20),
		"motor_tint": Color(0.14, 0.15, 0.17),
		"body_prop_tint": Color(0.22, 0.24, 0.26),
		"name": "«БУРЕВІЙ-7»", "name_en": "TEMPEST-7",
		"tag": "ФРІСТАЙЛ 7\" LONG RANGE", "tag_en": "FREESTYLE 7\" LONG RANGE",
		"desc": "Розтягнутий 7\" long-range freestyle",
		"desc_en": "Stretched 7\" long-range freestyle quad",
		"info": "Далекобійний фрістайл-квад із розтягнутою рамою. Стабільний на швидкості, добре тримає траєкторію навколо фонтанів і мостів; гвинти залишаються в полі зору камери.",
		"info_en": "Long-range stretched freestyle quad. Stable at speed and precise around the fountains and bridges; propellers remain visible in the camera view.",
		"dry": 0.75, "batt": 0.40, "kv": 1750, "torque": 2400.0, "rpm": 28000.0,
		"prop_d": 7.0, "prop_p": 5.0, "blades": 3, "rate": 650, "motor_size": 2806,
		"payload": 0, "payload_mass": 0.0, "combat": false, "has_drop": false,
		"kamikaze": false, "twr": 5.0,
		"battery_chemistry": 1, "battery_mah": 3000.0,
		"battery_resistance": 0.028, "battery_max_current": 120.0,
		"cog_offset": Vector3(0.0, 0.01, 0.0),
		"dimensions": Vector3(0.31, 0.10, 0.34),
		"drag_area": Vector3(0.018, 0.020, 0.009),
		"model": "res://Assets/UmanFPV/drones/Uman_Freestyle_7.glb",
		"model_size": 0.31, "model_fit": false,
		"fpv_cam_near": 0.015,
		# Battery/chassis are hidden in FPV by apply_ufds_fpv_visibility, so
		# z=-0.052 frames both spinning 7" front props cleanly in the lower corners.
		"fpv_cam_pos": Vector3(0.0, 0.048, -0.052), "fpv_cam_pitch": 14.0,
		"fpv_quad_ufds": true, "fpv_show_airframe": true,
		"keep_native_props": true, "keep_authored_colors": true,
		"preserve_native_rotor_materials": true, "uman_only": true,
	},
	# --- Три нові керовані дрони з пакета FPV kamikaze (KT-0 / KT-3 / KT-5) ---
	# Моделі метричні, ніс -Z, upper +Y. Їхні GLB мають окремі лопаті без
	# півотів, тому native_blade_pivots:true створює півоти в рантаймі.
	{
		"id": "wraith", "parts_profile": 3, "audio_kind": 14,
		"prop_tint": Color(0.10, 0.18, 0.16),
		"motor_tint": Color(0.08, 0.10, 0.10),
		"body_prop_tint": Color(0.12, 0.16, 0.15),
		"name": "«ПРИВИД-0»", "name_en": "WRAITH-0",
		"tag": "STEALTH FLYING WING", "tag_en": "STEALTH FLYING WING",
		"desc": "Летюче крило з чотирма відкритими та двома канальними гвинтами",
		"desc_en": "Flying wing with four open props and two ducted fans",
		"info": "Стелс-планер із вирізаними в крилі каналами, чотирма відкритими пропелерами та збільшеною бойовою частиною. Добре тримає швидкість; БЧ і гвинти видно в польоті.",
		"info_en": "Low-observable flying wing with through-holes, four open propellers and an enlarged warhead. Fast and stable; warhead and spinning props stay visible in FPV.",
		"dry": 0.62, "batt": 0.32, "kv": 1900, "torque": 2100.0, "rpm": 32000.0,
		"prop_d": 5.0, "prop_p": 4.0, "blades": 3, "rate": 720, "motor_size": 2207,
		"payload": 1, "payload_mass": 0.65, "combat": true, "has_drop": false,
		"kamikaze": true, "twr": 5.2,
		"battery_chemistry": 1, "battery_mah": 3000.0,
		"battery_resistance": 0.030, "battery_max_current": 110.0,
		"cog_offset": Vector3(0.0, -0.01, -0.02),
		"dimensions": Vector3(0.51, 0.10, 0.47),
		"drag_area": Vector3(0.020, 0.012, 0.014),
		"model": "res://Assets/enemy_drones/KT0_Wraith.glb",
		"model_size": 0.51, "model_fit": false,
		"fpv_cam_near": 0.018,
		"fpv_cam_pos": Vector3(0.0, 0.068, -0.145), "fpv_cam_pitch": -7.0,
		"fpv_show_airframe": true,
		"keep_native_props": true, "native_blade_pivots": true,
		"keep_authored_colors": true,
	},
	{
		"id": "komar", "parts_profile": 0, "audio_kind": 15,
		"prop_tint": Color(0.06, 0.30, 0.36),
		"motor_tint": Color(0.10, 0.12, 0.15),
		"body_prop_tint": Color(0.16, 0.20, 0.24),
		"name": "«КОМАР-3»", "name_en": "KOMAR-3",
		"tag": "МІКРО 3\" DUCTED", "tag_en": "MICRO 3\" DUCTED",
		"desc": "Мініатюрний дрон із кільцями захисту гвинтів",
		"desc_en": "Miniature quad with ducted prop guards",
		"info": "Найменший і найвертлявіший дрон пакета. Кільця захищають гвинти, але лопаті залишаються видимими й обертаються разом із двигунами.",
		"info_en": "Smallest and most agile drone in the pack. Duct guards protect the props while the blades remain visible and spin with the motors.",
		"dry": 0.16, "batt": 0.09, "kv": 15000, "torque": 400.0, "rpm": 44000.0,
		"prop_d": 3.0, "prop_p": 3.0, "blades": 3, "rate": 1050, "motor_size": 1104,
		"payload": 1, "payload_mass": 0.18, "combat": true, "has_drop": false,
		"kamikaze": true, "twr": 7.4,
		"battery_chemistry": 1, "battery_mah": 1100.0,
		"battery_resistance": 0.048, "battery_max_current": 55.0,
		"cog_offset": Vector3(0.0, 0.004, 0.0),
		"dimensions": Vector3(0.22, 0.07, 0.22),
		"drag_area": Vector3(0.007, 0.008, 0.005),
		"model": "res://Assets/enemy_drones/KT3_Komar.glb",
		"model_size": 0.22, "model_fit": false,
		"fpv_cam_near": 0.012,
		"fpv_cam_pos": Vector3(0.0, 0.042, -0.050), "fpv_cam_pitch": -10.0,
		"fpv_warhead_offset": Vector3(0.0, 0.007, -0.078),
		"fpv_quad_ufds": true, "fpv_show_airframe": true,
		"keep_native_props": true, "native_blade_pivots": true,
		"keep_authored_colors": true,
	},
	{
		"id": "shmel", "parts_profile": 5, "audio_kind": 16,
		"prop_tint": Color(0.20, 0.05, 0.06),
		"motor_tint": Color(0.12, 0.10, 0.10),
		"body_prop_tint": Color(0.16, 0.14, 0.15),
		"name": "«ДЖМІЛЬ-5»", "name_en": "SHMEL-5",
		"tag": "ШВИДКИЙ 5\" QUAD", "tag_en": "FAST 5\" QUAD",
		"desc": "Швидкий квадрокоптер із трилопатевими гвинтами",
		"desc_en": "Fast quadcopter with three-blade propellers",
		"info": "Чорний квад із червоними акцентами, трилопатеві гвинти та компактна БЧ. Виразний звук двигунів, гвинти добре видно з камери.",
		"info_en": "Black quad with oxblood accents, three-blade props and a compact warhead. Distinct engine note and clearly visible spinning blades.",
		"dry": 0.42, "batt": 0.26, "kv": 2300, "torque": 1600.0, "rpm": 36000.0,
		"prop_d": 5.0, "prop_p": 4.3, "blades": 3, "rate": 900, "motor_size": 2207,
		"payload": 1, "payload_mass": 0.42, "combat": true, "has_drop": false,
		"kamikaze": true, "twr": 6.1,
		"battery_chemistry": 1, "battery_mah": 1800.0,
		"battery_resistance": 0.036, "battery_max_current": 105.0,
		"cog_offset": Vector3(0.0, 0.006, 0.0),
		"dimensions": Vector3(0.31, 0.09, 0.31),
		"drag_area": Vector3(0.013, 0.014, 0.007),
		"model": "res://Assets/enemy_drones/KT5_Shmel.glb",
		"model_size": 0.31, "model_fit": false,
		"fpv_cam_near": 0.015,
		"fpv_cam_pos": Vector3(0.0, 0.057, -0.073), "fpv_cam_pitch": -10.0,
		"fpv_warhead_offset": Vector3(0.0, 0.016, -0.087),
		"fpv_quad_ufds": true, "fpv_show_airframe": true,
		"keep_native_props": true, "native_blade_pivots": true,
		"keep_authored_colors": true,
	},
]


func preset(index: int) -> Dictionary:
	var idx := clampi(index, 0, PRESETS.size() - 1)
	var result: Dictionary = custom_presets[index] \
			if custom_presets.has(index) else PRESETS[idx]
	return result


## Recorded 5" motor loops are a single take.  Each airframe re-pitches and
## re-levels that take so a jet, a pusher wing or a 28" hexacopter does not
## sound like the same recorded 5" racer.  Jet/wings/USV are attenuated hard so
## the distinctive synthesised turbine/pusher layer in Drone leads cleanly.
func get_recorded_motor_profile(index: int) -> Dictionary:
	var p := preset(index)
	var kind := int(p.get("audio_kind", 0))
	match kind:
		4, 3, 10, 2:  # jet, fixed-wing pushers, USV waterjet
			return {"pitch_mult": 1.00, "gain_db": -36.0}
		5:  # heavy hexacopter bomber
			return {"pitch_mult": 0.62, "gain_db": -22.0}
		11:  # 3" micro cinewhoop
			return {"pitch_mult": 1.38, "gain_db": -5.0}
		0:  # 5" combat freestyle (baseline recording)
			return {"pitch_mult": 1.00, "gain_db": 0.0}
		12:  # 5" juicy freestyle
			return {"pitch_mult": 1.06, "gain_db": -2.0}
		6:  # GRIM-7 long range
			return {"pitch_mult": 0.86, "gain_db": -3.0}
		7:  # GRIM-7M high KV
			return {"pitch_mult": 0.91, "gain_db": -3.0}
		13:  # 7" cinematic cruiser
			return {"pitch_mult": 0.83, "gain_db": -3.0}
		8:  # STRILA-8 tri-blade
			return {"pitch_mult": 0.76, "gain_db": -5.0}
		9:  # 10" heavy military lifter
			return {"pitch_mult": 0.69, "gain_db": -5.0}
		1:  # VTOL twin-prop
			return {"pitch_mult": 0.80, "gain_db": -5.0}
		14:  # Wraith flying wing
			return {"pitch_mult": 0.74, "gain_db": -4.0}
		15:  # Komar micro whoop
			return {"pitch_mult": 1.42, "gain_db": -5.0}
		16:  # Shmel fast 5" quad
			return {"pitch_mult": 1.02, "gain_db": -3.0}
		_:
			return {"pitch_mult": 1.00, "gain_db": 0.0}


func _is_mobile_platform() -> bool:
	return OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI")


func _is_en() -> bool:
	return MenuUI.is_english()


func get_drone_name(index: int) -> String:
	var p := preset(index)
	if _is_en():
		return str(p.get("name_en", MenuUI.translate_text(str(p.get("name", "")))))
	return str(p.get("name", ""))


func get_drone_tag(index: int) -> String:
	var p := preset(index)
	if _is_en():
		return str(p.get("tag_en", MenuUI.translate_text(str(p.get("tag", "")))))
	return str(p.get("tag", ""))


func get_drone_desc(index: int) -> String:
	var p := preset(index)
	if _is_en():
		return str(p.get("desc_en", MenuUI.translate_text(str(p.get("desc", "")))))
	return str(p.get("desc", ""))


func get_drone_info(index: int) -> String:
	var p := preset(index)
	var base := str(p.get("info", p.get("desc", "")))
	if _is_en():
		return str(p.get("info_en", MenuUI.translate_text(base)))
	return base


func get_drone_drop_name(index: int) -> String:
	var p := preset(index)
	var base := str(p.get("drop_name", ""))
	if _is_en():
		return str(p.get("drop_name_en", base))
	return base


## True when the preset is a combat strike airframe.
func is_combat(index: int) -> bool:
	var p := preset(index)
	return bool(p.get("combat", false))


## Фрістайл-дрони (доступні на всіх картах виключно в режимі фрістайлу).
func is_uman(index: int) -> bool:
	var p := preset(index)
	return bool(p.get("uman_only", false))


## Повертає true для чисто фрістайлових моделей (без бойових місій і туторіалу).
func is_freestyle_only(index: int) -> bool:
	return is_uman(index)


func is_preset_available(index: int) -> bool:
	var p := preset(index)
	if bool(p.get("is_builder_custom", false)) or p.has("model_builder_config"):
		return true
	var path := _model_path(index)
	if path.is_empty():
		return true
	return ResourceLoader.exists(path)


## Display order across Main Menu, Mobile Menu, Hangar & Workshop carousel:
## Stock remodeled Freestyle 3" / 5" / 7" (10, 11, 12) come FIRST.
const MENU_DISPLAY_ORDER: Array[int] = [10, 11, 12, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 13, 14, 15]
const DEFAULT_STOCK_PRESET := 10


func menu_display_order() -> Array[int]:
	var out: Array[int] = []
	var total := count()
	for idx in MENU_DISPLAY_ORDER:
		if idx >= 0 and idx < total and not out.has(idx):
			out.append(idx)
	for i in range(total):
		if not out.has(i):
			out.append(i)
	return out


func display_position(preset_idx: int) -> int:
	var order := menu_display_order()
	var pos := order.find(preset_idx)
	return pos if pos >= 0 else clampi(preset_idx, 0, maxi(order.size() - 1, 0))


## Загальний список індексів для ангару та меню огляду на будь-якій карті.
func allowed_for_map(_map_id: String = "") -> Array[int]:
	var out: Array[int] = []
	for i in menu_display_order():
		if is_preset_available(i) and Progress.is_unlocked(Progress.drone_unlock_id(i)):
			out.append(i)
	return out


## Фільтр дронів за режимом: у фрістайлі (TRAINING) доступні всі 13,
## у бойових вильотах та туторіалі — лише 10 базових/бойових дронів.
func allowed_for_mode(mode: int) -> Array[int]:
	var out: Array[int] = []
	var freestyle := (mode == Global.PlayMode.TRAINING)
	for i in menu_display_order():
		if is_preset_available(i) and (freestyle or not is_uman(i)) \
				and Progress.is_unlocked(Progress.drone_unlock_id(i)):
			out.append(i)
	return out


## Базовий дрон за замовчуванням для карти (стокові оновлені 3"/5"/7" йдуть першими).
func first_for_map(_map_id: String) -> int:
	if count() > DEFAULT_STOCK_PRESET and is_preset_available(DEFAULT_STOCK_PRESET):
		return DEFAULT_STOCK_PRESET
	return 0


## Combat-ready payload activation: detachable stores and integrated kamikaze
## warheads share the in-flight action.
func supports_payload_actions(index: int) -> bool:
	var p := preset(index)
	return bool(p.get("combat", false)) \
			and (int(p.get("payload", 0)) > 0 or bool(p.get("has_drop", false)) \
				or bool(p.get("kamikaze", false)))


## First usable combat airframe (index 0).
func first_combat_index() -> int:
	for i in range(PRESETS.size()):
		if is_combat(i) and is_preset_available(i) and Progress.is_unlocked(Progress.drone_unlock_id(i)):
			return i
	return 0


## Preset index hosting custom modular builder assemblies ("quad5").
func custom_preset_index() -> int:
	for i in range(PRESETS.size()):
		if str(PRESETS[i].get("id", "")) == "quad5":
			return i
	return 0


func set_custom_preset(index: int, data: Dictionary) -> void:
	custom_presets[index] = data
	preset_changed.emit(index)


func _ready() -> void:
	# The in-game catalog now exposes only shipped ready-to-fly presets. Leave
	# any legacy builder JSON untouched, but do not load it into the fleet.
	var env := OS.get_environment("DRONE_PRESET").strip_edges()
	if env.is_valid_int():
		Global.drone_preset = clampi(int(env), 0, PRESETS.size() - 1)
		print("[DroneCatalog] preset override -> ", Global.drone_preset)


func _load_saved_builder_preset() -> void:
	var path := "user://custom_drone_builder.json"
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var json := JSON.new()
	if json.parse(f.get_as_text()) == OK and json.data is Dictionary:
		var cfg: Dictionary = json.data
		var ttx := DroneAssemblyBuilderScript.calculate_ttx(cfg)
		var frame: Dictionary = ttx.get("frame", {})
		var motor: Dictionary = ttx.get("motor", {})
		var prop: Dictionary = ttx.get("prop", {})
		var batt: Dictionary = ttx.get("battery", {})
		var payload: Dictionary = ttx.get("payload", {})
		var twr: float = float(ttx.get("twr", 5.0))
		var is_combat: bool = bool(ttx.get("is_combat", false))
		var has_drop: bool = bool(ttx.get("has_drop", false))
		# Custom builds must sound like their own airframe, not like the stock
		# 5" recording.  Jets/wings and hexacopters get their dedicated profile;
		# everything else is binned by prop diameter.
		var motor_count: int = int(ttx.get("motor_count", 4))
		var is_jet_custom: bool = bool(ttx.get("is_jet", false))
		var fixed_wing_custom: bool = bool(ttx.get("fixed_wing", false))
		var prop_in: float = float(prop.get("diameter_inch", 5.1))
		var audio_kind: int = 9
		if is_jet_custom:
			audio_kind = 4
		elif fixed_wing_custom:
			audio_kind = 3
		elif motor_count >= 6:
			audio_kind = 5
		elif prop_in <= 4.0:
			audio_kind = 11
		elif prop_in <= 5.8:
			audio_kind = 12
		elif prop_in <= 7.5:
			audio_kind = 13
		elif prop_in <= 9.0:
			audio_kind = 8
		
		var p: Dictionary = {
			"name": "«КАСТОМ БПЛА» [%s]" % str(frame.get("name", "5\"")),
			"name_en": "CUSTOM UAV [%s]" % str(frame.get("name_en", frame.get("name", "5\""))),
			"tag": "КОНСТРУКТОР %s\"" % str(frame.get("size_inch", 5.0)),
			"desc": "Індивідуальна збірка з модульного конструктора",
			"desc_en": "Custom modular drone assembly",
			"info": "Кастомний FPV-дрон, зібраний оператором у модульному конструкторі: Рама: %s, Мотори: %s, АКБ: %s, БЧ: %s." % [
				frame.get("name", ""), motor.get("name", ""), batt.get("name", ""), payload.get("name", "")
			],
			"info_en": "Custom FPV drone assembled from modular parts: frame %s, motors %s, battery %s, payload %s." % [
				frame.get("name_en", frame.get("name", "")), motor.get("name_en", motor.get("name", "")),
				batt.get("name_en", batt.get("name", "")), payload.get("name_en", payload.get("name", ""))
			],
			"audio_kind": audio_kind,
		"dry": float(ttx.get("dry_mass_g", 410.0)) / 1000.0,
			"batt": float(ttx.get("battery_mass_g", 180.0)) / 1000.0,
			"kv": int(motor.get("kv_rating", 2450)),
			"torque": float(motor.get("thrust_g", 1600)) * 0.9,
			"rpm": float(motor.get("kv_rating", 2450)) * float(batt.get("voltage_v", 14.8)),
			"prop_d": float(prop.get("diameter_inch", 5.1)),
			"prop_p": float(prop.get("pitch_inch", 4.6)),
			"blades": int(prop.get("blades", 3)),
			"rate": 750 if twr > 4.0 else 550,
			"motor_size": 2207 if int(motor.get("kv_rating", 2450)) > 2000 else 2807,
			"payload": 1 if is_combat else 0,
			"payload_mass": float(ttx.get("payload_mass_g", 0.0)) / 1000.0,
			"combat": is_combat,
			"has_drop": has_drop,
			"drop_name": "Уламковий заряд (340г)" if has_drop else "",
			"twr": twr,
			"cog_offset": Vector3(0.0, 0.005, 0.0),
			"dimensions": Vector3(0.25, 0.08, 0.25),
			"drag_area": Vector3(0.015, 0.018, 0.008),
			"parts_profile": 9,
			"model_builder_config": cfg,
			"is_builder_custom": true,
			"model": str(frame.get("mesh_path", "")),
			"model_size": float(frame.get("size_inch", 5.0)) * 0.045,
			"model_fit": false,
			"fpv_cam_pos": Vector3(0.0, 0.025, -0.075),
			"fpv_cam_pitch": 16.0
		}
		var slot := custom_preset_index()
		set_custom_preset(slot, p)
		print("[DroneCatalog] Loaded custom builder drone into preset ", slot)


func count() -> int:
	return PRESETS.size()


func get_workshop_config_revision() -> int:
	return DroneCustomizationScript.get_config_revision()


## Writes the preset into the quad settings (mass, rates) and saves them.
func apply(index: int, save_to_disk: bool = true) -> void:
	var p := preset(index)
	QuadSettings.dry_weight = float(p["dry"])
	QuadSettings.battery_weight = float(p["batt"])
	QuadSettings.payload_weight = float(p.get("payload_mass", 0.0))
	# A pilot-tuned rate/expo setup survives level restarts and drone changes.
	# Picking a new drone in the menu clears the flag first, so its factory
	# rates still apply there.
	if not QuadSettings.custom_rates:
		QuadSettings.rate_pitch = int(p["rate"])
		QuadSettings.rate_roll = int(p["rate"])
		QuadSettings.rate_yaw = int(p["rate"])
	Global.drone_preset = clampi(index, 0, PRESETS.size() - 1)
	Global.menu_settings["drone_preset"] = Global.drone_preset
	if save_to_disk:
		QuadSettings.save_quad_settings()
		Global.save_menu_settings()
	preset_changed.emit(Global.drone_preset)


## Applies the preset to a live drone: motors, propellers, hover thrust.
func apply_to_drone(drone: Node, index: int) -> void:
	apply(index)
	var p := preset(index)
	if drone == null or not is_instance_valid(drone):
		return
	if drone.has_method("apply_preset_physics"):
		drone.call("apply_preset_physics", p)
	# Keep the collision body in sync with the selected airframe.  Shapes are
	# usually shared resources in the scene, so duplicate before resizing to
	# avoid reshaping every drone instance at once.
	var body_col := drone.get_node_or_null("BodyCol") as CollisionShape3D
	if body_col != null:
		var dim: Vector3 = p.get("dimensions", Vector3(0.42, 0.20, 0.42))
		body_col.position.y = 0.0
		if body_col.shape is CylinderShape3D:
			var cyl := body_col.shape as CylinderShape3D
			if body_col.shape.get_reference_count() > 1:
				cyl = cyl.duplicate() as CylinderShape3D
				body_col.shape = cyl
			# Match collider footprint to the full airframe so skids/arms never sink into surfaces.
			cyl.radius = clampf(maxf(dim.x, dim.z) * 0.52, 0.16, 0.85)
			cyl.height = clampf(maxf(dim.y * 1.15, 0.18), 0.18, 0.72)
		elif body_col.shape is BoxShape3D:
			var box := body_col.shape as BoxShape3D
			if body_col.shape.get_reference_count() > 1:
				box = box.duplicate() as BoxShape3D
				body_col.shape = box
			box.size = Vector3(clampf(dim.x * 1.04, 0.30, 1.70),
					clampf(maxf(dim.y * 1.15, 0.18), 0.18, 0.72), clampf(dim.z * 1.04, 0.30, 1.70))
	# If a live FPV rig is already attached, remember its authored offset before
	# the anti-clip code starts nudging the camera away from nearby geometry.
	var fpv_cam := drone.get_node_or_null("FPVCamera") as Camera3D
	if fpv_cam != null and p.has("fpv_cam_pos"):
		fpv_cam.set_meta("desired_local_pos", fpv_cam.position)
	var motors: Array = drone.get("motors")
	if motors == null:
		return
	for motor in motors:
		if motor == null:
			continue
		motor.kv = int(p["kv"])
		motor.motor_size = int(p["motor_size"])
		motor.MAX_RPM = float(p["rpm"])
		motor.MAX_TORQUE = float(p["torque"]) / 1000.0
		motor.max_rpm_change = motor.MAX_TORQUE * motor.RPM_ACCELERATION
		# Large propellers must spool visibly slower than 5" racers.  The raw
		# torque*acceleration number made the 28" bomber reach 90% RPM in 0.03 s.
		var spool_class := str(drone.get("physics_class"))
		var target_spool := 0.07
		match spool_class:
			"micro":
				target_spool = 0.09
			"7inch":
				target_spool = 0.13
			"8inch":
				target_spool = 0.17
			"10inch":
				target_spool = 0.22
		var desired_rate := maxf(motor.MAX_RPM, 1.0) * 0.9 / target_spool
		if motor.max_rpm_change > desired_rate:
			motor.max_rpm_change = desired_rate
		var prop = motor.get("propeller")
		if prop != null:
			prop.diameter = float(p["prop_d"])
			prop.pitch = float(p["prop_p"])
			prop.num_blades = int(p["blades"])
			prop.scale = Vector3.ONE * (float(p["prop_d"]) / 5.0)
	_calibrate_propellers(drone, p)
	if drone.has_method("recalibrate_static_twr"):
		drone.call("recalibrate_static_twr")
	if drone.get("flight_controller") != null:
		drone.flight_controller.set_hover_thrust(drone.mass / 4.0 * 9.81)
	print("[DroneCatalog] applied '", p["name"], "' (mass ", drone.mass, "kg)")
	var clamped_idx := clampi(index, 0, PRESETS.size() - 1)
	if drone.get("current_preset_index") != null:
		drone.set("current_preset_index", clamped_idx)
	var attached := attach_model(drone, clamped_idx)
	if attached != null:
		attached.set_meta("preset_index", clamped_idx)
	var parent_level := drone.get_parent()
	if parent_level != null and is_instance_valid(parent_level):
		if parent_level.has_method("_sync_fpv_drone_model"):
			parent_level.call("_sync_fpv_drone_model", false, true, false)
		elif parent_level.has_method("_configure_drone_visuals_for_camera"):
			var cam = parent_level.get("camera")
			var is_fpv: bool = cam == null or String(cam.name) == "FPVCamera"
			parent_level.call("_configure_drone_visuals_for_camera", is_fpv)
	if drone.has_method("refresh_motor_audio"):
		drone.call("refresh_motor_audio")


## The blade-element model uses a fixed tip chord.  A 28" bomber prop therefore
## produced less than a third of its design thrust while a 5" racer was fine.
## Set a sane baseline chord, scale once to the catalog TWR, then refine once.
## No feedback loop: a negative intermediate would otherwise drive c_tip below
## zero and flip the thrust sign.
static func _calibrate_propellers(drone: Node, p: Dictionary) -> void:
	var motors: Array = drone.get("motors")
	if motors == null or motors.is_empty():
		return
	var target := float(p.get("twr", 0.0)) * float(drone.mass) * 9.81
	if target <= 0.0:
		return
	for motor in motors:
		if motor == null:
			continue
		var prop = motor.get("propeller")
		if prop != null:
			prop.c_tip = 0.01
	var base_total := _measure_static_thrust(motors)
	if base_total <= 0.0001:
		return
	var scale := clampf(target / base_total, 0.20, 6.0)
	for motor in motors:
		if motor == null:
			continue
		var prop = motor.get("propeller")
		if prop != null:
			prop.c_tip = clampf(0.01 * scale, 0.002, 0.12)
	var total := _measure_static_thrust(motors)
	if total > 0.0001:
		var refine := clampf(target / total, 0.5, 2.0)
		for motor in motors:
			if motor == null:
				continue
			var prop = motor.get("propeller")
			if prop != null:
				prop.c_tip = clampf(float(prop.c_tip) * refine, 0.002, 0.12)


static func _measure_static_thrust(motors: Array) -> float:
	var total := 0.0
	for motor in motors:
		if motor == null:
			continue
		var prop = motor.get("propeller")
		if prop != null:
			total += maxf(prop.static_thrust(float(motor.MAX_RPM)), 0.0)
	return total


# ------------------------------------------------------------------ 3D model
func _model_path(index: int) -> String:
	var p := preset(index)
	if bool(p.get("is_builder_custom", false)) or p.has("model_builder_config"):
		return ""
	var path := str(p.get("model", ""))
	if path.is_empty():
		return ""
	if path.ends_with(".glb"):
		var mobile_path := path.trim_suffix(".glb") + "_mobile.glb"
		if not ResourceLoader.exists(path) and ResourceLoader.exists(mobile_path):
			return mobile_path
	return path


func _disable_threaded_prefetch() -> bool:
	# Disabled globally on Godot 4.8: ResourceLoader.load_threaded_request() on
	# heavy .glb assets can deadlock against main-thread load() calls (observed
	# on desktop Forward+ tactical_uav.glb and iOS Metal). Bounded LRU caching
	# keeps repeated model switches instantaneous without background GLB locks.
	return true


func _is_strict_mobile_ram() -> bool:
	return (OS.get_name() in ["iOS", "Android"]) or OS.has_environment("QA_SIMULATE_IOS")


func _max_scene_cache_entries() -> int:
	return 4 if _is_strict_mobile_ram() else PRESETS.size()


func _touch_scene_lru(path: String) -> void:
	var idx := _model_scene_lru.find(path)
	if idx >= 0:
		_model_scene_lru.remove_at(idx)
	_model_scene_lru.append(path)


func _scene_cached(path: String):
	if path.is_empty():
		return null
	if _model_scene_cache.has(path):
		_touch_scene_lru(path)
		return _model_scene_cache[path]
	if not ResourceLoader.exists(path):
		return null
	var packed = load(path)
	if packed is PackedScene:
		_model_scene_cache[path] = packed
		_touch_scene_lru(path)
		var cap := _max_scene_cache_entries()
		if _model_scene_cache.size() > cap:
			var keep_path := _model_path(Global.drone_preset) if Global != null else ""
			var i := 0
			while _model_scene_cache.size() > cap and i < _model_scene_lru.size():
				var cand := _model_scene_lru[i]
				if cand == path or cand == keep_path:
					i += 1
					continue
				_model_scene_lru.remove_at(i)
				_model_scene_cache.erase(cand)
				_model_mat_caches.erase(cand)
		return packed
	return null


## Queue a model for background loading.  Called for the current/next/previous
## preview and, after the menu settles, for the rest of the roster.
func prefetch_model(index: int) -> void:
	if _disable_threaded_prefetch():
		return
	var path := _model_path(index)
	if path.is_empty() or _model_scene_cache.has(path) \
			or _model_prefetch_failed.has(path) or _model_prefetch_active == path \
			or _model_prefetch_queue.has(index):
		return
	_model_prefetch_queue.append(index)


func prioritize_model(index: int) -> void:
	if _disable_threaded_prefetch():
		return
	var path := _model_path(index)
	if path.is_empty() or _model_scene_cache.has(path) \
			or _model_prefetch_failed.has(path):
		return
	_model_prefetch_queue.erase(index)
	_model_prefetch_queue.push_front(index)


func is_model_ready(index: int) -> bool:
	var path := _model_path(index)
	return not path.is_empty() and _model_scene_cache.has(path)


## Advances exactly one background load.  Safe to call from _process: it never
## blocks the main thread.
func poll_model_prefetch() -> void:
	if _disable_threaded_prefetch():
		return
	if _model_prefetch_active.is_empty():
		while not _model_prefetch_queue.is_empty():
			var index: int = _model_prefetch_queue.pop_front()
			var path := _model_path(index)
			if path.is_empty() or _model_scene_cache.has(path):
				continue
			var err := ResourceLoader.load_threaded_request(path)
			if err == OK:
				_model_prefetch_active = path
				break
			_model_prefetch_failed[path] = true
		return
	var status := ResourceLoader.load_threaded_get_status(_model_prefetch_active)
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		var res = ResourceLoader.load_threaded_get(_model_prefetch_active)
		if res is PackedScene:
			_model_scene_cache[_model_prefetch_active] = res
		else:
			_model_prefetch_failed[_model_prefetch_active] = true
		_model_prefetch_active = ""
	elif status == ResourceLoader.THREAD_LOAD_FAILED \
			or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_model_prefetch_failed[_model_prefetch_active] = true
		_model_prefetch_active = ""


## Await the worker-thread load without blocking the frame.  Returns false on
## timeout/failure; the caller then falls back to the synchronous path.
func wait_for_model(index: int, timeout_ms: int = 6000) -> bool:
	var path := _model_path(index)
	if path.is_empty():
		return false
	if _model_scene_cache.has(path):
		return true
	if _disable_threaded_prefetch():
		return _scene_cached(path) != null
	prioritize_model(index)
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		poll_model_prefetch()
		if _model_scene_cache.has(path):
			return true
		if _model_prefetch_failed.has(path):
			return false
		await get_tree().process_frame
	return _model_scene_cache.has(path)


func prefetch_all_models() -> void:
	if _disable_threaded_prefetch():
		return
	for i in range(count()):
		prefetch_model(i)


func clear_model_cache() -> void:
	_model_scene_cache.clear()
	_model_scene_lru.clear()
	_model_prefetch_queue.clear()
	_model_prefetch_active = ""
	_model_prefetch_failed.clear()
	_grim7_split_cache.clear()
	_grim7m_split_cache.clear()
	_carbon_checker_tex = null
	_model_mat_caches.clear()
	DronePropellerSystem.clear_caches()
	preload("res://workshop/scripts/freestyle_display.gd").clear_caches()


func trim_model_cache(max_keep: int = 4) -> void:
	if _model_scene_cache.size() <= max_keep:
		return
	var keep_path := _model_path(Global.drone_preset) if Global != null else ""
	var i := 0
	while _model_scene_cache.size() > max_keep and i < _model_scene_lru.size():
		var cand := _model_scene_lru[i]
		if cand == keep_path:
			i += 1
			continue
		_model_scene_lru.remove_at(i)
		_model_scene_cache.erase(cand)
		_model_mat_caches.erase(cand)
	# Safety fallback if any key was inserted outside LRU tracking.
	if _model_scene_cache.size() > max_keep:
		for k in _model_scene_cache.keys():
			if _model_scene_cache.size() <= max_keep:
				break
			if str(k) == keep_path:
				continue
			_model_scene_cache.erase(k)
			_model_mat_caches.erase(str(k))
			_model_scene_lru.erase(str(k))


func flush_prefetch() -> void:
	_model_prefetch_queue.clear()
	if not _model_prefetch_active.is_empty():
		# Never call blocking load_threaded_get() on an IN_PROGRESS task — it can
		# stall the main thread indefinitely on iOS when Play is tapped.
		var st := ResourceLoader.load_threaded_get_status(_model_prefetch_active)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			var res = ResourceLoader.load_threaded_get(_model_prefetch_active)
			if res is PackedScene:
				_model_scene_cache[_model_prefetch_active] = res
		_model_prefetch_active = ""


func _exit_tree() -> void:
	if not _model_prefetch_active.is_empty():
		var st := ResourceLoader.load_threaded_get_status(_model_prefetch_active)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_get(_model_prefetch_active)
		_model_prefetch_active = ""
	clear_model_cache()


func _apply_model_finish(model: Node3D, index: int) -> void:
	if DroneCustomizationScript.suppress_auto_apply:
		return
	if not DroneCustomizationScript.apply_to_model(model, index):
		# Only fall back to legacy FreestylePaint when an explicit legacy entry exists
		# for this drone; saving any preset (including Factory) in Workshop clears it.
		var legacy_map: Variant = Global.menu_settings.get("freestyle_paint", {}) if Global != null else {}
		if legacy_map is Dictionary and (legacy_map as Dictionary).has(str(index)):
			FreestylePaint.apply(model, index)
		DroneCustomizationScript.apply_factory_optics(model, index)


func attach_model(parent: Node3D, index: int, prefer_hq: bool = false) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null
	if parent is Drone and parent.has_method("clear_dynamic_drone_models"):
		parent.call("clear_dynamic_drone_models")
	else:
		var old_models: Array[Node] = []
		for ch in parent.get_children():
			if not is_instance_valid(ch):
				continue
			if ch.name == "DroneModel" or (ch.is_in_group("drone_model") and ch.name != "_OldDroneModel"):
				old_models.append(ch)
		for old_m in old_models:
			parent.remove_child(old_m)
			old_m.queue_free()
	var p := preset(index)
	
	# Custom modular builder drone
	if bool(p.get("is_builder_custom", false)) or p.has("model_builder_config"):
		var cfg: Dictionary = p.get("model_builder_config", {})
		var custom_model := DroneAssemblyBuilderScript.build_drone_node(cfg)
		if custom_model != null:
			custom_model.name = "DroneModel"
			custom_model.add_to_group("drone_model")
			custom_model.set_meta("preset_index", index)
			custom_model.set_meta("workshop_config_rev", DroneCustomizationScript.get_config_revision())
			parent.add_child(custom_model)
			GlbMaterialUtilsScript.ensure_pbr(custom_model)
			_strip_ukraine_markings(custom_model)
			DronePropellerSystem.setup_propellers(custom_model, index,
					float(p.get("prop_d", 5.0)), int(p.get("blades", 3)))
			custom_model.set_meta("catalog_local_xf", custom_model.transform)
			_mount_active_weapon(custom_model, index)
			_apply_model_finish(custom_model, index)
			custom_model.set_meta("workshop_config_rev", DroneCustomizationScript.get_config_revision())
			print("[DroneCatalog] attached custom modular model preset=", index)
			if parent is Drone:
				if parent.has_method("set_active_drone_model"):
					parent.call("set_active_drone_model", custom_model)
				sync_body_collider_to_model(parent, custom_model, index)
			return custom_model

	var path := str(p.get("model", ""))
	if path.is_empty():
		return null
	# Always use the canonical desktop GLB when available so Workshop, Gallery,
	# Main Menu, Hangar, and Gameplay share identical mesh topology, zones, and
	# materials across all 16 airframes (mobile fallback only if primary GLB missing).
	if not ResourceLoader.exists(path):
		var mobile_fallback := path.trim_suffix(".glb") + "_mobile.glb"
		if ResourceLoader.exists(mobile_fallback):
			path = mobile_fallback
	var model: Node3D = null
	if ResourceLoader.exists(path):
		var packed = _scene_cached(path)
		if packed is PackedScene:
			model = (packed as PackedScene).instantiate() as Node3D
	if model == null:
		var real_p := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(path) or FileAccess.file_exists(real_p):
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			if doc.append_from_file(real_p, state) == OK:
				var scene_node := doc.generate_scene(state)
				if scene_node is Node3D:
					model = scene_node as Node3D
	if model == null:
		return null
	model.name = "DroneModel"
	model.set_meta("source_glb", path)
	model.add_to_group("drone_model")
	parent.add_child(model)
	# Inherited GLBs may predate the PBR library; upgrade at generation time
	# so the menu stage, hangar preview and in-game model agree.
	# New pack drones ship finished PBR pigments; the generic legacy upgrader
	# replaces their dark carbon palette with light industrial textures.
	if not bool(p.get("keep_authored_colors", false)):
		GlbMaterialUtilsScript.ensure_pbr(model)
	if index >= 10 and index <= 12 and not bool(p.get("keep_authored_colors", false)):
		apply_uman_drone_materials(model, index)
	if bool(p.get("keep_authored_colors", false)):
		apply_pack_colors(model)
	model.rotation.y = float(p.get("model_yaw", 0.0))
	model.rotation_degrees.x = float(p.get("model_pitch", 0.0))
	for v in _visuals(model):
		if v is GeometryInstance3D:
			(v as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Pre-normalised assets already carry their real-world scale and a centred
	# origin, so the runtime auto-fit is skipped for them.
	if bool(p.get("model_fit", true)):
		var target := float(p.get("model_size", 0.3))
		if target > 0.0001:
			var box := _combined_aabb(model)
			var max_dim := maxf(box.size.x, maxf(box.size.y, box.size.z))
			if max_dim > 0.0001:
				var factor := target / max_dim
				model.scale = Vector3.ONE * factor
				model.position = -(box.get_center() - parent.global_position) * factor
	# Body-space mapping used by the menu FPV tilt preview.
	model.set_meta("catalog_local_xf", model.transform)
	model.set_meta("preset_index", index)
	DronePropellerSystem.setup_propellers(model, index,
			float(p.get("prop_d", 5.0)), int(p.get("blades", 3)))
	_ensure_grim7_warhead_split(model)
	_ensure_grim7m_warhead_split(model)
	_strip_ukraine_markings(model)
	_apply_composite_detail(model, index)
	_enhance_drone_pbr_finish(model, index)
	if not parent is Drone:
		preload("res://workshop/scripts/freestyle_display.gd").prepare(model, index)
	_mount_active_weapon(model, index)
	_apply_model_finish(model, index)
	model.set_meta("workshop_config_rev", DroneCustomizationScript.get_config_revision())
	print("[DroneCatalog] model '", path.get_file(), "' preset=", index)
	if parent is Drone:
		if parent.has_method("set_active_drone_model"):
			parent.call("set_active_drone_model", model)
		sync_body_collider_to_model(parent, model, index)
	return model


## Fit the live drone BodyCol to the real visual model AABB so skids, arms and
## belly payloads stay above floors and outside walls/obstacles on contact.
func sync_body_collider_to_model(drone: Node, model: Node3D, _index: int = -1) -> void:
	if drone == null or model == null or not is_instance_valid(drone) or not is_instance_valid(model):
		return
	var body_col := drone.get_node_or_null("BodyCol") as CollisionShape3D
	if body_col == null or body_col.shape == null:
		return
	var drone_xform_inv := Transform3D.IDENTITY
	if drone is Node3D and (drone as Node3D).is_inside_tree() and model.is_inside_tree():
		drone_xform_inv = (drone as Node3D).global_transform.affine_inverse()
	var box := AABB()
	var first := true
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			stack.append(ch)
		if not (cur is MeshInstance3D):
			continue
		var mi := cur as MeshInstance3D
		if mi.mesh == null or not mi.visible or mi.get_meta("workshop_replaced_hidden", false):
			continue
		if mi.name == "FpvPropBlurDisk" or mi.name == "VolumetricMuzzleFlash" or mi.name == "MuzzleFlashCore":
			continue
		var rel_xf := Transform3D.IDENTITY
		if mi.is_inside_tree() and drone is Node3D and (drone as Node3D).is_inside_tree():
			rel_xf = drone_xform_inv * mi.global_transform
		else:
			rel_xf = _mesh_xf_in(mi, drone)
		var ma := mi.mesh.get_aabb()
		for ci in range(8):
			var pt := rel_xf * ma.get_endpoint(ci)
			if first:
				box = AABB(pt, Vector3.ZERO)
				first = false
			else:
				box = box.expand(pt)
	if first:
		return
	var vis_r := clampf(maxf(maxf(absf(box.position.x), absf(box.end.x)), maxf(absf(box.position.z), absf(box.end.z))) * 0.90, 0.16, 0.85)
	var vis_bot := maxf(-box.position.y, 0.08)
	var vis_top := maxf(box.end.y, 0.08)
	var total_h := clampf(vis_bot + vis_top + 0.02, 0.18, 1.35)
	var center_y := clampf((vis_top - vis_bot) * 0.5, -0.25, 0.25)
	if body_col.shape is CylinderShape3D:
		var cyl := body_col.shape as CylinderShape3D
		if body_col.shape.get_reference_count() > 1:
			cyl = cyl.duplicate() as CylinderShape3D
			body_col.shape = cyl
		cyl.radius = clampf(maxf(cyl.radius, vis_r), 0.16, 0.85)
		cyl.height = total_h
		body_col.position.y = center_y
	elif body_col.shape is BoxShape3D:
		var bshape := body_col.shape as BoxShape3D
		if body_col.shape.get_reference_count() > 1:
			bshape = bshape.duplicate() as BoxShape3D
			body_col.shape = bshape
		bshape.size = Vector3(maxf(bshape.size.x, vis_r * 2.0), total_h, maxf(bshape.size.z, vis_r * 2.0))
		body_col.position.y = center_y


static func _mesh_xf_in(node: Node3D, ancestor: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func is_vtol(index: int) -> bool:
	var p := preset(index)
	return str(p.get("id", "")) == "sokil_vtol" or bool(p.get("is_vtol", false))


func is_aircraft(index: int) -> bool:
	var p := preset(index)
	return bool(p.get("fixed_wing", false)) or is_vtol(index) or str(p.get("id", "")) == "wraith"


## Freestyle-only Uman airframes and fixed-wing / flying-wing / VTOL aircraft never carry weapon pods.
func weapon_allowed(index: int) -> bool:
	return not is_uman(index) and not is_aircraft(index)


func _mount_active_weapon(model: Node3D, index: int) -> void:
	if model == null:
		return
	var weapon_id := str(Global.menu_settings.get("drone_weapon", "none"))
	if weapon_allowed(index):
		attach_mounted_weapon(model, weapon_id, 1.0)
	else:
		attach_mounted_weapon(model, "none", 1.0)


static func is_warhead_mesh_name(lower_name: String, source_glb: String = "") -> bool:
	# Keep heavy hexacopter structural drop-rack pylon beams/plates intact as the belly mount!
	if lower_name == "bomb_rack_beam" or lower_name == "bomb_rack_plate":
		return false
	if lower_name.contains("morkva") or lower_name.contains("provoloka") \
			or lower_name.contains("styazka") or lower_name.contains("detonator") \
			or lower_name.contains("warhead") or lower_name.contains("pg7") \
			or lower_name.contains("payloadmesh") \
			or lower_name.contains("bomb_") or lower_name == "bombbay" \
			or lower_name == "bomb_bay" or lower_name == "bomb bay" \
			or lower_name.begins_with("bombbay_"):
		return true
	return false


static func _is_under_mounted_weapon(n: Node, root: Node) -> bool:
	var cur: Node = n
	while cur != null and cur != root:
		if cur.name == "MountedWeaponVisual":
			return true
		cur = cur.get_parent()
	return false


static func _build_filtered_mesh(arrays: Array, indices: PackedInt32Array,
		is_wh_tri: PackedByteArray, target_flag: int, mat: Material) -> ArrayMesh:
	var tri_count := is_wh_tri.size()
	var old_to_new: Dictionary = {}
	var used_old: Array[int] = []
	var new_indices := PackedInt32Array()
	for t in range(tri_count):
		if is_wh_tri[t] != target_flag:
			continue
		var base := t * 3
		for k in range(3):
			var old_vi := indices[base + k] if not indices.is_empty() else (base + k)
			var new_vi: int
			if old_to_new.has(old_vi):
				new_vi = int(old_to_new[old_vi])
			else:
				new_vi = used_old.size()
				old_to_new[old_vi] = new_vi
				used_old.append(old_vi)
			new_indices.append(new_vi)
	if new_indices.is_empty():
		return null
	var new_arrays: Array = []
	new_arrays.resize(Mesh.ARRAY_MAX)
	var src_verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var new_verts := PackedVector3Array()
	new_verts.resize(used_old.size())
	for i in range(used_old.size()):
		new_verts[i] = src_verts[used_old[i]]
	new_arrays[Mesh.ARRAY_VERTEX] = new_verts
	if arrays.size() > Mesh.ARRAY_NORMAL and arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
		var src_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		if src_n.size() == src_verts.size():
			var dst_n := PackedVector3Array()
			dst_n.resize(used_old.size())
			for i in range(used_old.size()):
				dst_n[i] = src_n[used_old[i]]
			new_arrays[Mesh.ARRAY_NORMAL] = dst_n
	if arrays.size() > Mesh.ARRAY_TANGENT and arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
		var src_t: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		if src_t.size() == src_verts.size() * 4:
			var dst_t := PackedFloat32Array()
			dst_t.resize(used_old.size() * 4)
			for i in range(used_old.size()):
				var o := used_old[i] * 4
				var d := i * 4
				dst_t[d] = src_t[o]
				dst_t[d + 1] = src_t[o + 1]
				dst_t[d + 2] = src_t[o + 2]
				dst_t[d + 3] = src_t[o + 3]
			new_arrays[Mesh.ARRAY_TANGENT] = dst_t
	if arrays.size() > Mesh.ARRAY_COLOR and arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
		var src_c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		if src_c.size() == src_verts.size():
			var dst_c := PackedColorArray()
			dst_c.resize(used_old.size())
			for i in range(used_old.size()):
				dst_c[i] = src_c[used_old[i]]
			new_arrays[Mesh.ARRAY_COLOR] = dst_c
	if arrays.size() > Mesh.ARRAY_TEX_UV and arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
		var src_uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		if src_uv.size() == src_verts.size():
			var dst_uv := PackedVector2Array()
			dst_uv.resize(used_old.size())
			for i in range(used_old.size()):
				dst_uv[i] = src_uv[used_old[i]]
			new_arrays[Mesh.ARRAY_TEX_UV] = dst_uv
	if arrays.size() > Mesh.ARRAY_TEX_UV2 and arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array:
		var src_uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		if src_uv2.size() == src_verts.size():
			var dst_uv2 := PackedVector2Array()
			dst_uv2.resize(used_old.size())
			for i in range(used_old.size()):
				dst_uv2[i] = src_uv2[used_old[i]]
			new_arrays[Mesh.ARRAY_TEX_UV2] = dst_uv2
	new_arrays[Mesh.ARRAY_INDEX] = new_indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, new_arrays)
	if mat != null:
		out.surface_set_material(0, mat)
	return out


## grim7.glb bakes its floating silver nose fuze cap and two underbelly warhead
## zip-tie straps into Object_Material_003_0 alongside upper frame hardware.
## Split those disconnected underbelly components into a toggleable Grim7_WarheadParts mesh once.
static func _ensure_grim7_warhead_split(model: Node3D) -> void:
	if model == null or not is_instance_valid(model):
		return
	if model.has_meta("grim7_wh_split"):
		return
	var src_glb := str(model.get_meta("source_glb")) if model.has_meta("source_glb") else ""
	if not src_glb.ends_with("grim7.glb"):
		return
	model.set_meta("grim7_wh_split", true)
	var obj3: MeshInstance3D = null
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi != null and not _is_under_mounted_weapon(mi, model) and mi.name == "Object_Material_003_0":
			obj3 = mi
			break
	if obj3 == null or obj3.mesh == null or obj3.mesh.get_surface_count() == 0:
		return
	var src_mesh := obj3.mesh
	var cache_id := "grim7"
	if _grim7_split_cache.has(cache_id):
		var cached_split: Dictionary = _grim7_split_cache[cache_id]
		var ck := cached_split.get("keep", null) as ArrayMesh
		var cw := cached_split.get("wh", null) as ArrayMesh
		if ck != null and cw != null:
			obj3.mesh = ck
			var wh_mi_c := MeshInstance3D.new()
			wh_mi_c.name = "Grim7_WarheadParts"
			wh_mi_c.mesh = cw
			wh_mi_c.transform = obj3.transform
			wh_mi_c.material_override = obj3.material_override
			wh_mi_c.cast_shadow = obj3.cast_shadow
			wh_mi_c.visible = obj3.visible
			obj3.get_parent().add_child(wh_mi_c)
			return
	var arrays := src_mesh.surface_get_arrays(0)
	if arrays.size() <= Mesh.ARRAY_VERTEX or not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array):
		return
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if (arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array) else PackedInt32Array()
	var tri_count := indices.size() / 3 if not indices.is_empty() else verts.size() / 3
	if tri_count <= 0:
		return
	var rel_xf := _mesh_xf_in(obj3, model)
	var pos_to_tris: Dictionary = {}
	for t in range(tri_count):
		var base := t * 3
		for k in range(3):
			var vi := indices[base + k] if not indices.is_empty() else (base + k)
			var p := verts[vi]
			var key := Vector3i(roundi(p.x * 10000.0), roundi(p.y * 10000.0), roundi(p.z * 10000.0))
			if pos_to_tris.has(key):
				(pos_to_tris[key] as Array).append(t)
			else:
				pos_to_tris[key] = [t]
	var visited := PackedByteArray()
	visited.resize(tri_count)
	visited.fill(0)
	var is_wh_tri := PackedByteArray()
	is_wh_tri.resize(tri_count)
	is_wh_tri.fill(0)
	var wh_tri_count := 0
	var queue: Array[int] = []
	for start_t in range(tri_count):
		if visited[start_t] != 0:
			continue
		visited[start_t] = 1
		queue.clear()
		queue.append(start_t)
		var comp: Array[int] = []
		var min_y := 1e9
		var max_y := -1e9
		var head := 0
		while head < queue.size():
			var cur := queue[head]
			head += 1
			comp.append(cur)
			var base := cur * 3
			for k in range(3):
				var vi := indices[base + k] if not indices.is_empty() else (base + k)
				var p := verts[vi]
				var mp := rel_xf * p
				if mp.y < min_y:
					min_y = mp.y
				if mp.y > max_y:
					max_y = mp.y
				var key := Vector3i(roundi(p.x * 10000.0), roundi(p.y * 10000.0), roundi(p.z * 10000.0))
				for nb_v in pos_to_tris.get(key, []):
					var nb := int(nb_v)
					if visited[nb] == 0:
						visited[nb] = 1
						queue.append(nb)
		if min_y < -0.025 and max_y < -0.002:
			for t in comp:
				is_wh_tri[t] = 1
				wh_tri_count += 1
	if wh_tri_count == 0 or wh_tri_count >= tri_count:
		return
	var mat := src_mesh.surface_get_material(0)
	var keep_mesh := _build_filtered_mesh(arrays, indices, is_wh_tri, 0, mat)
	var wh_mesh := _build_filtered_mesh(arrays, indices, is_wh_tri, 1, mat)
	if keep_mesh == null or wh_mesh == null:
		return
	_grim7_split_cache[cache_id] = {"keep": keep_mesh, "wh": wh_mesh}
	obj3.mesh = keep_mesh
	var wh_mi := MeshInstance3D.new()
	wh_mi.name = "Grim7_WarheadParts"
	wh_mi.mesh = wh_mesh
	wh_mi.transform = obj3.transform
	wh_mi.material_override = obj3.material_override
	wh_mi.cast_shadow = obj3.cast_shadow
	wh_mi.visible = obj3.visible
	obj3.get_parent().add_child(wh_mi)


## grim7m.glb bakes its underbelly warhead into Object_4 alongside the frame/battery.
## Split those underbelly connected components into a toggleable Grim7M_Warhead mesh once.
static func _ensure_grim7m_warhead_split(model: Node3D) -> void:
	if model == null or not is_instance_valid(model):
		return
	if model.has_meta("grim7m_wh_split"):
		return
	var src_glb := str(model.get_meta("source_glb")) if model.has_meta("source_glb") else ""
	if not src_glb.ends_with("grim7m.glb"):
		return
	model.set_meta("grim7m_wh_split", true)
	var obj4: MeshInstance3D = null
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi != null and not _is_under_mounted_weapon(mi, model) and mi.name == "Object_4":
			obj4 = mi
			break
	if obj4 == null or obj4.mesh == null or obj4.mesh.get_surface_count() == 0:
		return
	var src_mesh := obj4.mesh
	var cache_id := "grim7m"
	if _grim7m_split_cache.has(cache_id):
		var cached_split: Dictionary = _grim7m_split_cache[cache_id]
		var ck := cached_split.get("keep", null) as ArrayMesh
		var cw := cached_split.get("wh", null) as ArrayMesh
		if ck != null and cw != null:
			obj4.mesh = ck
			var wh_mi_c := MeshInstance3D.new()
			wh_mi_c.name = "Grim7M_Warhead"
			wh_mi_c.mesh = cw
			wh_mi_c.transform = obj4.transform
			wh_mi_c.material_override = obj4.material_override
			wh_mi_c.cast_shadow = obj4.cast_shadow
			wh_mi_c.visible = obj4.visible
			obj4.get_parent().add_child(wh_mi_c)
			return
	var arrays := src_mesh.surface_get_arrays(0)
	if arrays.size() <= Mesh.ARRAY_VERTEX or not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array):
		return
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if (arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array) else PackedInt32Array()
	var tri_count := indices.size() / 3 if not indices.is_empty() else verts.size() / 3
	if tri_count <= 0:
		return
	var pos_to_tris: Dictionary = {}
	for t in range(tri_count):
		var base := t * 3
		for k in range(3):
			var vi := indices[base + k] if not indices.is_empty() else (base + k)
			var p := verts[vi]
			var key := Vector3i(roundi(p.x * 10000.0), roundi(p.y * 10000.0), roundi(p.z * 10000.0))
			if pos_to_tris.has(key):
				(pos_to_tris[key] as Array).append(t)
			else:
				pos_to_tris[key] = [t]
	var visited := PackedByteArray()
	visited.resize(tri_count)
	visited.fill(0)
	var is_wh_tri := PackedByteArray()
	is_wh_tri.resize(tri_count)
	is_wh_tri.fill(0)
	var wh_tri_count := 0
	var queue: Array[int] = []
	for start_t in range(tri_count):
		if visited[start_t] != 0:
			continue
		visited[start_t] = 1
		queue.clear()
		queue.append(start_t)
		var comp: Array[int] = []
		var min_y := 1e9
		var max_y := -1e9
		var head := 0
		while head < queue.size():
			var cur := queue[head]
			head += 1
			comp.append(cur)
			var base := cur * 3
			for k in range(3):
				var vi := indices[base + k] if not indices.is_empty() else (base + k)
				var p := verts[vi]
				if p.y < min_y:
					min_y = p.y
				if p.y > max_y:
					max_y = p.y
				var key := Vector3i(roundi(p.x * 10000.0), roundi(p.y * 10000.0), roundi(p.z * 10000.0))
				var nbs: Array = pos_to_tris.get(key, [])
				for nb_v in nbs:
					var nb := int(nb_v)
					if visited[nb] == 0:
						visited[nb] = 1
						queue.append(nb)
		if max_y < -0.013 and min_y < -0.025:
			for t in comp:
				is_wh_tri[t] = 1
				wh_tri_count += 1
	if wh_tri_count == 0 or wh_tri_count >= tri_count:
		return
	var mat := src_mesh.surface_get_material(0)
	var keep_mesh := _build_filtered_mesh(arrays, indices, is_wh_tri, 0, mat)
	var wh_mesh := _build_filtered_mesh(arrays, indices, is_wh_tri, 1, mat)
	if keep_mesh == null or wh_mesh == null:
		return
	_grim7m_split_cache[cache_id] = {"keep": keep_mesh, "wh": wh_mesh}
	obj4.mesh = keep_mesh
	var wh_mi := MeshInstance3D.new()
	wh_mi.name = "Grim7M_Warhead"
	wh_mi.mesh = wh_mesh
	wh_mi.transform = obj4.transform
	wh_mi.material_override = obj4.material_override
	wh_mi.cast_shadow = obj4.cast_shadow
	wh_mi.visible = obj4.visible
	obj4.get_parent().add_child(wh_mi)


static func set_warhead_meshes_visible(model: Node3D, show_wh: bool) -> void:
	if model == null or not is_instance_valid(model):
		return
	_ensure_grim7_warhead_split(model)
	_ensure_grim7m_warhead_split(model)
	var src_glb := str(model.get_meta("source_glb")) if model.has_meta("source_glb") else ""
	for child in model.find_children("*", "Node3D", true, false):
		var n := child as Node3D
		if n == null or _is_under_mounted_weapon(n, model):
			continue
		var lname := String(n.name).to_lower()
		if n is MeshInstance3D and is_warhead_mesh_name(lname, src_glb):
			n.visible = show_wh
		elif lname == "bombbay" or lname == "bomb_bay" or lname == "bomb bay" or lname.begins_with("bombbay_"):
			n.visible = show_wh


static func refresh_workshop_mount(model: Node3D) -> void:
	var pod := model.get_node_or_null("MountedWeaponVisual") as Node3D
	if pod != null and not model.has_meta("weapon_mount"):
		attach_mounted_weapon(model, str(pod.get_meta("weapon_id")), 1.0)
	var hp: Dictionary = model.get_meta("workshop_hardpoints", {})
	var mounts: Dictionary = hp.get("mounts", {})
	var custom: bool = hp.get("frame_sig", "frame_stock") != "frame_stock"
	var payload: Array[MeshInstance3D] = []
	var top := -INF
	var solid_top := -INF
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		var lname := String(part.name).to_lower()
		if part.mesh == null or _is_under_mounted_weapon(part, model) or not is_warhead_mesh_name(lname):
			continue
		if not part.has_meta("factory_payload_pos"):
			part.set_meta("factory_payload_pos", part.position)
		part.position = part.get_meta("factory_payload_pos")
		part.set_meta("base_wh_pos", part.position)
		if custom and mounts.has("belly"):
			payload.append(part)
			var box := (model.global_transform.affine_inverse() * part.global_transform) * part.get_aabb()
			top = maxf(top, box.end.y)
			if not lname.contains("wire") and not lname.contains("provoloka"):
				solid_top = maxf(solid_top, box.end.y)
	var seat_top := solid_top if is_finite(solid_top) else top
	for part in payload:
		var dy: float = mounts.belly.y - seat_top + 0.001
		part.position += part.get_parent_node_3d().global_basis.inverse() * model.global_basis.y * dy
		part.set_meta("base_wh_pos", part.position)


## Exact highest vertex Y of all visible meshes under `node`, measured in `root` local space.
## Avoids AABB corner inflation when a weapon pod is pitched (e.g. 40mm launcher at 34 deg).
static func mesh_highest_y(root: Node3D, node: Node3D) -> float:
	if root == null or node == null or not root.is_inside_tree():
		return -INF
	var top := -INF
	var inv := root.global_transform.affine_inverse()
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null or not part.visible:
			continue
		var xf := inv * part.global_transform
		var found_vert := false
		for s in range(part.mesh.get_surface_count()):
			var arr := part.mesh.surface_get_arrays(s)
			if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				for v in verts:
					top = maxf(top, (xf * v).y)
					found_vert = true
		if not found_vert:
			var box := xf * part.get_aabb()
			top = maxf(top, box.end.y)
	return top


## Mount transform (in target_node-local space) for the weapon pod.  Measured in
## the parent (airframe) space by walking local transforms, so it works the same
## inside or outside the SceneTree and cancels the model's own yaw/fit scale.
static func _compute_weapon_mount(target_node: Node3D, scale_mult: float) -> Transform3D:
	_ensure_grim7_warhead_split(target_node)
	_ensure_grim7m_warhead_split(target_node)
	var src_glb := str(target_node.get_meta("source_glb")) if target_node.has_meta("source_glb") else ""
	var authored: Transform3D = target_node.get_meta("catalog_local_xf", target_node.transform)
	var wh_box := AABB()
	var frame_box := AABB()
	var has_wh := false
	var has_frame := false
	for child in target_node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or _is_under_mounted_weapon(mi, target_node):
			continue
		var rel := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != target_node:
			if cur is Node3D:
				rel = (cur as Node3D).transform * rel
			cur = cur.get_parent()
		if mi.get_meta("workshop_replaced_hidden", false) or mi.has_meta("led_zone"):
			continue
		var box: AABB = (authored * rel) * mi.get_aabb()
		var lname := String(mi.name).to_lower()
		if is_warhead_mesh_name(lname, src_glb):
			wh_box = box if not has_wh else wh_box.merge(box)
			has_wh = true
		elif lname.contains("prop") or lname.contains("blade") or lname.contains("rotor"):
			continue
		else:
			frame_box = box if not has_frame else frame_box.merge(box)
			has_frame = true
	var span := 0.36
	if has_frame and frame_box.size.length() > 0.01:
		span = maxf(frame_box.size.x, frame_box.size.z)
	var airframe_scale := clampf(span / 0.36, 0.56, 2.2) * scale_mult
	var mount_pos := Vector3(0.0, -0.048 * airframe_scale, 0.0)
	if has_wh:
		mount_pos = Vector3(wh_box.get_center().x, minf(wh_box.end.y, -0.008),
				wh_box.get_center().z - 0.018 * airframe_scale)
	elif has_frame:
		mount_pos = Vector3(frame_box.get_center().x,
				frame_box.position.y + 0.008 * airframe_scale,
				frame_box.get_center().z - 0.020 * airframe_scale)
	var hp: Dictionary = target_node.get_meta("workshop_hardpoints", {})
	var mounts: Dictionary = hp.get("mounts", {})
	if mounts.has("belly"):
		mount_pos = authored * (Basis(Vector3.UP, -float(hp.yaw_offset)) * (mounts.belly as Vector3))
	var desired_parent_xf := Transform3D(Basis.from_scale(Vector3.ONE * airframe_scale), mount_pos)
	var parent_xf := authored
	if absf(parent_xf.basis.determinant()) > 0.000001:
		return parent_xf.affine_inverse() * desired_parent_xf
	return desired_parent_xf


## Mounts the weapon pod GLB under the belly of an attached drone model, where
## the warhead used to hang (warhead meshes are hidden while a pod is mounted).
## The local transform cancels the model's own fit scale/yaw so the pod keeps its
## real-world size in the airframe frame.  Returns null for "none".
static func attach_mounted_weapon(target_node: Node3D, weapon_id: String,
		scale_mult: float = 1.0) -> Node3D:
	if target_node == null or not is_instance_valid(target_node):
		return null
	weapon_id = DroneWeaponsScript.normalize_id(weapon_id)
	var old := target_node.get_node_or_null("MountedWeaponVisual")
	if old != null:
		target_node.remove_child(old)
		old.queue_free()
	# Fast path: when no weapon is requested and none was mounted, warheads are
	# already visible and weapon_mount does not need eager AABB traversal.
	if weapon_id == "none" and old == null:
		return null
	if weapon_id != "none" and target_node.has_meta("preset_index"):
		_ensure_grim7_warhead_split(target_node)
		_ensure_grim7m_warhead_split(target_node)
		preload("res://workshop/scripts/drone_parts_manager.gd").ensure_stock_mounts(
				target_node, int(target_node.get_meta("preset_index")))
	# The mount transform is cached on the first call (before warheads are hidden
	# or a menu preview rescales the model) so later weapon swaps stay aligned.
	var local_xf := Transform3D.IDENTITY
	var cached: Variant = target_node.get_meta("weapon_mount") if target_node.has_meta("weapon_mount") else null
	if cached is Dictionary and is_equal_approx(float(cached["mult"]), scale_mult):
		local_xf = cached["xf"]
	else:
		local_xf = _compute_weapon_mount(target_node, scale_mult)
		target_node.set_meta("weapon_mount", {"mult": scale_mult, "xf": local_xf})
	if weapon_id == "none":
		set_warhead_meshes_visible(target_node, true)
		return null
	set_warhead_meshes_visible(target_node, false)
	var spec: Dictionary = DroneWeaponsScript.get_spec(weapon_id)
	var model_path := str(spec.get("model", ""))
	if model_path.is_empty() or not ResourceLoader.exists(model_path):
		return null
	var packed := load(model_path)
	if not (packed is PackedScene):
		return null
	var weapon := (packed as PackedScene).instantiate() as Node3D
	if weapon == null:
		return null
	weapon.name = "MountedWeaponVisual"
	weapon.set_meta("weapon_id", DroneWeaponsScript.normalize_id(weapon_id))
	target_node.add_child(weapon)
	weapon.transform = local_xf
	# New weapon GLBs are authored at 1:1 prop scale; fit them under the pod.
	weapon.scale *= Vector3.ONE * float(spec.get("scale", 1.0))
	# Per-pod authored correction (level a down-pointing tube, lift off the
	# pedestal) in pod-local space, so the mount point itself never moves.
	var pod_xf := DroneWeaponsScript.pod_mount_correction(weapon_id)
	if pod_xf != Transform3D.IDENTITY:
		weapon.transform = weapon.transform * pod_xf
	# Their baked idle clips must not spin up on attach; the controller advances
	# Fire / Burst explicitly, so manual callback mode keeps playback deterministic.
	for ap in weapon.find_children("*", "AnimationPlayer", true, false):
		var player := ap as AnimationPlayer
		if player != null:
			player.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			player.stop()
			player.seek(0.0, true)
	for node in weapon.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Seat the highest visible vertex of the corrected pod flush against the belly,
	# and add a CNC anodized Picatinny belly clamp (MountBracket_BellyClamp, hidden in FPV)
	# so every weapon visually bolts solidly into the drone's carbon belly plate.
	var hp: Dictionary = target_node.get_meta("workshop_hardpoints", {})
	if (hp.get("mounts", {}) as Dictionary).has("belly") and target_node.is_inside_tree():
		var top := mesh_highest_y(target_node, weapon)
		if is_finite(top):
			weapon.position.y += local_xf.origin.y - top + 0.001
			_attach_weapon_belly_clamp(target_node, weapon, local_xf.origin.y + 0.001)
	weapon.set_meta("third_person_xf", weapon.transform)
	return weapon


static var _shared_clamp_mat: StandardMaterial3D = null


static func _attach_weapon_belly_clamp(target_node: Node3D, weapon: Node3D, belly_top_y: float) -> void:
	var old_b := weapon.get_node_or_null("MountBracket_BellyClamp")
	if old_b != null:
		weapon.remove_child(old_b)
		old_b.queue_free()
	var hp_c: Dictionary = target_node.get_meta("workshop_hardpoints", {})
	var yaw_off := float(hp_c.get("yaw_offset", 0.0))
	var yaw_basis := Basis(Vector3.UP, yaw_off)
	var yaw_inv := Basis(Vector3.UP, -yaw_off)
	var inv := Transform3D(yaw_basis, Vector3.ZERO) * target_node.global_transform.affine_inverse()
	var wbox := AABB()
	var first := true
	for child in weapon.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null or not part.visible:
			continue
		var xf := inv * part.global_transform
		var b := xf * part.get_aabb()
		wbox = b if first else wbox.merge(b)
		first = false
	if first or wbox.size.length() < 0.01:
		return
	if _shared_clamp_mat == null:
		_shared_clamp_mat = StandardMaterial3D.new()
		_shared_clamp_mat.albedo_color = Color(0.11, 0.125, 0.15)
		_shared_clamp_mat.metallic = 0.84
		_shared_clamp_mat.roughness = 0.30
	var root_b := Node3D.new()
	root_b.name = "MountBracket_BellyClamp"
	weapon.add_child(root_b)
	# Convert aligned airframe coordinates cleanly into weapon local space (works for any model_yaw!).
	var aligned_to_weapon := weapon.transform.affine_inverse() * Transform3D(yaw_inv, Vector3.ZERO)
	var pad_w := clampf(wbox.size.x * 0.38, 0.012, 0.088)
	var pad_l := clampf(wbox.size.z * 0.36, 0.030, 0.22)
	var pad_h := clampf(wbox.size.y * 0.085, 0.0030, 0.014)
	var strut_h := clampf(wbox.size.y * 0.26, 0.007, 0.044)
	var ctr_x := wbox.get_center().x
	var ctr_z := wbox.get_center().z
	# Top CNC adapter rail sitting flush at belly_top_y (zero overshoot above belly!)
	var rail := MeshInstance3D.new()
	rail.name = "MountBracket_Rail"
	var rm := BoxMesh.new()
	rm.size = Vector3(pad_w, pad_h, pad_l)
	rail.mesh = rm
	rail.material_override = _shared_clamp_mat
	rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rail.transform = aligned_to_weapon * Transform3D(Basis.IDENTITY, Vector3(ctr_x, belly_top_y - pad_h * 0.5, ctr_z))
	root_b.add_child(rail)
	# Twin machined clamping stanchions bridging rail down cleanly into weapon receiver
	for s_z in [-0.30, 0.30]:
		var st := MeshInstance3D.new()
		st.name = "MountBracket_Stanchion"
		var sm := BoxMesh.new()
		sm.size = Vector3(pad_w * 0.58, strut_h, pad_l * 0.18)
		st.mesh = sm
		st.material_override = _shared_clamp_mat
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		st.transform = aligned_to_weapon * Transform3D(Basis.IDENTITY,
				Vector3(ctr_x, belly_top_y - pad_h - strut_h * 0.42, ctr_z + pad_l * s_z))
		root_b.add_child(st)


## Positions a mounted weapon relative to the active camera mode in Drone space.
## Direct-fire guns (shotgun / mg) sit lower-center aimed toward the reticle;
## heavy 40mm launcher sits cleanly at bottom-center without blocking sightlines.
static func apply_fpv_weapon_framing(weapon_vis: Node3D, model_root: Node3D,
		weapon_id: String, cam_pos: Vector3, cam_pitch_deg: float,
		is_fpv: bool, combat_aim_mode: bool = true) -> void:
	if weapon_vis == null or not is_instance_valid(weapon_vis) or model_root == null:
		return
	if not weapon_vis.has_meta("third_person_xf"):
		weapon_vis.set_meta("third_person_xf", weapon_vis.transform)
	var base_xf: Transform3D = weapon_vis.get_meta("third_person_xf", weapon_vis.transform)
	for mount_node in weapon_vis.find_children("MountBracket*", "Node3D", true, false):
		(mount_node as Node3D).visible = not is_fpv
	if not is_fpv:
		weapon_vis.transform = base_xf
		return
	var wid := DroneWeaponsScript.normalize_id(weapon_id)
	if wid == "none":
		return
	var cam_basis := Basis(Vector3.RIGHT, deg_to_rad(cam_pitch_deg))
	# Mount the tactical weapon at a normalized camera-space size and offset so
	# small micro quads and large 2 m fixed-wing aircraft alike clear fpv_cam_near
	# without clipping or shrinking behind touch buttons.
	var cam_local_off := Vector3(0.094, -0.094, -0.084)
	var pitch_deg := cam_pitch_deg - 1.2
	var yaw_deg := 2.8
	var fpv_scale := 0.23
	match wid:
		"launcher":
			# The premium launcher pod is short/thin in FPV (muzzle only
			# ~0.3 m ahead of its root), so it needs a larger viewmodel scale
			# + closer offset than the MG to read in the corner; centre
			# sightline stays clear. Scale stays within the AppStore audit
			# band (0.19-0.27).
			cam_local_off = Vector3(0.084, -0.084, -0.096)
			pitch_deg = cam_pitch_deg - 0.8
			yaw_deg = 2.6
			fpv_scale = 0.268
		"rocket":
			cam_local_off = Vector3(0.084, -0.084, -0.096)
			pitch_deg = cam_pitch_deg - 0.8
			yaw_deg = 2.6
			fpv_scale = 0.268
		"mg":
			cam_local_off = Vector3(0.092, -0.090, -0.082)
			pitch_deg = cam_pitch_deg - 1.2 if combat_aim_mode else cam_pitch_deg - 2.0
			yaw_deg = 2.8
			fpv_scale = 0.21
		"shotgun":
			# Same reasoning as the launcher: keep barrel clean in lower-right
			# corner without the upper mount rail entering the frame.
			cam_local_off = Vector3(0.084, -0.098, -0.098)
			pitch_deg = cam_pitch_deg - 1.2 if combat_aim_mode else cam_pitch_deg - 2.0
			yaw_deg = 2.8
			fpv_scale = 0.268
	var desired_pos := cam_pos + cam_basis * cam_local_off
	var rot_basis := (Basis(Vector3.UP, deg_to_rad(yaw_deg))
			* Basis(Vector3.RIGHT, deg_to_rad(pitch_deg))).scaled(Vector3.ONE * fpv_scale)
	var desired_drone_xf := Transform3D(rot_basis, desired_pos)
	var parent_xf := model_root.transform
	if absf(parent_xf.basis.determinant()) > 0.000001:
		weapon_vis.transform = parent_xf.affine_inverse() * desired_drone_xf
	else:
		weapon_vis.transform = desired_drone_xf
	# Same pod-local correction as the third-person mount, so the launcher tube
	# reads level in FPV as well.
	var pod_xf := DroneWeaponsScript.pod_mount_correction(wid)
	if pod_xf != Transform3D.IDENTITY:
		weapon_vis.transform = weapon_vis.transform * pod_xf


static func _mesh_local_pos_in(node: Node3D, ancestor: Node3D) -> Vector3:
	if node == null or ancestor == null:
		return Vector3.ZERO
	var pos := Vector3.ZERO
	if node is MeshInstance3D:
		pos = (node as MeshInstance3D).get_aabb().get_center()
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			pos = (cur as Node3D).transform * pos
		cur = cur.get_parent()
	return pos


## Unified UFDS-style FPV part visibility shared by BigLevel, Level, and CrashCam.
## Guarantees an unobstructed central 80% sightline across all 16 airframes and all modes,
## leaving only the front prop blur disks (and front ducts/nose silhouettes where clear).
func apply_ufds_fpv_visibility(model: Node3D, preset_idx: int,
		cam_local_pos: Vector3, show_full_exterior: bool,
		show_warhead: bool = false, has_weapon: bool = false) -> void:
	if model == null or not is_instance_valid(model):
		return
	var p := preset(preset_idx)
	var pid := str(p.get("id", ""))
	var quad_ufds := bool(p.get("fpv_quad_ufds", false))
	var heavy_bomber := bool(p.get("heavy_bomber", false))
	var ref_space := model.get_parent() as Node3D
	if ref_space == null:
		ref_space = model
	var src_glb := str(model.get_meta("source_glb")) if model.has_meta("source_glb") else ""
	var show_fpv_props: bool = show_full_exterior or GameSettings == null or GameSettings.is_fpv_props_visible()
	var wh_fpv_off: Vector3 = p.get("fpv_warhead_offset", Vector3.ZERO)

	var front_pivots: Array[Node3D] = []
	var pivots = model.get_meta("prop_pivots", null)
	if pivots is Array:
		var pv_positions: Dictionary = {}
		var min_z := 1e9
		var max_z := -1e9
		for raw_pv in pivots:
			var pv := raw_pv as Node3D
			if pv == null or not is_instance_valid(pv):
				continue
			var pos_z := _mesh_local_pos_in(pv, ref_space)
			pv_positions[pv.get_instance_id()] = pos_z
			if pos_z.z < min_z:
				min_z = pos_z.z
			if pos_z.z > max_z:
				max_z = pos_z.z
		var z_mid := (min_z + max_z) * 0.5
		var z_span := max_z - min_z
		for raw_pv in pivots:
			var pv := raw_pv as Node3D
			if pv == null or not is_instance_valid(pv):
				continue
			if show_full_exterior:
				pv.visible = true
			else:
				var pv_pos: Vector3 = pv_positions.get(pv.get_instance_id(), Vector3.ZERO)
				# Select the forward half of rotors relative to the drone's actual rotor span
				# so scaled hexacopters (Baba Yaga) and offset-origin quads always show front props.
				var is_front := (pv_pos.z < z_mid + 0.005) if z_span > 0.02 else (pv_pos.z <= 0.02)
				# Hide the nose-center rotor on hexacopter heavy bombers (АТЛАНТ-6 / baba_yaga)
				# so it never blocks the central FPV sightline; keep outer left/right front props.
				if heavy_bomber and absf(pv_pos.x) < 0.25:
					is_front = false
				if pid == "wraith":
					# Keep the nose tractor propeller ahead of the FPV lens so it
					# stays visible and spins at the delta tip; wing fans and rear
					# pusher sit behind the camera.
					is_front = pv_pos.z < minf(cam_local_pos.z - 0.02, z_mid - 0.05)
				elif pid == "sokil_vtol" or bool(p.get("fixed_wing", false)):
					is_front = false
				pv.visible = is_front and show_fpv_props
				if pv.visible:
					front_pivots.append(pv)

	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			stack.append(ch)
		if not (cur is MeshInstance3D):
			continue
		var m := cur as MeshInstance3D
		if m.name == "VolumetricMuzzleFlash" or m.name == "MuzzleFlashCore":
			# Muzzle-flash rig meshes are visibility-driven by
			# WeaponFxScript.decay_muzzle_fx(); forcing them visible here
			# left a permanent flash core on the barrel before the first shot.
			continue
		if m.get_meta("workshop_replaced_hidden", false) or m.get_meta("workshop_led_disabled", false) or m.get_meta("stripped_marking", false):
			m.visible = false
			continue
		if _is_under_mounted_weapon(m, model):
			m.visible = true
			continue
		if m.name == "FpvPropBlurDisk":
			if show_full_exterior or not show_fpv_props:
				m.visible = false
			continue
		if show_full_exterior:
			if m.has_meta("base_wh_pos"):
				m.position = m.get_meta("base_wh_pos") as Vector3
			if has_weapon and is_warhead_mesh_name(String(m.name).to_lower(), src_glb):
				m.visible = false
				continue
			var ext_broken := false
			var ex_l := String(m.name).to_lower()
			if ex_l.contains("prop") or ex_l.contains("blade") or ex_l.contains("tip") \
					or ex_l.contains("stripe") or ex_l.contains("fairing"):
				var cur_p: Node = m
				while cur_p != null and cur_p != model:
					if cur_p.has_meta("prop_damage_state") and int(cur_p.get_meta("prop_damage_state", 0)) >= 2:
						ext_broken = true
						break
					cur_p = cur_p.get_parent()
			m.visible = not ext_broken
			continue

		var lname := String(m.name).to_lower()
		if m.has_meta("workshop_shaft"):
			var shaft := m.get_meta("workshop_shaft") as Node3D
			m.visible = is_instance_valid(shaft) and shaft in front_pivots
			continue
		var under_front_pivot := false
		for fp in front_pivots:
			if fp == m or fp.is_ancestor_of(m):
				under_front_pivot = true
				break
		if under_front_pivot:
			var broken_prop := false
			var lcheck := lname
			var is_motor := lcheck == "newmotorbell" or lcheck.contains("motor")
			var is_blade := (not is_motor) and (lcheck.contains("prop") or lcheck.contains("blade") or lcheck.contains("tip") \
					or lcheck.contains("stripe") or lcheck.contains("fairing") or lcheck == "fpvpropblurdisk")
			for fp in front_pivots:
				if (fp == m or fp.is_ancestor_of(m)) and int(fp.get_meta("prop_damage_state", 0)) >= 2:
					if is_blade or (not is_motor and String(fp.name).to_lower().begins_with("propeller_")):
						broken_prop = true
						break
			m.visible = not broken_prop
			continue
		if not show_fpv_props and (lname.contains("prop") or lname.contains("blade")):
			m.visible = false
			continue

		# Never draw camera housings, lenses, cheeks, batteries, antennas, straps or standoffs in FPV.
		if lname.contains("cam") or lname.contains("lens") or lname.contains("cheek") \
				or lname.contains("gimbal") or lname.contains("hood") or lname.contains("thermal") \
				or lname.contains("irst") or lname.contains("glowring") or lname.contains("battery") \
				or lname.contains("lipo") or lname.contains("strap") or lname.contains("xt60") \
				or lname.contains("antenna") or lname.contains("gps") or lname.contains("elrs") \
				or lname.contains("vtx") or lname.contains("standoff") or lname.contains("avionics") \
				or lname.contains("skylink") or lname.contains("starlink") or lname.contains("bolt") \
				or lname.begins_with("modacc_nameplate") or lname.begins_with("modacc_aerofin") \
				or lname.begins_with("modframe_topplate") or lname.begins_with("modant_") \
				or lname.begins_with("led_frontbar") or lname.begins_with("led_statusfc") \
				or lname.begins_with("led_underglow"):
			m.visible = false
			continue

		var is_wh := is_warhead_mesh_name(lname, src_glb)
		if is_wh:
			if not m.has_meta("base_wh_pos"):
				m.set_meta("base_wh_pos", m.position)
			var base_wh: Vector3 = m.get_meta("base_wh_pos") as Vector3
			# On grim7m Object_4 is center fuselage; heavy bomber bomb bay is behind camera.
			var is_fuselage_or_rear := (pid == "grim7m" and lname == "object_4") or heavy_bomber
			var wh_clean_ok := true
			if pid == "komar" or pid == "shmel" or pid == "wraith":
				wh_clean_ok = lname.contains("ogivenose") or lname.contains("nosetipcap") \
						or lname.contains("copperliner") or lname == "warhead_body"
			var show_this_wh := show_warhead and not has_weapon and not is_fuselage_or_rear and wh_clean_ok
			m.visible = show_this_wh
			if show_this_wh and wh_fpv_off != Vector3.ZERO:
				m.position = base_wh + wh_fpv_off
			else:
				m.position = base_wh
			continue

		var m_pos := _mesh_local_pos_in(m, ref_space)
		if heavy_bomber:
			# Baba Yaga: outer front carbon rotors already stay in front_pivots; hide thick arms/bells.
			m.visible = false
			continue

		if bool(p.get("fixed_wing", false)) or pid == "sokil_vtol" or pid == "wraith":
			if pid == "wraith":
				if lname == "frontmotor":
					m.visible = show_fpv_props
					continue
				if lname == "frontspinner":
					var front_intact := not front_pivots.is_empty() \
							and int(front_pivots[0].get_meta("prop_damage_state", 0)) < 2
					m.visible = show_fpv_props and front_intact
					continue
			# Keep clean forward nose / wing silhouette visible without camera lenses or front prop clutter.
			if lname.contains("prop") or lname.contains("rotor") or lname.contains("blade") \
					or lname.contains("spinner") or (lname.contains("nose") and pid == "wraith"):
				m.visible = false
				continue
			if pid == "sokil_vtol":
				m.visible = lname.contains("fuselage") or lname.contains("nosecollar")
				continue
			if pid == "wraith":
				m.visible = lname.contains("wing_main") or lname.contains("wing_facet")
				continue
			if pid == "leleka100" or pid == "furia" or pid == "chaklun_jet":
				m.visible = not lname.contains("canopy") and not lname.contains("flag")
				continue
			var too_close := (m_pos.distance_to(cam_local_pos) < 0.11) or (m_pos.z > cam_local_pos.z - 0.02)
			m.visible = not too_close
			continue

		if quad_ufds:
			if pid == "komar" or pid == "shmel":
				m.visible = false
				continue
			# Keep cinewhoop prop guards visible on freestyle_3 so both the front
			# green ducts and spinning props frame the lower corners in FPV.
			if lname.contains("duct"):
				m.visible = (pid == "freestyle_3")
				continue
			var is_mod_stator := lname.begins_with("motorbase_tech_") or lname.begins_with("motorwindings_copper_")
			var is_front_hw := (is_mod_stator or lname.contains("_fl") or lname.contains("_fr")) \
					and not lname.contains("screw") and not lname.contains("slot")
			m.visible = is_front_hw and m_pos.z < cam_local_pos.z - 0.010
		else:
			m.visible = m_pos.z < cam_local_pos.z - 0.04


## The kamikaze-pack GLBs export "Carbon_Weave" with no base colour/texture,
## so Godot renders those airframe panels pure white (Blender previews had a
## checker texture that never made it into the GLB).  Give it a dark carbon
## finish both in the hangar and in flight.
static func apply_pack_colors(model: Node3D) -> void:
	if model == null:
		return
	var src_glb := str(model.get_meta("source_glb", ""))
	var carbon_cache := _get_model_mat_bucket(src_glb, "carbon")
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for surface in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_surface_override_material(surface)
			if mat == null:
				mat = mi.mesh.surface_get_material(surface)
			if mat is StandardMaterial3D and String(mat.resource_name) == "Carbon_Weave":
				# Preserve any authored albedo_texture if present; otherwise apply
				# the procedural checker carbon pattern from carbon_checker.png.
				if (mat as StandardMaterial3D).albedo_texture != null:
					continue
				var ckey := "Carbon_Weave"
				var carbon := carbon_cache.get(ckey, null) as StandardMaterial3D
				if carbon == null:
					carbon = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					# Bake of the source Blender ShaderNodeTexChecker (colours taken
					# verbatim from build_kamikaze_drones.py:53-68).  glTF cannot
					# export procedural nodes, so the stock GLB lost this pattern.
					if _carbon_checker_tex == null:
						var loaded_chk = load("res://Assets/Drones/enemy_pack/carbon_checker.png")
						if loaded_chk is Texture2D:
							_carbon_checker_tex = loaded_chk as Texture2D
					if _carbon_checker_tex != null:
						carbon.albedo_texture = _carbon_checker_tex
						carbon.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
						carbon.uv1_scale = Vector3(48.0, 48.0, 48.0)
						carbon.uv1_triplanar = true
						carbon.uv1_triplanar_sharpness = 6.0
					else:
						carbon.albedo_color = Color(0.055, 0.065, 0.078, 1.0)
					carbon.roughness = 0.52
					carbon.metallic = 0.25
					carbon_cache[ckey] = carbon
				mi.set_surface_override_material(surface, carbon)


## Shared material tuning for Uman freestyle drones (presets 10..12) so the
## bright menu showcase, hangar preview, and in-game FPV/third-person cameras
## show the exact same tactical colors without radioactive neon green ducts.
static func apply_uman_drone_materials(model: Node3D, index: int) -> void:
	if model == null or index < 10 or index > 12:
		return
	var src_glb := str(model.get_meta("source_glb", ""))
	var uman_cache := _get_model_mat_bucket(src_glb, "uman")
	var accents := [
		Color(0.10, 0.26, 0.12),
		Color(0.46, 0.27, 0.08),
		Color(0.07, 0.24, 0.44),
	]
	var accent: Color = accents[clampi(index - 10, 0, 2)]
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var lower_mi := String(mi.name).to_lower()
		if lower_mi.contains("propblurdisk"):
			continue
		for s in range(mi.mesh.get_surface_count()):
			var src := mi.get_surface_override_material(s)
			if src == null:
				src = mi.mesh.surface_get_material(s)
			if not (src is StandardMaterial3D):
				continue
			var sm := src as StandardMaterial3D
			if sm.get_meta("uman_styled", false):
				mi.set_surface_override_material(s, sm)
				continue
			var mat_name := String(sm.resource_name).to_lower()
			var is_led := sm.emission_enabled and (sm.emission_energy_multiplier > 0.6 or mat_name.contains("led"))
			var u_bucket := "led"
			if not is_led:
				if index == 10:
					if mat_name.contains("duct") or mat_name.contains("accent") or lower_mi.contains("duct"):
						u_bucket = "u10_duct"
					elif mat_name.contains("battery") or lower_mi.contains("battery"):
						u_bucket = "u10_batt"
					else:
						u_bucket = "u10_base"
				else:
					u_bucket = "u_other"
			var ukey := "%d:%s:%d:%s" % [index, mat_name, s, u_bucket]
			var dup := uman_cache.get(ukey, null) as StandardMaterial3D
			if dup == null:
				dup = sm.duplicate() as StandardMaterial3D
				if dup == null:
					continue
				if is_led:
					dup.emission_energy_multiplier = minf(sm.emission_energy_multiplier, 0.6)
					dup.set_meta("uman_led_dimmed", true)
					dup.set_meta("uman_styled", true)
				else:
					if u_bucket == "u10_duct":
						dup.albedo_color = sm.albedo_color * Color(0.28, 0.34, 0.28, 1.0)
						dup.roughness = maxf(sm.roughness, 0.64)
						dup.metallic_specular = minf(sm.metallic_specular, 0.22)
					elif u_bucket == "u10_batt":
						dup.albedo_color = sm.albedo_color * Color(0.55, 0.55, 0.55, 1.0)
						dup.roughness = maxf(sm.roughness, 0.60)
					elif u_bucket == "u10_base":
						dup.albedo_color = sm.albedo_color * Color(0.72, 0.72, 0.72, 1.0)
						dup.roughness = maxf(sm.roughness, 0.52)
					else:
						dup.albedo_color = sm.albedo_color * Color(0.78, 0.78, 0.78, 1.0)
						dup.roughness = maxf(sm.roughness, 0.52)
					dup.emission_enabled = true
					dup.emission = accent
					dup.emission_energy_multiplier = 0.05
					dup.set_meta("uman_accent", true)
					dup.set_meta("uman_styled", true)
				uman_cache[ukey] = dup
			# Instance-only material override preserves shared ArrayMesh isolation across drones.
			mi.set_surface_override_material(s, dup)


## Removes the blue-yellow flag markings from every airframe.  Older GLBs use
## the runtime UkraineMark decal; the newer Blender kits have dedicated flag
## meshes/materials.  Serial numbers and neutral stencils are left intact.
func _strip_ukraine_markings(model: Node3D) -> void:
	if model == null:
		return
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var lower_name := String(mi.name).to_lower()
		var hide := lower_name.contains("flag") or lower_name.contains("ukrainemark") \
				or lower_name.contains("ukraine_mark")
		if not hide:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.mesh.surface_get_material(s)
				if mat == null:
					continue
				var mat_name := String(mat.resource_name).to_lower()
				if mat_name.contains("ukraine_flag") or mat_name.contains("ukrain_flag") \
						or mat_name == "flag":
					hide = true
					break
		if hide:
			mi.set_meta("stripped_marking", true)
			mi.visible = false


static var _composite_normal: NoiseTexture2D = null


## Add a subtle triplanar composite-weave normal and roughness to the new
## fixed-wing airframes so their large white/gray surfaces do not read as flat
## cardboard under the hangar lights.  Authored dark parts (cameras, props,
## nozzles, flag, stencils) are left untouched.
func _apply_composite_detail(model: Node3D, index: int) -> void:
	var p := preset(index)
	if not bool(p.get("composite_base", false)):
		return
	if _composite_normal == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.09
		noise.fractal_octaves = 4
		noise.fractal_gain = 0.55
		var tex := NoiseTexture2D.new()
		tex.width = 256
		tex.height = 256
		tex.seamless = true
		tex.as_normal_map = true
		tex.bump_strength = 2.2
		tex.noise = noise
		_composite_normal = tex
	var src_glb := str(model.get_meta("source_glb", ""))
	var comp_cache := _get_model_mat_bucket(src_glb, "comp")
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var lower := String(mi.name).to_lower()
		if lower.contains("flag") or lower.contains("text") or lower.contains("stencil") \
				or (lower.contains("prop") and not lower.contains("spinner")) or lower.contains("camera") \
				or lower.contains("lens") or lower.contains("motor") \
				or lower.contains("nozzle") or lower.contains("turbine") \
				or lower.contains("glass") or lower.contains("irst") \
				or lower.contains("black") or lower.contains("canopy") \
				or lower.contains("gimbal") or lower.contains("wheel") \
				or lower.contains("skid"):
			continue
		# Only recolour the composite skin; carbon weave, black plastic, machined
		# alloy and the flag keep their authored materials and read as detail.
		for s in range(mi.mesh.get_surface_count()):
			var src := mi.get_surface_override_material(s)
			if src == null:
				src = mi.mesh.surface_get_material(s)
			if src == null:
				continue
			var mat_name := String(src.resource_name).to_lower()
			if not mat_name.contains("composite"):
				continue
			if index == 7 and src is StandardMaterial3D:
				var lkey := "l7:%s" % mat_name
				var leleka_mat := comp_cache.get(lkey, null) as StandardMaterial3D
				if leleka_mat == null:
					leleka_mat = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
					if mat_name.contains("belly"):
						leleka_mat.albedo_color = Color(0.32, 0.38, 0.41)
					elif mat_name.contains("grey"):
						leleka_mat.albedo_color = Color(0.28, 0.33, 0.36)
					elif mat_name.contains("dark"):
						leleka_mat.albedo_color = Color(0.18, 0.21, 0.23)
					else:
						leleka_mat.albedo_color = Color(0.42, 0.49, 0.52)
					leleka_mat.roughness = maxf(leleka_mat.roughness, 0.64)
					leleka_mat.metallic = minf(leleka_mat.metallic, 0.10)
					leleka_mat.metallic_specular = 0.22
					if not leleka_mat.normal_enabled and _composite_normal != null:
						leleka_mat.normal_enabled = true
						leleka_mat.normal_texture = _composite_normal
						leleka_mat.uv1_triplanar = true
						leleka_mat.uv1_scale = Vector3(7.0, 7.0, 7.0)
						leleka_mat.uv1_world_triplanar = false
					comp_cache[lkey] = leleka_mat
				mi.set_surface_override_material(s, leleka_mat)
				continue
			# Preserve authored textured PBR composite skins (panel lines, normals, roughness).
			if src is BaseMaterial3D:
				var bm := src as BaseMaterial3D
				if bm.albedo_texture != null or bm.normal_texture != null:
					continue
			var ctone := "dark" if mat_name.contains("dark") else ("grey" if mat_name.contains("grey") else "base")
			var ckey := "c:%d:%s" % [index, ctone]
			var mat := comp_cache.get(ckey, null) as StandardMaterial3D
			if mat == null:
				mat = StandardMaterial3D.new()
				var base := Color(0.66, 0.69, 0.68)
				if index == 8:
					base = Color(0.35, 0.39, 0.36)
				elif index == 9:
					base = Color(0.16, 0.17, 0.19)
				if mat_name.contains("grey"):
					base = base.darkened(0.18)
				elif mat_name.contains("dark"):
					base = base.darkened(0.35)
				mat.albedo_color = base
				mat.roughness = 0.56
				mat.metallic = 0.08
				mat.normal_enabled = true
				mat.normal_texture = _composite_normal
				mat.uv1_triplanar = true
				mat.uv1_scale = Vector3(7.0, 7.0, 7.0)
				mat.uv1_world_triplanar = false
				comp_cache[ckey] = mat
			mi.set_surface_override_material(s, mat)


## Animate propellers on a drone model based on motor RPMs or idle spin
func animate_propellers(model: Node3D, delta: float, rpms: Array = []) -> void:
	DronePropellerSystem.animate_propellers(model, delta, rpms)


func _combined_aabb(node: Node3D) -> AABB:
	return model_bounds(node)


## Combined bounds of the mesh instances, ignoring huge outlier meshes (some
## downloaded GLBs ship with a big ground/backdrop object).
func model_bounds(root: Node3D) -> AABB:
	var boxes: Array = []
	var dims: Array = []
	for v in _visuals(root):
		var vi := v as VisualInstance3D
		var xf := vi.global_transform if vi.is_inside_tree() else vi.transform
		var b: AABB = xf * vi.get_aabb()
		boxes.append(b)
		dims.append(maxf(b.size.x, maxf(b.size.y, b.size.z)))
	if boxes.is_empty():
		return AABB()
	var sorted := dims.duplicate()
	sorted.sort()
	var median: float = float(sorted[sorted.size() / 2])
	var limit := maxf(median * 6.0, 0.0001)
	var result := AABB()
	var first := true
	for b in boxes:
		var d := maxf(b.size.x, maxf(b.size.y, b.size.z))
		if d > limit:
			continue
		if first:
			result = b
			first = false
		else:
			result = result.merge(b)
	return result


## True combined bounds of every visual, no outlier filtering.
func model_bounds_full(root: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for v in _visuals(root):
		var vi := v as VisualInstance3D
		var xf := vi.global_transform if vi.is_inside_tree() else vi.transform
		var b: AABB = xf * vi.get_aabb()
		if first:
			result = b
			first = false
		else:
			result = result.merge(b)
	return result


func _visuals(node: Node) -> Array:
	var out := []
	if node is VisualInstance3D:
		out.append(node)
	for child in node.get_children():
		out += _visuals(child)
	return out


## Wave 3 AAA PBR finish pass for all 16 drones:
## Preserves every authored texture and palette while elevating material response
## under hangar HDRI and outdoor sunlight (3K clearcoat carbon, machined alloy
## motor bells/hardware, deep anti-reflective camera optics, anisotropic filtering).
static func _enhance_drone_pbr_finish(model: Node3D, _index: int) -> void:
	if model == null:
		return
	var src_glb := str(model.get_meta("source_glb", ""))
	var pbr_cache := _get_model_mat_bucket(src_glb, "pbr")
	for ch in model.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if mi.material_override != null:
			# Rotor tints cover all surfaces. Keeping hidden per-surface materials
			# here leaves stale renderer dependencies when the model is released.
			for surface in mi.get_surface_override_material_count():
				if mi.get_surface_override_material(surface) != null:
					mi.set_surface_override_material(surface, null)
			continue
		var mname := String(mi.name).to_lower()
		if mname.contains("propblurdisk"):
			continue
		for s in range(mi.mesh.get_surface_count()):
			var src := mi.get_surface_override_material(s)
			if src == null:
				src = mi.mesh.surface_get_material(s)
			if not (src is StandardMaterial3D):
				continue
			var sm := src as StandardMaterial3D
			if sm.get_meta("pbr_finish_v3", false):
				if mi.mesh.get_surface_count() == 1:
					mi.material_override = sm
					mi.set_surface_override_material(0, null)
				continue
			var rname := String(sm.resource_name).to_lower()
			var key := mname + " " + rname
			var is_lens_rim := key.contains("lens_ring") or key.contains("lensring") \
					or key.contains("lensrim") or key.contains("lens_rim") \
					or key.contains("lens_barrel") or key.contains("lensbarrel") \
					or key.contains("lens_hood") or key.contains("lenshood") \
					or key.contains("lens_cap") or key.contains("lenscap") \
					or key.contains("bezel")
			var is_irst_glass := key.contains("irst") and (key.contains("lens") or key.contains("glass") or key.contains("optic"))
			var is_motor_bell := key.contains("motorbell") or key.contains("motor_bell") \
					or key.contains("_bell") or key.contains("bell_")
			var bucket := "default"
			if (not is_lens_rim and (key.contains("lens") or key.contains("glass") or key.contains("optic") or key.contains("canopy"))) \
					or is_irst_glass:
				bucket = "glass"
			elif is_warhead_mesh_name(mname):
				if key.contains("detonator") or key.contains("pjeza") or key.contains("fuze") or key.contains("copper") or key.contains("collar") or key.contains("steel") or key.contains("provoloka"):
					bucket = "wh_metal"
				elif key.contains("styazka") or key.contains("izolenta") or key.contains("strap"):
					bucket = "wh_strap"
				elif _index == 13 and sm.albedo_texture == null and sm.albedo_color.g > sm.albedo_color.r * 1.4:
					bucket = "wh_wraith"
				else:
					bucket = "wh_body"
			elif key.contains("motor") or is_motor_bell or key.contains("alu") or key.contains("metal") or key.contains("steel") or key.contains("nozzle") or key.contains("turbine") or key.contains("brass") or key.contains("titanium") or key.contains("bolt") or key.contains("screw") or key.contains("shaft"):
				bucket = "metal"
			elif key.contains("carbon") or key.contains("frame") or key.contains("arm") or key.contains("plate"):
				bucket = "carbon"
			elif key.contains("prop") or key.contains("blade") or key.contains("rotor"):
				bucket = "prop"
			var cache_key := "%d:%s" % [sm.get_instance_id(), bucket]
			var dup := pbr_cache.get(cache_key, null) as StandardMaterial3D
			if dup == null:
				dup = sm.duplicate() as StandardMaterial3D
				if dup == null:
					continue
				dup.set_meta("pbr_finish_v3", true)
				dup.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				match bucket:
					"glass":
						dup.roughness = minf(dup.roughness, 0.06)
						dup.metallic = maxf(dup.metallic, 0.14)
						dup.metallic_specular = 0.85
						dup.clearcoat_enabled = true
						dup.clearcoat = 0.90
						dup.clearcoat_roughness = 0.04
					"wh_metal":
						dup.metallic = clampf(maxf(dup.metallic, 0.82), 0.78, 0.94)
						dup.roughness = clampf(dup.roughness, 0.24, 0.36)
						dup.metallic_specular = 0.68
					"wh_strap":
						dup.metallic = 0.04
						dup.roughness = clampf(dup.roughness, 0.62, 0.82)
					"wh_body", "wh_wraith":
						dup.metallic = clampf(minf(dup.metallic, 0.34), 0.20, 0.34)
						dup.roughness = clampf(dup.roughness, 0.36, 0.50)
						dup.metallic_specular = 0.52
						dup.clearcoat_enabled = true
						dup.clearcoat = 0.16
						dup.clearcoat_roughness = 0.34
						if bucket == "wh_wraith":
							dup.albedo_color = Color(0.18, 0.22, 0.13)
					"metal":
						dup.metallic = maxf(dup.metallic, 0.80)
						dup.roughness = clampf(dup.roughness, 0.22, 0.38)
						dup.metallic_specular = maxf(dup.metallic_specular, 0.62)
					"carbon":
						dup.roughness = clampf(dup.roughness, 0.30, 0.46)
						dup.metallic = clampf(maxf(dup.metallic, 0.22), 0.18, 0.42)
						dup.clearcoat_enabled = true
						dup.clearcoat = 0.34
						dup.clearcoat_roughness = 0.20
					"prop":
						dup.roughness = clampf(dup.roughness, 0.32, 0.48)
						dup.metallic_specular = maxf(dup.metallic_specular, 0.45)
					_:
						dup.metallic_specular = maxf(dup.metallic_specular, 0.34)
				pbr_cache[cache_key] = dup
			if mi.mesh.get_surface_count() == 1:
				mi.material_override = dup
				mi.set_surface_override_material(0, null)
			else:
				mi.set_surface_override_material(s, dup)
