# Circuit: three legs per part (S, +, −), the battery wired to VIN and GND, where each leg goes,
# what is missing or wrong, and the current that really flows.
extends "res://tests/case_base.gd"

const BASIC := ["head_pir", "arm_servo", "board_basic", "battery_small", "mobility_wheels", "extra_led"]

var cat := PartCatalog.load_dir("res://data/parts")
var _count := 0


func _build(ids: Array = BASIC) -> RobotBuild:
	var b := RobotBuild.new()
	for id in ids:
		b.equip(cat.get_part(id))
	return b


## Battery right (+ VIN, − GND) and the part's + and − on their rails.
func _power(c: Circuit, slots: Array = []) -> void:
	c.wire(&"battery", &"plus", &"VIN")
	c.wire(&"battery", &"minus", &"GND")
	for slot in slots:
		c.wire(slot, &"plus", &"5V")
		c.wire(slot, &"minus", &"GND")


## Everything of the basic robot wired right.
func _all_right(c: Circuit) -> void:
	_power(c, [&"head", &"arm_left", &"arm_right", &"mobility", &"extra_1"])
	c.wire(&"head", &"s", &"D2")
	c.wire(&"arm_left", &"s", &"D3")
	c.wire(&"arm_right", &"s", &"D5")
	c.wire(&"mobility", &"s", &"D6")
	c.wire(&"extra_1", &"s", &"D7")


func test_plugs_and_legs() -> void:
	var c := Circuit.new(_build())
	assert_eq(c.plugs(), [&"head", &"arm_left", &"arm_right", &"mobility", &"extra_1", &"battery"] as Array[StringName], "plugs, battery last")
	assert_eq(c.legs_of(&"head"), [&"s", &"plus", &"minus"] as Array[StringName], "part legs")
	assert_eq(c.legs_of(&"battery"), [&"plus", &"minus"] as Array[StringName], "battery legs")
	assert_eq(c.legs_of(&"extra_2"), [] as Array[StringName], "empty plug has no legs")
	assert_eq(c.plug_name(&"battery"), "Batería chica", "battery name")
	for slot in c.plugs():
		assert_eq(c.status(slot), &"missing", "%s starts missing" % slot)


func test_wire_ok() -> void:
	var c := Circuit.new(_build())
	c.changed.connect(func() -> void: _count += 1)
	_count = 0
	assert_true(c.wire(&"head", &"s", &"D2"), "S on D2")
	assert_eq(_count, 1, "one changed")
	assert_eq(c.dest_of(&"head", &"s"), &"D2", "dest")
	c.wire(&"head", &"plus", &"5V")
	c.wire(&"head", &"minus", &"GND")
	assert_eq(c.status(&"head"), &"ok", "head ok")
	assert_false(c.powered(), "battery not wired yet")
	assert_false(c.works(&"head"), "no power, no work")
	_power(c)
	assert_true(c.powered(), "powered")
	assert_true(c.works(&"head"), "head works")
	assert_eq(c.power_text(), "", "no power warning")


func test_missing_texts() -> void:
	var c := Circuit.new(_build())
	assert_eq(c.missing_texts(), [
		"Ojo PIR: faltan S, + y −",
		"Brazo (izq.): faltan S, + y −",
		"Brazo (der.): faltan S, + y −",
		"Ruedas: faltan S, + y −",
		"Linterna: faltan S, + y −",
		"Batería chica: faltan + y −",
	] as Array[String], "all missing")
	c.wire(&"head", &"s", &"D2")
	c.wire(&"head", &"plus", &"5V")
	assert_eq(c.missing_texts()[0], "Ojo PIR: falta −", "one leg left")
	c.wire(&"mobility", &"minus", &"GND")
	assert_eq(c.missing_texts()[3], "Ruedas: faltan S y +", "two legs left")


func test_every_wrong_is_allowed_and_explained() -> void:
	var c := Circuit.new(_build())
	assert_true(c.wire(&"head", &"plus", &"GND"), "+ on GND allowed")
	assert_eq(c.leg_status(&"head", &"plus"), &"wrong", "wrong leg")
	assert_eq(c.status(&"head"), &"wrong", "wrong plug")
	assert_eq(c.wrong_texts(), ["Ojo PIR: + en GND, va en 5V"] as Array[String], "+ text")
	c.unwire(&"head", &"plus")
	c.wire(&"arm_left", &"s", &"D2")
	assert_eq(c.wrong_texts(), ["Brazo (izq.): S en D2, va en un pin PWM (D3~, D5~, D6~, D9~)"] as Array[String], "S text")
	c.unwire(&"arm_left", &"s")
	c.wire(&"extra_1", &"s", &"5V")
	c.wire(&"extra_1", &"minus", &"D4")
	assert_eq(c.wrong_texts(), [
		"Linterna: S en 5V, va en cualquier pin de la placa",
		"Linterna: − en D4, va en GND",
	] as Array[String], "S on a rail, − on a pin")
	c.unwire(&"extra_1", &"s")
	c.unwire(&"extra_1", &"minus")
	c.wire(&"battery", &"plus", &"5V")
	assert_eq(c.wrong_texts(), ["Batería chica: + en 5V, va en VIN"] as Array[String], "battery text")


func test_board_without_that_kind() -> void:
	var b := _build()
	b.equip(cat.get_part("head_ldr"))
	var bare := cat.get_part("board_basic").duplicate()
	bare.pin_layout = PackedStringArray(["D2", "D3~", "D4", "D5~", "D6~", "D7", "D9~", "D10~"])
	b.equip(bare)
	var c := Circuit.new(b)
	c.wire(&"head", &"s", &"D2")
	assert_eq(c.wrong_texts(), ["Ojo de luz: esta placa no tiene pines analógicos"] as Array[String], "no analog pin")


