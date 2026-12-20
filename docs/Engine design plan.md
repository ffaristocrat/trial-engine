# Trial engine design plan

*16 December 2026. This plan names no commercial games, and neither should anything else in this repository (see section 12).*

This is a plan for a Godot engine that runs mystery games built around trials, from TOML files and asset folders. The features in section 2 are the minimum. The central idea is that a whole game, from the campaign down to a single trial, is one kind of graph. Every debate, cutscene, free-roam period and minigame is a **segment** in that graph. Every way a segment can finish is a named **outcome**, and the author can route any outcome anywhere.

## 1. The plan in brief

- **One graph format at every level.** Campaign, chapter and trial files all use the same segments and routes. In a comparable game I studied, optional routes only add some dialogue and then rejoin the main line. Here a lie, a wrong answer or a lost minigame can lead to different segments, a different verdict and a different next chapter.
- **Segment types are plug-ins.** The core does not know what a debate is. Each type is a folder with a scene, a schema and a list of outcomes, so new minigames need no engine changes.
- **Everything is named in the data files.** The engine is pointed at one game file and finds everything else from there. Rooms, hallways, the courtroom and menus are built in Godot, saved as scenes and named in the data. Authors never type coordinates, because the data refers to named markers inside those scenes.
- **Content is checked before anyone plays it.** Errors give a file and line, and a bot walks every route looking for dead ends and missing clues.
- **Godot 4.8 and GDScript, with no native libraries.** That keeps desktop and mobile exports open. Web export was dropped as a requirement on 19 December 2026 (section 9).
- **Structure first, minigames later.** Every segment type starts as a stand-in screen where you click the outcome you want, so a whole game can be played through before any minigame exists.

I tested the data format and the route checks with a throwaway prototype in your installed Godot (4.7.2). Every example in this plan was read by it. Game data is written in TOML, inside the Godot editor. The main decisions are settled and listed in section 9.

## 2. Coverage and names

The engine names below are what appears in code, file names and data. A game can show players any wording it likes, because every on-screen term comes from a strings file.

| Feature | Engine name |
|---|---|
| 3D school and rooms | `explore`, rooms |
| Talking with characters | cast, `scene` |
| Daily life and time spent with characters | `free_time`, bond events |
| Gifts | gifts, gift machine |
| Investigation and clues | `explore` with `must_find`, clues |
| Video cutscenes | `movie` |
| Skill selection | `loadout`, skills |
| Timed debate | `debate` |
| Supporting a statement | `support` targets in a debate |
| Lying | `lie.` answers in a debate |
| Absorbing a statement to use it later | `absorb` targets in a debate |
| Several people talking at once | `lanes` in a debate |
| Bonus hits | `bonus` on a target |
| Text looks and how text arrives | `style`, `motion`, marks in the text |
| Trial gauges | `health`, `focus` |
| Protagonist switches | `pov`, `protagonist` |
| Questions answered with text, a clue, a person or a place | `choice`, `present`, `person`, `spot` |
| Spelling out an answer | `word` |
| One-on-one argument | `duel` |
| Argument between two teams | `team_debate` |
| Rhythm battle | `rhythm` |
| Driving quiz | `drive` |
| Block-clearing puzzle | `blocks` |
| Comic that retells the crime | `reconstruct` |
| Vote | `vote` |

**Later:** bonus modes, such as a casino and a board game, and platformer sections. You decided on 16 December 2026 to leave them out of the first version. They can be added as extra segment types without changing the core.

**Not planned:** side-scrolling areas, lip sync, a visual editor that writes the data files, and any importer for commercial game data.

## 3. Architecture

```mermaid
flowchart LR
  A["Game folder<br/>TOML, art, audio, rooms"] --> B["Content<br/>read, check, link"]
  B --> C["Core<br/>graph runner, state, saves"]
  C -->|starts a segment| D["Segment types<br/>debate, explore, scene, duel"]
  D -->|reports the outcome| C
  D --> E["Presentation<br/>rooms, courtroom, characters, camera, audio, UI"]
```

| Module | Owns |
|---|---|
| `content` | Reading TOML, schemas, linking names, the checks, the packed file used in exported games |
| `state` | Flags, clues, gifts, bonds, skills, who is alive, each protagonist's progress; conditions, effects and saves |
| `flow` | Running graphs, choosing routes, saving a snapshot on entry to each segment, retries, the route bot |
| `stage` | Characters and poses, dialogue scenes, text box, camera moves, sound cues |
| `world` | Rooms, movement, things to examine, exits, map, time of day, free-time slots |
| `trial` | Courtroom, health and focus gauges, difficulty, skills |
| `segments/*` | One folder per segment type |
| `ui` | Menus, HUD, the player's handbook (profiles, clues, map), theme |
| `editor` | The Godot editor plugin: file colouring, checks, graph view, story panel, play-from-here, export step |

All of this lives in one addon folder, `addons/trial_engine/`. A game is a separate Godot project that includes that folder. Three rules keep the modules apart:

1. **The core never names a segment type.** It starts one, waits for an outcome and follows the route.
2. **All state changes go through one function** that applies effects such as `give`, `set` and `bond`. Saves, retries and the route bot then all see the same state.
3. **Presentation reads state and never owns it.** Any screen can be replaced by a game without touching its rules.

### How the engine loads a game

The engine has one setting: the path of the game file. It contains no rooms, characters, menus or story of its own.

1. **At start** it reads every text file the game file leads to, and checks them. This is quick even for a long game.
2. **Scenes, images, sound and video stay on disk.**
3. **Before each segment** it works out what that segment's data names, loads only that in the background, and frees what the last segment used. Where background loading is not available, as in most web games, it loads behind a loading screen.

I tested this with stand-in rooms. Starting from the game file, the investigation loaded its three rooms and the trial loaded only the courtroom.

Godot does not know when a text file refers to a scene, so the plugin covers that gap. When you move or rename a scene in the editor, it updates the data files. The checks report any scene that is missing, and the export step includes every scene the data names.

## 4. The story graph

