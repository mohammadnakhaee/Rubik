extends Node3D
## Drives a single level: builds the camera/lights/puzzle, routes touch & mouse
## input (drag on a piece = face turn, drag off the puzzle = orbit), runs the
## countdown timer, the hint system, and the win flow. Puzzle-specific input
## lives in the Puzzle subclasses; this scene only orbits the view and forwards
## events through the puzzle's input protocol.

const CubePuzzleScript := preload("res://scripts/puzzle/CubePuzzle.gd")
const PolyPuzzleScript := preload("res://scripts/puzzle/PolyhedronPuzzle.gd")
const TEXT_DARK := Color(0.1, 0.1, 0.12)

var level: Dictionary
var puzzle: Puzzle = null

# Camera orbit (we rotate the camera, not the puzzle).
var pivot: Node3D
var camera: Camera3D
var yaw := 0.7
var pitch := -0.5

# Zoom (camera distance from the puzzle).
var _zoom_dist := 0.0
var _zoom_min := 0.0
var _zoom_max := 0.0

# Multitouch / pinch.
var _touches := {}            # touch index -> Vector2 position
var _pinching := false
var _pinch_start_dist := 0.0
var _pinch_start_zoom := 0.0

# Timing.
var time_left := 0.0
var elapsed := 0.0
var running := false
var started := false # the timer only begins on the first move
var won := false
var _ad_active := false # confirm dialog open or rewarded ad playing -> pause

# Input state.
var _dragging := false
var _mode := "" # "orbit" | "face"
var _last_pos := Vector2.ZERO

# HUD.
var _timer_label: Label
var _hint_button: Button
var _hint_label: Label
var _win_panel: Control
var _win_time_label: Label
var _toast: Label

func _ready() -> void:
	level = LevelData.get_level(GameState.current_level)
	_build_world()
	_build_hud()
	if level["kind"] == "cube":
		_setup_cube()
	else:
		_setup_poly()
	puzzle.solved.connect(_on_solved)
	puzzle.turn_done.connect(_on_turn)
	# Resume the timer once the ad flow (dialog + ad) finishes either way.
	AdManager.reward_granted.connect(_on_ad_finished)
	AdManager.reward_declined.connect(_on_ad_finished)
	# Fresh start every time the level is opened: a new scramble (built in
	# _setup_*), hints reset to the level's initial count, and the timer reset.
	# The clock does not run until the player makes the first move.
	GameState.set_hints(level["index"], int(level["hints"]))
	_update_hint_label()
	time_left = float(level["time_limit"])
	elapsed = 0.0
	started = false
	running = true
	_update_timer_label()

# --- world -------------------------------------------------------------------

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(1, 1, 1)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.52, 0.58)
	e.ambient_light_energy = 1.0
	env.environment = e
	add_child(env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-50, -40, 0)
	key.light_energy = 1.1
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(40, 130, 0)
	fill.light_energy = 0.5
	add_child(fill)

	pivot = Node3D.new()
	add_child(pivot)
	camera = Camera3D.new()
	camera.far = 2000.0
	pivot.add_child(camera)
	_zoom_dist = _camera_distance()
	_zoom_min = _zoom_dist * 0.45
	_zoom_max = _zoom_dist * 2.6
	camera.position = Vector3(0, 0, _zoom_dist)
	camera.current = true
	_update_pivot()

func _apply_zoom() -> void:
	_zoom_dist = clamp(_zoom_dist, _zoom_min, _zoom_max)
	camera.position = Vector3(0, 0, _zoom_dist)

func _camera_distance() -> float:
	if level["kind"] == "cube":
		return float(level["size"]) * 2.6 + 3.0
	return 6.0

func _update_pivot() -> void:
	pivot.transform.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)

# --- level setup -------------------------------------------------------------

func _setup_cube() -> void:
	var cube := CubePuzzleScript.new()
	cube.size = int(level["size"])
	add_child(cube)
	cube.scramble(int(level["shuffles"]))
	puzzle = cube

func _setup_poly() -> void:
	var poly := PolyPuzzleScript.new()
	poly.face_count = int(level["faces"])
	add_child(poly)
	poly.scramble(int(level["shuffles"]))
	puzzle = poly

