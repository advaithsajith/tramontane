extends CanvasLayer
## Heads-up display: health and stamina bars, the arena wave, short messages.

var _health: ProgressBar
var _stamina: ProgressBar
var _wave: Label
var _message: Label
var _message_left := 0.0
var _purse: Label
## The hue and cry: five diamonds under the purse, lit for the wanted level.
var _stars: Array = []
var _loot: Label
var _marker: Label
## First-person aim marker: a dot with four ticks; the lit one is your next blow.
var _aim: Control
var _threat_ticks: Dictionary = {}
var _dodge: Label
var _flourish: Label
var _edges: Dictionary = {}
var _ticks: Dictionary = {}
var _boss_name: Label
var _boss_bar: ProgressBar
var _rage: ProgressBar
var _bars: Control
var _objective: Label
var _prompt: Label
var _pick: ProgressBar


func _ready() -> void:
	name = "Hud"
	add_to_group(&"hud")
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var bars := VBoxContainer.new()
	_bars = bars
	bars.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bars.position = Vector2(36, -86)
	bars.add_theme_constant_override("separation", 6)
	root.add_child(bars)
	_health = _bar(Color(0.62, 0.1, 0.08), 320)
	_stamina = _bar(Color(0.78, 0.66, 0.3), 260)
	_rage = _bar(Color(0.45, 0.02, 0.02), 220)
	bars.add_child(_health)
	bars.add_child(_stamina)
	bars.add_child(_rage)

	_wave = _label(26)
	_wave.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_wave.position = Vector2(-200, 26)
	_wave.custom_minimum_size = Vector2(400, 0)
	root.add_child(_wave)

	_message = _label(22)
	_message.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_message.position = Vector2(-400, -150)
	_message.custom_minimum_size = Vector2(800, 0)
	root.add_child(_message)

	_aim = Control.new()
	_aim.set_anchors_preset(Control.PRESET_CENTER)
	_aim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_aim)
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.7)
	dot.size = Vector2(4, 4)
	dot.position = Vector2(-2, -2)
	_aim.add_child(dot)
	for spec in [["left", Vector2(-26, -1), Vector2(10, 3)], ["right", Vector2(16, -1), Vector2(10, 3)],
			["overhead", Vector2(-1, -26), Vector2(3, 10)], ["thrust", Vector2(-1, 16), Vector2(3, 10)]]:
		var tick := ColorRect.new()
		tick.position = spec[1]
		tick.size = spec[2]
		tick.color = Color(1, 1, 1, 0.25)
		_aim.add_child(tick)
		_ticks[spec[0]] = tick

	_marker = _label(20)
	_marker.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_marker.position = Vector2(-150, 18)
	_marker.custom_minimum_size = Vector2(300, 0)
	root.add_child(_marker)

	# Incoming blows: big red marks round the centre on the side to guard.
	for spec in [["left", Vector2(-70, -9), Vector2(26, 18)], ["right", Vector2(44, -9), Vector2(26, 18)],
			["overhead", Vector2(-13, -70), Vector2(26, 18)], ["thrust", Vector2(-13, 52), Vector2(26, 18)]]:
		var tick := ColorRect.new()
		tick.position = spec[1]
		tick.size = spec[2]
		tick.color = Color(0.95, 0.12, 0.08, 0.85)
		tick.visible = false
		_aim.add_child(tick)
		_threat_ticks[spec[0]] = tick
	_dodge = _label(24)
	_dodge.text = "DODGE"
	_dodge.add_theme_color_override("font_color", Color(1.0, 0.25, 0.15))
	_dodge.position = Vector2(-60, 80)
	_dodge.custom_minimum_size = Vector2(120, 0)
	_dodge.visible = false
	_aim.add_child(_dodge)
	_flourish = _label(30)
	_flourish.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35))
	_flourish.position = Vector2(-150, -130)
	_flourish.custom_minimum_size = Vector2(300, 0)
	_aim.add_child(_flourish)
	# Red flashes at the screen's edges on the side a blow landed from.
	for side in ["left", "right", "top", "bottom"]:
		var e := ColorRect.new()
		e.color = Color(0.7, 0.0, 0.0, 0.0)
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		match side:
			"left":
				e.set_anchors_preset(Control.PRESET_LEFT_WIDE)
				e.offset_right = 60
			"right":
				e.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
				e.offset_left = -60
			"top":
				e.set_anchors_preset(Control.PRESET_TOP_WIDE)
				e.offset_bottom = 50
			"bottom":
				e.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
				e.offset_top = -50
		root.add_child(e)
		_edges[side] = e

	# A boss's name and health across the bottom middle.
	_boss_name = _label(22)
	_boss_name.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_name.position = Vector2(-300, 64)
	_boss_name.custom_minimum_size = Vector2(600, 0)
	root.add_child(_boss_name)
	_boss_bar = _bar(Color(0.55, 0.06, 0.05), 600)
	_boss_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_bar.position = Vector2(-300, 98)
	root.add_child(_boss_bar)

	# Purse and bounty, top right; what to do next, top left; what E does, centre.
	_purse = _label(20)
	_purse.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_purse.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_purse.position = Vector2(-330, 22)
	_purse.custom_minimum_size = Vector2(300, 0)
	root.add_child(_purse)
	for i in 5:
		var s := ColorRect.new()
		s.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		s.size = Vector2(14, 14)
		s.pivot_offset = Vector2(7, 7)
		s.rotation = PI / 4.0
		s.position = Vector2(-128 + i * 22, 60)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(s)
		_stars.append(s)
	_loot = _label(16)
	_loot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_loot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_loot.position = Vector2(-330, 84)
	_loot.custom_minimum_size = Vector2(300, 0)
	root.add_child(_loot)
	_objective = _label(17)
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective.position = Vector2(32, 24)
	_objective.custom_minimum_size = Vector2(430, 0)
	root.add_child(_objective)
	_prompt = _label(20)
	_prompt.set_anchors_preset(Control.PRESET_CENTER)
	_prompt.position = Vector2(-300, 70)
	_prompt.custom_minimum_size = Vector2(600, 0)
	root.add_child(_prompt)
	_pick = _bar(Color(0.86, 0.68, 0.3), 180)
	_pick.set_anchors_preset(Control.PRESET_CENTER)
	_pick.position = Vector2(-90, 104)
	root.add_child(_pick)

	var arena := get_tree().get_first_node_in_group(&"arena")
	if arena:
		arena.wave_started.connect(func(n: int) -> void: say("Wave %d" % n, 2.5))
		arena.finished.connect(func(cleared: int) -> void:
			say("You fell after %d wave%s.  Press G to fight again." % [cleared, "" if cleared == 1 else "s"], 60.0))
		say("Left mouse: strike   Right mouse: guard   Q: dodge   Esc: menu and all controls", 10.0)