Each graph file has a `start` and a set of segments. A segment is a `[segment.name]` section with exactly one type, such as `scene` or `debate`. The settings for that type sit beside it, along with any of these:

| Key | Meaning |
|---|---|
| `on.<outcome>` | Which segment follows that outcome |
| `next` | Where to go for any outcome without its own `on` |
| `do` | Effects applied on entry |
| `when` | A condition; works on routes and on almost any list item in any file. A segment whose condition fails is skipped and follows `next`. |
| `pov` | Play this segment as another character |

A route is a segment name, or a small table with `to`, an optional `when`, and any effects. A list of routes is tried in order. An `end` segment finishes the graph, and its name is the outcome that the graph above it sees.

This is a complete trial graph. It has a lie route, a wrong answer that opens its own segment, questions in any order, a change of playable character and three endings.

```toml
# game/chapters/ch1/trial.toml
trial = "ch1"
room = "courtroom"                            # rooms/courtroom.toml, which names the Godot scene
start = "opening"

[segment.opening]
scene = "opening"
next = "time_of_death"

[segment.time_of_death]
debate = "time_of_death"
on.solved = "questions"
on.sabotage = { to = "questions", set = "knew_it_was_jammed" }
on.shield_mira = "cover_story"                # the lie opens a route of its own

[segment.cover_story]
scene = "cover_story"
next = "cover_duel"

[segment.cover_duel]
duel = "cass_presses"
on.won = "mira_confides"
on.failed = "lie_exposed"                     # losing is a route, not a game over

[segment.mira_confides]
do = { give = "mira_statement", set = "mira_confided" }
scene = "mira_confides"
next = "questions"

[segment.lie_exposed]
scene = "lie_exposed"
next = "questions"

[segment.questions]                           # ask in any order, then move on
hub = [
	{ to = "who_had_key" },
	{ to = "whose_umbrella", when = "has.wet_umbrella" },
	{ to = "what_jammed_it", when = "not flag.knew_it_was_jammed" },
]
next = "name_culprit"

[segment.who_had_key]
present = "How did they get in?"              # answered with a clue
answers.library_key = "solved"
next = "questions"

[segment.whose_umbrella]
person = "Whose umbrella is it?"              # answered with a character
answers.cass = "solved"
next = "questions"

[segment.what_jammed_it]
word = "What jammed the clock?"               # answered by spelling a word
answers.HAIRPIN = "solved"
next = "questions"

[segment.name_culprit]
person = "Who stopped the clock?"
answers.cass = "named_cass"
answers.mira = { outcome = "named_mira", when = "not visited.wrong_person" }
on.named_cass = "reconstruction"
on.named_mira = "wrong_person"

[segment.wrong_person]                        # a wrong answer that gets its own segment
pov = "jonas"                                 # played as another character, then back
debate = "jonas_objects"
next = "name_culprit"

[segment.reconstruction]
reconstruct = "the_night"
next = "ballot"

[segment.ballot]
vote = "Who killed Odell?"
answers.cass = "right"
otherwise = "wrong"
on.right = "verdict"
on.wrong = "ends_wrong"

[segment.verdict]
scene = "verdict"
next = [
	{ to = "ends_spared", when = "has.mira_statement" },
	{ to = "ends_closed" },
]

[segment.ends_closed]
end = "case_closed"

[segment.ends_spared]
end = "accomplice_spared"

[segment.ends_wrong]
end = "wrong_verdict"
```

```mermaid
flowchart TD
  opening --> time_of_death
  time_of_death -->|solved| questions
  time_of_death -->|sabotage| questions
  time_of_death -->|shield_mira, a lie| cover_story
  cover_story --> cover_duel
  cover_duel -->|won| mira_confides
  cover_duel -->|failed| lie_exposed
  mira_confides --> questions
  lie_exposed --> questions
  questions <--> who_had_key
  questions <--> whose_umbrella
  questions <--> what_jammed_it
  questions --> name_culprit
  name_culprit -->|named_mira| wrong_person
  wrong_person --> name_culprit
  name_culprit -->|named_cass| reconstruction
  reconstruction --> ballot
  ballot -->|right| verdict
  ballot -->|wrong| ends_wrong
  verdict -->|has mira_statement| ends_spared
  verdict -->|otherwise| ends_closed
```

The campaign uses the same format, so a trial's ending can decide which chapter comes next:

```toml
# game/campaign.toml
campaign = "main"
start = "ch1"

[segment.ch1]
graph = "ch1"                                 # runs another graph file as one segment
on.case_closed = "ch2"
on.accomplice_spared = "ch2_quiet"
on.wrong_verdict = "bad_ending"

[segment.ch2]
do.protagonist = "jonas"                      # permanent change of player character
graph = "ch2"
next = "finale"

[segment.ch2_quiet]
graph = "ch2_quiet"
next = "finale"

[segment.bad_ending]
scene = "bad_ending"
next = "over"

[segment.finale]
scene = "finale"
next = "over"

[segment.over]
end = "game_over"
```

### What this allows

- **Any answer can have its own route**, however long it runs before rejoining, if it ever does. Two true clues can lead to different places, as `solved` and `sabotage` do.
- **Mistakes and losses can be routes**, as with `wrong_person` and `lie_exposed`.
- **A route can leave something behind.** Winning the duel gives you `mira_statement`, which changes the ending and later unlocks a bond event.
- **The player can choose the order** of a line of questioning, through `hub`.
- **Endings travel upward.** Different culprits, survivors and follow-up chapters are ordinary routes.

### Losing and retrying

Any timed or health-based segment can end in `failed`. If the author does not route it, the engine restores the snapshot taken on entry and restarts the segment. If the author does route it, losing becomes a branch. The same snapshots provide autosaves, "play from here" for testing, and an optional route map where players can return to a fork.

### Checks

More branching means more ways to break a story, so the checker belongs in the core from the start. It reports:

- routes to segments that do not exist, and segments nothing leads to
- outcomes that nothing handles
- a debate that needs a clue the player might not have on some route
- flags that are read but never set, which are usually typos
- settings that a segment type does not have, which also catches lines typed in the wrong section
- dialogue choices without a matching branch
- debate targets whose phrase is not marked in the text
- text marks that are never closed, and style, motion, font or colour names that do not exist

