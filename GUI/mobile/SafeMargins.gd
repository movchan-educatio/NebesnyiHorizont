extends MarginContainer

## A 180-degree landscape rotation may swap insets without a viewport resize.
var _read: Callable
var _minimum: Vector4i
var _extra: Vector4i
var _last := Vector4i(-1, -1, -1, -1)
var _remaining := 0.0


func _init(read: Callable, minimum: Vector4i, extra := Vector4i.ZERO) -> void:
	_read = read
	_minimum = minimum
	_extra = extra


func _ready() -> void:
	get_viewport().size_changed.connect(_refresh)
	visibility_changed.connect(_refresh)
	_refresh()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_remaining -= delta
	if _remaining <= 0:
		_refresh()


func _refresh() -> void:
	_remaining = 0.25
	if not is_inside_tree() or not _read.is_valid():
		return
	var safe: Dictionary = _read.call()
	var pads := Vector4i(ceili(safe.left), ceili(safe.top), ceili(safe.right), ceili(safe.bottom))
	pads = pads.max(_minimum) + _extra
	if pads == _last:
		return
	_last = pads
	add_theme_constant_override("margin_left", pads.x)
	add_theme_constant_override("margin_top", pads.y)
	add_theme_constant_override("margin_right", pads.z)
	add_theme_constant_override("margin_bottom", pads.w)
