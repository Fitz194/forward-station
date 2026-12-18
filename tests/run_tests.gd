extends SceneTree
## Headless unit tests for the simulation. Run with:
##   godot --headless --path . --script res://tests/run_tests.gd
## Exits with code 1 if any check fails. Failures also print as GitHub annotations.

const StationState := preload("res://scripts/sim/station_state.gd")
const ModuleCatalog := preload("res://scripts/sim/module_catalog.gd")
const StationSim := preload("res://scripts/sim/station_sim.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")
const StationView := preload("res://scripts/view/station_view.gd")
const PixelArt := preload("res://scripts/view/pixel_art.gd")

var _checks := 0
var _failures := 0


func _init() -> void:
	_test_catalog()
	_test_default_layout()
	_test_ports_and_spine()
	_test_outer_decks()
	_test_merging()
	_test_sim_new_game()
	_test_power_priority()
	_test_air_and_rations()
	_test_fatigue_and_breaks()
	_test_staffing()
	_test_arrivals()
	_test_save_round_trip()
	_test_offline_catch_up()
	_test_crew_reach_posts()
	_test_pixel_art()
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


# --- Milestone 3: crew and resources ----------------------------------------

func _fresh_sim():
	var sim = StationSim.new()
	sim.new_game()
	return sim


func _test_sim_new_game() -> void:
	var sim = _fresh_sim()
	_check(sim.crew.size() == 6, "new game starts with 6 crew")
	var working := 0
	for c: Dictionary in sim.crew:
		if c["assigned"] != StationState.NONE:
			working += 1
	_check(working == 6, "new game puts every starting crew member to work (%d working)" % working)
	_check(sim.power_supply >= sim.power_demand, "starting station has enough power (%.1f / %.1f)" % [sim.power_supply, sim.power_demand])
	_check(not sim.is_power_short(), "nothing is switched off at the start")
	_check(not sim.is_air_short(), "starting crew have enough air")
	var reactor_eff: float = sim.cell_efficiency(Vector2i(0, 1))
	_check(reactor_eff > 0.9, "a fully staffed reactor runs near full output (%.2f)" % reactor_eff)


func _test_power_priority() -> void:
	var sim = _fresh_sim()
	sim.layout.place(Vector2i(-1, 1), "resonant_berth")
	sim.layout.place(Vector2i(-1, -1), "fabricator")
	sim.layout.place(Vector2i(2, -1), "hangar")
	sim.layout.place(Vector2i(2, 1), "comms_intel")
	sim.recompute()
	_check(sim.power_demand > sim.power_supply, "extra modules push demand past supply")
	_check(sim.is_power_short(), "a power shortage is reported")
	_check(not bool(sim.online[Vector2i(-1, 1)]), "the lowest-priority module (Resonant berth) switches off first")
	_check(bool(sim.online[Vector2i(0, -1)]), "the command deck stays online")
	_check(bool(sim.online[Vector2i(1, 1)]), "life support stays online")
	_check(bool(sim.online[Vector2i(0, 1)]), "the reactor itself stays online")


func _test_air_and_rations() -> void:
	var sim = _fresh_sim()
	for i in 4:
		sim.add_crew("medic")
	sim.tick(1.0)
	_check(sim.is_air_short(), "10 crew on one life support is an air shortage")
	sim.rations = 0.0
	for i in 120:
		sim.tick(1.0)
	_check(sim.rations >= 0.0, "rations never go negative")
	_check(sim.rations <= sim.ration_capacity(), "rations never exceed capacity")
	var cap_before: float = sim.ration_capacity()
	sim.layout.place(Vector2i(2, -1), "stores")
	_check(is_equal_approx(sim.ration_capacity(), cap_before + 150.0), "a stores module adds 150 ration capacity")


func _test_fatigue_and_breaks() -> void:
	var sim = _fresh_sim()
	var worker: Dictionary = {}
	for c: Dictionary in sim.crew:
		if c["assigned"] != StationState.NONE:
			worker = c
			break
	worker["fatigue"] = 99.95
	sim.tick(2.0)
	_check(bool(worker["on_break"]), "an exhausted worker goes on break")
	_check(sim.working_count(worker["assigned"]) < sim.staff_at(worker["assigned"]).size(), "crew on break don't count as working")
	worker["fatigue"] = 30.1
	sim.tick(2.0)
	_check(not bool(worker["on_break"]), "a rested worker goes back to work")
	_check(worker["assigned"] != StationState.NONE, "a worker keeps their post through a break")


func _test_staffing() -> void:
	var sim = _fresh_sim()
	var room: Dictionary = sim.layout.room_containing(Vector2i(1, -1))  # triage bay
	var before: int = sim.room_staff(room).size()
	_check(sim.remove_staff_from_room(room), "staff can be removed from a module")
	_check(sim.room_staff(room).size() == before - 1, "removing staff frees a slot")
	_check(sim.idle_crew().size() >= 1, "removed crew become idle")
	_check(sim.add_staff_to_room(room), "idle crew can be added back")
	_check(sim.room_staff(room).size() == before, "adding staff fills the slot again")
	var full_room: Dictionary = sim.layout.room_containing(Vector2i(0, 1))  # reactor, 2/2
	_check(not sim.add_staff_to_room(full_room), "a full module refuses more staff")
	sim.layout.place(Vector2i(2, -1), "triage_bay")
	sim.add_crew("medic")
	sim.on_module_docked(Vector2i(2, -1))
	_check(sim.staff_at(Vector2i(2, -1)).size() == 1, "a newly docked module is filled from idle crew with the right role")


