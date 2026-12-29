class_name WindFieldSystem
extends RefCounted

## Spatial Wind & Wake Turbulence Engine (Aerodynamics 2.0).
## Extracted from BigLevel.gd to decouple atmospheric simulation and add
## altitude shear plus map-specific micro-climate wake eddies (offshore gusts,
## hangar leeward vortices, urban street canyons, forest canopy shelter).

const MapRegistryScript := preload("res://scripts/util/map_registry.gd")
const WIND_EFFECT_SCALE := 0.65

var _time_accum: float = 0.0
var _last_wind: Vector3 = Vector3.ZERO
var _last_turbulence_mag: float = 0.0


func reset() -> void:
	_time_accum = 0.0
	_last_wind = Vector3.ZERO
	_last_turbulence_mag = 0.0


func get_last_wind() -> Vector3:
	return _last_wind


func get_last_turbulence() -> float:
	return _last_turbulence_mag


## Computes spatial 3D wind vector (m/s) at `world_pos` with zero per-frame allocations.
func sample_wind(world_pos: Vector3, ground_y: float, weather: int,
		map_id: String, diff_wind_scale: float, delta: float) -> Vector3:
	_time_accum += maxf(delta, 0.0)
	var base_dir := Vector3(0.8, 0.0, 0.6).normalized()
	var base_speed := 2.2
	var gust_speed := 1.0
	var turbulence := 0.2

	match weather:
		1: # Rain
			base_speed = 7.5
			gust_speed = 3.5
			turbulence = 0.8
		2: # Storm
			base_speed = 13.0
			gust_speed = 5.5
			turbulence = 1.6
		3: # Night
			base_speed = 1.6
			gust_speed = 0.8
			turbulence = 0.15
		4: # Dust
			base_speed = 10.5
			gust_speed = 4.8
			turbulence = 1.2
		_: # Clear
			base_speed = 2.2
			gust_speed = 1.0
			turbulence = 0.2

	var agl := maxf(world_pos.y - ground_y, 0.5)
	var alt_factor := clampf(log(agl + 1.0) / log(20.0), 0.35, 1.65)
	var profile := MapRegistryScript.get_wind_profile(map_id)

	var spatial_wake := Vector3.ZERO
	match profile:
		"offshore_gusts":
			# OilRig: stronger sea breeze + deck-level vertical wind shear
			base_dir = Vector3(0.62, 0.0, -0.78).normalized()
			base_speed *= 1.32
			gust_speed *= 1.25
			var shear_band := clampf(1.0 - absf(agl - 18.0) / 14.0, 0.0, 1.0)
			spatial_wake.x = sin(_time_accum * 2.4 + world_pos.z * 0.045) * 1.15 * shear_band
			spatial_wake.y = cos(_time_accum * 1.9 + world_pos.x * 0.05) * 0.75 * shear_band
			spatial_wake.z = cos(_time_accum * 2.8 + world_pos.x * 0.04) * 1.15 * shear_band
		"hangar_wake":
			# Airport: leeward vortices at hangar roof height (4..24 m AGL)
			var wake_band := clampf(1.0 - absf(agl - 13.0) / 11.0, 0.0, 1.0)
			var eddy := sin(world_pos.x * 0.032 + _time_accum * 1.6) * cos(world_pos.z * 0.028 - _time_accum * 1.2)
			spatial_wake.x = eddy * 1.35 * wake_band
			spatial_wake.y = sin(world_pos.x * 0.04 + world_pos.z * 0.04 + _time_accum * 2.2) * 0.55 * wake_band
			spatial_wake.z = -eddy * 1.10 * wake_band
		"urban_canyon":
			# Ruins: Venturi corridor gusts between ruined blocks
			var corridor := sin(world_pos.x * 0.055) * sin(world_pos.z * 0.055)
			var low_urban := clampf(1.0 - agl / 28.0, 0.15, 1.0)
			spatial_wake.x = corridor * 1.45 * low_urban
			spatial_wake.y = absf(corridor) * 0.45 * low_urban * sin(_time_accum * 2.5)
			spatial_wake.z = cos(world_pos.x * 0.045 + _time_accum * 1.8) * 0.95 * low_urban
		"forest_valley":
			# Lis: dense conifer canopy shields below 14 m; ridge wind rises above 18 m
			var canopy_shield := lerpf(0.55, 1.28, clampf((agl - 10.0) / 14.0, 0.0, 1.0))
			alt_factor *= canopy_shield
			var ridge_eddy := sin(world_pos.x * 0.025 + _time_accum * 1.3) * cos(world_pos.z * 0.025)
			spatial_wake.y = ridge_eddy * 0.60 * clampf(agl / 24.0, 0.2, 1.0)
		"canyon_dam":
			# Mountain Hydro Dam: strong canyon venturi funneling + crest leeward downdraft on Dam Dive
			base_dir = Vector3(0.18, 0.0, -0.98).normalized()
			base_speed *= 1.18
			var near_dam_face := clampf(1.0 - absf(world_pos.z + 18.0) / 48.0, 0.0, 1.0) * clampf(1.0 - absf(world_pos.x) / 155.0, 0.0, 1.0)
			var canyon_jet := sin(world_pos.z * 0.024 + _time_accum * 1.8)
			spatial_wake.x = canyon_jet * 1.25
			spatial_wake.y = -1.65 * near_dam_face + cos(world_pos.x * 0.03 + _time_accum * 1.5) * 0.85
			spatial_wake.z = cos(world_pos.y * 0.045 - _time_accum * 2.1) * 1.10 * near_dam_face

	var gust := sin(_time_accum * 0.4) * 0.5 + sin(_time_accum * 1.1) * 0.3 + sin(_time_accum * 2.7) * 0.2
	var turb_vec := Vector3(
		sin(_time_accum * 3.3 + 1.2 + world_pos.x * 0.02) * turbulence,
		cos(_time_accum * 2.1 + 0.5 + world_pos.y * 0.05) * turbulence * 0.4,
		sin(_time_accum * 4.1 + 2.5 + world_pos.z * 0.02) * turbulence
	)
	var scale := diff_wind_scale * WIND_EFFECT_SCALE
	var total_speed := (base_speed + gust * gust_speed) * alt_factor * scale
	var dynamic_turb := (turb_vec + spatial_wake * (0.45 + turbulence * 0.5)) * scale
	_last_turbulence_mag = dynamic_turb.length()
	_last_wind = base_dir * total_speed + dynamic_turb
	return _last_wind
