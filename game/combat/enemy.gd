extends CharacterBody3D
## An enemy fighter. Uses the same body, clips and combat rules as the player;
## only the brain differs. `kind` picks the build from KINDS.

const Anim := preload("res://characters/character_anim.gd")
const Cloth := preload("res://characters/character_cloth.gd")
const Combatant := preload("res://combat/combatant.gd")
const Rules := preload("res://combat/combat_rules.gd")
const MODEL := "res://assets/characters/knight.glb"
## Kinds with a model of their own; others wear the knight's, recoloured.
const OWN_MODELS := {"goblin": "res://assets/characters/goblin.glb", "bandit": "res://assets/characters/bandit.glb",
	"commoner": "res://assets/characters/bandit.glb", "archer": "res://assets/characters/bandit.glb",
	"brute": "res://assets/characters/bandit.glb", "shaman": "res://assets/characters/goblin.glb",
	"skirmisher": "res://assets/characters/goblin.glb", "reed_king": "res://assets/characters/goblin.glb",
	"rascasse": "res://assets/characters/bandit.glb", "princess": "res://assets/characters/princess.glb",
	"king": "res://assets/characters/king.glb"}
const Projectile := preload("res://combat/projectile.gd")

## aggression: attacks per second when in range. guard: chance to block a
## swing it sees coming. tint: surcoat colour.
const KINDS := {
	"goblin": {"scale": 0.72, "health": 38.0, "weapon": "goblin_blade", "armour": "cloth", "speed": 3.9,
		"aggression": 0.95, "guard": 0.1, "tint": Color(0.2, 0.34, 0.12)},
	"bandit": {"scale": 1.0, "health": 70.0, "weapon": "arming_sword", "armour": "padded", "speed": 3.2,
		"aggression": 0.6, "guard": 0.35, "tint": Color(0.22, 0.17, 0.12)},
	"knight": {"scale": 1.04, "health": 120.0, "weapon": "arming_sword", "armour": "mail", "speed": 2.8,
		"aggression": 0.5, "guard": 0.7, "tint": Color(0.1, 0.16, 0.42)},
	# The royal garrison: azure with a gold charge.
	"guard": {"scale": 1.02, "health": 110.0, "weapon": "arming_sword", "armour": "mail", "speed": 3.1,
		"aggression": 0.55, "guard": 0.6, "tint": Color(0.12, 0.2, 0.5), "charge": Color(0.85, 0.62, 0.12)},
	# Cabrol's champion: black and red, a longsword and plate.
	"champion": {"scale": 1.12, "health": 650.0, "weapon": "longsword", "armour": "plate", "speed": 3.4,
		"aggression": 0.85, "guard": 0.55, "tint": Color(0.06, 0.06, 0.07), "charge": Color(0.75, 0.08, 0.06)},
	# Keeps its distance and looses arrows; a guard raised toward it stops them.
	"archer": {"scale": 1.0, "health": 55.0, "weapon": "goblin_blade", "armour": "padded", "speed": 3.4,
		"aggression": 0.5, "guard": 0.2, "tint": Color(0.3, 0.36, 0.22), "cloth": Color(0.62, 0.72, 0.5),
		"ranged": "arrow", "keep": 11.0, "every": 2.4},
	# A big man with an axe who swings heavies and kicks.
	"brute": {"scale": 1.16, "health": 135.0, "weapon": "axe", "armour": "padded", "speed": 2.7,
		"aggression": 0.7, "guard": 0.25, "tint": Color(0.3, 0.2, 0.15), "cloth": Color(0.9, 0.72, 0.6), "heavies": 0.6},
	# A goblin hedge-witch who lobs pots of burning pitch.
	"shaman": {"scale": 0.8, "health": 42.0, "weapon": "goblin_blade", "armour": "cloth", "speed": 3.5,
		"aggression": 0.4, "guard": 0.1, "tint": Color(0.2, 0.3, 0.12), "cloth": Color(0.75, 0.55, 0.9),
		"ranged": "firepot", "keep": 8.5, "every": 3.2},
	# A quick goblin that leaps on you from a few strides off.
	"skirmisher": {"scale": 0.7, "health": 32.0, "weapon": "goblin_blade", "armour": "cloth", "speed": 4.8,
		"aggression": 1.1, "guard": 0.05, "tint": Color(0.2, 0.34, 0.12), "cloth": Color(1.2, 1.0, 0.7), "leaps": true},
	# Bosses.
	"reed_king": {"scale": 1.45, "health": 520.0, "weapon": "axe", "armour": "padded", "speed": 3.8,
		"aggression": 0.9, "guard": 0.3, "tint": Color(0.2, 0.3, 0.12), "cloth": Color(0.55, 0.85, 0.45)},
	"rascasse": {"scale": 1.08, "health": 480.0, "weapon": "arming_sword", "armour": "padded", "speed": 4.0,
		"aggression": 0.9, "guard": 0.6, "tint": Color(0.5, 0.1, 0.08), "cloth": Color(1.6, 0.6, 0.5)},
	# The royal family: they never fight.
	"princess": {"scale": 0.96, "health": 60.0, "weapon": "fists", "armour": "cloth", "speed": 2.6,
		"aggression": 0.0, "guard": 0.0, "tint": Color(0.1, 0.16, 0.5)},
	"king": {"scale": 1.03, "health": 120.0, "weapon": "fists", "armour": "cloth", "speed": 2.2,
		"aggression": 0.0, "guard": 0.0, "tint": Color(0.55, 0.06, 0.06), "charge": Color(0.85, 0.62, 0.12)},
	# Townsfolk carry no weapon and never fight.
	"commoner": {"scale": 0.98, "health": 40.0, "weapon": "fists", "armour": "cloth", "speed": 3.6,
		"aggression": 0.0, "guard": 0.0, "tint": Color(0.4, 0.33, 0.25)},
}

