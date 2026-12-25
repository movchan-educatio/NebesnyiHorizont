class_name WorkshopIcons
extends RefCounted

## Crisp pure-white vector SVG icon library for DRONE WORKSHOP.
## Rasterizes inline SVG 1.1 paths via Godot's native ThorVG (`Image.load_svg_from_string`)
## into 2x HiDPI ImageTextures tinted automatically by Godot's Button `icon_*_color` theme
## overrides. Works identically on iOS, Android, macOS, Windows, and Linux with zero
## dependency on system emoji or missing TTF glyphs.

static var _cache: Dictionary = {}

const SVG_PATHS := {
	"back": '<path d="M19 12H5" stroke="#FFFFFF" stroke-width="2.4" stroke-linecap="round"/><path d="M11 6L5 12L11 18" fill="none" stroke="#FFFFFF" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>',
	"menu": '<path d="M4 6.5H20M4 12H20M4 17.5H20" stroke="#FFFFFF" stroke-width="2.4" stroke-linecap="round"/>',
	"inspector": '<path d="M4 7H20M4 12H20M4 17H20" stroke="#FFFFFF" stroke-width="2.0" stroke-linecap="round"/><circle cx="9" cy="7" r="2.4" fill="#FFFFFF"/><circle cx="16" cy="12" r="2.4" fill="#FFFFFF"/><circle cx="10" cy="17" r="2.4" fill="#FFFFFF"/>',
	"undo": '<path d="M9 7L4 11.5L9 16" fill="none" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/><path d="M5 11.5H14.5C17.5 11.5 19.5 13.4 19.5 16C19.5 17.4 18.8 18.6 17.6 19.3" fill="none" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round"/>',
	"redo": '<path d="M15 7L20 11.5L15 16" fill="none" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/><path d="M19 11.5H9.5C6.5 11.5 4.5 13.4 4.5 16C4.5 17.4 5.2 18.6 6.4 19.3" fill="none" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round"/>',
	"compare": '<circle cx="12" cy="12" r="8.2" fill="none" stroke="#FFFFFF" stroke-width="2.2"/><path d="M12 3.8A8.2 8.2 0 0 0 12 20.2Z" fill="#FFFFFF"/>',
	"reset": '<path d="M4.8 12A7.2 7.2 0 1 0 7.1 6.7L4.5 9" fill="none" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/><path d="M4.5 4.5V9.2H9.2" fill="none" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>',
	"camera_photo": '<path d="M4 8.5C4 7.4 4.9 6.5 6 6.5H8.4L9.8 4.5H14.2L15.6 6.5H18C19.1 6.5 20 7.4 20 8.5V17.5C20 18.6 19.1 19.5 18 19.5H6C4.9 19.5 4 18.6 4 17.5Z" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linejoin="round"/><circle cx="12" cy="13" r="3.4" fill="none" stroke="#FFFFFF" stroke-width="2.1"/><circle cx="17.2" cy="9.4" r="1.0" fill="#FFFFFF"/>',
	"hide_ui": '<path d="M4 9V4H9M15 4H20V9M20 15V20H15M9 20H4V15" fill="none" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>',
	"show_ui": '<path d="M9 4V9H4M20 9H15V4M15 20V15H20M4 15H9V20" fill="none" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>',
	"sun": '<circle cx="12" cy="12" r="4.0" fill="#FFFFFF"/><path d="M12 2.8V5.2M12 18.8V21.2M2.8 12H5.2M18.8 12H21.2M5.5 5.5L7.2 7.2M16.8 16.8L18.5 18.5M18.5 5.5L16.8 7.2M7.2 16.8L5.5 18.5" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round"/>',
	"moon": '<path d="M18.5 14.5A7.2 7.2 0 0 1 9.5 5.5A7.5 7.5 0 1 0 18.5 14.5Z" fill="#FFFFFF"/>',
	"rotate": '<path d="M18.5 9.2A7.2 7.2 0 0 0 5.5 8.8M5.5 14.8A7.2 7.2 0 0 0 18.5 15.2" fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round"/><path d="M15.8 9.4H19.4V5.8M8.2 14.6H4.6V18.2" fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>',
	"pause": '<rect x="6" y="4.5" width="4.4" height="15" rx="1.4" fill="#FFFFFF"/><rect x="13.6" y="4.5" width="4.4" height="15" rx="1.4" fill="#FFFFFF"/>',
	"propeller": '<circle cx="12" cy="12" r="2.2" fill="#FFFFFF"/><path d="M12 9.8C10.4 6.0 10.6 3.0 12.6 2.8C14.6 2.6 15.4 5.4 13.4 9.8Z" fill="#FFFFFF"/><path d="M13.9 13.1C18.0 13.6 20.6 15.2 19.8 17.0C19.0 18.8 16.1 18.2 13.1 14.2Z" fill="#FFFFFF"/><path d="M10.1 13.1C7.0 16.4 4.4 17.2 3.5 15.5C2.6 13.8 4.9 11.6 9.8 11.6Z" fill="#FFFFFF"/>',
	"explode": '<path d="M12 3.2L20 7.2L12 11.2L4 7.2Z" fill="#FFFFFF"/><path d="M4 12.2L12 16.2L20 12.2" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/><path d="M4 16.8L12 20.8L20 16.8" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>',
	"sparkle": '<path d="M12 2.5L14.4 9.6L21.5 12L14.4 14.4L12 21.5L9.6 14.4L2.5 12L9.6 9.6Z" fill="#FFFFFF"/>',
	"crosshair": '<circle cx="12" cy="12" r="6.2" fill="none" stroke="#FFFFFF" stroke-width="2.1"/><circle cx="12" cy="12" r="1.8" fill="#FFFFFF"/><path d="M12 2.5V5.5M12 18.5V21.5M2.5 12H5.5M18.5 12H21.5" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round"/>',
	"check": '<path d="M4.5 12.5L9.6 17.6L19.8 6.8" fill="none" stroke="#FFFFFF" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>',
	"close": '<path d="M6 6L18 18M18 6L6 18" stroke="#FFFFFF" stroke-width="2.6" stroke-linecap="round"/>',
	"play": '<path d="M7 4.8L19.5 12L7 19.2Z" fill="#FFFFFF" stroke="#FFFFFF" stroke-width="1.5" stroke-linejoin="round"/>',
	"star_filled": '<path d="M12 2.8L14.9 8.6L21.3 9.5L16.6 14.0L17.8 20.4L12 17.3L6.2 20.4L7.4 14.0L2.7 9.5L9.1 8.6Z" fill="#FFFFFF"/>',
	"star_outline": '<path d="M12 3.2L14.7 8.7L20.8 9.6L16.4 13.8L17.5 19.9L12 17.0L6.5 19.9L7.6 13.8L3.2 9.6L9.3 8.7Z" fill="none" stroke="#FFFFFF" stroke-width="2.0" stroke-linejoin="round"/>',
	"lock": '<rect x="5" y="10.5" width="14" height="10" rx="2.2" fill="none" stroke="#FFFFFF" stroke-width="2.2"/><path d="M8.2 10.5V7.5A3.8 3.8 0 0 1 15.8 7.5V10.5" fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round"/><circle cx="12" cy="15.5" r="1.5" fill="#FFFFFF"/>',
	"unlock": '<rect x="5" y="10.5" width="14" height="10" rx="2.2" fill="none" stroke="#FFFFFF" stroke-width="2.2"/><path d="M8.2 10.5V7.5A3.8 3.8 0 0 1 15.5 6.0" fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round"/><circle cx="12" cy="15.5" r="1.5" fill="#FFFFFF"/>',
	"copy": '<rect x="9" y="8.5" width="11" height="12" rx="2" fill="none" stroke="#FFFFFF" stroke-width="2.1"/><path d="M6 15.5H5.5A1.8 1.8 0 0 1 3.7 13.7V5.3A1.8 1.8 0 0 1 5.5 3.5H13.5A1.8 1.8 0 0 1 15.3 5.3V6" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round"/>',
	"paste": '<rect x="5" y="5.5" width="14" height="15.5" rx="2" fill="none" stroke="#FFFFFF" stroke-width="2.1"/><path d="M9 4H15V7H9Z" fill="#FFFFFF"/><path d="M8.5 12H15.5M8.5 16H13.5" stroke="#FFFFFF" stroke-width="2.0" stroke-linecap="round"/>',
	"eyedropper": '<path d="M18.8 5.2A2.4 2.4 0 0 0 15.4 5.2L13 7.6L16.4 11L18.8 8.6A2.4 2.4 0 0 0 18.8 5.2Z" fill="#FFFFFF"/><path d="M13.6 8.2L5.5 16.3L4.5 19.5L7.7 18.5L15.8 10.4" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/><path d="M11.6 6.8L17.2 12.4" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round"/>',
	"edit": '<path d="M15.8 4.4L19.6 8.2L8.4 19.4L4.2 19.8L4.6 15.6Z" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linejoin="round"/><path d="M13.5 6.7L17.3 10.5" stroke="#FFFFFF" stroke-width="2.0"/>',
	"dice": '<rect x="3.8" y="3.8" width="16.4" height="16.4" rx="3.2" fill="none" stroke="#FFFFFF" stroke-width="2.1"/><circle cx="8.4" cy="8.4" r="1.4" fill="#FFFFFF"/><circle cx="15.6" cy="8.4" r="1.4" fill="#FFFFFF"/><circle cx="12" cy="12" r="1.4" fill="#FFFFFF"/><circle cx="8.4" cy="15.6" r="1.4" fill="#FFFFFF"/><circle cx="15.6" cy="15.6" r="1.4" fill="#FFFFFF"/>',
	"wear": '<path d="M12 3.5C12 3.5 6.2 10.2 6.2 14.4A5.8 5.8 0 0 0 17.8 14.4C17.8 10.2 12 3.5 12 3.5Z" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linejoin="round"/><circle cx="10.2" cy="14.5" r="1.3" fill="#FFFFFF"/><circle cx="14.0" cy="15.6" r="1.0" fill="#FFFFFF"/>',
	"clean": '<path d="M11 3L12.7 8.3L18 10L12.7 11.7L11 17L9.3 11.7L4 10L9.3 8.3Z" fill="#FFFFFF"/><path d="M18.2 14.2L19.1 16.9L21.8 17.8L19.1 18.7L18.2 21.4L17.3 18.7L14.6 17.8L17.3 16.9Z" fill="#FFFFFF"/>',
	"scene": '<path d="M3.5 11.2L12 4.2L20.5 11.2" fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/><path d="M6 10.2V19.5H18V10.2" fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linejoin="round"/><rect x="10" y="14" width="4" height="5.5" fill="#FFFFFF"/>',
	"eye": '<path d="M2.8 12C5.0 7.6 8.2 5.6 12 5.6C15.8 5.6 19.0 7.6 21.2 12C19.0 16.4 15.8 18.4 12 18.4C8.2 18.4 5.0 16.4 2.8 12Z" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linejoin="round"/><circle cx="12" cy="12" r="3.0" fill="#FFFFFF"/>',
	"shield": '<path d="M12 3L19.2 6.0V11.8C19.2 16.2 16.0 19.6 12 21C8.0 19.6 4.8 16.2 4.8 11.8V6.0Z" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linejoin="round"/><path d="M12 7.5V16.5" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round"/>',
	"symmetry": '<path d="M12 3.5V20.5" stroke="#FFFFFF" stroke-width="2.0" stroke-linecap="round"/><path d="M9 7L4 12L9 17Z" fill="#FFFFFF"/><path d="M15 7L20 12L15 17Z" fill="none" stroke="#FFFFFF" stroke-width="2.0" stroke-linejoin="round"/>',
	"flip_h": '<path d="M4 12H20M8 8L4 12L8 16M16 8L20 12L16 16" fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>',
	"flip_v": '<path d="M12 4V20M8 8L12 4L16 8M8 16L12 20L16 16" fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>',
	"up": '<path d="M6 15L12 9L18 15" fill="none" stroke="#FFFFFF" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>',
	"down": '<path d="M6 9L12 15L18 9" fill="none" stroke="#FFFFFF" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>',
	"plus": '<path d="M12 5V19M5 12H19" stroke="#FFFFFF" stroke-width="2.5" stroke-linecap="round"/>',
	"warning": '<path d="M12 3.5L21 19.5H3Z" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linejoin="round"/><path d="M12 9.5V14.0" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round"/><circle cx="12" cy="17.0" r="1.2" fill="#FFFFFF"/>',
	"align_left": '<path d="M4 6.5H19M4 12H14M4 17.5H17" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round"/>',
	"align_center": '<path d="M4.5 6.5H19.5M7 12H17M5.5 17.5H18.5" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round"/>',
	"align_right": '<path d="M5 6.5H20M10 12H20M7 17.5H20" stroke="#FFFFFF" stroke-width="2.3" stroke-linecap="round"/>',
	"coin": '<path d="M12 3L20.5 12L12 21L3.5 12Z" fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linejoin="round"/><circle cx="12" cy="12" r="2.6" fill="#FFFFFF"/>',

	# Category icons (15 left-rail workshop categories)
	"cat_drones": '<path d="M6.5 6.5L17.5 17.5M17.5 6.5L6.5 17.5" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round"/><circle cx="5.8" cy="5.8" r="2.8" fill="none" stroke="#FFFFFF" stroke-width="1.9"/><circle cx="18.2" cy="5.8" r="2.8" fill="none" stroke="#FFFFFF" stroke-width="1.9"/><circle cx="5.8" cy="18.2" r="2.8" fill="none" stroke="#FFFFFF" stroke-width="1.9"/><circle cx="18.2" cy="18.2" r="2.8" fill="none" stroke="#FFFFFF" stroke-width="1.9"/><rect x="9.5" y="8.5" width="5" height="7" rx="1.5" fill="#FFFFFF"/>',
	"cat_quick": '<path d="M13.5 2.5L5.2 13.2H11.6L10.4 21.5L18.8 10.8H12.4Z" fill="#FFFFFF"/>',
	"cat_presets": '<path d="M10.5 3L12.4 8.6L18 10.5L12.4 12.4L10.5 18L8.6 12.4L3 10.5L8.6 8.6Z" fill="#FFFFFF"/><path d="M18.2 14L19.1 16.9L22 17.8L19.1 18.7L18.2 21.6L17.3 18.7L14.4 17.8L17.3 16.9Z" fill="#FFFFFF"/>',
	"cat_paint": '<path d="M12 3.2C12 3.2 6.0 10.4 6.0 14.8A6.0 6.0 0 0 0 18.0 14.8C18.0 10.4 12 3.2 12 3.2Z" fill="#FFFFFF"/>',
	"cat_materials": '<path d="M12 3.5L20 8.5L12 13.5L4 8.5Z" fill="#FFFFFF"/><path d="M4 13.2L12 18.2L20 13.2" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>',
	"cat_liveries": '<rect x="3.5" y="4.5" width="17" height="15" rx="2.5" fill="none" stroke="#FFFFFF" stroke-width="2.1"/><path d="M7 19.5L14 4.5M12 19.5L19 4.5" stroke="#FFFFFF" stroke-width="2.4" stroke-linecap="round"/>',
	"cat_stickers": '<path d="M5 4.5H19V14.2L14.2 19.5H5Z" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linejoin="round"/><path d="M14.2 19.5V14.2H19" fill="none" stroke="#FFFFFF" stroke-width="2.0" stroke-linejoin="round"/><circle cx="10.2" cy="10.2" r="2.2" fill="#FFFFFF"/>',
	"cat_frame": '<path d="M12 3L19.8 7.5V16.5L12 21L4.2 16.5V7.5Z" fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linejoin="round"/><circle cx="12" cy="12" r="2.6" fill="#FFFFFF"/>',
	"cat_propellers": '<circle cx="12" cy="12" r="2.2" fill="#FFFFFF"/><path d="M12 9.8C10.4 6.0 10.6 3.0 12.6 2.8C14.6 2.6 15.4 5.4 13.4 9.8Z" fill="#FFFFFF"/><path d="M13.9 13.1C18.0 13.6 20.6 15.2 19.8 17.0C19.0 18.8 16.1 18.2 13.1 14.2Z" fill="#FFFFFF"/><path d="M10.1 13.1C7.0 16.4 4.4 17.2 3.5 15.5C2.6 13.8 4.9 11.6 9.8 11.6Z" fill="#FFFFFF"/>',
	"cat_motors": '<circle cx="12" cy="12" r="5.4" fill="none" stroke="#FFFFFF" stroke-width="2.2"/><circle cx="12" cy="12" r="2.0" fill="#FFFFFF"/><path d="M12 3.2V6.0M12 18.0V20.8M3.2 12H6.0M18.0 12H20.8M5.8 5.8L7.8 7.8M16.2 16.2L18.2 18.2M18.2 5.8L16.2 7.8M7.8 16.2L5.8 18.2" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round"/>',
	"cat_battery": '<rect x="6.5" y="5.5" width="11" height="15.5" rx="2.0" fill="none" stroke="#FFFFFF" stroke-width="2.1"/><rect x="9.5" y="2.8" width="5" height="2.7" rx="0.8" fill="#FFFFFF"/><path d="M12.6 9.0L9.4 13.5H12.2L11.4 17.4L14.6 12.9H11.8Z" fill="#FFFFFF"/>',
	"cat_camera": '<rect x="3.5" y="6.2" width="17" height="11.6" rx="2.4" fill="none" stroke="#FFFFFF" stroke-width="2.1"/><circle cx="12" cy="12" r="3.4" fill="none" stroke="#FFFFFF" stroke-width="2.1"/><circle cx="12" cy="12" r="1.2" fill="#FFFFFF"/>',
	"cat_antenna": '<path d="M12 20.5V10.5" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round"/><circle cx="12" cy="9.5" r="2.0" fill="#FFFFFF"/><path d="M8.0 6.5A5.8 5.8 0 0 1 16.0 6.5M5.2 4.0A9.5 9.5 0 0 1 18.8 4.0" fill="none" stroke="#FFFFFF" stroke-width="2.0" stroke-linecap="round"/>',
	"cat_lighting": '<path d="M9.2 16.2H14.8M9.8 19.2H14.2M8.8 14.0C7.1 12.8 6.4 11.1 6.4 9.2A5.6 5.6 0 1 1 17.6 9.2C17.6 11.1 16.9 12.8 15.2 14.0" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>',
	"cat_accessories": '<path d="M12 3L19.2 6.0V11.8C19.2 16.2 16.0 19.6 12 21C8.0 19.6 4.8 16.2 4.8 11.8V6.0Z" fill="none" stroke="#FFFFFF" stroke-width="2.1" stroke-linejoin="round"/><path d="M12 8.2V15.4M8.4 11.8H15.6" stroke="#FFFFFF" stroke-width="2.1" stroke-linecap="round"/>',
}

