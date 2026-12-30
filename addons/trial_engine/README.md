# Trial Engine

A Godot 4.8 addon that runs mystery games built around trials, from TOML files. **To make a game, read the [author guide](GUIDE.md).** This page is a shorter reference.

## Start a game

From the engine's repository, `tools/new_game.sh ../my-game` makes a project with a small story in it. To add the engine to a project you already have, copy this folder to `addons/trial_engine`, switch the plugin on, set **Trial Engine > Game File** in the project settings, and make `player.tscn` the main scene.

## While writing

| | |
|---|---|
| **Story Editor**, at the top of the editor | A text editor that suggests names and settings, marks mistakes on their line, and maps the graph below. Click a box to jump to it; double-click a `graph` box to open that file. |
| **Story Checks**, at the bottom of the editor | Lists mistakes about a second after any file is saved, and every picture, sound and scene still missing. Double-click one to open it at its line. |
| **Play from here**, in that panel | Starts at the selected segment, as if you had taken the shortest route there, or in a long story the first route found. You can add clues and flags. |
| **F2** while playing | Swaps a segment for its stand-in, where you pick how it ends. Anything the segment would have given is skipped too. |
| **F3** while playing | Takes a screenshot and asks for a note about it: a category and your words. See [Notes and jumps](#notes-and-jumps). |
| **F4** while playing | Lists every scene by chapter, to jump to with the flags, clues and people you choose |
| **Saving a file** while playing | Restarts the current part with the change, in the same room. A mistake is shown instead, and the old version keeps running. |
| **Tab** or the top face button while playing | The handbook: map, clues, people and gifts |
| **Esc**, P or Start while playing | Save, load, start the part again, or leave |

Part of the checks is a walk along every route through the story. In a long story that can take minutes, so a game that starts and the editor give it a second or a few. If that is not enough they go on without it, and Story Checks says so. The command line always walks every route.

From the command line:

```bash
godot --headless --path . -s addons/trial_engine/cli/check.gd
```

```bash
godot --path . -- --from=chapters/ch1/trial.toml:ballot --give=wet_umbrella --set=some_flag
```

A debug web build takes the same in its address: `index.html?from=chapters/ch1/trial.toml:ballot`.

Two more commands: `cli/translate.gd -- fr` makes or updates a translation, and `cli/release.gd` lists what is left to do before a release. Both run like `check.gd`.

## Notes and jumps

F2, F3 and F4 work in the editor and in games exported with **Export With Debug** on, never in a release. To use other keys, add actions called `trial_stand_in`, `trial_feedback` and `trial_scenes` to the project's input map.

**F3** keeps each note as one line of JSON in `user://feedback/<game>/feedback.jsonl`, with its screenshot beside it. **Open folder** in the window shows where that is. A line has the time, the category, the words (`feedback`), the file name of the `screenshot`, and where the game was: the scene as `--from` takes it (`place`), the flags, clues and counts. Cancelling keeps nothing.

**F4** starts a scene the way one plausible player comes to it, who took what was offered on the way. That is quick even in a long story, where **Play from here** has to look for a route. Tick flags, clues and gifts on or off, or change who is dead, before you jump. If a scene has a condition that does not hold, what it needs is changed for you and marked "needed". Flags are not checked against each other, so you can make a situation that no player could reach. Your own saves are left alone.

## Build a room

Make a 3D scene next to the room's `.toml` file. Give it collision shapes to walk on and bump into, and a `Marker3D` with the right name for each of these:

- **Exits:** where you stand after coming in, with the arrow (minus Z) pointing into the room and the door 0.6 m behind.
- **People:** where they stand, on the floor.
- **Things to examine:** right on the thing, at its own height.
- **`start`**, if you like: where the player begins. Otherwise it is the first exit.

Until the scene exists, the engine builds a plain room with everything in it. Nodes named in a variant are shown or hidden, so they can be anything.

## Build a courtroom

The same, with a marker for each `seat` in the character files: `seat_1`, `seat_2` and so on, on the floor. A marker called `centre` sets the middle of the room; otherwise it is the average of the seats. Someone without a seat, such as a judge, can have a marker called `stand_` and their name, such as `stand_judge`, anywhere in the room, at any height: they stand there, speak and are framed like everyone else, but a question never asks about them. The camera stands about 4 metres in front of whoever speaks, so leave that space clear.

Everyone's picture is scaled to the `height` in their character file, in metres, or 1.7 without one, in the courtroom and in other rooms alike. The whole picture is scaled, so draw each person from the top of their head to their feet with little empty space around them.

## The dead and the missing

Someone whose status is `dead` or `unknown` leaves the rooms, and a marked picture takes their seat in court:

```toml
do.status.odell = "dead"                      # in a segment; a pink cross
do.status.mira = "unknown"                    # a question mark
```

The picture is made from their portrait. To use your own mark for everyone, put a picture with a transparent background in `styles.toml`:

```toml
[mark]
dead = "art/cross.png"
unknown = "art/question.png"
```

To replace one character's picture completely, add it to their `character.toml`:

```toml
[picture]
dead = "art/memorial.png"
```

## Sounds

Firing, hits and mistakes have made-up sounds until `audio/` has files called `fire`, `hit`, `block`, `mistake`, `absorb`, `pick`, `win`, `beat` or `bar`.

Players whose sound arrives late, as with wireless headphones, can set **Sound timing** in the options by tapping along. The rhythm minigame allows for it.

## Add a segment type

Make a folder in `segments/` inside your game folder, named after the type, with a `segment.toml`. Copy one from `addons/trial_engine/segments/` to start. It lists the settings the type takes and the outcomes it can have, and that alone is enough for the checks, the route bot and a stand-in. To make it playable, add a scene whose script extends `Segment`, and name it in `scene`. Mark every text the player sees with `"$ref" = "#/definitions/text"`, so that it can be translated. If its outcomes depend on other files, add a `rules.gd` that extends `segments/segment_rules.gd`. Rules should read the story through the state's `holds`, `look` and `has_item`, and change it through `apply`: the route bot watches those to learn what a segment asks about. A change the player may or may not make, whatever else they do, can be handed to the state with `offer`, which keeps a story with many such changes quick to check. If such a change has a condition that asks whether the change itself has been made, as for a scene that plays once, ask it with `holds_before`.

A game's own `scene` type can give lines of dialogue settings of its own. List them under `[line]` in its `segment.toml`, each with a schema, as in `film = { type = "string" }`, and act on them in its scene script, which extends the engine's, by overriding `_command(name, value)`. The scene hides its text box and waits until that returns. A line that has only such a setting changes nothing in the story, so the checks pass over it.

For VS Code, run this after adding a type, so that its suggestions stay up to date:

```bash
godot --headless --path . -s addons/trial_engine/cli/write_schemas.gd
```

## Where things are

| Folder | What it does |
|---|---|
| `content/` | Reads TOML, finds things by name, checks everything, translates |
| `formats/` | What each kind of file may contain |
| `state/` | Clues, flags, bonds and so on; saves |
| `flow/` | Runs the graphs; the route bot |
| `segments/` | One folder per segment type |
| `trial/` | The courtroom, statements and their motions, health, settings, and what trial segments share |
| `world/` | Rooms, walking, and what every walking segment shares |
| `stage/`, `ui/` | Characters, sound, music, text marks; title, pause, options, credits and handbook screens; the look they share |
| `debug/` | The notes and the scene list for whoever is testing |
| `editor/`, `cli/` | The Godot plugin, export step and command-line tools |
