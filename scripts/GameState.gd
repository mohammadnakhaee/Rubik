extends Node
## Autoload singleton. Holds the currently selected level and persists per-level
## progress (best solve time + remaining hints) to user://save.json.

const SAVE_PATH := "user://save.json"

## Set true to bypass real ads and show a confirmation dialog instead.
## Also forced on in debug builds (see AdManager).
var debug_mode := true

## Index of the level the Game scene should load.
var current_level := 0

## Persisted, keyed by str(level_index) -> { "best": float, "hints": int }.
## best == -1.0 means "not solved yet".
var _data := {}

func _ready() -> void:
	load_game()

# --- per-level accessors -----------------------------------------------------

func _entry(idx: int) -> Dictionary:
	var key := str(idx)
	if not _data.has(key):
		var lv: Dictionary = LevelData.get_level(idx)
		# Level 1 (index 0) is unlocked from the start; everything else is locked
		# until a completed level unlocks it.
		_data[key] = {"best": -1.0, "hints": int(lv["hints"]), "unlocked": idx == 0}
	return _data[key]

func get_best_time(idx: int) -> float:
	return float(_entry(idx)["best"])

func has_best_time(idx: int) -> bool:
	return get_best_time(idx) >= 0.0

## Records a new best time if it beats the stored one. Returns true if improved.
func record_best_time(idx: int, t: float) -> bool:
	var e := _entry(idx)
	if e["best"] < 0.0 or t < e["best"]:
		e["best"] = t
		save_game()
		return true
	return false

# --- unlock state ------------------------------------------------------------

func is_unlocked(idx: int) -> bool:
	if idx == 0:
		return true
	var e := _entry(idx)
	# A recorded best time implies the level was playable (covers older saves
	# that predate the unlock flag).
	return bool(e.get("unlocked", false)) or float(e["best"]) >= 0.0

func set_unlocked(idx: int) -> void:
	if idx < 0 or idx >= LevelData.levels.size():
		return
	_entry(idx)["unlocked"] = true

## Applies the unlock graph for a just-completed level (1-based number) and saves.
func apply_unlocks(number: int) -> void:
	for n in LevelData.unlock_numbers(number):
		set_unlocked(int(n) - 1)
	save_game()

func get_hints(idx: int) -> int:
	return int(_entry(idx)["hints"])

func set_hints(idx: int, n: int) -> void:
	_entry(idx)["hints"] = max(0, n)
	save_game()

func add_hints(idx: int, n: int) -> void:
	set_hints(idx, get_hints(idx) + n)

# --- persistence -------------------------------------------------------------

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) == TYPE_DICTIONARY:
		_data = parsed

func save_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(_data))
	f.close()

## Helper for the win screen / level grid: "1:23.4" style.
static func format_time(t: float) -> String:
	if t < 0.0:
		return "--:--"
	var total := int(t)
	var minutes := total / 60
	var seconds := total % 60
	var tenths := int((t - float(total)) * 10.0)
	return "%d:%02d.%d" % [minutes, seconds, tenths]
