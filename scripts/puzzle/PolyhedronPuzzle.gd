class_name PolyhedronPuzzle
extends Puzzle
## A face-turning polyhedron puzzle. Supported solids by face count:
##   8  -> octahedron    (Face-Turning Octahedron; 4-valent corners)
##   12 -> dodecahedron  (Megaminx; 3-valent corners)
##
## Model: pieces are the solid's corners (vertices), edges (midpoints) and face
## centers. Each piece carries one colored sticker per face it touches. A face
## turn rotates, around that face's normal (through the origin) by 360/sides
## degrees, exactly the pieces currently lying on that face's plane. Because the
## rotation is a symmetry of a regular face, it permutes those pieces among the
## face's slots -> a valid, solvable permutation puzzle. The universal solver in
## Puzzle handles solving with no puzzle-specific code.
##
## Move = { "face": int, "dir": int(+1/-1) }.

const TARGET_RADIUS := 1.4 # outer radius the solid is scaled to
const PLANE_EPS := 0.06 # tolerance for "piece lies on this face's plane"
const DRAG_THRESHOLD := 16.0

const PALETTE := [
	Color("e23b3b"), Color("2f6df0"), Color("3ec46b"), Color("f5d20b"),
	Color("e87b1e"), Color("f6f6f6"), Color("8e44ad"), Color("ff79c6"),
	Color("16a085"), Color("9bd62e"), Color("00bcd4"), Color("95a5a6"),
]

@export var face_count: int = 12
## Color of the solid body/core (set before adding to the tree).
@export var core_color := Color(0.45, 0.45, 0.45)

# Geometry (filled by _build).
var verts: Array[Vector3] = []
var faces: Array = [] # Array[Array[int]] ordered vertex indices
var face_normals: Array[Vector3] = []
var face_centers: Array[Vector3] = []
var face_dist: Array[float] = [] # plane distance from origin along normal
var face_angle: Array[float] = [] # turn angle = TAU / sides
var face_radius: Array[float] = [] # center->vertex distance

var pieces: Array[Node3D] = []

# Drag state.
var _picked := false
var _hit_face := -1
var _hit_piece: Node3D = null
var _start := Vector2.ZERO
var _hit_point := Vector3.ZERO

func _ready() -> void:
	_build()

# --- build -------------------------------------------------------------------

func _build() -> void:
	match face_count:
		8:
			_geo_octahedron()
		_:
			_geo_dodecahedron()
	_compute_hull_faces()
	_finalize_geometry()
	_build_core()
	_build_pieces()

func _geo_octahedron() -> void:
	verts = [
		Vector3(1, 0, 0), Vector3(-1, 0, 0),
		Vector3(0, 1, 0), Vector3(0, -1, 0),
		Vector3(0, 0, 1), Vector3(0, 0, -1),
	]

func _geo_dodecahedron() -> void:
	var phi := (1.0 + sqrt(5.0)) / 2.0
	var inv := 1.0 / phi
	verts = [
		Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(1, -1, 1), Vector3(1, -1, -1),
		Vector3(-1, 1, 1), Vector3(-1, 1, -1), Vector3(-1, -1, 1), Vector3(-1, -1, -1),
		Vector3(0, inv, phi), Vector3(0, inv, -phi), Vector3(0, -inv, phi), Vector3(0, -inv, -phi),
		Vector3(inv, phi, 0), Vector3(inv, -phi, 0), Vector3(-inv, phi, 0), Vector3(-inv, -phi, 0),
		Vector3(phi, 0, inv), Vector3(phi, 0, -inv), Vector3(-phi, 0, inv), Vector3(-phi, 0, -inv),
	]

## Generic convex-hull face finder: a face is a maximal set of coplanar vertices
## whose supporting plane has every other vertex on one side. Works for any
## convex solid given only its vertices (used for octa and dodeca).
func _compute_hull_faces() -> void:
	faces = []
	var seen := {}
	var n := verts.size()
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var nrm := (verts[j] - verts[i]).cross(verts[k] - verts[i])
				if nrm.length() < 1e-6:
					continue
				nrm = nrm.normalized()
				var d := verts[i].dot(nrm)
				var pos := 0
				var neg := 0
				for m in n:
					var s := verts[m].dot(nrm) - d
					if s > 1e-4:
						pos += 1
					elif s < -1e-4:
						neg += 1
				if pos > 0 and neg > 0:
					continue # not a supporting plane
				if pos > 0: # interior on +side -> flip outward
					nrm = - nrm
					d = -d
				# Integer-quantized key: collapses -0.0/0.0 and float jitter so a
				# face found via different vertex triples dedupes to one entry.
				var key := "%d_%d_%d" % [
					int(round(nrm.x * 1000.0)),
					int(round(nrm.y * 1000.0)),
					int(round(nrm.z * 1000.0))]
				if seen.has(key):
					continue
				seen[key] = true
				var group := []
				for m in n:
					if absf(verts[m].dot(nrm) - d) < 1e-4:
						group.append(m)
				faces.append(group)

