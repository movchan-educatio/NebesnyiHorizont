class_name QualityManager
extends RefCounted

## Unified Graphics Quality Manager for Mobile/iOS (mobile renderer) and
## Windows/Desktop (Forward+ renderer).
##
## Desktop supports 5 profiles: Performance, Balanced, High, Ultra, and Custom,
## while preserving backward compatibility with legacy 0/1/2 (LOW/MEDIUM/HIGH)
## presets and keeping Mobile/iOS strictly safe (no SSAO/SSIL/SSR/SDFGI/VolFog).

enum Level {LOW, MEDIUM, HIGH}

const NAMES := ["НИЗЬКА", "СЕРЕДНЯ", "ВИСОКА"]
const DESCRIPTIONS := [
	"Максимум FPS: 75% 3D, Bilinear, без SSAO, тіні 75 м, оптимізовані LOD",
	"Баланс ПК: 85–90% 3D, FXAA, адаптивна якість на iGPU, тіні 120–165 м",
	"ПК Висока/Ультра: 100% 3D, FXAA/MSAA, SSAO/SSIL, тіні 220–300 м, повна деталізація",
]

## Legacy baseline per-preset dictionaries (used by Mobile and as desktop fallbacks).
const PRESETS := {
	Level.LOW: {
		"scale_3d": 0.67, "min_scale": 0.45, "max_scale": 0.78,
		"adaptive": false, "target_fps": 60.0,
		"physics_hz": 60,
		"static_sky": true,
		"scaling": "bilinear",
		"fsr_sharpness": 0.28, "msaa": 0, "fxaa": false,
		"ssao": false, "ssao_quality": RenderingServer.ENV_SSAO_QUALITY_VERY_LOW,
		"ssil": false, "volumetric_fog": false, "glow": false,
		"shadows": true, "shadow_splits": 2, "shadow_distance": 90.0,
		"shadow_atlas": 1024, "soft_shadow": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"grass_count": 1400, "grass_range": 18.0,
		"veg_range": 560.0, "veg_density": 0.5, "mesh_lod": 1.8,
		"world_detail_factor": 0.25, "grass_tuft_mult": 0.35,
		"ground_detail_level": 0, "far_grass_mult": 0.30,
		"motion_blur": 0.0,
	},
	Level.MEDIUM: {
		"scale_3d": 0.88, "min_scale": 0.62, "max_scale": 0.95,
		"adaptive": false, "target_fps": 60.0,
		"physics_hz": 60,
		"static_sky": true,
		"scaling": "bilinear",
		"fsr_sharpness": 0.25, "msaa": 0, "fxaa": true,
		"ssao": true, "ssao_quality": RenderingServer.ENV_SSAO_QUALITY_VERY_LOW,
		"ssao_radius": 1.25, "ssao_intensity": 1.35,
		"ssil": false, "volumetric_fog": false, "glow": true,
		"shadows": true, "shadow_splits": 4, "shadow_distance": 170.0,
		"shadow_atlas": 2048, "soft_shadow": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"grass_count": 3000, "grass_range": 28.0,
		"veg_range": 840.0, "veg_density": 0.68, "mesh_lod": 1.0,
		"world_detail_factor": 0.35, "grass_tuft_mult": 0.50,
		"ground_detail_level": 1, "far_grass_mult": 0.45,
		"motion_blur": 0.0,
	},
	Level.HIGH: {
		"scale_3d": 1.0, "min_scale": 1.0, "max_scale": 1.0,
		"adaptive": false, "target_fps": 60.0,
		"physics_hz": 60,
		"scaling": "fsr",
		"fsr_sharpness": 0.22, "msaa": 0, "fxaa": true,
		"ssao": true, "ssao_quality": RenderingServer.ENV_SSAO_QUALITY_LOW,
		"ssao_radius": 1.40, "ssao_intensity": 1.55,
		"ssil": true, "ssil_quality": RenderingServer.ENV_SSIL_QUALITY_LOW,
		"ssil_radius": 4.0, "ssil_intensity": 0.72,
		"volumetric_fog": true, "volumetric_density": 0.0012, "glow": true,
		"shadows": true, "shadow_splits": 4, "shadow_distance": 240.0,
		"shadow_atlas": 2048, "soft_shadow": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"grass_count": 3800, "grass_range": 36.0,
		"veg_range": 1020.0, "veg_density": 0.78, "mesh_lod": 0.75,
		"world_detail_factor": 0.42, "grass_tuft_mult": 0.58,
		"ground_detail_level": 1, "far_grass_mult": 0.55,
		"static_sky": true,
		"motion_blur": 0.0,
	},
}


static var _last_shadow_settings: Array = []


static func level() -> int:
	var env := OS.get_environment("DRONE_QUALITY").strip_edges().to_lower()
	match env:
		"low", "performance", "0":
			return Level.LOW
		"medium", "balanced", "1":
			return Level.MEDIUM
		"high", "ultra", "2":
			return Level.HIGH
		"ufds", "3":
			return Level.HIGH
		"competitive", "120fps", "120", "4", \
				"smooth", "smooth60", "60", "5", \
				"lowspec", "flat", "6":
			return Level.LOW
	var g := Engine.get_main_loop() as SceneTree
	if g != null and g.root.has_node("Graphics"):
		var raw_settings = g.root.get_node("Graphics").get("graphics_settings")
		var settings: Dictionary = raw_settings if raw_settings is Dictionary else {}
		if settings.has("quality"):
			var q := int(settings["quality"])
			if q > Level.HIGH:
				q = Level.HIGH if q == 3 else Level.LOW
			return clampi(q, Level.LOW, Level.HIGH)
	return Level.LOW


