## Single-pass FPV downlink overlay.
##
## One shader renders the whole video channel look:
##   ANALOG 5.8 GHz  - snow, sync tears, motor EMI, signal-loss desaturation;
##   DIGITAL O3      - bitrate macroblocks, packet corruption, latency spikes;
##   FLIR white/black-hot - thermal ramp with hot-spot emphasis.
##
## Link state comes from combat/reb_system.gd (group "reb_system"), so the
## picture degrades exactly when the drone flies behind a hill, into an EW dome
## or out past the radio horizon.  F2 toggles the filter; B cycles the mode.
extends CanvasLayer

@onready var overlay: ColorRect = $Overlay

var _material: ShaderMaterial = null
var _reb: Node = null
var _radio: Node = null
var _mode: int = 0
# The lens effects stay opt-in, but a badly degraded link forces the analog /
# digital noise overlay on so the player can see why the picture is breaking up.
var _user_visible := false
var _auto_visible := false
var _manual_override := false
var _no_sharpen := false
var _auto_timer := 0.0
var _cinematic_node: CanvasItem = null
var _ready_done := false
var _last_s3d := -1.0
var _last_screen_size := Vector2(-1.0, -1.0)
var _last_clean_only := -1
var _last_barrel := -1.0
var _last_mode := -1
var _last_lq := -1.0
var _last_sig := -1.0
var _last_bitrate := -1.0
var _last_loss := -1.0
var _last_spike := -1.0
var _last_throttle := -1.0
var _last_tear := -1.0
var _last_emi := -1.0
var _last_rf_immune := -1.0

# Cached shader parameter names keep the per-frame update allocation-free.
const _P := [
	"video_mode", "link_quality", "signal_strength", "bitrate_mbps",
	"packet_loss", "latency_spike", "throttle", "tear_amount", "interference",
]


func _ready() -> void:
	_no_sharpen = DisplayServer.get_name() == "headless" or OS.has_environment("DRONE_NO_SHARPEN")
	# Camera simulation effects are opt-in for a clean lens.  The link-loss
	# auto layer is independent: it only appears when the radio actually breaks.
	_user_visible = (DisplayServer.get_name() != "headless") \
			and (OS.has_environment("DRONE_VIDEO_MODE") \
			or OS.has_environment("DRONE_SHOW_FPV_EFFECTS"))
	_material = overlay.material as ShaderMaterial
	if get_node_or_null("FpvBBC") == null:
		var bbc := BackBufferCopy.new()
		bbc.name = "FpvBBC"
		bbc.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
		add_child(bbc)
		move_child(bbc, 0)
	_reb = get_tree().get_first_node_in_group("reb_system")
	_cinematic_node = get_tree().get_first_node_in_group("cinematic_overlay") as CanvasItem
	_mode = int(Graphics.fpv_video_mode)
	# Activate non-default video modes (Analog / FLIR) automatically if selected in menu.
	if _mode == 0 or _mode >= 2:
		_user_visible = true
		_manual_override = true
	_update_auto_visibility()
	# QA hook: render a specific downlink look without touching saved settings.
	if OS.has_environment("DRONE_VIDEO_MODE"):
		_mode = clampi(int(OS.get_environment("DRONE_VIDEO_MODE")), 0, 3)
		_user_visible = true
		_manual_override = true
	if not Graphics.fpv_video_mode_changed.is_connected(_on_video_mode_changed):
		Graphics.fpv_video_mode_changed.connect(_on_video_mode_changed)
	_on_video_mode_changed(_mode)
	_sync_fisheye_barrel()
	var parent := get_parent()
	if parent != null:
		_radio = parent.get_node_or_null("RadioController")
	_ready_done = true


func _exit_tree() -> void:
	var gfx := get_node_or_null("/root/Graphics")
	if gfx != null and gfx.has_signal("fpv_video_mode_changed") \
			and gfx.is_connected("fpv_video_mode_changed", _on_video_mode_changed):
		gfx.disconnect("fpv_video_mode_changed", _on_video_mode_changed)


func _sync_fisheye_barrel() -> void:
	if _material == null:
		return
	var fm := int(Graphics.graphics_settings.get("fisheye_mode", Graphics.FisheyeMode.OFF))
	var k := 0.0
	if fm == Graphics.FisheyeMode.FAST:
		k = 0.032
	elif fm == Graphics.FisheyeMode.FULL:
		k = 0.058
	if absf(k - _last_barrel) > 0.0005:
		_last_barrel = k
		_material.set_shader_parameter("barrel", k)


