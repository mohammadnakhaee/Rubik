extends Node
## Autoload singleton. Plays short sound effects from res://assets/audio/sfx/.
## Files are optional: a missing file is skipped silently (no error), so SFX can
## be added one at a time. Uses a small pool of players so rapid, overlapping
## sounds (e.g. fast turns) don't cut each other off.

const SFX_PATHS := {
	"turn": "res://assets/audio/sfx/turn.wav",
	"solved": "res://assets/audio/sfx/solved.wav",
	"reward": "res://assets/audio/sfx/reward.wav",
	# Optional extras (wired but only play if you add the files):
	"click": "res://assets/audio/sfx/click.wav",
	"timeup": "res://assets/audio/sfx/timeup.wav",
}
const POOL_SIZE := 8

var enabled := true
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0

func _ready() -> void:
	for _i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for key in SFX_PATHS:
		var path: String = SFX_PATHS[key]
		if ResourceLoader.exists(path):
			_streams[key] = load(path)

## Play a named SFX (see SFX_PATHS). No-op if disabled or the file isn't present.
func play_sfx(sfx: String, volume_db: float = 0.0) -> void:
	if not enabled or not _streams.has(sfx):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[sfx]
	p.volume_db = volume_db
	p.play()

func set_enabled(on: bool) -> void:
	enabled = on
