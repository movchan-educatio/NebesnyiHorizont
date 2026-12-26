extends CanvasLayer

signal finished

const Sfx = preload("res://combat/sfx.gd")
const DURATION := 1.5
var _age := 0.0
var _label: Label
var _noise: ColorRect
var _audio: AudioStreamPlayer


static func show_hit(level: Node, destroyed: bool) -> void:
	if not is_instance_valid(level) or not level.is_inside_tree():
		return
	var existing := level.get_node_or_null("VtxLoss")
	if existing != null:
		if destroyed:
			existing.set_result(true)
		return
	var overlay := new()
	overlay.name = "VtxLoss"
	level.add_child(overlay)
	overlay.set_result(destroyed)


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_noise = ColorRect.new()
	_noise.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var snow := ShaderMaterial.new()
	snow.shader = preload("res://shaders/vtx_loss.gdshader")
	_noise.material = snow
	add_child(_noise)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_noise.add_child(center)
	_label = Label.new()
	_label.add_theme_font_override("font", preload("res://GUI/mobile/fonts/JetBrainsMono-Bold.ttf"))
	_label.add_theme_constant_override("outline_size", 5)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color("080c11ed")
	plate.set_content_margin_all(18.0)
	plate.content_margin_left = 42.0
	plate.content_margin_right = 42.0
	plate.border_color = Color("e4ebe8")
	plate.border_width_top = 2
	plate.border_width_bottom = 2
	_label.add_theme_stylebox_override("normal", plate)
	center.add_child(_label)
	_resize()
	_noise.resized.connect(_resize)
	_audio = AudioStreamPlayer.new()
	_audio.bus = "Combat"
	_audio.stream = Sfx.ew_crackle_stream()
	_audio.volume_db = -5.0
	add_child(_audio)
	_audio.play()


func _resize() -> void:
	_label.add_theme_font_size_override("font_size", clampi(int(minf(_noise.size.y * 0.115, _noise.size.x * 0.13)), 22, 128))


func set_result(destroyed: bool) -> void:
	_label.text = ("DESTROYED" if destroyed else "HIT") if MenuUI.is_english() else ("ЗНИЩЕНО" if destroyed else "УРАЖЕНО")


func _process(delta: float) -> void:
	_age += delta / maxf(Engine.time_scale, 0.01)
	var kick := 2.5 if fmod(_age, 0.31) < 0.05 else 0.55
	_label.get_parent().position.x = sin(_age * 143.0) * kick
	_audio.volume_db = lerpf(-5.0, -52.0, clampf((_age - 0.16) / 0.62, 0.0, 1.0))
	if _age >= DURATION:
		hide()
		set_process(false)
		finished.emit()
		queue_free()
