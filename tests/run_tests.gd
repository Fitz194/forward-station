extends SceneTree
## Headless unit tests for the simulation. Run with:
##   godot --headless --path . --script res://tests/run_tests.gd
## Exits with code 1 if any check fails. Failures also print as GitHub annotations.

const StationState := preload("res://scripts/sim/station_state.gd")
const ModuleCatalog := preload("res://scripts/sim/module_catalog.gd")

var _checks := 0
var _failures := 0


func _init() -> void:
	_test_catalog()
	_test_default_layout()
	_test_ports_and_spine()
	_test_outer_decks()
	_test_merging()
	print("Tests: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL: " + msg)
		print("::error title=Unit test failed::" + msg)


func _test_catalog() -> void:
	var cat = ModuleCatalog.new()
	_check(cat.has_module("command_deck"), "catalog has the command deck")
	_check(cat.has_module("brig"), "catalog has the brig")
	_check(not cat.buildable_ids().has("command_deck"), "command deck is not buildable")
	_check(cat.buildable_ids().size() >= 10, "catalog has at least 10 buildable modules")
	_check(cat.color_of("reactor") != Color.BLACK, "reactor has a colour")
	for id: String in cat.order:
		var def: Dictionary = cat.get_def(id)
		_check(def.has("name") and def.has("description") and def.has("dock_line"),
				"module %s has name, description and dock_line" % id)


func _test_default_layout() -> void:
	var s = StationState.new()
	s.setup_default()
	_check(s.module_count() == 4, "default station has 4 modules")
	_check(s.module_at(Vector2i(0, -1)) == "command_deck", "command deck sits at (0, -1)")
	_check(s.spine_span() == Vector2i(0, 1), "default spine spans columns 0 to 1")


func _test_ports_and_spine() -> void:
	var s = StationState.new()
	s.setup_default()
	_check(s.can_place(Vector2i(2, -1)), "port right of the triage bay is free")
	_check(s.can_place(Vector2i(-1, 1)), "port left of the reactor is free")
	_check(not s.can_place(Vector2i(3, -1)), "two columns past the spine is not a port")
	_check(not s.can_place(Vector2i(0, -1)), "occupied cell is not a port")
	_check(not s.can_place(Vector2i(0, 0)), "the spine row is not a deck")
	_check(not s.place(Vector2i(5, 1), "stores"), "placing on a non-port fails")
	_check(s.place(Vector2i(2, -1), "stores"), "placing on a port works")
	_check(s.spine_span() == Vector2i(0, 2), "spine grows when a module docks at its end")
	_check(s.can_place(Vector2i(3, 1)), "spine growth opens a new port further out")
	_check(s.free_ports().has(Vector2i(3, -1)), "free_ports lists the new end port")


func _test_outer_decks() -> void:
	var s = StationState.new()
	s.setup_default()
	_check(s.can_place(Vector2i(0, -2)), "outer deck above an occupied inner cell is a port")
	_check(not s.can_place(Vector2i(2, -2)), "outer deck above an empty inner cell is not a port")
	_check(s.can_place(Vector2i(1, 2)), "outer deck below an occupied inner cell is a port")


func _test_merging() -> void:
	var s = StationState.new()
	s.setup_default()
	s.place(Vector2i(2, -1), "triage_bay")
	s.place(Vector2i(3, -1), "triage_bay")
	s.place(Vector2i(4, -1), "triage_bay")
	var merged: Dictionary = s.room_containing(Vector2i(2, -1))
	_check(int(merged.get("width", 0)) == 3, "three triage bays side by side merge into one room")
	_check(int(merged.get("col", -99)) == 1, "the merged room starts at the first triage bay")
	var extra: Dictionary = s.room_containing(Vector2i(4, -1))
	_check(int(extra.get("width", 0)) == 1, "a fourth matching module starts a new room")
	var cmd: Dictionary = s.room_containing(Vector2i(0, -1))
	_check(int(cmd.get("width", 0)) == 1, "different modules never merge")