static func get_active_level() -> int:
	return level()


static func is_mobile_renderer() -> bool:
	return RenderingServer.get_current_rendering_method() == "mobile" \
			or MenuUI.is_mobile_ui() or OS.has_feature("mobile") \
			or OS.has_feature("ios") or OS.get_name() == "iOS"


static func is_eco_mode() -> bool:
	var env := OS.get_environment("DRONE_ECO_MODE").strip_edges().to_lower()
	if env in ["1", "true", "yes", "on"]:
		return true
	if env in ["0", "false", "no", "off"]:
		return false
	var g := Engine.get_main_loop() as SceneTree
	if g != null and g.root.has_node("Graphics"):
		var gfx := g.root.get_node("Graphics")
		if gfx.has_method("is_eco_mode") and bool(gfx.call("is_eco_mode")):
			return true
		var raw_settings = gfx.get("graphics_settings")
		if raw_settings is Dictionary:
			var settings := raw_settings as Dictionary
			if bool(settings.get("eco_mode", false)) or int(settings.get("fps_limit", 60)) == 45:
				return true
	return false


static func level_name_ua(lvl: int) -> String:
	return NAMES[clampi(lvl, 0, NAMES.size() - 1)]


static func level_name(lvl: int) -> String:
	return MenuUI.translate_text(level_name_ua(lvl))


static func target_fps_cap() -> int:
	return 45 if is_eco_mode() else 60


static func _desktop_settings() -> Dictionary:
	var g := Engine.get_main_loop() as SceneTree
	if g != null and g.root.has_node("Graphics"):
		var raw_settings = g.root.get_node("Graphics").get("graphics_settings")
		if raw_settings is Dictionary:
			return raw_settings as Dictionary
	return {}


static func _is_integrated_desktop_gpu() -> bool:
	if is_mobile_renderer() or DisplayServer.get_name() == "headless":
		return false
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	if adapter.is_empty():
		return false
	if adapter.contains("nvidia") or adapter.contains("geforce") \
			or adapter.contains("rtx") or adapter.contains("gtx") \
			or adapter.contains("quadro") or adapter.contains("radeon rx") \
			or adapter.contains("intel(r) arc") or adapter.contains("apple m"):
		return false
	return adapter.contains("intel") or adapter.contains("uhd") or adapter.contains("hd graphics") \
			or adapter.contains("iris") or adapter.contains("vega") or adapter.contains("llvmpipe") \
			or adapter.contains("swiftshader") or adapter.contains("microsoft basic") \
			or adapter.contains("radeon")


static func pc_profile() -> String:
	var env := OS.get_environment("DRONE_QUALITY").strip_edges().to_lower()
	if not env.is_empty():
		match env:
			"ultra", "3":
				return "ultra"
			"high", "2":
				return "high"
			"medium", "balanced", "1":
				return "balanced"
			"low", "performance", "0":
				return "performance"
	var s := _desktop_settings()
	var p := str(s.get("pc_profile", "")).strip_edges().to_lower()
	if p in ["performance", "balanced", "high", "ultra", "custom"]:
		return p
	match level():
		Level.LOW: return "performance"
		Level.HIGH: return "high"
		_: return "balanced"


