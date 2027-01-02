extends Control
class_name HUD

const CinematicOverlay := preload("res://scripts/util/cinematic_overlay.gd")
const HudLayoutManagerScript := preload("res://scripts/util/hud_layout_manager.gd")
const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")


enum Component {CROSSHAIR, STATUS, HEADING, SPEED, ALTITUDE, LADDER, STICKS, RPM}

# HUD components
@onready var ladder := $VBoxContainer/HBoxLadder/HUDLadder
@onready var speed_scale := $VBoxContainer/HBoxLadder/HUDSpeedScale
@onready var altitude_scale := $VBoxContainer/HBoxLadder/HUDAltitudeScale
@onready var heading_scale := $VBoxContainer/HUDHeadingScale
@onready var stick_left := $VBoxContainer/HBoxInput/HUDStickLeft
@onready var stick_right := $VBoxContainer/HBoxInput/HUDStickRight
@onready var rpm_table := $HUDRPM
@onready var status := $HUDStatus

# Flight data
var hud_timer := 0.06
var hud_delta := 0.0
var hud_position := Vector3.ZERO
var hud_angles := Vector3.ZERO
var hud_velocity := Vector3.ZERO
var hud_left_stick := Vector2.ZERO
var hud_right_stick := Vector2.ZERO
var hud_rpm := [0, 0, 0, 0]
var is_first := false
var first_angles := Vector3.ZERO
var _cinematic_rect: ColorRect = null
var _cinematic_mat: ShaderMaterial = null
var _no_sharpen := false
var _last_s3d := -1.0
var _last_res := Vector2(-1.0, -1.0)
var _comp_visible := {}
var _desktop_reset_btn: Button = null
var _cached_scene: Node = null
var _fpv_overlay: CanvasLayer = null
var _vision_overlay: CanvasItem = null
var _last_flight_mode_text: String = ""


func _ready() -> void:
	if has_node("Crosshair"):
		$Crosshair.visible = false
	if stick_left != null:
		stick_left.visible = false
	if stick_right != null:
		stick_right.visible = false
	if rpm_table != null:
		rpm_table.visible = false
	_comp_visible[Component.RPM] = false
	reset_data()
	update_data(hud_delta, hud_position, hud_angles, hud_velocity, hud_left_stick, hud_right_stick, hud_rpm)
	# Light cinematic grade behind the HUD widgets on MEDIUM/HIGH.  On LOW we keep
	# 0 full-screen post-processing passes (pure forward).
	_no_sharpen = (DisplayServer.get_name() == "headless" or OS.has_environment("DRONE_NO_SHARPEN"))
	_cinematic_rect = CinematicOverlay.attach(self, 0.18, 0.005, 0.0, 0.0, 0.0, 1.05, 1.06, 0.04)
	if _cinematic_rect != null:
		_cinematic_rect.add_to_group("cinematic_overlay")
		_cinematic_mat = _cinematic_rect.material as ShaderMaterial
		if _cinematic_mat != null:
			_cinematic_mat.set_shader_parameter("enable_rcas", not _no_sharpen)
	var gfx := get_node_or_null("/root/Graphics")
	if gfx != null and gfx.has_signal("quality_changed") and not gfx.is_connected("quality_changed", Callable(self, "_sync_cinematic_for_quality")):
		gfx.connect("quality_changed", Callable(self, "_sync_cinematic_for_quality"))
	_sync_cinematic_for_quality(QualityManager.get_active_level())
	if is_instance_valid(Global) and not Global.hud_layout_changed.is_connected(apply_hud_customization):
		Global.hud_layout_changed.connect(apply_hud_customization)
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(apply_hud_customization):
		vp.size_changed.connect(apply_hud_customization)
	_build_desktop_reset_button()
	_cache_scene_overlays()
	call_deferred("_cache_scene_overlays")
	call_deferred("apply_hud_customization")


func _build_desktop_reset_button() -> void:
	if _desktop_reset_btn != null and is_instance_valid(_desktop_reset_btn):
		return
	var btn := Button.new()
	btn.name = "DesktopResetButton"
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.anchor_left = 1.0
	btn.anchor_right = 1.0
	btn.anchor_top = 1.0
	btn.anchor_bottom = 1.0
	btn.offset_left = -148.0
	btn.offset_right = -20.0
	btn.offset_top = -54.0
	btn.offset_bottom = -18.0
	var is_en := MenuUI.is_english() if MenuUI != null else false
	btn.text = "RESET [R]" if is_en else "РЕСЕТ [R]"
	btn.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	btn.add_theme_font_size_override("font_size", 14)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.045, 0.055, 0.065, 0.84)
	normal.border_color = VoltThemeScript.BORDER_STRONG
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.11, 0.11, 0.05, 0.92)
	hover.border_color = VoltThemeScript.YELLOW
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.18, 0.16, 0.04, 0.96)
	pressed.border_color = VoltThemeScript.YELLOW
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_color_override("font_color", VoltThemeScript.STONE)
	btn.add_theme_color_override("font_hover_color", VoltThemeScript.YELLOW)
	btn.add_theme_color_override("font_pressed_color", VoltThemeScript.YELLOW)
	btn.pressed.connect(_on_desktop_reset_pressed)
	add_child(btn)
	_desktop_reset_btn = btn
	_sync_desktop_reset_visibility()


