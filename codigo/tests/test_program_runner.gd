# ProgramRunner, the flow: on start once and then forever, one forever pass per step; loops give way at
# the end of each turn and an unmet wait gives way too; never more than 50 blocks in one step.
extends "res://tests/case_base.gd"


func _runner(p: Program) -> ProgramRunner:
	var c := Circuit.new(RobotBuild.new())
	var body := WorldBody.new()
	return ProgramRunner.new(p, c, RobotRig.new(c, body), RobotDrive.new(body, null), Room.new())


func _run(r: ProgramRunner, seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		r.run_step(i / 60.0)


func _set_var(name: String, value: float) -> CodeBlock:
	var b := CodeBlock.make(&"var_set")
	b.var_name = name
	b.args[0] = value
	return b


func _add(name: String, value: float) -> CodeBlock:
	var b := CodeBlock.make(&"var_add")
	b.var_name = name
	b.args[0] = value
	return b


func _op(type: StringName, a: Variant, b: Variant = null) -> CodeBlock:
	var o := CodeBlock.make(type)
	o.args[0] = a
	if o.args.size() > 1:
		o.args[1] = b
	return o


## forever: if (2 + 3 > 4) and not (1 = 2) → x = 1, else x = 2
func _if_program() -> Program:
	var p := Program.new()
	p.add_variable("x")
	var cond := CodeBlock.make(&"if_else")
	p.insert(p.forever, 0, [cond])
	p.put_value(cond, 0, _op(&"and", _op(&"gt", _op(&"add", 2.0, 3.0), 4.0), _op(&"not", _op(&"eq", 1.0, 2.0))))
	p.insert(cond.body, 0, [_set_var("x", 1)])
	p.insert(cond.else_body, 0, [_set_var("x", 2)])
	return p


## on start: while not (1 = 2), with nothing inside.
func _while_true_empty() -> Program:
	var p := Program.new()
	var w := CodeBlock.make(&"while")
	p.insert(p.on_start, 0, [w])
	p.put_value(w, 0, _op(&"not", _op(&"eq", 1.0, 2.0)))
	return p


func test_on_start_once_then_forever() -> void:
	var p := Program.new()
	p.add_variable("x")
	p.insert(p.on_start, 0, [_set_var("x", 100)])
	p.insert(p.forever, 0, [_add("x", 1)])
	var r := _runner(p)
	_run(r, 1.0)  # 60 steps
	assert_eq(r.variables["x"], 160.0, "on start once, then one forever pass per step")



func test_loops_yield_each_turn() -> void:
	var p := Program.new()
	p.add_variable("x")
	var rep := CodeBlock.make(&"repeat")
	p.put_value(rep, 0, 3.0)
	p.insert(p.on_start, 0, [rep])
	p.insert(rep.body, 0, [_add("x", 1)])
	var r := _runner(p)
	r.run_step(0.0)
	assert_eq(r.variables["x"], 1.0, "one turn per step")
	r.run_step(1.0 / 60.0)
	r.run_step(2.0 / 60.0)
	assert_eq(r.variables["x"], 3.0, "three turns")



func test_wait_pauses_without_blocking() -> void:
	var p := Program.new()
	p.add_variable("x")
	var w := CodeBlock.make(&"wait")
	p.put_value(w, 0, 0.5)
	p.insert(p.forever, 0, [w, _add("x", 1)])
	var r := _runner(p)
	_run(r, 1.0)  # ticks 0..59: the wait ends at tick 30, the next one at tick 61
	assert_eq(r.variables["x"], 1.0, "once in the first second")
	assert_eq(r.current, w, "waiting on the wait block")



func test_if_else_and_operators() -> void:
	# forever: if (2 + 3 > 4) and not (1 = 2) → x = 1, else x = 2
	var r := _runner(_if_program())
	r.run_step(0.0)
	assert_eq(r.variables["x"], 1.0, "true branch")



func test_empty_loops_do_not_hang() -> void:
	for p in [_while_true_empty(), Program.new()]:
		var r := _runner(p)
		for i in 3:
			r.run_step(i / 60.0)
		assert_true(r.steps_last <= 1, "an empty loop gives way every turn")



func test_long_programs_use_the_cap() -> void:
	var p := Program.new()
	p.add_variable("x")
	for i in 80:
		p.insert(p.on_start, i, [_add("x", 1)])
	var r := _runner(p)
	r.run_step(0.0)
	assert_eq(r.steps_last, ProgramRunner.MAX_STEPS, "50 blocks, then it waits")
	assert_eq(r.variables["x"], 50.0, "half way")
	r.run_step(1.0 / 60.0)
	assert_eq(r.variables["x"], 80.0, "the rest on the next step")



func test_show_lines() -> void:
	var p := Program.new()
	p.add_variable("puntos")
	var sh := CodeBlock.make(&"show")
	var g := CodeBlock.make(&"var_get")
	g.var_name = "puntos"
	p.put_value(sh, 0, g)
	var sh2 := CodeBlock.make(&"show")
	p.put_value(sh2, 0, 0.5)
	p.insert(p.on_start, 0, [_set_var("puntos", 5), sh, sh2])
	var r := _runner(p)
	r.run_step(0.0)
	assert_eq(r.output, PackedStringArray(["puntos = 5", "0,5"]), "monitor lines")