static func params() -> Dictionary:
	var p: Dictionary = PRESETS[level()].duplicate(true)
	var eco := is_eco_mode()
	p["eco_mode"] = eco
	p["fog"] = true
	p["reflections"] = 1
	p["water_quality"] = 1
	p["grass_quality"] = 2
	p["particles"] = 1
	p["texture_quality"] = 2
	p["fpv_optics"] = not eco
	p["view_distance"] = 1.0
	var mobile := is_mobile_renderer()
	if mobile:
		p["mobile_profile"] = true
		p["scaling"] = "bilinear"
		var mobile_target := 45.0 if eco else 60.0
		match level():
			Level.LOW:
				p.merge({"scale_3d": 0.67, "min_scale": 0.45, "max_scale": 0.80,
					"fsr_sharpness": 0.85,
					"adaptive": true, "target_fps": mobile_target,
					"grass_count": 1100, "grass_range": 18.0, "grass_quality": 1,
					"veg_range": 520.0, "veg_density": 0.48, "mesh_lod": 1.8,
					"shadow_splits": 2, "shadow_distance": 85.0, "shadow_atlas": 1024,
					"soft_shadow": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
					"water_quality": 0, "reflections": 1, "particles": 0,
					"ssao": false, "ssil": false, "volumetric_fog": false,
					"glow": false, "fxaa": false}, true)
			Level.MEDIUM:
				p.merge({"scale_3d": 0.75, "min_scale": 0.55, "max_scale": 0.82,
					"adaptive": true, "target_fps": mobile_target,
					"grass_count": 1600, "grass_range": 22.0, "grass_quality": 2,
					"veg_range": 680.0, "veg_density": 0.60, "mesh_lod": 1.35,
					"shadow_splits": 2, "shadow_distance": 115.0, "shadow_atlas": 1024,
					"soft_shadow": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
					"msaa": Viewport.MSAA_DISABLED, "water_quality": 1, "reflections": 1,
					"ssao": false, "ssil": false, "volumetric_fog": false,
					"glow": false, "fxaa": false}, true)
			Level.HIGH:
				p.merge({"scale_3d": 0.80, "min_scale": 0.58, "max_scale": 0.86,
					"adaptive": true, "target_fps": mobile_target,
					"grass_count": 2100, "grass_range": 26.0, "grass_quality": 2,
					"veg_range": 780.0, "veg_density": 0.70, "mesh_lod": 1.15,
					"shadow_splits": 2, "shadow_distance": 135.0, "shadow_atlas": 1024,
					"soft_shadow": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
					"msaa": Viewport.MSAA_DISABLED, "water_quality": 2, "reflections": 2,
					"ssao": false, "ssil": false, "volumetric_fog": false,
					"glow": false, "fxaa": false}, true)
	else:
		var s := _desktop_settings()
		var prof := pc_profile()
		var is_igpu := _is_integrated_desktop_gpu()
		var env_override := not OS.get_environment("DRONE_QUALITY").strip_edges().is_empty()
		p["pc_profile"] = prof
		match prof:
			"performance":
				p.merge({
					"scale_3d": 0.75, "min_scale": 0.55, "max_scale": 0.88,
					"adaptive": true, "scaling": "bilinear",
					"msaa": 0, "fxaa": false,
					"ssao": false, "ssil": false, "volumetric_fog": false, "glow": false,
					"shadows": true, "shadow_splits": 2, "shadow_distance": 75.0,
					"shadow_atlas": 1024, "soft_shadow": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
					"grass_count": 1200, "grass_range": 22.0, "grass_quality": 1,
					"veg_range": 620.0, "veg_density": 0.72, "mesh_lod": 1.65,
					"water_quality": 0, "reflections": 1, "particles": 0,
					"texture_quality": 1, "view_distance": 0.85, "fpv_optics": false,
				}, true)
			"balanced":
				p.merge({
					"scale_3d": 0.80 if is_igpu else 0.90,
					"min_scale": 0.60 if is_igpu else 0.72,
					"max_scale": 0.95 if is_igpu else 1.0,
					"adaptive": is_igpu,
					"scaling": "bilinear" if is_igpu else "fsr",
					"msaa": 0, "fxaa": true,
					"ssao": not is_igpu, "ssao_quality": RenderingServer.ENV_SSAO_QUALITY_VERY_LOW,
					"ssil": false, "volumetric_fog": false, "glow": not is_igpu,
					"shadows": true, "shadow_splits": 2 if is_igpu else 4,
					"shadow_distance": 115.0 if is_igpu else 165.0,
					"shadow_atlas": 1024 if is_igpu else 2048,
					"soft_shadow": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW if is_igpu else RenderingServer.SHADOW_QUALITY_SOFT_LOW,
					"grass_count": 2200 if is_igpu else 3000, "grass_range": 28.0, "grass_quality": 2,
					"veg_range": 780.0 if is_igpu else 880.0, "veg_density": 0.88 if is_igpu else 1.0,
					"mesh_lod": 1.25 if is_igpu else 0.95,
					"water_quality": 1 if is_igpu else 2,
					"reflections": 1 if is_igpu else 2,
					"particles": 1, "texture_quality": 2, "view_distance": 1.0,
					"fpv_optics": not is_igpu,
				}, true)
			"high":
				p.merge({
					"scale_3d": 1.0, "min_scale": 0.80, "max_scale": 1.0,
					"adaptive": false, "scaling": "fsr",
					"msaa": 0, "fxaa": true,
					"ssao": true, "ssao_quality": RenderingServer.ENV_SSAO_QUALITY_LOW,
					"ssao_radius": 1.35, "ssao_intensity": 1.45,
					"ssil": false, "volumetric_fog": false, "glow": true,
					"shadows": true, "shadow_splits": 4, "shadow_distance": 220.0,
					"shadow_atlas": 2048, "soft_shadow": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
					"grass_count": 3600, "grass_range": 38.0, "grass_quality": 3,
					"veg_range": 1040.0, "veg_density": 1.05, "mesh_lod": 0.75,
					"water_quality": 2, "reflections": 2, "particles": 2,
					"texture_quality": 2, "view_distance": 1.1, "fpv_optics": true,
				}, true)
			"ultra":
				p.merge({
					"scale_3d": 1.0, "min_scale": 0.85, "max_scale": 1.0,
					"adaptive": false, "scaling": "fsr",
					"msaa": 1, "fxaa": false,
					"ssao": true, "ssao_quality": RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
					"ssao_radius": 1.45, "ssao_intensity": 1.60,
					"ssil": true, "ssil_quality": RenderingServer.ENV_SSIL_QUALITY_LOW,
					"ssil_radius": 4.2, "ssil_intensity": 0.75,
					"volumetric_fog": true, "volumetric_density": 0.0012, "glow": true,
					"shadows": true, "shadow_splits": 4, "shadow_distance": 300.0,
					"shadow_atlas": 4096, "soft_shadow": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
					"grass_count": 4600, "grass_range": 48.0, "grass_quality": 3,
					"veg_range": 1280.0, "veg_density": 1.15, "mesh_lod": 0.55,
					"water_quality": 2, "reflections": 2, "particles": 2,
					"texture_quality": 3, "view_distance": 1.25, "fpv_optics": true,
				}, true)
		if not env_override and not s.is_empty():
			var user_res := clampf(float(s.get("resolution", "100")) / 100.0, 0.5, 1.0)
			p["scale_3d"] = user_res
			if bool(s.get("dynamic_resolution", p["adaptive"])):
				p["adaptive"] = true
				p["min_scale"] = minf(user_res, clampf(user_res - 0.20, 0.50, 0.85))
				p["max_scale"] = maxf(user_res, minf(user_res + 0.12, 1.0))
			else:
				p["adaptive"] = false
				p["min_scale"] = user_res
				p["max_scale"] = user_res
			var um := str(s.get("upscaling_mode", p.get("scaling", "bilinear"))).to_lower()
			if um in ["bilinear", "fsr1", "fsr", "fsr2"]:
				p["scaling"] = "fsr" if um == "fsr1" else um
			var aa := str(s.get("aa_mode", "off")).to_lower()
			match aa:
				"fxaa":
					p["fxaa"] = true
					p["msaa"] = Viewport.MSAA_DISABLED
				"msaa_2x":
					p["fxaa"] = false
					p["msaa"] = Viewport.MSAA_2X
				"msaa_4x":
					p["fxaa"] = false
					p["msaa"] = Viewport.MSAA_4X
				_:
					p["fxaa"] = false
					p["msaa"] = Viewport.MSAA_DISABLED
			var sh_tier := int(s.get("shadows", 1))
			if sh_tier <= 0:
				p["shadows"] = false
			else:
				p["shadows"] = true
				match sh_tier:
					1:
						p["shadow_splits"] = 2
						p["shadow_atlas"] = 1024
						p["soft_shadow"] = RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW
					2:
						p["shadow_splits"] = 2 if is_igpu else 4
						p["shadow_atlas"] = 1024 if is_igpu else 2048
						p["soft_shadow"] = RenderingServer.SHADOW_QUALITY_SOFT_LOW
					3:
						p["shadow_splits"] = 4
						p["shadow_atlas"] = 2048
						p["soft_shadow"] = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
					_:
						p["shadow_splits"] = 4
						p["shadow_atlas"] = 4096
						p["soft_shadow"] = RenderingServer.SHADOW_QUALITY_SOFT_HIGH
			var user_sdist := float(s.get("shadow_distance", 0.0))
			if user_sdist > 20.0:
				p["shadow_distance"] = clampf(user_sdist, 50.0, 360.0)
			var user_lod := float(s.get("lod_detail", 0.0))
			if user_lod > 0.1:
				p["mesh_lod"] = clampf(user_lod, 0.45, 2.6)
			p["view_distance"] = clampf(float(s.get("view_distance", p["view_distance"])), 0.65, 1.35)
			p["veg_range"] = float(p["veg_range"]) * float(p["view_distance"])
			p["veg_density"] = clampf(float(s.get("vegetation_density", p["veg_density"])), 0.45, 1.25)
			p["grass_quality"] = clampi(int(s.get("grass_quality", p["grass_quality"])), 0, 3)
			if int(p["grass_quality"]) == 0:
				p["grass_count"] = 0
				p["grass_range"] = 0.0
			else:
				var gmults := [0.0, 0.65, 1.0, 1.35]
				var gmult := float(gmults[int(p["grass_quality"])])
				p["grass_range"] = clampf(float(p["grass_range"]) * gmult, 14.0, 56.0)
			p["water_quality"] = clampi(int(s.get("water_quality", p["water_quality"])), 0, 2)
			p["reflections"] = clampi(int(s.get("reflections", p["reflections"])), 0, 2)
			p["ssao"] = bool(s.get("ssao", p["ssao"]))
			p["ssil"] = bool(s.get("ssil", p["ssil"]))
			p["fog"] = bool(s.get("fog", true))
			p["volumetric_fog"] = bool(s.get("volumetric_fog", p["volumetric_fog"]))
			p["glow"] = bool(s.get("glow", p["glow"]))
			p["particles"] = clampi(int(s.get("particles", p["particles"])), 0, 2)
			p["motion_blur"] = clampf(float(s.get("motion_blur", 0.0)), 0.0, 0.75)
			p["fpv_optics"] = bool(s.get("fpv_optics", p["fpv_optics"]))
			p["texture_quality"] = clampi(int(s.get("texture_quality", p["texture_quality"])), 0, 3)
		var fps_cap := int(s.get("fps_limit", 60))
		if fps_cap > 0:
			p["target_fps"] = float(fps_cap)
		else:
			var disp_hz := DisplayServer.screen_get_refresh_rate()
			p["target_fps"] = clampf(disp_hz if disp_hz >= 30.0 else 60.0, 60.0, 144.0)
	if is_eco_mode():
		var eco_scale := 0.75
		var eco_min := 0.60
		var eco_max := 0.75
		match level():
			Level.MEDIUM:
				eco_scale = 0.78
				eco_min = 0.65
				eco_max = 0.80
			Level.HIGH:
				eco_scale = 0.82
				eco_min = 0.70
				eco_max = 0.85
		p.merge({
			"eco_mode": true,
			"scale_3d": eco_scale,
			"min_scale": eco_min,
			"max_scale": eco_max,
			"adaptive": mobile,
			"target_fps": 45.0,
			"msaa": Viewport.MSAA_DISABLED,
			"fxaa": false,
			"ssao": false,
			"ssil": false,
			"volumetric_fog": false,
			"glow": false,
			"motion_blur": 0.0,
			"fpv_optics": false,
			"reflections": 1,
			"particles": 0,
			"shadow_splits": 2,
			"shadow_atlas": 1024,
			"shadow_distance": minf(float(p.get("shadow_distance", 90.0)), 80.0),
			"soft_shadow": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
			"grass_count": int(float(p.get("grass_count", 1400)) * 0.65),
			"grass_range": float(p.get("grass_range", 20.0)) * 0.80,
			"veg_range": float(p.get("veg_range", 600.0)) * 0.80,
			"mesh_lod": float(p.get("mesh_lod", 1.0)) + 0.35,
			"world_detail_factor": float(p.get("world_detail_factor", 0.35)) * 0.75,
		}, true)
	if OS.has_environment("QA_NO_FOG"):
		p = p.duplicate(true)
		p["volumetric_fog"] = false
	if OS.has_environment("QA_NO_SSAO"):
		p = p.duplicate(true)
		p["ssao"] = false
	if OS.has_environment("QA_NO_GLOW"):
		p = p.duplicate(true)
		p["glow"] = false
	var qa_veg := OS.get_environment("QA_VEG_RANGE")
	if not qa_veg.is_empty():
		p = p.duplicate(true)
		p["veg_range"] = float(qa_veg)
	if OS.has_environment("QA_NO_SHADOW"):
		p = p.duplicate(true)
		p["shadows"] = false
	if eco:
		p["target_fps"] = 45.0
	if OS.has_environment("QA_NO_GRASS"):
		p = p.duplicate(true)
		p["grass_count"] = 0
	var qa_splits := OS.get_environment("QA_SHADOW_SPLITS")
	if not qa_splits.is_empty():
		p = p.duplicate(true)
		p["shadow_splits"] = int(qa_splits)
	return p


