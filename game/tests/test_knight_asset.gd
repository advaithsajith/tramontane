extends RefCounted
## The knight model built by tools/blender/make_knight.py: one skeleton with the library's
## bone names, the outfit meshes, and the fifteen clips under the game's names.

const PATH := "res://assets/characters/knight.glb"
const MESHES := ["helm", "coif", "body", "surcoat", "sword", "shield"]
const BONES := [
	"root", "DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-neck", "DEF-head",
	"DEF-shoulder.L", "DEF-upper_arm.L", "DEF-forearm.L", "DEF-hand.L",
	"DEF-f_index.01.L", "DEF-f_index.02.L", "DEF-f_index.03.L", "DEF-f_middle.01.L", "DEF-f_middle.02.L", "DEF-f_middle.03.L",
	"DEF-f_pinky.01.L", "DEF-f_pinky.02.L", "DEF-f_pinky.03.L", "DEF-f_ring.01.L", "DEF-f_ring.02.L", "DEF-f_ring.03.L",
	"DEF-thumb.01.L", "DEF-thumb.02.L", "DEF-thumb.03.L",
	"DEF-shoulder.R", "DEF-upper_arm.R", "DEF-forearm.R", "DEF-hand.R",
	"DEF-f_index.01.R", "DEF-f_index.02.R", "DEF-f_index.03.R", "DEF-f_middle.01.R", "DEF-f_middle.02.R", "DEF-f_middle.03.R",
	"DEF-f_pinky.01.R", "DEF-f_pinky.02.R", "DEF-f_pinky.03.R", "DEF-f_ring.01.R", "DEF-f_ring.02.R", "DEF-f_ring.03.R",
	"DEF-thumb.01.R", "DEF-thumb.02.R", "DEF-thumb.03.R",
	"DEF-thigh.L", "DEF-shin.L", "DEF-foot.L", "DEF-toe.L", "DEF-thigh.R", "DEF-shin.R", "DEF-foot.R", "DEF-toe.R",
]
const CLIPS := [
	"idle", "walk", "jog", "sprint", "crouch_idle", "crouch_walk", "jump_start", "fall", "land",
	"sword_idle", "sword_attack", "hit_chest", "hit_head", "death", "roll",
]


func _find_all(node: Node, type_name: String, out: Array) -> void:
	if node.is_class(type_name):
		out.append(node)
	for c in node.get_children():
		_find_all(c, type_name, out)


func run(t) -> void:
	t.check(ResourceLoader.exists(PATH), "knight.glb exists")
	var scene = load(PATH)
	t.check(scene is PackedScene, "knight.glb loads as a scene")
	if not (scene is PackedScene):
		return
	var root: Node = scene.instantiate()
	t.check(root != null, "knight scene instantiates")
	if root == null:
		return

	var skeletons: Array = []
	_find_all(root, "Skeleton3D", skeletons)
	t.check(skeletons.size() == 1, "exactly one Skeleton3D (got %d)" % skeletons.size())
	if skeletons.size() >= 1:
		var sk: Skeleton3D = skeletons[0]
		t.check(sk.get_bone_count() >= 53, "skeleton has at least 53 bones (got %d)" % sk.get_bone_count())
		for b in BONES:
			t.check(sk.find_bone(b) != -1, "library bone %s is still present" % b)
		var cloth := 0
		for i in sk.get_bone_count():
			if sk.get_bone_name(i).begins_with("cloth_skirt_"):
				cloth += 1
		t.check(cloth >= 18, "at least 18 cloth_skirt_ bones (got %d)" % cloth)

	var mesh_nodes: Array = []
	_find_all(root, "MeshInstance3D", mesh_nodes)
	var names := {}
	for m in mesh_nodes:
		names[String(m.name)] = true
	for want in MESHES:
		t.check(names.has(want), "MeshInstance3D named %s exists" % want)

	var players: Array = []
	_find_all(root, "AnimationPlayer", players)
	t.check(players.size() >= 1, "an AnimationPlayer exists")
	if players.size() >= 1:
		var ap: AnimationPlayer = players[0]
		for clip in CLIPS:
			var has := ap.has_animation(clip)
			t.check(has, "clip %s exists" % clip)
			if has:
				var length := ap.get_animation(clip).length
				t.check(length > 0.1, "clip %s is longer than 0.1 s (got %.3f)" % [clip, length])

	root.free()
