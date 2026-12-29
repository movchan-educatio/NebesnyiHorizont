class_name DvrFlightRecorder
extends Node

## Lightweight 60 Hz Ring-Buffer FPV DVR & Blackbox Recorder.
## Captures the last 180 seconds (10,800 frames) of flight telemetry in flat
## packed arrays (~1.4 MB RAM, zero per-frame allocations) plus discrete
## timeline events (ARM, DROP, HIT, KILL, GATE, CRASH, FIBER_SNAP).

const SAMPLE_HZ := 60.0
const SAMPLE_DT := 1.0 / SAMPLE_HZ
const MAX_FRAMES := 10800 # 3 minutes at 60 Hz
const REPLAY_DIR := "user://replays_G3"
const MAGIC := "SHDVR1"

static var latest_clip: Dictionary = {}

var map_id: String = "ruins"
var preset_index: int = 11
var recording: bool = false

var _accum: float = 0.0
var _elapsed: float = 0.0
var _write_idx: int = 0
var _count: int = 0
var _drone: Node3D = null
var _reb: Node = null
var _prev_armed: bool = false

# Ring buffers (pre-allocated once on start)
var _times := PackedFloat32Array()
var _pos := PackedVector3Array()
var _rot := PackedVector3Array()
var _vel := PackedVector3Array()
var _gyro_deg := PackedVector3Array()     # x=pitch, y=yaw, z=roll
var _setpoint_deg := PackedVector3Array() # x=pitch, y=yaw, z=roll
var _sticks := PackedVector4Array()       # x=throttle, y=yaw, z=pitch, w=roll
var _meta_a := PackedVector4Array()       # x=batt_v, y=batt_a, z=lq, w=vrs
var _flags := PackedByteArray()           # bit0=armed, bits1..4=flight_mode

var _events: Array[Dictionary] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_allocate_buffers()


func _allocate_buffers() -> void:
	if _times.size() == MAX_FRAMES:
		return
	_times.resize(MAX_FRAMES)
	_pos.resize(MAX_FRAMES)
	_rot.resize(MAX_FRAMES)
	_vel.resize(MAX_FRAMES)
	_gyro_deg.resize(MAX_FRAMES)
	_setpoint_deg.resize(MAX_FRAMES)
	_sticks.resize(MAX_FRAMES)
	_meta_a.resize(MAX_FRAMES)
	_flags.resize(MAX_FRAMES)


func start_session(p_drone: Node3D, p_map_id: String, p_preset_idx: int, p_reb: Node = null) -> void:
	_allocate_buffers()
	_drone = p_drone
	_reb = p_reb
	map_id = p_map_id
	preset_index = p_preset_idx
	_accum = 0.0
	_elapsed = 0.0
	_write_idx = 0
	_count = 0
	_prev_armed = false
	_events.clear()
	recording = true


func stop_and_snapshot() -> Dictionary:
	recording = false
	var clip := export_clip_dict()
	if not clip.is_empty():
		latest_clip = clip
	return clip


func mark_event(kind: String, label: String = "") -> void:
	if not recording:
		return
	_events.append({
		"t": _elapsed,
		"kind": kind,
		"label": label if not label.is_empty() else kind,
	})
	if _events.size() > 128:
		_events.remove_at(0)


func _physics_process(delta: float) -> void:
	if not recording or _drone == null or not is_instance_valid(_drone):
		return
	_elapsed += delta
	_accum += delta
	if _accum < SAMPLE_DT:
		return
	_accum = fmod(_accum, SAMPLE_DT)
	record_sample_from_drone(_drone, _elapsed)


func record_sample_from_drone(drone: Node3D, t_sec: float) -> void:
	_allocate_buffers()
	var fc: Node = drone.get("flight_controller") as Node
	var armed := bool(fc.get("state_armed")) if fc != null and fc.get("state_armed") != null else false
	var fmode := int(fc.get("flight_mode")) if fc != null and fc.get("flight_mode") != null else 0
	if armed != _prev_armed:
		_prev_armed = armed
		if armed:
			mark_event("ARM", "ARM")

	var lin_vel := Vector3.ZERO
	var gyro_rad := Vector3.ZERO
	if drone is RigidBody3D:
		var rb := drone as RigidBody3D
		lin_vel = rb.linear_velocity
		gyro_rad = drone.global_transform.basis.inverse() * rb.angular_velocity
	var sp_deg := Vector3.ZERO
	var st_vec := Vector4.ZERO
	if fc != null:
		if fc.get("last_setpoint_deg") is Vector3:
			sp_deg = fc.get("last_setpoint_deg") as Vector3
		var inp: Variant = fc.get("input")
		if inp is Array and (inp as Array).size() >= 4:
			var arr := inp as Array
			st_vec = Vector4(float(arr[0]), float(arr[1]), float(arr[2]), float(arr[3]))

	var bv := float(drone.get("battery_voltage")) if drone.get("battery_voltage") != null else 25.2
	var ba := float(drone.get("battery_current_draw")) if drone.get("battery_current_draw") != null else 0.0
	var vrs := float(drone.get("vrs_intensity")) if drone.get("vrs_intensity") != null else 0.0
	var lq := 1.0
	if _reb != null and is_instance_valid(_reb) and _reb.get("link_quality") != null:
		lq = float(_reb.get("link_quality"))

	record_raw_sample(
		t_sec,
		drone.global_position,
		drone.global_rotation,
		lin_vel,
		Vector3(rad_to_deg(gyro_rad.x), rad_to_deg(gyro_rad.y), rad_to_deg(gyro_rad.z)),
		sp_deg,
		st_vec,
		Vector4(bv, ba, lq, vrs),
		(1 if armed else 0) | ((fmode & 0x0F) << 1)
	)


