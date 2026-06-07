class_name StickerFactory
extends RefCounted
## Builds the look of a single cubie: a solid black, rounded-edged body with a
## rounded colored sticker on each outward face. Materials and the rounded-rect
## alpha mask are generated once and cached statically so every cubie shares them.

# The 6 sticker colors, keyed by (axis, sign). axis: 0=X, 1=Y, 2=Z.
const FACE_COLORS := {
	Vector3i(1, 0, 0): Color("e23b3b"),   # +X red
	Vector3i(-1, 0, 0): Color("e87b1e"),  # -X orange
	Vector3i(0, 1, 0): Color("f6f6f6"),   # +Y white
	Vector3i(0, -1, 0): Color("f5d20b"),  # -Y yellow
	Vector3i(0, 0, 1): Color("2f6df0"),   # +Z blue
	Vector3i(0, 0, -1): Color("3ec46b"),  # -Z green
}

static var _mask: Texture2D = null
static var _circle_mask: Texture2D = null
static var _body_mat: StandardMaterial3D = null
static var _sticker_mats := {}
static var _circle_mats := {}

static func color_for(dir: Vector3) -> Color:
	var key := Vector3i(round(dir.x), round(dir.y), round(dir.z))
	return FACE_COLORS.get(key, Color.MAGENTA)

static func body_material() -> StandardMaterial3D:
	if _body_mat == null:
		_body_mat = StandardMaterial3D.new()
		_body_mat.albedo_color = Color(0.04, 0.04, 0.05)
		_body_mat.roughness = 0.55
		_body_mat.metallic = 0.0
	return _body_mat

static func sticker_material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _sticker_mats.has(key):
		return _sticker_mats[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _rounded_mask()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.4
	mat.metallic = 0.0
	# Slight emission so colors stay readable from any angle.
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.12
	_sticker_mats[key] = mat
	return mat

## Circular color piece, used for the polyhedron puzzles (octahedron and
## megaminx) so each facelet reads as a round colored dot on the black body.
## Unshaded so the pieces show a flat, vivid color and never catch light
## reflections / specular highlights.
static func circle_sticker_material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _circle_mats.has(key):
		return _circle_mats[key]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.albedo_texture = _circle_mask_tex()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_circle_mats[key] = mat
	return mat

## A white filled circle on a transparent background (alpha mask for round pieces).
static func _circle_mask_tex() -> Texture2D:
	if _circle_mask != null:
		return _circle_mask
	var s := 128
	var c := s / 2.0
	var r := s / 2.0 - 2.0
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in s:
		for x in s:
			var d := Vector2(float(x) - c + 0.5, float(y) - c + 0.5).length()
			if d <= r:
				var a: float = clamp(r - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a))
	_circle_mask = ImageTexture.create_from_image(img)
	return _circle_mask

## A white rounded-rectangle on a transparent background, used as the sticker's
## alpha mask (multiplied by albedo_color -> rounded colored tile).
static func _rounded_mask() -> Texture2D:
	if _mask != null:
		return _mask
	var s := 128
	var r := 26.0
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in s:
		for x in s:
			var px := float(x)
			var py := float(y)
			# Nearest point inside the inner rectangle (corners excluded).
			var cx: float = clamp(px, r, s - r)
			var cy: float = clamp(py, r, s - r)
			var d := Vector2(px - cx, py - cy).length()
			if d <= r:
				# Soft 1px edge for anti-aliasing.
				var a: float = clamp(r - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a))
	_mask = ImageTexture.create_from_image(img)
	return _mask

## Basis whose +Z axis points along `zdir` (orients a QuadMesh to face outward).
static func basis_from_z(zdir: Vector3) -> Basis:
	var z := zdir.normalized()
	var up := Vector3.UP
	if absf(z.dot(up)) > 0.99:
		up = Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x).normalized()
	return Basis(x, y, z)