func _test_arrivals() -> void:
	var sim = _fresh_sim()
	sim.tick(301.0)
	_check(sim.crew.size() == 6, "no arrivals when every bunk is taken")
	sim.layout.place(Vector2i(2, -1), "crew_quarters")
	_check(sim.crew_cap() == 10, "quarters add 4 bunks")
	sim.tick(301.0)
	_check(sim.crew.size() == 7, "a new crew member arrives when there's a free bunk")
	var lines := " ".join(sim.messages)
	_check(lines.find("arrived") >= 0, "Oriel announces the arrival")


func _test_save_round_trip() -> void:
	var sim = _fresh_sim()
	sim.layout.place(Vector2i(2, -1), "brig")
	sim.tick(30.0)
	var text := JSON.stringify(sim.to_dict())
	var other = StationSim.new()
	var ok: bool = other.from_dict(JSON.parse_string(text))
	_check(ok, "a save loads back")
	_check(other.layout.cells.size() == sim.layout.cells.size(), "the layout survives a save")
	_check(other.layout.module_at(Vector2i(2, -1)) == "brig", "a docked module survives a save")
	_check(other.crew.size() == sim.crew.size(), "the crew survive a save")
	_check(other.crew[0]["assigned"] == sim.crew[0]["assigned"], "crew posts survive a save")
	_check(absf(other.rations - sim.rations) < 0.01, "rations survive a save")
	_check(not other.from_dict({"version": 999}), "a save from an unknown version is refused")
	var path := "user://test_save.json"
	_check(SaveGame.save(sim, path), "the save file can be written")
	var third = StationSim.new()
	var loaded: Dictionary = SaveGame.load_into(third, path)
	_check(bool(loaded["ok"]) and float(loaded["saved_unix"]) > 0.0, "the save file loads with its timestamp")
	SaveGame.delete(path)


func _test_offline_catch_up() -> void:
	var sim = _fresh_sim()
	sim.layout.place(Vector2i(2, -1), "crew_quarters")
	sim.layout.place(Vector2i(-1, -1), "resonant_berth")  # forces a power shortage
	sim.recompute()
	var summary: Dictionary = sim.catch_up(20.0 * 3600.0)
	_check(bool(summary["capped"]), "catch-up stops at 8 hours")
	_check(is_equal_approx(float(summary["seconds"]), 8.0 * 3600.0), "catch-up simulates exactly 8 hours")
	_check(int(summary["arrivals"]) == 4, "offline time fills free bunks (%d arrived)" % int(summary["arrivals"]))
	var lowest := 100.0
	for c: Dictionary in sim.crew:
		lowest = minf(lowest, float(c["morale"]))
	_check(lowest >= StationSim.OFFLINE_MORALE_FLOOR - 0.01, "offline time never drops morale below the floor (%.1f)" % lowest)
	_check(sim.messages.is_empty(), "offline time raises no warnings")


# --- Milestone 3 fixes and pixel art ----------------------------------------

func _test_crew_reach_posts() -> void:
	var sim = _fresh_sim()
	# An outer-deck module: crew used to bounce between the spine and the inner deck.
	sim.layout.place(Vector2i(0, -2), "brig")
	sim.layout.place(Vector2i(1, 2), "point_defence")
	sim.add_crew("security")
	sim.add_crew("security")
	sim.on_module_docked(Vector2i(0, -2))
	sim.on_module_docked(Vector2i(1, 2))
	var view = StationView.new()
	view.state = sim.layout
	view.catalog = sim.catalog
	view.sim = sim
	for i in 900:
		view._time += 0.05
		view._move_crew(0.05)
	var lost := 0
	for c: Dictionary in sim.crew:
		var cell: Vector2i = c["assigned"]
		if cell == StationState.NONE or bool(c["on_break"]):
			continue
		var p: Vector2 = view.crew_position(int(c["id"]))
		if not view.cell_rect(cell).grow(1.0).has_point(p):
			lost += 1
			print("::error title=Unit test failed::%s should be in %s but is at %s" % [c["name"], str(cell), str(p)])
	_check(lost == 0, "every working crew member ends up inside their own module (%d lost)" % lost)
	view.free()


func _test_pixel_art() -> void:
	var art = PixelArt.new()
	_check(art.px == 4, "art uses 4 world units per pixel")
	var cat = ModuleCatalog.new()
	for id: String in cat.order:
		var tex: ImageTexture = art.room_texture(id, cat.color_of(id))
		_check(tex != null and tex.get_width() == 60 and tex.get_height() == 34, "room art for %s is 60x34" % id)
	var crew_tex: ImageTexture = art.crew_texture(Color.RED, 1, 2, 1)
	_check(crew_tex != null and crew_tex.get_width() == 7 and crew_tex.get_height() == 12, "crew sprite is 7x12")
	_check(art.sprite_texture("tug").get_width() == 30, "tug sprite loads")
	_check(art.planet_texture(32).get_width() == 32, "planet renders")
	_check(PixelArt.pixel_font() != null, "pixel font loads")
