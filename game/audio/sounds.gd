extends RefCounted
## Every sound file the game uses, by role. Paths are relative to DIR and are
## listed explicitly: exported builds cannot list imported files at run time.
## tools/prepare_audio.py puts the files in place under these names.

const DIR := "res://assets/audio/"

## Footstep variations per surface.
const FOOTSTEPS := {
	"stone": ["footsteps/stone_1.ogg", "footsteps/stone_2.ogg", "footsteps/stone_3.ogg",
		"footsteps/stone_4.ogg", "footsteps/stone_5.ogg", "footsteps/stone_6.ogg"],
}
const MAIL := ["footsteps/mail_1.ogg", "footsteps/mail_2.ogg", "footsteps/mail_3.ogg", "footsteps/mail_4.ogg"]
const LEATHER := ["footsteps/leather_1.ogg", "footsteps/leather_2.ogg", "footsteps/leather_3.ogg", "footsteps/leather_4.ogg"]
const LAND := ["footsteps/land_1.wav", "footsteps/land_2.wav", "footsteps/land_3.wav"]
const THUD := ["footsteps/thud_1.ogg", "footsteps/thud_2.ogg", "footsteps/thud_3.ogg"]
const MAIL_HEAVY := ["footsteps/mail_heavy_1.wav", "footsteps/mail_heavy_2.wav"]
const CLOTH := ["footsteps/cloth_1.ogg", "footsteps/cloth_2.ogg", "footsteps/cloth_3.ogg"]

const BEDS := {
	"wind_day": "ambience/wind_day.wav",
	"wind_night": "ambience/wind_night.wav",
	"cicadas_a": "ambience/cicadas_a.ogg",
	"cicadas_b": "ambience/cicadas_b.ogg",
	"birds": "ambience/birds.ogg",
	"crickets": "ambience/crickets.mp3",
	"crickets_far": "ambience/crickets_far.mp3",
}
const ONE_SHOTS := {
	"crow": "oneshots/crow.ogg",
	"gull_1": "oneshots/gull_1.wav",
	"gull_2": "oneshots/gull_2.wav",
	"gull_3": "oneshots/gull_3.wav",
	"anvil": "oneshots/anvil.ogg",
	"creak_1": "oneshots/creak_1.ogg",
	"creak_2": "oneshots/creak_2.ogg",
	"timber_creak": "oneshots/timber_creak.ogg",
	"gust": "oneshots/gust.ogg",
	"door_far": "oneshots/door_far.ogg",
}
const TORCH := "torch/crackle.wav"
const MUSIC := {
	"explore": ["music/explore_1.mp3", "music/explore_2.mp3"],
	"night": ["music/night_1.mp3"],
}
const COMBAT := {
	"swish": ["combat/swish_1.wav", "combat/swish_2.wav", "combat/swish_3.wav", "combat/swish_4.wav", "combat/swish_5.wav"],
	"hit": ["combat/hit_1.ogg", "combat/hit_2.ogg", "combat/hit_3.ogg", "combat/hit_4.ogg"],
	"block": ["combat/block_1.ogg", "combat/block_2.ogg", "combat/block_3.ogg", "combat/block_4.ogg"],
	"parry": ["combat/parry_1.ogg", "combat/parry_2.ogg", "combat/parry_3.ogg"],
	"fall": ["combat/fall_1.ogg", "combat/fall_2.ogg", "combat/fall_3.ogg"],
}
## Files imported as loops (their .import sidecars are written by prepare_audio.py).
const LOOPING := ["ambience/wind_day.wav", "ambience/wind_night.wav", "ambience/crickets.mp3", "torch/crackle.wav"]

static var _cache: Dictionary = {}


## The stream at a path relative to DIR, or null if it is missing.
static func stream(rel: String) -> AudioStream:
	if _cache.has(rel):
		return _cache[rel]
	var path := DIR + rel
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		s = load(path) as AudioStream
	else:
		push_warning("sounds: %s is missing" % path)
	_cache[rel] = s
	return s


## Full res:// paths of every file named above.
static func all_paths() -> PackedStringArray:
	var rels: Array = []
	for group in [FOOTSTEPS, MUSIC, COMBAT]:
		for key in group:
			rels.append_array(group[key])
	for list in [MAIL, LEATHER, LAND, THUD, MAIL_HEAVY, CLOTH]:
		rels.append_array(list)
	rels.append_array(BEDS.values())
	rels.append_array(ONE_SHOTS.values())
	rels.append(TORCH)
	var out := PackedStringArray()
	for rel in rels:
		out.append(DIR + String(rel))
	return out
