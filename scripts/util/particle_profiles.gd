extends RefCounted
## Small immutable lookup textures shared across emitters, including pooled FX.

static var _contraction: CurveTexture
static var _expansion: CurveTexture
static var _smoke: GradientTexture1D
static var _embers: GradientTexture1D
static var _fade: GradientTexture1D


static func expansion() -> CurveTexture:
	if _expansion == null:
		var curve := Curve.new()
		curve.max_value = 1.7
		curve.add_point(Vector2(0.0, 0.36))
		curve.add_point(Vector2(0.27, 0.95))
		curve.add_point(Vector2(0.74, 1.36))
		curve.add_point(Vector2(1.0, 1.51))
		_expansion = CurveTexture.new()
		_expansion.width = 64
		_expansion.curve = curve
	return _expansion


static func _gradient(stops: PackedFloat32Array, colors: PackedColorArray) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.offsets = stops
	gradient.colors = colors
	var tex := GradientTexture1D.new()
	tex.width = 64
	tex.gradient = gradient
	return tex


static func smoke() -> GradientTexture1D:
	if _smoke == null:
		_smoke = _gradient([0.0, 0.09, 0.42, 0.77, 1.0], [
			Color(0.14, 0.11, 0.09, 0.0), Color(0.12, 0.11, 0.10, 0.85),
			Color(0.22, 0.21, 0.20, 0.63), Color(0.39, 0.38, 0.37, 0.22),
			Color(0.52, 0.52, 0.53, 0.0)])
	return _smoke


static func embers() -> GradientTexture1D:
	if _embers == null:
		_embers = _gradient([0.0, 0.10, 0.44, 0.78, 1.0], [
			Color(1.0, 0.98, 0.72, 0.95), Color(1.0, 0.86, 0.42),
			Color(1.0, 0.43, 0.08, 0.89), Color(0.76, 0.13, 0.024, 0.52),
			Color(0.29, 0.024, 0.008, 0.0)])
	return _embers


static func fade() -> GradientTexture1D:
	if _fade == null:
		_fade = _gradient([0.0, 0.12, 0.48, 1.0], [
			Color(Color.WHITE, 0), Color.WHITE, Color(Color.WHITE, 0.81), Color(Color.WHITE, 0)])
	return _fade


static func contraction() -> CurveTexture:
	if _contraction == null:
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 1.0))
		curve.add_point(Vector2(0.45, 0.85))
		curve.add_point(Vector2(1.0, 0.10))
		_contraction = CurveTexture.new()
		_contraction.width = 64
		_contraction.curve = curve
	return _contraction
