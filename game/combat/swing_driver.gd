extends SkeletonModifier3D
## Drives the sword arm and torso through each blow, after the animation:
## the hand travels a different arc for a left or right slash, an overhead and
## a thrust, timed exactly to the Fighter's wind-up, release and recovery; the
## torso winds back and twists through; heavies wind further. It also holds a
## guard, raises the blade to block in the blocked direction, and throws the
## head and chest back when a blow lands.

const ARM := ["DEF-upper_arm.R", "DEF-forearm.R", "DEF-hand.R"]
const SPINE := ["DEF-spine.001", "DEF-spine.002", "DEF-spine.003"]
const SPINE_SHARE := [0.25, 0.3, 0.45]

## Hand positions round the chest, in body terms: [right, up, forward] metres.
## Each blow: wind-up point, middle of the cut, end of the follow-through.
const ARCS := {
	"left": [Vector3(0.5, 0.34, 0.0), Vector3(0.05, 0.06, 0.64), Vector3(-0.44, -0.2, 0.26)],
	"right": [Vector3(-0.34, 0.3, 0.12), Vector3(0.0, 0.03, 0.64), Vector3(0.52, -0.16, 0.2)],
	"overhead": [Vector3(0.16, 0.66, -0.14), Vector3(0.06, 0.26, 0.56), Vector3(0.02, -0.36, 0.44)],
	"thrust": [Vector3(0.3, -0.03, -0.14), Vector3(0.12, 0.08, 0.72), Vector3(0.1, 0.06, 0.74)],
}
## Torso [twist, lean] at wind-up and at the end of the cut, radians.
const BODY := {
	"left": [Vector2(0.55, 0.0), Vector2(-0.5, 0.12)],
	"right": [Vector2(-0.5, 0.0), Vector2(0.5, 0.12)],
	"overhead": [Vector2(0.15, -0.22), Vector2(-0.05, 0.38)],
	"thrust": [Vector2(0.38, -0.05), Vector2(-0.25, 0.25)],
}
const GUARD := Vector3(0.22, -0.08, 0.34)

