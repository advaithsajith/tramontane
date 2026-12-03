extends Node
## One combatant's state: health, stamina and where they are in a swing.
## The player and every enemy carry one; both follow exactly the same rules.
##   idle -> windup -> release (blade live) -> recover -> idle
##   idle <-> block, any -> stagger -> idle, any -> dead

const Rules := preload("res://combat/combat_rules.gd")

signal attack_started(direction: String)
signal released(direction: String)
signal attack_finished
signal block_changed(blocking: bool, direction: String)
signal damaged(amount: float, direction: String)
signal blocked(direction: String)
signal parried(direction: String)
signal staggered(seconds: float)
signal died
signal dodge_started
signal feinted
signal kick_started
signal kicked(direction: Vector3)
signal guard_broken
signal glanced(direction: String)
signal clashed

@export var weapon_id := "arming_sword"
@export var armour_id := "mail"
@export var max_health := 100.0
@export var max_stamina := 100.0
@export var stamina_regen := 22.0
## Stamina starts returning this long after it was last spent.
@export var stamina_delay := 0.7
## When false, time only advances through tick() (used by tests).
@export var auto_process := true

var health := 100.0
var stamina := 100.0
var state := "idle"
var direction := "right"
var block_direction := "right"
var block_age := 0.0

## This blow is a charged heavy / a chained combo / a counter after a parry.
var heavy := false
var combo := false
var riposte := false
## Time left after a parry in which an attack becomes a riposte.
var riposte_window := 0.0
## While above zero the fighter's swing is frozen (a blow just landed).
var hitstop := 0.0
## Fury, 0 to 100: rises with blood shed and taken. Full fury hits harder and
## turns the next killing blow into a finisher.
var rage := 0.0
## The current blow cannot be blocked (a red glint warns of it), and/or it
## sweeps all the way round.
var unblockable := false
var sweeping := false

var _timer := 0.0
## Crouched: a cut or thrust goes for the legs.
var low := false
## What guards the head: "" means the body armour; a helmet sets "plate", bare "cloth".
var head_armour := ""
## Set by a blade trace just before a blow is resolved: where the steel touched.
var strike_zone := ""
## Seconds left limping from a leg wound.
var limp := 0.0
## Where the last blow that landed on this fighter struck.
var last_zone := "torso"
var _bent := 0.0
## Tests switch chance off so every cut on mail is a plain hit unless they ask.
static var glancing := true
var _phase_len := 0.0
var _since_spend := 10.0


func _ready() -> void:
	health = max_health
	stamina = max_stamina


func _process(delta: float) -> void:
	if auto_process:
		tick(delta)


func weapon() -> Dictionary:
	return Rules.WEAPONS.get(weapon_id, Rules.WEAPONS["arming_sword"])


func is_striking() -> bool:
	return state == "release"


func is_alive() -> bool:
	return state != "dead"


func can_act() -> bool:
	return state == "idle" or state == "block"


## How long the current phase lasts, and how much of it is left (seconds).
func phase_length() -> float:
	return _phase_len


func phase_left() -> float:
	return _timer


## 0 at the start of the current phase, 1 at its end.
func phase_progress() -> float:
	return 1.0 - clampf(_timer / _phase_len, 0.0, 1.0) if _phase_len > 0.0 else 1.0


func _can_chain() -> bool:
	var w := weapon()
	return state == "recover" and _timer > w.recover * (1.0 - Rules.COMBO_OPEN)


## Starts a blow. Allowed from rest, from a guard, or early in the recovery of
## the last blow (a combo). Straight after a parry it is a fast riposte.
func start_attack(dir: String, charged := false) -> bool:
	var chain := _can_chain()
	if not (can_act() or chain) or not Rules.DIRECTIONS.has(dir):
		return false
	var w := weapon()
	var cost: float = w.stamina * (Rules.HEAVY_STAMINA if charged else 1.0)
	if stamina < cost:
		return false
	if state == "block":
		block_changed.emit(false, block_direction)
	_spend(cost)
	direction = dir
	heavy = charged
	riposte = riposte_window > 0.0 and not chain
	combo = chain
	riposte_window = 0.0
	var windup: float = w.windup
	if heavy:
		windup *= Rules.HEAVY_WINDUP
	elif riposte:
		windup *= Rules.RIPOSTE_WINDUP
	elif combo:
		windup *= Rules.COMBO_WINDUP
	state = "windup"
	_bent = 0.0
	_set_phase(windup)
	attack_started.emit(dir)
	return true


