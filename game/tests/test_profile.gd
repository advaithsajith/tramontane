extends RefCounted
## The player's saved knight and settings, and the menus that edit them.


func run(t) -> void:
	var profile = t.root.get_node_or_null("Profile")
	t.check(profile != null, "Profile autoload exists")
	if profile == null:
		return
	var real_path: String = profile.path
	profile.path = "user://test_profile.json"
	profile.reset()

	# --- data ---
	t.check(profile.get_value("name") == "Aymar", "the knight has a default name")
	t.check(profile.TINCTURES.size() >= 8, "at least eight surcoat colours")
	t.check(profile.set_value("surcoat", "azure"), "a known colour is accepted")
	t.check(not profile.set_value("surcoat", "pink-with-dots"), "an unknown colour is refused")
	t.check(not profile.set_value("no_such_key", 1), "an unknown key is refused")
	profile.set_value("height", 9.0)
	t.near(profile.get_value("height"), 1.08, 0.0001, "height is clamped to its range")
	profile.set_value("name", "   Guilhem de Saint-Roch the Extremely Long-Named   ")
	t.check(profile.get_value("name") == "Guilhem de Saint-Roch th", "names are trimmed to 24 characters")
	profile.set_value("charge", "or")
	profile.set_value("steel", "blackened")
	profile.set_value("height", 1.05)
	profile.set_value("mouse_sensitivity", 0.004)
	t.check(profile.save(), "the profile saves")
	profile.reset()
	t.check(profile.get_value("surcoat") == "gules", "reset restores defaults")
	t.check(profile.load_file(), "the profile loads")
	t.check(profile.get_value("surcoat") == "azure" and profile.get_value("charge") == "or"
		and profile.get_value("steel") == "blackened", "colours survive a save and load")
	t.near(profile.get_value("height"), 1.05, 0.0001, "build survives a save and load")

	# --- applied to the knight ---
	var player: CharacterBody3D = (load("res://player/player.tscn") as PackedScene).instantiate()
	player.capture_mouse = false
	t.root.add_child(player)
	await t.process_frame
	var surcoat: MeshInstance3D = player.find_children("surcoat", "MeshInstance3D", true, false)[0]
	var mat: Material = surcoat.get_active_material(0)
	t.check(mat is BaseMaterial3D and mat.albedo_color.is_equal_approx(profile.TINCTURES["azure"]),
		"the surcoat takes the chosen colour")
	t.check(mat is BaseMaterial3D and mat.detail_enabled and mat.detail_mask != null, "the charge is drawn through its mask")
	t.near(player.get_node("Model").scale.y, 1.05, 0.0001, "the knight's height follows the profile")
	t.near(player.mouse_sensitivity, 0.004, 0.00001, "mouse sensitivity follows the profile")
	profile.set_value("surcoat", "vert")
	await t.process_frame
	t.check(surcoat.get_active_material(0).albedo_color.is_equal_approx(profile.TINCTURES["vert"]),
		"changing the colour updates the knight at once")

	# --- menus ---
	var Menu = load("res://ui/menu.gd")
	var menu: CanvasLayer = Menu.new()
	t.root.add_child(menu)
	await t.process_frame
	t.check(menu.page == "main" and t.paused, "the game opens paused on the main menu")
	menu.show_page("creator")
	t.check(menu.page == "creator", "the knight editor opens")
	menu.show_page("settings")
	t.check(menu.page == "settings", "settings open")
	menu.back()
	menu.show_page("journal")
	t.check(menu.page == "journal" and menu._journal_box.get_child_count() > 0, "the journal opens and lists the story")
	menu.back()
	t.check(menu.page == "main", "back returns to the main menu")
	menu.play()
	t.check(menu.page == "" and not t.paused, "play closes the menu and unpauses")
	menu.toggle_pause()
	t.check(menu.page == "pause" and t.paused, "escape pauses in play")
	menu.toggle_pause()
	t.check(menu.page == "" and not t.paused, "escape again resumes")
	menu.queue_free()
	t.paused = false
	player.queue_free()
	profile.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_profile.json"))
	profile.path = real_path
	profile.load_file()
	await t.process_frame
