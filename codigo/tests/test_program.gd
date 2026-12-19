# The program as data: what each block is (BlockDefs), the blocks themselves (CodeBlock) and the whole
# program (Program), and that it survives JSON, even odd or broken JSON.
extends "res://tests/case_base.gd"

var cat := PartCatalog.load_dir("res://data/parts")


## on_start: led_on extra_1; forever: if_else(lt(distance head, 20)) [motor_stop] [motor_forward 200].
func _sample() -> Program:
	var p := Program.new()
	p.on_start.append(CodeBlock.make(&"led_on", &"extra_1"))
	var cond := CodeBlock.make(&"if_else")
	var lt := CodeBlock.make(&"lt")
	lt.args[0] = CodeBlock.make(&"distance", &"head")
	lt.args[1] = 20.0
	cond.args[0] = lt
	cond.body.append(CodeBlock.make(&"motor_stop", &"mobility"))
	cond.else_body.append(CodeBlock.make(&"motor_forward", &"mobility"))
	p.forever.append(cond)
	return p


func test_every_part_block_has_types() -> void:
	for id in ["head_sonar", "head_pir", "head_ldr", "arm_servo", "arm_drill", "arm_gripper", "arm_launcher",
			"mobility_wheels", "mobility_tracks", "mobility_legs", "extra_led", "extra_buzzer"]:
		for pb in cat.get_part(id).blocks:
			var found := false
			for t in BlockDefs.DEFS:
				found = found or BlockDefs.def(t).part_block == pb
			assert_true(found, "%s has blocks for %s" % [id, pb])


func test_fits() -> void:
	assert_true(BlockDefs.fits(&"distance", &"number"), "sensor in a number hole")
	assert_false(BlockDefs.fits(&"distance", &"bool"), "not in a condition")
	assert_true(BlockDefs.fits(&"pir", &"any"), "show takes a yes/no")
	assert_false(BlockDefs.fits(&"lt", &"list"), "a condition is not an order")
	assert_true(BlockDefs.fits(&"if_else", &"list"), "if-else is an order")


func test_clamp_and_text() -> void:
	assert_eq(BlockDefs.clamp_arg(&"servo", 0, 200.0), 180.0, "servo max")
	assert_eq(BlockDefs.clamp_arg(&"repeat", 0, 2.6), 3.0, "repeat is whole")
	assert_eq(BlockDefs.number_text(0.5), "0,5", "decimal comma")
	assert_eq(BlockDefs.number_text(200.0), "200", "whole")


func test_round_trip() -> void:
	var p := _sample()
	var back := Program.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	assert_eq(back.to_dict(), p.to_dict(), "same program after JSON")
	assert_eq(back.forever[0].args[0].args[0].slot, &"head", "slot kept")


func test_odd_data_never_breaks() -> void:
	for d in [null, 3, "x", {}, {"version": 1, "forever": "no"}, {"version": 1, "forever": [{"type": "nope"}, {"type": "wait", "args": [999]}]}]:
		var p := Program.from_dict(d)
		assert_true(p != null, "always a program")
	var p := Program.from_dict({"version": 1, "forever": [{"type": "nope"}, {"type": "wait", "args": [999]}]})
	assert_eq(p.forever.size(), 1, "unknown dropped")
	assert_eq(p.forever[0].args[0], 60.0, "clamped on load")


func _counter(p: Program) -> Array:
	var n := [0]
	p.changed.connect(func() -> void: n[0] += 1)
	return n


func test_remove_one_takes_only_that_order() -> void:
	var p := Program.new()
	for i in 3:
		p.forever.append(CodeBlock.make(&"wait"))
	var a: CodeBlock = p.forever[0]
	var b: CodeBlock = p.forever[1]
	var c: CodeBlock = p.forever[2]
	var n := _counter(p)
	assert_true(p.remove_one(b), "removed")
	assert_eq(p.forever, [a, c], "only b: the ones below move up")
	assert_eq(n[0], 1, "changed once")


func test_remove_one_takes_what_it_holds() -> void:
	var p := Program.new()
	var si := CodeBlock.make(&"if")
	var w := CodeBlock.make(&"wait")
	si.body.append(w)
	var x := CodeBlock.make(&"wait")
	p.forever.append_array([si, x])
	assert_true(p.remove_one(si), "removed")
	assert_eq(p.forever, [x], "the if is gone, x stays")
	assert_true(p.place_of(w).is_empty(), "what it held went with it")


func test_remove_one_empties_a_value_hole() -> void:
	var p := Program.new()
	var si := CodeBlock.make(&"if")
	var lt := CodeBlock.make(&"lt")
	si.args[0] = lt
	p.forever.append(si)
	assert_true(p.remove_one(lt), "removed")
	assert_eq(si.args[0], null, "the hole is empty")
	assert_eq(p.forever, [si], "the if stays")


func test_remove_one_outside_the_program() -> void:
	var p := Program.new()
	var n := _counter(p)
	assert_false(p.remove_one(CodeBlock.make(&"wait")), "not in the program")
	assert_eq(n[0], 0, "no changed")
