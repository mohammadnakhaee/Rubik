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
const DIFF_HINTS := [2, 3, 5, 6, 8]
const DIFF_SHUFFLE := [4, 6, 10, 20, 30]
const DIFF_COLORS := [
	Color("3ec46b"), # very easy  - green
	Color("9bd62e"), # easy       - lime
	Color("f5d20b"), # medium     - yellow
	Color("e87b1e"), # hard       - orange
	Color("e23b3b"), # very hard  - red
]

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
	# Levels 11-14: 4x4x4 cube, very easy -> hard
	for d in 4:
		_add_cube(4, d)
	# Level 15    : 5x5x5 cube, very hard (matches the supplied spec ordering)
	_add_cube(5, Diff.VERY_HARD)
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
		"time_limit": base + DIFF_SHUFFLE[diff] * 8.0,
	})

func _add_poly(faces: int, diff: int) -> void:
	_push({
		"kind": "poly",
		"size": 0,
		"faces": faces,
		"diff": diff,
		"time_limit": 180.0 + DIFF_SHUFFLE[diff] * 8.0,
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