func _sync_desktop_reset_visibility() -> void:
	if _desktop_reset_btn == null or not is_instance_valid(_desktop_reset_btn):
		return
	var tc := get_node_or_null("/root/TouchControls")
	var touch_on: bool = (tc != null and (tc.get("enabled") == true) and (tc.get("visible") == true)) or MenuUI.is_mobile_ui()
	_desktop_reset_btn.visible = not touch_on
	if _desktop_reset_btn.visible:
		var is_en := MenuUI.is_english() if MenuUI != null else false
		_desktop_reset_btn.text = "RESET [R]" if is_en else "РЕСЕТ [R]"


func _on_desktop_reset_pressed() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var cur := tree.current_scene
	if cur != null and cur.has_method("request_respawn"):
		cur.call("request_respawn")
		return
	var p := get_parent()
	if p != null and p.has_method("reset"):
		p.call("reset")


func _exit_tree() -> void:
	if _cached_scene != null and is_instance_valid(_cached_scene) \
			and _cached_scene.child_entered_tree.is_connected(_on_scene_child_entered_tree):
		_cached_scene.child_entered_tree.disconnect(_on_scene_child_entered_tree)
	_cached_scene = null
	_fpv_overlay = null
	_vision_overlay = null
	var gfx := get_node_or_null("/root/Graphics")
	if gfx != null and gfx.has_signal("quality_changed") and gfx.is_connected("quality_changed", Callable(self, "_sync_cinematic_for_quality")):
		gfx.disconnect("quality_changed", Callable(self, "_sync_cinematic_for_quality"))
	if is_instance_valid(Global) and Global.hud_layout_changed.is_connected(apply_hud_customization):
		Global.hud_layout_changed.disconnect(apply_hud_customization)
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(apply_hud_customization):
		vp.size_changed.disconnect(apply_hud_customization)


func apply_hud_customization() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport_rect().size
	if vp.x < 10.0 or vp.y < 10.0:
		vp = Vector2(1280.0, 720.0)
	var safe := HudLayoutManagerScript.get_safe_insets(vp)
	var g_op := HudLayoutManagerScript.get_global_opacity()
	var g_sc := HudLayoutManagerScript.get_global_scale()
	var vbox := get_node_or_null("VBoxContainer") as Control
	if vbox != null:
		vbox.modulate.a = g_op
		vbox.offset_left = safe.x
		vbox.offset_top = safe.y + 4.0
		vbox.offset_right = -safe.z
		vbox.offset_bottom = -safe.w
	if status != null:
		var status_show := bool(_comp_visible.get(Component.STATUS, true))
		status.visible = status_show
		if status_show and HudLayoutManagerScript.has_custom_pos("fpv_status"):
			# The editor saved a custom spot for the status label: place it
			# absolutely (anchors reset by apply_to_control) instead of the
			# authored centered layout, defaulting to its current rect.
			var status_default := Rect2(status.get_global_rect().position,
					status.size if status.size.x > 1.0 else Vector2(168.0, 123.0))
			HudLayoutManagerScript.apply_to_control(
					status, "fpv_status", status_default, vp, safe, Vector2(0.5, 0.5))
		elif status_show:
			status.modulate.a = g_op
			status.pivot_offset = status.size * 0.5
			status.scale = Vector2.ONE * g_sc
	if rpm_table != null:
		rpm_table.visible = false
	var mc := get_node_or_null("MarginContainer") as Control
	if mc != null:
		var mc_show := bool(_comp_visible.get(Component.STATUS, true))
		mc.visible = mc_show
		if mc_show:
			var fm_spec := HudLayoutManagerScript.get_default_osd_spec("fpv_flight_mode", vp, safe)
			HudLayoutManagerScript.apply_to_control(
				mc, "fpv_flight_mode",
				fm_spec.get("rect", Rect2(vp.x - safe.z - 154.0, safe.y + 72.0, 136.0, 28.0)) as Rect2,
				vp, safe, fm_spec.get("pivot", Vector2(1.0, 0.0)) as Vector2
			)
			mc.modulate.a = HudLayoutManagerScript.get_effective_opacity("fpv_flight_mode")
	_sync_desktop_reset_visibility()
	if _desktop_reset_btn != null and is_instance_valid(_desktop_reset_btn) and _desktop_reset_btn.visible:
		var rst_spec := HudLayoutManagerScript.get_default_osd_spec("fpv_desktop_reset", vp, safe)
		HudLayoutManagerScript.apply_to_control(
			_desktop_reset_btn, "fpv_desktop_reset",
			rst_spec.get("rect", Rect2(vp.x - safe.z - 148.0, vp.y - safe.w - 42.0, 130.0, 28.0)) as Rect2,
			vp, safe, rst_spec.get("pivot", Vector2(1.0, 1.0)) as Vector2
		)


