# Tramontane — game design

Working title (my call): **Tramontane**, the cold north wind of the Languedoc coast.
Written 2026-11-29. Status: awaiting approval.

Lines marked **(my call)** are choices I made, not things the owner asked for. Everything else comes from what they said.

## 1. Intent and why

An original 3D medieval open-world action game for Windows, published on itch.io.

You play a knight on the Mediterranean coast of medieval France. You fight with period weapons in weighty melee, follow a story, and are free to ignore it: rob travellers, pick pockets, break into houses, trade, sail, get rich, upgrade your gear, and eventually hunt giant monsters.

The owner has shipped many small browser games. This is meant to be the large one: a realistic-looking world with real castles and towns, the best lighting the machine can run, and enough systems that "you can pretty much do anything".

Reference feel, described by genre only: directional first-person melee duels; a third-person open-world adventure with a plot; outlaw-hero robbery; soulslike giant bosses. Nothing is copied from any existing game: no names, characters, maps, art or music.

## 2. Goals

The game is built in three stages. Each stage ends in something playable and publishable.

**Stage 1 — The Walled Port (first release).** One region, fully playable:
- A walled port town, its castle keep, and the surrounding salt marsh, pine wood and road.
- Melee combat with swords, axes, maces, polearms, bows and shields.
- First-person and third-person view, switchable at any time.
- Stealing: pickpocketing, burglary, highway robbery, a bounty, guards who respond.
- The first chapter of the main questline: about six quests with choices, ending in a boss duel.
- About eight side quests.
- The battle arena: a sandbox mode for fighting goblins, bandits and knights with no story.
- Money, merchants, a blacksmith who upgrades weapons and armour.
- Day and night, weather, save and load, a settings menu with graphics presets.

**Stage 2 — The Sea.** A sailable ship, two more port regions, goods with prices that differ by port, ship upgrades, sea encounters.

**Stage 3 — The Beasts and the Crown.** Giant boss monsters drawn from Provençal folklore (the Tarasque of the Rhône first), reachable once you are rich and well-armed, then the capital, the king and the end of the main story.

This document designs Stage 1 in detail and Stages 2 and 3 in outline. Each later stage gets its own design before it is built.

## 3. Non-goals

- Multiplayer of any kind.
- One seamless map. Regions are separate and joined by sailing.
- Full hardware path tracing.
- Voice acting. Dialogue is text. **(my call)**
- A character creator. You play one named knight. **(my call)**
- Riding horses in Stage 1. Considered again for Stage 2. **(my call)**
- Controller support in Stage 1. Keyboard and mouse first. **(my call)**
- A browser build.

## 4. Anti-goals

