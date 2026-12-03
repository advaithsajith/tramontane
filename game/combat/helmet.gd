extends Node3D
## A fighter's helmet: it guards the head like plate until head blows batter it
## to pieces. The player can take it off (T) and go into a fury; a helmet lying
## on the ground can be put on (E); a downed or dead man's helmet can be taken
## (E). Under it is a face (MakeHuman, CC0; tools/blender/make_royal_face.py).

const FACE := "res://assets/characters/knight_face.glb"
const PARTS := ["helm", "coif"]
const MAX_HP := 100.0

var combatant: Node
var wearing := false
var hp := MAX_HP
var _parts: Array = []
var _face: Node3D


## Fits a helmet to a fighter whose model has helm parts. Returns null if none.
static func fit(c: Node, skeleton: Skeleton3D) -> Node3D:
	if skeleton == null:
		return null
	var root := _glb_root(skeleton)
	var parts: Array = []
	for name in PARTS:
		parts.append_array(root.find_children(name, "MeshInstance3D", true, false))
	if parts.is_empty():
		return null
	var h: Node3D = load("res://combat/helmet.gd").new()
	h.name = "Helmet"
	h.combatant = c
	h._parts = parts
	h.wearing = true
	c.body.add_child(h)
	h.position = Vector3(0, 1.7, 0)
	h._attach_face(skeleton, root)
	h._apply()
	return h


static func _glb_root(sk: Skeleton3D) -> Node3D:
	var n: Node = sk
	while n.get_parent() != null and String(n.get_parent().name) != "Model":
		n = n.get_parent()
	return n as Node3D


func _ready() -> void:
	add_to_group(&"interactable")


func _attach_face(sk: Skeleton3D, root: Node3D) -> void:
	var bone := sk.find_bone("DEF-head")
	if bone < 0 or not ResourceLoader.exists(FACE):
		return
	var att := BoneAttachment3D.new()
	att.name = "BareFace"
	att.bone_name = "DEF-head"
	sk.add_child(att)
	_face = (load(FACE) as PackedScene).instantiate()
	var skel_in_root := Transform3D.IDENTITY
	var n: Node = sk
	while n != root and n is Node3D:
		skel_in_root = (n as Node3D).transform * skel_in_root
		n = n.get_parent()
	_face.transform = (skel_in_root * sk.get_bone_global_rest(bone)).affine_inverse()
	att.add_child(_face)


func _process(_delta: float) -> void:
	if _face:
		var first: bool = combatant.team == "player" and combatant.body.get("view") == "first"
		_face.visible = not wearing and not first


## Shows the helm or the face, and tells the fighter what guards his head.
func _apply() -> void:
	for p in _parts:
		if is_instance_valid(p):
			p.visible = wearing
	combatant.fighter.head_armour = "plate" if wearing else "cloth"


## A blow to the head: the helm takes it, and may give way.
func batter(damage: float) -> bool:
	if not wearing:
		return false
	hp -= damage * 1.6
	if hp <= 0.0:
		hp = 0.0
		wearing = false
		_apply()
		return true
	return false


## Off and onto the ground (the player's T). Returns true if it came off.
func take_off(drop := true) -> bool:
	if not wearing:
		return false
	wearing = false
	_apply()
	if drop and hp > 0.0:
		var WW := preload("res://world/world_weapon.gd")
		var w: RigidBody3D = WW.spawn(combatant.body.get_parent(), "helmet", global_position + Vector3(0, 0.1, 0), (combatant.facing.call() as Vector3) * 1.5)
		w.set_meta(&"helmet_hp", hp)
	return true


func put_on(with_hp := MAX_HP) -> void:
	wearing = true
	hp = with_hp
	_apply()


# --- taking a downed or dead man's helmet ---

func interact_kind(p: Node3D) -> String:
	if combatant.team == "player" or not wearing:
		return ""
	var down: bool = not combatant.fighter.is_alive() or combatant.knocked_down
	if not down or global_position.distance_to(p.global_position + Vector3(0, 1.2, 0)) > 2.2:
		return ""
	var mine: Node = p.get_node_or_null("Combat/Helmet") if p else null
	if mine == null:
		mine = p.find_child("Helmet", true, false)
	return "steal" if mine != null else ""


func interact_label(_kind: String) -> String:
	return "E   Take his helmet"


func steal() -> void:
	var p := get_tree().get_first_node_in_group(&"player")
	var mine: Node = p.find_child("Helmet", true, false) if p else null
	if mine == null:
		return
	var got := hp
	take_off(false)
	if mine.wearing:
		mine.take_off(true)
	mine.put_on(got)
