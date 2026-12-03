extends Node
## Combat sounds. Listens to every Combatant (a node named "Combat" in group
## "combatants") and plays a positional sound at its body: a swish when an
## attack starts, an impact when it is hit, steel on a block, a sharper ring on
## a parry and a body fall on death.

signal played(kind: String, path: String, position: Vector3)

const Sounds := preload("res://audio/sounds.gd")
const NoRepeat := preload("res://audio/no_repeat.gd")

## kind -> [volume_db, pitch centre, pitch range]
const MIX := {
	"swish": [-7.0, 1.0, 0.1],
	"hit": [-2.0, 0.95, 0.07],
	"block": [-3.0, 1.0, 0.06],
	"parry": [-1.0, 1.18, 0.05],
	"fall": [-3.0, 0.9, 0.06],
}

var _pickers: Dictionary = {}


func _ready() -> void:
	for kind in Sounds.COMBAT:
		_pickers[kind] = NoRepeat.new((Sounds.COMBAT[kind] as Array).size())
	get_tree().node_added.connect(_on_node_added)
	for c in get_tree().get_nodes_in_group(&"combatants"):
		attach(c)


func _on_node_added(node: Node) -> void:
	if node.name == &"Combat":
		_try_attach.call_deferred(node)  # it joins its group and makes its fighter in _ready


func _try_attach(node: Node) -> void:
	if is_instance_valid(node) and node.is_in_group(&"combatants"):
		attach(node)


## Connects a combatant's signals. Safe to call twice.
func attach(combatant: Node) -> void:
	if combatant.has_meta(&"combat_sfx"):
		return
	var fighter: Variant = combatant.get(&"fighter")
	if not (fighter is Node):
		return
	combatant.set_meta(&"combat_sfx", true)
	# The swish belongs to the cut itself, not the start of the wind-up.
	if fighter.has_signal(&"released"):
		fighter.released.connect(_on_attack_started.bind(combatant))
	if fighter.has_signal(&"died"):
		fighter.died.connect(_on_died.bind(combatant))
	if combatant.has_signal(&"was_hit"):
		combatant.was_hit.connect(_on_was_hit.bind(combatant))


## Plays one sound of a kind ("swish", "hit", "block", "parry", "fall").
## Returns the path chosen, relative to the audio folder, or "" for an unknown kind.
func play(kind: String, position: Vector3, extra_db := 0.0, pitch := 1.0) -> String:
	if not _pickers.has(kind):
		return ""
	var list: Array = Sounds.COMBAT[kind]
	var path: String = list[(_pickers[kind] as NoRepeat).next()]
	var mix: Array = MIX[kind]
	var p: AudioStreamPlayer3D = get_parent().play_at(Sounds.stream(path), position, &"SFX", mix[0] + extra_db, mix[2], 5.0, 70.0)
	if p != null:
		p.pitch_scale *= float(mix[1]) * pitch
	played.emit(kind, path, position)
	return path


func _where(combatant: Node) -> Vector3:
	var body: Variant = combatant.get(&"body")
	if body is Node3D and (body as Node3D).is_inside_tree():
		return (body as Node3D).global_position + Vector3(0.0, 1.2, 0.0)
	return Vector3.ZERO


func _on_attack_started(_direction: Variant, combatant: Node) -> void:
	play("swish", _where(combatant))


func _on_was_hit(result: Variant, combatant: Node) -> void:
	var outcome := "hit"
	if result is Dictionary:
		outcome = str((result as Dictionary).get("outcome", "hit"))
	var kind := "hit"
	if outcome in ["blocked", "glanced"]:
		kind = "block"       # steel on steel: a guard, or a cut skidding off armour
	elif outcome in ["parried", "clash"]:
		kind = "parry"
	elif outcome in ["dodged", "ignored"]:
		return
	var heavy: bool = result is Dictionary and bool((result as Dictionary).get("heavy", false))
	play(kind, _where(combatant), 3.0 if heavy else 0.0, 0.85 if heavy else 1.0)


func _on_died(combatant: Node) -> void:
	play("fall", _where(combatant))
