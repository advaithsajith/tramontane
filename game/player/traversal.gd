extends Node
## Moving like no ordinary knight:
##   shield slide   sprinting, press crouch: ride the shield like a sled, faster
##                  downhill; A and D steer; jump hops off; it stops when slow
##   glider         in the air, press jump again: a waxed-linen wing on an ash
##                  frame opens; drift down, steer with the view; jump to close
##   shield throw   R throws the shield ahead, spinning. It hangs in the air a
##                  moment; land on it in mid-air to bounce up again (a second
##                  jump), or let it strike a foe and come back
## The player asks `step()` each physics frame; it returns true when it has
## moved the body itself this frame.

const SLIDE_MIN_SPEED := 1.4
const SLIDE_FRICTION := 0.6       ## slowing on the level, m/s per second
const SLIDE_GRAVITY := 11.0       ## pull down a slope
const SLIDE_MAX := 16.0
const SLIDE_STEER := 1.8
const GLIDE_FALL := 2.0           ## fall speed held under the wing
const GLIDE_SPEED := 8.5
const GLIDE_STAMINA := 7.0        ## per second
const THROW_SPEED := 14.0
const THROW_HANG := 1.1
const BOUNCE_SPEED := 7.5

var player: CharacterBody3D
## "", "slide" or "glide".
var mode := ""
var slide_speed := 0.0
var shield_out: Node3D = null    ## the thrown shield, while it flies
var bounces := 0
## Air jumps used since last on the ground (the shield vault is one per jump).
var air_jumps := 0

var _slide_dir := Vector3.FORWARD
var _wing: Node3D
var _board: Node3D
var _thrown_vel := Vector3.ZERO
var _thrown_age := 0.0
var _returning := false


func _ready() -> void:
	name = "Traversal"
	player = get_parent() as CharacterBody3D
	if not InputMap.has_action(&"throw_shield"):
		InputMap.add_action(&"throw_shield")
		var k := InputEventKey.new()
		k.physical_keycode = KEY_R
		InputMap.action_add_event(&"throw_shield", k)
	_wing = _make_wing()
	_wing.visible = false
	player.add_child(_wing)
	_board = Node3D.new()  # built from the worn shield when first needed
	_board.visible = false
	player.add_child(_board)


func _fighter() -> Node:
	var c := player.get_node_or_null("Combat")
	return c.fighter if c else null


# --- entry points (also used by tests) ---

func start_slide() -> bool:
	var flat := Vector3(player.velocity.x, 0, player.velocity.z)
	if mode != "" or not player.is_on_floor() or flat.length() < 3.0:
		return false
	mode = "slide"
	slide_speed = flat.length() + 1.0
	_slide_dir = flat.normalized()
	_fresh_board()
	_board.visible = true
	_set_back_shield(false)
	if player.is_crouching:
		player._set_crouching(false)
	return true


func open_glider() -> bool:
	var f := _fighter()
	if mode != "" or player.is_on_floor() or (f and f.stamina < 10.0):
		return false
	mode = "glide"
	_wing.visible = true
	# Sat in the harness, hands on the control bar.
	if player.anim:
		player.anim.set_riding(true)
	return true


func stop() -> void:
	if mode == "slide":
		_board.visible = false
		_set_back_shield(shield_out == null)
	if mode == "glide" and player.anim:
		player.anim.set_riding(false)
	_wing.visible = false
	mode = ""


func throw_shield() -> bool:
	if shield_out != null:
		return false
	var look: Vector3 = -player.camera.global_transform.basis.z if player.camera else Vector3.FORWARD
	var dir := Vector3(look.x, maxf(look.y, -0.1) * 0.6, look.z).normalized()
	shield_out = _make_board()
	shield_out.name = "ThrownShield"
	player.get_parent().add_child(shield_out)
	shield_out.global_position = player.global_position + Vector3(0, 1.3, 0) + dir * 0.8
	_thrown_vel = dir * THROW_SPEED
	_thrown_age = 0.0
	_returning = false
	_set_back_shield(false)
	return true


## A second jump in mid-air: the shield drops under the knight's feet, he kicks
## off it, and it flies back to him (Space in the air, once per jump).
func shield_vault() -> bool:
	if player.is_on_floor() or mode != "" or air_jumps > 0:
		return false
	air_jumps += 1
	bounces += 1
	player.velocity.y = BOUNCE_SPEED
	if shield_out == null:
		shield_out = _make_board()
		shield_out.name = "ThrownShield"
		player.get_parent().add_child(shield_out)
		_set_back_shield(false)
	shield_out.global_position = player.global_position + Vector3(0, -0.1, 0)
	_thrown_vel = Vector3(0, -4.0, 0)
	_thrown_age = THROW_HANG
	_returning = false
	if player.anim:
		player.anim.jump()
	return true