func _has_visible_cinematic_overlay() -> bool:
	if _cinematic_node == null or not is_instance_valid(_cinematic_node):
		_cinematic_node = get_tree().get_first_node_in_group("cinematic_overlay") as CanvasItem
	return _cinematic_node != null and _cinematic_node.visible


func _needs_clean_sharpen() -> bool:
	if _no_sharpen:
		return false
	if QualityManager.get_active_level() == QualityManager.Level.LOW:
		return false
	if (not QualityManager.is_mobile_renderer()) and QualityManager.pc_profile() == "performance":
		return false
	var gfx := get_node_or_null("/root/Graphics")
	if gfx != null and gfx.has_method("is_eco_mode") and bool(gfx.call("is_eco_mode")):
		return false
	if _has_visible_cinematic_overlay():
		return false
	var vp := get_viewport()
	var s3d := clampf(vp.scaling_3d_scale, 0.25, 1.0) if vp != null else 1.0
	return s3d < 0.95


func _process(delta: float) -> void:
	if _material == null:
		return
	var p_lvl := get_parent()
	if p_lvl != null and p_lvl.has_method("is_operator_launch_active") \
			and bool(p_lvl.call("is_operator_launch_active")):
		visible = false
		return
	var vis_ov: Variant = p_lvl.get("_vision_overlay") if p_lvl != null else null
	var tac_active := vis_ov is CanvasItem and (vis_ov as CanvasItem).visible
	if tac_active:
		# Never stack FPVOverlay over active TacticalVision (NVG/FLIR F4/T).
		visible = false
		return
	if visible or _manual_override:
		_update_auto_visibility()
	else:
		_auto_timer += delta
		if _auto_timer >= 0.1:
			_auto_timer = 0.0
			_update_auto_visibility()
	if not visible:
		return
	_sync_fisheye_barrel()
	var vp := get_viewport()
	var s3d := clampf(vp.scaling_3d_scale, 0.25, 1.0) if vp != null else 1.0
	var vsize := vp.get_visible_rect().size if vp != null else Vector2(1920.0, 1080.0)
	var clean_only := not (_user_visible or _auto_visible)
	if vsize != _last_screen_size:
		_last_screen_size = vsize
		_material.set_shader_parameter("screen_size", vsize)
	if absf(s3d - _last_s3d) > 0.002:
		_last_s3d = s3d
		_material.set_shader_parameter("render_scale_3d", s3d)
	var clean_i := 1 if clean_only else 0
	if clean_i != _last_clean_only:
		_last_clean_only = clean_i
		_material.set_shader_parameter("clean_sharpen_only", clean_only)
	if clean_only:
		return
	if _reb == null or not is_instance_valid(_reb):
		_reb = get_tree().get_first_node_in_group("reb_system")
	var lq := 1.0
	var sig := 1.0
	var bitrate := 50.0
	var loss := 0.0
	var spike := 0.0
	var tear := 0.0
	var interference := 0.0
	var rf_immune := 0.0
	if _reb != null:
		lq = clampf((float(_reb.get("link_quality")) if _reb.get("link_quality") != null else 0.0), 0.0, 1.0)
		sig = clampf((float(_reb.get("signal_strength")) if _reb.get("signal_strength") != null else 0.0), 0.0, 1.0)
		bitrate = clampf((float(_reb.get("bitrate_mbps")) if _reb.get("bitrate_mbps") != null else 0.0), 1.0, 50.0)
		loss = clampf((float(_reb.get("packet_loss")) if _reb.get("packet_loss") != null else 0.0), 0.0, 1.0)
		spike = clampf((float(_reb.get("latency_spike")) if _reb.get("latency_spike") != null else 0.0), 0.0, 1.0)
		tear = clampf((float(_reb.get("tear_amount")) if _reb.get("tear_amount") != null else 0.0), 0.0, 1.0)
		interference = clampf((float(_reb.get("interference")) if _reb.get("interference") != null else 0.0), 0.0, 1.0)
		if (_reb.get("fiber_optic_active") == true) and not (_reb.get("fiber_snapped") == true):
			rf_immune = 1.0
			lq = 1.0
			sig = 1.0
			bitrate = 50.0
			loss = 0.0
			spike = 0.0
			tear = 0.0
			interference = 0.0
	var throttle := 0.0
	if _radio != null:
		var input_arr = _radio.get("input")
		if input_arr is Array and input_arr.size() > 0:
			throttle = clampf(float(input_arr[0]), 0.0, 1.0)
	if _mode != _last_mode:
		_last_mode = _mode
		_material.set_shader_parameter("video_mode", _mode)
	var cur_w := int(p_lvl.get("_weather")) if p_lvl != null and p_lvl.get("_weather") != null else 0
	var ng := 5.5 if cur_w == 3 else (1.65 if cur_w == 2 else (1.35 if (cur_w == 1 or cur_w == 4) else 1.0))
	_material.set_shader_parameter("night_gain", ng)
	if absf(lq - _last_lq) > 0.002:
		_last_lq = lq
		_material.set_shader_parameter("link_quality", lq)
	if absf(sig - _last_sig) > 0.002:
		_last_sig = sig
		_material.set_shader_parameter("signal_strength", sig)
	if absf(bitrate - _last_bitrate) > 0.05:
		_last_bitrate = bitrate
		_material.set_shader_parameter("bitrate_mbps", bitrate)
	if absf(loss - _last_loss) > 0.002:
		_last_loss = loss
		_material.set_shader_parameter("packet_loss", loss)
	if absf(spike - _last_spike) > 0.002:
		_last_spike = spike
		_material.set_shader_parameter("latency_spike", spike)
	if absf(throttle - _last_throttle) > 0.005:
		_last_throttle = throttle
		_material.set_shader_parameter("throttle", throttle)
	if absf(tear - _last_tear) > 0.002:
		_last_tear = tear
		_material.set_shader_parameter("tear_amount", tear)
	if absf(interference - _last_emi) > 0.002:
		_last_emi = interference
		_material.set_shader_parameter("interference", interference)
	if absf(rf_immune - _last_rf_immune) > 0.05:
		_last_rf_immune = rf_immune
		_material.set_shader_parameter("rf_immunity", rf_immune)


