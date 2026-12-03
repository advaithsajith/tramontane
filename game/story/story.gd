extends Node
## The story so far: coins, bounty, flags and quests. Saved after every change.
## Dialogue and quest data drive it through check() and act().
##   conditions: flag:x  !flag:x  stage:quest=stage  done:quest  active:quest  coins>=N  bounty>0
##   actions:    flag:x  unflag:x  start:quest  stage:quest=stage  done:quest  coins:+N  coins:-N
##               pay_fine  event:name  goods:+N  sell_goods  picks:+N  renown:+N
##   more conditions: goods>0  renown>=N  picks>0

signal changed
signal quest_updated(id: String)
signal event(name: String)
## A crime was committed (the bounty went up by `amount`). The Outlaw system
## decides who saw it and how hard the hue and cry comes.
signal crime(amount: int)

const QUESTS_PATH := "res://story/quests.json"

var path := "user://save.json"
var coins := 0
var bounty := 0
## Stolen goods carried, as what a fence would pay for them, in sous.
var goods := 0
var picks := 3
## Robin Hood: alms given to the poor. Townsfolk who like you will not report you.
var renown := 0
## Wanted level, 0-5 (the hue and cry).
var heat := 0
var flags: Dictionary = {}
## quest id -> current stage, or "done".
var quests: Dictionary = {}
var quest_data: Dictionary = {}

var _loading := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	quest_data = read_json(QUESTS_PATH)
	# Scripted runs (screenshots, benchmarks) keep their own save, never the player's.
	if has_node("/root/Debug") and get_node("/root/Debug").args.size() > 1:
		path = "user://debug_save.json"
		new_game()
		return
	if not load_file():
		new_game()


static func read_json(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		push_error("story: %s is missing" % p)
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(p))
	return parsed if parsed is Dictionary else {}


func new_game() -> void:
	_loading = true
	coins = 0
	bounty = 0
	goods = 0
	picks = 3
	renown = 0
	heat = 0
	flags = {}
	quests = {}
	_loading = false
	start_quest("arrival")
	_changed()


# --- coins and crime ---

func add_coins(n: int) -> void:
	coins = maxi(0, coins + n)
	_changed()


func spend(n: int) -> bool:
	if coins < n:
		return false
	coins -= n
	_changed()
	return true


func add_bounty(n: int) -> void:
	bounty += n
	crime.emit(n)
	_changed()


## Pays what it can of the bounty and clears it. Returns what was paid.
func pay_fine() -> int:
	var paid := mini(coins, bounty)
	coins -= paid
	bounty = 0
	_changed()
	return paid


## Caught and jailed: the bounty is cleared and half the purse taken.
func jailed() -> void:
	coins /= 2
	goods = 0
	heat = 0
	bounty = 0
	_changed()


# --- flags and quests ---

func set_flag(f: String, on := true) -> void:
	if on:
		flags[f] = true
	else:
		flags.erase(f)
	_changed()


func has_flag(f: String) -> bool:
	return flags.has(f)


func start_quest(id: String) -> void:
	if not quest_data.has(id) or quests.has(id):
		return
	quests[id] = String(quest_data[id].get("first", ""))
	quest_updated.emit(id)
	_changed()


func set_stage(id: String, s: String) -> void:
	if not quest_data.has(id) or quests.get(id, "") == s:
		return
	quests[id] = s
	quest_updated.emit(id)
	_changed()


func complete(id: String) -> void:
	set_stage(id, "done")


func stage(id: String) -> String:
	return String(quests.get(id, ""))


func is_done(id: String) -> bool:
	return stage(id) == "done"


func is_active(id: String) -> bool:
	return quests.has(id) and not is_done(id)


## Journal lines, active main quests first, then side quests, then finished.
func journal() -> Array:
	var out: Array = []
	for pass_i in 3:
		for id in quests:
			var data: Dictionary = quest_data.get(id, {})
			var done := is_done(id)
			var main := bool(data.get("main", false))
			if (pass_i == 0 and (done or not main)) or (pass_i == 1 and (done or main)) or (pass_i == 2 and not done):
				continue
			var text := String(data.get("done_text", "")) if done else String(data.get("stages", {}).get(stage(id), ""))
			out.append({"id": id, "title": data.get("title", id), "text": format(text), "done": done, "main": main})
	return out


