extends Node
## Autoload singleton. Single entry point for "watch a rewarded ad to get more
## time / hints". In debug mode (or a debug build) it shows a confirmation
## dialog instead of a real ad so the game is fully playable in the editor.
##
## To ship with real ads, integrate the Google AdMob / Apple plugin inside
## _show_real_ad() and call `on_reward.call()` from the ad's reward callback.

signal reward_granted(reason)
signal reward_declined(reason)

# --- AdMob configuration -----------------------------------------------------
# App ID goes in the Android manifest (set via the AdMob plugin's config).
const ADMOB_APP_ID := "ca-app-pub-3903615661023521~1925359718"
# Your real rewarded ad unit (used ONLY in non-debug release builds).
const REWARDED_UNIT_RELEASE := "ca-app-pub-3903615661023521/9256718117"
# Google's official TEST rewarded unit — used during development so we never
# serve/click our own real ads (which would risk an AdMob ban).
const REWARDED_UNIT_TEST := "ca-app-pub-3940256099942544/5224354917"

## The rewarded ad unit id to request: test id in debug, real id in release.
func rewarded_ad_unit_id() -> String:
	return REWARDED_UNIT_TEST if OS.is_debug_build() else REWARDED_UNIT_RELEASE

var _ads_initialized := false
var _on_reward: Callable
var _reason := ""

func is_debug() -> bool:
	return GameState.debug_mode or OS.is_debug_build()

## Real AdMob ads are only available on the device (the native SDK is Android-
## only). In the editor / on desktop we fall back to the debug dialog.
func _has_ads() -> bool:
	return OS.has_feature("android")

func _ready() -> void:
	if _has_ads():
		var listener := OnInitializationCompleteListener.new()
		listener.on_initialization_complete = func(_status): _ads_initialized = true
		MobileAds.initialize(listener)

## reason: "time" or "hints" (used only for the dialog text).
## on_reward: Callable invoked when the player earns the reward.
## Always asks for confirmation first; only after "Watch Ad" do we play the real
## ad (on device) or grant directly (debug/desktop).
func show_rewarded_ad(reason: String, on_reward: Callable, amount: int = 0) -> void:
	_show_confirm_dialog(reason, amount, func():
		if _has_ads():
			_show_real_ad(reason, on_reward)
		else:
			AudioManager.play_sfx("reward")
			on_reward.call()
			reward_granted.emit(reason))

func _show_confirm_dialog(reason: String, amount: int, on_confirm: Callable) -> void:
	var is_time := reason == "time"
	var accent := Color("e87b1e") if is_time else Color("3ec46b")
	var title_text := "Need more time?" if is_time else "Need more hints?"
	var body_text: String
	if is_time:
		body_text = "Watch a short ad to earn\n+%d seconds." % (amount if amount > 0 else 30)
	else:
		body_text = "Watch a short ad to earn\n+%d hints." % (amount if amount > 0 else 2)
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
		layer.queue_free()
		on_confirm.call())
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

## Loads and shows an AdMob rewarded ad via the Poing Studios plugin. Uses the
## TEST ad unit in debug builds and the real unit in release (see
## rewarded_ad_unit_id()). Grants the reward on the SDK's "user earned reward".
func _show_real_ad(reason: String, on_reward: Callable) -> void:
	_reason = reason
	_on_reward = on_reward
	var load_cb := RewardedAdLoadCallback.new()
	load_cb.on_ad_loaded = func(ad: RewardedAd): _present_rewarded_ad(ad)
	load_cb.on_ad_failed_to_load = func(error: LoadAdError):
		push_warning("Rewarded ad failed to load: " + error.message)
		reward_declined.emit(_reason)
	RewardedAdLoader.new().load(rewarded_ad_unit_id(), AdRequest.new(), load_cb)

func _present_rewarded_ad(ad: RewardedAd) -> void:
	var content_cb := FullScreenContentCallback.new()
	content_cb.on_ad_dismissed_full_screen_content = func(): ad.destroy()
	content_cb.on_ad_failed_to_show_full_screen_content = func(_err: AdError):
		ad.destroy()
		reward_declined.emit(_reason)
	ad.full_screen_content_callback = content_cb

	var reward_listener := OnUserEarnedRewardListener.new()
	reward_listener.on_user_earned_reward = func(_item: RewardedItem):
		AudioManager.play_sfx("reward")
		_on_reward.call()
		reward_granted.emit(_reason)
	ad.show(reward_listener)
