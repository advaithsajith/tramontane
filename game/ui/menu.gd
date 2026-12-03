extends CanvasLayer
## Main menu, pause menu, settings and the knight editor. Built in code.
## Pages: "main", "pause", "settings", "creator"; "" means the game is playing.

const TITLE := "TRAMONTANE"
const INK := Color(0.93, 0.88, 0.76)
const GOLD := Color(0.86, 0.68, 0.3)
const PANEL := Color(0.07, 0.055, 0.045, 0.9)

## Open on the main menu when added. The scene turns this off for scripted runs.
var auto_open := true
## Set before reloading the scene for a new story, so it opens straight into play.
static var skip_once := false
var _journal_box: VBoxContainer
var page := ""

var _pages: Dictionary = {}
var _previous := "main"
var _dim: ColorRect
var _orbit := 0.0


func _ready() -> void:
	name = "Menu"
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"menu")
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.35)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_pages["main"] = _build_main()
	_pages["pause"] = _build_pause()
	_pages["settings"] = _build_settings()
	_pages["creator"] = _build_creator()
	_pages["journal"] = _build_journal()
	_pages["controls"] = _build_controls()
	for p in _pages.values():
		add_child(p)
	if not InputMap.has_action(&"journal"):
		InputMap.add_action(&"journal")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_J
		InputMap.action_add_event(&"journal", key)
	if skip_once:
		skip_once = false
		show_page("")
	elif auto_open:
		show_page("main")
	else:
		show_page("")


func _exit_tree() -> void:
	if get_tree():
		get_tree().paused = false


# --- navigation ---

func show_page(p: String) -> void:
	if p != "" and OS.get_cmdline_user_args().has("--trace-menu"):
		print("MENUTRACE open ", p, " by ", get_stack())
	if p != "" and not _pages.has(p):
		return
	if p == "journal":
		_fill_journal()
	if p in ["settings", "creator", "journal", "controls"] and page in ["main", "pause"]:
		_previous = page
	page = p
	for key in _pages:
		_pages[key].visible = key == p
	_dim.visible = p != "" and p != "creator"
	# The game's HUD stays hidden behind any menu (it does not update while paused).
	var hud := get_tree().get_first_node_in_group(&"hud")
	if hud:
		hud.visible = p == ""
	get_tree().paused = p != ""
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p != "" else Input.MOUSE_MODE_CAPTURED
	if p == "creator":
		_orbit = 0.0


func back() -> void:
	if page == "journal" and _previous == "":
		play()
	elif page in ["settings", "creator", "journal"]:
		Profile.save()
		show_page(_previous)
	elif page == "pause":
		play()


func play() -> void:
	show_page("")


func toggle_pause() -> void:
	if page == "":
		show_page("pause")
	elif page == "pause":
		play()
	elif page != "main":
		back()


func start_arena() -> void:
	play()
	var arena := get_tree().get_first_node_in_group(&"arena")
	if arena:
		arena.start()


func _unhandled_input(event: InputEvent) -> void:
	if OS.get_cmdline_user_args().has("--trace-menu") and event.is_action_pressed(&"ui_cancel"):
		print("MENUTRACE ui_cancel from ", event)
	if event.is_action_pressed(&"ui_cancel"):
		toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"journal"):
		if page == "":
			_previous = ""
			show_page("journal")
		elif page == "journal":
			back()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if page != "creator":
		return
	# The world is paused; turn the camera slowly round the knight by hand.
	var player := get_tree().get_first_node_in_group(&"player")
	if player == null or not player.has_method("set_view"):
		return
	_orbit += delta * 0.35
	if player.view != "third":
		player.set_view("third")
	player.set_look(player.body_yaw + PI + sin(_orbit) * 0.6, -0.05)
	if player.get("_rig") != null:
		# Close in on the knight and set him to the right of the panel.
		player._rig.arm.spring_length = 2.3
		player._rig.pivot_height = 1.2
		player._rig.shoulder_offset = -0.75
		player._rig.tick(delta, player._head_offset(), false, 0.0)


# --- pages ---

func _column(title: String, wide := 420.0) -> Array:
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = PANEL
	box.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.55)
	box.set_border_width_all(1)
	box.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", box)
	panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 70
	panel.offset_right = 70 + wide
	panel.offset_top = 28
	panel.offset_bottom = -28
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	panel.add_child(v)
	var head := Label.new()
	head.text = title
	head.add_theme_font_size_override("font_size", 40 if title == TITLE else 28)
	head.add_theme_color_override("font_color", GOLD)
	v.add_child(head)
	var rule := ColorRect.new()
	rule.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.5)
	rule.custom_minimum_size = Vector2(0, 1)
	v.add_child(rule)
	return [panel, v]


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 40)
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", GOLD)
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(1, 1, 1, 0.04)
	flat.set_content_margin_all(10)
	var hover := flat.duplicate()
	hover.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.16)
	b.add_theme_stylebox_override("normal", flat)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _caption(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color(INK.r, INK.g, INK.b, 0.75))
	parent.add_child(l)
	return l