func test_pin_holds_one_leg() -> void:
	var c := Circuit.new(_build())
	c.wire(&"head", &"s", &"D2")
	c.wire(&"extra_1", &"s", &"D2")
	assert_eq(c.dest_of(&"head", &"s"), &"", "head lost D2")
	assert_eq(c.legs_on(&"D2"), [[&"extra_1", &"s"]], "only the newcomer")
	c.wire(&"battery", &"plus", &"VIN")
	c.wire(&"head", &"plus", &"VIN")
	assert_eq(c.dest_of(&"battery", &"plus"), &"", "VIN holds one leg too")
	c.wire(&"extra_1", &"s", &"D7")
	assert_eq(c.legs_on(&"D2"), [], "moving frees the old pin")


func test_rails_hold_many() -> void:
	var c := Circuit.new(_build())
	_power(c, [&"head", &"arm_left", &"arm_right"])
	assert_eq(c.legs_on(&"GND").size(), 4, "battery and three parts on GND")
	assert_eq(c.legs_on(&"5V"), [[&"head", &"plus"], [&"arm_left", &"plus"], [&"arm_right", &"plus"]], "5V in plug order")


func test_wire_refused() -> void:
	var c := Circuit.new(_build())
	c.changed.connect(func() -> void: _count += 1)
	_count = 0
	assert_false(c.wire(&"head", &"s", &"D13"), "no such pin")
	assert_false(c.wire(&"head", &"tail", &"D2"), "no such leg")
	assert_false(c.wire(&"battery", &"s", &"D2"), "the battery has no S")
	assert_false(c.wire(&"extra_2", &"s", &"D2"), "empty plug")
	assert_eq(_count, 0, "nothing changed")
	assert_eq(c.legs_on(&"D2"), [], "D2 free")


func test_no_power_nothing_works() -> void:
	var c := Circuit.new(_build())
	_all_right(c)
	assert_true(c.works(&"head"), "works with power")
	c.unwire(&"battery", &"minus")
	assert_false(c.powered(), "half a battery")
	assert_eq(c.power_text(), "La placa no tiene energía: conecta la batería (+ a VIN, − a GND)", "power text")
	assert_eq(c.current_ma(), 0, "nothing flows")
	for slot in c.plugs():
		assert_false(c.works(slot), "%s off" % slot)
	c.wire(&"battery", &"minus", &"VIN")
	c.wire(&"battery", &"plus", &"GND")
	assert_false(c.powered(), "battery the wrong way round")
	assert_eq(Circuit.new(_build(["head_pir", "board_basic"])).power_text(), "", "no battery: the builder warns")


func test_current_counts_only_working() -> void:
	var c := Circuit.new(_build())
	_power(c)
	assert_eq(c.current_ma(), 40, "only the board")
	_all_right(c)
	assert_eq(c.current_ma(), 40 + 10 + 150 + 150 + 200 + 20, "everything")
	assert_eq(c.max_ma(), 800, "battery max")
	c.wire(&"arm_right", &"s", &"D2")  # wrong, and takes D2 from the head
	assert_eq(c.current_ma(), 40 + 150 + 200 + 20, "head and right arm off")


func test_swapped_part_keeps_wires_and_rechecks() -> void:
	var b := _build()
	var c := Circuit.new(b)
	_power(c, [&"head"])
	c.wire(&"head", &"s", &"D2")
	assert_eq(c.status(&"head"), &"ok", "PIR ok")
	b.equip(cat.get_part("head_ldr"))
	assert_eq(c.dest_of(&"head", &"s"), &"D2", "keeps D2")
	assert_eq(c.dest_of(&"head", &"plus"), &"5V", "keeps +")
	assert_eq(c.status(&"head"), &"wrong", "LDR needs analog")
	assert_eq(c.wrong_texts(), ["Ojo de luz: S en D2, va en un pin analógico (A0)"] as Array[String], "text")


func test_board_removed_drops_wires() -> void:
	var b := _build()
	var c := Circuit.new(b)
	_all_right(c)
	b.unequip(&"board")
	assert_true(c.board().dests().is_empty(), "no destinations")
	for slot in c.plugs():
		for leg in c.legs_of(slot):
			assert_eq(c.dest_of(slot, leg), &"", "%s %s unwired" % [slot, leg])
	assert_false(c.powered(), "no power")
	assert_eq(c.current_ma(), 0, "nothing flows")


func test_extra_removed_then_added_starts_unwired() -> void:
	var b := _build()
	var c := Circuit.new(b)
	c.wire(&"extra_1", &"s", &"D7")
	c.wire(&"extra_1", &"plus", &"5V")
	b.unequip(&"extra_1")
	assert_false(c.plugs().has(&"extra_1"), "gone")
	assert_eq(c.legs_on(&"5V"), [], "its + left the rail")
	b.equip(cat.get_part("extra_buzzer"))
	assert_eq(c.dest_of(&"extra_1", &"s"), &"", "the newcomer starts unwired")


func test_arms_removed_free_their_pins() -> void:
	var b := _build()
	var c := Circuit.new(b)
	c.wire(&"arm_left", &"s", &"D3")
	c.wire(&"arm_right", &"s", &"D5")
	b.unequip(&"arms")
	assert_false(c.plugs().has(&"arm_left"), "left gone")
	assert_eq(c.legs_on(&"D3") + c.legs_on(&"D5"), [], "pins free")


## Complete: powered and every plug right. Empty no; all right yes; one wrong wire no.
func test_is_complete() -> void:
	var c := Circuit.new(_build())
	assert_false(c.is_complete(), "nothing wired")
	_all_right(c)
	assert_true(c.is_complete(), "all right")
	c.wire(&"head", &"minus", &"5V")
	assert_false(c.is_complete(), "one wrong wire")
