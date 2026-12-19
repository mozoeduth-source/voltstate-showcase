class_name Circuit
extends RefCounted
## How the robot is wired. Every part plug (head, each arm of the pair, mobility, each extra) has
## three legs: S (signal), + and −. The battery is a plug too, with only + and −.
## A leg goes to a destination of the board: a signal pin or VIN (one leg each) or the 5V and GND
## rails (any number). Any leg may go anywhere: a wrong one is marked and its part does not work.
## Right is: S on a signal pin that accepts the part, + on 5V, − on GND; the battery's + on VIN
## and its − on GND. Nothing works until the battery is right.
## Follows the build: a removed part, or a destination the board no longer has, loses its wires;
## a swapped part keeps them and is checked again.

signal changed

const PLUG_SLOTS: Array[StringName] = [&"head", &"arm_left", &"arm_right", &"mobility", &"extra_1", &"extra_2"]
const BATTERY := &"battery"
const SIDE := {&"arm_left": "izq.", &"arm_right": "der."}
const LEGS: Array[StringName] = [&"s", &"plus", &"minus"]
const BATTERY_LEGS: Array[StringName] = [&"plus", &"minus"]
const LEG_NAME := {&"s": "S", &"plus": "+", &"minus": "−"}
## Where + and − belong, for parts and for the battery.
const POWER_DEST := {&"plus": &"5V", &"minus": &"GND"}
const BATTERY_DEST := {&"plus": &"VIN", &"minus": &"GND"}

var build: RobotBuild:
	get:
		return _build

var _build: RobotBuild
var _wires := {}  # slot -> {leg -> destination}


func _init(robot: RobotBuild) -> void:
	_build = robot
	_build.changed.connect(_on_build_changed)


func board() -> BoardSpec:
	return BoardSpec.from_part(_build.part_in(&"board"))


## Plugs that have a part, in PLUG_SLOTS order, then the battery if there is one.
func plugs() -> Array[StringName]:
	var out: Array[StringName] = []
	for slot in PLUG_SLOTS:
		if part_of(slot) != null:
			out.append(slot)
	if part_of(BATTERY) != null:
		out.append(BATTERY)
	return out


## The part on a plug; both arms are the arms part.
func part_of(slot: StringName) -> PartData:
	if slot == BATTERY:
		return _build.part_in(&"battery")
	if not PLUG_SLOTS.has(slot):
		return null
	if SIDE.has(slot):
		return _build.part_in(&"arms")
	return _build.part_in(slot)


## "Ojo PIR"; arms say their side: "Brazo (izq.)".
func plug_name(slot: StringName) -> String:
	var part := part_of(slot)
	if part == null:
		return ""
	if SIDE.has(slot):
		return "%s (%s)" % [part.display_name, SIDE[slot]]
	return part.display_name


## The plug's legs: S, + and −; the battery only + and −; none for an empty plug.
func legs_of(slot: StringName) -> Array[StringName]:
	if part_of(slot) == null:
		return [] as Array[StringName]
	return BATTERY_LEGS.duplicate() if slot == BATTERY else LEGS.duplicate()


## Wires a leg to a destination. The leg's old wire goes; on a pin or VIN, the leg that was there
## comes off. False when the plug, the leg or the destination does not exist.
func wire(slot: StringName, leg: StringName, dest: StringName) -> bool:
	if not legs_of(slot).has(leg) or not board().has_dest(dest):
		return false
	if dest_of(slot, leg) == dest:
		return true
	if not board().is_rail(dest):
		for other in legs_on(dest):
			_wires[other[0]].erase(other[1])
	if not _wires.has(slot):
		_wires[slot] = {}
	_wires[slot][leg] = dest
	changed.emit()
	return true


func unwire(slot: StringName, leg: StringName) -> void:
	if _wires.has(slot) and _wires[slot].erase(leg):
		changed.emit()


## Where the leg goes, or &"" when it has no wire.
func dest_of(slot: StringName, leg: StringName) -> StringName:
	return _wires.get(slot, {}).get(leg, &"")


## The [slot, leg] pairs on a destination, in plug and leg order.
func legs_on(dest: StringName) -> Array:
	var out := []
	for slot in plugs():
		for leg in legs_of(slot):
			if dest_of(slot, leg) == dest:
				out.append([slot, leg])
	return out