static func get_value(key: String, fallback: Variant = null) -> Variant:
	return params().get(key, fallback)


static func scaling_mode() -> Viewport.Scaling3DMode:
	var env := OS.get_environment("QA_SCALING_MODE").to_lower()
	if env == "fsr2":
		return Viewport.SCALING_3D_MODE_FSR2
	if env == "bilinear":
		return Viewport.SCALING_3D_MODE_BILINEAR
	if env == "fsr":
		return Viewport.SCALING_3D_MODE_FSR
	if RenderingServer.get_current_rendering_method() == "mobile":
		return Viewport.SCALING_3D_MODE_BILINEAR
	var mode_str := String(params().get("scaling", "bilinear")).to_lower()
	if mode_str == "fsr2":
		return Viewport.SCALING_3D_MODE_FSR2
	if mode_str == "bilinear":
		return Viewport.SCALING_3D_MODE_BILINEAR
	return Viewport.SCALING_3D_MODE_FSR


static func apply_viewport(vp: Viewport) -> void:
	if vp == null:
		return
	var p := params()
	var scale: float = p["scale_3d"]
	var forced := OS.get_environment("QA_FORCE_SCALE")
	if not forced.is_empty():
		scale = clampf(float(forced), 0.25, 1.0)
	if scale < 0.999:
		vp.scaling_3d_mode = scaling_mode()
		vp.scaling_3d_scale = scale
		vp.fsr_sharpness = p["fsr_sharpness"]
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 1.0
	vp.msaa_2d = Viewport.MSAA_DISABLED
	vp.msaa_3d = int(p["msaa"]) as Viewport.MSAA
	var use_fxaa: bool = bool(p["fxaa"]) and not OS.has_environment("QA_NO_FXAA")
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if use_fxaa \
			else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = false
	vp.mesh_lod_threshold = float(p["mesh_lod"])
	vp.use_occlusion_culling = true
	if not is_mobile_renderer():
		var tq := clampi(int(p.get("texture_quality", 2)), 0, 3)
		var mip_biases := [0.90, 0.35, 0.0, -0.25]
		vp.texture_mipmap_bias = float(mip_biases[tq])
		RenderingServer.environment_set_ssao_quality(p["ssao_quality"], true, 0.5, 2, 50.0, 300.0)
		RenderingServer.environment_set_ssil_quality(
				p.get("ssil_quality", RenderingServer.ENV_SSIL_QUALITY_LOW),
				true, 0.5, 2, 50.0, 300.0)
		if bool(p["volumetric_fog"]):
			RenderingServer.environment_set_volumetric_fog_volume_size(64, 48)
		else:
			RenderingServer.environment_set_volumetric_fog_volume_size(48, 32)
		RenderingServer.environment_set_volumetric_fog_filter_active(true)
	if DisplayServer.get_name() != "headless":
		var want_measure := bool(p.get("adaptive", false)) \
				or bool(_desktop_settings().get("perf_overlay", false))
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), want_measure)
	var shadow_settings := [p["shadow_atlas"], p["soft_shadow"]]
	if not is_mobile_renderer() or shadow_settings != _last_shadow_settings:
		_last_shadow_settings = shadow_settings
		RenderingServer.directional_shadow_atlas_set_size(int(p["shadow_atlas"]), true)
		RenderingServer.directional_soft_shadow_filter_set_quality(p["soft_shadow"])
		RenderingServer.positional_soft_shadow_filter_set_quality(p["soft_shadow"])


