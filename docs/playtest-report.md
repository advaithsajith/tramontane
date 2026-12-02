# Play-test report — 2026-12-02 (bot, input only)

The bot is `game/core/playbot.gd`. It plays only through key presses, mouse buttons and mouse movement sent into Godot's input system, the same path a player's hands take. It reads game state only to steer and to log. Each run was recorded to video (`build/playtest/<scenario>.mp4`), and the frames behind the findings below were checked by eye.

Run a scenario:
`GODOT --path game --write-movie <abs path>.avi --fixed-fps 30 --quit-after N -- --do=playbot:<horse|arena|traverse|quest|town> --out=<abs path>.json`

## Results
| Scenario | Checks | What happened |
|---|---|---|
| horse | 7 of 8 | Walked up, mounted, rode 25 m holding W, galloped 32 m in 3 s, steered, got down. **Fail:** after getting down on a slope, the knight is placed 1.8 m *inside the hill*; the video shows him vanishing beside the horse. |
| arena | 7 of 8 | G starts it, blows land (16 hits), the camera stays clear (never closer than 3 m), and corpses lie on the ground. **Fail:** up to 3 attackers at once, and the player died twice in 45 s in wave 1. |
| traverse | 6 of 6 | Shield vault, glider, shield slide, throw and return all work from real input. |
| quest | 4 of 4 | Walked to Captain Raimon, E opened the dialogue, choices moved the quest on. |
| town | 2 of 2 | Walked from the ward, through the gate and down the village road with no stuck points. |

## Bugs found (not fixed yet)
1. **The arena turns you into an outlaw.** The arena is the castle ward, full of townsfolk and guards. Your swings hit bystanders, so the bounty climbs to 850 sous with five wanted diamonds, and guards ("Halt, thief! In the King's name!") join the fight. This is the real cause of the "swarming": arena enemies do take turns, but crime-hunting guards don't. Owner-reported "combat is horrendous" is very likely partly this.
2. **Dismounting on a slope buries the knight** 1.8 m in the ground (the step-down point isn't snapped to the terrain).
3. **The pause menu opened by itself during the arena fight**, twice, although the bot never pressed Esc. The cause is unknown; it needs investigating.
4. **The fight is too hard for a plain player:** 256 damage taken in 45 s in wave 1. This is partly bug 1, so re-measure after fixing it.

## Not covered yet
- First-person play.
- The royal visit at night.
- Pickpocketing, burglary and hold-ups.
- The bosses.
- Frame rate.
- A human's judgement of *feel* (the bot can't judge whether swings feel good).

## Proposed next step (waiting for the owner)
Fix bugs 1-3 using the researched approaches, re-run all five bot play-throughs plus new ones for the uncovered areas, and only then consider the bigger swaps from the research log. The research log recommends:
- Jeh3no's controller;
- JeanKouss's camera;
- Snaiel's lock-on and parry components;
- an attack-token autoload;
- blade traces.
