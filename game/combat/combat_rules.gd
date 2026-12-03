extends RefCounted
## The rules of a fight, as data and pure functions: weapons, armour, how a
## mouse flick becomes an attack direction, and what happens when a blow lands.
## All numbers are first guesses to be tuned by playing.

const DIRECTIONS := ["left", "right", "overhead", "thrust"]

## Times in seconds. reach in metres. kind per direction: cut, crush or pierce.
const WEAPONS := {
	# A champion's two-handed sword: slow, long and brutal.
	"longsword": {"damage": 36.0, "reach": 2.0, "windup": 0.46, "release": 0.22, "recover": 0.5, "stamina": 18.0,
		"kinds": {"left": "cut", "right": "cut", "overhead": "cut", "thrust": "pierce"}},
	"arming_sword": {"damage": 26.0, "reach": 1.55, "windup": 0.34, "release": 0.20, "recover": 0.42, "stamina": 16.0,
		"kinds": {"left": "cut", "right": "cut", "overhead": "cut", "thrust": "pierce"}},
	"axe": {"damage": 34.0, "reach": 1.35, "windup": 0.46, "release": 0.20, "recover": 0.55, "stamina": 22.0,
		"kinds": {"left": "cut", "right": "cut", "overhead": "cut", "thrust": "crush"}},
	"mace": {"damage": 30.0, "reach": 1.25, "windup": 0.42, "release": 0.18, "recover": 0.5, "stamina": 20.0,
		"kinds": {"left": "crush", "right": "crush", "overhead": "crush", "thrust": "crush"}},
	"spear": {"damage": 28.0, "reach": 2.3, "windup": 0.38, "release": 0.18, "recover": 0.5, "stamina": 17.0,
		"kinds": {"left": "crush", "right": "crush", "overhead": "crush", "thrust": "pierce"}},
	"goblin_blade": {"damage": 14.0, "reach": 1.1, "windup": 0.3, "release": 0.18, "recover": 0.4, "stamina": 12.0,
		"kinds": {"left": "cut", "right": "cut", "overhead": "cut", "thrust": "pierce"}},
	# Junk off the floor: a heavy board, all crush, slow (Chivalry 2: everything is a weapon).
	"plank": {"damage": 15.0, "reach": 1.45, "windup": 0.38, "release": 0.2, "recover": 0.5, "stamina": 14.0,
		"kinds": {"left": "crush", "right": "crush", "overhead": "crush", "thrust": "crush"}},
	# Bare hands. Before this entry existed, "fists" silently fell back to the
	# arming sword, so townsfolk hit like armed knights.
	"fists": {"damage": 9.0, "reach": 0.8, "windup": 0.2, "release": 0.12, "recover": 0.28, "stamina": 8.0,
		"kinds": {"left": "crush", "right": "crush", "overhead": "crush", "thrust": "crush"}},
}

## Share of each kind of damage that gets through.
const ARMOUR := {
	"cloth": {"cut": 1.0, "crush": 1.0, "pierce": 1.0},
	"padded": {"cut": 0.7, "crush": 0.85, "pierce": 0.8},
	"mail": {"cut": 0.4, "crush": 0.8, "pierce": 0.6},
	"plate": {"cut": 0.2, "crush": 0.65, "pierce": 0.3},
}

## An overhead lands harder; a thrust a little lighter but pierces.
const DIRECTION_SCALE := {"left": 1.0, "right": 1.0, "overhead": 1.25, "thrust": 0.9}

## A block raised less than this long ago turns the blow aside completely.
const PARRY_WINDOW := 0.18
const PARRY_STAGGER := 0.9
const HIT_STAGGER := 0.45
const BLOCK_STAMINA_SHARE := 0.6
const MOTION_DEADZONE := 6.0
## A roll: how long it lasts, how much of it cannot be hit, what it costs.
const DODGE_TIME := 0.62
const DODGE_SAFE := 0.42
const DODGE_STAMINA := 20.0
## Chivalry-style options on top of the basic swing.
const HEAVY_WINDUP := 1.65     ## a charged blow winds up this much longer
const HEAVY_DAMAGE := 1.6
const HEAVY_STAMINA := 1.5
const HEAVY_BLOCK_COST := 1.8  ## and drains a blocker's stamina this much harder
const COMBO_WINDUP := 0.6      ## a chained blow, started early in the recovery
const COMBO_OPEN := 0.65       ## share of the recovery during which a chain is allowed
const RIPOSTE_WINDOW := 0.8    ## after a parry, this long to counter
const RIPOSTE_WINDUP := 0.45
const RIPOSTE_DAMAGE := 1.25
const FEINT_STAMINA := 10.0
const KICK_WINDUP := 0.22
const KICK_RECOVER := 0.38
const KICK_STAMINA := 12.0
const KICK_REACH := 1.4
const KICK_GUARD_BREAK := 0.9  ## stagger for a kicked blocker
const KICK_STAGGER := 0.65   ## long enough to follow a kick with a grab
const HITSTOP := 0.07          ## both fighters pause this long when a blow lands
## Hit-stop by weapon weight, seconds (research-log: light 2-3 frames, medium
## 4-6, heavy 6-10 at 60 fps; both fighters freeze). Heavy blows x1.5.
const HITSTOP_BY_WEAPON := {"goblin_blade": 0.05, "arming_sword": 0.075, "spear": 0.08,
	"longsword": 0.105, "axe": 0.11, "mace": 0.115}