# --- HUD ---------------------------------------------------------------------

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var accent: Color = level["color"]

	var back := Button.new()
	back.text = "‹ Levels"
	back.set_anchors_preset(Control.PRESET_TOP_LEFT)
	back.position = Vector2(28, 44)
	back.custom_minimum_size = Vector2(172, 64)
	back.pressed.connect(_on_back)
	_style_button(back, accent)
	root.add_child(back)

	_hint_button = Button.new()
	_hint_button.text = "Hint"
	_hint_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_hint_button.position = Vector2(-200, 44)
	_hint_button.custom_minimum_size = Vector2(172, 64)
	_hint_button.pressed.connect(_on_hint)
	_style_button(_hint_button, accent)
	root.add_child(_hint_button)

	_hint_label = Label.new()
	_hint_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_hint_label.position = Vector2(-200, 116)
	_hint_label.custom_minimum_size = Vector2(172, 26)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_color_override("font_color", TEXT_DARK)
	_hint_label.text = "Hints: 0"
	root.add_child(_hint_label)

	var level_label := Label.new()
	level_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	level_label.position = Vector2(-110, 116)
	level_label.custom_minimum_size = Vector2(220, 40)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.add_theme_font_size_override("font_size", 26)
	level_label.add_theme_color_override("font_color", accent.darkened(0.35))
	level_label.text = "Level %d" % int(level["number"])
	root.add_child(level_label)

	_timer_label = Label.new()
	_timer_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_timer_label.position = Vector2(-110, 170)
	_timer_label.custom_minimum_size = Vector2(220, 48)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_font_size_override("font_size", 34)
	_timer_label.add_theme_color_override("font_color", TEXT_DARK)
	_timer_label.text = "0:00.0"
	root.add_child(_timer_label)

	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.position = Vector2(-180, -120)
	_toast.custom_minimum_size = Vector2(360, 40)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_color_override("font_color", TEXT_DARK)
	_toast.modulate.a = 0.0
	root.add_child(_toast)

	_build_win_panel(root)

## Fancy pill button: light background, rounded corners, colored border + text.
func _style_button(btn: Button, accent: Color) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 22)
	var text_col := accent.darkened(0.35)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", accent.darkened(0.15))
	btn.add_theme_color_override("font_pressed_color", text_col)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.97, 0.98, 1.0)
	normal.set_corner_radius_all(24)
	normal.border_color = accent
	normal.set_border_width_all(2)
	normal.set_content_margin_all(16)
	normal.shadow_color = Color(0, 0, 0, 0.16)
	normal.shadow_size = 4
	normal.shadow_offset = Vector2(0, 2)
	btn.add_theme_stylebox_override("normal", normal)

	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(1, 1, 1)
	hover.set_border_width_all(3)
	btn.add_theme_stylebox_override("hover", hover)

	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color(0.91, 0.93, 0.98)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", normal)

func _build_win_panel(root: Control) -> void:
	_win_panel = PanelContainer.new()
	_win_panel.set_anchors_preset(Control.PRESET_CENTER)
	_win_panel.position = Vector2(-160, -130)
	_win_panel.custom_minimum_size = Vector2(320, 260)
	_win_panel.visible = false
	root.add_child(_win_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	_win_panel.add_child(vbox)

	var title := Label.new()
	title.text = "Solved!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	vbox.add_child(title)

	_win_time_label = Label.new()
	_win_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_win_time_label.add_theme_font_size_override("font_size", 24)
	vbox.add_child(_win_time_label)

	# "Next Level" is the primary action when a following level exists (solving
	# this one always unlocks the next per the unlock graph).
	if int(level["index"]) + 1 < LevelData.levels.size():
		var next_btn := Button.new()
		next_btn.text = "Next Level ›"
		next_btn.custom_minimum_size = Vector2(0, 52)
		next_btn.pressed.connect(_on_next)
		vbox.add_child(next_btn)

	var retry := Button.new()
	retry.text = "Retry"
	retry.custom_minimum_size = Vector2(0, 52)
	retry.pressed.connect(_on_retry)
	vbox.add_child(retry)

	var menu := Button.new()
	menu.text = "Level Select"
	menu.custom_minimum_size = Vector2(0, 52)
	menu.pressed.connect(_on_back)
	vbox.add_child(menu)

func _update_timer_label() -> void:
	_timer_label.text = GameState.format_time(time_left)

func _update_hint_label() -> void:
	_hint_label.text = "Hints: %d" % GameState.get_hints(level["index"])

func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.6)

# --- timer -------------------------------------------------------------------

func _process(delta: float) -> void:
	if not started or not running or won or _ad_active:
		return
	elapsed += delta
	time_left -= delta
	if time_left <= 0.0:
		time_left = 0.0
		running = false
		_on_time_up()
	_update_timer_label()

func _on_turn() -> void:
	# The countdown starts on the player's first move (face turn or hint).
	if not won:
		started = true