@export var kind := "bandit"
## A passive enemy stands still and never attacks (training dummy, tests).
@export var passive := false
## Combatants never strike their own team. Arena foes are "enemy".
@export var team := "enemy"
## How close a foe must come before this one takes notice; once roused it stays roused.
@export var aggro_range := 40.0
var _roused := false

var combat: Combatant
var anim: Anim

var _cfg: Dictionary
var _gravity := 9.8
var _skeleton: Skeleton3D
var _model: Node3D
var _cooldown := 1.0
var _strafe := 1.0
var _strafe_time := 0.0
var _push := Vector3.ZERO
var _walk := Vector3.ZERO  # its own movement, kept apart from shoves
var _decided_block_for := -1
var _dead_time := 0.0
var _rng := RandomNumberGenerator.new()
var _shot_cooldown := 1.5
var _leaping := false
var _leap_time := 0.0
var _leap_cooldown := 0.0


func _ready() -> void:
	# People live on layer 2: they block each other and the player, but not the camera.
	collision_layer = 2
	collision_mask = 7  # world, people, props
	_cfg = KINDS.get(kind, KINDS["bandit"])
	_gravity = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	_rng.randomize()
	_strafe = 1.0 if _rng.randf() < 0.5 else -1.0
	_cooldown = _rng.randf_range(0.4, 1.4)
	floor_snap_length = 0.3

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35 * _cfg.scale
	capsule.height = 1.8 * _cfg.scale
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	add_child(shape)

	_model = Node3D.new()
	_model.name = "Model"
	_model.scale = Vector3.ONE * _cfg.scale
	add_child(_model)
	var own: String = OWN_MODELS.get(kind, "")
	var has_own := own != "" and ResourceLoader.exists(own)
	var knight: Node3D = (load(own if has_own else MODEL) as PackedScene).instantiate()
	knight.rotation.y = PI  # glTF faces +Z; bodies here face -Z
	_model.add_child(knight)
	_skeleton = knight.find_children("*", "Skeleton3D", true, false)[0]
	Cloth.setup(_skeleton)
	_put_face(knight)
	var players := knight.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty() and Anim.has_clips(players[0]):
		anim = Anim.new(players[0])
	if not has_own:
		_tint(knight)
	elif _cfg.has("cloth"):
		_cloth_tint(_model, _cfg.cloth)
	if _cfg.get("ranged", "") == "arrow":
		_give_bow()

	combat = Combatant.new()
	add_child(combat)
	combat.setup(self, anim, team, func() -> Vector3: return -global_transform.basis.z,
		_cfg.weapon, _cfg.armour, _cfg.health, _skeleton)
	add_to_group(&"enemies")


func push(impulse: Vector3) -> void:
	_push += impulse


func _tint(knight: Node3D) -> void:
	# Faction colours: dark cloth, a dull charge, and rougher steel than the player's.
	var tint: Color = _cfg.tint
	Profile.paint(knight, tint, _cfg.get("charge", tint.lightened(0.45)), Color(0.5, 0.5, 0.52))


## Recolours a model's own cloth (it keeps its baked detail).
func _cloth_tint(root: Node, c: Color) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i)
			if base is BaseMaterial3D and String(base.resource_name).contains("cloth"):
				var m: BaseMaterial3D = base.duplicate()
				m.albedo_color = c
				mi.set_surface_override_material(i, m)


