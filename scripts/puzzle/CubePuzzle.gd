class_name CubePuzzle
extends Puzzle
## An NxNxN twisty cube. Builds the shell cubies, and implements the Puzzle hooks
## for face turns (axis + layer + direction). Move = { axis:int, layer:int, dir:int }.

const AXES := [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]
const DRAG_THRESHOLD := 16.0

@export var size: int = 3

var cubies: Array[Node3D] = []

# Drag state.
var _picked := false
var _consumed := false
var _start := Vector2.ZERO
var _hit_cubie: Node3D = null
var _hit_normal := Vector3.ZERO
var _hit_point := Vector3.ZERO

func _ready() -> void:
	_build()

# --- build -------------------------------------------------------------------

func _build() -> void:
	var off := (size - 1) / 2.0
	for i in size:
		for j in size:
			for k in size:
				var on_shell := i == 0 or i == size - 1 \
					or j == 0 or j == size - 1 \
					or k == 0 or k == size - 1
				if not on_shell:
					continue
				_make_cubie([i, j, k], off)

func _make_cubie(idx: Array, off: float) -> void:
	var c := Node3D.new()
	c.position = Vector3(idx[0] - off, idx[1] - off, idx[2] - off)
	add_child(c)
	cubies.append(c)

	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.95, 0.95, 0.95)
	body.mesh = bm
	body.material_override = StickerFactory.body_material()
	c.add_child(body)

	var sb := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.98, 0.98, 0.98)
	shape.shape = box
	sb.add_child(shape)
	c.add_child(sb)

	var stickers := []
	for axis in 3:
		for s in [-1, 1]:
			var at_min: bool = idx[axis] == 0 and s == -1
			var at_max: bool = idx[axis] == size - 1 and s == 1
			if not (at_min or at_max):
				continue
			var dir: Vector3 = AXES[axis] * float(s)
			var color := StickerFactory.color_for(dir)
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(0.85, 0.85)
			q.mesh = qm
			q.material_override = StickerFactory.sticker_material(color)
			q.transform = Transform3D(StickerFactory.basis_from_z(dir), dir * 0.481)
			c.add_child(q)
			stickers.append({"normal": dir, "color": color})
	c.set_meta("stickers", stickers)

# --- layer helpers -----------------------------------------------------------

func index_along(c: Node3D, axis: int) -> int:
	var off := (size - 1) / 2.0
	return int(round(c.position[axis] + off))

func _layer_cubies(axis: int, layer: int) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for c in cubies:
		if index_along(c, axis) == layer:
			out.append(c)
	return out

# --- Puzzle hooks ------------------------------------------------------------

func _prepare_move(move: Dictionary) -> Dictionary:
	var axis: int = move["axis"]
	var nodes := _layer_cubies(axis, move["layer"])
	return {"nodes": nodes, "axis": AXES[axis], "angle": float(move["dir"]) * (PI / 2.0)}

func _invert(move: Dictionary) -> Dictionary:
	return {"axis": move["axis"], "layer": move["layer"], "dir": -int(move["dir"])}

func _random_move() -> Dictionary:
	return {
		"axis": randi() % 3,
		"layer": randi() % size,
		"dir": 1 if randi() % 2 == 0 else -1,
	}

func is_solved() -> bool:
	for axis in 3:
		for s in [-1, 1]:
			var dir: Vector3 = AXES[axis] * float(s)
			var target := (size - 1) if s > 0 else 0
			var face_color = null
			for c in cubies:
				if index_along(c, axis) != target:
					continue
				var col = _sticker_color_facing(c, dir)
				if col == null:
					continue
				if face_color == null:
					face_color = col
				elif not col.is_equal_approx(face_color):
					return false
	return true

func _sticker_color_facing(c: Node3D, world_dir: Vector3):
	var stickers: Array = c.get_meta("stickers", [])
	for st in stickers:
		var wn: Vector3 = (c.transform.basis * st["normal"]).normalized()
		if wn.dot(world_dir) > 0.9:
			return st["color"]
	return null

# --- input -------------------------------------------------------------------

func handle_press(camera: Camera3D, pos: Vector2) -> bool:
	if _busy:
		return false
	var r := _raycast(camera, pos)
	if r.is_empty():
		return false
	var cubie = r["collider"].get_parent()
	if not cubies.has(cubie):
		return false
	_picked = true
	_consumed = false
	_start = pos
	_hit_cubie = cubie
	_hit_normal = _snap_axis(r["normal"])
	_hit_point = r["position"]
	return true

func handle_drag(camera: Camera3D, pos: Vector2) -> void:
	if not _picked or _consumed or _busy:
		return
	if (pos - _start).length() > DRAG_THRESHOLD:
		_do_face_turn(camera, pos - _start)
		_consumed = true

func handle_release() -> void:
	_picked = false

## Convert the drag into (axis, layer, dir). The rotation axis = normal x drag,
## so the touched face point follows the finger.
func _do_face_turn(camera: Camera3D, drag_screen: Vector2) -> void:
	var normal_axis := _major_axis(_hit_normal)
	var best := Vector3.ZERO
	var best_dot := -2.0
	for a in 3:
		if a == normal_axis:
			continue
		for sgn in [1.0, -1.0]:
			var t: Vector3 = AXES[a] * sgn
			var p0 := camera.unproject_position(_hit_point)
			var p1 := camera.unproject_position(_hit_point + t * 0.6)
			var sd := p1 - p0
			if sd.length() < 1.0:
				continue
			var dt := sd.normalized().dot(drag_screen.normalized())
			if dt > best_dot:
				best_dot = dt
				best = t
	if best == Vector3.ZERO:
		return
	var axis_signed := _snap_axis(_hit_normal.cross(best))
	var ai := _major_axis(axis_signed)
	var dir := int(signf(axis_signed[ai]))
	var layer := index_along(_hit_cubie, ai)
	do_move({"axis": ai, "layer": layer, "dir": dir}, true)

func _snap_axis(v: Vector3) -> Vector3:
	var ai := _major_axis(v)
	var out := Vector3.ZERO
	out[ai] = signf(v[ai])
	return out

func _major_axis(v: Vector3) -> int:
	var ax := absf(v.x)
	var ay := absf(v.y)
	var az := absf(v.z)
	if ax >= ay and ax >= az:
		return 0
	if ay >= az:
		return 1
	return 2