## Scale to TARGET_RADIUS, order each face's vertices around its normal, and
## compute per-face center/normal/distance/turn-angle/radius.
func _finalize_geometry() -> void:
	var maxr := 0.0
	for v in verts:
		maxr = maxf(maxr, v.length())
	var s := TARGET_RADIUS / maxr
	for i in verts.size():
		verts[i] = verts[i] * s

	face_normals.clear()
	face_centers.clear()
	face_dist.clear()
	face_angle.clear()
	face_radius.clear()
	for fi in faces.size():
		var idxs: Array = faces[fi]
		var c := Vector3.ZERO
		for vi in idxs:
			c += verts[vi]
		c /= float(idxs.size())
		var pn: Vector3 = c.normalized()
		var b := StickerFactory.basis_from_z(pn)
		var t1: Vector3 = b.x
		var t2: Vector3 = b.y
		idxs.sort_custom(func(a, bb):
			var va: Vector3 = verts[a] - c
			var vb: Vector3 = verts[bb] - c
			return atan2(va.dot(t2), va.dot(t1)) < atan2(vb.dot(t2), vb.dot(t1)))
		faces[fi] = idxs
		var nrm: Vector3 = (verts[idxs[1]] - verts[idxs[0]]).cross(verts[idxs[2]] - verts[idxs[0]]).normalized()
		if nrm.dot(c) < 0.0:
			nrm = - nrm
		var rad := 0.0
		for vi in idxs:
			rad += (verts[vi] - c).length()
		rad /= float(idxs.size())
		face_centers.append(c)
		face_normals.append(nrm)
		face_dist.append(verts[idxs[0]].dot(nrm))
		face_angle.append(TAU / float(idxs.size()))
		face_radius.append(rad)

func _build_core() -> void:
	# A single solid black mesh just below the sticker surface; the gaps between
	# stickers read as rounded black segments.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for fi in faces.size():
		var idxs: Array = faces[fi]
		var n: Vector3 = face_normals[fi]
		for i in range(1, idxs.size() - 1):
			for vi in [idxs[0], idxs[i], idxs[i + 1]]:
				st.set_normal(n)
				st.add_vertex(verts[vi] * 0.998)
	# Keep the flat per-face normals (do NOT generate_normals, which would
	# smooth them and hide the edges between faces).
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	# mi.material_override = StickerFactory.body_material()
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = core_color # polyhedra body color
	core_mat.roughness = 0.0
	# Render both sides so the body is always solid (never see-through if a face
	# happens to be wound away from the camera).
	core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = core_mat
	add_child(mi)

func _build_pieces() -> void:
	# Face-center pieces.
	for fi in faces.size():
		var p := _new_piece(face_centers[fi])
		_add_sticker(p, fi, face_centers[fi], true)

	# Edge pieces (one per unique edge, shared by exactly two faces).
	var emap := {}
	for fi in faces.size():
		var f: Array = faces[fi]
		for i in f.size():
			var a: int = f[i]
			var b: int = f[(i + 1) % f.size()]
			var key := "%d_%d" % [mini(a, b), maxi(a, b)]
			if not emap.has(key):
				emap[key] = {"a": mini(a, b), "b": maxi(a, b), "faces": []}
			emap[key]["faces"].append(fi)
	for key in emap:
		var e = emap[key]
		var mid: Vector3 = (verts[e["a"]] + verts[e["b"]]) * 0.5
		var p := _new_piece(mid)
		for fi in e["faces"]:
			_add_sticker(p, fi, face_centers[fi].lerp(mid, 0.62))

	# Corner pieces (only if all vertices have equal valence; otherwise the
	# solid is not corner-uniform and corners can't permute consistently).
	var valence := {}
	for fi in faces.size():
		for vi in faces[fi]:
			valence[vi] = int(valence.get(vi, 0)) + 1
	var uniform := true
	var first := -1
	for vi in valence:
		if first < 0:
			first = valence[vi]
		elif valence[vi] != first:
			uniform = false
			break
	if uniform:
		for vi in verts.size():
			var p := _new_piece(verts[vi])
			for fi in faces.size():
				if faces[fi].has(vi):
					_add_sticker(p, fi, face_centers[fi].lerp(verts[vi], 0.62))

func _new_piece(center: Vector3) -> Node3D:
	var p := Node3D.new()
	p.position = center
	p.set_meta("stickers", [])
	add_child(p)
	pieces.append(p)
	return p

func _add_sticker(p: Node3D, fi: int, world_pos: Vector3, is_center := false) -> void:
	var n: Vector3 = face_normals[fi]
	var color: Color = PALETTE[fi % PALETTE.size()]
	var scale := 0.32
	# Shrink the center circle on the 8-face (octahedron) puzzle.
	if is_center and face_count == 8:
		scale = 0.22
	var tile := scale * face_radius[fi]
	var node := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(tile, tile)
	node.mesh = qm
	node.material_override = StickerFactory.circle_sticker_material(color)
	var lifted := world_pos + n * 0.02
	node.transform = Transform3D(StickerFactory.basis_from_z(n), lifted - p.position)
	p.add_child(node)

	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(tile, tile, 0.05)
	cs.shape = box
	sb.add_child(cs)
	node.add_child(sb)

	var st: Array = p.get_meta("stickers")
	st.append({"node": node, "normal": n, "color": color})
	p.set_meta("stickers", st)

