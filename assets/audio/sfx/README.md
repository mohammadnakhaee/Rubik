# Sound effects

Put your sound-effect files in this folder (`res://assets/audio/sfx/`).

- Format: **.wav** (16-bit PCM, 44.1 kHz, mono) preferred for SFX.
- Keep them short (< ~1.5 s).
- Use these exact filenames so they get wired up automatically:

| Filename        | Plays when…                                  | Notes              |
|-----------------|----------------------------------------------|--------------------|
| `turn.wav`      | a face/layer is rotated                      | the most frequent  |
| `solved.wav`    | the puzzle is solved (win)                   | a positive sting   |
| `hint.wav`      | the Hint button performs a step              |                    |
| `click.wav`     | any UI button is pressed                     | menu / HUD         |
| `timeup.wav`    | the countdown runs out                       |                    |
| `reward.wav`    | a rewarded ad grants time/hints              |                    |
| `scramble.wav`  | a level starts scrambling (optional)         | optional           |

Anything missing is simply skipped (no error), so you can add them one at a time.

For background music, drop an `.ogg` file in `../music/` and tell me the name.