func say(text: String, seconds: float) -> void:
	_message.text = text
	_message_left = seconds


func _bar(colour: Color, width: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(width, 12)
	bar.show_percentage = false
	bar.max_value = 1.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = colour
	fill.set_corner_radius_all(2)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05, 0.04, 0.03, 0.7)
	back.border_color = Color(0.78, 0.7, 0.52, 0.8)
	back.set_border_width_all(1)
	back.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	return bar


func _label(size: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.95, 0.9, 0.78))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	return l


func _process(delta: float) -> void:
	_tips(delta)
	var player := get_tree().get_first_node_in_group(&"player")
	var menu := get_tree().get_first_node_in_group(&"menu")
	visible = menu == null or menu.page == ""
	var me: Node = player.get_node_or_null("Combat") if player else null
	for c in ([me] if me else []):
		if c:
			_health.value = c.fighter.health / c.fighter.max_health
			_stamina.value = c.fighter.stamina / c.fighter.max_stamina
			_rage.value = c.fighter.rage / 100.0
			# Full fury pulses.
			var pulse: bool = c.fighter.rage >= 100.0 and int(Time.get_ticks_msec() / 250) % 2 == 0
			_rage.modulate = Color(1.6, 1.0, 1.0) if pulse else Color.WHITE
	var arena := get_tree().get_first_node_in_group(&"arena")
	_wave.text = ("Wave %d   Foes %d" % [arena.wave, arena.enemies_alive()]) if arena and arena.running else ""
	var story := get_node_or_null("/root/Story")
	if story:
		_purse.text = "%d sous" % story.coins + ("    Bounty %d" % story.bounty if story.bounty > 0 else "")
		_purse.add_theme_color_override("font_color", Color(0.95, 0.45, 0.35) if story.bounty > 0 else Color(0.95, 0.9, 0.78))
		var outlaw := get_tree().get_first_node_in_group(&"outlaw")
		var heat: int = story.heat
		# Unseen, the lit diamonds blink: they are losing you.
		var cooling: bool = outlaw != null and heat > 0 and outlaw.unseen > 0.5
		var blink: bool = cooling and int(Time.get_ticks_msec() / 300) % 2 == 0
		for i in _stars.size():
			_stars[i].visible = heat > 0
			var lit: bool = i < heat and not blink
			_stars[i].color = Color(0.95, 0.2, 0.12, 0.95) if lit else Color(1, 1, 1, 0.18)
		var bits: Array = []
		if story.goods > 0:
			bits.append("Loot %d" % story.goods)
		if story.picks < 3 or story.goods > 0:
			bits.append("Picks %d" % story.picks)
		_loot.text = "    ".join(bits)
		var goal: String = story.objective()
		_objective.text = ("  " + goal) if goal != "" and not (arena and arena.running) else ""
	_marker.text = ""
	if story and player and player.get("camera") and not (arena and arena.running):
		var m: Array = story.marker()
		if not m.is_empty():
			var to := Vector2(float(m[0]) - player.global_position.x, float(m[1]) - player.global_position.z)
			var d := to.length()
			if d > 4.0:
				# Bearing relative to where the camera looks: 0 is straight ahead.
				var look: Vector3 = -player.camera.global_transform.basis.z
				var rel := wrapf(atan2(to.x, -to.y) - atan2(look.x, -look.z), -PI, PI)
				var arrows := ["\u2191", "\u2197", "\u2192", "\u2198", "\u2193", "\u2199", "\u2190", "\u2196"]
				var i := int(round(rel / (PI / 4.0))) % 8
				_marker.text = "%s   %d m" % [arrows[(i + 8) % 8], int(d)]
	var pcombat: Node = player.get_node_or_null("Combat") if player else null
	var in_fight: bool = pcombat != null and (player.get("view") == "first" or pcombat.threat_direction != "" or pcombat.fighter.state != "idle")
	_aim.visible = pcombat != null and in_fight
	if _aim.visible:
		var faint := 0.25 if player.get("view") == "first" else 0.12
		for k in _ticks:
			var lit: bool = k == pcombat.aim_direction
			_ticks[k].color = Color(0.95, 0.75, 0.35, 0.9) if lit else Color(1, 1, 1, faint)
		for k in _threat_ticks:
			var on: bool = k == pcombat.threat_direction
			_threat_ticks[k].visible = on
			if on and pcombat.threat_unblockable:
				_threat_ticks[k].color = Color(1.0, 0.1, 0.05, 0.6 + 0.4 * float(int(Time.get_ticks_msec() / 120) % 2))
			elif on:
				_threat_ticks[k].color = Color(0.95, 0.12, 0.08, 0.85)
		_dodge.visible = pcombat.threat_unblockable and pcombat.threat_direction != ""
	if pcombat:
		var now := Time.get_ticks_msec() / 1000.0
		var since: float = now - pcombat.flourish_time
		_flourish.text = pcombat.flourish if since < 0.9 else ""
		_flourish.modulate.a = clampf(1.0 - since / 0.9, 0.0, 1.0)
		# The edge toward the blow that just landed flashes red.
		var hit_age: float = now - pcombat.last_hit_time
		var flash := clampf(1.0 - hit_age / 0.6, 0.0, 1.0) * 0.55
		var from: Vector3 = pcombat.last_hit_from
		var look: Vector3 = -player.camera.global_transform.basis.z if player.get("camera") else Vector3.FORWARD
		var side_a := wrapf(atan2(from.x, -from.z) - atan2(look.x, -look.z), -PI, PI)
		var which := "top"
		if absf(side_a) > PI * 0.75:
			which = "bottom"
		elif side_a > PI * 0.25:
			which = "right"
		elif side_a < -PI * 0.25:
			which = "left"
		for k in _edges:
			_edges[k].color.a = flash if k == which else 0.0
	var boss := get_tree().get_first_node_in_group(&"boss")
	var boss_on: bool = boss != null and boss.combat != null and boss.combat.fighter.is_alive() \
		and player != null and boss.global_position.distance_to(player.global_position) < 30.0
	_boss_name.visible = boss_on
	_boss_bar.visible = boss_on
	if boss_on:
		_boss_name.text = boss.display_name
		_boss_bar.value = boss.combat.fighter.health / boss.combat.fighter.max_health
	var ui := get_tree().get_first_node_in_group(&"dialogue_ui")
	var talking: bool = ui != null and ui.is_open()
	var hands: Node = null
	if player:
		hands = player.get_node_or_null("Interactor")
	_prompt.text = hands.label() if hands and not talking else ""
	# The conversation panel takes the bottom of the screen.
	_bars.visible = not talking
	_message.visible = not talking
	_pick.visible = hands != null and hands.progress > 0.0
	if _pick.visible:
		_pick.value = hands.progress
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			_message.text = ""


