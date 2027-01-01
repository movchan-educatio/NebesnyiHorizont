extends "res://workshop/scripts/workshop_thumbnail_renderer.gd"

## Custom builds and non-standard profiles keep the live renderer. The
## packaged portraits are produced by the same rig from this build's presets.
func get_cached_thumbnail(key: String) -> ImageTexture:
	if _ram_cache.has(key):
		return _ram_cache[key]
	if key.begins_with("preset_") and not Graphics.is_eco_mode() and RenderingServer.get_current_rendering_method() == "forward_plus":
		var path := "res://tools/pc/portraits/%d/%s.png" % [QualityManager.level(), key.rsplit("_", true, 1)[0]]
		if FileAccess.file_exists(path):
			var frame := Image.new()
			if frame.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
				var texture := ImageTexture.create_from_image(frame)
				_store_ram(key, texture)
				return texture
	return super(key)
