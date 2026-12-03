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

---

# Round 2 — 2026-12-03: fixes, each verified by the bot

| Change | Basis (see research-log) | Bot result after |
|---|---|---|
| **Arena clears the yard:** townsfolk and guards leave during a fight and return after | Bug 1 above | Most attackers at once 3 → 1; deaths 2 → 0; damage 256 → 105; reached wave 3; no bounty |
| **Dismount lands on solid ground:** tries left, right and behind, with a raycast to the ground and a headroom check | Godot `intersect_ray` docs | Not yet re-run; the horse scenario is next in round 3 |
| **Pause menu opening by itself:** a trace now prints who opens it | Bug 3 | Has not happened again in 6 arena runs; the trace stays on |
| **Blade-trace hit detection:** the sword's hilt-to-tip line is swept each physics frame, sub-stepped, against body capsules. Hit location comes from where the steel touched. A miss within 0.35 m still counts; anything further is a whiff | UE5 socket-to-socket trace; Godot ShapeCast3D and `intersect_shape` docs; DEV warning about overlap hitboxes | Player blows found by the blade: 10 of 12 |
| **Swing clips aligned to the strike window**, notify-style: the lead-in fills the wind-up, the cut plays inside the release, the follow-through fills the recovery | Measured with `tests/probe_swing_paths.gd`: before, three of four clips cut during the *wind-up* (contact at 11-17% of the clip; the window is at 40%) | All four now reach furthest forward inside the window |
| **Enemies attack from their real reach** (arm plus measured blade) and pick a blow that can reach | Reach play-test | Overheads are no longer thrown from 1.5 m |
| **Trace runs on the internal physics tick** | Found while testing: the player's own physics function had overridden it, so the player's blade was never traced | Fixed |

**Reach, measured with a clean yard** (training dummy, real mouse-flick input):

| Distance | Right | Left | Overhead | Thrust |
|---|---|---|---|---|
| 1.0 m | hit | hit | hit | hit |
| 1.3 m | hit | hit | miss (0.37 m) | hit |
| 1.6 m | hit | miss (0.42 m) | miss (0.67 m) | hit |

That's 9 of 12. The misses are real out-of-reach swings, not timing faults.

**Still open:**
- The camera came within 0.23 m of the knight at one spot in the yard, around (-5, -3.5), probably a wall or the well.
- Death ragdolls and hit reactions (active ragdoll) are next.
- Then the full play-through set again: horse, traverse, quest, town, arena and reach.

---

# Round 3 — 2026-12-03

| Change | Evidence |
|---|---|
| **The camera ignores small props** (the well, barrels, carts are on physics layer 4); only walls, buildings and terrain stop it | Arena: the camera's closest approach went from 0.23 m to 3.16 m |
| **The blade trace now covers everyone** | Arena: player 13 of 13 and enemies 20 of 20 hits found by the blade, no phantom hits |
| **Death ragdolls** for normal-size fighters, adapted from godot-active-ragdoll (MIT, credited) | First try: a goblin (scale 0.72) blew apart, because Godot can't simulate scaled ragdoll bodies. Scaled fighters (goblins, shamans, brutes) keep the death clip; normal-size dummies fall and sprawl naturally (seen on video) |
| **First person, side cuts:** the blade now rotates with its tip leading (back over the shoulder, ahead at contact, out past the far side) | First-person reach: 8 of 12 → 12 of 12 |
| **First person, camera:** the eye was 0.24 m ahead of the shoulders, beyond the 0.55 m arm's reach, so the hands locked out in front of the lens. The eye moved back over the head, and the slash paths now sit within reach | `tests/probe_fp_arm.gd`. Reach is still 12 of 12 |

**First person, honest state:** hits are right, but it doesn't *look* like Chivalry yet. In the wind-up the gauntlet fills the middle of the screen and the blade lies flat instead of being raised over the shoulder. Two tries failed:
- tuning the code-driven arcs by hand;
- showing the third-person animations from the head camera, which put the sword below the screen (Mordhau's true first person only works because its animations are made for it).

The real fix is dedicated first-person swing animations: wind-up, cut and recovery for each direction, plus blocks, keyframed and tested in slow motion. That's a decision for the owner.

**Tools added:**
- `tests/probe_swing_paths.gd` (blade path per swing);
- `tests/probe_fp_arm.gd` (first-person hand versus target);
- bot `--wave=N`;
- bot reach scenario with a cleared yard;
- 120 fps slow-motion capture.

---

# Round 4 — 2026-12-03: first-person swings built from key poses
- Each attack has three key poses: wind-up over the shoulder at the screen edge, contact through the crosshair, and follow-through to the far side. Each pose is a hand position plus a blade direction, kept within the 0.55 m arm's reach. The wind-up eases in, the strike is fast and the recovery is controlled (research-log, 2026-12-03).
- Checked in 120 fps slow motion: all four directions read as swings, and the overhead and thrust wind-ups were moved off the lens.
- First-person reach: 12 of 12. First-person arena: the blade trace found 6 of 7 player blows and 7 of 7 enemy blows. But the bot only landed 4 hits and died once, so its fighting is weaker in first person; that needs a human's judgement.
- Not done yet: turning the blade's broad side to the camera (wrist roll), swing trails, and first-person blocks (these still use the old poses).

---

# Round 5 — 2026-12-03: contact feel (owner: "I need to feel that contact")
Researched first (research-log): hit-stop, matching sound and camera response shape how heavy a hit feels more than anything else (Lin et al., UW); scale hit-stop by weapon weight and freeze both fighters; in first person use a short directional kick, not a random shake; blades cut on through flesh, while armour and blunt weapons stop the swing.
- **Hit-stop by weapon:**
  - goblin blade 50 ms;
  - sword 75 ms;
  - spear 80 ms;
  - longsword, axe and mace 105–115 ms;
  - heavy blows ×1.5;
  - blocks and parries ×0.6;
  - glances 40 ms.
  
  Both fighters freeze, and so do their animations, through a frozen animation clock.
- **Camera kick:** when your blow lands, the view jolts against the swing (22 mrad, ×1.5 for heavies); when you're hit, a 45 mrad jolt. It settles within about 0.15 s.
- **Sound:** the swish now plays on the cut, not at the start of the wind-up. Clashes and glances ring as steel; heavy hits are 3 dB louder and pitched lower.
- **120 fps check:** the blade holds at the dummy's chest for about 8 frames (66 ms), blood bursts at the cut, the dummy recoils, and the killing blow throws it into the ragdoll fall.
- **Concern:** blood droplets read as dark, almost black specks against the sky.
- **Needs the owner:** whether it *feels* heavy enough can only be judged by playing.

---

# Epsilon bug test — 2026-12-03
Full suite: **854 / 854**. Play-throughs with real input, every one recorded in `build/playtest/epsilon/`:
- horse 8/8;
- arena (third person) 8/9;
- arena (first person) 6/6;
- traverse 6/6;
- quest 4/4;
- town 2/2;
- reach: third person 9/12 (the misses are honest out-of-reach swings), first person 12/12;
- brawl 6/6;
- grapple 5/5 in both views;
- gear 4/4.

**Known issue shipped:** the camera can close in on the knight when he's pressed against the well (about (-5, -3.5)). The well's collision is in the castle model, not a movable prop. The knight hides when the camera is that close, so the view isn't blocked.
