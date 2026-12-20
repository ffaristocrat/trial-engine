# Handoff

*17 December 2026. Read this first, then the [design plan](Engine%20design%20plan.md).*

## Where things stand

All five phases of the plan are built. The sample case is finished, with its own pictures and music, and there is an author guide: `addons/trial_engine/GUIDE.md`.

**Next:** the plan leaves bonus modes and platformer sections for after phase 5. Before that, the owner still has to judge how the minigames and options feel.

**19 December 2026:** the built-in look was rebuilt as spot-colour print: flat inks, square corners, 2 px rules, one 7-degree slant, halftone dots and rubber stamps. `docs/Look review.md` describes it and says what to look at. The owner has not reviewed it yet. Its captures are kept out of git: `tools/capture_ui.gd` makes them.

Start with `addons/trial_engine/README.md`, which says where everything is.

| In `docs/` | What it is |
|---|---|
| `Engine design plan.md` | The agreed design: data files, architecture, segment types, build order |
| `prototype/` | Old code from the design session, replaced by the engine |
| `Look review.md` | The built-in look, screen by screen, and what to look at. Its pictures are made by `tools/capture_ui.gd` into `ui-review/`, which git ignores. |
| `.gdignore` | Tells Godot to skip this folder, so the prototype cannot clash with the engine |

## Ground rules

1. **Never name a commercial game in this repository.** That includes its characters, its invented terms and fan projects based on it, and it applies to code, file names, docs, sample content and commit messages. Section 2 of the plan has the names to use. The owner keeps the research and the original names privately, so ask them if you need either.
2. **Everything comes from the data files.** The engine is given one game file and finds the rest from there. Rooms, hallways, the courtroom and menus are Godot scenes named in that data, and each is loaded only when it is needed.
3. **Web export is not required.** The owner dropped it on 19 December 2026; it was a nice-to-have, not a hard ask. The engine still uses GDScript and the Compatibility renderer, and the web build worked when last tried, but nothing has to keep it working. The web rules at the end of section 9 of the plan are marked as dropped.
4. **Try things in the real editor before recommending them.** Three choices that looked right on paper failed there or in the source code: YAML, opening a text file at a given line, and the ready-made TOML reader.

## Decisions already made

The owner settled these. Do not reopen them without a new reason.

| Question | Decision | What was turned down, and why |
|---|---|---|
| Where do authors work? | Inside the Godot editor | A standalone player, which would lose Godot's asset import and baked lighting |
| Data format | TOML 1.0 | YAML, because Godot's text editor turns its indentation into tabs on save and breaks the file. KDL needs less punctuation, but the owner chose TOML. |
| Web games | Not required (19 December 2026) | Keeping them possible, the decision of 16 December, because it limited rendering and art choices for something the owner only wanted as a nice-to-have |
| Bonus modes and platformer sections | After phase 5 | |
| Licence of the sample's pictures and sound | CC0 (17 December 2026) | MIT, which is written for code |
| Licence | MIT | A licence like the GPL, which could extend to the games people make |

Section 9 of the plan lists the technical choices that follow from these, with reasons.

## First job: set up the project (done)

- The repository, `.gitignore`, MIT `LICENSE` and Godot project (Compatibility renderer) are in place. Godot is now 4.8, and the prototype's checks pass on it.
- `tools/check_names.py` is the banned-word check. It runs on every commit through `.githooks/`. Git does not copy that setting with a clone, so a new clone needs `git config core.hooksPath .githooks` once.
- The word list was drafted without the owner's own list. To add more words, pipe them in one per line: `tools/check_names.py --add < words.txt`. Keep that text file outside the repository.

## Phases 1 to 5 (done)

Press F5 to play the sample case. To run every test, from the repository root (about four minutes):

```bash
tests/run_all.sh
```

It ends by opening a window for the mouse test, because a panel can only swallow mouse events when there is one. Leave the mouse alone for that part, or add `--no-window` to skip it. It also fails if a test breaks off with a script error, which Godot alone would report as a success.

`release_check.gd` covers phase 5: translation, themes, every option, changing controls, skipping, credits, and the game in the author guide. `trial_check.gd` covers phase 3, the spelling question and the duel: aiming and firing with real input, lanes, lies, absorbing, losing, every question, the vote, the comic and skills. `editor_check.gd` covers the Story Editor's suggestions and graph layout.

