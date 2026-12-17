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

Clues are what the player collects, reads in the handbook and argues with.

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
| `blocks = "What is under here?"` | `picture`, and `found`, its caption | `solved` |
| `duel = "name"` | A duel file | `won` |
| `team_debate = "name"` | A team debate file | `won` |
| `rhythm = "name"` | A rhythm file | `won` |
| `reconstruct = "name"` | A comic file | `done` |
| `vote = "Question?"` | `answers.<character>` | Named per answer |

In questions, anything you do not list is a mistake, unless `otherwise = "outcome"` gives it somewhere to go. `present`, `person`, `choice`, `spot`, `word`, `drive` and `blocks` take a `hint`, shown after a few mistakes.

Losing offers another try. To make losing part of the story, write `on.failed = "somewhere"`.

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
| `[big]`, `[small]`, `[shout]`, `[whisper]` | Built-in styles, each closed with `[/big]` and so on |
| `[size=1.4]`, `[color=red]`, `[font=poster]` | One change, closed with `[/size]`, `[/color]`, `[/font]` |
| `[a]...[/a]` | In debates, a phrase that can be hit. Any short name that is not a style. |
| `[[` | A plain `[` |

### Debates

Each `[[statement]]` is one speaker, or `noise`, which has to be shot away. What a marked phrase does:

```toml
debate = "an_example"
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

### Duels, team debates, rhythm and comics

```toml
duel = "an_example"
opponent = "cass"
ammo = ["library_key"]
rounds = [
	["You weren't there.", "Why would you lie?"],    # phrases to cut down, round by round
	["Face it."],
]

[final]
text = "[a]Nobody else could have got in[/a]!"
answers.library_key = "won"
```

```toml
team_debate = "an_example"
question = "Should the clock be wound again?"
ours = ["wren", "mira"]                       # the player's side

[[clash]]
jonas.think = "It's [a]bad luck[/a]."         # what the other side says
answer.mira = "[a]Luck[/a] didn't stop it."   # who can answer, and how
```

While the player looks for who can answer, they see only the marked words of each answer, so every answer needs some.

```toml
rhythm = "an_example"
opponent = "jonas"

[[stage]]                                     # usually three, each faster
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

In a bar, `l`, `d`, `u` and `r` are the left, bottom, top and right buttons. `-` keeps holding, `*` mashes and `.` rests.

```toml
reconstruct = "an_example"
hint = "Think about what each thing was used for."

[piece.hairpin]                               # a piece that no panel needs is a decoy
name = "Hairpin"
image = "pictures/hairpin.png"

[[page]]
panels = [
	{ text = "Cass jammed the gears.", hint = "What stopped the clock?", gap = "hairpin", image = "pictures/gears.png" },
	{ text = "And everyone waited for a chime." },
]
```

A picture with a gap stays dark until the page is right, so it cannot give the answer away.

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

Make `theme.toml` in the `game` folder. Everything in it is optional.

```toml
# game/theme.toml
[color]
back = "#14162b"                              # behind menus
accent = "#ffc94d"                            # titles, names, whatever is chosen
text = "white"
dim = "#b9bddb"                               # small print
panel = "#141630eb"                           # behind text; the last two digits are how solid it is
button = "#2c3150"
button_text = "white"
outline = "black"
health = "#f25966"
focus = "#66ccff"

[shape]
corner = 10
border = 0

[title]
side = "left"                                 # where the menu goes: left, centre or right
```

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
color = "white"
target_color = "#ffbf26"                      # phrases to disprove
support_color = "#5cc8ff"                     # phrases to agree with
outline = "black"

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
- **Voices:** `voice = "name"` in a line plays `characters/<speaker>/voice/<name>`.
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
