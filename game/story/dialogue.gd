extends RefCounted
## One conversation, read from a JSON file:
## { "speaker": "...", "entries": [{"if": [...], "node": "id"}, ...],
##   "nodes": { "id": {"text": "...", "do": [...], "choices": [{"text": "...", "if": [...], "do": [...], "next": "id"}]} } }
## The first entry whose conditions hold picks where the talk begins. A choice's
## "next" of "end" (or a missing one) ends it.

var data: Dictionary
var node_id := ""


func _init(p: String) -> void:
	data = Story.read_json(p)


## Picks the opening node. False if nothing applies.
func start() -> bool:
	for e in data.get("entries", []):
		if Story.check_all(e.get("if", [])):
			_enter(String(e.get("node", "end")))
			return is_open()
	node_id = "end"
	return false


func is_open() -> bool:
	return node_id != "" and node_id != "end" and data.get("nodes", {}).has(node_id)


func speaker() -> String:
	return String(node().get("speaker", data.get("speaker", "")))


func node() -> Dictionary:
	return data.get("nodes", {}).get(node_id, {})


func text() -> String:
	return Story.format(String(node().get("text", "")))


## The choices on offer now. A node with none offers a single way out.
func choices() -> Array:
	var out: Array = []
	for c in node().get("choices", []):
		if Story.check_all(c.get("if", [])):
			out.append(c)
	if out.is_empty():
		out.append({"text": "[Leave]", "next": "end"})
	return out


## Takes a choice. Returns true while the conversation goes on.
func choose(i: int) -> bool:
	var all := choices()
	if i < 0 or i >= all.size():
		return is_open()
	var c: Dictionary = all[i]
	for a in c.get("do", []):
		Story.act(String(a))
	_enter(String(c.get("next", "end")))
	return is_open()


func _enter(id: String) -> void:
	node_id = id
	if not is_open():
		return
	for a in node().get("do", []):
		Story.act(String(a))
