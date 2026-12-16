# Trial Engine

A Godot 4.8 addon that runs mystery games built around trials, from TOML files. The format is described in the design plan, under `docs/` in the engine's own repository.

## Start a game

From the engine's repository, `tools/new_game.sh ../my-game` makes a project with a small story in it. To add the engine to a project you already have, copy this folder to `addons/trial_engine`, switch the plugin on, set **Trial Engine > Game File** in the project settings, and make `player.tscn` the main scene.

## While writing

| | |
|---|---|
| **Story panel**, at the bottom of the editor | Lists mistakes about a second after any file is saved. Double-click one to find its file. |
| **Play from here**, in that panel | Starts at the selected segment, as if you had taken the shortest route there. You can add clues and flags. |
| **F2** while playing | Swaps a segment for its stand-in, where you pick how it ends. Anything the segment would have given is skipped too. |
| **Esc** or Start while playing | Save, load, start the part again, or leave |

From the command line:

```bash
godot --headless --path . -s addons/trial_engine/cli/check.gd
```

```bash
godot --path . -- --from=chapters/ch1/trial.toml:ballot --give=wet_umbrella --set=some_flag
```

## Add a segment type

Make a folder in `segments/` inside your game folder, named after the type, with a `segment.toml`. Copy one from `addons/trial_engine/segments/` to start. It lists the settings the type takes and the outcomes it can have, and that alone is enough for the checks, the route bot and a stand-in. To make it playable, add a scene whose script extends `Segment`, and name it in `scene`. If its outcomes depend on other files, add a `rules.gd` that extends `segments/segment_rules.gd`.

For VS Code, run this after adding a type, so that its suggestions stay up to date:

```bash
godot --headless --path . -s addons/trial_engine/cli/write_schemas.gd
```

## Where things are

| Folder | What it does |
|---|---|
| `content/` | Reads TOML, finds things by name, checks everything |
| `formats/` | What each kind of file may contain |
| `state/` | Clues, flags, bonds and so on; saves |
| `flow/` | Runs the graphs; the route bot |
| `segments/` | One folder per segment type |
| `stage/`, `ui/` | Characters, sound, text marks; title and pause screens |
| `editor/`, `cli/` | The Godot plugin, export step and command-line tools |
