# Feel tests (phase 0)

Throwaway prototypes for judging how aiming and walking feel. Only the numbers in `tuning.cfg` outlive them.

Open the project in Godot and press F5, or run `godot --path .` from the repository root.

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

The game keeps running while the panel is open, so each change can be felt at once. Changes are saved to `tuning.cfg`. Defaults and ranges are in `tuning.gd`.
