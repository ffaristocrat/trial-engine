# Author guide

How to make a mystery game with a trial in it, from an empty folder to something you can give to other people. You write text files and the engine plays them. There is no programming.

The first part builds a short, complete game. The second part is for looking things up.

- [Part 1: your first case](#part-1-your-first-case)
- [Part 2: everything you can write](#part-2-everything-you-can-write)
- [Part 3: look, sound and language](#part-3-look-sound-and-language)
- [Part 4: finishing and releasing](#part-4-finishing-and-releasing)

## Part 1: your first case

### 1. Set up

You need [Godot 4.8](https://godotengine.org/download), the standard version. From the engine's folder, this makes a new project next to it:

```bash
tools/new_game.sh ../my-game
```

Open `my-game/project.godot` in Godot and press **F5**. A tiny story plays: rain, a stranger called Sam, a torn ticket and one question.

Three places in the editor matter:

| Where | What for |
|---|---|
| **Story Editor**, a tab along the top | Writing. It suggests names, marks mistakes on their line, and draws a map of the story. |
| **Story Checks**, at the bottom | Everything that is wrong or missing, about a second after you save. Double-click to go there. |
| **F5**, or **Play from here** in Story Checks | Playing from the start, or from any part you select |

The same checks run from the command line, in the project's folder. The second command also lists every picture, sound and room that does not exist yet:

```bash
godot --headless --path . -s addons/trial_engine/cli/check.gd
```

```bash
godot --headless --path . -s addons/trial_engine/cli/check.gd -- --missing
```

Leave the game running while you write. Each time you save a file, the current part starts again with the change.

### 2. How a story is put together

Everything is in the `game` folder, in files that end in `.toml`. A line is `name = value`. Text goes in quotes, lists in `[ ]`, and anything after `#` is a note to yourself. A heading in `[brackets]` starts a new section, so settings for the whole file go above the first one.

A story is a chain of **segments**. Each has a type, such as `scene` or `debate`, and ends with an **outcome**. The outcome decides what comes next:

```toml
[segment.question]
present = "What proves it?"                   # the type, and what it needs
answers.torn_ticket = "solved"                # this answer gives the outcome "solved"
on.solved = "ends_well"                       # where "solved" leads
next = "ends_badly"                           # where everything else leads
```

You choose the names of segments and outcomes. Use small letters, digits and `_`.

The engine finds things by name, not by where they are. A file says what it is in its first line, so `scene = "opening"` makes a scene called "opening" wherever you keep it. Only `game.toml` has a fixed place.

We will now turn the starter story into a short case. Each block below is a whole file. Its first line says where it goes: replace the file if it exists, or else make it. While files are missing, Story Checks will complain. That stops once you have done step 6.

### 3. People

Robin is the player and Sam is accused. We need a third person, Ines, and Hale, who will not live long. `seat` is the number of their place in the trial.

```toml
# game/characters/robin/character.toml
character = "robin"
name = "Robin"
color = "#6a8fc0"                             # used until there are pictures
seat = 1
```

```toml
# game/characters/sam/character.toml
character = "sam"
name = "Sam"
title = "Passenger"
color = "#b5785a"
seat = 4
profile = [{ text = "Missed the last train. Says so, anyway." }]
```

```toml
# game/characters/ines/character.toml
character = "ines"
name = "Ines"
title = "Night porter"
color = "#5f9e6a"
seat = 7
profile = [{ text = "Has the keys to everything." }]
```

```toml
# game/characters/hale/character.toml
character = "hale"
name = "Mr Hale"
title = "Stationmaster"
color = "#8d8d99"
seat = 10
```

### 4. Clues and scenes

Clues are what the player collects, reads in the handbook and argues with. A card too long for the handbook's panel scrolls with the mouse wheel, the up and down keys (which move to the next clue at the end) or the right stick.

```toml
# game/clues.toml
[torn_ticket]
name = "Torn Ticket"
text = "Half a train ticket. The train it was for came in at midnight."

[empty_lamp]
name = "Empty Lamp"
text = "The only lamp on platform two. It is dry, and cold, and has not burned for days."

[missing_key]
name = "Missing Key"
text = "One hook on the office wall is empty. The label says: porter's copy."
```

In a scene, each line is a speaker, a pose and what they say. A line can also do something, such as `give` a clue. A `choice` offers branches, and an `outcome` ends the scene.

```toml
# game/scenes/opening.toml
scene = "opening"
lines = [
	{ text = "Rain on the station roof. A little after midnight." },
	{ ines.sad = "It's Mr Hale. In his office. He's dead, Robin." },
	{ sam.surprised = "I only just got here. You understand?" },
	{ robin.think = "There is a [big]ticket[/big] by their shoe." },
	{ give = "torn_ticket" },
	{ choice = ["ask", "wait"] },
]

[branch.ask]
pick = "Ask Sam about the ticket"
lines = [
	{ sam.default = "Midnight train. You can check it." },
	{ set = "asked_sam" },
]

[branch.wait]
pick = "Say nothing yet"
```

`set` remembers something under a name you make up. We will read it again at the end.

```toml
# game/scenes/lamp.toml
scene = "lamp"
lines = [
	{ robin.think = "No oil. It can't have been lit tonight." },
	{ give = "empty_lamp" },
]
```

```toml
# game/scenes/hooks.toml
scene = "hooks"
lines = [
	{ robin.surprised = "Every key is here but one." },
	{ give = "missing_key" },
]
```

```toml
# game/scenes/ines_talk.toml
scene = "ines_talk"
lines = [
	{ ines.default = "I was on platform two at eleven. I saw Sam go into the office, clear as day." },
]
```

```toml
# game/scenes/sam_talk.toml
scene = "sam_talk"
lines = [
	{ sam.sad = "At eleven I was still on a train. Who would lie about that?" },
]
```

### 5. Places to search

A **room** is a place. A **world** says who and what is in the rooms during one part of the story, so the same room can be used again later with other people in it.

```toml
# game/rooms/platform.toml
room = "platform"
name = "Platform Two"
floor = "Station"                             # rooms with the same floor share a heading on the map
scene = "platform.tscn"                       # the 3D room, which need not exist yet

[exits]
office_door = { to = "office", at = "door" }  # the door's own name, and where you arrive
```

```toml
# game/rooms/office.toml
room = "office"
name = "Stationmaster's Office"
floor = "Station"
scene = "office.tscn"

[exits]
door = { to = "platform", at = "office_door" }
```

```toml
# game/night.toml
world = "night"

[room.platform]
cast.ines = { at = "bench", talk = "ines_talk" }
spots.lamp = { name = "the lamp", scene = "lamp" }

[room.office]
cast.sam = { at = "desk", talk = "sam_talk" }
spots.hooks = { name = "the key hooks", scene = "hooks" }
```

Until you build `platform.tscn`, the engine makes a plain room with everything in it. You can finish the whole story before there is any art. [Build a room](README.md#build-a-room) says how to make a real one.

### 6. The trial

A trial is a graph of its own, with a room and health. In a **debate**, people's statements drift past, and the player fires a clue at the phrase it disproves. `[a]` and `[/a]` mark that phrase, and `weak.a` says which clues work on it.

```toml
# game/rooms/waiting_room.toml
room = "waiting_room"
name = "Waiting Room"
scene = "waiting_room.tscn"
view = "fixed"                                # nobody walks about in here
```

```toml
# game/debates/clear_as_day.toml
debate = "clear_as_day"
time_limit = 180                              # seconds
ammo = ["torn_ticket", "empty_lamp", "missing_key"]
hint = "How well could anyone see out there?"

[[statement]]
ines.default = "I was on platform two at eleven."

[[statement]]
ines.default = "[a]I saw Sam's face[/a], clear as day."
weak.a = { empty_lamp = "solved" }

[[statement]]
sam.sad = "I wasn't even in town!"
```

```toml
# game/scenes/verdict.toml
scene = "verdict"
lines = [
	{ ines.sad = "He was going to let me go. After nineteen years." },
	{ sam.smile = "You believed me.", when = "flag.asked_sam" },
	{ sam.default = "You never even asked me.", when = "not flag.asked_sam" },
]
```

```toml
# game/trial.toml
trial = "trial"
title = "The Waiting Room"
room = "waiting_room"
start = "clear_as_day"

[segment.clear_as_day]
debate = "clear_as_day"
next = "how"

[segment.how]
present = "How did they get into a locked office?"
answers.missing_key = "solved"                # any other clue is a mistake, which costs health
hint = "One hook was empty."
next = "who"

[segment.who]
person = "Who killed Mr Hale?"                # the player looks round the room and picks someone
answers.ines = "right"
answers.sam = "wrong"
on.right = "verdict"
on.wrong = "ends_wrong"

[segment.verdict]
scene = "verdict"
next = "ends_right"

[segment.ends_right]
end = "right"                                 # these are the trial's outcomes

[segment.ends_wrong]
end = "wrong"
```

Last, the campaign joins it together:

```toml
# game/campaign.toml
campaign = "main"
start = "opening"

[segment.opening]
scene = "opening"
next = "search"

[segment.search]
do.status.hale = "dead"                       # a crossed-out picture takes his seat
explore = "night"                             # the world file
rooms = ["platform", "office"]                # the first is where the player starts
must_find = ["empty_lamp", "missing_key"]     # the search can end once these are found
next = "trial"

[segment.trial]
graph = "trial"
on.right = "ends_well"
on.wrong = "ends_badly"

[segment.ends_well]
end = "the_right_name"

[segment.ends_badly]
end = "the_wrong_name"
```

Story Checks should now list no mistakes, only pictures and rooms that do not exist yet. Press **F5** and solve it.

### 7. Where to go from here

- Give `game` in `game.toml` a name of its own, and change `title`. Change the project's name too, in **Project > Project Settings > Application > Config**. Do this before anyone plays, because saves are kept under that name.
- Add pictures one at a time, from the missing list. [Pictures](#pictures) says where they go.
- Try another type of question from the table below.
- Read the sample case in the engine's `sample_game` folder. It uses nearly everything in this guide.

## Part 2: everything you can write

### Segments

Every segment needs a type and somewhere to go. Any of them can also have:

| Setting | What it does |
|---|---|
| `next` | Where to go, whatever the outcome |
| `on.<outcome>` | Where one outcome leads, before `next` is tried |
| `when` | A condition. If it does not hold, the segment is skipped and `next` is followed. |
| `do` | Effects on entering, as in `do.coins = 3` |
| `pov` | Who is played, for this segment only |
| `music` | What plays from here on; see [Sound](#sound) |

A route can be a table, with a condition and effects of its own. In a list, the first that fits is taken:

```toml
next = [
	{ to = "secret", when = "has.torn_ticket and bond.mira >= 2" },
	{ to = "usual", set = "missed_it" },
]
```

The types:

| Type | What to write | What can happen |
|---|---|---|
| `scene = "name"` | A scene file | Any `outcome` in its lines, or `done` |
| `movie = "movies/a.ogv"` | `subtitles = [{ at = 0.5, until = 3, text = "..." }]`. Video must be `.ogv`; a Godot scene also works. | `done` |
| `explore = "world"` | `rooms`, `must_find`, `may_find`; see [Searching](#searching) | `done`, or an `outcome` in the world file |
| `free_time = "world"` | `rooms`, and `slots`: how often the player can spend time with someone | `done` |
| `gift_machine = 1` | The price of a try | `done` |
| `loadout = "trial"` | Nothing else. The player picks skills. | `done` |
| `hub = [{ to = "a" }, { to = "b" }]` | Topics, each once, in any order. Each needs `next` back to the hub; see [Hubs](#hubs-votes-and-trials-that-change). | `done`, when none are left |
| `graph = "name"` | Another file of segments | Its `end` names |
| `end = "name"` | Ends this graph with that outcome | |
| `debate = "name"` | A debate file | Named per answer |
| `present = "Question?"` | `answers.<clue>` | Named per answer |
| `person = "Question?"` | `answers.<character>` | Named per answer |
| `choice = "Question?"` | `options = [{ text = "...", outcome = "solved" }, { text = "..." }]`. One without an outcome is wrong. | Named per option |
| `spot = "Question?"` | `picture`, a Godot scene whose named `Control` nodes are the places, and `answers.<node>`. Until the scene exists, the places are listed instead. | Named per answer |
| `word = "Question?"` | `answers.HAIRPIN`: the player shoots its letters | Named per answer |
| `drive = "Question?"` | `answers` and `decoys`, two to four together | Named per answer |
| `blocks = "What is under here?"` | `picture`, optional `decoys` and `found`, the success caption | `solved` |
| `duel = "name"` | A duel file | `won`, or named per answer to its last phrase |
| `team_debate = "name"` | A team debate file | `won` |
| `rhythm = "name"` | A rhythm file | `won` |
| `reconstruct = "name"` | A comic file | `done` |
| `vote = "Question?"` | `answers.<character>`, or only `otherwise` for a vote that any answer settles | Named per answer |

In questions, anything you do not list is a mistake, unless `otherwise = "outcome"` gives it somewhere to go. `present`, `person`, `choice`, `spot`, `word`, `drive` and `blocks` take a `hint`, shown after a few mistakes.

Losing offers another try. To make losing part of the story, write `on.failed = "somewhere"`.

### Driving

Move the pointer horizontally or click to steer. The quarter points and midpoint of the window align with the three pickup lanes. During decisions, point at an answer sign and keep the car in its lane until the gate. Stick and left and right controls also work. Set `relative_steering = true` for captured mouse movement. Each floating cube reveals part of the question. Pass slower cars in another lane. The lane under the car’s center when its front bumper reaches a row determines the pickup or crash. On Palm Coast the cubes slide across lanes and settle just before contact. After the last pickup the road clears for the answer gates.

Add up to four optional `checkpoints` before the final `drive` question. Each checkpoint has one correct answer and one to three distinct decoys. After a correct checkpoint, the road leaves the Strip and enters the next area before four overhead “NEXT QUESTION” signs appear. The timer pauses through the transition and the signs. Override the sign text with `drive_next`. The final gate uses the usual answer outcomes. The recap lists each solved question and its selected answer in order. Click or confirm to resume the trial.

```toml
drive = "Where was the page cut out?"
checkpoints = [
  { question = "What was buried under the dust?", correct = "A page", decoys = ["A key", "A glove"] },
  { question = "Which log did the page come from?", correct = "Winter", decoys = ["Summer", "Spring"] },
]
answers.greenhouse = "solved"
decoys = ["library", "ferry"]
```

With two checkpoints the three questions take place in the city, desert and on the coast respectively. With fewer checkpoints, the opening question spans the extra scenery as cubes are collected. With more, the road goes between the city and the desert until the last question, which is always on the coast.

Set `collection_seconds` in the drive settings to pace each question. The default is 20 seconds of cube collection, excluding the answer gates and intermission. The `letters` setting fixes the cube count for every question regardless of text length. Gentle, normal and harsh require 15, 21 and 27 respectively. Mirrored lane patterns include same-lane bursts and full-width crossings. The engine reserves more steering time for wider crossings, even if that extends a short custom duration. Scraping a rail caps speed at 68% until you steer away. Hitting traffic cuts speed to 48% for 0.46 seconds before acceleration resumes. Boosts shorten a clean run slightly. Misses and crashes extend it. The last pickup turns remaining traffic and cubes into vertical light bolts. Each answer takes place on the Neon Strip. The phase number stays with the current question until the correct gate, and a wrong gate keeps the player on the Strip.

The `drive` settings include `camera_distance` (5.7–8.5 metres, default 6.3), `road_speed` (44, 56 or 72 metres per second on gentle, normal or harsh), `letters` (cubes per question), `obstacles` (traffic probability on eligible rows) and `time_limit` (seconds across the whole drive, 0 for unlimited). The timer stops at the recap. Set `pickup_boost` to adjust the brief acceleration after each pickup (default 0.12, range 0–0.25). Both `motion_blur` and `neon_glow` range from 0 to 2 and default to 1. Set `hills` to scale the highway elevation from 0 (flat) to 1.3, with a default of 1. Reduced motion keeps the road flat, fades the bolts in place and disables blur, camera roll, changing field of view and cube movement. The car uses the UI accent color. Override `crashed`, `wrong_gate`, `drive_next`, `drive_continue` and `drive_summary` in the game’s strings.

### Letter of the Law

A `word` segment uses the current protagonist’s `insight` pose. For a full-screen illustration, place a 16∶9 image named `insight.png` in their sprite folder. Keep the subject centered. The engine lights the artwork and adds the grid, lens and moving letters. The default portrait works when the pose is absent.

Aim with the mouse or either stick and fire to spell the answer in order. Watch for the narrow sweep of light or hold the right mouse button or the slow control to expand a spotlight at the center as you spend focus. Release to close the spotlight and recharge. Binding fire to the right button disables that focus shortcut. Letters fade briefly after leaving the light. The portrait disappears at the light boundary. Reduced motion holds the letters still and keeps them readable without a sweep.

The `word` settings include `lens_radius` (maximum 380 at 1280 × 720), `wave_width` (150 pixels), `wave_period` (9 seconds), `letter_fade` (0.52 seconds, set to 0 for immediate darkness), `letter_speed`, `shown` and `time_limit`. Focus uses the common trial settings. Override `word_title`, `word_solved` and `wrong_letter` in the game’s strings file.

### Searching

List every clue that can be found in an `explore` segment, either in `must_find` or in `may_find`. Once the player has everything in `must_find`, they can end the search or go on looking. Clues in `may_find` can be missed, so nothing later may depend on having them without a `when`. Something in the world file has to give each one, usually a scene with `give`.

### Hubs, votes and trials that change

A hub comes round again after each topic, because each topic's own `next` leads back to it. When every topic that is open has been picked, the hub's own `next` is followed.

```toml
trial = "an_example"
room = "courtroom"
start = "questions"

[segment.questions]
hub = [
	{ to = "the_key" },
	{ to = "the_rain", when = "has.wet_umbrella" },    # only if it was found
]
next = "ballot"

[segment.the_key]
present = "How did they get in?"
answers.library_key = "solved"
next = "questions"                            # back to the hub

[segment.the_rain]
person = "Whose umbrella is it?"
answers.cass = "solved"
next = "questions"

[segment.ballot]
vote = "Who did it?"
answers.cass = "right"
otherwise = "wrong"                           # anyone else
on.right = "which_ending"
on.wrong = "ends_wrong"

[segment.which_ending]
scene = "verdict"
next = [
	{ to = "ends_kindly", when = "flag.helped_mira" },    # set by a choice much earlier
	{ to = "ends_coldly" },
]

[segment.ends_kindly]
end = "kindly"

[segment.ends_coldly]
end = "coldly"

[segment.ends_wrong]
end = "wrong"
```

### Graphs

A file of segments begins with what it is, then `start`. `campaign` is the first one, named in `game.toml`.

| First line | What it is |
|---|---|
| `campaign = "main"` | The whole game |
| `chapter = "ch1"` | A chapter. Give it a `number`, which conditions can read, and a `title`. |
| `trial = "ch1"` | A trial. It needs a `room`, and health is full at its start. |
| `graph = "name"` | Anything else |

Campaigns and trials are known by the name of their file, everything else by the name inside it. If two files have the same name, the nearest one is used, looking first in the folder of the file that asks.

### Effects

These work in a segment's `do`, in a route, and in any line of a scene.

| Effect | What it does |
|---|---|
| `give = "clue"`, `take = "clue"` | A clue or gift, or a list of them |
| `set = "name"` | Remembers something |
| `clear = "name"` | Forgets it again |
| `count.hours = 1` | Adds to a number the story keeps, such as a clock or a score. It starts at 0, and can go down. |
| `set_count.hours = 21` | Makes it exactly this |
| `bond.mira = 1` | How close the player and Mira are |
| `coins = 3` | Pocket money; it can be negative |
| `status.mira = "injured"` | Uses the `injured` pictures. `"dead"` and `"unknown"` take someone out of the story; see the [README](README.md#the-dead-and-the-missing). |
| `protagonist = "jonas"` | Changes who is played, from now on |
| `time = "night"` | Or `"day"` |
| `unlock = "name"` | Marks something hidden as found |

### Conditions

`when` takes `and`, `or`, `not`, `( )` and comparisons of these:

| Read | Holds when |
|---|---|
| `flag.name` | `set` has remembered it |
| `has.torn_ticket` | The player has that clue or gift |
| `bond.mira >= 2` | They are close enough |
| `count.hours >= 23` | A number the story keeps has got that far |
| `skill.steady_hands` | The player has learned that skill |
| `chapter >= 2` | The story has come that far |
| `visited.reason` | That segment, in this file, has been played |
| `time.night` | It is night |

### Scenes

```toml
scene = "an_example"
lines = [
	{ text = "Narration has no speaker." },
	{ mira.sad = "Someone, in a pose.", voice = "line_12" },
	{ background = "pictures/harbour.png", music = "quiet", text = "A picture behind everyone." },
	{ sound = "door", caption = "A door slams" },
	{ wait = 1.5 },
	{ jonas.default = "Only if they are friends.", when = "bond.jonas >= 1" },
	{ choice = ["stay", "go"] },
]

[branch.stay]
pick = "Stay a while"
lines = [{ bond.mira = 1 }]

[branch.go]
pick = "Go now"
lines = [{ outcome = "left" }]
```

One line has at most one speaker. After a branch, the scene goes on below the choice. In a trial, `camera` names a move for one line: `steady`, `left`, `right`, `low`, `high`, `tilt_left`, `tilt_right`, `close`, `wide`, `push_in` or `pull_out`.

Give every sound that matters a `caption`. Players who cannot hear it can turn captions on.

### Text marks

| Mark | What it does |
|---|---|
| `[big]`, `[small]`, `[shout]`, `[whisper]`, `[noise]` | Built-in styles, each closed with `[/big]` and so on. Debates print `noise` statements in the `noise` style. |
| `[size=1.4]`, `[color=red]`, `[font=poster]` | One change, closed with `[/size]`, `[/color]`, `[/font]` |
| `[a]...[/a]` | In debates, a phrase that can be hit. Any short name that is not a style. |
| `[[` | A plain `[` |

### Debates

Each `[[statement]]` is one speaker, or `noise`, which has to be shot away. What a marked phrase does:

```toml
debate = "an_example"
lanes = 2                                     # opt in to overlapping speech
time_limit = 240
ammo = ["chime_log", "library_key"]           # clues the player can fire, if they have them

[lies]
chime_log = "The log shows a chime at nine"   # what this clue says if the player lies with it

[[statement]]
mira.default = "[a]I heard it chime[/a]."
weak.a = { chime_log = "solved" }             # this clue proves it wrong

[[statement]]
cass.smug = "[a]Nobody else heard it[/a]."
weak.a = { lie.chime_log = "covered_for_her" }    # only the lie works here

[[statement]]
jonas.think = "It was [a]jammed with something[/a]."
absorb.a = "jammed"                           # the player can take the phrase, and fire it once

[[statement]]
cass.angry = "So [a]someone stopped it on purpose[/a]?"
support.a = { jammed = "agreed" }             # for agreeing instead
lane = 2                                      # spoken over the statement before it
loud = true                                   # has to be hit before lane 1 can be

[[statement]]
noise = "Oh, please!"
hits = 2

[[statement]]
cass.smug = "[b]Ask anyone[/b]."
bonus.b = 1                                   # coins
```

The statements come round again until the player answers one, and the first right answer ends the debate with its outcome. So if several phrases can be answered, the player chooses a route by choosing which. Every outcome needs somewhere to go, in `on` or with `next`. A statement can also have `when`, `camera`, `voice`, `time` (how many seconds it stays), `style` and `motion`; see [Trial text](#trial-text).

Normal debates play one voice at a time. With `lanes` omitted or set to 1, extra lane tags start separate turns and `loud` has no effect. Noise still overlaps its speaker. To stage an interruption, set `lanes = 2` above the first table and put `lane = 2` on the interrupting statement. A lane above the declared count starts a separate turn.

Optional settings above the first table control the presentation.

```toml
camera_cycle = ["tilt_right", "left", "low", "tilt_left", "right"]
target_scale = 1.16       # marked type multiplier, 0.5 to 2
beat_gap = 0.15           # seconds between turns, 0 to 5
show_controls = false      # bottom control hints
backlight = true          # illuminated panels behind the seats
portrait = "counter"      # optional bust pose from each character's sprite folder
```

An individual statement can override the camera with `camera` and the bust with `portrait`. Omit the bust setting for ordinary poses, or use `portrait = ""` to return to them for one line. A missing bust falls back to the speaking pose. Use `backlight = false` to leave a custom room untouched.

### Crossfire

Set `crossfire = true` in a debate file to split the screen into three panels. Use the usual `debate` segment and outcome routes. See `chapters/ch1/debates/jonas_objects.toml` in the sample. Choose Mira in the culprit question to play it.

```toml
debate = "three_accounts"
crossfire = true
round_time = 6
ammo = ["library_key"]

[[statement]]
wren.think = "[a]Nobody else could get in[/a]."
weak.a = { library_key = "solved" }

[[statement]]
cass.smug = "Listen to me!"
lane = 2
loud = true
hits = 2

[[statement]]
mira.sad = "I left at eight."
lane = 3
```

Each speaker can supply transparent busts in their own `character.toml`. Keep the eyes at a similar height across the set. Files resolve relative to that character.

```toml
[crossfire]
speaking = "art/default/crossfire_speaking.png"
shouting = "art/default/counter.png"
blocked = "art/default/crossfire_blocked.png"
flinch = "art/default/crossfire_flinch.png"
stunned = "art/default/crossfire_stunned.png"
```

The speaking and shouting slots replace the debate's default portrait. A statement's explicit `portrait` takes priority for that line. Blocked speakers return to speaking when the chains break. A partial hit briefly shows the flinch. The last hit or a successful challenge shows the stunned expression. Omit any slot to retain the line's base portrait.

Lane 1 starts a round on the left. Add up to one speaker each in lane 2 (upper right) and lane 3 (lower right). The next lane 1 starts the next round. Voices start together. Aim at a panel to hear it more clearly and hold focus to quiet the others further. The shared window lasts at least `round_time` seconds (default 5) and extends for longer lines. Fast-forward advances all three together.

Use an unmarked `loud` statement in lane 2 or 3 instead of a noise row. Hit its words the indicated number of times to silence it for this round. A live interruption blocks all marked phrases, including absorption. Chains cover the other occupied panels until the last interruption is silenced. Reduced motion removes the chains instantly. Missing the window resets interruptions on the next loop. The usual portrait, style and motion options apply. Short lines and small movements work best inside the panels. A shouting panel expands over 0.36 seconds. The other speakers regain their space when the interruption ends. Reduced motion switches framing instantly and disables portrait movement.

### Duels, team debates, rhythm and comics

The sword pivots at screen center. Aim with the mouse, either stick, or the left and right arrows. Press fire when the dotted guide meets the ring and turns green. Each press makes one cut, with 0.24 seconds to recover. An ×2 mark requires two cuts. Letting a phrase through costs health.

For the final blow, select evidence with the wheel, Q/E or the shoulder buttons, then cut the marked gold text. A wrong clue costs health only on a connected slash. The duel setting `angle_window` controls the allowed error on either side in degrees (12 gentle, 8 normal, 5 harsh). Aim help or `free_aim` widens the window to 18 degrees.

Duels use the opponent’s right-facing and player’s left-facing scrum portraits, switching to the speaking pose during an attack. Missing poses fall back to the idle profile or the default portrait. For a single custom image on either side, set `challenger` or `defender` in the duel file. Use transparent busts with the face near the upper third. The divider tracks cuts and misses without changing the outcome rules.

```toml
duel = "an_example"
opponent = "cass"
backdrop = "pictures/belfry.png"              # optional, behind both portraits
# challenger = "pictures/rival.png"           # optional, facing right
# defender = "pictures/hero.png"              # optional, facing left
ammo = ["library_key"]
rounds = [
	["You weren't there.", "Why would you lie?"],    # phrases to cut down, round by round
	[{ text = "Face it.", voice = "face_it" }],      # a phrase can be a table, to give it a voice
]

[final]
text = "[a]Nobody else could have got in[/a]!"
voice = "last_word"
answers.library_key = "won"
```

```toml
team_debate = "an_example"
lanes = 2                                     # opt in to overlapping speech
question = "Should the clock be wound again?"
ours = ["wren", "mira"]                       # the player's side

[[clash]]
jonas.think = "It's [a]bad luck[/a]."         # what the other side says
answer.mira = "[a]Luck[/a] didn't stop it."   # who can answer, and how
voice = "bad_luck"                            # voices, if you have them
answer_voice.mira = "luck_didnt"
```

A duel can leave `[final]` out. It is then won by cutting down every phrase, and needs no clue.

In a team debate, somebody can be on the player's side only some of the time, and a clash can depend on the story. A clash whose `when` fails is left out. So is one spoken by somebody who is on the player's side today, and one that nobody on it can answer.

```toml
ours = ["wren", { who = "jonas", when = "flag.jonas_came_round" }]

[[clash]]
when = "not flag.jonas_came_round"
jonas.think = "It's [a]bad luck[/a]."
answer.wren = "[a]Luck[/a] didn't stop it."
```

In a trial the default scrum stages the two teams across an aisle. Each character can provide six optional images in their own `character.toml`. Left and right describe the direction the character looks. The player's team faces left.

```toml
[scrum]
left = "art/default/scrum_left.png"
left_speaking = "art/default/scrum_left_speaking.png"
right = "art/default/scrum_right.png"
right_speaking = "art/default/scrum_right_speaking.png"
dead = "art/default/dead.png"
counter = "art/default/counter.png"
```

Use matching transparent waist-up profiles for resting and speaking. Everyone is drawn to one scale, so a taller `height` stands taller. Set `shows` under `[scrum]` to how much of someone their pictures show, head down, measured against their regular portrait: 0.55 for waist-up, the default, and 1 for all of them, such as a whole robot. A picture cut at the waist shows less than one cut at the hips, and a wrong `shows` draws that person too large or too small. If the pictures facing each way were drawn at different sizes, give one for each: `shows = { left = 0.52, right = 0.44 }`. A regular portrait counts as all of them. A picture that stops above the bench sits lower, so its edge stays hidden. A missing direction mirrors the other profile for that pose. Supply both directions for asymmetric outfits or lettering. Without explicit paths, the engine looks for the corresponding `scrum_left`, `scrum_right`, `scrum_left_speaking` and `scrum_right_speaking` poses, first in the set for the character's status and then in the sets it falls back to, so an `injured` set with only a full figure keeps the regular profiles. Existing `scrum.png` and regular character portraits still work.

The death image is a finished memorial card. Without it, the game uses the courtroom's marked picture. In Unison! uses a square front-facing headshot with the eyes near the center, falling back to the speaking portrait. Allies enter in roster order with the player saved for the central strip.

Hold Shift or L3 (remappable as `trial_hurry`) to fast-forward at 3×. Split Decision speeds up the question and spoken lines and returns to normal speed for selection. Nonstop speeds up testimony and camera moves. The countdown stays at normal speed during fast-forward and focus takes priority.

The health and focus colors identify the two sides. Override `team_vs` and `team_counter` in strings.toml to change the center badge and victory line. Set `scrum = false` above the first `[[clash]]` to use the courtroom camera instead. Outside a trial, selection still uses portrait buttons.

While the player looks for who can answer, they see only the marked words of each answer, so every answer needs some.

```toml
rhythm = "an_example"
opponent = "jonas"
attack = "pictures/clockwork.png"             # optional left-facing full-body illustration
rebuttal = "pictures/rebuttal.png"           # optional square protagonist portrait

[[stage]]                                     # usually three, each faster
backdrop = "pictures/gears.png"                # optional wall artwork for this stretch
tempo = 96                                    # beats per minute
song = "audio/stage_1.ogg"                    # optional; without it the engine beats time
offset = 0.0                                  # seconds into the song at which the first bar begins
bars = ["l . r .", "d - - .", "* - - -"]      # four beats each, however many places
phrases = ["One for the ferry.", "Two for the stair.", "Three for the ferns."]

[final]
text = "So what was never where it should have been?"
pieces = ["the only", "spare key", "to the", "library"]    # always four, in the right order
clue = "library_key"                          # optional
```

Rhythm battles take place in a continuous 3D hallway. Each stage can supply a `backdrop` illustration for the framed wall panels. Keep important details near the center since the panels crop to a square. Without artwork the walls use colored lights. Successful beats move the camera down the corridor. The last stage starts at the clock and stays there through the final answer and retries. A single-stage song starts there too. Less movement cuts directly between positions and keeps the opponent still.

Each bar distributes its phrase across the upcoming targets in reading order. Tap as the ring closes. The final round puts the four answer pieces around the opponent. The optional `attack` image moves across the screen throughout the entire battle, including the count-in and final question. The `rebuttal` portrait appears beside the player meters and in the winning cut-in. Both images should have transparent backgrounds.

Without `attack`, the engine uses the opponent’s `rhythm` pose or default portrait. For older charts with only a `performer` sheet, it uses the top-left pose throughout.

In a bar, `l`, `d`, `u` and `r` are the left, bottom, top and right buttons. `-` keeps holding, `*` mashes and `.` rests.

```toml
reconstruct = "an_example"
hint = "Think about what each thing was used for."

[piece.hairpin]                               # a piece that no panel needs is a decoy
name = "Jamming the gears"

[[page]]
panels = [
	{ text = "Cass jammed the gears.", hint = "What stopped the clock?", gap = "hairpin", image = "pictures/gears.png" },
	{ text = "And everyone waited for a chime." },
]
```

Give each missing scene a unique gap ID and a landscape panel image. The tray, drag preview, filled gap and recap use the same illustration. A piece's own optional `image` supplies art for a decoy or a gap without panel art. A piece with neither image uses its name.

Drag a panel into a gap or click the panel and then the gap. Right-click cancels a selection. Each correct placement locks immediately and reveals the caption. A wrong placement costs one health and returns the panel to the tray. Browse with the page thumbnails, the wheel outside the tray, Q/E or the shoulder buttons. Completing a page automatically turns to the next unfinished page.

#### Laid-out pages

A page with a `layout` is a wordless comic page: black, with its panels cut to the layout's shapes and a soft gutter between them. Its panels have no caption. Each says what its picture `shows`, which stands in for the picture until there is an `image`, and the hint of the gap the player is on appears under the page. What is said in the retelling is written in `told`:

```toml
[[page]]
act = "Act 1 · The key"                       # shown under the retelling from this page on
layout = "columns_2_1_2"
mirrored = true                               # the layout flipped left to right
panels = [
	{ shows = "The gallery at night. One case is lit.", shot = "wide, from above" },
	{ shows = "A gloved hand turns a key.", sound = "KLIK", hint = "What opened it?", gap = "key" },
	{ shows = "The case stands open, and empty." },
	{ shows = "A clock: 01:13." },
	{ shows = "Wet footprints lead away down the hall." },
]
told = [
	{ who = "mira", text = "A little after one, somebody opened a case that was never locked.", upto = 3 },
	{ who = "mira", text = "The clock had it at 01:13.", upto = 5 },
	{ who = "cass", text = "one thirteen. i checked", upto = 5, when = "flag.cass_leads" },
]
```

| Layout | Panels, in reading order |
| --- | --- |
| `columns_2_1_2` | 5: two on the left, one tall in the middle, two on the right |
| `slant_2_2_2` | 6: three columns of two, with slanted gutters |
| `pair_strip_tall` | 4: two on top, a wide strip under them, one tall on the right |
| `hero_stack` | 4: one over the left half, two small at the top right, one wide below them |
| `sliver_beat` | 6: two on the left, a tall slanted one, a sliver, two on the right |
| `shatter` | 5: no straight gutters |
| `wide_and_multiples` | 6: one wide, three small ones under it, two on the right |
| `map_cut_ins` | 5: one that fills the page, and four slanted insets on top of it |

`mirrored` flips a layout, and its panels are still listed in reading order: the left block from top to bottom, then the next. Give the comic `reading = "rtl"`, above its pieces, to have it read like manga: every layout is shown as its mirror image, so a page starts at its top right panel and its blocks are read from right to left, and the retelling lays the pages out from right to left too. Panels are still listed in reading order. For a layout of your own, give the page `shapes` in place of `layout`: one list of `[x, y]` corners a panel, from `[0, 0]` at the top left of the page to `[1, 1]`. Panels share edges, and the page draws the gutters. A panel picture is cropped to cover its shape, so keep faces and hands away from its edges.

Each `told` line is said over the panels after the last line's, up to panel `upto` (counting from 1). Those panels are lit while it is said, and the ones the telling hasn't reached stay dark. `who` puts the speaker's name over the words. A line with a `when` is said only while that holds, so two tellers can share a page. Leave `told` out and each panel's `text` is read out in turn, as on a page without a layout. `shot` and `sound` are for whoever draws the panel, and a stand-in shows the sound. A panel's picture is drawn without its sound effect.

The `reconstruct` settings are `time_limit` in seconds for the entire puzzle (540 gentle, 420 normal, 300 harsh, 0 unlimited) and `panel_time` for each recap image (3.2 seconds by default). The recap pans and zooms across the completed pages in story order, with the words fixed below the artwork. A `told` line stays up for at least `panel_time`, and longer if it takes longer to read. The camera movement is included. Reduced motion keeps the entire page in view and highlights the current panel. Click or press confirm to advance.

### Rooms and worlds

A room file can have `exits`, `spots` that are always there, and `variants`: names for parts of the 3D scene to show or hide. A world picks one with `variant`.

A person (`cast`) or thing (`spots`) can have:

| Setting | What it does |
|---|---|
| `at`, `pose` | For people: which marker to stand at, and how |
| `talk` | For people: the scene that plays |
| `scene` | For things: the scene that plays |
| `name` | What the prompt calls it |
| `when` | Only there while this holds |
| `knock = { coins = 1 }` | Gives something once |
| `collect = true` | A hidden token |
| `play = "name"` | Plays a `graph` file, then comes back here |
| `outcome = "name"` | Ends the search or free time with this outcome |

`enter = { scene = "name" }` on a room plays a scene the first time the player walks in.

### Characters, gifts and skills

```toml
character = "mira"
name = "Mira Voss"
title = "Archivist"
color = "#b8607a"
seat = 4
height = 1.62                                 # metres, head to toe; 1.7 if left out
profile = [
	{ text = "Keeps the school's logbooks." },
	{ text = "Sleeps badly.", when = "bond.mira >= 2" },
]

[sprites]
default = "art/default"                       # a folder with one picture per pose
injured = { dir = "art/injured", fallback = "default" }

[gifts]
loves = ["ships_log"]
likes = ["tag.book"]                          # any gift with this tag
dislikes = ["tag.noisy"]

[bond]
reward = { skill = "steady_hands" }           # after the last event

[[bond.event]]                                # one each time they spend time together, in order
id = "quiet_please"
scene = "bond_1"

[[bond.event]]
id = "lost_page"
scene = "bond_2"
when = "chapter >= 2"
```

`gifts.toml` lists gifts by name, each with `name`, `text`, `image`, `tags`, and `machine = true` if the gift machine can give it. `skills.toml` lists skills:

```toml
[steady_hands]
name = "Steady Hands"
text = "Less sway."
cost = 4                                      # skill points it takes up
price = { bond_points = 2 }                   # to learn it; leave this out if it is only a reward
change.debate.aim_sway = { times = 0.6 }      # a setting in a type's segment.toml
change.trial.health = { add = 1 }             # or one that the whole trial shares
```

A type's settings are in `addons/trial_engine/segments/<type>/segment.toml`, and the shared ones in `addons/trial_engine/trial/settings.toml`.

`game.toml` can say what carries over when the protagonist changes, and how many skill points there are:

```toml
[progress]
shared = ["clues", "gifts", "coins"]
per_protagonist = ["bonds", "skills", "level"]
skill_points = { start = 6, per_trial = 2 }
```

## Part 3: look, sound and language

### Pictures

| What | Where |
|---|---|
| People | `characters/<name>/art/default/<pose>.png`, next to their file. Standing, whole body, transparent background, about twice as tall as wide. All poses the same size. |
| Clues and gifts | Anywhere; name it with `image` |
| Behind dialogue | Anywhere; name it with `background` in a line |
| 3D rooms | Next to the room's `.toml` file |

PNG, WebP, SVG and JPG all work. Paths start from the `game` folder.

If a pose has no picture, the one called `default` is used.

### Menus and boxes

Make `theme.toml` in the `game` folder. Everything in it is optional. Without it the engine has a look of its own, like spot-colour print: flat inks on near-black, square corners, thin rules, one 7-degree slant for tabs, strips and cut-ins, and halftone dots instead of gradients. The values below are that look.

```toml
# game/theme.toml
[color]
back = "#0f0d16"                              # behind menus
accent = "#ffd23f"                            # titles, names, the clock, whatever is chosen
text = "#f6f0e4"
dim = "#938da3"                               # small print, spent phrases
panel = "#0f0d16eb"                           # behind text; the last two digits are how solid it is
button = "#211d2c"
button_text = "#f6f0e4"
outline = "#0f0d16"
health = "#ff2a7f"                            # health, the other side, GUILTY
focus = "#2fd5ec"                             # the focus bar, truth

[shape]
corner = 0
border = 2                                    # a line of `text` round panels, of `outline` round buttons

[interface]                                   # defaults shown
graphics = true                               # halftone, crop marks, tabs, stamps and button markers
motion = true                                 # player calm mode takes priority
response_ms = 160                             # 40–500, selection and reveal timing
button_height = 48                            # 36–72, minimum before wrapping
button_size = 20                              # 14–32, before player text scaling
title_size = 56                               # 24–96, for the title screen text
dialogue_fov = 17                             # 8–42 degrees, larger gives a wider courtroom shot
pick_fov = 42                                 # 8–42 degrees, the lens for choosing a person or voting
aim_distance = 4.2                            # 1–8 metres from the camera to whoever speaks in debates and duels

[title]
side = "left"                                 # where the menu goes: left, centre or right
```

With no artwork the default menu sits on the left. A picture defaults to a centred menu. Set `graphics = false` to leave the artwork unobstructed by the halftone and side panel.

A speaker's name sits on a tab in their own `color` from `character.toml`, with ink or paper type, whichever reads better. Clues not yet looked at in the handbook are stamped NEW, and the vote stamps GUILTY on its result; the words are `new` and `guilty` in `strings.toml`.

The diagonal shutter opens on segment changes and never takes input. Turning off `motion` or choosing less movement skips it and the block particles. The player's less movement setting also cuts directly between dialogue speakers. The dialogue lens only applies in courtroom conversations. The camera tilts so the top of the shot sits just above the speaker's head, so a smaller lens frames their head and shoulders: about 12 degrees leaves the dialogue box under their chest. Use `camera = "wide"` on a line for a room view. Aiming uses its own lens, from `aim_distance` metres away: about 1.5 frames the speaker from the waist up, and statements stay the same size however close it is. Choosing a person and voting use `pick_fov`: a smaller lens makes the person in front larger, and shows less of their neighbours.

The trial minigames open with a title over the paused playfield, on a band in the minigame's own ink. Click or confirm to shorten a transition. Successful answers bring in the protagonist’s team `counter` portrait, falling back to their default pose. Debates use the relevant agreement, rebuttal or lie text in the cut-in. Its band is orange for a rebuttal (`target_color`), cyan for agreement (`support_color`), magenta for a lie (the `noise` style) and yellow (`accent`) for any other solution. Rhythm shows the assembled clue below it. Split Decision keeps its group finale. Frame by Felony celebrates before the comic replay, and driving celebrates when the player confirms the summary. Failures skip the celebration.

Set `transitions = false` under `[interface]` in `theme.toml` to disable both cards independently of the shutter. Turning off graphics or motion or choosing less movement also skips them. The start strip is hidden by default. Enable it with `game_start = "{cue}"` in `strings.toml`. You can include `{game}` for the title or use an empty string to hide the strip. A custom `game_got_it` or title font replaces the hand lettering. Supply `audio/game_start.ogg` and `audio/game_solve.ogg` to replace the built-in sounds.

Override each title and cue in the game's `strings.toml`. Set artwork paths under `[minigame_logos]` in `theme.toml`, relative to the game directory. For instance, pair `drive_title = "The Long Way Home"` and `drive_cue = "Follow the trail"` with `drive = "pictures/road_logo.png"`. Use transparent 3:1 art. A translated asset such as `road_logo.fr.png` takes precedence in that language. A changed title without an override, a missing file or an explicit empty path uses animated text.

| Default | Title key | Cue key | Logo key |
| --- | --- | --- | --- |
| Witness Blitz | debate_title | debate_cue | debate |
| Crossfire | crossfire_title | crossfire_cue | crossfire |
| Sharp Retort | duel_title | duel_cue | duel |
| Split Decision | team_debate_title | team_debate_cue | team_debate |
| Block & Dagger | blocks_title | blocks_cue | blocks |
| Highway Hypothesis | drive_title | drive_cue | drive |
| Letter of the Law | word_title | word_cue | word |
| Beat the Rap | rhythm_title | rhythm_cue | rhythm |
| Frame by Felony | comic_title | reconstruct_cue | reconstruct |


The driving sunset takes its colors from `accent`, `health` and `back`. The roadside lighting also uses `focus`. Set `graphics = false` for the simpler road, pads, and tiles.

Block & Dagger starts with 22 columns, 11 rows and three colors. Set `columns` and `rows` on the segment to resize it. The `picture` is the correct answer. Add up to three other image paths in `decoys`. Use transparent PNGs or atlas regions for irregular objects. A tile counts if it overlaps a pixel above 10% opacity. Clear those tiles, then click the object or confirm on one of its tiles. Empty margins and holes can stay covered. A wrong choice costs health. Selecting the correct picture solves the puzzle even with other tiles remaining. For an example, see `sample_game/chapters/ch2_quiet/mock_trial.toml`.

Under `[title]` you can also name a `picture`, a `logo` that replaces the game's name, and `music`. Under `[font]`, `main` and `title` name font files, and `others` is a list to try for letters the main font lacks. `base` names a Godot theme, for anything else.

Check that text stands out from `panel` and `button`. A contrast of 4.5 to 1 or more is the usual advice, and free websites can measure it.

`strings.toml` replaces the engine's own words. `addons/trial_engine/ui/strings.toml` lists them all. Give each of your endings a title here as well, which players see on the title screen:

```toml
# game/strings.toml
new_game = "Board the train"
the_right_name = "The Right Name"
the_wrong_name = "The Wrong Name"
```

To replace a whole screen with a Godot scene of your own, name it under `[screens]` in `game.toml`.

### Trial text

`styles.toml` changes how statements look and move. A debate, a character or a single statement can change them again with `style` and `motion`, as a name or a table.

```toml
# game/styles.toml
[style.default]
color = "#f6f0e4"
target_color = "#ff8a1f"                      # phrases to disprove
support_color = "#2fd5ec"                     # phrases to agree with
outline = "#0f0d16"
drop = "#0f0d16"                              # a hard shadow under each word; "none" for none

[style.shout]                                 # your own, or a new version of a built-in one
size = 1.5

[motion.default]
use = "slide"                                 # slide dash zoom spring spin drop rush still
angle = 6
speed = 2.0

[timing]
average_line = 5.0                            # seconds that an average line stays
average_syllables = 15
```

### Sound

Put files in `audio/`, as `.ogg`, `.wav` or `.mp3`, and name them without the folder or ending.

- **Music:** `music = "name"` on a segment or in a line. It plays on, and starts again at its end, until something else is named. `music = ""` is silence.
- **Sounds:** `sound = "name"` in a line.
- **Voices:** `voice = "name"` in a line plays `characters/<speaker>/voice/<name>`. Debate statements, duel phrases and a duel's `[final]` can have one too (said by the duel's opponent), and so can a team debate's clash, with `answer_voice.<who>` for each answer. A voiced line stays as long as it takes to say: in a scene that reads by itself, it moves on half a second after; a debate statement, duel phrase or team debate line stays on screen until it has been said, unless the statement gives its own `time`. With voices turned off, text keeps its own timing.
- **Stand-in voices:** on a Mac, this makes a file with the system's speech for every line that names a voice and has none yet. Each character gets a voice of their own, and poses such as `angry` or `sad` speak faster or slower. Name a character's voice with `name=Voice` (`say -v '?'` lists them), and add `--again` to make every file again. Then run `godot --headless --path . --import`.

```bash
godot --headless --path . -s addons/trial_engine/cli/voice_placeholders.gd -- wren=Samantha cass=Karen
```

- **Trial sounds:** the engine makes its own until `audio/` has `fire`, `hit`, `block`, `mistake`, `absorb`, `pick`, `win`, `beat` or `bar`.

### Other languages

1. Say what language you write in: `language = "en"` in `game.toml`.
2. Make or update a language's file. `fr` is French; use the [two-letter code](https://en.wikipedia.org/wiki/List_of_ISO_639_language_codes).

```bash
godot --headless --path . -s addons/trial_engine/cli/translate.gd -- fr
```

3. Give `game/translations/fr.po` to the translator. Programs such as [Poedit](https://poedit.net) open it. Each text says who speaks it and where it is. The file also has the engine's own words, about 190 of them, marked `screen:`. They are for buttons, options and messages.
4. Once anything is in there, the options offer the language. A player whose computer is set to it gets it from the start.

Marks such as `[a]` must stay in the translation, around the words that mean the same. Story Checks reports any that went missing. The translation of `language_name` is what the language calls itself.

After you change the story, run the same command again, or choose **Project > Tools > Update Story Translations**. Finished lines are kept. A line you reworded keeps its old translation but is marked "fuzzy", and the original is shown until somebody has checked it.

For a picture, sound or scene with words in it, put a second one beside it with the language before its ending: `sign.png` and `sign.fr.png`. This works for any file you name with its ending, but not for poses, music, sounds or voices.

## Part 4: finishing and releasing

### What players can change

You get these without doing anything. Players find them under **Options**.

| | |
|---|---|
| Reading | Text size and speed, text that moves on by itself, less movement, sound captions, language |
| Help with playing | Longer or no time limits, slower action, easier aiming, holding instead of mashing, mistakes that cannot end a trial, a button that skips any part that can be lost |
| Sound and picture | Volumes, look speed, inverted look, full screen, sound timing |
| Controls | Every button, for keyboard, mouse and gamepad |

What is left to you: captions for sounds that matter, subtitles in movies, and not letting a puzzle depend on colour alone.

A skipped part ends with the first answer you listed that the player could have given, so put the right one first.

### Credits

`credits.toml` fills the credits screen. The engine adds its own licence and Godot's, which you have to show.

```toml
# game/credits.toml
[[section]]
title = "Story"
lines = ["Your name"]

[[section]]
title = "Music"
lines = ["Somebody else"]
```

Only use pictures, sounds and fonts that you made or are allowed to share, and write down where each came from.

### Is it ready?

```bash
godot --headless --path . -s addons/trial_engine/cli/release.gd
```

This lists what is left to do. Only mistakes stop a game from working. You can release with the rest open if you mean to: people without a picture are drawn as plain shapes, and untranslated lines are shown in the original language. The command ends with an error as long as anything is left, so that an automatic build can notice.

Then play it from start to end yourself, and have somebody else do it while you watch and say nothing.

### Export

1. In Godot, open **Editor > Manage Export Templates** and download them once.
2. Open **Project > Export**. Windows, macOS, Linux and Web are set up already.
3. Choose one and press **Export Project**. Turn **Export With Debug** off.

The story goes into one packed file, so it starts quickly and has no spoilers lying around in text files.

- **Windows and Linux:** one file to share.
- **macOS:** put your own name in **Bundle Identifier**. Without a paid Apple developer account, players have to allow the game in System Settings > Privacy & Security the first time.
- **Web:** upload everything in `build/web`, with `index.html` as the page. To try it on your own computer, a browser needs it served, not opened as a file:

```bash
python3 -m http.server 8060 --directory build/web
```

### When something is wrong

| What you see | What to do |
|---|---|
| "This story has mistakes" at the start | Each line names a file and a line in it. A file that cannot be read at all, often because of a missing comma or quote, is reported alone until you mend it. |
| "nothing handles it" | That segment can end in a way you gave no route. Add `on.<outcome>` or `next`. |
| "can never be reached" | No route leads there, or its condition can never hold. |
| "is not a setting for" | Often a setting for the whole file that is below the first `[section]`. Move it up. |
| A person is a plain coloured shape | Their picture is missing. Story Checks says where it should be. |
| Saves from an old version misbehave | Progress is kept at the start of each part. If you rename a segment, saves in it go back to the start of that file. |