## Holding the attack button: a light wind-up becomes a charged heavy.
func charge() -> bool:
	if state != "windup" or heavy:
		return false
	var w := weapon()
	var extra: float = w.stamina * (Rules.HEAVY_STAMINA - 1.0)
	if stamina < extra:
		return false
	_spend(extra)
	heavy = true
	var more: float = w.windup * (Rules.HEAVY_WINDUP - 1.0)
	_timer += more
	_phase_len += more
	return true


## Holds a wind-up a moment longer (a boss's delayed blow).
func hold_windup(seconds: float) -> void:
	if state == "windup":
		_timer += seconds
		_phase_len += seconds


## Pulls out of a wind-up to fool a blocker. Costs stamina.
func feint() -> bool:
	if state != "windup" or stamina < Rules.FEINT_STAMINA:
		return false
	_spend(Rules.FEINT_STAMINA)
	state = "idle"
	_set_phase(0.0)
	heavy = false
	feinted.emit()
	return true


func start_kick() -> bool:
	if not can_act() or stamina < Rules.KICK_STAMINA:
		return false
	if state == "block":
		block_changed.emit(false, block_direction)
	_spend(Rules.KICK_STAMINA)
	state = "kick"
	_set_phase(Rules.KICK_WINDUP)
	kick_started.emit()
	return true


## A kick lands. A raised guard or a wind-up is broken; otherwise a shove.
func receive_kick(_attacker: Node = null) -> String:
	if state == "dead":
		return "ignored"
	if state == "dodge":
		return "dodged"
	if state == "block" or state == "windup":
		stagger(Rules.KICK_GUARD_BREAK)
		guard_broken.emit()
		return "guard_broken"
	stagger(Rules.KICK_STAGGER)
	return "shoved"


func _set_phase(seconds: float) -> void:
	_timer = seconds
	_phase_len = seconds


func start_dodge() -> bool:
	if not can_act() or stamina < Rules.DODGE_STAMINA:
		return false
	if state == "block":
		block_changed.emit(false, block_direction)
	_spend(Rules.DODGE_STAMINA)
	state = "dodge"
	_set_phase(Rules.DODGE_TIME)
	dodge_started.emit()
	return true


func set_block(on: bool, dir := "") -> void:
	if on:
		if state != "idle" and state != "block":
			return
		if dir != "" and Rules.DIRECTIONS.has(dir):
			if state != "block" or dir != block_direction:
				block_age = 0.0
			block_direction = dir
		elif state != "block":
			block_age = 0.0
		if state != "block":
			state = "block"
		block_changed.emit(true, block_direction)
	elif state == "block":
		state = "idle"
		block_changed.emit(false, block_direction)


