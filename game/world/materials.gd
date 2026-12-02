extends RefCounted
## Builds one shared material per texture id and binds it to mesh surfaces by
## the material-slot name the Blender exports carry. Models ship without
## embedded textures; res://assets/textures/<id>/{albedo,normal,orm}.jpg supply them.

const TEX_DIR := "res://assets/textures/"

## Slots that have no scanned texture set.
const FLAT := {
	"iron": {"albedo": Color(0.13, 0.125, 0.12), "roughness": 0.55, "metallic": 1.0},
	"rope": {"albedo": Color(0.55, 0.46, 0.33), "roughness": 0.95, "metallic": 0.0},
}

## Per-texture adjustments on top of the scanned maps.
const TWEAKS := {
	"cobblestone_floor_04": {"normal_scale": 1.25},
	# The scans are grey rubble; warm them toward Aigues-Mortes limestone.
	"castle_wall_slates": {"normal_scale": 1.15, "albedo": Color(1.14, 1.05, 0.88)},
	"old_stone_wall": {"normal_scale": 1.15, "albedo": Color(1.14, 1.05, 0.88)},
	"castle_wall_varriation": {"albedo": Color(1.1, 1.04, 0.9)},
	"rough_linen": {"albedo": Color(0.62, 0.12, 0.1), "cull_disabled": true},
	# The baked grime darkens the walls a good deal; lift and warm the stone to
	# sunlit Aigues-Mortes limestone, and calm the over-bright repair rubble.
	"large_sandstone_blocks_01": {"tile_m": 3.0, "normal_scale": 1.1, "albedo": Color(1.42, 1.27, 1.0)},
	"medieval_blocks_03": {"albedo": Color(1.3, 1.2, 1.0)},
	"medieval_blocks_05": {"albedo": Color(1.12, 1.04, 0.9)},
	# Southern lime render: pale, warm and bright in the sun.
	"worn_cracked_plaster": {"albedo": Color(1.38, 1.27, 1.06)},
}

## Models are unwrapped so that 1 UV unit is this many metres.
const UV_UNIT_M := 2.0

static var _cache: Dictionary = {}


static func has_textures(slot: String) -> bool:
	return ResourceLoader.exists(TEX_DIR + slot + "/albedo.jpg")


static func get_material(slot: String) -> Material:
	if _cache.has(slot):
		return _cache[slot]
	var m: BaseMaterial3D = null
	if has_textures(slot):
		var o := ORMMaterial3D.new()
		o.albedo_texture = load(TEX_DIR + slot + "/albedo.jpg")
		o.orm_texture = load(TEX_DIR + slot + "/orm.jpg")
		o.normal_enabled = true
		o.normal_texture = load(TEX_DIR + slot + "/normal.jpg")
		o.ao_enabled = true
		o.ao_light_affect = 0.25
		o.vertex_color_use_as_albedo = true
		o.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m = o
	elif FLAT.has(slot):
		var s := StandardMaterial3D.new()
		s.albedo_color = FLAT[slot].albedo
		s.roughness = FLAT[slot].roughness
		s.metallic = FLAT[slot].metallic
		s.vertex_color_use_as_albedo = true
		m = s
	else:
		return null
	var tw: Dictionary = TWEAKS.get(slot, {})
	if tw.has("normal_scale"):
		m.normal_scale = tw.normal_scale
	if tw.has("albedo"):
		m.albedo_color = tw.albedo
	if tw.has("tile_m"):
		# A scan that covers more ground than one UV unit is stretched to its real size.
		var k: float = UV_UNIT_M / float(tw.tile_m)
		m.uv1_scale = Vector3(k, k, 1.0)
	if tw.get("cull_disabled", false):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.resource_name = slot
	_cache[slot] = m
	return m


## Overrides every surface under root whose material is named after a known
## slot. Returns how many surfaces were bound.
static func apply_to(root: Node) -> int:
	var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	var bound := 0
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src == null:
				continue
			var m := get_material(src.resource_name)
			if m:
				mi.set_surface_override_material(i, m)
				bound += 1
	return bound