## A plain self bow in the left hand.
func _give_bow() -> void:
	var hand := _skeleton.find_bone("DEF-hand.L")
	if hand < 0:
		return
	var hold := BoneAttachment3D.new()
	_skeleton.add_child(hold)
	hold.bone_name = "DEF-hand.L"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	for i in n:
		for k in 2:
			var a0 := lerpf(-0.75, 0.75, float(i + k * 0) / n)
			var a1 := lerpf(-0.75, 0.75, float(i + 1) / n)
			var p0 := Vector3(0.0, sin(a0) * 0.78, -cos(a0) * 0.18 + 0.18)
			var p1 := Vector3(0.0, sin(a1) * 0.78, -cos(a1) * 0.18 + 0.18)
			var w := Vector3(0.012, 0, 0) * (1 if k == 0 else -1)
			for v in [p0 - w, p1 - w, p1 + w, p0 - w, p1 + w, p0 + w]:
				st.add_vertex(v)
	st.generate_normals()
	var bow := MeshInstance3D.new()
	bow.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.36, 0.24, 0.13)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	bow.material_override = m
	hold.add_child(bow)


func _target() -> Node:
	var best: Node = null
	var best_d := INF
	if combat and combat.fighter.health < combat.fighter.max_health:
		_roused = true  # struck: it fights whoever is near
	for c in get_tree().get_nodes_in_group(&"combatants"):
		# Raiders go for armed folk; townsfolk are left to run.
		if c.team == combat.team or c.team == "bystander" or not c.fighter.is_alive() or not is_instance_valid(c.body):
			continue
		var d: float = c.body.global_position.distance_squared_to(global_position)
		if not _roused and d > aggro_range * aggro_range:
			continue
		if d < best_d:
			best_d = d
			best = c
	return best


## Enemies take turns against the player: only this many swing at once, and a
## short gap between swings. The rest circle at a distance, waiting their turn.
const MAX_SWINGERS := 1
const TURN_GAP := 0.5
const WAIT_RANGE := 3.4
static var _swing_clock: Dictionary = {}
var _last_target: Node = null


func _my_turn(target: Node) -> bool:
	if target == null or target.team != "player" or has_method("start_move"):
		return true
	var n := 0
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if e != self and e.get("_last_target") == target and e.combat.fighter.state in ["windup", "release"]:
			n += 1
	var last: float = _swing_clock.get(target.get_instance_id(), -10.0)
	return n < MAX_SWINGERS and _game_time() - last > TURN_GAP


static func _game_time() -> float:
	return float(Engine.get_physics_frames()) / float(Engine.physics_ticks_per_second)


