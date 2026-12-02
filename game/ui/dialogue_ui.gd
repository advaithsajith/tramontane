extends CanvasLayer
## The conversation panel: who is speaking, what they say, and numbered replies.
## Click a reply or press its number.

const Dialogue := preload("res://story/dialogue.gd")
const INK := Color(0.93, 0.88, 0.76)
const GOLD := Color(0.86, 0.68, 0.3)

var npc: Node = null
var talk: Dialogue = null

var _panel: PanelContainer
var _speaker: Label
var _text: Label
var _choices: VBoxContainer


func _ready() -> void:
	name = "DialogueUi"
	layer = 5
	add_to_group(&"dialogue_ui")
	_panel = PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.05, 0.04, 0.9)
	box.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.5)
	box.set_border_width_all(1)
	box.set_content_margin_all(20)
	_panel.add_theme_stylebox_override("panel", box)
	_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.offset_left = -440
	_panel.offset_right = 440
	_panel.offset_top = -300
	_panel.offset_bottom = -30
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	_speaker = Label.new()
	_speaker.add_theme_font_size_override("font_size", 22)
	_speaker.add_theme_color_override("font_color", GOLD)
	v.add_child(_speaker)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 19)
	_text.add_theme_color_override("font_color", INK)
	v.add_child(_text)
	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 4)
	v.add_child(_choices)
	_panel.visible = false


func is_open() -> bool:
	return talk != null


func open(who: Node) -> bool:
	if talk != null or who == null or String(who.dialogue) == "":
		return false
	var d := Dialogue.new(who.dialogue)
	if not d.start():
		return false
	npc = who
	talk = d
	who.talking = true
	var p := _player()
	if p:
		p.frozen = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show()
	return true


func choose(i: int) -> void:
	if talk == null:
		return
	if talk.choose(i):
		_show()
	else:
		close()


func close() -> void:
	if npc and is_instance_valid(npc):
		npc.talking = false
	npc = null
	talk = null
	_panel.visible = false
	var p := _player()
	if p:
		var pc: Node = p.get_node_or_null("Combat")
		p.frozen = pc != null and not pc.fighter.is_alive()
	var menu := get_tree().get_first_node_in_group(&"menu")
	if DisplayServer.get_name() != "headless" and (menu == null or menu.page == ""):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _player() -> CharacterBody3D:
	return get_tree().get_first_node_in_group(&"player") as CharacterBody3D


func _show() -> void:
	_panel.visible = true
	var who := talk.speaker()
	_speaker.text = who if who != "" else String(npc.display_name)
	_text.text = talk.text()
	for c in _choices.get_children():
		c.queue_free()
	var all := talk.choices()
	for i in all.size():
		var b := Button.new()
		b.text = "%d.   %s" % [i + 1, Story.format(String(all[i].text))]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 18)
		b.add_theme_color_override("font_color", INK)
		b.add_theme_color_override("font_hover_color", GOLD)
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color(1, 1, 1, 0.03)
		flat.set_content_margin_all(6)
		var hover := flat.duplicate()
		hover.bg_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.15)
		b.add_theme_stylebox_override("normal", flat)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", hover)
		b.add_theme_stylebox_override("focus", hover)
		b.pressed.connect(choose.bind(i))
		_choices.add_child(b)


func _unhandled_key_input(event: InputEvent) -> void:
	if talk == null or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var n: int = event.physical_keycode - KEY_1
	if n >= 0 and n < 9:
		choose(n)
		get_viewport().set_input_as_handled()