static var _static_sky_materials: Dictionary = {}

const SKY_PANORAMA_HI := "res://Assets/textures/sky_mountains_golden.png"
const SKY_PANORAMA_COMPACT := "res://Assets/textures/sky_static_golden.png"
const DAYLIGHT_SUN_COLOR := Color(1.0, 0.957, 0.878, 1.0)
const DAYLIGHT_SUN_ENERGY := 1.85
const DAYLIGHT_FOG_COLOR := Color(0.722, 0.812, 0.878, 1.0)
const DAYLIGHT_SKY_CONTRIBUTION := 0.80
const DAYLIGHT_AMBIENT_ENERGY := 0.78
const DAYLIGHT_CONTRAST := 1.06
const DAYLIGHT_SATURATION := 1.12
const SKY_SUN_AZIMUTH_HI := 118.8
const SKY_SUN_AZIMUTH_COMPACT := 298.8


static func _is_phone_profile() -> bool:
	return OS.get_name() == "iOS" or OS.has_feature("ios") \
			or OS.has_feature("mobile") or OS.has_environment("MOBILE_UI")


static func _use_hi_res_sky() -> bool:
	return level() >= Level.MEDIUM and not _is_phone_profile()


static func _get_static_sky() -> PanoramaSkyMaterial:
	var hi := _use_hi_res_sky()
	var key := "hi" if hi else "compact"
	if not _static_sky_materials.has(key):
		var tex := load(SKY_PANORAMA_HI if hi else SKY_PANORAMA_COMPACT) as Texture2D
		if tex != null:
			var mat := PanoramaSkyMaterial.new()
			mat.panorama = tex
			mat.filter = true
			_static_sky_materials[key] = mat
	return _static_sky_materials.get(key, null)


