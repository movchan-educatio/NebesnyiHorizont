extends RefCounted

# Single source for the studio swatches and the mipmapped vinyl on the model.
# The wrap channels store coverage of contrast ink, accent and pearl respectively.
const WRAPS := {
	"racing": '<path fill="#f00" d="M0 14H100V42H0Z M0 48H100V53H0Z"/><path fill="#0f0" d="M0 33H100V42H0Z"/><path fill="#00f" d="M0 14H100V17H0Z"/>',
	"checks": '<path fill="#f00" d="M0 17H100V67H0Z"/><path fill="#00f" d="M0 17h25v25H0z M50 17h25v25H50z M25 42h25v25H25z M75 42h25v25H75z"/><path fill="#0f0" d="M0 72H100V80H0Z"/>',
	"chevron": '<path fill="#f00" d="M0 42L50 7L100 42V87L50 52L0 87Z"/><path fill="#0f0" d="M0 68L50 33L100 68V79L50 44L0 79Z"/><path fill="#00f" d="M0 42L50 7L100 42V46L50 11L0 46Z"/>',
	"shard": '<path fill="#f00" d="M0 0H48L16 33L0 27Z M48 0H100L72 41L38 51Z M0 27L38 51L0 100Z M38 51L100 27V100H48Z"/><path fill="#0f0" d="M0 100L38 51L18 92Z M72 41L100 27L63 65Z"/><path fill="#00f" d="M16 33L48 0L31 25Z M48 100L100 82V87Z"/>',
	"pulse": '<path fill="none" stroke="#f00" stroke-width="22" d="M-5 56H24L44 22L57 77L74 56H105"/><path fill="none" stroke="#0f0" stroke-width="6" d="M-5 56H24L44 22L57 77L74 56H105"/><circle fill="#00f" cx="24" cy="56" r="6"/>',
	"drift": '<path fill="#f00" d="M0 32C38 32 62 5 100 5V36C62 36 38 72 0 72Z M0 5C38 5 62 32 100 32V72C62 72 38 36 0 36Z"/><path fill="none" stroke="#0f0" stroke-width="9" d="M0 61C38 61 62 17 100 17 M0 17C38 17 62 61 100 61"/><path fill="none" stroke="#00f" stroke-width="3" d="M0 78C38 78 62 43 100 43 M0 43C38 43 62 78 100 78"/>'
}
const DECALS := {
	"bolt": '<path d="M38 5H87L61 38H88L22 95L34 59H12Z"/><path fill="#ffae16" d="M43 13H71L46 45H69L37 74L45 51H24Z"/><path fill="#fff594" d="M43 13H71L34 42Z"/>',
	"fox": '<path d="M5 9L36 24L50 20L64 24L95 9L88 49L94 61L50 93L6 61L12 49Z"/><path fill="#ff582b" d="M14 21L36 33L50 28L64 33L86 21L78 51L61 56L50 75L39 56L22 51Z"/><path fill="#ffae36" d="M36 33L50 28L64 33L50 69Z"/><path d="M19 36L42 49L46 62L25 53Z M81 36L58 49L54 62L75 53Z"/><path fill="#fff6df" d="M17 58L38 63L50 82Z M83 58L62 63L50 82Z"/>',
	"orbit": '<circle cx="50" cy="50" r="39"/><circle fill="#8854ff" cx="50" cy="50" r="31"/><path fill="#fb60b2" d="M20 50Q34 13 71 28Q44 28 20 50Z"/><path d="M14 47C-22 86 71 47 84 29L76 25C127 9 65 75 12 75Q-6 74 14 47Z"/><path fill="#60fff4" d="M8 59C4 85 100 34 89 24C117 37 -5 99 8 59Z"/><circle fill="white" cx="40" cy="35" r="6"/>',
	"fang": '<path d="M6 21L50 33L94 21L88 65L68 88L50 80L32 88L12 65Z"/><path fill="#ff2862" d="M14 31L50 42L86 31L79 62L66 78L50 70L34 78L21 62Z"/><path d="M19 39L50 49L81 39L65 69L50 61L35 69Z"/><path fill="white" d="M23 39L39 44L34 70Z M77 39L61 44L66 70Z M42 46L58 46L50 57Z"/>',
	"bot": '<path d="M16 29H37V19L31 14L37 5H63L69 14L63 19V29H84L95 44V72L78 89H22L5 72V44Z"/><path fill="#45ebcd" d="M22 36H78L87 48V67L73 81H27L13 67V48Z"/><rect x="20" y="44" width="60" height="26" rx="11"/><path fill="#deff65" d="M30 49H40V64H30Z M60 49H70V64H60Z M42 11H58V17H42Z"/>',
	"flare": '<path d="M27 91Q-4 69 18 32L28 47Q46 27 36 5Q65 15 67 41L79 26Q108 71 70 91Z"/><path fill="#ff3856" d="M32 84Q11 72 20 49L30 61Q53 39 48 21Q63 34 58 60L78 43Q89 71 65 84Z"/><path fill="#ffcf34" d="M42 85Q29 73 50 51L54 71L67 63Q66 82 57 85Z"/>'
}

static var _cache := {}


static func texture(key: String, preview := false) -> Texture2D:
	var wrap := key in WRAPS
	var id := key + "_preview" if wrap and preview else key
	if _cache.has(id):
		return _cache[id]
	var art: String = WRAPS[key] if wrap else DECALS[key]
	if wrap:
		art = '<rect width="100" height="100" fill="#000"/>' + art
		if preview:
			art = art.replace("#000", "#526280").replace("#f00", "#101626").replace("#0f0", "#ffbe24").replace("#00f", "#f4ffff")
	else:
		# Draw a continuous die-cut edge beneath all of the interior shapes.
		art = '<g stroke="#f5faff" stroke-width="7" stroke-linejoin="round">' + art + '</g>' + art
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 100 100" fill="#0d1121">' + art + '</svg>'
	var image := Image.new()
	if image.load_svg_from_string(svg) != OK:
		push_error("Invalid paint artwork " + key)
		return null
	if not wrap:
		image.fix_alpha_edges()
	image.generate_mipmaps()
	_cache[id] = ImageTexture.create_from_image(image)
	return _cache[id]
