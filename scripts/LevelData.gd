extends Node
## Autoload singleton. Defines all 30 levels and the difficulty tables.
##
## A level is a Dictionary:
##   index      : int   0-based level index
##   number     : int   1-based level number shown to the player
##   kind       : String "cube" or "poly"
##   size       : int   N for an NxNxN cube (0 for poly)
##   faces      : int   face count for a polyhedron (0 for cube)
##   diff       : int   Diff enum value
##   diff_name  : String human label
##   hints      : int   starting hint count for this level
##   shuffles   : int   scramble depth
##   time_limit : float countdown seconds before the player must watch an ad
##   color      : Color difficulty accent color (used in the level grid)

enum Diff {VERY_EASY, EASY, MEDIUM, HARD, VERY_HARD}

const DIFF_NAMES := ["Very Easy", "Easy", "Medium", "Hard", "Very Hard"]
const DIFF_HINTS := [2, 2, 3, 3, 4]
const DIFF_SHUFFLE := [3, 6, 9, 15, 30]
const DIFF_COLORS := [
	Color("3ec46b"), # very easy  - green
	Color("9bd62e"), # easy       - lime
	Color("f5d20b"), # medium     - yellow
	Color("e87b1e"), # hard       - orange
	Color("e23b3b"), # very hard  - red
]

## Unlock graph, keyed by 1-based level number -> levels unlocked on completion.
## The string "all" unlocks every level. Self/duplicate entries are harmless
## (a level that is already unlocked stays unlocked).
const UNLOCKS := {
	1: [2, 3],
	2: [3, 4, 5],
	3: [4, 5, 6, 7],
	4: [5, 6, 7, 8, 9],
	5: [6, 7, 8, 9, 10, 11],
	6: [7, 8],
	7: [8, 9, 10],
	8: [9, 10, 11, 12],
	9: [10, 11, 12, 13, 14],
	10: [11, 12, 13, 14, 15, 16],
	11: [11, 12],
	12: [12, 13, 14],
	13: [14, 15, 16, 17],
	14: [15, 16, 17, 18, 19],
	15: [16, 17, 18, 19, 20, 21],
	16: [17, 18],
	17: [18, 19, 20],
	18: [19, 20, 21, 22],
	19: [20, 21, 22, 23, 24],
	20: "all",
	21: [22, 23, 24, 25],
	22: [23, 24, 25, 26],
	23: "all",
	24: "all",
	25: "all",
	26: [27],
	27: [28],
	28: "all",
	29: "all",
	30: "all",
}

var levels: Array = []

func _ready() -> void:
	_build()

func _build() -> void:
	levels.clear()
	# Levels 1-5  : 2x2x2 cube, very easy -> very hard
	for d in 5:
		_add_cube(2, d)
	# Levels 6-10 : 3x3x3 cube, very easy -> very hard
	for d in 5:
		_add_cube(3, d)
	# Levels 11-15: 4x4x4 cube, very easy -> very hard
	for d in 5:
		_add_cube(4, d)
	# Levels 16-20: 5x5x5 cube, very easy -> very hard
	for d in 5:
		_add_cube(5, d)
	# Levels 21-25: 8-face puzzle (Face-Turning Octahedron), very easy -> very hard
	for d in 5:
		_add_poly(8, d)
	# Levels 26-30: 12-face puzzle (Megaminx / dodecahedron), very easy -> very hard
	for d in 5:
		_add_poly(12, d)

func _add_cube(n: int, diff: int) -> void:
	var base: float = {2: 40.0, 3: 80.0, 4: 150.0, 5: 240.0}.get(n, 120.0)
	_push({
		"kind": "cube",
		"size": n,
		"faces": 0,
		"diff": diff,
		"time_limit": base + DIFF_SHUFFLE[diff] * 4.0,
	})

func _add_poly(faces: int, diff: int) -> void:
	_push({
		"kind": "poly",
		"size": 0,
		"faces": faces,
		"diff": diff,
		"time_limit": 180.0 + DIFF_SHUFFLE[diff] * 4.0,
	})

func _push(partial: Dictionary) -> void:
	var idx := levels.size()
	var diff: int = partial["diff"]
	var lv := {
		"index": idx,
		"number": idx + 1,
		"kind": partial["kind"],
		"size": partial["size"],
		"faces": partial["faces"],
		"diff": diff,
		"diff_name": DIFF_NAMES[diff],
		"hints": DIFF_HINTS[diff],
		"shuffles": DIFF_SHUFFLE[diff],
		"time_limit": partial["time_limit"],
		"color": DIFF_COLORS[diff],
	}
	levels.append(lv)

func get_level(idx: int) -> Dictionary:
	return levels[idx]

## Short tag used on thumbnails, e.g. "2x2x2" or "8F".
func short_tag(lv: Dictionary) -> String:
	if lv["kind"] == "cube":
		return "%dx%dx%d" % [lv["size"], lv["size"], lv["size"]]
	return "%d-Face" % lv["faces"]

## True if completing this level (1-based number) unlocks every level.
func unlocks_all(number: int) -> bool:
	return typeof(UNLOCKS.get(number, [])) == TYPE_STRING

## 1-based level numbers unlocked by completing `number`, with self/already-listed
## duplicates removed and sorted. Returns the full list when this level unlocks all.
func unlock_numbers(number: int) -> Array:
	var u = UNLOCKS.get(number, [])
	if typeof(u) == TYPE_STRING:
		var all := []
		for i in levels.size():
			all.append(i + 1)
		return all
	var out := []
	for n in u:
		if n != number and not out.has(n):
			out.append(n)
	out.sort()
	return out

## Card caption describing what this level unlocks, e.g. "Unlocks 4-7" or
## "Unlocks all". Empty when the level unlocks nothing new.
func unlock_text(number: int) -> String:
	if unlocks_all(number):
		return "Unlocks all"
	var nums := unlock_numbers(number)
	if nums.is_empty():
		return ""
	# Collapse a contiguous run to "a-b" for compactness.
	if nums.size() >= 3 and nums[-1] - nums[0] == nums.size() - 1:
		return "Unlocks %d-%d" % [nums[0], nums[-1]]
	var parts := []
	for n in nums:
		parts.append(str(n))
	return "Unlocks " + ", ".join(parts)