const CATEGORY_ICON_MAP := {
	"drones": "cat_drones",
	"quick": "cat_quick",
	"presets": "cat_presets",
	"paint": "cat_paint",
	"materials": "cat_materials",
	"liveries": "cat_liveries",
	"stickers": "cat_stickers",
	"frame": "cat_frame",
	"propellers": "cat_propellers",
	"motors": "cat_motors",
	"battery": "cat_battery",
	"camera": "cat_camera",
	"antenna": "cat_antenna",
	"lighting": "cat_lighting",
	"accessories": "cat_accessories",
}


static func get_category_icon_id(cat_id: String) -> String:
	return str(CATEGORY_ICON_MAP.get(cat_id, "cat_drones"))


## Returns a cached crisp pure-white SVG ImageTexture suitable for Button.icon or TextureRect.
## Rasterizes at 2x HiDPI (min 36px, max 96px) so icons stay razor-sharp on iPhone Retina displays.
static func get_icon(icon_id: String, display_px: int = 24) -> ImageTexture:
	var disp := clampi(display_px, 14, 64)
	var raster_px := clampi(disp * 2, 36, 96)
	var key := "%s_%d_%d" % [icon_id, disp, raster_px]
	if _cache.has(key):
		return _cache[key] as ImageTexture

	var body := str(SVG_PATHS.get(icon_id, SVG_PATHS["sparkle"]))
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24">%s</svg>' % [
		raster_px, raster_px, body
	]
	var img := Image.new()
	if img.load_svg_from_string(svg) != OK:
		img = Image.create(raster_px, raster_px, false, Image.FORMAT_RGBA8)
		img.fill(Color(1.0, 1.0, 1.0, 0.0))
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	img.fix_alpha_edges()
	var tex := ImageTexture.create_from_image(img)
	tex.set_size_override(Vector2i(disp, disp))
	if _cache.size() > 220:
		_cache.clear()
	_cache[key] = tex
	return tex


static func clear_cache() -> void:
	_cache.clear()