## Where the current step happens, as world [x, z], or an empty array.
func marker() -> Array:
	for q in journal():
		if q.done:
			continue
		var m = quest_data.get(q.id, {}).get("markers", {}).get(stage(q.id), null)
		if m is Array and m.size() == 2:
			return m
	return []


## What to do next: the first active quest's current step.
func objective() -> String:
	var j := journal()
	if j.is_empty() or j[0].done:
		return ""
	return j[0].text


func on_wave_cleared(n: int) -> void:
	if stage("arrival") == "trial" and n >= 3:
		set_stage("arrival", "return")


# --- the little language dialogue and quests use ---

func check(cond: String) -> bool:
	var neg := cond.begins_with("!")
	var c := cond.substr(1) if neg else cond
	var r := false
	if c.begins_with("flag:"):
		r = has_flag(c.substr(5))
	elif c.begins_with("stage:"):
		var parts := c.substr(6).split("=")
		r = parts.size() == 2 and stage(parts[0]) == parts[1]
	elif c.begins_with("done:"):
		r = is_done(c.substr(5))
	elif c.begins_with("active:"):
		r = is_active(c.substr(7))
	elif c.begins_with("coins>="):
		r = coins >= c.substr(7).to_int()
	elif c == "bounty>0":
		r = bounty > 0
	elif c == "goods>0":
		r = goods > 0
	elif c == "picks>0":
		r = picks > 0
	elif c.begins_with("renown>="):
		r = renown >= c.substr(8).to_int()
	elif c == "night":
		r = has_node("/root/Clock") and get_node("/root/Clock").is_night()
	else:
		push_warning("story: unknown condition '%s'" % cond)
	return r != neg


func check_all(conds: Array) -> bool:
	for c in conds:
		if not check(String(c)):
			return false
	return true


func act(action: String) -> void:
	if action.begins_with("flag:"):
		set_flag(action.substr(5))
	elif action.begins_with("unflag:"):
		set_flag(action.substr(7), false)
	elif action.begins_with("start:"):
		start_quest(action.substr(6))
	elif action.begins_with("stage:"):
		var parts := action.substr(6).split("=")
		if parts.size() == 2:
			set_stage(parts[0], parts[1])
	elif action.begins_with("done:"):
		complete(action.substr(5))
	elif action.begins_with("coins:"):
		add_coins(action.substr(6).to_int())
	elif action == "pay_fine":
		pay_fine()
	elif action.begins_with("buy:"):
		# buy:<weapon|armour|helmet>:<item>:<price>
		var parts := action.split(":")
		if parts.size() == 4 and spend(int(parts[3])):
			if parts[1] != "helmet":
				flags["gear_" + parts[1]] = parts[2]
			event.emit("gear:%s:%s" % [parts[1], parts[2]])
			_changed()
	elif action.begins_with("goods:"):
		goods = maxi(0, goods + action.substr(6).to_int())
		_changed()
	elif action == "sell_goods":
		coins += goods
		goods = 0
		_changed()
	elif action.begins_with("picks:"):
		picks = maxi(0, picks + action.substr(6).to_int())
		_changed()
	elif action.begins_with("renown:"):
		renown = maxi(0, renown + action.substr(7).to_int())
		_changed()
	elif action.begins_with("event:"):
		event.emit(action.substr(6))
	else:
		push_warning("story: unknown action '%s'" % action)


## Fills {name}, {coins} and {bounty} into a line of text.
func format(text: String) -> String:
	var knight: String = Profile.get_value("name") if has_node("/root/Profile") else "knight"
	return text.replace("{name}", knight).replace("{coins}", str(coins)).replace("{bounty}", str(bounty)).replace("{goods}", str(goods))


# --- saving ---

func _changed() -> void:
	if _loading:
		return
	changed.emit()
	save()


func save() -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"coins": coins, "bounty": bounty, "goods": goods, "picks": picks, "renown": renown,
		"heat": heat, "flags": flags, "quests": quests}, "  "))
	return true


func load_file() -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return false
	_loading = true
	coins = int(parsed.get("coins", 0))
	bounty = int(parsed.get("bounty", 0))
	goods = int(parsed.get("goods", 0))
	picks = int(parsed.get("picks", 3))
	renown = int(parsed.get("renown", 0))
	heat = int(parsed.get("heat", 0))
	flags = parsed.get("flags", {})
	quests = parsed.get("quests", {})
	_loading = false
	changed.emit()
	return true
