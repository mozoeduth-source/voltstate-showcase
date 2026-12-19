class_name ProgramRunner
extends RefCounted
## Runs a Program one step at a time, the way Scratch does. "Al encender" runs once (going straight on
## into the first "Siempre" pass) and then "Siempre" again and again. A step runs blocks until it gives
## way: at the end of a "Siempre" pass, at the end of each turn of a loop, or at a wait that is not over.
## Never more than MAX_STEPS blocks in one step, so nothing ever hangs. An explicit stack of frames
## holds where it is; values and conditions are worked out whole inside the block that uses them.

const MAX_STEPS := 50
const OUTPUT_LINES := 8
## A servo swing this big or bigger in one order is a hit.
const SERVO_HIT_DEG := 60.0

## The last block that ran: the one that lights up.
var current: CodeBlock
## Blocks that ran in the last step.
var steps_last := 0
## Variable name -> float. The program's variables start at 0.
var variables := {}
## The last lines of "mostrar".
var output := PackedStringArray()
## Slot -> degrees each servo is at (they start at 0), for the room to draw the arm.
var servo_angle := {}
## Slot -> tone of each buzzer that is sounding, for the monitor.
var tone := {}

var _program: Program
var _circuit: Circuit
var _rig: RobotRig
var _drive: RobotDrive
var _room: Room
## Frames: {list, i, kind (&"start", &"forever", &"repeat", &"while", &"if"), left, until}.
var _stack: Array[Dictionary] = []
var _started := false
## Slot -> on, for the drills that keep going.
var _drilling := {}


func _init(program: Program, circuit: Circuit, rig: RobotRig, drive: RobotDrive, room: Room) -> void:
	_program = program
	_circuit = circuit
	_rig = rig
	_drive = drive
	_room = room
	for v in program.variables:
		variables[v] = 0.0


func run_step(now: float) -> void:
	steps_last = 0
	_before_step()
	while steps_last < MAX_STEPS:
		if _stack.is_empty():
			if not _started:
				_started = true
				_stack.append(_frame(_program.on_start, &"start"))
			else:
				_stack.append(_frame(_program.forever, &"forever"))
		var f: Dictionary = _stack.back()
		var list: Array = f.list
		if f.i >= list.size():
			if _end_of_list(f):
				break
			continue
		var b: CodeBlock = list[f.i]
		current = b
		steps_last += 1
		if _run_block(b, f, now):
			break
	_after_step(now)


func _frame(list: Array, kind: StringName, left: int = 0) -> Dictionary:
	return {"list": list, "i": 0, "kind": kind, "left": left, "until": -INF}


## What happens at the end of a frame's list. True if the step gives way there.
func _end_of_list(f: Dictionary) -> bool:
	match f.kind:
		&"start":
			_stack.pop_back()
			_stack.append(_frame(_program.forever, &"forever"))
			return false
		&"forever", &"while":
			# The while goes back to its own block, which checks the condition again next step.
			_stack.pop_back()
			return true
		&"repeat":
			f.left -= 1
			if f.left > 0:
				f.i = 0
			else:
				_stack.pop_back()
			return true
	_stack.pop_back()  # if: straight on
	return false


## Runs one block of frame `f`. True if the step gives way here.
func _run_block(b: CodeBlock, f: Dictionary, now: float) -> bool:
	match b.type:
		&"if":
			f.i += 1
			if _bool(b, 0, now):
				_stack.append(_frame(b.body, &"if"))
		&"if_else":
			f.i += 1
			_stack.append(_frame(b.body if _bool(b, 0, now) else b.else_body, &"if"))
		&"repeat":
			f.i += 1
			var n := int(BlockDefs.clamp_arg(b.type, 0, _number(b, 0, now)))
			if n > 0:
				_stack.append(_frame(b.body, &"repeat", n))
		&"while":
			if _bool(b, 0, now):
				_stack.append(_frame(b.body, &"while"))
			else:
				f.i += 1
		&"wait":
			if f.until == -INF:
				f.until = now + BlockDefs.clamp_arg(b.type, 0, _number(b, 0, now))
			if now < f.until - Reach.EPS:
				return true
			f.until = -INF
			f.i += 1
		&"var_set":
			f.i += 1
			if variables.has(b.var_name):
				variables[b.var_name] = _number(b, 0, now)
		&"var_add":
			f.i += 1
			if variables.has(b.var_name):
				variables[b.var_name] += _number(b, 0, now)
		&"show":
			f.i += 1
			_show(b, now)
		_:
			f.i += 1
			_run_part(b, now)
	return false


## Hole `i` of `b` as a number: an empty hole is its default or 0.
func _number(b: CodeBlock, i: int, now: float) -> float:
	var a: Variant = b.args[i] if i < b.args.size() else null
	if a == null:
		var spec := BlockDefs.arg_spec(b.type, i)
		return float(spec.default) if spec.get("default") != null else 0.0
	if a is CodeBlock:
		var v: Variant = _eval(a, now)
		return float(v) if not (v is bool) else (1.0 if v else 0.0)
	return float(a)