func _sync_cinematic_for_quality(lvl: int) -> void:
	if _cinematic_rect != null and is_instance_valid(_cinematic_rect):
		var gfx := get_node_or_null("/root/Graphics")
		var eco_on := gfx != null and gfx.has_method("is_eco_mode") and bool(gfx.call("is_eco_mode"))
		var is_perf := (not QualityManager.is_mobile_renderer()) and QualityManager.pc_profile() == "performance"
		_cinematic_rect.visible = (lvl > QualityManager.Level.LOW) and not eco_on and not is_perf
		if _cinematic_rect.visible:
			_sync_cinematic_rcas()


func _sync_cinematic_rcas() -> void:
	if _cinematic_mat == null or _no_sharpen:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var s3d := clampf(vp.scaling_3d_scale, 0.25, 1.0)
	var res := vp.get_visible_rect().size
	if absf(s3d - _last_s3d) > 0.002:
		_last_s3d = s3d
		_cinematic_mat.set_shader_parameter("render_scale_3d", s3d)
	if res != _last_res:
		_last_res = res
		_cinematic_mat.set_shader_parameter("resolution", res)


func _cache_scene_overlays() -> void:
	if _cached_scene != null and is_instance_valid(_cached_scene) \
			and _cached_scene.child_entered_tree.is_connected(_on_scene_child_entered_tree):
		_cached_scene.child_entered_tree.disconnect(_on_scene_child_entered_tree)
	var tree := get_tree()
	_cached_scene = tree.current_scene if tree != null else null
	_fpv_overlay = null
	_vision_overlay = null
	if _cached_scene != null and is_instance_valid(_cached_scene):
		_fpv_overlay = _cached_scene.get_node_or_null("FPVOverlay") as CanvasLayer
		var vo: Variant = _cached_scene.get("_vision_overlay")
		if vo is CanvasItem:
			_vision_overlay = vo as CanvasItem
		if not _cached_scene.child_entered_tree.is_connected(_on_scene_child_entered_tree):
			_cached_scene.child_entered_tree.connect(_on_scene_child_entered_tree)


func _on_scene_child_entered_tree(child: Node) -> void:
	if child == null:
		return
	if child.name == "FPVOverlay" and child is CanvasLayer:
		_fpv_overlay = child as CanvasLayer
	elif _cached_scene != null and is_instance_valid(_cached_scene) and _vision_overlay == null:
		var vo: Variant = _cached_scene.get("_vision_overlay")
		if vo is CanvasItem:
			_vision_overlay = vo as CanvasItem


func _process(_delta: float) -> void:
	if _cinematic_rect != null and is_instance_valid(_cinematic_rect):
		if _cached_scene == null or not is_instance_valid(_cached_scene):
			_cache_scene_overlays()
		var tac_on := false
		if _vision_overlay != null and is_instance_valid(_vision_overlay) and _vision_overlay.visible:
			tac_on = true
		if not tac_on and _fpv_overlay != null and is_instance_valid(_fpv_overlay) \
				and _fpv_overlay.visible and _fpv_overlay.has_method("is_user_visible") \
				and bool(_fpv_overlay.call("is_user_visible")):
			tac_on = true
		var gfx := get_node_or_null("/root/Graphics")
		var eco_on := gfx != null and gfx.has_method("is_eco_mode") and bool(gfx.call("is_eco_mode"))
		var is_perf := (not QualityManager.is_mobile_renderer()) and QualityManager.pc_profile() == "performance"
		var want_cinematic := (QualityManager.get_active_level() > QualityManager.Level.LOW) and not eco_on and not tac_on and not is_perf
		if _cinematic_rect.visible != want_cinematic:
			_cinematic_rect.visible = want_cinematic
		if _cinematic_rect.visible:
			_sync_cinematic_rcas()
	if hud_delta >= hud_timer:
		if _vision_overlay == null and _cached_scene != null and is_instance_valid(_cached_scene):
			var vo: Variant = _cached_scene.get("_vision_overlay")
			if vo is CanvasItem:
				_vision_overlay = vo as CanvasItem
		hud_position /= hud_delta
		hud_angles /= hud_delta
		hud_velocity /= hud_delta
		hud_left_stick /= hud_delta
		hud_right_stick /= hud_delta
		for i in range(hud_rpm.size()):
			hud_rpm[i] /= hud_delta
		update_display()
		reset_data()