`minigame_check.gd` covers the team debate, rhythm, driving and blocks. `school_check.gd` covers phase 2: walking with real input, finding clues, saves part way through, bonds and gifts, protagonist changes, the gift machine, stand-in rooms, the handbook and reloading.

`engine_check.gd` tests the reader, the checks (with 42 planted mistakes), the graph runner, saves and the packed file, then plays through the real screens at random until every segment has been seen: three whole games, then starts from places not seen yet.

Tested by hand in throwaway copies, so not covered by that command: the plugin inside the real editor (checks on save, play from here, file colouring, the Story Editor), the export step (a packed game ran without its TOML files), and `tools/new_game.sh`.

**The web version passed on 16 December 2026**, and its title, options, rooms, comic and rhythm battle again on the 17th. In a browser, the sample case started, played to the end with mouse and keyboard, kept its save through a page reload, and played a video. To try it, with Godot 4.8's export templates installed (they are on the owner's Mac):

```bash
mkdir -p build/web && touch build/.gdignore && godot --headless --path . --export-debug Web build/web/index.html
```

```bash
python3 -m http.server 8060 --bind 127.0.0.1 --directory build/web
```

**Not done or not tested**

- The VS Code schemas, and `.taplo.toml`, have not been tried in VS Code.
- Mouse look in a web browser. The app's built-in browser refuses to capture the mouse. Walking by keyboard, doors and the handbook worked there.
- No real gamepad has been tried for walking either.
- A line's `camera` setting works only in a trial. Conversations in rooms ease in close by themselves.
- People are chosen by looking around the courtroom, at the owner's request. The owner is happy with lists for the other questions (`present`, `choice` and topics).
- The owner has not judged the debate in its final form. Its numbers come from phase 0, but the camera moves, lanes, health and difficulty values are guesses.
- The music does not change when a lie is possible, which the plan suggests.
- The route check tries the things a world offers in any order, so it can test a few combinations that no player could reach.
- The owner asked for the rhythm battle to be rebuilt with four buttons, holds, mashing, faster stages, fever and a four-piece finish. That is done, and they have not played the new version yet.
- The owner has not said much about the other phase 4 minigames. Their speeds, timings and difficulty are guesses.
- Rhythm has been measured against the sample's songs: beats and music stay within about 30 ms of each other. Nobody has played it to them yet, and the sound delay has been tested only by simulated taps.
- No human has listened to the sample's music. It was made from written notes by a script.
- The first trial's spoken lines have stand-in voices made with the Mac's `say` command (`cli/voice_placeholders.gd`), and each line's time on screen follows its voice. Nobody has listened to them in the game. So does the mock trial's team debate. Conversations outside the trials and the debate's `noise` have no voices.
- The exported Mac game starts. The Windows and Linux ones were only built, never run.
- No real translation exists. The tests replace every text in the sample case and check that it can still be finished. Languages written right to left, or without spaces between words, have not been tried.
- On the web, changed controls are shown by their place on a US keyboard, because a browser does not say what is printed on a key.
- The options have not been tried by anyone who needs them.
- An agent that had never seen the engine made a 30-file case from the author guide alone, with no mistakes left on its second check. Its complaints led to better messages and a fuller guide. No person has tried the guide yet, which is the real test for phase 5.
- The mouse test failed twice in about 15 runs while it was being written, on a different check each time. The real mouse moving is the likely cause but was not proven. The test now says if that happened.

## Phase 0 (a good base, gamepad still open)

Both tests are in `feel_tests/`, whose `README.md` says how to start them and lists the controls. This code will be thrown away once phases 2 and 3 have taken over its ideas.

- **Tuning:** every number that affects feel is in `feel_tests/tuning.gd` and can be changed while playing (Tab, or Back on a gamepad). Changes are saved to `feel_tests/tuning.cfg`.
- **When the owner is happy:** commit `tuning.cfg` and update the numbers in the design plan, because phase 3 needs them.
- **Feedback so far (16 December 2026):** the owner called it a good base. They asked for faster text, time based on line length, hit areas that follow the letters, one text size by default, and marks, motions and overrides for everything. All are in the test. The format is in the plan under "Text styles and motion", and the numbers are under "Numbers from phase 0".
- **Still open:** the owner has not reported on a real gamepad, or judged the new motions yet.
- **Numbers the owner has not changed are still guesses.** They have been checked for working, not for feel.