func _on_time_up() -> void:
	_show_toast("Out of time!")
	_ad_active = true
	# Medium / Hard / Very Hard levels grant more rewarded time.
	var reward := 60.0 if int(level["diff"]) >= LevelData.Diff.MEDIUM else 30.0
	AdManager.show_rewarded_ad("time", func():
		time_left = reward
		running = true
		_show_toast("+%d seconds" % int(reward)), int(reward))

func _on_ad_finished(_reason: String) -> void:
	_ad_active = false

# --- hints -------------------------------------------------------------------

func _on_hint() -> void:
	if puzzle == null or puzzle.is_busy() or won:
		return
	if _timed_out():
		_show_toast("Out of time!")
		return
	if puzzle.remaining_moves() == 0:
		_show_toast("Already solved")
		return
	var have := GameState.get_hints(level["index"])
	if have > 0:
		if puzzle.hint_step():
			GameState.set_hints(level["index"], have - 1)
			_update_hint_label()
	else:
		_ad_active = true
		AdManager.show_rewarded_ad("hints", func():
			GameState.add_hints(level["index"], 2)
			_update_hint_label()
			_show_toast("+2 hints"))

# --- input -------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if puzzle == null or won or _ad_active:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_begin_drag(event.position)
			elif _touches.size() == 2:
				_end_drag()        # cancel single-finger drag; start a pinch
				_begin_pinch()
		else:
			_touches.erase(event.index)
			if _touches.size() < 2:
				_pinching = false
			if _touches.size() == 0:
				_end_drag()
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			_update_pinch()
		elif _touches.size() == 1:
			_move_drag(event.position)
	# Desktop: left-drag to rotate, mouse wheel to zoom.
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_begin_drag(event.position)
			else:
				_end_drag()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_dist -= _zoom_dist * 0.1
			_apply_zoom()
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_dist += _zoom_dist * 0.1
			_apply_zoom()
	elif event is InputEventMouseMotion and _dragging:
		_move_drag(event.position)

func _begin_pinch() -> void:
	var pts: Array = _touches.values()
	_pinch_start_dist = pts[0].distance_to(pts[1])
	_pinch_start_zoom = _zoom_dist
	_pinching = _pinch_start_dist > 1.0

func _update_pinch() -> void:
	if not _pinching:
		_begin_pinch()
		return
	var pts: Array = _touches.values()
	var d: float = pts[0].distance_to(pts[1])
	if d < 1.0:
		return
	# Fingers apart (d grows) -> smaller distance -> zoom in.
	_zoom_dist = _pinch_start_zoom * (_pinch_start_dist / d)
	_apply_zoom()

## True once the countdown has run out and time hasn't been restored yet.
func _timed_out() -> bool:
	return started and not won and time_left <= 0.0

func _begin_drag(pos: Vector2) -> void:
	_dragging = true
	_last_pos = pos
	# When time is up, face turns are disabled until more time is earned; the
	# view can still be orbited.
	if not _timed_out() and puzzle.handle_press(camera, pos):
		_mode = "face"
	else:
		_mode = "orbit"

func _move_drag(pos: Vector2) -> void:
	if not _dragging:
		return
	if _mode == "orbit":
		var d := pos - _last_pos
		yaw -= d.x * 0.01
		pitch = clamp(pitch - d.y * 0.01, -1.45, 1.45)
		_update_pivot()
	elif _mode == "face":
		puzzle.handle_drag(camera, pos)
	_last_pos = pos

func _end_drag() -> void:
	if puzzle != null:
		puzzle.handle_release()
	_dragging = false
	_mode = ""

# --- win & navigation --------------------------------------------------------

func _on_solved() -> void:
	if won:
		return
	won = true
	running = false
	AudioManager.play_sfx("solved")
	GameState.apply_unlocks(int(level["number"]))
	var improved := GameState.record_best_time(level["index"], elapsed)
	var best := GameState.get_best_time(level["index"])
	var msg := "Time: %s" % GameState.format_time(elapsed)
	if improved:
		msg += "\nNew best!"
	else:
		msg += "\nBest: %s" % GameState.format_time(best)
	_win_time_label.text = msg
	_win_panel.visible = true

func _on_back() -> void:
	get_tree().change_scene_to_file("res://scenes/LevelSelect.tscn")

func _on_retry() -> void:
	get_tree().reload_current_scene()

func _on_next() -> void:
	var next := int(level["index"]) + 1
	if next < LevelData.levels.size():
		GameState.current_level = next
		get_tree().change_scene_to_file("res://scenes/Game.tscn")