## Hole `i` of `b` as yes/no: an empty hole is no.
func _bool(b: CodeBlock, i: int, now: float) -> bool:
	var a: Variant = b.args[i] if i < b.args.size() else null
	if a is CodeBlock:
		var v: Variant = _eval(a, now)
		return v if v is bool else float(v) != 0.0
	return false


## The value of a value block: float or bool.
func _eval(b: CodeBlock, now: float) -> Variant:
	match b.type:
		&"lt":
			return _number(b, 0, now) < _number(b, 1, now)
		&"gt":
			return _number(b, 0, now) > _number(b, 1, now)
		&"eq":
			return absf(_number(b, 0, now) - _number(b, 1, now)) < 1e-6
		&"and":
			return _bool(b, 0, now) and _bool(b, 1, now)
		&"or":
			return _bool(b, 0, now) or _bool(b, 1, now)
		&"not":
			return not _bool(b, 0, now)
		&"add":
			return _number(b, 0, now) + _number(b, 1, now)
		&"sub":
			return _number(b, 0, now) - _number(b, 1, now)
		&"mul":
			return _number(b, 0, now) * _number(b, 1, now)
		&"var_get":
			return float(variables.get(b.var_name, 0.0))
	return _sense(b, now)


func _show(b: CodeBlock, now: float) -> void:
	var a: Variant = b.args[0] if not b.args.is_empty() else null
	var text := ""
	if a is CodeBlock:
		var v: Variant = _eval(a, now)
		text = ("sí" if v else "no") if v is bool else BlockDefs.number_text(float(v))
		if a.type == &"var_get":
			text = "%s = %s" % [a.var_name if a.var_name != "" else "?", text]
		elif BlockDefs.def(a.type).get("part_block", "") != "":
			text = "%s = %s" % [BlockShelf.label(_circuit, a), text]
	elif a != null:
		text = BlockDefs.number_text(float(a))
	else:
		text = "0"
	output.append(text)
	if output.size() > OUTPUT_LINES:
		output = output.slice(output.size() - OUTPUT_LINES)


## Before a step: the motor drives with the mobility part there is now, and works only while its plug
## is wired right.
func _before_step() -> void:
	if _drive != null:
		_drive.set_part(_circuit.part_of(&"mobility"))
		_drive.works = _circuit.works(&"mobility")


## After a step: a drill that is on keeps acting at its own rate (a buzzer keeps sounding by itself).
func _after_step(now: float) -> void:
	for slot in _drilling:
		if _drilling[slot]:
			_rig.use(slot, "taladro", _room, now)


## A sensor's reading; 0 or no if its part is missing, not wired right, or reads nothing.
func _sense(b: CodeBlock, now: float) -> Variant:
	var d := BlockDefs.def(b.type)
	var as_bool: bool = d.get("shape") == &"bool"
	var v: Variant = null
	if d.get("part_block", "") != "" and BlockShelf.state(_circuit, b) == &"ok":
		v = _rig.read(b.slot, d.part_block, _room, now)
	if as_bool:
		return v if v is bool else false
	return float(v) if (v is int or v is float) else 0.0


## An action block. One whose part is missing or not wired right does nothing.
func _run_part(b: CodeBlock, now: float) -> void:
	if BlockShelf.state(_circuit, b) != &"ok":
		return
	match b.type:
		&"servo":
			var angle := BlockDefs.clamp_arg(b.type, 0, _number(b, 0, now))
			var old: float = servo_angle.get(b.slot, 0.0)
			if absf(angle - old) >= SERVO_HIT_DEG:
				_rig.use(b.slot, "servo_angulo", _room, now)
			servo_angle[b.slot] = angle
		&"drill_on", &"drill_off":
			_drilling[b.slot] = b.type == &"drill_on"
		&"grip_open":
			_rig.use(b.slot, "pinza_abrir", _room, now)
		&"grip_close":
			_rig.use(b.slot, "pinza_cerrar", _room, now)
		&"shoot":
			_rig.use(b.slot, "disparar", _room, now)
		&"led_on", &"led_off":
			_rig.set_on(b.slot, "led", b.type == &"led_on", _room)
		&"buzzer_on":
			tone[b.slot] = BlockDefs.clamp_arg(b.type, 0, _number(b, 0, now))
			_rig.set_on(b.slot, "bocina", true, _room, tone[b.slot])
		&"buzzer_off":
			_rig.set_on(b.slot, "bocina", false, _room)
			tone.erase(b.slot)
		&"motor_forward", &"motor_back":
			var power := int(BlockDefs.clamp_arg(b.type, 0, _number(b, 0, now)))
			_drive.order(&"forward" if b.type == &"motor_forward" else &"back", power)
		&"motor_left", &"walk_left":
			_drive.order(&"left")
		&"motor_right", &"walk_right":
			_drive.order(&"right")
		&"motor_stop", &"walk_stop":
			_drive.order(&"stop")
		&"walk_forward":
			_drive.order(&"forward")
		&"walk_back":
			_drive.order(&"back")
