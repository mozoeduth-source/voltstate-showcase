class_name PartData
extends Resource
## One robot part: the real component it stands for, what it costs and what it gives.
## Saved as data/parts/<id>.tres; the sprite is parts/<id>_l1.png.

@export var id: String = ""
@export var display_name: String = ""
## &"head", &"arms", &"board", &"battery", &"mobility" or &"extra" (see RobotLayout.SPRITE_SIZE).
@export var category: StringName = &""
@export var component: String = ""
@export_multiline var description: String = ""
@export var level: int = 1
## &"digital", &"analog", &"pwm" or &"none".
@export var pin_type: StringName = &"none"
## Current of one unit; arms come in pairs, see total_current_ma().
@export var current_ma: int = 0
@export var health: int = 0
@export var attack: int = 0
@export var defense: int = 0
@export var speed: int = 0
## Board only: how many pins it has, and their names in order ("D3~" PWM, "A0" analog, else digital).
@export var pins: int = 0
@export var pin_layout: PackedStringArray = []
## Battery only: the most current it can give, and its charge.
@export var max_ma: int = 0
@export var capacity_mah: int = 0
## Its identity: what it is for in one line ("Pica vetas muy rápido."), its strong and weak point.
## Its points in each job of its category are worked out from its variables (see PartJobs).
@export var role: String = ""
@export var pros: String = ""
@export var cons: String = ""
## Programming blocks this part unlocks.
@export var blocks: PackedStringArray = []
## What it senses and what it does, written at level 1 (see SenseSpec, ActionSpec).
@export var senses: Array[SenseSpec] = []
@export var actions: Array[ActionSpec] = []
## Mobility only: the ground it crosses ("smooth", "rubble", "step") and whether it pushes rocks.
@export var terrain: PackedStringArray = []
@export var pushes: bool = false
@export var sprite: Texture2D
## Optional idle frames, same size as sprite. Heads: eyes closed (blink) and brighter eyes (glow).
## Extras: blink is the "off" frame (the LED goes dark for a moment). Null when the part has none.
@export var sprite_blink: Texture2D
@export var sprite_glow: Texture2D
## Arms only: the far arm (the robot's left, half behind the body), its own drawing in 3/4 —
## 1 px smaller and one step darker (RobotLayout.FAR_SIZE). Never a flipped copy of sprite.
@export var sprite_far: Texture2D


## How fast it goes, in tiles (metres) per second: speed x 0.3 to the nearest half (10 -> 3, 7 -> 2, 5 -> 1.5).
func tiles_per_s() -> float:
	return snappedf(speed * 0.3, 0.5)


## Pins the part takes on the board: arms 2 (a pair), board and battery 0, the rest 1.
func pins_used() -> int:
	match category:
		&"arms":
			return 2
		&"board", &"battery":
			return 0
	return 1


## Current the part draws in the robot: arms are a pair, so twice the unit current.
func total_current_ma() -> int:
	return current_ma * 2 if category == &"arms" else current_ma


## What the part costs or gives, in words for the tooltip:
## "Consume 10 mA · usa 1 pin", the board "… · da 8 pines", the battery "Da hasta 800 mA · carga 1000 mAh".
func cost_text() -> String:
	if category == &"battery":
		return "Da hasta %d mA · carga %d mAh" % [max_ma, capacity_mah]
	var text := "Consume %d mA" % total_current_ma()
	if category == &"board":
		return text + " · da %d pines" % pins
	var n := pins_used()
	text += " · usa %d %s" % [n, "pin" if n == 1 else "pines"]
	if category == &"arms":
		text += " (son dos brazos)"
	return text


## The short card tooltip: "Taladro — pica vetas muy rápido · 500 mA" (the battery says what it
## gives: "· da hasta 800 mA"). Empty for a part with no name.
func tooltip_text() -> String:
	if display_name == "":
		return ""
	var r := role.trim_suffix(".")
	if r != "":
		r = r.left(1).to_lower() + r.substr(1)
	var cost := "da hasta %d mA" % max_ma if category == &"battery" else "%d mA" % total_current_ma()
	return " · ".join(PackedStringArray([display_name + (" — " + r if r != "" else ""), cost]))


const TERRAIN_NAMES := {"smooth": "liso", "rubble": "escombros", "step": "escalones"}


## What the real component does, with its values at the part's level, for the card:
## "Alcance 4 m · cono 15° · 10 lecturas/s", "Alcance 5 m · disparo 15 · 1 cada 2 s",
## "1,5 m/s · liso y escombros · empuja rocas". Empty for the board and the battery.
func real_text() -> String:
	var bits: PackedStringArray = []
	if not senses.is_empty():
		var sn: SenseSpec = senses[0].at_level(level)
		bits.append("Toda la sala" if sn.reach <= 0.0 else "Alcance %s m" % _num(sn.reach))
		if sn.shape == &"cone":
			bits.append("cono %s°" % _num(sn.angle))
		bits.append("%s lecturas/s" % _num(sn.rate))
	elif not actions.is_empty():
		var a := _main_action().at_level(level)
		if a.emits == &"light":
			return "Ilumina %s m a la redonda" % _num(a.reach)
		if a.emits == &"sound":
			return "Se oye a %s m" % _num(a.reach)
		bits.append("Alcance %s m" % _num(a.reach))
		if a.hit > 0:
			bits.append(("disparo %d" if a.channel == &"shot" else "golpe %d") % a.hit)
		if a.dig > 0:
			bits.append("picado %d" % a.dig)
		if a.carry > 0:
			bits.append("carga %d" % a.carry)
		bits.append("%s por s" % _num(a.rate) if a.rate >= 1.0 else "1 cada %s s" % _num(1.0 / a.rate))
	elif not terrain.is_empty():
		bits.append("%s m/s" % _num(tiles_per_s()))
		var names: PackedStringArray = []
		for t in terrain:
			names.append(TERRAIN_NAMES.get(t, t))
		if names.size() == 1:
			bits.append("suelo " + names[0])
		else:
			bits.append(", ".join(names.slice(0, names.size() - 1)) + " y " + names[-1])
		if pushes:
			bits.append("empuja rocas")
	return " · ".join(bits)


## The action the card speaks of: the one that does the most (the gripper closing, not opening).
func _main_action() -> ActionSpec:
	var best: ActionSpec = actions[0]
	for a in actions:
		if a.hit + a.dig + a.carry > best.hit + best.dig + best.carry:
			best = a
	return best


## A number for the card: whole numbers plain, the rest with a decimal comma ("1,5").
static func _num(x: float) -> String:
	if is_equal_approx(x, roundf(x)):
		return str(roundi(x))
	return String.num(x, 2).replace(".", ",")


## The part's own stats that are not 0, in the stats panel's order: [{stat, value}, ...].
func own_stats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for stat in [&"health", &"attack", &"defense", &"speed"]:
		var value: int = get(stat)
		if value != 0:
			out.append({"stat": stat, "value": value})
	return out