func _physics_process(delta: float) -> void:
	var f := combat.fighter
	if not is_on_floor():
		velocity.y -= _gravity * delta
	if not f.is_alive():
		_dead_time += delta
		_settle_corpse(delta)
		velocity.x = 0.0
		velocity.z = 0.0
		collision_layer = 0
		move_and_slide()
		return

	var wish := Vector3.ZERO
	if combat.knocked_down or combat.held_by != null:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return
	# Disarmed: make for the nearest weapon on the ground and take it up.
	if combat.fighter.weapon_id == "fists" and String(_cfg.weapon) != "fists" and f.state == "idle":
		var w := _nearest_loose_weapon(8.0)
		if w:
			var tw: Vector3 = w.global_position - global_position
			tw.y = 0.0
			if tw.length() < 1.1:
				combat.equip(w.weapon_id, false)
				w.queue_free()
			else:
				rotation.y = lerp_angle(rotation.y, atan2(-tw.x, -tw.z), minf(1.0, delta * 9.0))
				_walk = _walk.move_toward(tw.normalized() * _cfg.speed * f.gait(), 16.0 * delta)
				velocity.x = _walk.x
				velocity.z = _walk.z
				move_and_slide()
				if anim:
					anim.update(delta, _walk.length() / _cfg.scale, true, false)
				return
	var target := _target() if not passive else null
	if combat.driver:
		combat.driver.ready_stance = target != null
	_leap_time += delta
	if _leaping and is_on_floor() and _leap_time > 0.25:
		_land()
	if target:
		_roused = true
		var to: Vector3 = target.body.global_position - global_position
		to.y = 0.0
		var dist := to.length()
		var dir := to / maxf(dist, 0.001)
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 9.0))
		# Attack from where the arm and blade really reach (the blade trace decides hits).
		var reach: float = minf(f.weapon().reach, combat.blade_reach())
		var busy := f.state != "idle"
		var keep: float = _cfg.get("keep", 0.0)
		_last_target = target
		# Not my turn: hang back at the edge of the fight and circle.
		if keep <= 0.0 and not _leaping and f.state == "idle" and not _my_turn(target):
			keep = WAIT_RANGE
		if _leaping:
			wish = Vector3.ZERO
		elif keep > 0.0:
			# Hold the range: back off when crowded, close when too far, else circle.
			if dist < keep * 0.6:
				wish = -dir * _cfg.speed * combat.fighter.gait()
			elif dist > keep * 1.25:
				wish = dir * _cfg.speed * combat.fighter.gait()
			else:
				_strafe_time -= delta
				if _strafe_time <= 0.0:
					_strafe_time = _rng.randf_range(1.2, 2.8)
					_strafe = -_strafe
				wish = dir.cross(Vector3.UP) * _strafe * 1.2
			if _cfg.has("ranged"):
				_ranged(delta, target, dist)
		elif dist > reach * 0.85:
			wish = dir * _cfg.speed * combat.fighter.gait() * (0.45 if busy else 1.0)
		else:
			# In range: circle a little, back off if too close.
			_strafe_time -= delta
			if _strafe_time <= 0.0:
				_strafe_time = _rng.randf_range(1.0, 2.6)
				_strafe = -_strafe
			wish = dir.cross(Vector3.UP) * _strafe * 0.9
			if dist < reach * 0.5:
				wish -= dir * 1.4
		if keep <= 0.0 or dist < 2.2:
			_think(delta, target, dist, reach)
	wish += _separation()

	_push = _push.move_toward(Vector3.ZERO, delta * 9.0)
	# The shove is added on top each frame; folding it into the walking speed
	# made it feed on itself and sent a struck enemy sailing across the ward.
	_walk = _walk.move_toward(wish, 16.0 * delta)
	var flat := _walk
	velocity.x = flat.x + _push.x
	velocity.z = flat.z + _push.z
	move_and_slide()
	if anim:
		var forward_speed := flat.dot(-global_transform.basis.z)
		var speed := flat.length() * (-1.0 if forward_speed < -0.2 else 1.0)
		anim.update(delta, speed / _cfg.scale, true, false)


## Shoots or throws from range when ready and in the clear.
func _ranged(delta: float, target: Node, dist: float) -> void:
	_shot_cooldown -= delta
	var f := combat.fighter
	if _shot_cooldown > 0.0 or f.state != "idle" or dist > 24.0:
		return
	_shot_cooldown = float(_cfg.every) * _rng.randf_range(0.8, 1.25)
	var from := global_position + Vector3(0, 1.5 * _cfg.scale, 0) - global_transform.basis.z * 0.4
	var aim: Vector3 = target.body.global_position + Vector3(0, 1.1, 0)
	# Lead a moving target a little.
	if target.body is CharacterBody3D:
		aim += (target.body as CharacterBody3D).velocity * clampf(dist / 26.0, 0.0, 0.6)
	Projectile.launch(get_parent(), from, aim, String(_cfg.ranged), combat.team, f)


## Leaps on a target a few strides off; lands with a heavy blow.
func leap_at(target: Node) -> void:
	var to: Vector3 = target.body.global_position - global_position
	to.y = 0.0
	_leaping = true
	_leap_time = 0.0
	velocity.y = 6.2
	_push = to * 1.45
	combat.fighter.heavy = true


func _land() -> void:
	_leaping = false
	combat.fighter.direction = "overhead"
	combat._strike("overhead")
	combat.fighter.heavy = false
	_push = Vector3.ZERO


