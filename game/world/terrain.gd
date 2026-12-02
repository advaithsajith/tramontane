extends Node3D
## The countryside round the castle: rolling hills that flatten to a level
## apron at the walls, a gravel road winding south from the gate, and a ring
## of higher hills at the edge of the land. The shape is one function,
## height_at(), used by the mesh, the collision and everything placed on it.

const SIZE := 640.0           ## metres across
const STEP := 2.0             ## metres between vertices
const CHUNK := 64.0           ## metres per mesh chunk
const BASE := -0.06           ## level of the castle apron (just under the cobbles)
const FLAT_RADIUS := 40.0     ## fully level out to here from the castle centre
const BLEND := 45.0           ## then rises to full hills over this distance
const HILL := 22.0            ## height of the rolling hills
const ROAD_WIDTH := 3.0       ## half width of the road, metres

static var _noise: FastNoiseLite
static var _detail: FastNoiseLite


static func _n() -> FastNoiseLite:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 1290
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.0055
		_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		_noise.fractal_octaves = 4
		_detail = FastNoiseLite.new()
		_detail.seed = 77
		_detail.frequency = 0.045
	return _noise


## The road's centre line: south from the gate, wandering gently.
static func road_x(z: float) -> float:
	if z < 16.0:
		return 0.0
	var s := smoothstep(16.0, 60.0, z)
	return s * (sin(z * 0.018) * 22.0 + sin(z * 0.047 + 1.3) * 7.0)


## 1 on the road, 0 in the fields.
static func road_mask(x: float, z: float) -> float:
	if z < 14.0 or z > SIZE * 0.5:
		return 0.0
	var d := absf(x - road_x(z))
	return 1.0 - smoothstep(ROAD_WIDTH, ROAD_WIDTH + 1.6, d)


## How far the ground is from the level castle apron: 0 there, 1 in open country.
static func wildness(x: float, z: float) -> float:
	var r := Vector2(x, z * 1.15).length()
	return smoothstep(FLAT_RADIUS, FLAT_RADIUS + BLEND, r)


static func height_at(x: float, z: float) -> float:
	var n := _n()
	var hills := (n.get_noise_2d(x, z) * 0.5 + 0.5) * HILL
	hills += _detail.get_noise_2d(x, z) * 0.6
	# A ring of higher hills closes the horizon at the edge of the land.
	var edge := smoothstep(SIZE * 0.36, SIZE * 0.5, maxf(absf(x), absf(z)))
	hills += edge * 30.0
	var h := lerpf(BASE, BASE + hills, wildness(x, z))
	# The road is cut level across its width, following the land along it.
	var rm := road_mask(x, z)
	if rm > 0.0:
		var centre := lerpf(BASE, BASE + (n.get_noise_2d(road_x(z), z) * 0.5 + 0.5) * HILL, wildness(road_x(z), z))
		h = lerpf(h, centre, smoothstep(0.0, 0.6, rm))
	return h


## Steepness 0 (level) to 1 (cliff), from the height function.
static func slope_at(x: float, z: float) -> float:
	var dx := height_at(x + 1.0, z) - height_at(x - 1.0, z)
	var dz := height_at(x, z + 1.0) - height_at(x, z - 1.0)
	return clampf(Vector2(dx, dz).length() * 0.5, 0.0, 1.0)


func _ready() -> void:
	name = "Terrain"
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/terrain.gdshader")
	for id in ["grass_ground", "dry_ground_01", "gravel_road", "rock_3"]:
		var key: String = {"grass_ground": "grass", "dry_ground_01": "dirt", "gravel_road": "road", "rock_3": "rock"}[id]
		mat.set_shader_parameter(key + "_albedo", load("res://assets/textures/%s/albedo.jpg" % id))
		mat.set_shader_parameter(key + "_normal", load("res://assets/textures/%s/normal.jpg" % id))
		mat.set_shader_parameter(key + "_orm", load("res://assets/textures/%s/orm.jpg" % id))
	var half := SIZE * 0.5
	var per := int(CHUNK / STEP)
	var cz := -half
	while cz < half:
		var cx := -half
		while cx < half:
			var mi := MeshInstance3D.new()
			mi.mesh = _chunk_mesh(cx, cz, per)
			mi.material_override = mat
			mi.name = "Chunk_%d_%d" % [int(cx), int(cz)]
			add_child(mi)
			cx += CHUNK
		cz += CHUNK
	_build_collision()


func _chunk_mesh(x0: float, z0: float, per: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in per + 1:
		for i in per + 1:
			var x := x0 + i * STEP
			var z := z0 + j * STEP
			var h := height_at(x, z)
			var dx := height_at(x + STEP, z) - height_at(x - STEP, z)
			var dz := height_at(x, z + STEP) - height_at(x, z - STEP)
			var normal := Vector3(-dx, 2.0 * STEP, -dz).normalized()
			# Vertex colour carries the surface blend: R road, G rock, B dry ground.
			var rock := smoothstep(0.45, 0.75, 1.0 - normal.y + _detail.get_noise_2d(x * 2.0, z * 2.0) * 0.05)
			# Bare earth only in scattered patches, and trodden round the castle.
			var dry := clampf(_detail.get_noise_2d(x * 0.4 + 300.0, z * 0.4) * 1.6 - 0.55, 0.0, 1.0) * wildness(x, z)
			dry = maxf(dry, 1.0 - smoothstep(0.0, 0.35, wildness(x, z)))
			st.set_color(Color(road_mask(x, z), rock, dry))
			st.set_normal(normal)
			st.set_uv(Vector2(x, z))
			st.add_vertex(Vector3(x, h, z))
	var row := per + 1
	for j in per:
		for i in per:
			var a := j * row + i
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + row)
			st.add_index(a + 1)
			st.add_index(a + row + 1)
			st.add_index(a + row)
	st.generate_tangents()
	return st.commit()


func _build_collision() -> void:
	var n := int(SIZE / STEP) + 1
	var data := PackedFloat32Array()
	data.resize(n * n)
	var half := SIZE * 0.5
	for j in n:
		for i in n:
			data[j * n + i] = height_at(-half + i * STEP, -half + j * STEP)
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = data
	var body := StaticBody3D.new()
	body.name = "Ground"
	var cs := CollisionShape3D.new()
	cs.shape = shape
	# The heightmap is centred and one unit per sample; stretch it to STEP.
	cs.scale = Vector3(STEP, 1.0, STEP)
	body.add_child(cs)
	add_child(body)
	# Invisible walls at the edge of the land.
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var wall := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(4.0 if side.x != 0.0 else SIZE, 200.0, 4.0 if side.z != 0.0 else SIZE)
		wall.shape = box
		wall.position = side * (half - 6.0) + Vector3(0, 60, 0)
		body.add_child(wall)
