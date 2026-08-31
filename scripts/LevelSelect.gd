extends Control
## Main page: a scrollable grid of all 30 levels. Each card renders a live 3D
## thumbnail of its puzzle, with the level number + difficulty in the top-left,
## the best solve time in the bottom-left, and a caption listing which levels it
## unlocks. Locked levels are dimmed, badged "LOCKED", and can't be tapped;
## tapping an unlocked card starts that level. Unlock state persists in save.json.

const CubePuzzleScript := preload("res://scripts/puzzle/CubePuzzle.gd")
const PolyPuzzleScript := preload("res://scripts/puzzle/PolyhedronPuzzle.gd")
const COLUMNS := 3
const CARD_SIZE := Vector2(150, 150)

# One shared thumbnail viewport per distinct puzzle type (e.g. "c3", "p12").
var _thumbs := {}
var _vp_host: Node = null

func _ready() -> void:
	_build()

func _build() -> void:
	for c in get_children():
		c.queue_free()

	var bg := ColorRect.new()
	bg.color = Color(1, 1, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Off-layout host for the thumbnail render viewports.
	_vp_host = Node.new()
	_vp_host.name = "ThumbViewports"
	add_child(_vp_host)
	_thumbs.clear()

	var outer := VBoxContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("separation", 8)
	add_child(outer)

	var title := Label.new()
	title.text = "Master of Cubes"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.12))
	title.custom_minimum_size = Vector2(0, 70)
	outer.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)

	for lv in LevelData.levels:
		grid.add_child(_make_tile(lv))

# --- card --------------------------------------------------------------------

func _make_tile(lv: Dictionary) -> Control:
	var accent: Color = lv["color"]
	var idx: int = lv["index"]
	var unlocked: bool = GameState.is_unlocked(idx)
	var btn := Button.new()
	btn.custom_minimum_size = CARD_SIZE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.clip_contents = true
	# PASS lets touch drags propagate up to the ScrollContainer so the list can
	# be scrolled by dragging on the cards (a tap still opens the level).
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	# Locked levels can't be opened.
	btn.disabled = not unlocked

	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1)
	style.set_border_width_all(3)
	style.border_color = Color(0.8, 0.8, 0.8)
	style.set_corner_radius_all(12)
	btn.add_theme_stylebox_override("normal", style)
	var hover: StyleBoxFlat = style.duplicate()
	hover.border_width_left = 4
	hover.border_width_top = 4
	hover.border_width_right = 4
	hover.border_width_bottom = 4
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	# Locked cards read as greyed-out.
	if not unlocked:
		var locked_style: StyleBoxFlat = style.duplicate()
		locked_style.bg_color = Color(0.86, 0.86, 0.88)
		locked_style.border_color = Color(0.7, 0.7, 0.72)
		btn.add_theme_stylebox_override("disabled", locked_style)

	# 3D puzzle thumbnail.
	var thumb := TextureRect.new()
	thumb.texture = _thumb_texture(lv)
	thumb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	thumb.offset_left = 3
	thumb.offset_top = 3
	thumb.offset_right = -3
	thumb.offset_bottom = -3
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Dim the thumbnail when locked.
	if not unlocked:
		thumb.modulate = Color(1, 1, 1, 0.35)
	btn.add_child(thumb)

	# Top-left: level number BEFORE the difficulty (hardness).
	_corner_label(btn, "Lv %d  %s" % [lv["number"], lv["diff_name"]],
		Control.PRESET_TOP_LEFT, HORIZONTAL_ALIGNMENT_LEFT, accent)
	# Bottom-left: best score.
	var best := GameState.get_best_time(idx)
	var best_text := "Best " + GameState.format_time(best) if best >= 0.0 else "Best --"
	_corner_label(btn, best_text, Control.PRESET_BOTTOM_LEFT,
		HORIZONTAL_ALIGNMENT_LEFT, Color(0.12, 0.12, 0.15))
	# Bottom strip: which levels finishing this one unlocks.
	var unlock_caption := LevelData.unlock_text(int(lv["number"]))
	if unlock_caption != "":
		_unlock_label(btn, unlock_caption)

	if unlocked:
		btn.pressed.connect(func():
			GameState.current_level = idx
			get_tree().change_scene_to_file("res://scenes/Game.tscn"))
	else:
		# Centered "LOCKED" badge over the dimmed thumbnail.
		_lock_badge(btn)
	return btn

# Bottom-centered, full-width caption listing the levels this card unlocks.
func _unlock_label(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.20, 0.45, 0.30))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.9))
	parent.add_child(lbl)
	lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE,
		Control.PRESET_MODE_MINSIZE)
	lbl.offset_left = 4
	lbl.offset_right = -4
	lbl.offset_bottom = -22

# Centered "LOCKED" badge shown on locked cards.
func _lock_badge(parent: Control) -> void:
	var lbl := Label.new()
	lbl.text = "LOCKED"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(0.30, 0.30, 0.34))
	lbl.add_theme_constant_override("outline_size", 6)
	lbl.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.95))
	parent.add_child(lbl)
	lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)

func _corner_label(parent: Control, text: String, preset: int,
		align: int, color: Color) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.custom_minimum_size = Vector2(80, 20)
	lbl.horizontal_alignment = align
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", color)
	# White outline so labels stay readable over the thumbnail.
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.9))
	parent.add_child(lbl)
	# Hug the chosen corner with a small margin (adapts to the card width).
	lbl.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 6)

# --- thumbnails --------------------------------------------------------------

func _thumb_texture(lv: Dictionary) -> Texture2D:
	var key: String
	if lv["kind"] == "cube":
		key = "c%d" % int(lv["size"])
	else:
		key = "p%d" % int(lv["faces"])
	if not _thumbs.has(key):
		_thumbs[key] = _build_thumb_viewport(lv).get_texture()
	return _thumbs[key]

func _build_thumb_viewport(lv: Dictionary) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(240, 240)
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	_vp_host.add_child(vp)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(1, 1, 1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.ambient_light_energy = 1.0
	we.environment = env
	vp.add_child(we)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-45, -35, 0)
	key_light.light_energy = 1.1
	vp.add_child(key_light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(35, 130, 0)
	fill.light_energy = 0.45
	vp.add_child(fill)

	var puzzle: Puzzle
	var dist: float
	var shuffles: int
	if lv["kind"] == "cube":
		var cube := CubePuzzleScript.new()
		cube.size = int(lv["size"])
		puzzle = cube
		dist = float(lv["size"]) * 1.15 + 0.9 # zoomed-in framing
		shuffles = int(lv["size"]) * 3
	else:
		var poly := PolyPuzzleScript.new()
		poly.face_count = int(lv["faces"])
		puzzle = poly
		dist = 2.8
		shuffles = 8
	vp.add_child(puzzle)
	# Thumbnail shows a shuffled puzzle, not the solved state.
	puzzle.scramble(shuffles)

	var cam := Camera3D.new()
	cam.position = Vector3(1.0, 0.8, 1.0).normalized() * dist
	vp.add_child(cam)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	cam.current = true
	return vp