func record_raw_sample(t_sec: float, p: Vector3, r: Vector3, v: Vector3,
		gyro_d: Vector3, sp_d: Vector3, sticks: Vector4, meta_a: Vector4, flag_b: int) -> void:
	_allocate_buffers()
	var i := _write_idx
	_times[i] = t_sec
	_pos[i] = p
	_rot[i] = r
	_vel[i] = v
	_gyro_deg[i] = gyro_d
	_setpoint_deg[i] = sp_d
	_sticks[i] = sticks
	_meta_a[i] = meta_a
	_flags[i] = flag_b & 0xFF
	_write_idx = (i + 1) % MAX_FRAMES
	if _count < MAX_FRAMES:
		_count += 1


func get_frame_count() -> int:
	return _count


## Linearizes the circular buffer into an ordered, self-contained clip Dictionary.
func export_clip_dict() -> Dictionary:
	if _count <= 1:
		return {}
	var start_idx := (_write_idx - _count + MAX_FRAMES) % MAX_FRAMES
	var out_t := PackedFloat32Array()
	var out_p := PackedVector3Array()
	var out_r := PackedVector3Array()
	var out_v := PackedVector3Array()
	var out_g := PackedVector3Array()
	var out_sp := PackedVector3Array()
	var out_st := PackedVector4Array()
	var out_m := PackedVector4Array()
	var out_f := PackedByteArray()
	out_t.resize(_count)
	out_p.resize(_count)
	out_r.resize(_count)
	out_v.resize(_count)
	out_g.resize(_count)
	out_sp.resize(_count)
	out_st.resize(_count)
	out_m.resize(_count)
	out_f.resize(_count)

	var t0 := _times[start_idx]
	for k in range(_count):
		var src := (start_idx + k) % MAX_FRAMES
		out_t[k] = maxf(_times[src] - t0, 0.0)
		out_p[k] = _pos[src]
		out_r[k] = _rot[src]
		out_v[k] = _vel[src]
		out_g[k] = _gyro_deg[src]
		out_sp[k] = _setpoint_deg[src]
		out_st[k] = _sticks[src]
		out_m[k] = _meta_a[src]
		out_f[k] = _flags[src]

	var duration := out_t[_count - 1]
	var norm_events: Array = []
	for ev in _events:
		var et := float(ev.get("t", 0.0)) - t0
		if et >= 0.0 and et <= duration + 0.05:
			norm_events.append({
				"t": clampf(et, 0.0, duration),
				"kind": str(ev.get("kind", "EVENT")),
				"label": str(ev.get("label", "EVENT")),
			})

	return {
		"version": 1,
		"map_id": map_id,
		"preset_index": preset_index,
		"sample_hz": SAMPLE_HZ,
		"duration": duration,
		"frame_count": _count,
		"created_utc": Time.get_datetime_string_from_system(true),
		"times": out_t,
		"pos": out_p,
		"rot": out_r,
		"vel": out_v,
		"gyro_deg": out_g,
		"setpoint_deg": out_sp,
		"sticks": out_st,
		"meta_a": out_m,
		"flags": out_f,
		"events": norm_events,
	}


static func can_save_library() -> bool:
	return not FullVersion.enabled or FullVersion.owned


static func save_clip_file(clip: Dictionary, filename: String = "") -> String:
	if clip.is_empty():
		return ""
	var dir_abs := ProjectSettings.globalize_path(REPLAY_DIR)
	if not DirAccess.dir_exists_absolute(dir_abs):
		DirAccess.make_dir_recursive_absolute(dir_abs)
	var fname := filename.strip_edges()
	if fname.is_empty():
		var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
		fname = "dvr_%s_%s.shdvr" % [str(clip.get("map_id", "map")), stamp]
	if not fname.ends_with(".shdvr"):
		fname += ".shdvr"
	var full_path := REPLAY_DIR + "/" + fname
	var raw: PackedByteArray = var_to_bytes(clip)
	var comp: PackedByteArray = raw.compress(FileAccess.COMPRESSION_GZIP)
	var f := FileAccess.open(full_path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(MAGIC.to_ascii_buffer())
	f.store_32(raw.size())
	f.store_32(comp.size())
	f.store_buffer(comp)
	f.close()
	return full_path


static func load_clip_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var magic := f.get_buffer(MAGIC.length()).get_string_from_ascii()
	if magic != MAGIC:
		f.close()
		return {}
	var raw_len := f.get_32()
	var comp_len := f.get_32()
	if raw_len <= 0 or raw_len > 32 * 1024 * 1024 or comp_len <= 0:
		f.close()
		return {}
	var comp := f.get_buffer(comp_len)
	f.close()
	var raw := comp.decompress(raw_len, FileAccess.COMPRESSION_GZIP)
	if raw.is_empty():
		return {}
	var obj: Variant = bytes_to_var(raw)
	return obj as Dictionary if obj is Dictionary else {}


static func list_saved_clips() -> Array[String]:
	var out: Array[String] = []
	var dir_abs := ProjectSettings.globalize_path(REPLAY_DIR)
	if not DirAccess.dir_exists_absolute(dir_abs):
		return out
	var da := DirAccess.open(REPLAY_DIR)
	if da == null:
		return out
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if not da.current_is_dir() and fn.ends_with(".shdvr"):
			out.append(REPLAY_DIR + "/" + fn)
		fn = da.get_next()
	da.list_dir_end()
	out.sort()
	out.reverse()
	return out
