extends Node3D
## Landing page: a glowing animated title, an auto-rotating megaminx that turns
## its own faces at random (no user interaction), and a fancy Play button that
## opens the level list.

const PolyPuzzleScript := preload("res://scripts/puzzle/PolyhedronPuzzle.gd")

var puzzle: Puzzle
var _spin := 0.0
var _turn_timer := 0.0
var _turn_interval := 1.4
var _glow_t := 0.0

var _title: Label
var _play: Button

func _ready() -> void:
	_build_world()
	_build_puzzle()
	_build_ui()

# --- 3D scene ----------------------------------------------------------------

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	# Dark, slightly purple backdrop so the glow and colors pop.
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.04, 0.10)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.55, 0.65)
	e.ambient_light_energy = 1.3
	e.glow_enabled = true
	e.glow_intensity = 1.0
	e.glow_bloom = 0.25
	e.glow_strength = 1.1
	e.glow_hdr_threshold = 0.7
	env.environment = e
	add_child(env)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-45, -40, 0)
	key.light_energy = 1.1
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(40, 140, 0)
	fill.light_energy = 0.5
	add_child(fill)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.2, 4.7)
	add_child(cam)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	cam.current = true

func _build_puzzle() -> void:
	var poly := PolyPuzzleScript.new()
	poly.face_count = 12
	poly.core_color = Color(0.10, 0.10, 0.13)   # darker body for the home page
	add_child(poly)
	poly.silent = true            # no turn sound for the decorative cube
	puzzle = poly

# --- UI ----------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	_title = Label.new()
	_title.text = "Master of Cubes"
	_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_title.position = Vector2(-340, 86)
	_title.custom_minimum_size = Vector2(680, 100)
	_title.pivot_offset = Vector2(340, 50)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 58)
	_title.add_theme_color_override("font_color", Color(1, 1, 1))
	_title.add_theme_constant_override("outline_size", 8)
	_title.add_theme_constant_override("shadow_offset_x", 0)
	_title.add_theme_constant_override("shadow_offset_y", 0)
	root.add_child(_title)

	_play = Button.new()
	_play.text = "▶   PLAY"
	_play.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_play.position = Vector2(-160, -200)
	_play.custom_minimum_size = Vector2(320, 88)
	_play.pivot_offset = Vector2(160, 44)
	_style_play(_play)
	_play.pressed.connect(_on_play)
	root.add_child(_play)

func _style_play(btn: Button) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 36)
	btn.add_theme_color_override("font_color", Color(1, 1, 1))
	btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	var accent := Color("8a5cff")
	var normal := StyleBoxFlat.new()
	normal.bg_color = accent
	normal.set_corner_radius_all(44)
	normal.set_content_margin_all(18)
	normal.border_color = Color(1, 1, 1, 0.7)
	normal.set_border_width_all(2)
	normal.shadow_color = Color(accent.r, accent.g, accent.b, 0.75)
	normal.shadow_size = 26
	btn.add_theme_stylebox_override("normal", normal)
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = accent.lightened(0.15)
	hover.shadow_size = 34
	btn.add_theme_stylebox_override("hover", hover)
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = accent.darkened(0.15)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", normal)

# --- animation ---------------------------------------------------------------

func _process(delta: float) -> void:
	# Slow spin of the whole cube, with a gentle bob, in puzzle-local space so
	# the random face turns still work correctly underneath.
	_spin += delta * 0.4
	var tilt := deg_to_rad(18.0) + sin(_spin * 0.5) * 0.12
	puzzle.transform = Transform3D(
		Basis(Vector3.UP, _spin) * Basis(Vector3.RIGHT, tilt), Vector3.ZERO)

	# Random face turns on a varying interval.
	_turn_timer += delta
	if _turn_timer >= _turn_interval and not puzzle.is_busy():
		_turn_timer = 0.0
		_turn_interval = randf_range(1.1, 2.3)
		puzzle.do_move(puzzle._random_move(), true)

	_animate_title(delta)

func _animate_title(delta: float) -> void:
	_glow_t += delta
	var hue: float = fmod(_glow_t * 0.08, 1.0)
	var glow := Color.from_hsv(hue, 0.65, 1.0)
	var pulse: float = 0.5 + 0.5 * sin(_glow_t * 3.0)
	# Colored halo (shadow with a big outline) = glow; pulse its size + alpha.
	_title.add_theme_color_override("font_shadow_color",
		Color(glow.r, glow.g, glow.b, 0.45 + 0.45 * pulse))
	_title.add_theme_constant_override("shadow_outline_size", int(10.0 + pulse * 16.0))
	_title.add_theme_color_override("font_outline_color", glow)
	var ts: float = 1.0 + 0.025 * sin(_glow_t * 2.0)
	_title.scale = Vector2(ts, ts)
	# Subtle breathing on the Play button.
	var ps: float = 1.0 + 0.03 * sin(_glow_t * 2.4 + 1.0)
	_play.scale = Vector2(ps, ps)

func _on_play() -> void:
	get_tree().change_scene_to_file("res://scenes/LevelSelect.tscn")