In the prototype the sample passed, and the bot walked all 108 distinct routes through this 18-segment trial. I then planted 15 mistakes, from forgotten commas to missing clues, and each was reported with a file and line.

Listing every route would be too slow for a long trial, so the real bot should merge routes that no later condition can tell apart. I tested that idea separately: a synthetic 81-segment trial with about a million routes took 0.2 seconds.

## 5. Data files

```
game/
  game.toml            the one file the engine is given: title, first graph,
                       first protagonist, shared progress, menu scenes
  campaign.toml        which chapter follows which ending
  clues.toml           name, text, image, later versions of a clue
  gifts.toml           gifts, tags, prices, gift machine contents
  skills.toml
  strings.toml         every on-screen term
  styles.toml          lettering, colours, text styles, motions, timing
  characters/mira/     character.toml, scenes/, art/, voice/
  rooms/               library.toml with library.tscn, and the same for hallways
                       and the courtroom
  screens/             title.tscn, dialogue.tscn and other menus
  chapters/ch1/        chapter.toml, daily.toml, investigation.toml, trial.toml,
                       scenes/, debates/, duels/
  movies/  audio/
  segments/            optional: this game's own minigames
```

Rules for every file:

- **Plain [TOML 1.0](https://toml.io/en/v1.0.0).** Any TOML tool can read the files.
- **Spacing has no meaning.** Tabs, spaces and blank lines are up to you, so Godot's text editor cannot break a file.
- **Settings for the whole file go at the top**, above the first `[section]`. TOML gives everything below a section header to that section. The checks point it out when a line ends up in the wrong one.
- **Files stay flat.** Things get names and refer to each other instead of being nested.
- **References are names, not paths.** A name is looked up in the file's own folder first, then in each folder above it. Two equally near matches are a mistake.
- **The first setting says what a file is**, such as `scene = "opening"`, and gives its name. Campaigns and trials are known by their file's name instead.
- **Conditions can only read state.** They are short texts that use `flag.x`, `has.x`, `bond.x`, `visited.x`, `chapter` and `time.night`, with `and`, `or`, `not` and comparisons.
- **Effects are one short list** used everywhere: `give`, `take`, `set`, `bond`, `coins`, `status`, `unlock`, `protagonist` and `time` (`"day"` or `"night"`).

### Characters and free-time events

```toml
# game/characters/mira/character.toml
character = "mira"
name = "Mira Voss"
title = "Archivist"
seat = 4
voice = "voice"
profile = [
	{ text = "Keeps the school's logbooks." },
	{ text = "Sleeps badly. Walks the halls at night.", when = "bond.mira >= 2" },
]

[sprites]
default = "art/default"                       # one image per pose; file name = pose name
injured = { dir = "art/injured", fallback = "default" }

[gifts]
loves = ["ships_log"]
likes = ["tag.book", "tag.tea"]
dislikes = ["tag.noisy"]

[bond]
reward = { skill = "steady_hands", gift = "pressed_flower" }

[[bond.event]]                                # events run in order
id = "quiet_please"
scene = "bond_1"

[[bond.event]]
id = "lost_page"
scene = "bond_2"
when = "chapter >= 2"                         # `when` adds any other gate

[[bond.event]]
id = "night_shift"
scene = "bond_3"
when = "time.night and has.greenhouse_key"

[[bond.event]]
id = "what_she_saw"
scene = { wren = "bond_4_wren", jonas = "bond_4_jonas" }    # a different scene per protagonist
when = "flag.mira_confided"                   # only if one trial route was taken
```

An event can be gated by chapter, time of day, an item, a flag from an earlier choice or trial route, or the current protagonist. Gifts raise the bond by how much the character likes them, and tags save listing every gift. Events close by themselves when a character dies. A missing pose falls back to another one, so a character with few sprites still works.

### Daily life and investigation

Daily life, the discovery and the investigation are segments in the chapter graph:

```toml
# game/chapters/ch1/chapter.toml
chapter = "ch1"
number = 1
title = "The Stopped Clock"
start = "arrival"

[segment.arrival]
scene = "arrival"
next = "first_day"

[segment.first_day]
free_time = "daily"                           # world file: who is where
slots = 2                                     # roam, talk, give gifts, spend 2 slots on people
next = "discovery"

[segment.discovery]
movie = "movies/ch1_discovery.ogv"
next = "investigation"

[segment.investigation]
do.status.odell = "dead"
explore = "investigation"                     # world file
rooms = ["library", "hall_2f", "greenhouse"]
must_find = ["stopped_clock", "chime_log", "library_key"]    # ends when all are found
may_find = ["wet_umbrella"]                   # optional; can open a route later
next = "prepare"

[segment.prepare]
loadout = "trial"
next = "trial"

[segment.trial]
graph = "trial"
on.case_closed = "sentence"
on.accomplice_spared = "quiet_morning"
on.wrong_verdict = "ends_wrong"

[segment.sentence]
movie = "movies/ch1_sentence.ogv"
next = "ends_closed"

[segment.quiet_morning]
scene = "quiet_morning"
next = "ends_spared"

[segment.ends_closed]
end = "case_closed"

[segment.ends_spared]
end = "accomplice_spared"

[segment.ends_wrong]
end = "wrong_verdict"
```

A room file holds what is always true of a room. A **world file** holds what is true during one part of the story: who stands where, and what can be examined.

```toml
# game/rooms/library.toml
room = "library"
name = "Library"
scene = "library.tscn"                        # built in Godot; its markers have names
view = "walk"                                 # or "fixed", to look around from one spot

[exits]
door = { to = "hall_2f", at = "library_door" }

[spots]
loose_book = { knock = { coins = 1 } }        # hit it for a coin
token_3 = { collect = true }                  # hidden collectible
old_safe = { play = "safe_puzzle" }           # starts another segment, then comes back here

[variants]
crime_scene = { show = ["tape", "chalk_line"], hide = ["rug"] }
```

```toml
# game/chapters/ch1/investigation.toml
world = "investigation"

[room.library]
variant = "crime_scene"                       # shows and hides parts of the 3D room
cast.mira = { at = "window_seat", pose = "sad", talk = "mira_alibi" }
spots.clock = { scene = "library_clock" }     # this scene gives stopped_clock

[room.hall_2f]
cast.jonas = { at = "stairs", pose = "think", talk = "jonas_log" }    # gives chime_log
spots.key_hook = { scene = "key_hook" }       # gives library_key

[room.greenhouse]
spots.umbrella = { scene = "umbrella", when = "has.library_key" }     # gives wet_umbrella
```

`play` starts another segment and returns to the same place when it finishes. The gift machine uses it in the first version, and casino games could use it later. In a test, the room carried on where it left off, and the engine kept track of both positions, which is what a save needs.

Examining something, talking to someone or entering a room can also end the segment early with a named outcome such as `body_found`, which the chapter then routes on.

### Dialogue scenes

Each entry in `lines` is either a spoken line or a command. A spoken line is `{ character.pose = "text" }`, or `{ character = "text" }` for the default pose, with optional `voice`, `camera` or `sound` settings beside it. `{ text = "..." }` is narration, and `{ outcome = "name" }` ends the scene with that outcome. A choice lists branches by name, and each branch holds its own text and lines. Branches can offer more choices, so long conversations never turn into deep nesting.

```toml
# game/chapters/ch1/scenes/library_clock.toml
scene = "library_clock"
lines = [
	{ wren.think = "The hands stopped at nine exactly." },
	{ camera = "push_in", target = "clock" },
	{ choice = ["open_case", "leave_it"] },
	{ mira.sad = "It was running at dinner. I'd swear to it.", voice = "ch1_mira_012" },
	{ give = "stopped_clock" },
]

[branch.open_case]
pick = "Open the case"
lines = [
	{ wren.surprised = "Something is wedged in the gears." },
	{ set = "looked_inside" },
]

[branch.leave_it]
pick = "Leave it alone"
```

### Debates and other minigames

Contradicting, supporting, lying, absorbing and several people talking at once are all features of one debate format, so they can be mixed freely. Each `[[statement]]` is one line of the debate. `weak.a`, `support.a` and `absorb.a` say what the phrase marked `[a]` reacts to.

```toml
# game/chapters/ch1/debates/time_of_death.toml
debate = "time_of_death"
time_limit = 240
lanes = 2                                     # 2 or more: people talk over each other
ammo = ["stopped_clock", "chime_log", "library_key"]

[lies]
chime_log = "The log shows a chime at nine"   # what this clue says when you lie with it

[[statement]]
mira.calm = "[a]I heard the clock chime nine[/a], so he was still alive."
weak.a = { stopped_clock = "solved", chime_log = "solved" }

[[statement]]
cass.smug = "She's making it up. [a]Nobody else heard a chime[/a]."
weak.a = { lie.chime_log = "shield_mira" }

[[statement]]
jonas.think = "The hands were [a]jammed with something[/a]."
absorb.a = "jammed_hands"                     # becomes one-use ammo for this debate

[[statement]]
cass.angry = "So [a]someone stopped it on purpose[/a]?"
support.a = { jammed_hands = "sabotage" }
lane = 2
loud = true                                   # must be silenced before lane 1 can be hit

[[statement]]
noise = "This is pointless!"
hits = 2
```

The marks `[a]...[/a]` stay with the sentence when it is edited or translated. The engine works out the area you can hit from the laid-out text, letter by letter, so nobody places hit boxes by hand. It can also tell from the file that a lie is possible, and change the music or hint at it depending on difficulty.

"Text styles and motion" below covers how statements look and move.

Other minigames reuse the same keys. This is the duel from the trial above:

```toml
# game/chapters/ch1/duels/cass_presses.toml
duel = "cass_presses"
opponent = "cass"
ammo = ["stopped_clock", "library_key"]
rounds = [                                    # phrases to cut down, round by round
	["Stop covering for her.", "You weren't even there.", "Why would you lie?"],
	["Face it.", "She was alone in the library."],
]

[final]
text = "[a]Nobody else could have got in[/a]!"
answers.library_key = "won"
```

### Text styles and motion

Every statement looks and moves the same way until something overrides it. I built and tested this in the aiming test (`feel_tests/`), but not yet as data files. The defaults live in one file:

```toml
# game/styles.toml
[font]
main = "fonts/main.ttf"
poster = "fonts/poster.ttf"

[style.default]                               # every statement starts from this
font = "main"
size = 1.0
color = "white"
target_color = "#ffbf26"
outline = "black"
strip = "none"                                # a coloured strip behind each line of text

[style.shout]                                 # the game's own named styles
size = 1.5
font = "poster"

[motion.default]
use = "slide"
angle = 6
speed = 2.0

[motion.slam]                                 # a new motion, made from built-in parts
enter = "spring"
travel = "none"
exit = "dash"

[timing]
average_line = 5.0                            # seconds
average_syllables = 15
length_effect = 0.8                           # 0 = every line stays equally long
shortest = 2.0
```

**Marks** change part of a line. They can be nested, and the inner one wins.

| Mark | Effect |
|---|---|
| `[a]...[/a]` | A target phrase, as before. Any name that is not a style. |
| `[shout]...[/shout]` | A named style |
| `[size=1.4]`, `[color=red]`, `[font=poster]` | One setting, closed by `[/size]` and so on |
| `[[` | A plain `[` |

A target phrase keeps its target colour inside a named style, so a style cannot hide it by accident. Only `[color=...]` changes it. The checks report a target that has the same name as a style.

**Overrides** go from general to specific. Each level changes only the settings it names:

1. the engine's defaults
2. the game, in `styles.toml`
3. one debate, with `style` and `motion` at the top of its file
4. one character, with `style` and `motion` in `character.toml`
5. one statement, with `style`, `motion` and `time`
6. marks inside the text

```toml
[[statement]]
cass.angry = "[shout]Ten?[/shout] [a]You couldn't have heard anything[/a]."
motion = "dash"                               # a motion's name

[[statement]]
cass.smug = "[a]Liar[/a]!"
style = { use = "shout", size = 2.0 }         # or a table: start from a name, then change parts
motion = { use = "spin", exit = "dash" }
time = 3.0                                    # instead of the time worked out from its length
```

| Motion | What it does |
|---|---|
| `slide` | Crosses the screen at an angle (the default) |
| `dash` | In fast, drifts slowly, out fast |
| `zoom` | Grows into place, shrinks away |
| `spring` | Grows past its size and wobbles back |
| `spin` | Turns into place, turns away |
| `drop` | Falls in and bounces, falls out |
| `rush` | Starts small and keeps coming closer |
| `still` | Fades in and out in place |

Each is made of `enter`, `travel` and `exit`, so parts can be mixed. Other settings are `from` (`left`, `right`, `top`, `bottom`; sides alternate if it is not set), `angle`, `speed`, `drift`, `enter_time`, `exit_time`, `bounce`, `turns`, and `by_word`, which brings words in one at a time. A word cannot be hit until it has arrived.

The same marks work in dialogue scenes. Motions are for statements only.

How long a statement stays is worked out from a rough count of its syllables. The count only knows English spelling, so other languages need their own measure, such as the number of characters.

## 6. Segment types

Every type implements one small contract, which I compiled and ran in Godot:

```gdscript
@abstract
class_name Segment
extends Node

signal finished(outcome: StringName, score: Dictionary)

## `config` is this segment's data, already checked.
## `ctx` reads state, applies effects, and gives access to the stage and settings.
@abstract func begin(config: Dictionary, ctx: SegmentContext) -> void
```

| Type | What the player does | What the author writes | Outcomes |
|---|---|---|---|
| `scene` | Reads, makes choices | Lines and choices | `done`, or named by a choice |
| `movie` | Watches | A video or Godot scene, subtitles | `done` |
| `explore` | Roams, talks, examines | World file, rooms, clues to find | `done`, or named by a trigger |
| `free_time` | Roams, gives gifts, spends time with people | World file, number of slots | `done` |
| `loadout` | Picks skills | Which skills are allowed | `done` |
| `hub` | Picks the next topic | Topics | `done` |
| `graph` | Plays another graph | File name | That graph's `end` names |
| `debate` | Fires clues at phrases | Statements, targets, lies, noise, lanes | Named per answer |
| `choice`, `present`, `person`, `spot` | Answers with text, a clue, a person or a place in a picture | Prompt and answers | Named per answer |
| `word` | Spells the answer | Prompt and accepted words | Named per answer |
| `duel` | Cuts down one opponent's argument | Phrases, their paths, the final weak phrase | `won` |
| `team_debate` | Matches teammates to opposing statements | Two teams, statement pairs | `won` |
| `rhythm` | Hits prompts to music | Song, beats, final phrase | `won` |
| `drive` | Steers, collects letters, picks an answer | Course, questions, answers | Named per answer |
| `blocks` | Clears blocks to uncover a picture | Grid and picture | `solved` |
| `reconstruct` | Fills gaps in a comic of the crime | Pages, panels, decoys | `done` |
| `vote` | Names the culprit | Who is right, what other votes mean | Named per answer |

`answers` works the same way everywhere: it maps what the player did to an outcome. Anything not listed is a mistake that costs health, unless `otherwise` gives it an outcome.

### Settings, difficulty and skills

Each type lists its adjustable settings with a value per difficulty. A skill is a change to one or more of those settings:

```toml
# addons/trial_engine/segments/duel/segment.toml
segment_type = "duel"
scene = "duel.tscn"
outcomes = ["won"]

[settings]
time_limit = { gentle = 120, normal = 90, harsh = 60 }
hint_after = { gentle = 30, normal = 60, harsh = 0 }        # seconds; 0 = no hints
free_aim = false
```

```toml
# game/skills.toml
[steady_hands]                                # earned from Mira's bond events
name = "Steady Hands"
cost = 4
change.debate.aim_sway = { times = 0.6 }

[open_guard]
name = "Open Guard"
cost = 6
price = { bond_points = 3 }
excludes = ["steady_hands"]
change.duel.free_aim = true
change.duel.time_limit = { add = 15 }
```

The cost is checked against the protagonist's skill points, which grow with level. I checked the form against 22 skill effects from a comparable game, and all of them fit. Accessibility options use it too, so "no time limits" or "skip after three failures" need no special code.

## 7. Supporting systems

**Rooms.** A room is a Godot scene built around a glTF model, with named markers for doors, objects and places to stand. Characters are flat images that turn to face the camera. Movement is first-person. Rooms connect through their exits, and a map of the school shows each floor, which rooms are open, and where the player can fast-travel. The engine uses the graph to predict which rooms and sprites come next and loads them in the background.

**Courtroom and camera.** The courtroom is a room scene whose seats are markers, so a trial can have any number of people. Extra marker sets arrange the cast for duels and team debates. An automatic camera picks a move when the speaker changes, and any line can name a move instead. There is no published reference for how such a camera should move, so these moves need tuning by eye.

**Protagonist changes.** `pov` lasts for one segment, including everything inside a nested graph. `do.protagonist = "jonas"` lasts until it is changed again. The cast follows from whoever is in control: the current protagonist does not stand in rooms or have bond events with themselves, and the previous one reappears as an ordinary character. Each game chooses what carries over:

```toml
# game/game.toml: the one file the engine is given
game = "stopped_clock"
title = "The Stopped Clock"
start = "campaign"
protagonist = "wren"

[progress]
shared = ["clues", "gifts", "coins"]          # kept when the protagonist changes
per_protagonist = ["bonds", "skills", "level"]    # each one has their own

[screens]                                     # menus and HUD are Godot scenes too
title = "screens/title.tscn"
scene = "screens/dialogue.tscn"                # any segment type can have its own screen
```

**Saves.** A save holds the position in each nested graph, the state, and the snapshot from the start of the current segment. If a game update changes a scene under an old save, the engine resumes from the start of that segment. A separate small file keeps what belongs to the player and not to one save: settings, dialogue already read, and endings reached. Bonus modes can unlock from it later.

**Video.** Godot plays only Ogg Theora (`.ogv`) without add-ons, decodes it on the CPU, and recommends at most 1080p on desktop and 720p on the web. A `movie` can also be a Godot scene, for cutscenes that use the 3D rooms. Your installed `ffmpeg` cannot create `.ogv` files, but Homebrew's `ffmpeg-full` can.

**Audio.** Music crossfades between variants, such as normal and lie-possible. The rhythm minigame keeps time with the system clock, corrected for audio delay, and has a calibration screen.

**Translation.** Text stays in the data files in the game's first language. The engine collects it into standard translation files, so translators never edit the originals. See "What phase 5 settled".

## 8. Tools for authors

Authors work inside the Godot editor with the engine's plugin switched on. A starter project comes with it set up, and Godot's normal export window builds the finished game.

1. **Godot's own text editor** opens and saves the TOML files safely, and the plugin adds colouring. I tested both in the real editor with its default settings.
2. **Checks on save**, listed with file and line, and available from the command line for automated builds. Rooms are Godot scenes, so the checks cover them too: placing a character at a marker the room does not have is an error.
3. **Play from here.** Start at any segment with a chosen set of clues and flags.
4. **Stand-ins.** Skip any segment by clicking the outcome you want.
5. **Reload while running.** Saving a data file restarts the current segment with the change.
6. **Missing-asset list.** Anything absent gets a labelled placeholder, so writing never waits for art.
7. **Graph view.** A read-only map of any graph; clicking a segment opens it in the story panel.
8. **Story panel.** An editing panel that suggests character, pose and clue names, marks errors on their line, and can jump to a given line. Godot does not let plugins do that last part in its own text editor. It is the **Story Editor** tab at the top of the Godot window, with the graph view below the text.

Anyone who prefers VS Code can use it with the engine's schemas.

## 9. Technical decisions

| Decision | Choice | Why |
|---|---|---|
| Godot version | 4.8 | Latest stable, released 10 December 2026. You have 4.7.2, and nothing here needs a feature only 4.8 has. |
| Language | Typed GDScript | Chosen when web games had to stay possible, since C# games cannot be exported to the web; that reason lapsed on 19 December 2026. C# would also add a second toolchain. |
| Text format | TOML 1.0 | Your decision, 16 December 2026. Spacing has no meaning, and Godot already lists and opens `.toml` files. |
| TOML reader | Our own, in GDScript | See below |
| Exported games | One checked, packed file instead of TOML | In the test below it loaded in 23 ms where the TOML took 634 ms. It also keeps spoilers out of plain text files. |
| Schemas | JSON Schema draft-04 | One definition per segment type drives the checks, the story panel's suggestions, and VS Code, whose TOML extension [supports that version](https://taplo.tamasfe.dev/configuration/developing-schemas.html) |
| Renderer | Compatibility | It runs on old laptops, and the rooms are small and stylised. It was also the only one that works on the web, a reason that lapsed on 19 December 2026. |
| What a game is | A Godot project with the engine as an addon, edited in Godot | Your decision, 16 December 2026. Rooms, art and audio use Godot's own import and export. |
| Licence | MIT | Your decision, 16 December 2026. It is the same as Godot's, and lets anyone use the engine in any game. |
| Dialogue addon | None | The main ones have their own file formats, which would put dialogue outside the checks |
| Existing engine | None to build on | The ones I found either do not publish their engine's source or use a licence that does not fit MIT |

**Why our own TOML reader.** The checks need the line number of every value, and errors they can show in a panel. [godot-toml](https://github.com/DarthPapalo/godot-toml) is a good ready-made reader, but it prints its errors instead of returning them, and it does not keep line numbers. Its file loader would also open `.toml` files in the Inspector instead of as text. Our prototype is 187 lines. It read every sample file exactly as Python's parser did, and took 0.63 seconds for 58,000 lines of script on your M4.

### Keeping web games possible (dropped)

**Dropped on 19 December 2026.** Web export is no longer required: it was a nice-to-have, not a hard ask. The rules below no longer bind. They stay here as a record, and as a starting point if a game ever wants a web build.

You decided on 16 December 2026 that web games are not promised but must stay possible. GDScript, the Compatibility renderer and having no native libraries cover most of that. These rules covered the rest:

- **Loading may pause the game.** Web games have no background threads by default, so a background load freezes the game until it finishes. Without threads, the engine loads one item at a time behind a loading screen.
- **Music uses ordinary players.** A crossfade fades between two normal players. Godot's interactive music streams fall back to a slower mode on the web. Nothing in gameplay may depend on audio effects, which the web's default mode does not support.
- **Every game opens on a "press any button" screen.** Browsers allow sound, mouse capture and gamepads only after the player presses something.
- **Size matters.** A web game downloads its whole main file before it starts. The data already says what each chapter needs, so the export step can later split a large game into one download per chapter.
- **It gets tested.** Each phase ends by exporting the sample case to the web and playing it in a browser. Otherwise the option would quietly stop working.

## 10. Build order

| Phase | Build | Done when |
|---|---|---|
| 0. Feel tests | Aiming at moving text in a 3D courtroom; walking a room with flat characters | Both feel right on mouse and gamepad |
| 1. Spine | Starter project, TOML reader, schemas, checks, file colouring, graph runner, state, saves, dialogue, movies, play-from-here, a stand-in for every other type | The sample case plays from the start to every ending using stand-ins |
| 2. School life | Rooms, movement, map, investigation, free time, bonds, gifts, handbook, protagonist changes, live reload, missing-asset list | A day, a discovery and an investigation play without stand-ins |
| 3. Core trial | Courtroom, camera, health and focus, skills, `debate` with every variant, the four question prompts, `reconstruct`, `vote`, graph view, story panel | A whole chapter can ship |
| 4. Other minigames | `word`, `duel`, `team_debate`, `rhythm`, `drive`, `blocks` | Each replaces its stand-in, in any order |
| 5. Release kit | Themes, translation, export, accessibility, author guide, finished sample case | Someone else makes a short game from the guide |

Phase 3 is where most of a trial becomes real. I looked at a walkthrough of one long trial in a comparable game, and 31 of its 40 segments are types from phase 3. It also has a vote in the middle and a debate after the closing summary, so a fixed trial order would not be enough.

Bonus modes and platformer sections come after phase 5.

### Numbers from phase 0

The owner called these a good base on 16 December 2026. Phase 3 starts from them. The full set is in `feel_tests/tuning.cfg`, and settings missing there use the defaults in `feel_tests/tuning.gd`. The owner has not reported on a real gamepad yet, so the stick settings are still guesses.

| Aiming | | Walking | |
|---|---|---|---|
| Slide speed | 2 m/s | Walking speed | 3.5 m/s |
| Time for an average line | 5 s | Running speed | 5.6 m/s |
| Pause between statements | 0.15 s | Field of view | 65° |
| Text size | 0.22 m | Eye height | 1.55 m |
| Camera move | 0.4 s | Reach | 2.2 m |
| Camera distance | 4.2 m | Camera move to examine | 0.45 s |
| Field of view | 42° | Dialogue speed | 45 letters/s |
| Shot travel | 0.16 s | | |
| Extra room around a phrase | 0 m | | |

### What phase 1 settled

- **Definitions are written in TOML** with JSON Schema's own keywords, in `formats/` and in each type's `segment.toml`. The engine checks against them directly, and `cli/write_schemas.gd` turns them into JSON files for VS Code.
- **A type's `rules.gd`** tells the checks and the route bot what its other files mean, so the core still names no type.
- **An exploration's clues** must be listed in `must_find` or `may_find`, and something in its world must give each one. The checks report both mistakes.
- **Saves return to the start of a segment**, not to a line within it.
- **The route bot** merges routes as planned. A trial with a million routes takes about a second.

### What phase 2 settled

- **A door's marker is where you stand on arriving**, with its arrow pointing into the room. The door itself is just behind it.
- **An investigation asks before it ends.** Once everything in `must_find` is found, the player can finish or keep looking for optional clues.
- **A room is optional.** Without its scene, a stand-in room is built with a place for everything the data names. With it, the checks report any marker that is missing.
- **Saves during walking segments** keep the room, the position and everything found.
- **`play` names a graph file** whose first setting is `graph = "name"`. The gift machine is one.
- **Free time:** talking is free. Spending time uses a slot, plays the next bond event if it is open, and otherwise adds 1 to the bond. Each person takes one gift per free time, worth 0 to 3.
- **A character's status picks their sprites.** `status.mira = "injured"` uses the `injured` set while it lasts.
- **The map is a list of rooms by `floor`**, with travel to any room already seen. A drawn map can come later.

### What phase 3 settled

- **Health lasts for the whole trial** and is full again after any loss. An unrouted loss offers "Try again".
- **Difficulty** is gentle, normal or harsh, chosen on the title screen or while paused. A setting has one value or one per difficulty. The shared ones are in `trial/settings.toml`.
- **Lanes:** lane 1 statements follow one another. Statements in other lanes, and noise, fly with the lane 1 statement before them. A `loud` one blocks lane 1 until it is hit anywhere.
- **Absorbing has its own button.** An absorbed phrase is good for one shot, and can then be taken again.
- **Lying is a switch** on any clue that has a text in `[lies]`.
- **A wrong clue costs one health.** Hitting plain words costs nothing. `hint` shows after a few mistakes.
- **Skills** come from bond rewards, or are learnt for bond points or coins. One bond point comes with each slot of free time spent on someone. `skill_points` in `game.toml` sets how much can be used at once, and it grows with each trial finished.
- **`spot` pictures are Godot scenes** whose named nodes are the places. **A `choice` option without an outcome** is a wrong answer.
- **People are chosen in the room** (the owner's request). In `person` and `vote`, the player looks around the courtroom and a marker shows who would be chosen. There is no menu over it, so every answer needs a seat, which the checks confirm. Outside a trial, portraits are shown instead.
- **Seats** are markers called `seat_1`, `seat_2` and so on. At the owner's request, two statuses put a framed grey picture there instead: `status.x = "dead"` has a red cross, and `status.x = "unknown"`, for someone whose fate is not settled, has a question mark. Both can be chosen like anyone else, and neither is met in rooms. `[mark]` in `styles.toml` replaces the cross or question mark for the whole game, and `[picture]` in a character's file replaces that character's whole picture. Each takes `dead` and `unknown`.
- **Dialogue in a trial** plays in the courtroom. `camera` names a move for one line; without it the camera picks its own.

The closing comic has a file of its own:

```toml
reconstruct = "the_night"
hint = "Think about what each thing was used for."

[piece.hairpin]                               # the tray; a piece no panel needs is a decoy
name = "Hairpin"

[[page]]
panels = [
	{ text = "Cass jammed the gears.", hint = "What stopped the clock?", gap = "hairpin" },
	{ text = "And everyone waited for a chime." },
]
```

### What phase 4 settled

All six minigames work without art or music, and each has its settings per difficulty in its `segment.toml`.

- **`word`:** letters drift through the courtroom in rows, and the player shoots the next one. Part of the word is given on easier settings. Several answers can be open at once. `decoys` replaces the letters that are mixed in.
- **`duel`:** phrases grow as they come closer, and a sweep with the button held cuts them. Long ones take two cuts, and any that arrive cost health. Without the `free_aim` setting, one sweep can only be so long. Afterwards, `final` is answered with a clue. A phrase can be a table with `text`, `hits`, `style` and `motion`.
- **`team_debate`:** each `[[clash]]` is something the other side says, and who on the player's side answers it. The player looks round the room, as in `person`, and the marker shows the marked words of what each can still say.
- **`rhythm`** (the owner's design): four buttons, and beats that are tapped, held or mashed. Each one hit wears down the opponent's health. There are usually three stages, each faster, and a stage repeats until its share of that health is gone. Enough hits in a row make fever ready, when any button counts for a few seconds. At the end, four pieces of a clue are dealt to the four buttons and pressed in the right order. If that fails, or takes too long, the opponent recovers some health and the last stage has to be won again. Without a `song`, the engine beats time.
- **`drive`:** letters on the road fill in the question, then there is a gate for each answer. `decoys` are the wrong ones. Two to four in all.
- **`blocks`:** clearing a group of two or more turns the blocks beside it into the next kind. A single block can be broken, which costs time, so a board can always be finished. `picture` is what is underneath, and `found` is its caption.

```toml
team_debate = "wind_the_clock"
question = "Should the clock be wound again?"
ours = ["wren", "mira"]

[[clash]]
jonas.think = "It's [a]bad luck[/a] to start it again."
answer.mira = "[a]Luck[/a] didn't stop it. A hairpin did."
```

```toml
rhythm = "eight_strokes"
opponent = "jonas"

[[stage]]                                     # usually three, each faster
tempo = 96                                    # beats per minute
song = "audio/stage_1.ogg"                    # optional
offset = 0.0                                  # seconds into the song at which the first bar begins
bars = ["l . r .", "d - - .", "* - - -"]      # each lasts four beats, however many places it has
phrases = ["One for the ferry.", "Two for the stair.", "Three for the ferns."]

[final]
text = "So what was never where it should have been?"
pieces = ["the only", "spare key", "to the", "library"]    # in the right order; the engine mixes them up
clue = "library_key"                          # optional: the clue they make, which the player must have
```

In a bar, `l`, `d`, `u` and `r` are the left, down, up and right buttons, `-` holds what came before it, `*` mashes, and `.` rests.

### What phase 5 settled

- **Translation** uses gettext files, `translations/<language>.po` in the game folder. The schemas already mark every text a player sees (`x-text`, and `x-key-text` for answers that are keys), so one walk over them collects the texts and puts translations in their place. No segment type has to know about it. The same words said by two people are two entries.
- **A reworded line** keeps its old translation, marked for checking, and shows the original until then. The checks report a translation that loses a mark.
- **Language is chosen from the title screen only**, because the whole story is read again in the new language.
- **`theme.toml`** sets colours, fonts, shapes and the title screen. `styles.toml` stays for what people say in trials. `[screens]` still replaces whole screens.
- **Player aids are changes to settings**, as planned, in `ui/options.gd`. Three could not be: clocks that do not run, mistakes that cannot end a trial, and skipping.
- **Skipping** is offered in the pause menu and after a loss, once the player has switched it on. It takes the first answer in the data that they could have given, with its effects.
- **Controls** can all be changed. Two actions used at the same time swap buttons. Hints on screen use placeholders such as `{fire}`, so they name the real button.
- **Music belongs to the story, not to a segment.** It plays on until another piece is named, crossfades, and is kept in saves. Rhythm battles and videos silence it while they last. The variant for when a lie is possible is not built.
- **`background`** in a line of a scene puts a picture behind everyone.
- **Export** has presets for Windows, macOS, Linux and the web. `cli/release.gd` lists what is left to do before a release. One download per chapter on the web is not built; the whole sample case is 3 MB besides Godot itself.
- **The sample case has art and music**, drawn and composed by `tools/make_sample_art.py` and `tools/make_sample_audio.py`. Comic panels with a gap stay dark until they are right, or their picture would give the answer away.
- **The guide is tested.** `tests/release_check.gd` builds the game from its first part, word for word, and checks that both endings can be reached.

## 11. Risks

- **Debate and camera feel.** No published numbers exist for either, so they depend on trying them and tuning. That is why phase 0 comes first.
- **Branches multiply writing and art**, and code cannot fix that. Remembering a difference as a flag is cheaper than duplicating segments. I would give each trial one main line that routes can return to until you know how much you can write.
- **Long dialogue is slow to type in TOML.** Every spoken line needs braces, quotes and a comma. If that becomes a burden, a scene could hold its lines as one block of plain text instead, without changing the rest of the engine.
- **The feature list is long.** The phases are ordered so that each one leaves something usable.

## 12. Keeping the engine neutral

- **Names.** Never name a commercial game, its characters or its invented terms in code, file names, docs, sample content or commit messages. Use the names in section 2.
- **Content.** Ship only original or openly licensed art, sound and fonts. The engine is MIT, so do not copy code from GPL projects.
- **Licence notices.** MIT asks every game to include the engine's licence text, and Godot's licence asks the same. The starter project's credits screen will show both, so authors get this right without extra work. MIT is written for code, so the sample case's pictures and sound are under CC0 instead (your decision, 17 December 2026); `sample_game/LICENSE.md` lists what that covers.
- **Repositories.** The engine, these docs and the original sample case share this repository. Each game gets its own. Research about commercial games stays outside both.
- **An automatic check.** Each commit is scanned for banned terms. The list is stored as hashes, so it is not itself a reference.

A neutral engine does not give anyone permission to use someone else's characters or story. That responsibility stays with each game's author. Have the legal position checked properly before a public release.

## Testing and sources

**Tested** in Godot 4.7.2 without a display, using the code in `docs/prototype/` and some one-off tests: the TOML reader, conditions, checks, route bot, hit areas from laid-out text, loading rooms on demand, and the segment contract. A test plugin running in the real editor covered opening, colouring and saving TOML files, name suggestions, error marks, and reading marker names from room scenes. **Not tested:** how anything looks or feels on screen, schema validation, live reload, exports of any kind including web, or running on Godot 4.8. The web rules in section 9 come from Godot's documentation and source code.

- Godot: [4.8 release](https://github.com/godotengine/godot/releases), [web export limits](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html), [keeping gameplay in time with music](https://docs.godotengine.org/en/stable/tutorials/audio/sync_with_audio.html), [video formats](https://docs.godotengine.org/en/stable/tutorials/animation/playing_videos.html)
- TOML: [specification](https://toml.io/en/v1.0.0), [Taplo, the VS Code extension's engine](https://github.com/tamasfe/taplo)
