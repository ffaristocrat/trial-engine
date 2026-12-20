# UI review: the built-in look

*19 December 2026. Native Godot 4.8 captures at 1280 × 720, from the sample case.*

The engine's own look has been rebuilt as spot-colour print. A game with no `theme.toml` or `styles.toml` gets it, and the sample case's two files now hold the same values written out, so these captures show both.

**The captures are not in git.** Make them before reading on. With a window, from the repository root:

```bash
godot --path . --resolution 1280x720 -s tools/capture_ui.gd
```

It plays the sample case to each screen and saves 16 pictures in `docs/ui-review/print-look/`, which git ignores; the links below point there. Add `-- /some/folder` to save them somewhere else. It takes a few minutes, and opens a window that should be left alone until it closes.

| | |
|---|---|
| ![Title screen](ui-review/print-look/title.png) | **Title.** The menu sits on an ink panel whose edge leans at the slant, with a yellow strip and a paper rule. Halftone dots shade the picture where the panel meets it. Crop marks, a registration mark and a run of hash marks finish the sheet. The chosen button is yellow with ink type. |
| ![Dialogue](ui-review/print-look/dialogue.png) | **Dialogue.** A full-width ink band over the bottom quarter, with a 2 px paper rule on top. The speaker's name sits on a slanted tab in their own `color` from `character.toml`, in ink or paper type, whichever contrasts. Paper text, and a yellow triangle when the line can move on. |
| ![Debate](ui-review/print-look/debate.png) | **Debate.** Statements are paper with a 3 px ink outline and a 4 px ink drop. Weak points are orange, a phrase to agree with is cyan, noise is magenta (bottom edge), and spent phrases turn ash. Health is a row of pink tickets top left with the cyan focus bar under them. The clock is top right in condensed numerals on a raised plate with a yellow rule, and turns pink under 20 seconds. The loaded clue is on a paper label bottom left, under the speaker's tab in their own colour; a lie is printed on magenta stock. The reticle is paper, orange over a weak point and magenta for a lie. |
| ![Rebuttal cut-in](ui-review/print-look/cut-in-rebut.png) | **Cut-in.** A band at the slant, a third of the screen high, in the meaning's ink, with paper speed lines and halftone at its edges. The `counter` portrait stands on the right and breaks out of the top edge; the caption is on the left. |
| ![Handbook](ui-review/print-look/handbook.png) | **Handbook.** Slanted tabs, with the open page on paper. Clue names are on paper labels, and clues not looked at yet carry a pink NEW stamp. The detail card has a paper keyline. |

## The other cut-ins and a title card

| Lie | Agree | Solved |
|---|---|---|
| ![Lie](ui-review/print-look/cut-in-lie.png) | ![Agree](ui-review/print-look/cut-in-agree.png) | ![Solved](ui-review/print-look/cut-in-solved.png) |

Orange rebuts, cyan agrees, magenta lies, yellow is any other solution. The inks come from `target_color`, `support_color`, the `noise` style and `accent`, so a game that changes those changes its cut-ins too.

![Debate title card](ui-review/print-look/title-card-debate.png)

Minigame title cards keep a band in their own ink: debate orange, duel pink, team debate cyan against pink, word yellow, blocks magenta, driving cyan, rhythm pink and yellow, reconstruction yellow. The logos themselves are unchanged.

## Stamps and other screens

| The dead in the handbook | The vote |
|---|---|
| ![Handbook people](ui-review/print-look/handbook-people.png) | ![Vote](ui-review/print-look/extra-vote.png) |

A portrait for someone `dead` or `unknown` is now printed in halftone, with a worn pink cross or a question mark stamped over it, in court and now also on the handbook's people page. The vote stamps GUILTY on its result. `new` and `guilty` are terms in `strings.toml`. To know which clues are new, the saved state has a `read` list; older saves get an empty one when they load.

| Pause | A question | The duel | A room |
|---|---|---|---|
| ![Pause](ui-review/print-look/extra-pause.png) | ![Choice](ui-review/print-look/extra-choice.png) | ![Duel](ui-review/print-look/extra-duel.png) | ![Room](ui-review/print-look/extra-room.png) |

## Less movement

Every effect has a still path for the player's less-movement option. The title cards and cut-ins are skipped, as before, and the solution is shown instead as a still strip at the slant in the same ink. The shutter is skipped. The advance triangle, the person marker and the title screen's panel do not move, the GUILTY stamp is simply there, the health tickets do not flash, and the duel's impact ring fades without growing.

## Worth a look

- The third debate lane sits on the bottom edge of the screen, under the clue label and the controls line. It was there before this change. In `debate.png` it is the magenta noise line, mostly cut off.
- The minigames' own playfields (the word field, rhythm hall, driving and blocks) take the new inks through the shared colours but were not redrawn.
- Statement outline and drop sizes are measured at the trial camera's distance. Text that comes closer gets thicker lines with it.
- Statements can turn the drop off with `drop = "none"` in a style. It is new in `styles.toml`, next to `outline`.