func _update_auto_visibility() -> void:
	var sharpen := _needs_clean_sharpen()
	if _manual_override:
		var snapped_force: bool = _reb != null and (_reb.get("fiber_snapped") == true)
		visible = _user_visible or sharpen or snapped_force
		return
	if _reb == null or not is_instance_valid(_reb):
		_reb = get_tree().get_first_node_in_group("reb_system")
	var auto := false
	if _reb != null and (_reb.get("fiber_snapped") == true):
		auto = true
	elif _reb != null and (_reb.get("fiber_optic_active") == true):
		auto = false
	elif bool(GameSettings.hud_config.get("link_limit", false)):
		if _reb != null:
			var lq := clampf((float(_reb.get("link_quality")) if _reb.get("link_quality") != null else 0.0), 0.0, 1.0)
			var ew := clampf((float(_reb.get("in_ew")) if _reb.get("in_ew") != null else 0.0), 0.0, 1.0)
			auto = lq < 0.72 or ew > 0.08 or (_reb.get("failsafe") == true)
	_auto_visible = auto
	visible = _user_visible or _auto_visible or sharpen


func _on_video_mode_changed(mode: int) -> void:
	_mode = clampi(mode, 0, 3)
	if _ready_done:
		_manual_override = true
		_user_visible = true
	if _material != null:
		_material.set_shader_parameter("video_mode", _mode)
	_update_auto_visibility()


## External push used by the REB system and QA harnesses.
func set_link_state(lq: float, sig: float, bitrate: float, loss: float,
		spike: float, tear: float, emi: float) -> void:
	if _material == null:
		return
	_material.set_shader_parameter("link_quality", clampf(lq, 0.0, 1.0))
	_material.set_shader_parameter("signal_strength", clampf(sig, 0.0, 1.0))
	_material.set_shader_parameter("bitrate_mbps", clampf(bitrate, 1.0, 50.0))
	_material.set_shader_parameter("packet_loss", clampf(loss, 0.0, 1.0))
	_material.set_shader_parameter("latency_spike", clampf(spike, 0.0, 1.0))
	_material.set_shader_parameter("tear_amount", clampf(tear, 0.0, 1.0))
	_material.set_shader_parameter("interference", clampf(emi, 0.0, 1.0))


func set_video_mode(mode: int) -> void:
	Graphics.set_fpv_video_mode(mode)
	_on_video_mode_changed(mode)


## Force the downlink filter on/off from the touch VIDEO button.  The link-loss
## auto layer is bypassed once the pilot makes a manual choice.
func set_user_visible(on: bool) -> void:
	_manual_override = true
	_user_visible = on
	visible = on or _needs_clean_sharpen()


func is_user_visible() -> bool:
	return _user_visible


func _unhandled_input(event: InputEvent) -> void:
	if Controls.is_action_edge(event, "toggle_fpv_effects"):
		# Once the pilot touches the shortcut, the link-loss auto layer stops
		# fighting the manual choice until the next scene load.
		_manual_override = true
		_user_visible = not _user_visible
		visible = _user_visible or _needs_clean_sharpen()
		get_viewport().set_input_as_handled()