## Decides when to swing and when to guard.
func _think(delta: float, target: Node, dist: float, reach: float) -> void:
	var f := combat.fighter
	var foe = target.fighter
	_leap_cooldown -= delta
	if _cfg.get("leaps", false) and not _leaping and f.state == "idle" and dist > 2.4 and dist < 7.5 \
			and _leap_cooldown <= 0.0 and is_on_floor():
		leap_at(target)
		_leap_cooldown = _rng.randf_range(3.0, 5.0)
		return
	# Guard against a swing it can see coming, with a per-kind chance, decided once per swing.
	var threatened: bool = (foe.state == "windup" or foe.state == "release") and dist < foe.weapon().reach + 0.6
	if threatened:
		var swing_id: int = int(foe.get_instance_id()) ^ hash(foe.direction) ^ int(foe.stamina * 10.0)
		if swing_id != _decided_block_for and f.state == "idle":
			_decided_block_for = swing_id
			if _rng.randf() < _cfg.guard:
				# Sometimes reads the direction wrong.
				var guess: String = foe.direction if _rng.randf() < 0.75 else Rules.DIRECTIONS[_rng.randi() % 4]
				combat.block(true, guess)
	elif f.state == "block":
		combat.block(false)

	_cooldown -= delta
	# A parry is answered at once with a riposte.
	if f.riposte_window > 0.0 and f.state in ["idle", "block"] and dist <= reach + 0.3:
		if f.state == "block":
			combat.block(false)
		combat.attack(Rules.DIRECTIONS[_rng.randi() % 4])
		return
	if _cooldown <= 0.0 and f.state == "idle" and dist <= reach + 0.15 and f.stamina >= f.weapon().stamina + 8.0:
		if foe.state == "block" and dist < Rules.KICK_REACH and _rng.randf() < 0.35 * _cfg.aggression:
			f.start_kick()
			_cooldown = _rng.randf_range(0.8, 1.4)
			return
		var heavy_blow: bool = _rng.randf() < 0.25 * float(_cfg.guard) + float(_cfg.get("heavies", 0.0))
		if not _my_turn(target):
			return
		# Pick a blow that reaches: overheads and left cuts are shorter than right
		# cuts and thrusts (measured by the reach play-test).
		var dirs: Array = Rules.DIRECTIONS
		if dist > 1.15 * _cfg.scale:
			dirs = ["right", "thrust", "left"] if dist < 1.35 * _cfg.scale else ["right", "thrust"]
		if f.start_attack(dirs[_rng.randi() % dirs.size()], heavy_blow):
			_swing_clock[target.get_instance_id()] = _game_time()
			_cooldown = _rng.randf_range(0.7, 1.5) / _cfg.aggression
	# Knights sometimes feint to draw out a parry.
	elif f.state == "windup" and _cfg.guard > 0.5 and foe.state == "block" and f.phase_progress() < 0.5 and _rng.randf() < delta * 0.8:
		f.feint()


## Keeps enemies from standing inside each other.
func _separation() -> Vector3:
	var out := Vector3.ZERO
	for other in get_tree().get_nodes_in_group(&"enemies"):
		if other == self or not other.combat.fighter.is_alive():
			continue
		var away: Vector3 = global_position - other.global_position
		away.y = 0.0
		var d := away.length()
		if d < 1.1 and d > 0.01:
			out += away / d * (1.1 - d) * 3.0
	return out


## Realistic faces (MakeHuman, CC0; tools/blender/make_royal_face.py) for the royals, hung on the head
## bone in place of the old scripted head, hair, veil and beard.
const FACES := {"princess": ["head", "hair", "veil"], "king": ["head", "hair", "beard"]}


func _put_face(root: Node3D) -> void:
	var path := "res://assets/characters/%s_face.glb" % kind
	if not FACES.has(kind) or not ResourceLoader.exists(path):
		return
	var bone := _skeleton.find_bone("DEF-head")
	if bone < 0:
		return
	for part in FACES[kind]:
		for m in root.find_children(part, "MeshInstance3D", true, false):
			m.visible = false
	var att := BoneAttachment3D.new()
	att.name = "Face"
	att.bone_name = "DEF-head"
	_skeleton.add_child(att)
	var face: Node3D = (load(path) as PackedScene).instantiate()
	# The face was modelled in the character file's own space: carry it into the head bone's rest space.
	var skel_in_root := Transform3D.IDENTITY
	var n: Node = _skeleton
	while n != root and n is Node3D:
		skel_in_root = (n as Node3D).transform * skel_in_root
		n = n.get_parent()
	face.transform = (skel_in_root * _skeleton.get_bone_global_rest(bone)).affine_inverse()
	att.add_child(face)


## The death clip's fall is pinned with the rest of its motion, so a body could
## end up lying at standing height. Lower the model until its lowest bone rests
## on the ground under it.
func _settle_corpse(delta: float) -> void:
	if _dead_time > 3.0 or _skeleton == null or _dead_time < 0.35 or _skeleton.get_node_or_null("DeathRagdoll") != null:
		return
	var low := INF
	for b in _skeleton.get_bone_count():
		low = minf(low, (_skeleton.global_transform * _skeleton.get_bone_global_pose(b)).origin.y)
	var gap := low - global_position.y - 0.07
	if gap > 0.02:
		_model.position.y -= minf(gap, 2.5 * delta)


func _nearest_loose_weapon(radius: float) -> Node3D:
	var best: Node3D = null
	var best_d := radius
	for w in get_tree().get_nodes_in_group(&"world_weapons"):
		if w.get("cooldown") != null and w.cooldown > 0.0:
			continue
		var d: float = w.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = w
	return best