static func align_sky_to_sun(env: Environment, sun: DirectionalLight3D) -> void:
	if env == null or env.sky == null or sun == null:
		return
	if not env.sky.has_meta("lowspec_sky_sun_azimuth"):
		return
	var az := float(env.sky.get_meta("lowspec_sky_sun_azimuth"))
	env.sky_rotation.y = deg_to_rad(sun.rotation_degrees.y - az)


static func _apply_static_sky(env: Environment) -> void:
	if env == null or env.sky == null:
		return
	var hi := _use_hi_res_sky()
	var mat := _get_static_sky()
	if mat == null:
		return
	var sun_az := SKY_SUN_AZIMUTH_HI if hi else SKY_SUN_AZIMUTH_COMPACT
	if not env.sky.has_meta("lowspec_sky_backup"):
		env.sky.set_meta("lowspec_sky_backup", env.sky.sky_material)
		env.sky.set_meta("lowspec_sky_process", env.sky.process_mode)
		env.sky.set_meta("lowspec_sky_rot", env.sky_rotation)
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 1.08 if _is_phone_profile() else 1.04
	env.sky.sky_material = mat
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky_rotation.y = deg_to_rad(52.0 - sun_az)
	env.sky.set_meta("lowspec_sky_sun_azimuth", sun_az)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.68, 0.78, 0.90)
	env.ambient_light_sky_contribution = DAYLIGHT_SKY_CONTRIBUTION
	env.ambient_light_energy = DAYLIGHT_AMBIENT_ENERGY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY


static func apply_daylight_preset(env: Environment, sun: DirectionalLight3D = null) -> void:
	if env != null:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_color = Color(0.68, 0.78, 0.90, 1.0)
		env.ambient_light_sky_contribution = DAYLIGHT_SKY_CONTRIBUTION
		env.ambient_light_energy = DAYLIGHT_AMBIENT_ENERGY
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		env.tonemap_white = 6.2
		env.tonemap_exposure = 1.06 if is_mobile_renderer() else 1.03
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_light_color = DAYLIGHT_FOG_COLOR
		env.fog_light_energy = 1.0
		env.fog_density = 0.00024
		env.fog_aerial_perspective = 0.62
		env.fog_sky_affect = 0.22
		env.fog_sun_scatter = 0.25
		env.fog_height = 18.0
		env.fog_height_density = 0.0018
		env.adjustment_enabled = true
		env.adjustment_brightness = 1.02
		env.adjustment_contrast = DAYLIGHT_CONTRAST
		env.adjustment_saturation = DAYLIGHT_SATURATION
	if sun != null:
		sun.light_color = DAYLIGHT_SUN_COLOR
		sun.light_energy = DAYLIGHT_SUN_ENERGY


static func apply_selective_glow(env: Environment, allow_glow: bool) -> void:
	if env == null:
		return
	env.glow_enabled = allow_glow
	if not allow_glow:
		return
	env.glow_normalized = true
	env.set_glow_level(0, 0.70)
	env.set_glow_level(1, 0.85)
	env.set_glow_level(2, 0.45)
	env.set_glow_level(3, 0.18)
	env.set_glow_level(4, 0.05)
	env.set_glow_level(5, 0.0)
	env.set_glow_level(6, 0.0)
	env.glow_bloom = 0.0
	env.glow_intensity = 0.44
	env.glow_strength = 0.95
	env.glow_hdr_threshold = 1.42
	env.glow_hdr_scale = 1.85
	env.glow_hdr_luminance_cap = 16.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN


