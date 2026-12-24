extends Node

func _ready() -> void:
	var caption := preload("res://GUI/mobile/FlightCaption.gd").new()
	var failures := 0
	for mode in [Global.PlayMode.TRAINING, Global.PlayMode.TUTORIAL]:
		caption.configure(mode, false, "MAP", "DETAIL")
		if not caption.text.contains("і") or caption.text.contains("DETAIL"):
			failures += 1
		caption.configure(mode, true, "MAP", "DETAIL")
		if not caption.text.contains(" ") or caption.text.contains("і") or caption.text.contains("DETAIL"):
			failures += 1
	caption.configure(Global.PlayMode.COMBAT, true, "MAP", "DETAIL")
	if caption.text != "MAP // DETAIL":
		failures += 1
	caption.free()
	print("[FlightCaption] failures=", failures)
	get_tree().quit(failures)
