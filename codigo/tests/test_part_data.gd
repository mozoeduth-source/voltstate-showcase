# PartData: what a part is. own_stats(): the part's own stats that are not 0, in the panel's order.
extends "res://tests/case_base.gd"


func test_own_stats() -> void:
	var p := PartData.new()
	p.health = 10
	p.defense = 3
	assert_eq(p.own_stats(), [{"stat": &"health", "value": 10}, {"stat": &"defense", "value": 3}], "only the ones not 0, in order")
	assert_eq(PartData.new().own_stats(), [], "none")


## own_stats() is a typed Array[Dictionary], as its interface says.
func test_own_stats_typed() -> void:
	var p := PartData.new()
	assert_eq(p.own_stats().get_typed_builtin(), TYPE_DICTIONARY, "Array[Dictionary]")


## What the real component does, with its values at the part's level and a decimal comma.
func test_real_text() -> void:
	var cat := PartCatalog.load_dir("res://data/parts")
	var want := {
		"head_pir": "Alcance 7 m · cono 110° · 2 lecturas/s",
		"head_sonar": "Alcance 4 m · cono 15° · 10 lecturas/s",
		"head_ldr": "Toda la sala · 5 lecturas/s",
		"arm_servo": "Alcance 1 m · golpe 10 · picado 2 · 1 por s",
		"arm_drill": "Alcance 1 m · golpe 6 · picado 3 · 4 por s",
		"arm_gripper": "Alcance 1 m · golpe 4 · carga 2 · 1 por s",
		"arm_launcher": "Alcance 5 m · disparo 15 · 1 cada 2 s",
		"extra_led": "Ilumina 3 m a la redonda",
		"extra_buzzer": "Se oye a 8 m",
		"mobility_wheels": "3 m/s · suelo liso",
		"mobility_tracks": "1,5 m/s · liso y escombros · empuja rocas",
		"mobility_legs": "2 m/s · liso, escombros y escalones",
		"board_basic": "",
		"battery_small": "",
	}
	for id in want:
		assert_eq(cat.get_part(id).real_text(), want[id], id)


func test_real_text_at_level() -> void:
	var sonar: PartData = PartCatalog.load_dir("res://data/parts").get_part("head_sonar").duplicate()
	sonar.level = 3
	assert_eq(sonar.real_text(), "Alcance 6 m · cono 15° · 15 lecturas/s", "x1.5")
