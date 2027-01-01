extends Node

## Bake the same offscreen frames the gallery requests, outside the play session.
const Editor := preload("res://workshop/scripts/workshop_presets_editor.gd")
const Presets := preload("res://workshop/resources/drone_preset_definition.gd")
var output := OS.get_environment("PARITY_OUTPUT")


func _ready() -> void:
	if output.is_empty() or not OS.get_user_data_dir().simplify_path().begins_with(output.simplify_path() + "/"):
		get_tree().quit(2)
		return
	call_deferred("_bake")


func _bake() -> void:
	Global.menu_settings["workshop_force_volt_preview"] = true
	Graphics.set_eco_mode(false, false)
	var count := 0
	for tier in [1, 2, 0]:
		OS.set_environment("DRONE_QUALITY", str(tier))
		var folder := output.path_join("portraits/%d" % tier)
		DirAccess.make_dir_recursive_absolute(folder)
		for index in DroneCatalog.menu_display_order():
			var rig := WorkshopThumbnailRenderer.new()
			add_child(rig)
			var id := str(DroneCatalog.preset(index).get("id", ""))
			var entries := Editor._get_preset_meta_map(index, id)
			for preset in Presets.get_all_presets():
				var key := "preset_%s_th_%d" % [preset.id, index]
				var file := folder.path_join(key + ".png")
				var entry: Dictionary = entries[preset.id]
				var texture := rig.request_thumbnail(entry.key, index, entry.cfg)
				while texture == null and rig.is_busy():
					await get_tree().process_frame
					texture = rig.get_cached_thumbnail(entry.key)
				if texture == null or texture.get_image().save_png(file) != OK:
					printerr("Failed portrait ", file)
					get_tree().quit(1)
					return
				count += 1
			rig.queue_free()
			await get_tree().process_frame
			print("PORTRAITS ", tier, " ", index, " count=", count)
	print("BAKED ", count)
	get_tree().quit()