const HITSTOP_GLANCE := 0.04
## Disarming: a blocker whose guard breaks (out of stamina) loses the weapon to a
## heavy blow or a kick, at these odds. Fists can't block a blade (Mordhau).
const DISARM_ON_GUARD_BREAK := 0.6
const DISARM_ON_KICKED_STAGGER := 0.35


static func hitstop_for(weapon_id: String, heavy: bool, outcome: String) -> float:
	if outcome == "glanced":
		return HITSTOP_GLANCE
	var h: float = HITSTOP_BY_WEAPON.get(weapon_id, HITSTOP)
	if heavy:
		h *= 1.5
	if outcome != "hit":
		h *= 0.6
	return h

## Where a blow lands. An overhead finds the head; a cut or thrust from a crouch
## goes for the legs; everything else the body.
const ZONE_SCALE := {"head": 1.35, "torso": 1.0, "legs": 0.75}
const HEAD_STAGGER := 0.75     ## a blow to the helm rings the head: a longer stagger
const LIMP_TIME := 4.0         ## a cut to the leg slows a fighter this long
const LIMP_SPEED := 0.6
## A cut against good armour often skids off the steel. Heavy blows bite.
const GLANCE := {"plate": 0.4, "mail": 0.18}
const GLANCE_DAMAGE := 0.25
const GLANCE_RECOIL := 0.18
## Two blows meeting in the air: both blades bounce.
const CLASH_STAGGER := 0.35
## Drag and accel: turning into your own blow lands it sooner, turning against
## it holds it back (to throw off a parry). Capped as a share of the wind-up.
const BEND_ACCEL := 0.3
const BEND_DRAG := 0.35
const BEND_RATE := 0.0035      ## seconds per pixel of mouse travel
## While a blow is live the view turns this much slower (no spinning blades).
const TURN_CAP := 0.4


## Screen-space mouse motion (y grows downward) to an attack direction.
static func direction_from_motion(motion: Vector2, fallback := "right") -> String:
	if motion.length() < MOTION_DEADZONE:
		return fallback
	if absf(motion.x) >= absf(motion.y):
		return "left" if motion.x < 0.0 else "right"
	return "overhead" if motion.y < 0.0 else "thrust"


static func zone(direction: String, low := false) -> String:
	if low and direction != "overhead":
		return "legs"
	return "head" if direction == "overhead" else "torso"


static func damage(weapon_id: String, direction: String, armour_id: String) -> float:
	var w: Dictionary = WEAPONS.get(weapon_id, WEAPONS["arming_sword"])
	var kind: String = w.kinds.get(direction, "cut")
	var through: float = ARMOUR.get(armour_id, ARMOUR["cloth"]).get(kind, 1.0)
	return w.damage * DIRECTION_SCALE.get(direction, 1.0) * through


## What one blow does. block_age is how long the defender's block has been up.
## Returns outcome ("hit", "blocked" or "parried"), damage, defender_stamina
## (cost to the defender), attacker_stagger and defender_stagger (seconds).
static func resolve(weapon_id: String, direction: String, armour_id: String,
		blocking: bool, block_direction: String, block_age: float, unblockable := false,
		hit_zone := "torso", roll := 1.0, heavy := false) -> Dictionary:
	var dealt := damage(weapon_id, direction, armour_id)
	# A red-glint blow cannot be blocked or parried: only dodged.
	if blocking and block_direction == direction and not unblockable:
		if block_age <= PARRY_WINDOW:
			return {"outcome": "parried", "damage": 0.0, "defender_stamina": 0.0,
				"attacker_stagger": PARRY_STAGGER, "defender_stagger": 0.0}
		var w: Dictionary = WEAPONS.get(weapon_id, WEAPONS["arming_sword"])
		return {"outcome": "blocked", "damage": 0.0, "defender_stamina": w.stamina * BLOCK_STAMINA_SHARE + dealt * 0.3,
			"attacker_stagger": 0.0, "defender_stagger": 0.0}
	dealt *= ZONE_SCALE.get(hit_zone, 1.0)
	var w2: Dictionary = WEAPONS.get(weapon_id, WEAPONS["arming_sword"])
	if w2.kinds.get(direction, "cut") == "cut" and not heavy and roll < float(GLANCE.get(armour_id, 0.0)):
		return {"outcome": "glanced", "damage": dealt * GLANCE_DAMAGE, "defender_stamina": 0.0,
			"attacker_stagger": GLANCE_RECOIL, "defender_stagger": 0.0, "zone": hit_zone}
	return {"outcome": "hit", "damage": dealt, "defender_stamina": 0.0, "attacker_stagger": 0.0,
		"defender_stagger": HEAD_STAGGER if hit_zone == "head" else HIT_STAGGER, "zone": hit_zone}
