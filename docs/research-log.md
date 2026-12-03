# Research log

Everything looked up for Tramontane, when, what was found, and what was done with it. Each entry is drawn from the session record: the exact searches made are listed, not reconstructed from memory.

**Honest summary (2026-12-02):** across the whole project only **8 web searches** were made by me directly, and **none** of them looked for existing code. Movement, the camera, the horse, combat timing and the enemy AI were all written from scratch with no guide or reference implementation. That is the main reason the game plays badly. From now on: research (guides and open-source code), then play-test like a player, then implement.

Helper agents (the asset fetcher, the knight and royals modellers, the village kit) did their own lookups for assets. Their sources are recorded per asset in `CREDITS.md`, but their search steps are not logged here because I can't verify them.

---

## 2026-11-29 — set-up
| Searched | Found | Used for |
|---|---|---|
| itch.io upload size limit (1 GB, butler) | itch.io allows large builds via butler | Planning the download size |
| Latest stable Godot release | Godot 4.7.2 | The engine version |
| Quaternius Universal Animation Library (CC0) for Godot | the CC0 rig and animations | Every character's skeleton and base animations |

## 2026-12-01 — look of the region
| Searched | Found | Used for |
|---|---|---|
| Aigues-Mortes / Provence architecture, colours and light | pale limestone, ochre, terracotta roofs, strong southern light | Village colours, lighting pass, stone tone |

## 2026-12-02 — combat realism
| Searched | Found | Used for |
|---|---|---|
| Chivalry 2 and Mordhau combat: drag, accel, turn cap, hit detection | Accel is turning into your swing, drag is turning away; Chivalry 2's FAQ calls it torquing the hips. Mordhau tunes turn caps. **No source** gave exact numbers or how hit detection works. | Drag and accel, turn cap. The numbers are my guesses. |
| Conference talks (GDC) on melee feel, hit reactions and sword fighting | Ghost of Tsushima melee talk (title only); Devil May Cry 5 hit-stop (press article); Avowed hit-stop (press article); directional hit reactions (blog) | Hit-stop already existed; head and body hit reactions added. **None of the talks were watched or read in full.** |
| Kingdom Come: Deliverance combat (perfect block, master strike, stamina) | A perfect block costs no stamina; holding a block drains it (wiki) | Already matched our timed parry; nothing new taken |

Sources: chivalry2.com/faq, mordhau.fandom.com/wiki/Accels, allpatchnotes.com (Mordhau patch notes), pcgamer.com (Chivalry 2, Avowed), gdcvault.com/play/1027019, kotaku.com (DMC5), gamedeveloper.com (hit effects), kingdomcomedeliverance.wiki.gg.

**What this research did *not* cover:** any open-source melee system, any character controller or camera guide, Godot's own docs on AnimationTree and root motion, enemy attack-token AI, horse controllers, ragdolls. Those were built blind.

## 2026-12-02 — royal faces
| Searched | Found | Used for |
|---|---|---|
| MPFB2 (MakeHuman for Blender): licence and download size | The add-on is GPL (a tool only, not shipped); the MakeHuman system assets are CC0 (267 MB); the add-on download is 43 MB (sha256 checked) | The princess's and King's faces. Downloaded with the owner's OK. |

## 2026-12-02 — open-source code for combat and the controller (done)
A research agent (Sonnet, read-only) is surveying GitHub and the Godot Asset Library for Godot 4, MIT/CC0/Apache-licensed code covering:
- melee combat (hitboxes, parry, lock-on, attack tokens);
- third-person controller and camera;
- horse/vehicle and ragdolls;
- the guides behind them.

It reported on 2026-12-02. I re-checked the licence, stars and last-push date of each pick myself with `gh api`, and they match. Its caveat: GitHub search hit rate limits, so coverage isn't exhaustive. The Asset Library, Itch and GDQuest weren't searched in depth.

**Bottom line:** no complete, permissively licensed Chivalry- or Mordhau-style kit exists. Nothing found has attack tokens, directional swings or weapon-trace hit detection.

