extends Node
## Autoload singleton. Single entry point for "watch a rewarded ad to get more
## time / hints". In debug mode (or a debug build) it shows a confirmation
## dialog instead of a real ad so the game is fully playable in the editor.
##
## To ship with real ads, integrate the Google AdMob / Apple plugin inside
## _show_real_ad() and call `on_reward.call()` from the ad's reward callback.

signal reward_granted(reason)
signal reward_declined(reason)

func is_debug() -> bool:
	return GameState.debug_mode or OS.is_debug_build()

## reason: "time" or "hints" (used only for the dialog text).
## on_reward: Callable invoked when the player earns the reward.
func show_rewarded_ad(reason: String, on_reward: Callable) -> void:
	if is_debug():
		_show_debug_dialog(reason, on_reward)
	else:
		_show_real_ad(reason, on_reward)

func _show_debug_dialog(reason: String, on_reward: Callable) -> void:
	var is_time := reason == "time"
	var accent := Color("e87b1e") if is_time else Color("3ec46b")
	var title_text := "Need more time?" if is_time else "Need more hints?"
	var body_text := "Watch a short ad to earn\n+30 seconds." if is_time \
		else "Watch a short ad to earn\n+2 hints."
	var ok_text := "▶  Watch Ad"

	# Full-screen modal layer on top of everything.
	var layer := CanvasLayer.new()
	layer.layer = 128
	get_tree().root.add_child(layer)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440, 0)
	var pstyle := StyleBoxFlat.new()
	pstyle.bg_color = Color(0.98, 0.99, 1.0)
	pstyle.set_corner_radius_all(28)
	pstyle.border_color = accent
	pstyle.set_border_width_all(3)
	pstyle.set_content_margin_all(30)
	pstyle.shadow_color = Color(0, 0, 0, 0.35)
	pstyle.shadow_size = 16
	pstyle.shadow_offset = Vector2(0, 6)
	panel.add_theme_stylebox_override("panel", pstyle)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 22)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", accent.darkened(0.3))
	vbox.add_child(title)

	var body := Label.new()
	body.text = body_text
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_font_size_override("font_size", 24)
	body.add_theme_color_override("font_color", Color(0.2, 0.2, 0.25))
	vbox.add_child(body)

	vbox.add_child(_spacer(8))

	var ok := Button.new()
	ok.text = ok_text
	_pill(ok, accent, true)
	vbox.add_child(ok)

	var cancel := Button.new()
	cancel.text = "No thanks"
	_pill(cancel, Color("8a8f99"), false)
	vbox.add_child(cancel)

	ok.pressed.connect(func():
		AudioManager.play_sfx("reward")
		on_reward.call()
		reward_granted.emit(reason)
		layer.queue_free())
	cancel.pressed.connect(func():
		reward_declined.emit(reason)
		layer.queue_free())

## Fancy pill button. filled=true -> solid accent fill with white text;
## filled=false -> light background with a colored border and colored text.
func _pill(btn: Button, accent: Color, filled: bool) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 62)
	btn.add_theme_font_size_override("font_size", 24)

	var normal := StyleBoxFlat.new()
	normal.set_corner_radius_all(31)
	normal.set_content_margin_all(14)
	normal.shadow_color = Color(0, 0, 0, 0.18)
	normal.shadow_size = 5
	normal.shadow_offset = Vector2(0, 3)
	if filled:
		normal.bg_color = accent
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
		btn.add_theme_color_override("font_pressed_color", Color(0.92, 0.92, 0.92))
	else:
		normal.bg_color = Color(0.95, 0.96, 0.99)
		normal.border_color = accent
		normal.set_border_width_all(2)
		btn.add_theme_color_override("font_color", accent.darkened(0.35))
		btn.add_theme_color_override("font_hover_color", accent.darkened(0.15))
		btn.add_theme_color_override("font_pressed_color", accent.darkened(0.35))
	btn.add_theme_stylebox_override("normal", normal)

	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = accent.lightened(0.1) if filled else Color(1, 1, 1)
	btn.add_theme_stylebox_override("hover", hover)

	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = accent.darkened(0.12) if filled else Color(0.9, 0.92, 0.97)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", normal)

func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c

func _show_real_ad(reason: String, on_reward: Callable) -> void:
	# TODO: integrate the platform rewarded-ad SDK here.
	#   - Android: Google Mobile Ads (AdMob) Godot plugin.
	#   - iOS:     Google Mobile Ads / Apple store rewarded ad plugin.
	# Load a rewarded ad ahead of time, show it here, and on the SDK's
	# "user earned reward" callback call:  on_reward.call(); reward_granted.emit(reason)
	# On dismiss-without-reward emit reward_declined.emit(reason).
	#
	# Fallback so the game never soft-locks if no ad is available:
	push_warning("No rewarded-ad SDK wired up; granting reward as fallback.")
	AudioManager.play_sfx("reward")
	on_reward.call()
	reward_granted.emit(reason)
