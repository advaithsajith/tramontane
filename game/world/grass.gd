extends Node3D
## Fields of tall grass and wildflowers that sway in the wind and part round
## the player. Grown in square chunks round `focus` (the player): thick close
## by, thinner further out, and let go behind as you travel.

const Terrain := preload("res://world/terrain.gd")
const SHADER := preload("res://world/grass.gdshader")

const CHUNK := 12.0
const NEAR := 40.0           ## thick grass out to here
const FAR := 92.0            ## thin grass out to here
const NEAR_DENSITY := 3.0    ## clumps per square metre, close by
const FAR_DENSITY := 0.7
const FLOWER_SHARE := 0.11   ## of clumps in a flower patch that are flowers
const BUILD_PER_FRAME := 3
## Inside the castle walls (and the walls themselves): no grass.
const CASTLE := Rect2(-21.0, -18.5, 42.0, 37.0)

## Poppies, lavender (twice as common), broom yellow, wild carrot white.
const FLOWERS := [Color(0.78, 0.07, 0.05), Color(0.48, 0.34, 0.8), Color(0.48, 0.34, 0.8), Color(0.95, 0.8, 0.16), Color(0.96, 0.95, 0.9)]

var focus := Vector3.ZERO
var follow_player := true

var _chunks: Dictionary = {}   # Vector2i -> {"dense": bool, "node": Node3D, "points": PackedVector3Array, "flowers": int}
var _clump: ArrayMesh
var _flower: ArrayMesh
var _material: ShaderMaterial
var _patches := FastNoiseLite.new()
var _fields := FastNoiseLite.new()


func _ready() -> void:
	name = "Grass"
	_patches.seed = 5
	_patches.frequency = 0.035
	_fields.seed = 9
	_fields.frequency = 0.012
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_clump = _make_clump()
	_flower = _make_flower()


func chunk_count() -> int:
	return _chunks.size()


## How many grass clumps stand within r metres of p (flat distance).
func blades_near(p: Vector3, r: float) -> int:
	var n := 0
	for key in _chunks:
		for q in _chunks[key].points:
			if Vector2(q.x - p.x, q.z - p.z).length() <= r:
				n += 1
	return n


func flowers_total() -> int:
	var n := 0
	for key in _chunks:
		n += int(_chunks[key].flowers)
	return n


func _process(_delta: float) -> void:
	if follow_player:
		var p := get_tree().get_first_node_in_group(&"player") as Node3D
		if p:
			focus = p.global_position
	RenderingServer.global_shader_parameter_set(&"player_pos", focus)
	_update(BUILD_PER_FRAME)


## Grows and drops chunks for the current focus all at once.
func refresh() -> void:
	RenderingServer.global_shader_parameter_set(&"player_pos", focus)
	_update(100000)


func _update(budget: int) -> void:
	var want: Dictionary = {}
	var c := Vector2i(floori(focus.x / CHUNK), floori(focus.z / CHUNK))
	var reach := int(ceil(FAR / CHUNK))
	for j in range(-reach, reach + 1):
		for i in range(-reach, reach + 1):
			var key := c + Vector2i(i, j)
			var centre := Vector2((key.x + 0.5) * CHUNK, (key.y + 0.5) * CHUNK)
			var d := centre.distance_to(Vector2(focus.x, focus.z))
			if d <= FAR:
				want[key] = d <= NEAR
	for key in _chunks.keys():
		if not want.has(key) or want[key] != _chunks[key].dense:
			_chunks[key].node.queue_free()
			_chunks.erase(key)
	# Nearest first, a few per frame so travelling never hitches.
	var missing: Array = []
	for key in want:
		if not _chunks.has(key):
			missing.append(key)
	missing.sort_custom(func(a, b) -> bool:
		return Vector2(a).distance_squared_to(Vector2(c)) < Vector2(b).distance_squared_to(Vector2(c)))
	for k in mini(budget, missing.size()):
		_build(missing[k], want[missing[k]])


func _density(x: float, z: float) -> float:
	if CASTLE.has_point(Vector2(x, z)):
		return 0.0
	var d := 1.0 - Terrain.road_mask(x, z) * 1.2
	d *= 1.0 - smoothstep(0.35, 0.6, Terrain.slope_at(x, z))
	d *= 0.25 + 0.75 * smoothstep(0.0, 0.5, Terrain.wildness(x, z))
	d *= 0.45 + 0.55 * clampf(_fields.get_noise_2d(x, z) * 1.5 + 0.6, 0.0, 1.0)
	return clampf(d, 0.0, 1.0)


