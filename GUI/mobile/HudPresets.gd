extends RefCounted

const CORE := ["osd", "speed", "altitude"]
const EXTRA := ["ladder", "heading", "sticks", "rpm"]


static func apply(config: Dictionary, advanced: bool) -> void:
	for key in CORE:
		config[key] = true
	for key in EXTRA:
		config[key] = advanced