| Pick | Licence (checked) | Godot | Last push | Stars | What to take | Integration |
|---|---|---|---|---|---|---|
| [Snaiel/Godot4ThirdPersonCombatPrototype](https://github.com/Snaiel/Godot4ThirdPersonCombatPrototype) | MIT | 4.3 | 2024-11-11 | 245 | Lock-on system, camera states, parry, shield and hitbox components, hit-interaction handlers | Medium: built for Mixamo root motion, a Globals autoload and Beehave |
| [JeanKouss/godot-third-person-camera](https://github.com/JeanKouss/godot-third-person-camera) | MIT | 4.x | 2025-12-15 | 186 | The whole camera add-on (spring arm, collision, over-shoulder, shake) | Easy |
| [Jeh3no/Godot-Third-Person-Controller](https://github.com/Jeh3no/Godot-Third-Person-Controller) | MIT | 4.4-4.7 | 2026-11-02 | 120 | Movement state machine, input component, AnimationTree wiring | Easy: remap animation names to our rig |
| [DanilKhmyrov/godot-active-ragdoll](https://github.com/DanilKhmyrov/godot-active-ragdoll) | MIT | 4.4+ | 2026-11-05 | 9 (new) | Hit staggers, knock-downs, death ragdolls | Medium: young project |
| [ClarkWain/godot-arpg-kit](https://github.com/ClarkWain/godot-arpg-kit) | MIT | 4.x | 2026-10-10 | 23 | Damage and status data layer only (optional) | Easy |

**Dropped:**
- **Prashanna135/Souls-Like-Controller:** no licence file (I checked: NONE), so all rights are reserved. It's the most relevant, since it uses our exact Universal Animation Library rig, so it's worth asking its author for a licence.
- **Horse controllers:** none found with a licence (Lakshman-YT, Barraka, Ceisriel).
- **godotengine/tps-demo:** CC-BY art, and it's a shooter.
- **Tiny hitbox kits:** under 2 stars, so not yet trustworthy.

**Gaps we'll write ourselves:**
- attack tokens: about 50 lines, as an autoload;
- Mordhau-style blade traces: a ShapeCast3D swept between two blade points each frame;
- the horse.

**Guides to follow:**
- Godot docs: "Using AnimationTree", SpringArm3D, PhysicalBoneSimulator3D, and the ragdoll tutorial;
- godotengine/godot-demo-projects;
- the tutorials linked from Snaiel's README.

**Recommended path (not started; waits for play-tests and the owner):**
- Jeh3no's controller;
- JeanKouss's camera;
- Snaiel's lock-on, parry and hit-handling components;
- DanilKhmyrov's ragdoll;
- our own attack tokens and blade traces.

---

## Rules from the owner (2026-12-02)
1. Use guides and open-source code; don't hand-build every system.
2. Use a separate debugging agent and play-tests that act like a player.
3. Research first, then test, then implement. Don't publish until a full play-through check passes and the owner agrees.


---

## Citations (verified 2026-12-02)

Every URL below was opened this session (curl returned HTTP 200 with real content, WebFetch read the page, or `gh api` returned the repo). The ten URLs the owner pre-verified are marked "owner-verified" and were not re-checked. Where a line says what a page contains, that came from the page text, not from memory.

### 1. Godot official docs and test tooling
1. [CharacterBody3D (Godot stable docs)](https://docs.godotengine.org/en/stable/classes/class_characterbody3d.html) — move_and_slide/move_and_collide, with properties we will tune (floor_snap_length 0.1, max_slides 6, motion_mode) and a link to the official Third Person Shooter demo. Checked: curl 200 + text grep.
2. [Using AnimationTree](https://docs.godotengine.org/en/stable/tutorials/animation/animation_tree.html) — has a dedicated "Root motion" section plus StateMachine and BlendSpace2D, the base of our attack/locomotion graph. Checked: curl 200 + section list.
3. [AnimationNodeStateMachine](https://docs.godotengine.org/en/stable/classes/class_animationnodestatemachine.html) — shows driving states from code via `parameters/playback` and `travel("state")`. Checked: curl 200 + code sample seen.
4. [SpringArm3D](https://docs.godotengine.org/en/stable/classes/class_springarm3d.html) — the node for third-person camera boom collision. Checked: curl 200 (page loads; behaviour note is from the class description, not grepped).
5. [Area3D](https://docs.godotengine.org/en/stable/classes/class_area3d.html) — `monitoring`/`monitorable` flags, the switches for enabling a weapon hitbox only during the swing. Checked: curl 200 + properties seen.
6. [ShapeCast3D](https://docs.godotengine.org/en/stable/classes/class_shapecast3d.html) — sweeps a shape and exposes `collision_result`, `collide_with_bodies/areas` and `collision_mask`; usable for swept blade traces. Checked: curl 200 + properties seen.
7. [PhysicalBoneSimulator3D](https://docs.godotengine.org/en/stable/classes/class_physicalbonesimulator3d.html) — `physical_bones_start_simulation(bones)` accepts a bone list, so partial ragdoll and hit reactions are possible. Checked: curl 200 + method signature seen.
8. [Ragdoll system tutorial](https://docs.godotengine.org/en/stable/tutorials/physics/ragdoll_system.html) — walks through creating physical bones, joint/constraint and collision-shape adjustment, then simulating. Checked: curl 200 + section list.
9. [SkeletonModifier3D](https://docs.godotengine.org/en/stable/classes/class_skeletonmodifier3d.html) — base class of the 4.x IK/modifier stack; has a `modification_processed` signal for reading the final pose. Checked: curl 200 + signal text.
10. [LookAtModifier3D](https://docs.godotengine.org/en/stable/classes/class_lookatmodifier3d.html) — rotates a bone to look at a target (head tracking toward the locked-on enemy). Checked: curl 200 + description text.
11. [Input class (parse_input_event)](https://docs.godotengine.org/en/stable/classes/class_input.html) — `Input.parse_input_event(event)` feeds synthetic events into the real input pipeline, the hook for our play-test bot. Checked: curl 200 + method seen.
12. [InputEventAction](https://docs.godotengine.org/en/stable/classes/class_inputeventaction.html) — has `action`, `pressed` and analog `strength` (default 1.0), enough to inject any mapped action. Checked: curl 200 + properties seen.
13. [Using InputEvent](https://docs.godotengine.org/en/stable/tutorials/inputs/inputevent.html) — covers InputMap, events vs polling, and where events reach `_input` / `_unhandled_input`. Checked: curl 200 + section list.
14. [Ray-casting tutorial](https://docs.godotengine.org/en/stable/tutorials/physics/ray-casting.html) — `intersect_ray()` from `_physics_process` via direct space state, the base for line-of-sight and per-frame blade-trace segments. Checked: curl 200 + code seen.
15. [PhysicsDirectSpaceState3D](https://docs.godotengine.org/en/stable/classes/class_physicsdirectspacestate3d.html) — `intersect_shape(params, max_results=32)` and `cast_motion` for swept-shape hit queries. Checked: curl 200 + signatures seen.
16. [Engine](https://docs.godotengine.org/en/stable/classes/class_engine.html) — `physics_ticks_per_second` (60), `max_physics_steps_per_frame` (8) and `time_scale` (used for hit-stop and fast-forward in tests). Checked: curl 200 + properties seen.
17. [NavigationAgent3D](https://docs.godotengine.org/en/stable/classes/class_navigationagent3d.html) — `velocity_computed(safe_velocity)` signal gives RVO avoidance for crowds of enemies. Checked: curl 200 + signal text.
18. [Using Jolt Physics](https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html) — lists differences from Godot Physics (joint properties, collision margins, ray-cast face index, Area3D contacts) that affect ragdolls and hit queries. Checked: curl 200 + section list.
19. [GUT 9.6.1 documentation](https://gut.readthedocs.io/en/latest/) — GUT docs for Godot 4.6, a GDScript-in-GDScript unit test framework. Checked: curl 200 + title.
20. [GUT: command line](https://gut.readthedocs.io/en/latest/Command-Line.html) — run with `godot -s addons/gut/gut_cmdln.gd -gdir=...`, which gives headless CI runs. Checked: curl 200 + usage text.
21. [GUT: mocking input (InputSender)](https://gut.readthedocs.io/en/latest/Mocking-Input.html) — `GutInputSender` sends InputEvents to an object or the Input global (`key_down`, `action_down`); the page says it does not cover mouse input. Checked: WebFetch.
22. [bitwes/Gut](https://github.com/bitwes/Gut) — repo for GUT; 9.x targets Godot 4 (about 2.8k stars). Checked: gh api.
23. [godot-gdunit-labs/gdUnit4](https://github.com/godot-gdunit-labs/gdUnit4) — MIT test framework for GDScript/C# with scene testing and mocking (the old MikeSchulze URL moved here). Checked: gh api.
24. [gdUnit4: scene runner input sync](https://godot-gdunit-labs.github.io/gdUnit4/latest/advanced_testing/scene_runner/sync_inputs/) — after simulating input, await a full process+physics frame so buffered events flush; the same lesson applies to our bot. Checked: WebFetch.
25. [godotengine/godot-demo-projects](https://github.com/godotengine/godot-demo-projects) — MIT; its 3d folder has `ik`, `ragdoll_physics`, `kinematic_character` and `navigation` demos to copy from. Checked: gh api + folder listing.

### 2. Melee combat design and game feel
26. [Chivalry 2 FAQ](https://chivalry2.com/faq/) — official Torn Banner FAQ. Checked: owner-verified.
27. [Mordhau wiki: Accels](https://mordhau.fandom.com/wiki/Accels) — Mordhau's acceleration (accel) mechanic. Checked: owner-verified.
28. [Master of the Katana: Melee Combat in Ghost of Tsushima (GDC 2021)](https://gdcvault.com/play/1027019/Master-of-the-Katana-Melee) — GDC talk on melee design. Checked: owner-verified.
29. [Kingdom Come: Deliverance wiki: Basic Combat](https://kingdomcomedeliverance.wiki.gg/wiki/Basic_Combat) — realistic first-person melee reference. Checked: owner-verified.
30. [Chivalry 2 advanced combat stream recap (official)](https://chivalry2.com/2022/03/24/advanced-combat-twitch-stream-recap) — almost any attack can be feinted into another mid-windup; kicks push and damage but do not break a parry; counters/ripostes can be queued while stunned; dashing cancels a wound-up attack. Checked: WebFetch.
31. [Mordhau: Combat (gamepressure)](https://www.gamepressure.com/mordhau/combat/zac3ca) — explains stamina (blocking at 0 stamina drops your weapon) and attack types including chamber, morph, feint, kick and counter, plus mounted combat. Checked: curl 200 + text.
32. [10 Mordhau tips (PC Gamer)](https://pcgamer.com/mordhau-tips) — practice morph attacks such as overhead into stab to bait an early parry; mouse-wheel shortcut for overhead. Checked: curl 200 + text.
33. [Chivalry 2 combat guide (PC Gamer)](https://www.pcgamer.com/chivalry-2-weapons-classes-guide) — weapon roles (maul breaks parries, halberd for reach and stabs, crossbow vs armour) that inform our weapon table. Checked: curl 200 + text.
34. [Mordhau (video game), Wikipedia](https://en.wikipedia.org/wiki/Mordhau_%28video_game%29) — combat loosely based on historical techniques such as feints and redirection; includes mounted combat and siege engines. Checked: curl 200 + text.
35. [What Features Influence Impact Feel? (arXiv 2208.06155)](https://arxiv.org/abs/2208.06155) — study of eight action games finding hit stop, sound coherence and camera control strongly shape impact feel. Checked: curl 200 + abstract.
36. [Hitlag (SmashWiki)](https://ssbwiki.com/Hitlag) — documents hitlag/hitstop mechanics in a fighting game, including a per-attack hitlag multiplier. Checked: curl 200 + text.
37. [Godot 4 screen shake and hit-stop in one script (DEV)](https://dev.to/saltmire/godot-4-screen-shake-and-hit-stop-in-one-script-11eh) — sets `Engine.time_scale` to 0.05, awaits a real-time timer (about 0.08 s) and restores; suggests 60 to 120 ms. Checked: WebFetch.
38. [Game feel checklist for Godot 4 (Godot Forum)](https://forum.godotengine.org/t/game-feel-checklist-for-godot-4-hit-stop-trauma-shake-coyote-time-and-more/145340) — default hit-stop 0.06 s with time_scale 0.05 and `create_timer(duration, true, false, true)` so the timer ignores time scale. Checked: WebFetch.
39. [Hitstop, shake and knockback in UE5 (UhiyamaLab)](https://uhiyama-lab.com/en/notes/ue/game-feel-hit-feedback/) — engine-agnostic numbers: 0.07 s at 0.05x speed, try 0.04 if it feels heavy; only the target is slowed in that example. Checked: WebFetch.
40. [Handling melee attacks with hitboxes and hurtboxes (GDQuest)](https://gdquest.com/library/hitbox_hurtbox_godot4) — Area nodes under the sprite; hitboxes on layer 2/mask 0, hurtboxes mask 2/layer 0, hurtbox calls `take_damage()` on `area_entered`. Checked: WebFetch.
41. [Juicing up your game attacks (GDQuest)](https://www.gdquest.com/library/juicy_attack) — swing anticipation, smear trail, knockback with decay, hit flash, particles and a brief time-scale slowdown. Checked: WebFetch.
42. [Godot 4 hitbox and hurtbox the easy way (DEV)](https://dev.to/saltmire/godot-4-hitbox-and-hurtbox-the-easy-way-damage-teams-i-frames-knockback-1ccj) — warns `area_entered` only fires on new overlap, so a hitbox enabled over a target misses it; check existing overlaps on activation. Checked: curl 200 + text.
43. [Melee attacks (KidsCanCode, Godot 3 recipes)](https://kidscancode.org/godot_recipes/3.x/animation/melee_attacks) — keys the hitbox `Disabled` property in an AnimationPlayer track and calls `take_damage()` on areas in a "hurtbox" group (2D, but the animation-keyed pattern carries over). Checked: WebFetch.

### 3. Enemy AI for melee crowds
44. [Enemy design and enemy AI for melee combat systems (Game Developer, Bart Vossen)](https://gamedeveloper.com/design/enemy-design-and-enemy-ai-for-melee-combat-systems) — compares many games: most use a slot system, attacks about every 2 to 3 s, a small "near" group attacks while a "far" group waits and rotates in; Aztez splits attacks into categories never used together. Checked: WebFetch.
45. [Battle Circle AI (Envato Tuts+)](https://code.tutsplus.com/battle-circle-ai-let-your-player-feel-like-theyre-fighting-lots-of-enemies--gamedev-13535t) — enemies ask the player for attack permission; denied when the attacker list is full, then they strafe and retry; `simultaneousAttackers` (demo uses 2) and `attackRate` tune pressure; C# sample code. Checked: WebFetch.
46. [Attack Tokens in UE5 (StraySpark)](https://www.strayspark.studio/blog/attack-token-system-ue5-group-combat-that-feels-fair) — per-target token pool per attack category, paired with engagement slots around the target; tokens must release on attack end, death and unpossess, plus a periodic audit. Engine-agnostic design. Checked: curl 200 + text.
47. [Batman: Arkham Design Analysis, part 1 (Game Developer)](https://gamedeveloper.com/design/batman-arkham-design-analysis-part-1-) — describes Asylum combat as "hit and counter" flow; notes the closest enemy always interrupts a takedown. Checked: WebFetch.
48. [bitbrain/beehave](https://github.com/bitbrain/beehave) — MIT behaviour-tree addon for Godot, node-based, with editor debug view and performance monitors. Checked: gh api + README.
49. [limbonaut/limboai](https://github.com/limbonaut/limboai) — MIT C++ plugin with behaviour trees and state machines for Godot 4 (README says Godot 4.6 supported), GDScript tasks supported. Checked: gh api + README.
50. [LimboAI: introduction to behaviour trees](https://limboai.readthedocs.io/en/stable/behavior-trees/introduction.html) — task types are action, condition, composite (Sequence/Selector) and decorator; each tick returns SUCCESS, FAILURE or RUNNING. Checked: WebFetch.

### 4. Character controllers, cameras and open-source repos
51. [Snaiel/Godot4ThirdPersonCombatPrototype](https://github.com/Snaiel/Godot4ThirdPersonCombatPrototype) — MIT third-person combat prototype (lock-on, parry, hit handling). Checked: owner-verified.
52. [JeanKouss/godot-third-person-camera](https://github.com/JeanKouss/godot-third-person-camera) — MIT third-person camera. Checked: owner-verified.
53. [Jeh3no/Godot-Third-Person-Controller](https://github.com/Jeh3no/Godot-Third-Person-Controller) — MIT third-person controller. Checked: owner-verified.
54. [DanilKhmyrov/godot-active-ragdoll](https://github.com/DanilKhmyrov/godot-active-ragdoll) — MIT active ragdoll. Checked: owner-verified.
55. [ClarkWain/godot-arpg-kit](https://github.com/ClarkWain/godot-arpg-kit) — MIT ARPG kit. Checked: owner-verified.
56. [MakeHuman licence page](https://static.makehumancommunity.org/about/license.html) — licence terms for MakeHuman characters. Checked: owner-verified.
57. [GDQuest Library](https://gdquest.com/library/) — free index; lists combat entries (hitboxes/hurtboxes, juicy attacks, ranged attacks), a state-machine glossary and 2D/3D jump formulas; nothing on third-person cameras. Checked: WebFetch.
58. [Godot 4 Recipes: 3D (KidsCanCode)](https://kidscancode.org/godot_recipes/4.x/3d/) — index of 3D recipes: basic FPS character, camera gimbal, interpolated camera, CharacterBody3D movement, raycasts. Checked: curl 200 + text.
59. [Interpolated Camera (KidsCanCode)](https://kidscancode.org/godot_recipes/4.x/3d/interpolated_camera/index.html) — each physics frame blends the camera transform toward the target plus offset, then `look_at()`; simple lerp-style follow. Checked: WebFetch.
60. [Camera Gimbal (KidsCanCode)](https://kidscancode.org/godot_recipes/4.x/3d/camera_gimbal/index.html) — the standard two-node yaw/pitch gimbal for an orbit camera. Checked: curl 200 + title.
61. [catprisbrey/Third-Person-Controller--SoulsLIke-Godot4](https://github.com/catprisbrey/Third-Person-Controller--SoulsLIke-Godot4) — MIT souls-like template with AnimationTree state conditions, 360 camera and combo attacks; README calls it early/outdated (last push 2023). Checked: gh api + README.
62. [cluttered-code/godot-health-hitbox-hurtbox](https://github.com/cluttered-code/godot-health-hitbox-hurtbox) — MIT 2D and 3D health, hitbox and hurtbox components for Godot 4.5+. Checked: gh api + README.
63. [CBerry22/Active-Ragdoll---Physics-Animations-in-Godot-4.0](https://github.com/CBerry22/Active-Ragdoll---Physics-Animations-in-Godot-4.0) — MIT active ragdoll in the vein of Unreal physical animation (second reference beside Danil's). Checked: gh api + README.
64. [R3X-G1L6AME5H/Godot-Active-Ragdolls](https://github.com/R3X-G1L6AME5H/Godot-Active-Ragdolls) — MIT; uses RigidBody plus Generic6DOFJoint instead of PhysicalBone; README says it relies on Bullet and cannot be switched off like PhysicalBone, so treat as an older-Godot idea. Checked: gh api + README.

### 5. Horse riding and mounts
65. [Rockstar's quest for the ultimate video game horse (Game Developer)](https://gamedeveloper.com/design/rockstar-s-quest-for-the-ultimate-video-game-horse) — RDR2 adds lateral velocity as a blend axis, six terrain/lead-foot blend spaces, about 6,300 data-driven motions, and sync points tying rider bobbing to gait. Checked: WebFetch.
66. [Horse Animset Pro riding system (Malbers docs)](https://malbersanimations.gitbook.io/animal-controller/riding/hap-riding-system) — Unity asset docs: horse driven by an Animal Controller, rider system with third- and first-person views and 132 humanoid rider clips. Checked: WebFetch.
67. [Lakshman-YT/Horse-Riding-Simulator](https://github.com/Lakshman-YT/Horse-Riding-Simulator) — Godot 4.6 horse project with IK legs/neck/hooves, animation-driven mount/dismount and rein physics. No licence is declared (gh api shows none), so study only, do not copy. Checked: gh api + README.
68. [Kingdom Come: Deliverance, Wikipedia](https://en.wikipedia.org/wiki/Kingdom_Come:_Deliverance) — warhorses are competent combatants with their own AI and carry five slots for armour and attachments. Checked: curl 200 + text.
69. [Jousting, Wikipedia](https://en.wikipedia.org/wiki/Jousting) — blunt metal-tipped lances built to break on a shield, high-backed saddles and stirrups for leverage, tilt barrier keeping horses apart. Checked: WebFetch.
70. [Destrier, Wikipedia](https://en.wikipedia.org/wiki/Destrier) — warhorses averaged about 14 to 15 hands, were mostly stallions trained from foalhood, and fewer than 5% of horses in Edward III's musters were destriers. Checked: WebFetch.

### 6. Automated play-testing and QA bots
71. [Automated Testing and Instant Replays in Retro City Rampage (GDC 2015)](https://gdcvault.com/play/1021826/Automated-Testing-and-Instant-Replays) — build a deterministic engine with input recording and playback so bugs become 100% reproducible. Checked: curl 200 + abstract.
72. [Final Fantasy VII Remake: Automating QA (GDC)](https://gdcvault.com/play/1027049/-Final-Fantasy-VII-Remake) — a replay system that also builds a level map from player movement and explores on its own, widening coverage. Checked: WebFetch.
73. [Automated Testing: Using AI Controlled Players to Test The Division (GDC 2019 announcement)](https://gdconf.com/news/see-how-ubisoft-tested-division-automated-players-gdc-2019) — "Client Bots" take control of the player, mimic human input and report issues such as uncompletable missions and performance stats. Checked: curl 200 + text.
74. [AI for Testing: Bots that Play Battlefield V (GDC 2019)](https://gdcvault.com/play/1025905/AI-for-Testing-The-Development) — EA DICE AutoPlayers test at every scale from large soak runs to narrow scripted checks. Checked: WebFetch.
75. [AI Summit: Automated Game Testing Using a Numeric Domain Independent AI Planner (GDC 2021)](https://gdcvault.com/play/1027537/AI-Summit-Automated-Game-Testing) — GDC session on a testing framework driven by an AI planner. Checked: curl 200 + session metadata (abstract not read).
76. [Testing Games with AI Bots (Game Developer)](https://www.gamedeveloper.com/programming/testing-games-with-ai-bots) — bots roam on foot, reset on goals such as falling out of the level, share a coverage heatmap, and surface null refs, collider problems and leaks. Checked: WebFetch.
77. [Automate your playtesting: virtual players (Unity blog)](https://unity.com/blog/games/automate-your-playtesting-create-virtual-players-for-game-simulation) — case studies of simple bots (greedy, raycast avoidance with occasional deliberate mistakes) running thousands of simulations; one team claimed over 600 hours saved. Checked: WebFetch.
78. [jfmherokiller/godot-demo-recorder](https://github.com/jfmherokiller/godot-demo-recorder) — MIT Godot 4 addon that records action states and raw InputEvents per tick to a text file, replays deterministically (editor, build or headless) and detects the first desynced tick. Young repo (0 stars), check quality before relying on it. Checked: gh api + README.

### 7. Realistic medieval combat references (HEMA, armour)
79. [Longsword, Wikipedia](https://en.wikipedia.org/wiki/Longsword) — about 100 to 140 cm long, 1.8 to 3 kg; covers half-swording, Bloßfechten vs Harnischfechten (armoured fighting favours thrusts), and the c.1389 Pol Hausbuch (GNM 3227a). Checked: WebFetch.
80. [Plate armour, Wikipedia](https://en.wikipedia.org/wiki/Plate_armour) — full suit about 15 to 25 kg with weight spread so wearers could run and jump; strong against cuts, vulnerable to thrusts from estocs/poleaxes, blunt blows still concuss. Checked: WebFetch.
81. [Chain mail, Wikipedia](https://en.wikipedia.org/wiki/Mail_%28armour%29) — riveted mail resists thrusts better but can be pierced by estocs and strong bows; poor against blunt head trauma; gambeson worn beneath. Checked: WebFetch.
82. [Gambeson, Wikipedia](https://en.wikipedia.org/wiki/Gambeson) — quilted padding of about 18 to 30 layers, worn alone or under mail and plate to cushion blows. Checked: WebFetch.
83. [Johannes Liechtenauer, Wiktenauer](https://wiktenauer.com/wiki/Johannes_Liechtenauer) — the Zettel verse teaching Vor/Nach (before/after) and Indes (during) timing, and five strokes; principal manuscripts listed. Checked: WebFetch.
84. [Fiore dei Liberi, Wikipedia](https://en.wikipedia.org/wiki/Fiore_dei_Liberi) — Flower of Battle (about 1400 to 1409) covers grappling, dagger, sword, armoured fighting, poleaxe, spear and mounted combat; four copies survive. Checked: WebFetch.
85. [Joachim Meyer, Wikipedia](https://en.wikipedia.org/wiki/Joachim_Meyer) — his 1570 treatise covers longsword (most detail), dussack, rapier, dagger and polearms. Checked: WebFetch.
86. [Historical European martial arts, Wikipedia](https://en.wikipedia.org/wiki/Historical_European_martial_arts) — HEMA is rebuilt from fechtbücher (several hundred, 15th to 17th c.); also describes protective sparring gear and tournaments. Checked: WebFetch.
87. [Royal Armouries Ms. I.33, Wikipedia](https://en.wikipedia.org/wiki/Royal_Armouries_Ms._I.33) — oldest known fencing manual (about 1300, Franconia): sword and buckler, 32 folia of master/pupil figures. Checked: WebFetch.
88. [Mordhau (weaponry), Wikipedia](https://en.wikipedia.org/wiki/Mordhau_%28weaponry%29) — the "murder-stroke": gripping the blade of an inverted sword in both hands and striking with pommel or crossguard like a mace, mainly against armour. Checked: WebFetch.
89. [Royal Armouries](https://royalarmouries.org/) — site of the UK national collection of arms and armour; its online collection (collections.royalarmouries.org, also HTTP 200) is the place to find period armour measurements. Checked: curl 200 + title (page content not read in depth).

**Count: 89 verified citations, all distinct URLs** (topic 1: 25, topic 2: 18, topic 3: 7, topic 4: 14, topic 5: 6, topic 6: 8, topic 7: 11). Entries 26-29 and 51-56 are the ten owner-verified ones; the other 79 were checked this session. Entry 31 (gamepressure) also covers mounted combat for topic 5.

**URLs tried and dropped (failed or not usable):**
- https://mikeschulze.github.io/gdUnit4/ (404, repo moved to godot-gdunit-labs)
- https://docs.godotengine.org/en/stable/tutorials/physics/jolt_physics.html (404; correct path is using_jolt_physics.html, used above)
- https://godot-gdunit-labs.github.io/gdUnit4/latest/advanced_testing/scene_runner/ (404; the sync_inputs subpage is used instead)
- https://kidscancode.org/godot_recipes/4.x/3d/characterbody_movement/index.html (404)
- limboai.readthedocs.io getting_started/ and behavior_trees/ paths (404; real paths are /behavior-trees/...)
- https://en.wikipedia.org/wiki/Hit_stop, /Hitstop, /Half-swording, /Murder_strike, /Zornhau, /Meyer%27s_fencing, /Juice_(video_games) (404)
- https://wiktenauer.com/wiki/Half-Swording (404)
- https://mordhau.fandom.com/wiki/Combat, /Feint, /Parry, /Riposte and https://chivalry2.fandom.com/wiki/Combat (403 Cloudflare challenge)
- https://chivalry2.wiki.gg/wiki/Combat (403 blocked)
- https://www.unrealengine.com/en-US/developer-interviews/chivalry-2-is-designed-to-make-you-feel-like-you-re-in-a-medieval-war (403)
- https://wccftech.com/chivalry-ii-interview-with-torn-banner-studios-steve-piggott-and-alex-hayter (403)
- https://lghts.itch.io/iron-reclamation/devlog/1092177/making-combat-feel-good-fair-readable-and-responsive-ai (403)
- https://tvtropes.org/pmwiki/pmwiki.php/Main/MookChivalry (403)
- https://gamedesignskills.com/game-design/batman-arkham-combat/ (403)
- https://www.metmuseum.org/essays/ armour essays (429 bot check) and https://www.rct.uk/collection/themes/trails/arms-and-armour (403)
- https://bitbra.in/beehave/ (loads but is a JavaScript docs shell with no readable content; the GitHub repo is cited instead)
- https://www.pcgamer.com/the-mind-boggling-work-that-went-into-red-dead-2s-incredibly-lifelike-horses (200 but article body unreadable, so no fact to cite)
- https://gta.com.ua/img/news/making-horses-rdr2-gdc2021.pdf (PDF too large to read)
- github.com/limbonai/limboai (wrong owner, 404; correct is limbonaut/limboai)

### Independent re-check (me, 2026-12-02)
I fetched all 89 cited links again with a plain script, separately from the agent that collected them:
- **86** returned a real page (HTTP 200) first time;
- **2** (Wikipedia: Mordhau, and Mail armour) failed only because their URLs contain brackets that broke the link. I fixed the encoding and both return 200;
- **1**, the Mordhau wiki "Accels" page, refuses automated requests (HTTP 403). It's real (it came up in my 2026-12-02 web search), but I couldn't re-check it automatically, so treat it as **not independently verified**.

**Result:** 88 of 89 citations confirmed independently.

## 2026-12-03 — first-person swing animation (researched before building)
| Source | What it says that we used |
|---|---|
| [Roblox DevForum: how Mordhau and Chivalry 2 do procedural weapon swings](https://devforum.roblox.com/t/how-do-games-like-mordhau-chivalry-2-and-criminality-achieve-their-procedural-weapon-animation-swings/3129339) | Animations plus an IK layer; the swing goes through the centre of the crosshair; the shoulders stay attached. So: contact key poses aim the blade through the crosshair, and the hand stays within the arm's reach. |
| [80.lv: weapon attack animation tips from a God of War animator (Avery Adams)](https://80.lv/articles/tips-on-weapon-attack-animation-from-god-of-war-animator) | A blade turned to show its broad side reads better at speed (a bigger silhouette). Not done yet (wrist roll). |
| [MoCap Online: sword melee animation guide](https://mocaponline.com/blogs/mocap-news/sword-melee-animation-guide) | Hit windows should follow the animation's events, not timers. Done: clips are steered so contact falls in the window. |
| [Unreal Engine developer interview: Chivalry 2](https://www.unrealengine.com/en-US/developer-interviews/chivalry-2-is-designed-to-make-you-feel-like-you-re-in-a-medieval-war) and [Wccftech interview with Torn Banner](https://wccftech.com/chivalry-ii-interview-with-torn-banner-studios-steve-piggott-and-alex-hayter) | Chivalry 2 rebuilt its animation so combat is "visually understandable", with turning cascading through the body. |
| Community feedback threads (Roblox DevForum, itch.io, Unity forum) | Wind the blade further back over the shoulder for an arc; real follow-through; speed variation (deliberate wind-up, fast strike, controlled recovery); short fading trails help readability. Done: key poses and easing. Trails not yet. |

All of these URLs came from a search on 2026-12-03. I read the Roblox thread and the 80.lv article directly; the others I used only for the points quoted.

## 2026-12-03 — contact feel (researched before building round 5)
Taken from search summaries on 2026-12-03. I did **not** open these pages in full, so treat the specific numbers as starting points.
| Source | Point used |
|---|---|
| [Lin et al., "features of impact" (University of Washington, PDF)](https://faculty.washington.edu/zkwen/articles/lin22features.pdf) | Hit-stop, coherent sound and camera control shape how heavy a hit feels more than anything else. |
| [Uhiyama Lab: game-feel primer (Unity)](https://uhiyama-lab.com/en/notes/unity/unity-game-feel-hit-feedback/) and [UE5 hit feedback](https://uhiyama-lab.com/en/notes/ue/game-feel-hit-feedback/) | A few frames of hit-stop on the impact frame; flash says "it landed", particles and sound say "where", shake says "how hard". |
| [DEV: Godot 4 screen shake and hit-stop in one script](https://dev.to/saltmire/godot-4-screen-shake-and-hit-stop-in-one-script-11eh) | Shake as decaying "trauma", squared so light hits barely move the view. |
| [PC Gamer: Avowed's combat designer on hit-stop](https://www.pcgamer.com/games/rpg/if-youve-been-worried-about-avowed-not-looking-punchy-enough-obsidians-combat-designer-has-a-hitstop-animation-superpower-that-might-reassure-you) | Hit-stop tuned per animation; in first person, heavy camera shake disorients. |
| Blog post quoted in search (weapon-class frame counts; not verified) | Light weapons 2-3 frames, medium 4-6, heavy 6-10; freeze both attacker and target. |
| [Magic Game World: Mordhau weapons guide](https://www.magicgameworld.com/mordhau-short-guide-to-weapons/), [Mordhau combat changes](https://allpatchnotes.com/g/mordhau/combat-changes-optimizations) | Blunt weapons stop on hit and blades carry on; blunt hits got more camera shake and stun. |


## 2026-12-03 — epsilon features research (agent)

Scope: unarmed/Muay Thai, disarm and pickups, grapple and throws, helmets, civilians, merchants. Every URL below was opened (WebFetch, `curl`, or `gh api`) in this session unless listed under failed URLs. Several wiki sites returned 402/403 to automated fetches, so some topics have fewer than the 3-6 sources asked for. Licences were read from the LICENSE file.

### 1. Chivalry 2 / Mordhau: fists, improvised weapons, throwing, disarm

- [Chivalry 2 update 2.2.0 patch notes (The Sixth Axis)](https://www.thesixthaxis.com/2021/10/26/chivalry-2-update-2-2-0-patch-notes-pc-xbox-ps4-ps5/) — kicks and jabs made non-cancelable; kicks can now hit dropped weapons and heads on the ground; chaining into a fist special adds a combo-time penalty to its windup and the special now costs stamina; thrown weapons that are blocked bounce off and drain less stamina; thrown objects now impact ragdolls; a breakable bottle was added as a carryable; a disarmed player keeps a throwable if they draw a second 1H weapon. Checked: WebFetch of the page.
- [Chivalry 2 (Wikipedia)](https://en.wikipedia.org/wiki/Chivalry_2) — thrown melee weapons leave you defenceless; severed heads can be picked up and used as weapons; Brawl mode limits players to improvised items (fish, chairs, bottles, rolling pins, bread, turkey legs). Checked: WebFetch of the page.
- [Mordhau throwing guide (GameWatcher)](https://www.gamewatcher.com/news/mordhau-throw-weapons-how-to-throw-guide) — throwing is a feature of certain weapons, not a class; one-handed weapons without an alt-grip (short swords, daggers) throw on R; you trade the weapon for range. Checked: WebFetch of the page (no damage numbers on it).
- [Two Mordhau players wreck opponents without weapons (Kotaku)](https://kotaku.com/two-mordhau-players-wreck-opponents-without-using-weapo-1834896454) — fast punches plus the Brawler perk (more punch damage) are strong, but there is no real defence against weapons ("You can't block a sword with your forearm"), so brawlers fight 2-on-1 and corner single opponents. Checked: WebFetch of the page (no numbers).
- [Kingdom Come: Deliverance wiki, Combat](https://kingdomcomedeliverance.wiki.gg/wiki/Combat) — unarmed uses the same buttons: main attack is a hook to the head, quick attack is a weaker faster jab; kick shoves an opponent away. Checked: WebFetch of the page.

### 2. Grapple, throw, clinch in melee games

- [KCD wiki, Combat (clinch section)](https://kingdomcomedeliverance.wiki.gg/wiki/Combat) and [KCD wiki, Basic Combat](https://kingdomcomedeliverance.wiki.gg/wiki/Basic_Combat) — clinch starts when you press Kick at close range and the weapons cross; the resolution is attack-button mashing; the odds depend on the gap in strength and combat skill between the fighters; the winner leaves the loser briefly disoriented. No throws or chokes are described. Checked: WebFetch of both pages.
- [For Honor patch notes 2.55.0 (Ubisoft)](https://www.ubisoft.com/en-us/game/for-honor/news-updates/1tINnUCatZaJHrd3rORLuo/patch-notes-2550-for-honor) — throw victims are fully invulnerable to Guard Break for the duration of the throw; before this they could be countered mid-throw, which allowed huge damage in ganks. No frame values given. Checked: WebFetch of the page.
- [Sifu (Wikipedia)](https://en.wikipedia.org/wiki/Sifu_%28video_game%29) — a structure gauge fills from blocked hits, a full gauge guard-breaks the target for a finisher; a successful parry lets you stun or throw the enemy in a chosen direction; enemies can be kicked off ledges; improvised objects are weapons. Checked: WebFetch of the page.
- [Bushido Blade (Wikipedia)](https://en.wikipedia.org/wiki/Bushido_Blade_%28video_game%29) — no health bars; most hits kill outright, but limb hits disable in stages (slower, lose a hand so you cannot block two-handed or throw, crippled legs force a crawl); three stances. Checked: WebFetch of the page. Weapon dropping not mentioned.
- [Absolver (Wikipedia)](https://en.wikipedia.org/wiki/Absolver) — taking damage can make you drop your weapon, and anyone can pick it up; cards carry a speed value, a damage value and secondary effects such as guard break. Grabs and throws not mentioned. Checked: WebFetch of the page.
- [Half Sword combat guide (The Game Slayer)](https://thegameslayer.com/guides/half-sword-the-complete-offensive-combat-guide/) — Q or E grabs with the chosen hand while the free hand or weapon keeps hitting; grabs chain into free-hand slashes and kicks; the kick is considered overpowered against heavy weapons; thrown weapons miss if pressed too early or too late mid-swing. No numeric windows. Checked: WebFetch of the page.
- Unverified lead, not opened: the For Honor fandom Guard Break page (402 to fetch) was summarised by a search engine as a 300 ms counter-guard-break sweet spot starting when the guard break lands. Treat that number as unconfirmed.

### 3. Muay Thai technique reference

- [Muay Thai (Wikipedia)](https://en.wikipedia.org/wiki/Muay_Thai) — teep (foot-thrust, "foot jab"): mainly defensive, controls distance and knocks an opponent off balance, thrown fast; roundhouse (te tat): whole-body hip rotation, low or mid kicks disrupt the front leg, defended by shin check, a caught mid kick can be swept; knee (khao): straight, diagonal, curving, horizontal, flying, mostly used in the clinch; elbow (sok): horizontal, diagonal, uppercut, downward, spinning; used where hooks are too long, diagonal is faster but weaker, can cut brows; clinch (chap kho): hands behind the head (not interlocked), forearms on the collarbones, sets up knees, elbows and throws, exit by pushing the head back or elbowing. Only the first 100000 of 207524 characters were read. Checked: WebFetch of the page.
- [Clinch fighting (Wikipedia)](https://en.wikipedia.org/wiki/Clinch_fighting) — double collar tie in Muay Thai controls the opponent for knees to head and body; elbows and short hooks and uppercuts work from the single collar tie; the clinch can end in takedowns, throws or sweeps; keep your arms inside the opponent's. Checked: WebFetch of the page.

### 4. Godot 4: carry/throw, ragdoll knockdown and get-up, equipment attachment

- [DanilKhmyrov/godot-active-ragdoll](https://github.com/DanilKhmyrov/godot-active-ragdoll) — licence MIT (LICENSE file, "Copyright (c) 2026 Danil Khmyrov"; the addon folder has its own copy). Godot 4.4+, Jolt or Godot Physics. Knockdown: `addons/active_ragdoll/active_ragdoll.gd`, `knock(bone, impulse, how="fall", v)` (line 786; calls `start(v)` then `fall()` or `collapse()` if not yet physical, or `release(how)` if in puppet mode, then `_blow()`), with `start()` line 400, `fall()` line 475 (arms brace), `collapse()` line 464 (legs first), `puppet_hit(...)` line 659 for a hit that may stagger or topple, `hit()` 491 and `stagger()` 545 for non-puppet reactions. Get-up: `lying_face_down()` 1519, `lying_on_back()` 1512, `roll_over()` 1526, `get_up_transform(character, clip_hips)` 1596 (places the character on the lying body, matching yaw), static `clip_pose(skeleton, anim, bone, t)` 1614, `get_up(duration, blend)` 1640 (puppet mode with strength 0.3 tweened to 1.0 over `blend`). Driver code: `demo/character.gd`, `knock_down()` line 188 (`ragdoll.knock(bone, impulse, "fall", velocity)`), `get_up()` line 227 (picks clip "GetUpFront" or "GetUp", rolls over if on a side, snaps the character with `get_up_transform`, slows the clip to 0.4 speed and tweens to 1.0 over 0.5 s, calls `ragdoll.get_up(clip.length + 0.35, 0.35)`, waits, then idles), `shove()` 162, `kill()` 170. The face-down get-up is built in code in `demo/getup_front.gd`. Requires a skeleton retargeted to humanoid bone names; `RagdollProfile.humanoid()` gives 15 bodies and 75 kg; mannequin and animations are Quaternius CC0. Checked: `gh repo view` and `gh api` (licence, file tree), `curl` of raw README, character.gd, getup_front.gd and active_ragdoll.gd and reading the functions.
- [cptfurball/basic-first-person-prop-pickup](https://github.com/cptfurball/basic-first-person-prop-pickup) — licence CC0-1.0 (LICENSE file, "CC0 1.0 Universal"). It is Godot 3 code (`player/container.gd` extends Spatial and uses `onready`/`export`), so it must be ported to Godot 4. Idea: a raycast picks a rigid body, toggling pickup attaches it to a container node at a default offset of 1.5 m ahead, mouse wheel changes distance, a blocked object is dropped, throw uses an exported `throw_power`. Checked: WebFetch of the page, `gh api` for licence and `container.gd`.
- [Godot docs, RigidBody3D](https://docs.godotengine.org/en/stable/classes/class_rigidbody3d.html) — use `freeze` with `FREEZE_MODE_KINEMATIC` for a held body, `apply_central_impulse()` once for a throw (impulses are time-independent), avoid setting `linear_velocity` every frame, avoid parenting a RigidBody3D under a moving node. Checked: WebFetch of the page.
- [Godot docs, PhysicalBoneSimulator3D](https://docs.godotengine.org/en/stable/classes/class_physicalbonesimulator3d.html) — `physical_bones_start_simulation(bones)` can simulate only a named subset of bones; `physical_bones_add_collision_exception(rid)` keeps bones from hitting a body. Checked: WebFetch of the page.
- [Godot docs, BoneAttachment3D](https://docs.godotengine.org/en/stable/classes/class_boneattachment3d.html) — properties `bone_name`, `bone_idx`, `override_pose` (leave false so it only follows the bone), `use_external_skeleton`, `external_skeleton`. The page has no equip/unequip example: equip by adding a BoneAttachment3D under the Skeleton3D, setting `bone_name`, and parenting the helmet to it; unequip by `reparent()` or `queue_free()` (my inference, not from the page). Checked: WebFetch of the page.
- [Godot forum, grab/carry/throw thread](https://forum.godotengine.org/t/how-to-make-it-possible-to-grab-carry-throw-objects/42953) — only a throw snippet, `apply_central_impulse(direction * 5)`; the poster's arc came from using object-minus-player instead of the forward direction. Low value. Checked: WebFetch of the page.

### 5. Shops and merchants

- [Daggerfall Unity, FormulaHelper.cs](https://github.com/Interkarma/daggerfall-unity/blob/master/Assets/Scripts/Game/Formulas/FormulaHelper.cs) — licence MIT (LICENSE file, "Copyright (c) 2009-2023 Daggerfall Workshop"). `CalculateCost(baseValue, shopQuality 0-20)` = `2 * (cost * (shopQuality-10)/100 + cost)`, so shop quality moves price by +/-10% around 2x base. `CalculateTradePrice(cost, shopQuality, selling)` blends merchant skill and player skill and personality: merchant levels are `5*(shopQuality-10)+50`, the sell side weighs skill 179/256 and personality 51/256, the buy side weighs 192/256, so the player's skill and personality raise sell and lower buy prices. `CalculateItemRepairCost` is 10% of base value through the same shop quality. Checked: `gh api` (licence), `curl` of the raw file and reading lines 2005-2130.
- [Bannerlord economy dev blog (GameBanshee)](http://www.gamebanshee.com/k4cr3) — each town has a daily spending budget per goods category scaled by prosperity (example: prosperity 5000 gives 500 denars for grain); prices follow supply and demand; buying raises the price (a horse 100 to 106 to 113 denars, about 6% per unit); each shop has its own price, so buyers pick the cheapest. No buy/sell margin given. Checked: WebFetch of the redirected page.
- [KCD, Final Offer perk (Fextralife)](https://kingdomcomedeliverance.wiki.fextralife.com/Final+Offer) — haggling has a merchant patience meter; when it runs out the trade fails unless you hold the perk, which gives one more offer; the price moves toward the midpoint of the bargain bar. No percentages. Checked: WebFetch of the page.

### 6. Civilian reaction to violence

- [Red Dead Redemption 2 NPC preview (Mein-MMO)](https://mein-mmo.de/en/in-red-dead-redemption-2-npcs-respond-directly-to-your-actions,231087/) — holstered weapon reads as peaceful and NPCs greet you; a drawn weapon, even unaimed, makes them keep distance; reactions vary per character: some beg on their knees, some draw weapons and fight; timid NPCs can be talked into handing money; murder gives a much higher bounty than robbery. Checked: WebFetch of the page.
- [NPC Activity mod for GTA V (GTA5-Mods)](https://www.gta5-mods.com/scripts/npcactivity) — civilians flee, shout or call the police when you draw or fire a weapon; 50% chance a civilian calls the police; police give a wanted level instantly; NPCs only react if they can see you and face you. Checked: WebFetch of the page (fan mod, not Rockstar's rules).
- [KCD guide, world and NPCs (GamePressure)](https://www.gamepressure.com/kingdom-come-deliverance/world-exploration-npcs/z7a886) — killing an innocent with witnesses present is a crime; minor offences get a warning first; reputation is per location and per social group; guards of the location are alerted; paying the fine is the cheap exit; a bloody or dirty player is treated worse. Witness rules and durations are not documented there. Checked: WebFetch of the page.
- [RDR2 Wccftech interview](https://wccftech.com/rockstar-talks-about-rdr2-evolved-npcs/amp/) — design goal is not a binary good/evil system; animals and people react to what the player does; no decision rules published. Checked: WebFetch of the page. Low value.

### Failed URLs (not cited as evidence)

- https://forhonor.fandom.com/wiki/Guard_Break (402)
- https://mordhau.fandom.com/wiki/Combat?oldid=3196 (402)
- https://kingdom-come-deliverance.fandom.com/wiki/Clinch_Master (402)
- https://mountandblade.fandom.com/wiki/Trade (402)
- https://www.gameskinny.com/tips/how-to-throw-weapons-in-mordhau/ (403)
- https://en.uesp.net/wiki/Skyrim:Barter (403)
- https://app.uesp.net/wiki/Skyrim:Commerce (403)
- https://app.uesp.net/wiki/Daggerfall_Mod:Daggerfall_Unity/Bible/Mercantile (403)
- https://techraptor.net/gaming/news/mount-blade-ii-bannerlord-economy-and-trade-detailed (403)
- https://thefilibusterblog.com/kingdom-come-deliverance-2-tips-for-securing-better-prices/ (403)
- https://www.tweaktown.com/news/114388/gta-6-npcs-get-personality-traits-that-decide-whether-they-flee-or-fight-back/index.html (403)
- https://www.gamespot.com/articles/red-dead-redemption-2s-world-is-full-of-snitches/1100-6462203/ (403)
- https://store.epicgames.com/news/how-half-sword-makes-bloody-brutal-medieval-combat-feel-real (403)
- https://www.sportskeeda.com/esports/haggling-kingdom-come-deliverance-2-explained (405)
- https://chivalry2.wiki.gg/wiki/Combat (401)
- https://en.wikipedia.org/wiki/Push_kick (404)
- https://www.pcgamer.com/games/rpg/i-messed-up-so-bad-in-kingdom-come-deliverance-2-that-i-was-literally-branded-a-criminal-and-hours-later-im-still-shunned-by-society/ (opened, body cut off, no content)
- https://www.gamesradar.com/games/grand-theft-auto/a-fundamental-red-dead-redemption-2-system-provided-the-basis-for-how-gta-6s-npcs-work-but-it-was-nearly-cut-because-of-an-ambitious-rockstar-studio-head/ (opened, headline only)
- https://kingdomcomedeliverance.wiki.gg/wiki/Speech_and_Persuasion (opened, no haggling content)

_Independent re-check (me, 2026-12-03): 26 cited links; 24 returned 200 directly; 2 (Wikipedia: Sifu, Bushido Blade) had bracket-breaking URLs, fixed and confirmed 200. All 26 verified._