# --- first-time tips: each shown once per story, when it first matters ---

var _tip_clock := 0.0
var _sprint_for := 0.0


func _tips(delta: float) -> void:
	_tip_clock += delta
	if _tip_clock < 0.5:
		return
	var dt := _tip_clock
	_tip_clock = 0.0
	var story := get_node_or_null("/root/Story")
	var player := get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	if story == null or player == null or _message_left > 0.0:
		return
	_sprint_for = _sprint_for + dt if player.get("is_sprinting") else 0.0
	var pc: Node = player.get_node_or_null("Combat")
	var near_merchant := false
	for n in get_tree().get_nodes_in_group(&"npcs"):
		if n.get("merchant") and n.global_position.distance_to(player.global_position) < 7.0:
			near_merchant = true
			break
	var tips := [
		["tip_heat", story.heat > 0, "Wanted! Break line of sight and get clear of where they saw you. Crouch in long grass or the dark to slip away."],
		["tip_glide", not player.is_on_floor() and player.velocity.y < -4.0 and player.get("riding") == null, "In the air: Space kicks off your shield for a second jump. Space again opens the glider."],
		["tip_slide", _sprint_for > 2.0, "Sprinting: press Ctrl to drop onto your shield and slide. Faster downhill."],
		["tip_throw", pc != null and pc.fighter.state != "idle", "R throws your shield at a foe. It flies back to you."],
		["tip_holdup", near_merchant, "A merchant. Hold right mouse to raise your sword, then E: \"Your purse or your life.\""],
		["tip_goods", story.goods > 0, "Stolen goods are worth nothing until a fence buys them. Mirelle, in the village, asks no questions."],
	]
	for tip in tips:
		if tip[1] and not story.has_flag(tip[0]):
			story.set_flag(tip[0])
			say(tip[2], 7.0)
			return