func show_component(component: int, show: bool = true) -> void:
	if component == Component.RPM:
		show = false
	_comp_visible[component] = show
	var self_only := false
	var g_op := HudLayoutManagerScript.get_global_opacity()
	var mod := Color(1, 1, 1, g_op) if component in [Component.STATUS, Component.RPM] else Color(1, 1, 1, 1)
	var hud_component := []
	match component:
		Component.CROSSHAIR:
			if has_node("Crosshair"):
				hud_component.append($Crosshair)
		Component.STATUS:
			if status != null:
				hud_component.append(status)
			if has_node("MarginContainer"):
				hud_component.append($MarginContainer)
		Component.HEADING:
			if heading_scale != null:
				hud_component.append(heading_scale)
		Component.SPEED:
			if speed_scale != null:
				hud_component.append(speed_scale)
		Component.ALTITUDE:
			if altitude_scale != null:
				hud_component.append(altitude_scale)
		Component.LADDER:
			if ladder != null:
				for marker in ladder.pitch_markers:
					hud_component.append(marker)
		Component.STICKS:
			if stick_left != null:
				hud_component.append(stick_left)
			if stick_right != null:
				hud_component.append(stick_right)
		Component.RPM:
			if rpm_table != null:
				hud_component.append(rpm_table)
	for comp in hud_component:
		if comp == null:
			continue
		if comp is CanvasItem:
			(comp as CanvasItem).visible = show
		if show:
			if self_only:
				comp.self_modulate = mod
			else:
				comp.modulate = mod
	if component == Component.STATUS and show:
		apply_hud_customization()


func update_display() -> void:
	if ladder != null and ladder.visible:
		ladder.update_ladder(hud_angles.x, hud_angles.z)
	if speed_scale != null and speed_scale.visible:
		speed_scale.update_speed(hud_velocity.length(), hud_delta)
	if altitude_scale != null and altitude_scale.visible:
		altitude_scale.update_altitude(hud_position.y, hud_delta)
	if heading_scale != null and heading_scale.visible:
		heading_scale.update_heading(hud_angles.y, hud_delta)
	# Stick crosshairs are driven every frame by update_realtime_sticks(); updating
	# them here with the throttled/averaged values made them jitter.
	if rpm_table != null and rpm_table.visible:
		rpm_table.update_rpm(hud_rpm[0], hud_rpm[1], hud_rpm[2], hud_rpm[3])


func update_realtime_sticks(left: Vector2, right: Vector2) -> void:
	if stick_left != null and stick_left.visible:
		stick_left.update_stick_input(left)
	if stick_right != null and stick_right.visible:
		stick_right.update_stick_input(right)


func update_data(dt: float, position: Vector3, angles: Vector3, velocity: Vector3,
		left_stick: Vector2, right_stick: Vector2, rpm: Array) -> void:
	hud_delta += dt
	hud_position += dt * position
	if is_first:
		first_angles = angles
		is_first = false
	# Adjust angles to prevent averaging issues
	hud_angles += dt * get_adjusted_angles(angles)
	hud_velocity += dt * velocity
	hud_left_stick += dt * left_stick
	hud_right_stick += dt * right_stick
	for i in range(hud_rpm.size()):
		hud_rpm[i] += dt * rpm[i]


func update_flight_mode(mode: int) -> void:
	var next := FlightController.mode_name(mode)
	if next != _last_flight_mode_text:
		_last_flight_mode_text = next
		$MarginContainer/FlightMode.text = next


func reset_data() -> void:
	is_first = true
	first_angles = Vector3.ZERO
	hud_delta = 0.0
	hud_position = Vector3.ZERO
	hud_angles = Vector3.ZERO
	hud_velocity = Vector3.ZERO
	hud_left_stick = Vector2.ZERO
	hud_right_stick = Vector2.ZERO
	hud_rpm = [0, 0, 0, 0]


func get_adjusted_angles(angles: Vector3) -> Vector3:
	var result = angles
	var correction = 0
	
	for i in range(3):
		# Check sign changes by difference with PI as arbitrary threshold
		if abs(angles[i] - first_angles[i]) > PI:
			if first_angles[i] > 0:
				correction = 1
			else:
				correction = -1
			result[i] = angles[i] + 2 * PI * correction
	
	return result
