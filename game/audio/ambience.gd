extends Node
## Outdoor ambience that follows the clock. Layered loops cross-fade through
## the day (day: light wind, cicadas, distant birds; dusk: crickets come in as
## the birds fade; night: crickets and wind) and sparse one-shots are placed
## out around the listener. Every change fades over seconds.

signal one_shot_played(id: String, position: Vector3)

const Sounds := preload("res://audio/sounds.gd")
const LoopLayer := preload("res://audio/loop_layer.gd")

const DAY_LAYERS: Array[String] = ["wind_day", "cicadas_a", "cicadas_b", "birds"]
const NIGHT_LAYERS: Array[String] = ["wind_night", "crickets", "crickets_far"]
## layer -> [gain in dB at full level, self-overlap seconds (0 = the file loops itself)]
const BEDS := {
	"wind_day": [5.0, 0.0],
	"wind_night": [6.0, 0.0],
	"cicadas_a": [11.0, 3.0],
	"cicadas_b": [13.0, 3.0],
	"birds": [-5.0, 2.5],
	"crickets": [3.0, 0.0],
	"crickets_far": [6.0, 3.0],
}
const FADE_SECONDS := 6.0
## id -> [day weight, night weight, nearest m, farthest m, lowest m, highest m, volume dB]
const ONE_SHOTS := {
	"crow": [1.0, 0.0, 35.0, 70.0, 8.0, 20.0, -6.0],
	"gull_1": [0.5, 0.0, 40.0, 80.0, 15.0, 30.0, 0.0],
	"gull_2": [0.5, 0.0, 40.0, 80.0, 15.0, 30.0, 0.0],
	"gull_3": [0.5, 0.0, 40.0, 80.0, 15.0, 30.0, 0.0],
	"anvil": [0.8, 0.0, 55.0, 75.0, 1.0, 2.0, -5.0],
	"creak_1": [0.4, 0.5, 10.0, 20.0, 1.0, 4.0, -10.0],
	"creak_2": [0.4, 0.5, 10.0, 20.0, 1.0, 4.0, -10.0],
	"timber_creak": [0.3, 0.6, 12.0, 22.0, 1.0, 4.0, -4.0],
	"gust": [0.7, 0.9, 20.0, 35.0, 5.0, 12.0, 2.0],
	"door_far": [0.3, 0.5, 40.0, 60.0, 1.0, 3.0, -6.0],
}
const SHOT_GAP_MIN := 9.0
const SHOT_GAP_MAX := 28.0
## The smithy lies beyond the east wall: the hammer always comes from there.
const ANVIL_BEARING := -PI * 0.5

var one_shots_enabled := true

var _layers: Dictionary = {}
var _next_shot := 0.0
var _last_shot := ""


# --- how loud each layer wants to be, 0 to 1, by hour ---

static func day_amount(h: float) -> float:
	return smoothstep(5.5, 8.0, h) * (1.0 - smoothstep(17.5, 20.5, h))


static func night_amount(h: float) -> float:
	return clampf(1.0 - smoothstep(4.5, 7.0, h) + smoothstep(18.0, 21.0, h), 0.0, 1.0)


static func layer_targets(hour: float) -> Dictionary:
	var h := fposmod(hour, 24.0)
	var night := night_amount(h)
	var cicadas := smoothstep(8.0, 11.0, h) * (1.0 - smoothstep(17.0, 19.5, h))
	var crickets := clampf(1.0 - smoothstep(4.5, 6.5, h) + smoothstep(17.5, 20.5, h), 0.0, 1.0)
	return {
		"wind_day": 1.0 - night,  # the two winds always add up to one
		"wind_night": night,
		"cicadas_a": cicadas,
		"cicadas_b": cicadas * 0.8,
		"birds": smoothstep(5.0, 6.5, h) * (1.0 - smoothstep(17.5, 20.0, h)),
		"crickets": crickets,
		"crickets_far": night,
	}


static func one_shot_weight(id: String, hour: float) -> float:
	var h := fposmod(hour, 24.0)
	var row: Array = ONE_SHOTS[id]
	return float(row[0]) * day_amount(h) + float(row[1]) * night_amount(h)


## The one-shots that can be heard at an hour.
static func one_shot_ids(hour: float) -> Array:
	var out: Array = []
	for id in ONE_SHOTS:
		if one_shot_weight(id, hour) > 0.01:
			out.append(id)
	return out


# --- the node ---

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id in BEDS:
		var layer: Node = LoopLayer.new()
		layer.name = id
		add_child(layer)
		layer.fade_seconds = FADE_SECONDS
		layer.setup(Sounds.stream(Sounds.BEDS[id]), &"Ambience", BEDS[id][0], BEDS[id][1])
		_layers[id] = layer
	_next_shot = randf_range(SHOT_GAP_MIN, SHOT_GAP_MAX)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	var targets := layer_targets(Clock.hour)
	for id in _layers:
		_layers[id].target = float(targets[id])
		_layers[id].advance(delta)
	if one_shots_enabled:
		_next_shot -= delta
		if _next_shot <= 0.0:
			_next_shot = randf_range(SHOT_GAP_MIN, SHOT_GAP_MAX)
			_play_one_shot()


func level(layer: String) -> float:
	return _layers[layer].level


func is_layer_playing(layer: String) -> bool:
	return _layers[layer].is_playing()


func layer_length(layer: String) -> float:
	return _layers[layer].length()


func listener_position() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else Vector3.ZERO


func _play_one_shot() -> void:
	var total := 0.0
	var weights: Dictionary = {}
	for id in ONE_SHOTS:
		var w := 0.0 if id == _last_shot else one_shot_weight(id, Clock.hour)
		weights[id] = w
		total += w
	if total <= 0.01:
		return
	var roll := randf() * total
	var chosen := ""
	for id in weights:
		roll -= float(weights[id])
		if roll <= 0.0 and float(weights[id]) > 0.0:
			chosen = id
			break
	if chosen == "":
		return
	_last_shot = chosen
	var row: Array = ONE_SHOTS[chosen]
	var bearing := ANVIL_BEARING + randf_range(-0.3, 0.3) if chosen == "anvil" else randf() * TAU
	var dist := randf_range(row[2], row[3])
	var pos := listener_position() + Vector3(sin(bearing) * dist, 0.0, cos(bearing) * dist)
	pos.y = randf_range(row[4], row[5])
	Audio.play_at(Sounds.stream(Sounds.ONE_SHOTS[chosen]), pos, &"Ambience", row[6], 0.06, 10.0, 250.0)
	one_shot_played.emit(chosen, pos)