## Called by the player each physics frame. True when this moved the body.
func step(delta: float) -> bool:
	if Input.is_action_just_pressed(&"throw_shield") and not player.frozen:
		throw_shield()
	if shield_out:
		_fly_shield(delta)
	match mode:
		"slide":
			_slide(delta)
			return true
		"glide":
			_glide(delta)
			return true
	if not player.frozen:
		if Input.is_action_just_pressed(&"crouch") and player.is_sprinting:
			if start_slide():
				return true
		if player.is_on_floor():
			air_jumps = 0
		if Input.is_action_just_pressed(&"jump") and not player.is_on_floor() and player._coyote <= 0.0:
			# First press in the air: kick off the shield for a second jump. Next press: the glider.
			if air_jumps == 0 and shield_vault():
				return false
			if open_glider():
				return true
	return false


# --- the slide ---

func _slide(delta: float) -> void:
	if not player.is_on_floor():
		player.velocity.y -= 9.8 * delta
	var n: Vector3 = player.get_floor_normal() if player.is_on_floor() else Vector3.UP
	# Downhill pulls, uphill slows, the level rubs a little.
	var downhill := Vector3(n.x, 0, n.z)
	slide_speed += downhill.dot(_slide_dir) * SLIDE_GRAVITY * delta
	slide_speed -= SLIDE_FRICTION * delta
	slide_speed = clampf(slide_speed, 0.0, SLIDE_MAX)
	var steer := Input.get_axis(&"move_left", &"move_right") if not player.frozen else 0.0
	_slide_dir = _slide_dir.rotated(Vector3.UP, -steer * SLIDE_STEER * delta)
	player.velocity.x = _slide_dir.x * slide_speed
	player.velocity.z = _slide_dir.z * slide_speed
	if Input.is_action_just_pressed(&"jump") and player.is_on_floor():
		player.velocity.y = 6.0
		stop()
	player.move_and_slide()
	player.body_yaw = atan2(-_slide_dir.x, -_slide_dir.z)
	player._model.rotation.y = player.body_yaw
	_board.rotation.y = player.body_yaw
	if player.anim:
		player.anim.update(delta, 0.0, true, true)
	player._rig.tick(delta, player._head_offset(), true, 0.0)
	# Off the end: too slow, or into a wall.
	if slide_speed < SLIDE_MIN_SPEED or (player.is_on_wall() and slide_speed > 3.0):
		stop()


# --- the glider ---

func _glide(delta: float) -> void:
	var f := _fighter()
	if f:
		f.stamina = maxf(0.0, f.stamina - GLIDE_STAMINA * delta)
		f._since_spend = 0.0
	var look: Vector3 = -player.camera.global_transform.basis.z if player.camera else Vector3.FORWARD
	var dir := Vector3(look.x, 0, look.z).normalized()
	var flat := Vector3(player.velocity.x, 0, player.velocity.z).move_toward(dir * GLIDE_SPEED, 6.0 * delta)
	player.velocity.x = flat.x
	player.velocity.z = flat.z
	player.velocity.y = maxf(player.velocity.y - 9.8 * delta, -GLIDE_FALL)
	player.move_and_slide()
	player.body_yaw = atan2(-dir.x, -dir.z)
	player._model.rotation.y = player.body_yaw
	_wing.rotation.y = player.body_yaw
	player._rig.tick(delta, player._head_offset(), false, 0.0)
	var out_of_breath: bool = f != null and f.stamina <= 0.0
	if player.is_on_floor() or out_of_breath or (Input.is_action_just_pressed(&"jump") and not player.frozen):
		stop()


# --- the thrown shield ---

func _fly_shield(delta: float) -> void:
	_thrown_age += delta
	shield_out.rotate_y(delta * 18.0)
	var hand: Vector3 = player.global_position + Vector3(0, 1.3, 0)
	if not _returning:
		# Out, slowing to a hover, then home.
		_thrown_vel = _thrown_vel.move_toward(Vector3.ZERO, THROW_SPEED * 1.6 * delta)
		shield_out.global_position += _thrown_vel * delta
		if _thrown_age > THROW_HANG + 0.5:
			_returning = true
		_strike_with_shield()
		# Landed on in mid-air: bounce.
		var feet := player.global_position
		if not player.is_on_floor() and player.velocity.y <= 0.5:
			var d := shield_out.global_position - feet
			if absf(d.y) < 0.9 and Vector2(d.x, d.z).length() < 1.3:
				player.velocity.y = BOUNCE_SPEED
				bounces += 1
				if mode == "glide":
					stop()
				_returning = true
	else:
		var to := hand - shield_out.global_position
		if to.length() < 0.8:
			shield_out.queue_free()
			shield_out = null
			if mode != "slide":
				_set_back_shield(true)
			return
		shield_out.global_position += to.normalized() * minf(to.length(), 18.0 * delta)


