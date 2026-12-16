# Handoff

*16 December 2026. Read this first, then the [design plan](Engine%20design%20plan.md).*

## Where things stand

The design is finished and agreed. The project is set up, and both phase 0 feel tests are built. No engine code exists yet.

**Next: the owner plays both feel tests with mouse and gamepad and tunes the numbers.** Phase 0 is done when they say both feel right. Then record the numbers (see "Second job") and start phase 1.

| In `docs/` | What it is |
|---|---|
| `Engine design plan.md` | The agreed design: data files, architecture, segment types, build order |
| `prototype/` | Tested code from the design session: a TOML reader, story checks and a sample case |
| `.gdignore` | Tells Godot to skip this folder, so the prototype cannot clash with the engine |

## Ground rules

1. **Never name a commercial game in this repository.** That includes its characters, its invented terms and fan projects based on it, and it applies to code, file names, docs, sample content and commit messages. Section 2 of the plan has the names to use. The owner keeps the research and the original names privately, so ask them if you need either.
2. **Everything comes from the data files.** The engine is given one game file and finds the rest from there. Rooms, hallways, the courtroom and menus are Godot scenes named in that data, and each is loaded only when it is needed.
3. **Web games must stay possible.** That means GDScript only, the Compatibility renderer, no native libraries, and the rules at the end of section 9.
4. **Try things in the real editor before recommending them.** Three choices that looked right on paper failed there or in the source code: YAML, opening a text file at a given line, and the ready-made TOML reader.

## Decisions already made

The owner settled these. Do not reopen them without a new reason.

| Question | Decision | What was turned down, and why |
|---|---|---|
| Where do authors work? | Inside the Godot editor | A standalone player, which would lose Godot's asset import and baked lighting |
| Data format | TOML 1.0 | YAML, because Godot's text editor turns its indentation into tabs on save and breaks the file. KDL needs less punctuation, but the owner chose TOML. |
| Web games | Not promised, but must stay possible | |
| Bonus modes and platformer sections | After phase 5 | |
| Licence | MIT | A licence like the GPL, which could extend to the games people make |

Section 9 of the plan lists the technical choices that follow from these, with reasons.

## First job: set up the project (done)

- The repository, `.gitignore`, MIT `LICENSE` and Godot project (Compatibility renderer) are in place. Godot is now 4.8, and the prototype's checks pass on it.
- `addons/trial_engine/` and `sample_game/` hold only a note until phase 1.
- `tools/check_names.py` is the banned-word check. It runs on every commit through `.githooks/`. Git does not copy that setting with a clone, so a new clone needs `git config core.hooksPath .githooks` once.
- The word list was drafted without the owner's own list. To add more words, pipe them in one per line: `tools/check_names.py --add < words.txt`. Keep that text file outside the repository.

## Second job: phase 0 (built, waiting for the owner)

Both tests are in `feel_tests/`, whose `README.md` lists the controls. Press F5 in Godot to start. This code will be thrown away.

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

Not done: no real gamepad test has been reported (the checks send simulated gamepad input), and neither has a web export, because Godot 4.8's export templates are not installed.

## Things worth knowing

**Feel tests**

- `Label3D` rebuilds its text at the end of the frame. A screenshot taken in the same frame shows no text.
- Statements are one `Label3D` per word, placed from `shaped_text_get_selection()`. The owner found hit areas of full line height too generous, so each letter has its own box, as tall as its outline from `font_get_glyph_contours()`. A space is as tall as an "x", so a phrase has no holes in it.
- Gamepad triggers send several input events per pull. Poll `Input.is_action_just_pressed()` for them, or one pull fires more than once.
- Aim points fixed on a door stop working when the player stands close. Use the part of the doorway nearest the line of sight.

**Godot's editor**

- `.toml` files already show up in the FileSystem dock and open in Godot's text editor. Do not register a resource loader for them, or a double-click will open them in the Inspector instead.
- Plugins cannot open a text file at a given line in that editor. The story panel planned for phase 3 exists partly for this reason.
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

## Running the prototype

From the repository root:

```bash
godot --headless --path docs/prototype -s run_checks.gd
```

It reads the 12 sample files, walks all 108 routes through the sample trial, then plants 15 mistakes and confirms that each one is caught.

| File | How to use it in phase 1 |
|---|---|
| `toml_reader.gd` | A good starting point. It leaves out dates, and it matched Python's `tomllib` on every sample file. |
| `conditions.gd` | Evaluates `when` conditions and lists the names they use |
| `story_checks.gd` | Shows which checks matter. Rewrite it around one definition per segment type. |
| `merge_routes.gd` | Shows how to keep route checking fast on long trials |
| `sample/` | The start of the sample game. Many scenes it refers to do not exist yet, and the checks do not report that. |

## Still open

- The engine design has not been tested in a web browser.
- The sample game's art and sound need a licence of their own. CC0 was suggested but not decided.
- The legal position needs a proper check before a public release. The owner has the notes.
