extends Node
## Game clock. hour runs 0-24; a full day lasts day_length_minutes of real time.

signal hour_changed(h: float)

var hour := 9.0
var day := 1
var day_length_minutes := 40.0
var running := true


func set_hour(h: float) -> void:
	hour = fposmod(h, 24.0)
	hour_changed.emit(hour)


func advance(seconds: float) -> void:
	var h := hour + seconds * 24.0 / (day_length_minutes * 60.0)
	if h >= 24.0:
		day += int(h / 24.0)
	set_hour(h)


func is_night() -> bool:
	return hour < 6.5 or hour > 18.5


func _process(delta: float) -> void:
	if running:
		advance(delta)
