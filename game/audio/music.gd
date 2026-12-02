extends Node
## Quiet exploration music. A track fades in after a while, plays through, and
## a long silence follows before the next. Night has its own, sparser choice.
## The mood follows the clock until set_mood() is called; set `follow_clock`
## true to hand it back.

const Sounds := preload("res://audio/sounds.gd")
const NoRepeat := preload("res://audio/no_repeat.gd")

const MOODS: Array[String] = ["explore", "night", "none"]
## Per-track level in dB, set so each sits under the ambience (the files
## differ in loudness by 11 dB).
const TRACK_DB := {
	"music/explore_1.mp3": -8.0,
	"music/explore_2.mp3": -19.0,
	"music/night_1.mp3": -15.0,
}
const FADE_IN := 8.0
const FADE_OUT := 6.0
const FIRST_WAIT := Vector2(45.0, 90.0)
const SILENCE := Vector2(120.0, 300.0)
const MOOD_CHANGE_WAIT := Vector2(30.0, 60.0)
const FADE_FLOOR_DB := -40.0

var mood := "explore"
var follow_clock := true
var state := "silence"  # "silence", "playing" or "fading_out"
var current_track := ""
var time_to_next := 0.0
var player: AudioStreamPlayer

var _elapsed := 0.0
var _fade := 0.0  # 0 silent, 1 at level
var _pickers: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"music")
	player = AudioStreamPlayer.new()
	player.bus = &"Music"
	add_child(player)
	for m in Sounds.MUSIC:
		_pickers[m] = NoRepeat.new((Sounds.MUSIC[m] as Array).size())
	mood = _clock_mood()
	time_to_next = randf_range(FIRST_WAIT.x, FIRST_WAIT.y)


func _process(delta: float) -> void:
	advance(delta)


## "explore", "night" or "none". Stops following the clock.
func set_mood(m: String) -> void:
	if m not in MOODS:
		return
	follow_clock = false
	_apply_mood(m)


func track_volume_db() -> float:
	return float(TRACK_DB.get(current_track, -12.0))


func advance(delta: float) -> void:
	if follow_clock:
		_apply_mood(_clock_mood())
	match state:
		"silence":
			if mood == "none":
				return
			time_to_next -= delta
			if time_to_next <= 0.0:
				_start_track()
		"playing":
			_elapsed += delta
			_fade = minf(1.0, _fade + delta / FADE_IN)
			_set_volume()
			if _elapsed >= player.stream.get_length():
				_stop(randf_range(SILENCE.x, SILENCE.y))
		"fading_out":
			_fade -= delta / FADE_OUT
			_set_volume()
			if _fade <= 0.0:
				_stop(randf_range(MOOD_CHANGE_WAIT.x, MOOD_CHANGE_WAIT.y))


func _clock_mood() -> String:
	return "night" if Clock.is_night() else "explore"


func _apply_mood(m: String) -> void:
	if m == mood:
		return
	mood = m
	if state == "playing":
		state = "fading_out"
	elif state == "silence":
		time_to_next = randf_range(MOOD_CHANGE_WAIT.x, MOOD_CHANGE_WAIT.y)


func _start_track() -> void:
	var list: Array = Sounds.MUSIC.get(mood, [])
	if list.is_empty():
		return
	current_track = list[(_pickers[mood] as NoRepeat).next()]
	var s := Sounds.stream(current_track)
	if s == null:
		time_to_next = SILENCE.x
		return
	player.stream = s
	_elapsed = 0.0
	_fade = 0.0
	_set_volume()
	player.play()
	state = "playing"


func _stop(wait: float) -> void:
	player.stop()
	state = "silence"
	time_to_next = wait


func _set_volume() -> void:
	player.volume_db = track_volume_db() + FADE_FLOOR_DB * (1.0 - clampf(_fade, 0.0, 1.0))
