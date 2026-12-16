# Feel tests (phase 0)

Throwaway prototypes for judging how aiming and walking feel. Only the numbers in `tuning.cfg` outlive them.

Run `godot --path . res://feel_tests/menu.tscn` from the repository root, or open `menu.tscn` in Godot and press F6.

| | Mouse and keyboard | Gamepad |
|---|---|---|
| Tuning panel | Tab; drag sliders, or use the arrow keys | Back; D-pad |
| Reset the selected number | Backspace | Top face button |
| Back to the menu | Esc | Start |
| Full screen | F | |
| **Aiming:** aim, fire | Mouse, left button | Either stick, right trigger or bumper |
| **Aiming:** slow time | Hold Space or right button | Hold left trigger or bumper |
| **Walking:** move, look | WASD, mouse | Left stick, right stick |
| **Walking:** examine, talk, open | E or left button | Bottom face button |
| **Walking:** run | Hold Shift | Hold left bumper or trigger |

"Show hit areas" in the aiming panel draws them over the text: red for the marked phrase, blue for other words.

The first rows of the aiming panel change the look: lettering, sizes within a line, colours, a strip behind the text, and the courtroom colour. The lists are in `styles.gd`. The typefaces come from the Mac, so they only show a style; the chosen one needs an openly licensed match.

Statements take their look and motion from the defaults in the panel, then the speaker's changes, then the line's, then the marks in its text. Examples are in `DEBATE` and `SPEAKERS` in `aiming_test.gd`. Set "Let lines override the defaults" to No to see a default on every line. Changing a motion starts the current line again.

How long a statement stays depends on a rough count of its syllables, scaled from the time set for an average line.

The game keeps running while the panel is open, so each change can be felt at once. Changes are saved to `tuning.cfg`. Defaults and ranges are in `tuning.gd`.