func _slider(parent: Control, text: String, key: String, step: float) -> HSlider:
	_caption(parent, text)
	var s := HSlider.new()
	s.min_value = Profile.RANGES[key][0]
	s.max_value = Profile.RANGES[key][1]
	s.step = step
	s.value = Profile.get_value(key)
	s.custom_minimum_size = Vector2(0, 24)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(func(v: float) -> void: Profile.set_value(key, v))
	parent.add_child(s)
	return s


## Heraldic names with the plain colour beside them.
const PLAIN := {"gules": "red", "azure": "blue", "vert": "green", "sable": "black", "purpure": "purple",
	"tenne": "orange", "murrey": "mulberry", "argent": "white", "or": "gold", "bright": "polished",
	"oiled": "oiled", "blackened": "blackened", "russet": "rust-brown"}


func _swatch_caption(text: String, id: String) -> String:
	var plain: String = PLAIN.get(id, "")
	return "%s:  %s" % [text, String(id).capitalize() + ("  (%s)" % plain if plain != "" and plain != id else "")]


func _swatches(parent: Control, text: String, key: String, colours: Dictionary) -> void:
	var cap := _caption(parent, _swatch_caption(text, String(Profile.get_value(key))))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	for id in colours:
		var b := Button.new()
		b.custom_minimum_size = Vector2(60, 30)
		b.tooltip_text = String(id).capitalize()
		var sb := StyleBoxFlat.new()
		sb.bg_color = colours[id]
		sb.border_color = Color(0, 0, 0, 0.6)
		sb.set_border_width_all(2)
		var on := sb.duplicate()
		on.border_color = GOLD
		on.set_border_width_all(3)
		b.set_meta(&"plain", sb)
		b.set_meta(&"on", on)
		b.add_theme_stylebox_override("normal", on if Profile.get_value(key) == id else sb)
		b.add_theme_stylebox_override("hover", on)
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("focus", on)
		b.pressed.connect(func() -> void:
			Profile.set_value(key, id)
			cap.text = _swatch_caption(text, String(id))
			# The chosen swatch keeps its gold border.
			for other in grid.get_children():
				other.add_theme_stylebox_override("normal", other.get_meta(&"on") if other == b else other.get_meta(&"plain")))
		grid.add_child(b)


func _build_main() -> Control:
	var made := _column(TITLE)
	var v: VBoxContainer = made[1]
	_caption(v, "A knight in exile on the salt coast")
	_button(v, "Continue", play)
	_button(v, "New story", new_story)
	_button(v, "Battle arena", start_arena)
	_button(v, "Your knight", func() -> void: show_page("creator"))
	_button(v, "Settings", func() -> void: show_page("settings"))
	_button(v, "Quit", func() -> void: get_tree().quit())
	return made[0]


## Starts the story again from the arrival, keeping the knight's look and settings.
func new_story() -> void:
	Story.new_game()
	skip_once = true
	get_tree().paused = false
	get_tree().reload_current_scene()


func _build_journal() -> Control:
	var made := _column("Journal", 520.0)
	var v: VBoxContainer = made[1]
	_journal_box = VBoxContainer.new()
	_journal_box.add_theme_constant_override("separation", 14)
	v.add_child(_journal_box)
	_button(v, "Back", back)
	return made[0]


func _fill_journal() -> void:
	for c in _journal_box.get_children():
		c.queue_free()
	var lines: Array = Story.journal()
	if lines.is_empty():
		_caption(_journal_box, "Nothing yet.")
	for q in lines:
		var title := Label.new()
		title.text = ("Done:  " if q.done else ("" if q.main else "Side:  ")) + String(q.title)
		title.add_theme_font_size_override("font_size", 20)
		title.add_theme_color_override("font_color", Color(INK.r, INK.g, INK.b, 0.5) if q.done else GOLD)
		_journal_box.add_child(title)
		var text := Label.new()
		text.text = String(q.text)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size = Vector2(460, 0)
		text.add_theme_font_size_override("font_size", 16)
		text.add_theme_color_override("font_color", Color(INK.r, INK.g, INK.b, 0.55 if q.done else 0.9))
		_journal_box.add_child(text)
	_caption(_journal_box, "%d sous%s" % [Story.coins, ("    Bounty %d" % Story.bounty) if Story.bounty > 0 else ""])


func _build_pause() -> Control:
	var made := _column("Paused")
	var v: VBoxContainer = made[1]
	_button(v, "Resume", play)
	_button(v, "Battle arena", start_arena)
	_button(v, "Your knight", func() -> void: show_page("creator"))
	_button(v, "Controls", func() -> void: show_page("controls"))
	_button(v, "Settings", func() -> void: show_page("settings"))
	_button(v, "Main menu", func() -> void: show_page("main"))
	_button(v, "Quit", func() -> void: get_tree().quit())
	return made[0]