# --- Puzzle hooks ------------------------------------------------------------

func _prepare_move(move: Dictionary) -> Dictionary:
	var fi: int = move["face"]
	var n: Vector3 = face_normals[fi]
	var d: float = face_dist[fi]
	var nodes: Array[Node3D] = []
	for p in pieces:
		if absf(p.position.dot(n) - d) < PLANE_EPS:
			nodes.append(p)
	# Rotate about the face's own centroid axis (identical to the origin axis
	# for the sphere-inscribed octahedron and dodecahedron).
	return {
		"nodes": nodes,
		"axis": n,
		"angle": float(move["dir"]) * face_angle[fi],
		"pivot": face_centers[fi],
	}

func _invert(move: Dictionary) -> Dictionary:
	return {"face": move["face"], "dir": - int(move["dir"])}

func _random_move() -> Dictionary:
	return {"face": randi() % faces.size(), "dir": 1 if randi() % 2 == 0 else -1}

func is_solved() -> bool:
	for fi in faces.size():
		var n: Vector3 = face_normals[fi]
		var d: float = face_dist[fi]
		var face_color = null
		for p in pieces:
			var stickers: Array = p.get_meta("stickers")
			for s in stickers:
				var node: Node3D = s["node"]
				var wp: Vector3 = p.transform * node.position
				var wn: Vector3 = (p.transform.basis * s["normal"]).normalized()
				if absf(wp.dot(n) - d) > 0.08 or wn.dot(n) < 0.95:
					continue
				if face_color == null:
					face_color = s["color"]
				elif not face_color.is_equal_approx(s["color"]):
					return false
	return true

# --- input -------------------------------------------------------------------

func handle_press(camera: Camera3D, pos: Vector2) -> bool:
	if _busy:
		return false
	var r := _raycast(camera, pos)
	if r.is_empty():
		return false
	var collider = r["collider"]
	var node = collider.get_parent() # sticker MeshInstance
	var piece = node.get_parent() if node else null
	if piece == null or not pieces.has(piece):
		return false
	_hit_piece = piece
	_hit_point = r["position"]
	_start = pos
	# The face whose facelet we touched (nearest face normal to the hit normal).
	var wn: Vector3 = (r["normal"] as Vector3).normalized()
	var best := -1
	var bd := -2.0
	for fi in face_normals.size():
		var dd: float = wn.dot(face_normals[fi])
		if dd > bd:
			bd = dd
			best = fi
	_hit_face = best
	_picked = true
	return true

func handle_drag(camera: Camera3D, pos: Vector2) -> void:
	if not _picked or _busy:
		return
	var drag := pos - _start
	if drag.length() <= DRAG_THRESHOLD:
		return
	_picked = false
	var choice := _best_turn(camera, drag)
	if choice["face"] >= 0:
		do_move({"face": choice["face"], "dir": choice["dir"]}, true)

func handle_release() -> void:
	_picked = false

## Like the cube: among the faces the touched piece belongs to, pick the face +
## direction whose rotation moves the touched point most along the drag. The
## tapped face itself is excluded when alternatives exist (so we turn an adjacent
## face, not spin around the touched face's own normal).
func _best_turn(camera: Camera3D, drag: Vector2) -> Dictionary:
	var candidates := _faces_of_piece(_hit_piece)
	if candidates.size() >= 2:
		candidates.erase(_hit_face)
	var drag_n := drag.normalized()
	var p0 := camera.unproject_position(_hit_point)
	var best_face := -1
	var best_dir := 1
	var best_score := -2.0
	for fi in candidates:
		var n: Vector3 = face_normals[fi]
		# Velocity of the touched point under a +1 turn of face fi.
		var motion3d: Vector3 = n.cross(_hit_point - face_centers[fi])
		if motion3d.length() < 1e-5:
			continue
		var p1 := camera.unproject_position(_hit_point + motion3d.normalized() * 0.15)
		var screen_motion := p1 - p0
		if screen_motion.length() < 0.5:
			continue
		var dotp: float = screen_motion.normalized().dot(drag_n)
		if dotp > best_score:
			best_score = dotp
			best_face = fi
			best_dir = 1
		if -dotp > best_score:
			best_score = - dotp
			best_face = fi
			best_dir = -1
	return {"face": best_face, "dir": best_dir}

## Faces the given piece lies on (its position is on the face plane).
func _faces_of_piece(piece: Node3D) -> Array:
	var out := []
	var pos: Vector3 = piece.position
	for fi in faces.size():
		if absf(pos.dot(face_normals[fi]) - face_dist[fi]) < PLANE_EPS:
			out.append(fi)
	return out
