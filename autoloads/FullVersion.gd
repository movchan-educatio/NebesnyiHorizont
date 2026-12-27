extends Node
## One catalog policy. Purchase state never comes from Menu.cfg, coins or a save game.

signal access_changed
signal store_changed

const PRODUCT_ID := "com.nebesnyihorizont.game.full_version"
const FREE_DRONES := ["drone_quad5", "drone_freestyle_3"]
const FREE_MISSIONS := [1, 2]

var enabled := false
var owned := false
var price := ""
var status := ""
var busy := false
var backend: Node
var _offer: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = OS.has_feature("ios")
	if enabled:
		backend = preload("res://scripts/store/AppleStore.gd").new()
	elif OS.has_feature("editor") and OS.is_debug_build() and "--full-version-test" in OS.get_cmdline_user_args():
		# Dynamic editor-only dependency. test/** is excluded from export.
		backend = load("res://test/LocalStore.gd").new()
		enabled = true
	else:
		return
	add_child(backend)
	backend.snapshot.connect(_receive)
	request("refresh")


func allows(id: String) -> bool:
	if not enabled or owned:
		return true
	if id.begins_with("drone_"):
		return id in FREE_DRONES
	if id.begins_with("map_"):
		return id == "map_ruins"
	if id.begins_with("mode_special_"):
		return false
	return true


func mission_allowed(mission: int, special: int = 0) -> bool:
	return not enabled or owned or (special == 0 and mission in FREE_MISSIONS)


func style_allowed(factory: bool) -> bool:
	return not enabled or owned or factory


func request(action: String) -> void:
	if not enabled or busy or action not in ["buy", "refresh", "restore"]:
		return
	if action == "buy" and (owned or price.is_empty() or status == "pending"):
		return
	busy = true
	status = action
	store_changed.emit()
	backend.request(action)


func _receive(full: bool, display_price: String, result: String, working: bool) -> void:
	var changed := owned != full
	owned = full
	price = display_price
	status = result
	busy = working
	if changed:
		access_changed.emit()
	store_changed.emit()


func show_offer() -> void:
	if not enabled or is_instance_valid(_offer):
		return
	_offer = load("res://GUI/mobile/FullVersionOffer.gd").new()
	add_child(_offer)
	if price.is_empty() and not owned and status != "pending":
		request("refresh")