These would make it a failure even if it runs:
- Looking like a prototype built from boxes. Models are made properly in Blender or come from scanned libraries.
- Combat where hits are hard to see or feel. Every action must be smooth, visible and have a consequence (the owner's standing preference from earlier games).
- Any asset whose licence does not clearly allow publishing in a game on itch.io.
- Padding the download to reach a size target.
- A frame rate the owner's own laptop cannot hold.
- Recreating a specific existing game.

## 5. Constraints

**The machine it is built and tested on**
- NVIDIA RTX 3050 Ti laptop GPU, 4 GB video memory.
- 15.4 GB RAM, usually nearly full. Build and test lightly; never leave extra processes running; never close the owner's apps.
- AMD Ryzen 7 5800HS, 8 cores. 167 GB free disk.
- Blender 5.3 at `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`, driven headless. About 90 Blender skills are installed under `SunSmart/.claude/skills/`; load `blender-director` and the matching style skill before modelling.

**Performance targets (my call)**
- 1080p at 60 frames per second on the Medium preset on the machine above, never below 45 in town.
- Video memory in use under 3.2 GB. Game RAM under 5 GB.

**Publishing**
- Windows download on itch.io, uploaded with itch's `butler` tool because the build will exceed the browser uploader's roughly 2 GB limit.
- Expected size 2–3 GB.
- Assets: CC0 only, unless the owner approves a specific exception. Every asset is logged in `CREDITS.md` with source URL and licence at the moment it is added.
- The owner's `SunSmart/itch-assets/` packs are not used unless a pack's licence is checked and logged first.

**Sources already checked**
- Quaternius Universal Animation Library 1 and 2: CC0, Godot-compatible, one shared humanoid rig, melee combos in the free tier. Sword-specific coverage is not yet confirmed; gaps are filled by animating in Blender.
- Poly Haven and ambientCG: CC0 scanned textures, HDR skies and models.

## 6. Approaches considered

**Engine**
| Option | Verdict |
|---|---|
| Godot 4 | **Chosen (my call, owner did not object).** About 150 MB, runs headless, scenes and scripts are text files that can be written and tested without the editor open. Real-time bounce lighting, reflections and fog. |
| Unreal Engine 5 | Rejected. Closest to the reference look, but the editor needs far more RAM and video memory than this machine has, and it cannot be driven well without its GUI. |
| Browser (three.js), like the earlier games | Rejected. Cannot reach this look or size. |

**Look**
| Option | Verdict |
|---|---|
| Realistic world, helmeted and hooded people | **Chosen by the owner.** Scanned stone, terrain, water and sky. People are built in Blender and wear helmets, coifs, hoods and veils, which fits the knight and outlaw themes and hides faces, the hardest thing to make well. About 2–3 GB. |
| Stylized throughout | Rejected. Under 1 GB and fast, but not the look asked for. |
| Fully realistic with bare faces | Rejected. Free realistic humans look uncanny, and 4 GB of video memory struggles. |

**World structure**
| Option | Verdict |
|---|---|
| Separate regions joined by sailing | **Chosen (my call, owner did not object).** Each port and its countryside is one map. Fits video memory and makes sailing meaningful. |
| One seamless open world | Rejected. Needs streaming technology and memory this project cannot afford. |

## 7. The world

**Setting (my call).** The Languedoc and Provence coast around 1290. The places and their layouts are real. The kingdom, its royal house and every person are invented, and the world has goblins and great beasts in it.

**Stage 1 region: Aigues-Mortes and the Camargue.** A real walled port built by the French crown as its crusade harbour. The real town is a rectangle of walls about 550 m by 300 m with twenty towers and ten gates, a street grid inside, and a great round keep, the Tour de Constance, at one corner. Around it lie salt pans, lagoons, reed marsh and umbrella-pine woods. The land is flat, which suits the machine.

The town layout follows the real wall line, gates, keep and street grid, taken from open map data (the owner has an existing open-map pipeline in `city-fold/series`). Individual houses are invented.

**Places in the region**
- The town: market square, church, tavern, smithy, merchant's hall, harbour quay, poor quarter. About six buildings have interiors; the rest are facades. **(my call)**
- The keep: gatehouse, great hall, stair, roof, cell. The final duel happens here.
- The salt works: pans, salt heaps, workers' huts.
- The pine wood: the outlaw camp, which becomes the player's base.
- The royal road and causeway: where tax carts and merchants travel and can be robbed.
- A ruined chapel and a marsh island: side locations.

**Time and weather.** A day lasts about 40 real minutes **(my call)**. Clear, haze, mistral wind, rain. People follow the clock.

## 8. Story

**The main questline (the owner's).** You were once a high-ranking noble. You were caught in a scandal, stripped of everything and exiled as a low-ranking knight. You work your way back up until you kill the king, marry the princess and rule the kingdom.

**How I have filled that in (my call).**
- The king, the princess and the royal house are invented, ruling an invented kingdom on the real coast, so no real historical person is killed or married.
- The scandal: you were caught with the princess. Whether the charge was fair is something the player's choices colour. This is why marrying her is the ending.
- The climb is a ladder of ranks, each earned by a chapter of the story: landless knight, sworn knight, lord of a town, sea lord, champion of the realm, king.
- At every rung you can climb by loyal service, by outlawry, or by a mix. Both roads reach the throne; they change who stands with you at the end.

**How the questline spreads across the stages**
- **Stage 1: landless knight to lord of the port.** You arrive in exile at the walled port, posted under the crown's salt-tax farmer, who runs the town and squeezes the salt workers. Six main quests: arrival and humiliation; proving yourself to the garrison or to the outlaws in the pine wood; the tax-cart job, guarding it or robbing it; a night inside the keep; choosing your side openly; the duel with the tax farmer's champion in the keep. You end as lord of the port.
- **Stage 2: lord to sea lord.** Wealth, ships and allies in other ports. Word from court, and letters from the princess.
- **Stage 3: champion to king.** Slaying the great beasts makes you the realm's hero and gives you the arms to march on the capital, kill the king, marry the princess and rule.

**Side quests (the owner's "other quests you can do while being a knight").** Self-contained jobs taken from people in the world, independent of the main line: bounties, escorts, debts, feuds, lost goods, a tournament. Stage 1 ships with about eight **(my call)**. The quest system is data-driven so more can be added later as extra content packs without touching the engine code.

## 8a. The battle arena (the owner's)

A sandbox mode opened from the main menu, separate from the story and its save.
- Pick your weapons and armour from everything in the game.
- Pick what you fight: goblins, bandits, guards, knights, and later the monsters.
- Pick how many and in what waves, or choose endless waves.
- No story, no consequences, instant restart.

**(my calls)** The arena is a real place in the world too, a tournament ground outside the town walls. Goblins live in the game's world as marsh raiders, so they also appear in side quests. The arena ships as soon as combat works, at milestone 2, so there is something fun to play early.

## 9. Systems

Each system is its own unit with a small, stated interface, so it can be built and tested alone.

**Player.** One body used in both views. Third person: orbit camera on a spring arm. First person: camera at the head, head mesh hidden, real arms and weapon visible. `V` switches. Walk, run, sprint, crouch, jump, climb ledges, swim.

**Combat.**
- Four attack directions (left, right, overhead, thrust) chosen by mouse movement as the attack starts.
- Block must match the direction; a block timed at the last moment is a parry that staggers.
- Stamina limits attacks, blocks and sprinting.
- Weapons differ by reach, speed and damage type (cut, crush, pierce). Armour differs by what it resists.
- Every hit shows: hit-pause, a body reaction, a weapon trail, sound, blood, and visible damage on the target.
- Lock-on in third person.
- Enemies use the same moves and rules as the player.
- Bows with a drawn arc and dropped arrows.

**People.** One shared skeleton. Outfits are modular pieces built in Blender: helmets, mail coifs, padded coats, surcoats, hoods, cloaks, veils, straw hats. Stage 1 archetypes: knight, guard, outlaw, salt worker, townsman, townswoman, merchant, monk. Goblins are a smaller, hunched build on the same skeleton, masked and hooded. **(my call)**

**Rank.** The player holds a rank on the ladder in section 8. Rank changes how people address you, which doors and quests open, what the blacksmith will sell you, and what guards will overlook.

**Daily life.** Each person has a home, a job and a routine by the clock. They see with a vision cone and hear noise. They react to drawn weapons, theft, bodies and the player's reputation.

**Crime and reputation.**
- Pickpocketing: from behind, crouched, a short timing test; harder in daylight and in crowds.
- Burglary: locked doors need a pick or a key; owners sleep at night.
- Robbery: threaten travellers and carts on the road; they pay, flee or fight.
- Witnesses create a bounty in that region. Guards challenge you; you can pay, surrender to the cell, run or fight.
- Stolen goods sell only to the fence at the outlaw camp.
- Two reputations: with the crown and with the common people. Giving coin to the poor raises the second; common folk then hide you and pass on tips. **(my call)**

**Quests and dialogue.** Quests are data files: stages, objectives, conditions and outcomes. Dialogue is branching text with choices. A journal lists active and finished quests.

**Economy.** Coins, an inventory limited by weight, merchants with stock and prices, a blacksmith who upgrades weapons and armour through tiers for coin and materials.

**Lighting and rendering.** Godot's Forward+ renderer with real-time global illumination, screen-space reflections, ambient occlusion, volumetric fog and a physical sky that moves with the clock. A water shader for sea, lagoon and salt pans. Level-of-detail models and occlusion culling in town. Textures at 2K for hero objects and 1K otherwise. Three graphics presets.

**Saving.** Manual saves and an autosave on entering buildings and finishing quest stages.

**Sound.** CC0 effects and music only.

**Interface.** A small heads-up display: health, stamina, compass, bounty. Inventory, journal, map and trade screens. Plain, period-flavoured, readable.

## 10. How it is built and checked

**Folder layout**
```
tramontane/
  docs/         this design and the build plans
  game/         the Godot project
  tools/        Blender scripts, asset download and map-import scripts
  assets-src/   downloaded source assets, kept out of the Godot project
  CREDITS.md    every asset, its source and licence
```

**Checking without a person at the keyboard.** A debug layer in the game, on only in test builds, lets a script teleport, set the clock, spawn people, step the simulation and save a screenshot. A bot that plays using only real inputs runs the questline end to end. Frame time and video memory are measured on the owner's machine at each milestone. The game is checked by running it, not only by reading the code.

**Milestones for Stage 1**
1. **Proof of look.** Godot installed; one lit stone courtyard with scanned materials; the knight walking in both views; frame rate and memory measured. This is a go or no-go check on the engine and the art approach before anything else is built.
2. **Combat and the arena.** The full fight system, goblins, bandits and knights as enemies, and the battle arena mode playable from the menu.
3. **The region.** Town, keep, marsh, wood and road, with day, night and weather.
4. **People and crime.** Routines, senses, guards, theft, bounty, reputation.
5. **Quests and economy.** The six main quests, the side quests, dialogue, ranks, merchants, blacksmith, saving.
6. **Finish and publish.** Menus, presets, sound, performance pass, Windows build, itch.io page.

Each milestone gets its own build plan.

## 11. Stages 2 and 3 in outline

**Stage 2.** A small trading ship steered by wind and sail on a sea map between three ports. Two new regions (candidates: Marseille and Collioure). Goods such as salt, wine, cloth, olive oil and spice with prices that differ by port and shift over time. Ship upgrades. Pirates and patrols.

**Stage 3.** Giant monsters from regional legend, each with its own arena and learned attack patterns: the Tarasque first, then others. Reaching them needs the wealth and gear earned in Stage 2. The main story ends here.

## 12. Rules that settle the hard cases (all my calls)

**If the look does not fit the machine at milestone 1.** The realistic look is kept. What gives way, in this order: real-time bounce lighting becomes baked lighting for buildings with a cheaper live method for moving things; then the game renders below 1080p and upscales; then fog and reflections drop a quality step. "Go" needs both the measured targets in section 5 and the owner looking at it and saying it looks right.

**Licences.** CC0 is the rule for art, sound and music. Code libraries and Godot add-ons under MIT, fonts under the Open Font License, and open map data under its attribution licence are allowed, each credited in `CREDITS.md`.

**How deep the two roads go in Stage 1.** One questline, not two. The first and last quests are shared; the middle four each have a loyal version and an outlaw version of the same event (guard the cart or rob it). "Loyal" means loyal to the garrison and the crown, not to the tax farmer: on the loyal road you uncover that he is cheating the crown, so both roads end in the same duel.

**Stages are updates to one game.** Stages 2 and 3 are updates to the same itch.io game, and saves carry forward. So Stage 1's save format is versioned and already holds rank, both reputations, inventory and per-region state.

**Killing.** Anyone can be attacked. Ordinary people die and stay dead, and a dead quest-giver fails their side quest. A small set of people the main story needs cannot die before their moment: they fall, yield and recover. The tax farmer stays behind the keep's walls until the finale.

**No deadline; cut order if Stage 1 runs long.** Dropped first to last: swimming, extra weather types, bows, burglary of more than two houses, side quests beyond four. Combat, both views, the town and keep, robbery and bounty, the main questline and the arena are never cut.

**The owner plays every milestone.** Each milestone ends with a build the owner plays. Combat feel at milestone 2 is signed off by the owner's hands, not by a bot.

## 13. Left to the builder

- All numbers: damage, stamina, prices, bounty sizes, timings. Tune by playing.
- Exact building count and street dressing.
- Which animations come from the library and which are made in Blender.
- The exact Godot version: use the latest stable release from the official download page on the day the build starts.
- Which global-illumination method wins on this machine, decided by measurement at milestone 1.
- Names of all characters.
- Screen layouts.

## 14. Requested for later (the owner's, 2026-12-01)

- **Shield sliding:** jump, then ride the shield down slopes and steps like a sled, steering with the mouse; ends on flat ground or a hit. (My call: it uses the knight's heater shield and the existing slope physics, and costs a little shield wear.)
- **Gliding:** a cloth glider, period-styled (a waxed linen wing on an ash frame rather than a modern paraglider), opened in the air to glide down from walls and towers, using stamina. Fits the coast's wind and the wall-walks.
- **Combat in the Chivalry 2 vein (the owner's reminder):** first-person-friendly directional melee with feints (cancel a wind-up into another blow), ripostes (a fast counter straight after a parry), chambers (meet a blow with the same blow at the right moment), combos, kicks to break guards, and held heavy attacks. Built on the existing Fighter state machine; next combat pass after the countryside.
Both movement features to add after the story and the wider region; they are written up here so they are not lost.
