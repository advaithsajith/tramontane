extends Node3D
## Something the player can pick up with E. Shown only while `show_if` holds;
## taking it runs `on_take` story actions.

@export var item_name := ""
@export var model := ""
var show_if: Array = []
var on_take: Array = []


func _ready() -> void:
	add_to_group(&"interactable")
	if model != "" and ResourceLoader.exists(model):
		add_child((load(model) as PackedScene).instantiate())
	_refresh()
	Story.changed.connect(_refresh)


func _refresh() -> void:
	visible = Story.check_all(show_if)


func interact_kind(p: Node3D) -> String:
	if not visible:
		return ""
	return "take" if global_position.distance_to(p.global_position) < 2.2 else ""


func interact_label(_kind: String) -> String:
	return "E   Take the %s" % item_name


func take() -> void:
	for a in on_take:
		Story.act(String(a))
	queue_free()
