extends Node
## The player's knight (name, colours, build) and settings, saved to disk and
## applied to the knight model and the game whenever they change.

signal changed(key: String)

## Heraldic tinctures for the surcoat and shield.
const TINCTURES := {
	"gules": Color(0.62, 0.08, 0.07), "azure": Color(0.1, 0.2, 0.55), "vert": Color(0.1, 0.36, 0.14),
	"sable": Color(0.06, 0.06, 0.07), "purpure": Color(0.36, 0.12, 0.42), "tenne": Color(0.66, 0.34, 0.08),
	"murrey": Color(0.42, 0.08, 0.2), "argent": Color(0.82, 0.82, 0.8), "or": Color(0.85, 0.62, 0.12),
	"undyed": Color(0.6, 0.53, 0.4),
}
## Colours for the charge painted on chest and shield.
const CHARGES := {
	"argent": Color(0.92, 0.92, 0.9), "or": Color(0.9, 0.68, 0.14), "sable": Color(0.05, 0.05, 0.06),
	"gules": Color(0.66, 0.08, 0.07), "azure": Color(0.12, 0.22, 0.6),
}
## Finish of helm and mail.
const STEELS := {
	"bright": Color(1.0, 1.0, 1.0), "oiled": Color(0.66, 0.67, 0.7), "blackened": Color(0.32, 0.32, 0.35),
	"russet": Color(0.72, 0.5, 0.38),
}
const PRESETS := ["low", "medium", "high"]

const DEFAULTS := {
	"name": "Aymar", "surcoat": "gules", "charge": "argent", "steel": "oiled",
	"height": 1.0, "bulk": 1.0,
	"preset": "medium", "mouse_sensitivity": 0.0025, "fov": 75.0, "fullscreen": true, "view": "third",
}
## key -> [min, max] for numbers.
const RANGES := {"height": [0.94, 1.08], "bulk": [0.94, 1.12], "mouse_sensitivity": [0.0008, 0.006], "fov": [60.0, 100.0]}
const CHOICES := {"surcoat": TINCTURES, "charge": CHARGES, "steel": STEELS}

const GREY_CLOTH := "res://assets/characters/custom/cloth_grey.jpg"
const CHARGE_MASK := "res://assets/characters/custom/charge_mask.png"

var path := "user://profile.json"
var _data: Dictionary = DEFAULTS.duplicate()
var _flat: Dictionary = {}  # colour -> small solid texture


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_file()
	apply_settings()


func get_value(key: String):
	return _data.get(key, DEFAULTS.get(key))


func set_value(key: String, value) -> bool:
	if not DEFAULTS.has(key):
		return false
	if CHOICES.has(key):
		if not CHOICES[key].has(value):
			return false
	elif key == "preset":
		if value not in PRESETS:
			return false
	elif key == "view":
		if value not in ["first", "third"]:
			return false
	elif RANGES.has(key):
		value = clampf(float(value), RANGES[key][0], RANGES[key][1])
	elif key == "name":
		value = str(value).strip_edges().left(24).strip_edges()
		if value == "":
			value = DEFAULTS.name
	elif key == "fullscreen":
		value = bool(value)
	_data[key] = value
	changed.emit(key)
	_apply_everywhere()
	return true


func reset() -> void:
	_data = DEFAULTS.duplicate()
	changed.emit("")
	_apply_everywhere()


func save() -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(_data, "  "))
	return true


func load_file() -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return false
	_data = DEFAULTS.duplicate()
	for key in parsed:
		set_value(key, parsed[key])  # every value passes the same checks as a live edit
	return true


## Graphics preset and window mode.
func apply_settings() -> void:
	Graphics.apply_preset(get_value("preset"))
	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().has("--windowed") \
			and OS.get_cmdline_user_args().is_empty():
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if get_value("fullscreen") else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want:
			DisplayServer.window_set_mode(want)


func _apply_everywhere() -> void:
	if not is_inside_tree():
		return
	for player in get_tree().get_nodes_in_group(&"player"):
		apply_to_player(player)
	if Graphics.current_preset != get_value("preset"):
		Graphics.apply_preset(get_value("preset"))


## Colours, build and control settings onto a player.
func apply_to_player(player: Node) -> void:
	var model: Node3D = player.get_node_or_null("Model")
	if model:
		var bulk: float = get_value("bulk")
		model.scale = Vector3(bulk, get_value("height"), bulk)
		paint(model, TINCTURES[get_value("surcoat")], CHARGES[get_value("charge")], STEELS[get_value("steel")])
	player.mouse_sensitivity = get_value("mouse_sensitivity")
	if player.get("camera") != null and player.camera:
		player.camera.fov = get_value("fov")


## Recolours a knight model: cloth by tincture with the charge through its
## mask, metal by finish. Used for the player and for enemy factions.
func paint(root: Node, cloth: Color, charge: Color, steel: Color) -> void:
	if not _flat.has(charge):
		var img := Image.create(4, 4, false, Image.FORMAT_RGB8)
		img.fill(charge)
		_flat[charge] = ImageTexture.create_from_image(img)
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i)
			if not (base is BaseMaterial3D):
				continue
			var kind := base.resource_name
			if kind.contains("cloth"):
				var m: BaseMaterial3D = base.duplicate()
				if ResourceLoader.exists(GREY_CLOTH) and ResourceLoader.exists(CHARGE_MASK):
					m.albedo_texture = load(GREY_CLOTH)
					m.detail_enabled = true
					m.detail_mask = load(CHARGE_MASK)
					# The detail layer replaces the tinted cloth where the mask is white.
					m.detail_albedo = _flat[charge]
					m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MIX
					m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
				m.albedo_color = cloth
				mi.set_surface_override_material(i, m)
			elif kind.contains("metal"):
				var m2: BaseMaterial3D = base.duplicate()
				m2.albedo_color = steel
				mi.set_surface_override_material(i, m2)