func _strike_with_shield() -> void:
	var me := player.get_node_or_null("Combat")
	for c in get_tree().get_nodes_in_group(&"combatants"):
		if me == null or c == me or c.team == "player" or not c.fighter.is_alive() or not is_instance_valid(c.body):
			continue
		if c.body.global_position.distance_to(shield_out.global_position - Vector3(0, 1.0, 0)) < 1.1:
			c.fighter.stagger(0.6)
			if c.body.has_method("push"):
				c.body.push(_thrown_vel.normalized() * 2.5)
			_returning = true
			return


# --- looks ---

func _set_back_shield(on: bool) -> void:
	var sk: Skeleton3D = player.skeleton()
	if sk == null:
		return
	for m in sk.find_children("shield", "MeshInstance3D", true, false):
		m.visible = on


## The knight's heater shield as a free object (for sliding and throwing): the
## worn shield baked in its current pose, laid flat with its face up.
func _make_board() -> Node3D:
	var holder := Node3D.new()
	var sk: Skeleton3D = player.skeleton() if player else null
	var src: MeshInstance3D = null
	if sk:
		var found := sk.find_children("shield", "MeshInstance3D", true, false)
		if not found.is_empty():
			src = found[0]
	var mi := MeshInstance3D.new()
	var mesh: Mesh = null
	if src and src.mesh and src.is_inside_tree():
		mesh = src.bake_mesh_from_current_skeleton_pose() if src.skin else src.mesh
	if mesh and mesh.get_surface_count() > 0 and mesh.get_aabb().size.length() > 0.2:
		mi.mesh = mesh
		if src:
			for i in mini(src.mesh.get_surface_count(), mesh.get_surface_count()):
				var mat := src.get_active_material(i)
				if mat:
					mi.set_surface_override_material(i, mat)
		var box := mesh.get_aabb()
		# The thinnest side is the shield's thickness: turn it to point up.
		var sz := box.size
		var thin := 0 if sz.x <= sz.y and sz.x <= sz.z else (1 if sz.y <= sz.z else 2)
		var long := 1 if thin != 1 and sz.y >= sz.x and sz.y >= sz.z else (2 if thin != 2 and sz.z >= sz.x else 0)
		if long == thin:
			long = (thin + 1) % 3
		var axes := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
		var up: Vector3 = axes[thin]
		var fwd: Vector3 = axes[long]
		var side := up.cross(fwd)
		# Rows of the rotation that maps the shield's axes onto x=side, y=up, z=fwd.
		var rot := Basis(Vector3(side.x, up.x, fwd.x), Vector3(side.y, up.y, fwd.y), Vector3(side.z, up.z, fwd.z))
		var pivot := Node3D.new()
		pivot.basis = rot
		pivot.position = Vector3(0, 0.1, 0) - rot * box.get_center()
		mi.position = Vector3.ZERO
		pivot.add_child(mi)
		holder.add_child(pivot)
	else:
		var b := BoxMesh.new()
		b.size = Vector3(0.55, 0.05, 0.75)
		mi.mesh = b
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.6, 0.1, 0.08)
		mi.material_override = m
		mi.position.y = 0.1
		holder.add_child(mi)
	return holder


func _fresh_board() -> void:
	if _board:
		_board.queue_free()
	_board = _make_board()
	player.add_child(_board)


## A waxed-linen wing on an ash frame, held overhead.
func _make_wing() -> Node3D:
	var holder := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var span := 1.6
	var pts := [Vector3(0, 2.75, -0.75), Vector3(-span, 2.2, 0.45), Vector3(span, 2.2, 0.45), Vector3(0, 2.35, 0.3)]
	for tri in [[0, 1, 3], [0, 3, 2]]:
		for i in tri:
			st.set_uv(Vector2(pts[i].x / span * 0.5 + 0.5, pts[i].z + 0.5))
			st.add_vertex(pts[i])
	st.generate_normals()
	var cloth := MeshInstance3D.new()
	cloth.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.8, 0.64)
	m.roughness = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.material_override = m
	holder.add_child(cloth)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.32, 0.18)
	# The A-frame: two down-tubes from the keel to a control bar at the hands.
	var bar_l := Vector3(-0.42, 1.2, -0.42)
	var bar_r := Vector3(0.42, 1.2, -0.42)
	var hang := Vector3(0, 2.32, -0.1)
	for spar in [[pts[0], pts[1]], [pts[0], pts[2]], [pts[1], pts[2]], [pts[0], pts[3]],
			[hang, bar_l], [hang, bar_r], [bar_l, bar_r], [Vector3(0, 1.75, 0), hang]]:
		var a: Vector3 = spar[0]
		var b: Vector3 = spar[1]
		var rod := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.015
		cyl.bottom_radius = 0.015
		cyl.height = a.distance_to(b)
		rod.mesh = cyl
		rod.material_override = wood
		holder.add_child(rod)
		rod.position = (a + b) * 0.5
		var up := (b - a).normalized()
		var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		rod.basis = Basis(side, up, side.cross(up))
	return holder