## Authoritative post-grade screen-space & desktop feature enforcement.
## Called at the end of per-map atmosphere grading so Mobile/iOS always obeys
## Hard Rule 1 while Desktop High/Ultra/Custom enable SSAO/SSIL/VolumetricFog/Glow cleanly.
static func apply_post_grade_effects(env: Environment, sun: DirectionalLight3D = null) -> void:
	if env == null:
		return
	var p := params()
	var mobile := is_mobile_renderer()
	var eco := is_eco_mode()
	env.sdfgi_enabled = false
	env.ssr_enabled = false
	var allow_fog := bool(p.get("fog", true))
	if not allow_fog:
		env.fog_enabled = false
	var refl_lvl := clampi(int(p.get("reflections", 1)), 0, 2)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if refl_lvl == 0 \
			else Environment.REFLECTION_SOURCE_SKY
	if mobile or eco:
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.volumetric_fog_enabled = false
		env.volumetric_fog_density = 0.0
		if sun != null:
			sun.light_volumetric_fog_energy = 0.0
		apply_selective_glow(env, (not eco) and bool(p.get("glow", false)) and level() >= Level.MEDIUM)
		return
	env.ssao_enabled = bool(p.get("ssao", false))
	if env.ssao_enabled:
		env.ssao_radius = float(p.get("ssao_radius", 1.35))
		env.ssao_intensity = float(p.get("ssao_intensity", 1.45))
		env.ssao_power = 1.5
		env.ssao_detail = 0.55
		env.ssao_horizon = 0.06
	env.ssil_enabled = bool(p.get("ssil", false))
	if env.ssil_enabled:
		env.ssil_radius = float(p.get("ssil_radius", 4.2))
		env.ssil_intensity = float(p.get("ssil_intensity", 0.75))
	var want_vf := bool(p.get("volumetric_fog", false)) and allow_fog
	env.volumetric_fog_enabled = want_vf
	if want_vf:
		env.volumetric_fog_density = float(p.get("volumetric_density", 0.0012))
		env.volumetric_fog_length = 650.0
		env.volumetric_fog_albedo = env.fog_light_color
		env.volumetric_fog_anisotropy = 0.60
		env.volumetric_fog_sky_affect = 0.12
		if sun != null:
			sun.light_volumetric_fog_energy = 2.6
	else:
		env.volumetric_fog_density = 0.0
		if sun != null:
			sun.light_volumetric_fog_energy = 0.0
	apply_selective_glow(env, bool(p.get("glow", false)))


static func apply_environment(env: Environment) -> void:
	if env == null:
		return
	var p := params()
	var mobile := is_mobile_renderer()
	var eco := is_eco_mode()
	if mobile or eco:
		p["ssao"] = false
		p["ssil"] = false
		p["volumetric_fog"] = false
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.volumetric_fog_enabled = false
		env.sdfgi_enabled = false
		env.ssr_enabled = false
	_apply_static_sky(env)
	apply_daylight_preset(env)
	apply_post_grade_effects(env)
	if OS.has_environment("QA_SKY_INCREMENTAL") and env.sky != null:
		env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	if OS.has_environment("QA_FLAT_SKY"):
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.45, 0.62, 0.85)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.55, 0.60, 0.70)
		env.ambient_light_energy = 0.6
		env.reflected_light_source = Environment.REFLECTION_SOURCE_BG


static func apply_sun(sun: DirectionalLight3D) -> void:
	if sun == null:
		return
	var p := params()
	sun.shadow_enabled = bool(p.get("shadows", true)) and not OS.has_environment("QA_NO_SHADOW")
	sun.shadow_bias = 0.028
	sun.shadow_normal_bias = 1.15
	var d := float(p["shadow_distance"])
	sun.directional_shadow_max_distance = d
	var cur_lvl := level()
	var near_m := 24.0 if cur_lvl == Level.LOW else 28.0
	var two_split_1 := clampf(near_m / maxf(d, 1.0), 0.16, 0.36)
	match int(p["shadow_splits"]):
		1:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		2:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_split_1 = two_split_1
		_:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_split_1 = clampf(16.0 / maxf(d, 1.0), 0.08, 0.24)
			sun.directional_shadow_split_2 = clampf(54.0 / maxf(d, 1.0), 0.26, 0.52)
			sun.directional_shadow_split_3 = clampf(120.0 / maxf(d, 1.0), 0.56, 0.85)
	var is_mobile_sun := is_mobile_renderer() or is_eco_mode() or _is_integrated_desktop_gpu()
	if cur_lvl == Level.HIGH and not is_mobile_sun:
		sun.directional_shadow_blend_splits = true
		sun.shadow_blur = 1.15
		sun.directional_shadow_fade_start = 0.85
	else:
		sun.directional_shadow_blend_splits = (cur_lvl == Level.MEDIUM and not is_mobile_sun)
		sun.directional_shadow_fade_start = 0.82
		sun.shadow_blur = 0.85 if is_mobile_sun else 1.10