Automatic checks, from the repository root:

```bash
godot --headless --path . --fixed-fps 60 -s tests/feel_tests_check.gd
```

```bash
python3 tests/check_names_test.py
```

## Things worth knowing

**Feel tests**

- `Label3D` rebuilds its text at the end of the frame. A screenshot taken in the same frame shows no text.
- Statements are one `Label3D` per word, placed from `shaped_text_get_selection()`. The owner found hit areas of full line height too generous, so each letter has its own box, as tall as its outline from `font_get_glyph_contours()`. A space is as tall as an "x", so a phrase has no holes in it.
- Gamepad triggers send several input events per pull. Poll `Input.is_action_just_pressed()` for them, or one pull fires more than once.
- Aim points fixed on a door stop working when the player stands close. Use the part of the doorway nearest the line of sight.

**Godot's editor**

- `.toml` files already show up in the FileSystem dock and open in Godot's text editor. Do not register a resource loader for them, or a double-click will open them in the Inspector instead.
- Plugins cannot open a text file at a given line in that editor. The Story Editor exists partly for this reason.
- Plugins can colour `.toml` files, using `EditorSyntaxHighlighter` and `ScriptEditor.register_syntax_highlighter()`.
- A script that runs inside the editor needs `@tool`. Without it, its static variables are empty, which once made a test pass when it should have failed.
- You can test editor behaviour without a display. Enable a small plugin that runs the test and quits, then run `godot --headless --editor --path <project>`. Give it a time limit, because a script error otherwise leaves it hanging.

**Rooms, text and loading**

- `PackedScene.get_state()` lists the marker names in a room without opening it. For models placed inside the room, follow `get_node_instance()`.
- `TextServer.shaped_text_get_selection()` on a `TextLine` gives the area a marked phrase covers, so hit areas never need placing by hand.
- A segment can start another one and wait for its outcome through the same contract. This is how `play` works in room files.
- In a web game without threads, `ResourceLoader.load_threaded_request()` loads on the spot and pauses the game. This comes from Godot's source code and has not been tried.

**Video**

- Godot plays only `.ogv` files without add-ons. The installed `ffmpeg` cannot create them, but Homebrew's `ffmpeg-full` can.

**Writing engine code**

- A `Control` takes every mouse event by default. A full-screen one needs `mouse_filter = MOUSE_FILTER_IGNORE`, or the game behind it gets nothing. Headless tests do not show this, and for a while the mouse worked nowhere but on buttons.
- `queue_free()` removes a node only at the end of the frame, so an old screen can undo what the new one has just set. `player.gd` takes the old one out first.
- Godot 4.8 files main screens and bottom panels by title, and remembers where each was. Two with the same title end up together, so a new panel needs a title never used before.
- Sizes in an editor plugin need `EditorInterface.get_editor_scale()`, or they are half size on a Retina screen.
- Godot uses Tab to move between buttons, so the handbook key is read in `_input`, before buttons see it.
- `set_anchors_preset()` on a label inside a layout that has no size yet leaves it in the corner. Use `set_anchors_and_offsets_preset()`.
- When something is added to the saved state, old saves do not have it. `resume()` fills the gaps from a fresh state.
- A browser has no system fonts, so a character missing from the game's own fonts shows as an empty box there while looking fine on a Mac. The checks list these.
- A trial file has a `room` setting and a room file has a `scene` setting, so the order in which `content.gd` recognises files matters.
- Godot can only unpack gzip, deflate and Brotli when it does not know the size beforehand. Zstandard fails.
- In a script run with `-s`, an error does not stop the script. Read the whole output, not just the last line.
- Blender can make test videos in `.ogv` format.
- Thousands of `draw_circle` calls on every frame, as halftone dots, made the engine test twice as slow and would be worse on the web. `Look.halftone` works a field out once and draws it as one mesh.
- With a window, frames can come much slower than 60 a second. A script that waits a number of frames for an animation can miss it; wait on the animation's own clock or on seconds.

## The old prototype

`docs/prototype/` was the design session's proof of concept. The engine has replaced all of it, so it can be deleted.

## Still open

- The legal position needs a proper check before a public release. The owner has the notes.
