extends RefCounted


func run(t) -> void:
	t.check(ProjectSettings.get_setting("application/config/name") == "Tramontane", "project name is Tramontane")
	t.check(ProjectSettings.get_setting("rendering/renderer/rendering_method") == "forward_plus", "renderer is forward_plus")
	for a in ["move_forward", "move_back", "move_left", "move_right", "sprint", "crouch", "jump", "toggle_view"]:
		t.check(InputMap.has_action(a), "input action %s exists" % a)