## Is this where the leg belongs?
func right_dest(slot: StringName, leg: StringName, dest: StringName) -> bool:
	if slot == BATTERY:
		return BATTERY_DEST.get(leg) == dest
	if leg == &"s":
		var part := part_of(slot)
		var spec := board()
		return part != null and spec.has_pin(dest) and BoardSpec.accepts(spec.kind_of(dest), part.pin_type)
	return POWER_DEST.get(leg) == dest


## &"ok", &"missing" (no wire) or &"wrong".
func leg_status(slot: StringName, leg: StringName) -> StringName:
	var dest := dest_of(slot, leg)
	if dest == &"":
		return &"missing"
	return &"ok" if right_dest(slot, leg, dest) else &"wrong"


## &"wrong" if any leg is wrong, else &"missing" if any has no wire, else &"ok".
func status(slot: StringName) -> StringName:
	var out := &"ok"
	for leg in legs_of(slot):
		match leg_status(slot, leg):
			&"wrong":
				return &"wrong"
			&"missing":
				out = &"missing"
	return out


## The board has power: the battery is there and wired right.
func powered() -> bool:
	return part_of(BATTERY) != null and status(BATTERY) == &"ok"


## The whole circuit right: the battery powers the board and every plug is wired right.
func is_complete() -> bool:
	if not powered():
		return false
	for slot in plugs():
		if status(slot) != &"ok":
			return false
	return true


func works(slot: StringName) -> bool:
	return powered() and status(slot) == &"ok"


## One line per plug with legs left unwired: "Ruedas: faltan S y −", "Ojo PIR: falta −".
func missing_texts() -> Array[String]:
	var out: Array[String] = []
	for slot in plugs():
		var names: Array[String] = []
		for leg in legs_of(slot):
			if leg_status(slot, leg) == &"missing":
				names.append(LEG_NAME[leg])
		if names.size() == 1:
			out.append("%s: falta %s" % [plug_name(slot), names[0]])
		elif names.size() > 1:
			out.append("%s: faltan %s y %s" % [plug_name(slot), ", ".join(names.slice(0, -1)), names[-1]])
	return out


## One line per wrong leg, saying where it goes: "Ojo PIR: + en GND, va en 5V".
func wrong_texts() -> Array[String]:
	var out: Array[String] = []
	var spec := board()
	for slot in plugs():
		for leg in legs_of(slot):
			if leg_status(slot, leg) != &"wrong":
				continue
			var right := _right_text(slot, leg, spec)
			if right == "":
				out.append("%s: esta placa no tiene pines %s" % [plug_name(slot), BoardSpec.KIND_PLURAL.get(part_of(slot).pin_type, "")])
			else:
				out.append("%s: %s en %s, va en %s" % [plug_name(slot), LEG_NAME[leg], spec.label(dest_of(slot, leg)), right])
	return out


## Why nothing works, or "" when the board has power (or there is no battery: the builder warns).
func power_text() -> String:
	if part_of(BATTERY) == null or powered():
		return ""
	return "La placa no tiene energía: conecta la batería (+ a VIN, − a GND)"


## Current that really flows: nothing without power; otherwise the board plus every plug that
## works (each arm counts once).
func current_ma() -> int:
	if not powered():
		return 0
	var total: int = _build.part_in(&"board").current_ma
	for slot in plugs():
		if slot != BATTERY and works(slot):
			total += part_of(slot).current_ma
	return total


## What the battery gives (0 without a battery).
func max_ma() -> int:
	var battery := _build.part_in(&"battery")
	return battery.max_ma if battery else 0


## "5V", "VIN", "cualquier pin de la placa" or "un pin PWM (D3~, D5~)"; "" when the board has no pin of the part's kind.
func _right_text(slot: StringName, leg: StringName, spec: BoardSpec) -> String:
	if slot == BATTERY:
		return String(BATTERY_DEST[leg])
	if leg != &"s":
		return String(POWER_DEST[leg])
	var kind: StringName = part_of(slot).pin_type
	var fits: Array[String] = []
	for pin in spec.pins_for(kind):
		fits.append(spec.label(pin))
	if fits.is_empty():
		return ""
	if kind == &"digital":
		return "cualquier pin de la placa"  # every signal pin reads on and off, ~ and A included
	return "un pin %s (%s)" % [BoardSpec.KIND_NAME.get(kind, ""), ", ".join(fits)]


func _on_build_changed() -> void:
	var spec := board()
	var live := plugs()
	for slot in _wires.keys():
		if not live.has(slot):
			_wires.erase(slot)
			continue
		for leg in _wires[slot].keys():
			if not spec.has_dest(_wires[slot][leg]):
				_wires[slot].erase(leg)
	changed.emit()
