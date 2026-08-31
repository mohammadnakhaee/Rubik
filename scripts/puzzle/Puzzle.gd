class_name Puzzle
extends Node3D
## Base class for every twisty puzzle (cubes and polyhedra).
##
## Holds the geometry-agnostic machinery: the net move history, the universal
## step-by-step solver (play the history back, inverted), generic animated
## rotation of a set of nodes around an arbitrary axis through the origin, and
## the touch/drag input protocol the Game scene drives.
##
## Subclasses implement the small set of hooks marked "abstract" below.

signal solved
signal turn_done

var turn_duration := 0.16
## Net moves from the solved state. Each entry is a small Dictionary whose shape
## is defined by the subclass (e.g. {axis,layer,dir} or {face,dir}).
var history: Array = []
var _busy := false
## When true, animated turns don't play the turn sound (e.g. the menu's
## decorative auto-turning cube).
var silent := false

func is_busy() -> bool:
	return _busy

func remaining_moves() -> int:
	return history.size()

# --- abstract hooks (override in subclasses) ---------------------------------

## Return { "nodes": Array[Node3D], "axis": Vector3, "angle": float } describing
## how to physically perform `move`.
func _prepare_move(_move: Dictionary) -> Dictionary:
	return {"nodes": [], "axis": Vector3.UP, "angle": 0.0}

func _invert(move: Dictionary) -> Dictionary:
	return move

func _random_move() -> Dictionary:
	return {}

func is_solved() -> bool:
	return false

## Input protocol. handle_press returns true if a piece was grabbed (face-turn
## mode); false means the Game scene should orbit the view instead.
func handle_press(_camera: Camera3D, _pos: Vector2) -> bool:
	return false

func handle_drag(_camera: Camera3D, _pos: Vector2) -> void:
	pass

func handle_release() -> void:
	pass

# --- shared machinery --------------------------------------------------------

func do_move(move: Dictionary, animate: bool) -> void:
	if _busy:
		return
	_busy = true
	var plan := _prepare_move(move)
	var pivot: Vector3 = plan.get("pivot", Vector3.ZERO)
	if animate:
		# Animated turns are player/hint moves -> play the turn sound. Scrambles
		# use animate=false, so they (and the menu thumbnails) stay silent.
		if not silent:
			AudioManager.play_sfx("turn")
		await _rotate_nodes(plan["nodes"], plan["axis"], plan["angle"], pivot, true)
	else:
		_rotate_nodes(plan["nodes"], plan["axis"], plan["angle"], pivot, false)
	_record(move)
	_busy = false
	turn_done.emit()
	if is_solved():
		solved.emit()

## Rotate `nodes` by `angle` radians around the line through `pivot` in the
## `axis` direction. Pivot matters for non-spherical solids: a face must turn
## about its own centroid axis, not the origin. (For the cube and the
## sphere-inscribed octa/dodeca the centroid lies on the origin axis, so
## pivot=origin gives the identical result.) When animated, the nodes are
## reparented to a spinning rotor; either way they end on the exact target
## transform (no float drift).
func _rotate_nodes(nodes: Array, axis: Vector3, angle: float, pivot: Vector3, animate: bool) -> void:
	var an := axis.normalized()
	var rot := Basis(an, angle)
	var about := Transform3D(rot, pivot - rot * pivot)   # rotation about `pivot`
	var targets := {}
	for n in nodes:
		targets[n] = about * n.transform
	if animate:
		var rotor := Node3D.new()
		rotor.position = pivot
		add_child(rotor)
		for n in nodes:
			n.reparent(rotor, true)
		var tw := create_tween()
		tw.tween_method(_spin_rotor.bind(rotor, an, pivot), 0.0, angle, turn_duration) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		await tw.finished
		for n in nodes:
			n.reparent(self, true)
		rotor.queue_free()
	for n in nodes:
		n.transform = targets[n]

func _spin_rotor(t: float, rotor: Node3D, an: Vector3, pivot: Vector3) -> void:
	rotor.transform = Transform3D(Basis(an, t), pivot)

## Append a move, cancelling against the previous one when it is the exact
## inverse. Keeps the history minimal so the solver always makes progress.
func _record(move: Dictionary) -> void:
	if history.size() > 0 and history[-1] == _invert(move):
		history.pop_back()
	else:
		history.append(move)

func scramble(n: int) -> void:
	for _i in n:
		var m := _random_move()
		if history.size() > 0:
			while history[-1] == _invert(m):
				m = _random_move()
		do_move(m, false)

## Play one solver step: undo the most recent net move (animated). The applied
## inverse cancels inside _record, shrinking the history toward solved.
func hint_step() -> bool:
	if _busy or history.is_empty():
		return false
	do_move(_invert(history[-1]), true)
	return true

# --- shared helpers ----------------------------------------------------------

func _raycast(camera: Camera3D, pos: Vector2) -> Dictionary:
	var from := camera.project_ray_origin(pos)
	var dir := camera.project_ray_normal(pos)
	var params := PhysicsRayQueryParameters3D.create(from, from + dir * 1000.0)
	return get_world_3d().direct_space_state.intersect_ray(params)