func _build(key: Vector2i, dense: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) ^ (1 if dense else 2)
	var count := int(CHUNK * CHUNK * (NEAR_DENSITY if dense else FAR_DENSITY))
	var grass_xf: Array[Transform3D] = []
	var grass_data: Array[Color] = []
	var flower_xf: Array[Transform3D] = []
	var flower_data: Array[Color] = []
	var points := PackedVector3Array()
	var x0 := key.x * CHUNK
	var z0 := key.y * CHUNK
	for i in count:
		var x := x0 + rng.randf() * CHUNK
		var z := z0 + rng.randf() * CHUNK
		if rng.randf() > _density(x, z):
			continue
		var pos := Vector3(x, Terrain.height_at(x, z) - 0.03, z)
		var size := rng.randf_range(0.75, 1.25) * (1.0 if dense else 1.5)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.85, 1.2), size))
		var patch := _patches.get_noise_2d(x, z)
		if dense and patch > 0.25 and rng.randf() < FLOWER_SHARE * (1.0 + patch * 2.0):
			var hue: Color = FLOWERS[int((patch * 7.0 + _fields.get_noise_2d(z, x) * 3.0) * 2.0) % FLOWERS.size() if patch > 0.0 else 0]
			flower_xf.append(Transform3D(basis, pos))
			flower_data.append(Color(hue.r, hue.g, hue.b, 1.0))
			continue
		grass_xf.append(Transform3D(basis, pos))
		# r: colour variation, g: how dry and golden.
		# Golden only in drifts; mostly green.
		# Midsummer in the south: green in the hollows, gold drifts on the rises.
		var rise := clampf((pos.y - 4.0) / 14.0, 0.0, 0.5)
		grass_data.append(Color(rng.randf(), clampf(_fields.get_noise_2d(x * 1.5, z * 1.5) * 1.6 - 0.15 + rise, 0.0, 1.0), 0.0, 0.0))
		points.append(pos)
	var holder := Node3D.new()
	holder.name = "Chunk_%d_%d" % [key.x, key.y]
	add_child(holder)
	if not grass_xf.is_empty():
		holder.add_child(_multimesh(_clump, grass_xf, grass_data))
	if not flower_xf.is_empty():
		holder.add_child(_multimesh(_flower, flower_xf, flower_data))
	_chunks[key] = {"dense": dense, "node": holder, "points": points, "flowers": flower_xf.size()}


func _multimesh(mesh: Mesh, xf: Array[Transform3D], data: Array[Color]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_custom_data(i, data[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


## A clump of nine tapering blades, each bending a little. UV.y runs 0 at the
## root to 1 at the tip; the shader uses it for colour, wind and parting.
func _make_clump() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for b in 16:
		var a := rng.randf() * TAU
		var root := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.34)
		var face := rng.randf() * TAU
		var side := Vector3(cos(face), 0, sin(face))
		var lean := Vector3(-side.z, 0, side.x) * rng.randf_range(0.08, 0.3)
		var height := rng.randf_range(0.5, 1.1)
		var width := rng.randf_range(0.016, 0.03)
		_blade(st, root, side, lean, height, width, 3, Color(1, 1, 1))
	st.generate_normals()
	return st.commit()


## A wildflower: two stems and a small cross of petals at the top. Vertex
## colour red marks the flower head; the shader colours it per instance.
func _make_flower() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for s in 3:
		var a := rng.randf() * TAU
		var root := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.08)
		var side := Vector3(1, 0, 0).rotated(Vector3.UP, rng.randf() * TAU)
		var lean := Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.05, 0.05))
		var height := rng.randf_range(0.45, 0.7)
		_blade(st, root, side, lean, height, 0.008, 3, Color(0, 1, 1))
		_bloom(st, root + Vector3(0, height, 0) + lean, rng.randf_range(0.035, 0.05))
	st.generate_normals()
	return st.commit()


## A cup of five rounded petals opening upward, about 8 to 10 cm across.
func _bloom(st: SurfaceTool, centre: Vector3, r: float) -> void:
	for k in 5:
		var a0 := k * TAU / 5.0
		var mid := Vector3(cos(a0), 0.55, sin(a0)).normalized()
		var across := Vector3(-sin(a0), 0, cos(a0))
		var tip := centre + mid * r
		var l := centre + mid * r * 0.55 - across * r * 0.42
		var rr := centre + mid * r * 0.55 + across * r * 0.42
		for v in [centre, l, tip, centre, tip, rr]:
			st.set_color(Color(1, 1, 1))
			st.set_uv(Vector2(0.5, 1.0))
			st.add_vertex(v)


func _blade(st: SurfaceTool, root: Vector3, side: Vector3, lean: Vector3, height: float, width: float,
		segments: int, col: Color) -> void:
	var prev_l := root - side * width
	var prev_r := root + side * width
	for s in range(1, segments + 1):
		var t := float(s) / segments
		var centre := root + Vector3(0, height * t, 0) + lean * t * t
		var w := width * (1.0 - t * 0.92)
		var l := centre - side * w
		var r := centre + side * w
		_quad(st, prev_l, prev_r, r, l, col, t, float(s - 1) / segments)
		prev_l = l
		prev_r = r


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, t_top: float, t_bottom: float = -1.0) -> void:
	var tb := t_top if t_bottom < 0.0 else t_bottom
	var verts := [[a, tb], [b, tb], [c, t_top], [a, tb], [c, t_top], [d, t_top]]
	for v in verts:
		st.set_color(col)
		st.set_uv(Vector2(0.5, v[1]))
		st.add_vertex(v[0])