func _build_settings() -> Control:
	var made := _column("Settings")
	var v: VBoxContainer = made[1]
	_caption(v, "Graphics quality")
	var quality := OptionButton.new()
	for i in Profile.PRESETS.size():
		quality.add_item(String(Profile.PRESETS[i]).capitalize(), i)
	quality.selected = Profile.PRESETS.find(Profile.get_value("preset"))
	quality.item_selected.connect(func(i: int) -> void: Profile.set_value("preset", Profile.PRESETS[i]))
	v.add_child(quality)
	_slider(v, "Mouse sensitivity", "mouse_sensitivity", 0.0001)
	_slider(v, "Field of view", "fov", 1.0)
	var full := CheckButton.new()
	full.text = "Fullscreen"
	full.button_pressed = Profile.get_value("fullscreen")
	full.add_theme_color_override("font_color", INK)
	full.toggled.connect(func(on: bool) -> void:
		Profile.set_value("fullscreen", on)
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED))
	v.add_child(full)
	_button(v, "Back", back)
	return made[0]


## Every key, grouped by what you are doing.
const CONTROLS := [
	["Moving", [["W A S D", "walk"], ["Shift", "sprint"], ["Ctrl", "crouch"], ["Space", "jump"],
		["V", "first or third person"], ["E", "talk, take, mount or get down"]]],
	["Fighting", [["Left mouse", "strike (the side you move the mouse to)"], ["Hold left mouse", "heavy blow"],
		["Right mouse", "guard; in your own wind-up, feint"], ["F", "kick"], ["Q or Alt", "dodge"],
		["Tab or middle mouse", "lock on"], ["Killing blow", "heavy blows, ripostes and fury end in a finisher"],
		["H", "sheathe your weapon and fight with fists (H again draws it)"],
		["E on a weapon", "take it up: a dropped sword, a plank off the floor"],
		["Kick a staggered foe", "can knock the weapon from his hand"],
		["X", "grab a staggered, unarmed or turned-away foe"],
		["T", "take your helmet off and go into a fury"],
		["E on a fallen knight", "take his helmet"],
		["Ponç the armourer (ward)", "buy weapons, armour and helmets"],
		["Head blows", "batter a helmet until it shatters"],
		["Holding him: left mouse", "clinch knees (up to three)"],
		["Holding him: X again", "throw him to the ground"],
		["Turn with your swing", "accel: it lands sooner (against it: drag, to beat a parry)"],
		["Crouch and cut", "go for the legs: he limps"], ["Overhead", "goes for the head: it rings his helm"],
		["On plate or mail", "cuts can glance off; thrust, crush or swing heavy"]]],
	["Daring", [["Sprint, then Ctrl", "shield slide; A and D steer"], ["Space in the air", "kick off your shield: a second jump"], ["Space again", "open the glider; Space closes it"],
		["R", "throw your shield at a foe; it comes back"]]],
	["Thieving", [["Crouch behind, hold E", "pick a purse"], ["Hold E at a door", "pick the lock"],
		["Right mouse, then E", "hold up a merchant"], ["Talk to townsfolk", "give alms; they stop reporting you"],
		["Red diamonds", "wanted: break line of sight to lose them"]]],
	["Other", [["J", "journal"], ["G", "battle arena"], ["Esc", "menu"]]],
]


func _build_controls() -> Control:
	var made := _column("Controls", 640.0)
	var v: VBoxContainer = made[1]
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	for group in CONTROLS:
		var head := Label.new()
		head.text = group[0]
		head.add_theme_font_size_override("font_size", 20)
		head.add_theme_color_override("font_color", GOLD)
		list.add_child(head)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 18)
		list.add_child(grid)
		for row in group[1]:
			var k := Label.new()
			k.text = row[0]
			k.custom_minimum_size = Vector2(210, 0)
			k.add_theme_font_size_override("font_size", 16)
			k.add_theme_color_override("font_color", INK)
			grid.add_child(k)
			var d := Label.new()
			d.text = row[1]
			d.add_theme_font_size_override("font_size", 16)
			d.add_theme_color_override("font_color", Color(INK.r, INK.g, INK.b, 0.72))
			grid.add_child(d)
	_button(v, "Back", back)
	return made[0]


func _build_creator() -> Control:
	var made := _column("Your knight", 400.0)
	var v: VBoxContainer = made[1]
	_caption(v, "Name")
	var name_edit := LineEdit.new()
	name_edit.text = Profile.get_value("name")
	name_edit.max_length = 24
	name_edit.text_changed.connect(func(text: String) -> void: Profile.set_value("name", text))
	v.add_child(name_edit)
	_swatches(v, "Surcoat and shield", "surcoat", Profile.TINCTURES)
	_swatches(v, "Charge", "charge", Profile.CHARGES)
	_swatches(v, "Helm and mail", "steel", Profile.STEELS)
	_slider(v, "Height", "height", 0.01)
	_slider(v, "Build", "bulk", 0.01)
	_button(v, "Done", back)
	return made[0]