## A blow from attacker's weapon arrives. Returns the Rules.resolve result,
## or outcome "ignored" if this fighter is already dead.
func receive(attack_weapon: String, attack_direction: String, attacker: Node = null) -> Dictionary:
	if state == "dead":
		return {"outcome": "ignored", "damage": 0.0}
	if state == "dodge" and _timer > Rules.DODGE_TIME - Rules.DODGE_SAFE:
		return {"outcome": "dodged", "damage": 0.0}
	var a_unblockable: bool = attacker != null and attacker.get("unblockable") == true
	var a_heavy: bool = attacker != null and attacker.get("heavy") == true
	var forced: String = String(attacker.get("strike_zone")) if attacker != null and attacker.get("strike_zone") != null else ""
	var hit_zone := forced if forced != "" else Rules.zone(attack_direction, attacker != null and attacker.get("low") == true)
	var armour_here: String = head_armour if hit_zone == "head" and head_armour != "" else armour_id
	var result := Rules.resolve(attack_weapon, attack_direction, armour_here,
		state == "block", block_direction, block_age, a_unblockable, hit_zone, randf() if glancing else 1.0, a_heavy)
	var a_riposte: bool = attacker != null and attacker.get("riposte") == true
	if result.outcome in ["hit", "glanced"]:
		result.damage *= (Rules.HEAVY_DAMAGE if a_heavy else 1.0) * (Rules.RIPOSTE_DAMAGE if a_riposte else 1.0)
		if attacker != null and float(attacker.get("rage")) >= 100.0:
			result.damage *= 1.25
	result["heavy"] = a_heavy
	result["riposte"] = a_riposte
	match result.outcome:
		"parried":
			parried.emit(attack_direction)
			riposte_window = Rules.RIPOSTE_WINDOW
			if attacker and attacker.has_method("stagger"):
				attacker.stagger(result.attacker_stagger)
		"blocked":
			_spend(result.defender_stamina * (Rules.HEAVY_BLOCK_COST if a_heavy else 1.0))
			blocked.emit(attack_direction)
			if stamina <= 0.0:
				# Guard broken: out of stamina, the block collapses.
				stagger(Rules.HIT_STAGGER)
				guard_broken.emit()
		"glanced":
			# The edge skids off the steel: a scratch, and the blade is thrown wide.
			last_zone = hit_zone
			health = maxf(0.0, health - result.damage)
			glanced.emit(attack_direction)
			if attacker and attacker.has_method("stagger"):
				attacker.stagger(result.attacker_stagger)
			if health <= 0.0:
				state = "dead"
				died.emit()
		"hit":
			last_zone = hit_zone
			if hit_zone == "legs":
				limp = Rules.LIMP_TIME
			health = maxf(0.0, health - result.damage)
			damaged.emit(result.damage, attack_direction)
			if health <= 0.0:
				state = "dead"
				died.emit()
			else:
				stagger(result.defender_stagger)
	return result


## Drag (+) or accel (-) the blow in flight by `seconds`, within the caps.
## Returns how much it actually moved.
func bend(seconds: float) -> float:
	if not (state in ["windup", "release"]):
		return 0.0
	var w := weapon()
	var nb := clampf(_bent + seconds, -float(w.windup) * Rules.BEND_ACCEL, float(w.windup) * Rules.BEND_DRAG)
	var d := nb - _bent
	if _timer + d < 0.02:
		d = 0.02 - _timer
	_bent += d
	_timer += d
	return d


## A movement-speed factor: a leg wound slows.
func gait() -> float:
	return Rules.LIMP_SPEED if limp > 0.0 else 1.0


func stagger(seconds: float) -> void:
	if state == "dead" or seconds <= 0.0:
		return
	if state == "block":
		block_changed.emit(false, block_direction)
	state = "stagger"
	_set_phase(seconds)
	heavy = false
	staggered.emit(seconds)


func revive() -> void:
	health = max_health
	stamina = max_stamina
	state = "idle"
	_set_phase(0.0)
	riposte_window = 0.0
	hitstop = 0.0


func tick(delta: float) -> void:
	if state == "dead":
		return
	riposte_window = maxf(0.0, riposte_window - delta)
	limp = maxf(0.0, limp - delta)
	rage = maxf(0.0, rage - delta * 1.2)
	if hitstop > 0.0:
		hitstop -= delta
		return
	_since_spend += delta
	if _since_spend >= stamina_delay and state != "block":
		stamina = minf(max_stamina, stamina + stamina_regen * delta)
	if state == "block":
		block_age += delta
		return
	if state == "idle":
		return
	_timer -= delta
	# Several phases can pass in one long step.
	while _timer <= 0.0 and state != "idle":
		var w := weapon()
		match state:
			"windup":
				state = "release"
				_phase_len = w.release
				_timer += w.release
				released.emit(direction)
			"release":
				state = "recover"
				_phase_len = w.recover
				_timer += w.recover
			"kick":
				state = "kick_recover"
				_phase_len = Rules.KICK_RECOVER
				_timer += Rules.KICK_RECOVER
				kicked.emit(Vector3.FORWARD)
			_:
				state = "idle"
				_timer = 0.0
				_phase_len = 0.0
				heavy = false
				combo = false
				riposte = false
				unblockable = false
				sweeping = false
				attack_finished.emit()


func _spend(amount: float) -> void:
	stamina = maxf(0.0, stamina - amount)
	_since_spend = 0.0