## First person: the same blows laid out in front of the eyes, so the blade
## sweeps across the view. Camera terms: [right, up, forward] metres.
const FP_ARCS := {
	# Hands kept low and well out in front (slow-motion capture: at 0.22-0.36 m the
	# gauntlet passed through the camera and the blade swept off-screen).
	# Kept within the arm's reach of the shoulder (probe_fp_arm.gd), so the elbow bends
	# naturally and the blade, not a locked-out fist, does the reaching.
	"left": [Vector3(0.42, -0.04, 0.36), Vector3(0.0, -0.2, 0.42), Vector3(-0.34, -0.32, 0.34)],
	"right": [Vector3(-0.34, -0.06, 0.36), Vector3(0.02, -0.2, 0.42), Vector3(0.4, -0.32, 0.34)],
	"overhead": [Vector3(0.16, 0.16, 0.38), Vector3(0.06, 0.06, 0.56), Vector3(0.05, -0.36, 0.5)],
	"thrust": [Vector3(0.26, -0.2, 0.24), Vector3(0.12, -0.08, 0.74), Vector3(0.12, -0.08, 0.76)],
}
## First-person key poses per attack: [wind-up, contact, follow-through], each
## [hand, blade direction] in camera space (x right, y up, z forward). From the
## research (docs/research-log.md): wind the blade back over the shoulder at the
## screen's edge, sweep it through the crosshair at contact, follow through off
## to the far side; every hand position within the 0.55 m arm's reach of the
## shoulder (probe_fp_arm.gd), so the blade, not a locked-out fist, reaches.
const FP_KEYS := {
	"left": [[Vector3(0.34, -0.04, 0.30), Vector3(0.55, 0.7, -0.45)],
		[Vector3(0.02, -0.16, 0.40), Vector3(-0.2, 0.12, 1.0)],
		[Vector3(-0.30, -0.30, 0.30), Vector3(-0.95, -0.1, 0.3)]],
	"right": [[Vector3(-0.28, -0.06, 0.32), Vector3(-0.6, 0.65, -0.4)],
		[Vector3(0.04, -0.16, 0.40), Vector3(0.2, 0.12, 1.0)],
		[Vector3(0.36, -0.30, 0.30), Vector3(0.95, -0.1, 0.3)]],
	"overhead": [[Vector3(0.22, 0.06, 0.32), Vector3(0.12, 0.65, -0.75)],
		[Vector3(0.04, -0.02, 0.42), Vector3(0.0, 0.35, 1.0)],
		[Vector3(0.05, -0.34, 0.32), Vector3(0.0, -0.85, 0.5)]],
	"thrust": [[Vector3(0.2, -0.24, 0.22), Vector3(-0.05, 0.05, 1.0)],
		[Vector3(0.05, -0.13, 0.46), Vector3(-0.04, 0.1, 1.0)],
		[Vector3(0.05, -0.15, 0.44), Vector3(-0.03, 0.05, 1.0)]],
}
## Bare-hand key poses (Muay Thai flavour, research-log 2026-12-03): thrust = jab,
## right = cross, left = hook, overhead = elbow. [hand, knuckles direction].
const FP_FIST_KEYS := {
	"thrust": [[Vector3(0.16, -0.2, 0.24), Vector3(0.0, 0.1, 1.0)],
		[Vector3(0.06, -0.1, 0.46), Vector3(0.0, 0.05, 1.0)],
		[Vector3(0.08, -0.12, 0.42), Vector3(0.0, 0.05, 1.0)]],
	"right": [[Vector3(0.24, -0.22, 0.2), Vector3(-0.1, 0.1, 1.0)],
		[Vector3(0.0, -0.1, 0.46), Vector3(-0.15, 0.05, 1.0)],
		[Vector3(-0.06, -0.14, 0.4), Vector3(-0.2, 0.0, 1.0)]],
	"left": [[Vector3(0.3, -0.12, 0.28), Vector3(-0.6, 0.0, 0.6)],
		[Vector3(0.0, -0.08, 0.42), Vector3(-0.9, 0.0, 0.3)],
		[Vector3(-0.22, -0.12, 0.32), Vector3(-0.9, 0.0, -0.1)]],
	"overhead": [[Vector3(0.26, 0.05, 0.2), Vector3(0.0, 1.0, 0.2)],
		[Vector3(0.04, -0.05, 0.36), Vector3(-0.3, -0.4, 0.9)],
		[Vector3(-0.06, -0.25, 0.3), Vector3(-0.3, -0.8, 0.4)]],
}
const FP_GUARD := Vector3(0.27, -0.27, 0.44)
const FP_GUARD_BLADE := Vector3(-0.2, 0.75, 0.6)
const FP_BLOCKS := {
	"left": [Vector3(-0.06, -0.02, 0.45), Vector3(-0.8, 0.55, 0.2)],
	"right": [Vector3(0.32, -0.02, 0.45), Vector3(0.8, 0.6, 0.1)],
	"overhead": [Vector3(0.1, 0.24, 0.45), Vector3(-1.0, 0.1, 0.1)],
	"thrust": [Vector3(0.12, -0.12, 0.45), Vector3(0.1, 0.9, 0.3)],
}
## Blocking: hand and the way the blade lies, per blocked direction.
const BLOCKS := {
	"left": [Vector3(-0.08, 0.2, 0.4), Vector3(-0.55, 0.8, 0.1)],
	"right": [Vector3(0.36, 0.2, 0.38), Vector3(0.45, 0.85, 0.1)],
	"overhead": [Vector3(0.1, 0.52, 0.34), Vector3(-0.95, 0.15, 0.1)],
	"thrust": [Vector3(0.12, 0.05, 0.42), Vector3(0.15, 0.9, 0.2)],
}

var fighter: Node
var facing: Callable
## Hold a guard while nothing else is happening (an enemy is near).
var ready_stance := false
## Last hand target, skeleton space (tests read it).
var hand_target := Vector3.ZERO
## Set each frame by the player in first person: the blows follow the view.
var view_camera: Camera3D = null

var _weight := 0.0
var _blade_local := Vector3.UP
var _impact := Vector3.ZERO  ## (twist, lean, side) kick from a blow, decays
var _bones: Dictionary = {}


func setup(p_fighter: Node, p_facing: Callable) -> void:
	fighter = p_fighter
	facing = p_facing
	name = "SwingDriver"


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for b in ARM + SPINE + ["DEF-head", "DEF-neck"]:
		_bones[b] = sk.find_bone(b)
	_find_blade_axis.call_deferred()


func usable() -> bool:
	for b in _bones:
		if _bones[b] < 0:
			return false
	return not _bones.is_empty()