static func apply_to_scene(scene_root: Node, _override_lvl: int = -1) -> void:
	if scene_root == null or not scene_root.is_inside_tree():
		return
	apply_viewport(scene_root.get_viewport())
	var world_env := scene_root.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null:
		apply_environment(world_env.environment)
	var sun := scene_root.get_node_or_null("Sun") as DirectionalLight3D
	if sun == null:
		sun = scene_root.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun != null:
		sun.light_color = DAYLIGHT_SUN_COLOR
		sun.light_energy = DAYLIGHT_SUN_ENERGY
	apply_sun(sun)
	var cam := scene_root.get_node_or_null("Drone/FPVCamera") as Camera3D
	if cam != null and cam.environment != null:
		apply_environment(cam.environment)
	var p := params()
	var allow_probes := int(p.get("reflections", 1)) >= 2 and not is_eco_mode()
	for rp_n in scene_root.find_children("*", "ReflectionProbe", true, false):
		var rp := rp_n as ReflectionProbe
		if rp != null:
			if rp.has_meta("stagger_probe_target_visible"):
				rp.set_meta("stagger_probe_target_visible", allow_probes)
			if not allow_probes:
				rp.visible = false
	var air_dust := scene_root.get_node_or_null("Drone/FPVCamera/AirDust") as GPUParticles3D
	if air_dust != null:
		var part_lvl := int(p.get("particles", 1))
		air_dust.visible = part_lvl > 0 and not is_eco_mode()
		air_dust.emitting = air_dust.visible
	var tree := scene_root.get_tree()
	var gfx := tree.root.get_node_or_null("Graphics") if tree != null else null
	if gfx != null and gfx.has_method("update_fps_limit"):
		gfx.call("update_fps_limit")
	elif is_eco_mode():
		Engine.max_fps = 45
	var qa_hz := OS.get_environment("DRONE_PHYSICS_HZ")
	if qa_hz.is_empty():
		Engine.physics_ticks_per_second = int(p.get("physics_hz", 120))
	var win := scene_root.get_window()
	if win != null:
		var want_cs := bool(p.get("content_scale", false))
		if want_cs and DisplayServer.screen_get_size().y > 720:
			win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
			win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
			win.content_scale_size = Vector2i(1280, 720)
		elif win.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT:
			win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
			win.content_scale_size = Vector2i(0, 0)
	var allow_grass := (not scene_root.has_meta("disable_procedural_grass")) and int(p.get("grass_quality", 2)) > 0
	var grass := scene_root.get_node_or_null("DenseGrassFoliage") as MultiMeshInstance3D
	if grass != null:
		grass.visible = allow_grass
		grass.visibility_range_end = float(p["grass_range"])
		grass.visibility_range_end_margin = clampf(float(p["grass_range"]) * 0.26, 3.0, 8.0)
		grass.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	var grass_far := scene_root.get_node_or_null("DenseGrassFar") as MultiMeshInstance3D
	if grass_far != null:
		grass_far.visible = allow_grass
		grass_far.visibility_range_end = float(p["grass_range"])
		grass_far.visibility_range_end_margin = clampf(float(p["grass_range"]) * 0.26, 3.0, 8.0)
		grass_far.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_apply_multimesh_visibility_recursive(scene_root, float(p["veg_range"]), float(p["grass_range"]), int(p.get("grass_quality", 2)))
	var governor := scene_root.get_node_or_null("PerformanceGovernor")
	if governor != null and governor.has_method("configure"):
		governor.configure(p)
	if scene_root.has_method("on_quality_applied"):
		scene_root.call("on_quality_applied")
	print("[Quality] preset=", level_name(level()), " profile=", p.get("pc_profile", "mobile"),
			" eco=", is_eco_mode(), " scale3d=", p["scale_3d"], " adaptive=", p.get("adaptive", false))


static func _apply_multimesh_visibility_recursive(root: Node, veg_range: float, grass_range: float, grass_quality: int = 2) -> void:
	if root == null:
		return
	var cur_lvl := level()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if not (node is MultiMeshInstance3D):
			continue
		var mmi := node as MultiMeshInstance3D
		if mmi.name == "DenseGrassFoliage" or mmi.name == "DenseGrassFar":
			continue
		# Static scatter/foliage MultiMeshes never move in physics ticks; disabling
		# physics interpolation eliminates per-frame interpolation warnings & overhead.
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if mmi.has_meta("keep_visibility_range"):
			continue
		if not mmi.has_meta("_base_vis_range_end"):
			mmi.set_meta("_base_vis_range_end", mmi.visibility_range_end)
		var base_vis := float(mmi.get_meta("_base_vis_range_end", 0.0))
		if String(mmi.name).to_lower().contains("grass"):
			if grass_quality <= 0:
				mmi.visible = false
				continue
			mmi.visible = true
			mmi.visibility_range_end = grass_range if base_vis <= 0.0 \
					else minf(base_vis, maxf(grass_range, base_vis * (0.70 if cur_lvl == Level.LOW else 1.0)))
			if mmi.visibility_range_end > 0.0:
				mmi.visibility_range_end_margin = clampf(mmi.visibility_range_end * 0.2, 3.0, 10.0)
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		else:
			mmi.visibility_range_end = veg_range if base_vis <= 0.0 else minf(base_vis, veg_range)
		if mmi.visibility_range_end > 0.0 and mmi.visibility_range_end_margin <= 0.0:
			mmi.visibility_range_end_margin = minf(48.0, mmi.visibility_range_end * 0.12)


static func clear_sky_cache() -> void:
	_static_sky_materials.clear()


static func qa_clear_caches() -> void:
	clear_sky_cache()
