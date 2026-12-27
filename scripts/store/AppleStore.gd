extends Node
## Process-local mailbox shared with the Swift app target on the main thread.
## A fresh session prevents inherited launch variables from granting access.

signal snapshot(full: bool, price: String, result: String, working: bool)

const COMMAND := "SKY_STORE_REQUEST"
const RESPONSE := "SKY_STORE_SNAPSHOT"
var _session := Crypto.new().generate_random_bytes(16).hex_encode()
var _serial := 0
var _last := ""
var _deadline := 0
var _full := false


func _ready() -> void:
	var timer := Timer.new()
	timer.wait_time = 0.25
	timer.timeout.connect(_poll)
	add_child(timer)
	timer.start()


func request(action: String) -> void:
	_serial += 1
	_deadline = Time.get_ticks_msec() + 8000
	OS.set_environment(COMMAND, JSON.stringify({"session": _session, "serial": _serial,
			"action": action, "product": FullVersion.PRODUCT_ID}))


func _poll() -> void:
	if _deadline > 0 and Time.get_ticks_msec() >= _deadline:
		_deadline = 0
		snapshot.emit(_full, "", "unavailable", false)
	var raw := OS.get_environment(RESPONSE)
	if raw == _last or raw.is_empty():
		return
	_last = raw
	var data: Variant = JSON.parse_string(raw)
	if not data is Dictionary or data.get("session") != _session or int(data.get("serial", -1)) != _serial:
		return
	_deadline = 0
	_full = data.get("full") == true
	snapshot.emit(_full, str(data.get("price", "")), str(data.get("status", "")), data.get("busy") == true)