## A blow landed on this body, from `from_dir` (world). Throws chest and head back.
func impact(from_dir: Vector3, strength: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var f := _frame()
	var d: Vector3 = sk.global_basis.inverse() * from_dir
	_impact += Vector3(d.dot(f.r) * 0.5, -0.35, d.dot(f.r)) * strength


func _find_blade_axis() -> void:
	var sk := get_skeleton()
	var hold := sk.get_node_or_null("WeaponInHand") as Node3D
	if hold == null:
		return
	var best := 0.0
	for m in hold.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var aabb := mi.get_aabb()
		var rel := hold.global_transform.affine_inverse() * mi.global_transform
		var tip: Vector3 = rel * aabb.end
		var base: Vector3 = rel * aabb.position
		var axis: Vector3 = tip - base
		if axis.length() > best:
			best = axis.length()
			# The longest extent of the weapon, pointing away from the grip.
			var far: Vector3 = tip if tip.length() > base.length() else base
			_blade_local = (far).normalized()


## Body directions in skeleton space: right, up, forward.
func _frame() -> Dictionary:
	var sk := get_skeleton()
	var inv := sk.global_basis.orthonormalized().inverse()
	var fw: Vector3 = (inv * (facing.call() as Vector3)).normalized() if facing.is_valid() else Vector3.FORWARD
	var up: Vector3 = (inv * Vector3.UP).normalized()
	fw = (fw - up * fw.dot(up)).normalized()
	return {"r": fw.cross(up).normalized(), "u": up, "f": fw}


func _body(v: Vector3, f: Dictionary) -> Vector3:
	return f.r * v.x + f.u * v.y + f.f * v.z


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or fighter == null or not usable():
		return
	var state: String = fighter.state
	var active := state in ["windup", "release", "recover", "block"] or (ready_stance and state == "idle")
	if state == "dead" or state == "dodge" or state == "stagger" or state.begins_with("kick"):
		active = false
	_weight = move_toward(_weight, 1.0 if active else 0.0, delta * (9.0 if active else 4.0))
	_impact = _impact.move_toward(Vector3.ZERO, delta * 3.5) * pow(0.02, delta)
	if _weight <= 0.001 and _impact.length() < 0.001:
		return
	if view_camera != null and is_instance_valid(view_camera):
		_first_person(sk, delta)
		return
	var f := _frame()
	var chest: Vector3 = sk.get_bone_global_pose(_bones["DEF-spine.003"]).origin
	var p: float = fighter.phase_progress()
	var dir: String = fighter.direction
	var arc: Array = ARCS.get(dir, ARCS["right"])
	var reach := 1.15 if fighter.heavy else 1.0
	var hand := GUARD
	var blade_hint := Vector3(0.1, 0.8, 0.6)
	var body := Vector2.ZERO
	var b: Array = BODY.get(dir, BODY["right"])
	match state:
		"windup":
			var e: float = 1.0 - pow(1.0 - p, 2.0)
			hand = GUARD.lerp(arc[0] * reach, e)
			body = Vector2.ZERO.lerp(b[0] * reach, e)
		"release":
			var t: float = pow(p, 0.75)
			hand = _bezier(arc[0] * reach, arc[1], arc[2], t)
			body = (b[0] * reach).lerp(b[1], smoothstep(0.0, 1.0, p))
		"recover":
			var back: float = smoothstep(0.35, 1.0, p)
			hand = arc[2].lerp(GUARD, back)
			body = b[1].lerp(Vector2.ZERO, back)
		"block":
			var bl: Array = BLOCKS.get(String(fighter.block_direction), BLOCKS["right"])
			hand = bl[0]
			blade_hint = bl[1]
	var target: Vector3 = chest + _body(hand, f)
	hand_target = target
	# Lean the blade out from the body along the cut, or as the block asks.
	var pivot: Vector3 = chest - f.f * 0.15 - f.u * 0.1
	var blade: Vector3 = (target - pivot).normalized()
	if state == "block" or state == "idle":
		blade = _body(blade_hint, f).normalized()
	_spine(sk, f, body.x + _impact.x, body.y + _impact.y, _impact.z * 0.3)
	_arm(sk, f, target, blade, _weight)
	# The head stays on the foe while the body twists.
	_rotate(sk, _bones["DEF-head"], f.u, -(body.x) * 0.6 * _weight + _impact.x * 0.5, 1.0)
	_rotate(sk, _bones["DEF-head"], f.r, _impact.y * 0.8, 1.0)


## The view's own arcs: hand and blade placed relative to the camera, then
## carried into the skeleton's space. The torso barely twists, so the view
## stays steady.
func _first_person(sk: Skeleton3D, _delta: float) -> void:
	var cam := view_camera.global_transform
	var to_sk := sk.global_transform.affine_inverse()
	var f := _frame()
	var state: String = fighter.state
	var p: float = fighter.phase_progress()
	var arc: Array = FP_ARCS.get(String(fighter.direction), FP_ARCS["right"])
	var reach := 1.12 if fighter.heavy else 1.0
	var hand := FP_GUARD
	var blade_cam := FP_GUARD_BLADE
	var use_pivot := false
	var b: Array = BODY.get(String(fighter.direction), BODY["right"])
	var body := Vector2.ZERO
	if state in ["windup", "release", "recover"] and FP_KEYS.has(String(fighter.direction)):
		_keys = FP_FIST_KEYS if String(fighter.weapon_id) == "fists" else FP_KEYS
		var kp: Array = _fp_key_pose(String(fighter.direction), state, p, reach)
		hand = kp[0]
		blade_cam = kp[1]
		body = kp[2]
		state = "keyed"   # the blade comes from the key poses, not the old arc logic
	match state:
		"windup":
			var e: float = 1.0 - pow(1.0 - p, 2.0)
			hand = FP_GUARD.lerp(arc[0] * reach, e)
			body = Vector2.ZERO.lerp(b[0], e)
			use_pivot = e > 0.5
		"release":
			hand = _bezier(arc[0] * reach, arc[1], arc[2], pow(p, 0.75))
			body = b[0].lerp(b[1], smoothstep(0.0, 1.0, p))
			use_pivot = true
		"recover":
			var back: float = smoothstep(0.35, 1.0, p)
			hand = arc[2].lerp(FP_GUARD, back)
			body = b[1].lerp(Vector2.ZERO, back)
			use_pivot = back < 0.5
		"block":
			var bl: Array = FP_BLOCKS.get(String(fighter.block_direction), FP_BLOCKS["right"])
			hand = bl[0]
			blade_cam = bl[1]
	var world_hand: Vector3 = cam * Vector3(hand.x, hand.y, -hand.z)
	var target: Vector3 = to_sk * world_hand
	hand_target = target
	var blade_world: Vector3
	if use_pivot and String(fighter.direction) == "thrust":
		# A thrust points the blade straight out along the view.
		var pivot: Vector3 = cam * Vector3(0.0, -0.3, 0.3)
		blade_world = (world_hand - pivot).normalized()
	elif use_pivot:
		# A cut lays the blade across the view with the tip leading the swing:
		# flat and pointing the way it travels for a slash; tilting from up to
		# forward as an overhead comes down.
		var out: Vector3
		match String(fighter.direction):
			"left", "right":
				# The tip leads the slash round: back over the starting shoulder,
				# straight ahead at the moment of contact (mid-swing), out past
				# the far side at the end. Pointing it sideways throughout (as
				# before) left the tip short of anyone in front (reach play-test:
				# side cuts missed at 1.3 m by up to 0.9 m).
				var sweep: float = -1.0 if String(fighter.direction) == "left" else 1.0
				var t: float = 0.0
				if state == "release":
					t = pow(p, 0.75)
				elif state == "recover":
					t = 1.0
				var ang: float = deg_to_rad(lerpf(-105.0, 80.0, t)) * sweep
				out = Vector3(sin(ang), lerpf(0.25, 0.02, t), cos(ang))
			_:
				var down: float = p if state == "release" else (1.0 if state == "recover" else 0.0)
				out = Vector3(-0.05, lerpf(0.9, -0.35, down), lerpf(-0.1, 0.9, down))
		out = out.normalized()
		blade_world = (cam.basis * Vector3(out.x, out.y, -out.z)).normalized()
	else:
		blade_world = (cam.basis * Vector3(blade_cam.x, blade_cam.y, -blade_cam.z)).normalized()
	var blade: Vector3 = (to_sk.basis * blade_world).normalized()
	_spine(sk, f, (body.x * 0.3) + _impact.x, body.y * 0.3 + _impact.y, _impact.z * 0.3)
	_arm(sk, f, target, blade, _weight)


## Hand, blade and torso for an attack phase, blended between the key poses:
## a deliberate wind-up (eases in), a fast strike through contact, a controlled
## recovery back to guard.
var _keys: Dictionary = FP_KEYS


func _fp_key_pose(dir: String, state: String, p: float, reach: float) -> Array:
	var k: Array = _keys[dir]
	var b: Array = BODY.get(dir, BODY["right"])
	var guard_blade: Vector3 = FP_GUARD_BLADE.normalized()
	match state:
		"windup":
			var e := 1.0 - pow(1.0 - p, 3.0)
			return [FP_GUARD.lerp(k[0][0], e), guard_blade.slerp((k[0][1] as Vector3).normalized(), e), Vector2.ZERO.lerp(b[0], e)]
		"release":
			var t := pow(p, 0.8)
			var h: Vector3
			var bl: Vector3
			if t < 0.5:
				var s := smoothstep(0.0, 1.0, t / 0.5)
				h = (k[0][0] as Vector3).lerp(k[1][0] * reach, s)
				bl = (k[0][1] as Vector3).normalized().slerp((k[1][1] as Vector3).normalized(), s)
			else:
				var s2 := smoothstep(0.0, 1.0, (t - 0.5) / 0.5)
				h = ((k[1][0] as Vector3) * reach).lerp(k[2][0], s2)
				bl = (k[1][1] as Vector3).normalized().slerp((k[2][1] as Vector3).normalized(), s2)
			return [h, bl, (b[0] as Vector2).lerp(b[1], smoothstep(0.0, 1.0, p))]
	var back := smoothstep(0.3, 1.0, p)
	return [(k[2][0] as Vector3).lerp(FP_GUARD, back), (k[2][1] as Vector3).normalized().slerp(guard_blade, back), (b[1] as Vector2).lerp(Vector2.ZERO, back)]


func _bezier(a: Vector3, m: Vector3, e: Vector3, t: float) -> Vector3:
	# Through the middle point at t = 0.5.
	var c: Vector3 = m * 2.0 - (a + e) * 0.5
	return a.lerp(c, t).lerp(c.lerp(e, t), t)


func _spine(sk: Skeleton3D, f: Dictionary, twist: float, lean: float, side: float) -> void:
	for i in SPINE.size():
		var k: float = SPINE_SHARE[i]
		var bone: int = _bones[SPINE[i]]
		var g := sk.get_bone_global_pose(bone)
		var rot: Basis = Basis(f.u, twist * k * _weight_or_impact()) * Basis(f.r, -lean * k * _weight_or_impact()) * Basis(f.f, side * k)
		sk.set_bone_global_pose(bone, Transform3D(rot * g.basis, g.origin))


func _weight_or_impact() -> float:
	return maxf(_weight, minf(1.0, _impact.length() * 4.0))


func _rotate(sk: Skeleton3D, bone: int, axis: Vector3, angle: float, w: float) -> void:
	if absf(angle) < 0.0001:
		return
	var g := sk.get_bone_global_pose(bone)
	sk.set_bone_global_pose(bone, Transform3D(Basis(axis, angle * w) * g.basis, g.origin))


## Two-bone reach for the right arm, then the wrist turns the blade.
func _arm(sk: Skeleton3D, f: Dictionary, target: Vector3, blade: Vector3, w: float) -> void:
	if w <= 0.001:
		return
	var ua: int = _bones[ARM[0]]
	var fa: int = _bones[ARM[1]]
	var hd: int = _bones[ARM[2]]
	var g1 := sk.get_bone_global_pose(ua)
	var a := g1.origin
	var b := sk.get_bone_global_pose(fa).origin
	var c := sk.get_bone_global_pose(hd).origin
	var l1 := (b - a).length()
	var l2 := (c - b).length()
	var to := target - a
	var d := clampf(to.length(), 0.05, (l1 + l2) * 0.995)
	var dir: Vector3 = to.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	# The elbow drops and points out to the side.
	var pole: Vector3 = (-f.u * 0.75 + f.r * 0.55 - f.f * 0.1).normalized()
	pole = (pole - dir * pole.dot(dir)).normalized()
	var elbow: Vector3 = a + dir * cos_a * l1 + pole * sqrt(1.0 - cos_a * cos_a) * l1
	var q1 := Quaternion((b - a).normalized(), (elbow - a).normalized())
	_set_rot(sk, ua, Basis(q1) * g1.basis, w)
	var g2 := sk.get_bone_global_pose(fa)
	var c2 := sk.get_bone_global_pose(hd).origin
	var q2 := Quaternion((c2 - g2.origin).normalized(), (target - g2.origin).normalized())
	_set_rot(sk, fa, Basis(q2) * g2.basis, w)
	var g3 := sk.get_bone_global_pose(hd)
	var now_blade: Vector3 = (g3.basis * _blade_local).normalized()
	var q3 := Quaternion(now_blade, blade)
	_set_rot(sk, hd, Basis(q3) * g3.basis, w)


func _set_rot(sk: Skeleton3D, bone: int, basis: Basis, w: float) -> void:
	var g := sk.get_bone_global_pose(bone)
	var from := g.basis.orthonormalized().get_rotation_quaternion()
	var to := basis.orthonormalized().get_rotation_quaternion()
	sk.set_bone_global_pose(bone, Transform3D(Basis(from.slerp(to, w)).scaled(g.basis.get_scale()), g.origin))
