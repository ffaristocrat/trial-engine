# Trial Engine

A Godot 4.8 addon for mystery games built around trials. You write the whole game in TOML files: rooms to explore, clues to find, people to get to know, and courtroom trials with debates, duels and minigames. The engine reads those files and runs the game.

It comes with a finished sample case, with its own pictures and music, to play and learn from.

## Try it

1. Install [Godot 4.8](https://godotengine.org/).
2. Clone this repository and open `project.godot` in Godot.
3. Press **F5** to play the sample case.

## Make your own game

```bash
tools/new_game.sh ../my-game
```

That makes a new Godot project with the engine and a small story in it. To add the engine to a project you already have, copy `addons/trial_engine` into it, switch the plugin on, set **Trial Engine > Game File** in the project settings, and make `player.tscn` the main scene.

You write and test your game inside the Godot editor. The Story Editor suggests names and settings as you type and draws your story as a graph. Story Checks lists mistakes and missing files each time you save. Play from here starts the game at any point in the story.

- [Author guide](addons/trial_engine/GUIDE.md): how to write a game, start to finish
- [Engine reference](addons/trial_engine/README.md): commands, rooms, courtrooms and settings
- [Design plan](docs/Engine%20design%20plan.md): how the engine is built, and why

## What's in the repository

| Folder | What it is |
|---|---|
| `addons/trial_engine/` | The engine, as a Godot plugin |
| `sample_game/` | The sample case |
| `starter/` | The template `tools/new_game.sh` copies |
| `tests/` | Automated checks |
| `feel_tests/` | Small scenes for tuning controls and motion by hand |
| `tools/` | Scripts that make new games, the sample's art and sound, and screenshots of the interface |
| `docs/` | Design notes |

## Tests

From the repository root (about four minutes):

```bash
tests/run_all.sh
```

The last test opens a window, so leave the mouse alone while it runs, or add `--no-window` to skip it.

After cloning, run this once to turn on the commit check:

```bash
git config core.hooksPath .githooks
```

## Licence

The engine is under the [MIT licence](LICENSE), so the games you make with it can use any licence you like. The sample game's pictures and sound are [CC0](sample_game/LICENSE.md).
