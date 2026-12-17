extends RefCounted
## The whole station simulation: layout, crew and resources, advanced in fixed steps.
## Pure rules: no nodes, no drawing. The view reads the public fields after each tick.
##
## Crew are Dictionaries so they save and load as plain JSON:
##   {"id": int, "name": String, "role": String, "skill": int (1-5),
##    "assigned": Vector2i (or StationState.NONE), "fatigue": float 0-100,
##    "morale": float 0-100, "on_break": bool}

const StationState := preload("res://scripts/sim/station_state.gd")
const ModuleCatalog := preload("res://scripts/sim/module_catalog.gd")

const SAVE_VERSION := 1
const NONE := StationState.NONE

const BASE_CREW_CAP := 6
const BASE_RATION_CAP := 200.0
const START_RATIONS := 150.0
const CONCLAVE_RATIONS_PER_S := 0.12  # steady supply convoys
const STORES_BONUS_PER_S := 0.08  # extra per fully staffed stores module
const RATIONS_PER_CREW_S := 0.02
const MESS_SAVING := 0.8  # a working mess makes rations go further

const FATIGUE_WORK_PER_S := 4.0 / 60.0  # about 25 minutes of work to exhaustion
const FATIGUE_REST_PER_S := 10.0 / 60.0  # on break
const FATIGUE_IDLE_PER_S := 5.0 / 60.0  # idle crew recover slowly
const BREAK_AT := 100.0
const BACK_AT := 30.0

const MORALE_BASE := 60.0
const MORALE_DRIFT_PER_S := 2.0 / 60.0
const LOW_MORALE := 25.0

const ARRIVAL_EVERY_S := 300.0
const OFFLINE_MAX_S := 8.0 * 3600.0
const OFFLINE_STEP_S := 10.0
const OFFLINE_MORALE_FLOOR := 40.0

const START_ROLES: Array[String] = ["officer", "engineer", "engineer", "engineer", "medic", "medic"]
const ARRIVAL_ROLES: Array[String] = ["engineer", "medic", "logistics", "security", "officer", "analyst"]

var layout  # StationState
var catalog  # ModuleCatalog
var crew: Array[Dictionary] = []
var rations := START_RATIONS
var time_s := 0.0
var messages: Array[String] = []  # lines for Oriel, drained by the view

# Derived by recompute(), read by the view.
var power_supply := 0.0
var power_demand := 0.0
var air_capacity := 0.0
var online: Dictionary = {}  # Vector2i -> bool

var _next_id := 1
var _arrival_timer := 0.0
var _names: Array = []
var _roles: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _was_power_short := false
var _was_air_short := false
var _was_hungry := false


func _init(module_catalog = null) -> void:
	catalog = module_catalog if module_catalog != null else ModuleCatalog.new()
	layout = StationState.new()
	_rng.seed = 4117
	_names = _load_json("res://data/crew_names.json").get("names", [])
	_roles = _load_json("res://data/roles.json").get("roles", {})


func new_game() -> void:
	layout.setup_default()
	crew.clear()
	_next_id = 1
	rations = START_RATIONS
	time_s = 0.0
	_arrival_timer = 0.0
	for role in START_ROLES:
		add_crew(role)
	for key: Variant in layout.cells.keys():
		auto_fill_cell(key as Vector2i)
	recompute()
	_was_power_short = false
	_was_air_short = false
	_was_hungry = false


# --- Crew -------------------------------------------------------------------

func add_crew(role: String) -> Dictionary:
	var crew_name := "Crew %d" % _next_id
	if not _names.is_empty():
		crew_name = str(_names[(_next_id - 1 + _rng.randi_range(0, 3)) % _names.size()])
	var c := {
		"id": _next_id,
		"name": crew_name,
		"role": role,
		"skill": _rng.randi_range(1, 3),
		"assigned": NONE,
		"fatigue": 0.0,
		"morale": MORALE_BASE,
		"on_break": false,
	}
	_next_id += 1
	crew.append(c)
	return c


func role_name(role: String) -> String:
	return str((_roles.get(role, {}) as Dictionary).get("name", role.capitalize()))


func role_color(role: String) -> Color:
	return Color.html(str((_roles.get(role, {}) as Dictionary).get("color", "#dddddd")))


func get_crew(id: int) -> Dictionary:
	for c in crew:
		if int(c["id"]) == id:
			return c
	return {}


func staff_at(cell: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in crew:
		if c["assigned"] == cell:
			out.append(c)
	return out


func idle_crew() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in crew:
		if c["assigned"] == NONE:
			out.append(c)
	return out


func is_working(c: Dictionary) -> bool:
	var cell: Vector2i = c["assigned"]
	return cell != NONE and not bool(c["on_break"]) and bool(online.get(cell, false))


func crew_cap() -> int:
	var cap := BASE_CREW_CAP
	for key: Variant in layout.cells.keys():
		cap += int(_def_at(key as Vector2i).get("crew_capacity", 0))
	return cap


func slots_of(cell: Vector2i) -> int:
	return int(_def_at(cell).get("slots", 0))


func preferred_role(cell: Vector2i) -> String:
	return str(_def_at(cell).get("role", ""))


func room_cells(room: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k in int(room.get("width", 1)):
		out.append(Vector2i(int(room["col"]) + k, int(room["row"])))
	return out


func room_slots(room: Dictionary) -> int:
	var total := 0
	for cell in room_cells(room):
		total += slots_of(cell)
	return total


func room_staff(room: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cell in room_cells(room):
		out.append_array(staff_at(cell))
	return out


## Assign the best idle crew member to the room. Returns false if the room is full
## or nobody is idle.
func add_staff_to_room(room: Dictionary) -> bool:
	var target := NONE
	for cell in room_cells(room):
		if staff_at(cell).size() < slots_of(cell):
			target = cell
			break
	if target == NONE:
		return false
	var role := preferred_role(target)
	var best: Dictionary = {}
	var best_score := -INF
	for c in idle_crew():
		var score := float(c["skill"]) - float(c["fatigue"]) * 0.02
		if str(c["role"]) == role:
			score += 10.0
		if score > best_score:
			best_score = score
			best = c
	if best.is_empty():
		return false
	best["assigned"] = target
	recompute()
	return true


func remove_staff_from_room(room: Dictionary) -> bool:
	var staff := room_staff(room)
	if staff.is_empty():
		return false
	staff[staff.size() - 1]["assigned"] = NONE
	recompute()
	return true


## Fill a cell's free slots with idle crew whose role matches it.
func auto_fill_cell(cell: Vector2i) -> void:
	var role := preferred_role(cell)
	if role.is_empty():
		return
	for c in idle_crew():
		if staff_at(cell).size() >= slots_of(cell):
			return
		if str(c["role"]) == role:
			c["assigned"] = cell


func on_module_docked(cell: Vector2i) -> void:
	auto_fill_cell(cell)
	recompute()


# --- Efficiency and power ---------------------------------------------------

func _worker_eff(c: Dictionary, role: String) -> float:
	var e := 0.75 + 0.05 * float(c["skill"])
	if str(c["role"]) == role:
		e += 0.15
	e -= 0.003 * float(c["fatigue"])
	if float(c["morale"]) < LOW_MORALE:
		e *= 0.7
	return maxf(e, 0.2)


## 0.4 with nobody working, about 1.0 fully staffed with matching roles.
func cell_efficiency(cell: Vector2i) -> float:
	var slots := slots_of(cell)
	if slots == 0:
		return 1.0
	var role := preferred_role(cell)
	var total := 0.0
	for c in staff_at(cell):
		if not bool(c["on_break"]):
			total += _worker_eff(c, role)
	return clampf(0.4 + 0.6 * total / float(slots), 0.4, 1.2)


func working_count(cell: Vector2i) -> int:
	var n := 0
	for c in staff_at(cell):
		if not bool(c["on_break"]):
			n += 1
	return n


## Works out power, which modules stay online, and air capacity.
## When power is short, the lowest-priority modules switch off first.
func recompute() -> void:
	online.clear()
	power_supply = 0.0
	power_demand = 0.0
	var consumers: Array[Dictionary] = []
	for key: Variant in layout.cells.keys():
		var cell := key as Vector2i
		var def := _def_at(cell)
		var p := float(def.get("power", 0))
		online[cell] = true
		if p > 0.0:
			power_supply += p * cell_efficiency(cell)
		elif p < 0.0:
			power_demand += -p
			consumers.append({"cell": cell, "need": -p, "priority": int(def.get("priority", 5))})
	consumers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["priority"]) < int(b["priority"]))
	var served := power_demand
	for entry in consumers:
		if served <= power_supply + 0.0001:
			break
		online[entry["cell"]] = false
		served -= float(entry["need"])
	air_capacity = 0.0
	for key: Variant in layout.cells.keys():
		var cell := key as Vector2i
		var air := float(_def_at(cell).get("air", 0))
		if air > 0.0 and bool(online[cell]):
			air_capacity += air * cell_efficiency(cell)


func is_power_short() -> bool:
	for key: Variant in online.keys():
		if not bool(online[key]):
			return true
	return false


func is_air_short() -> bool:
	return float(crew.size()) > air_capacity + 0.001


func ration_capacity() -> float:
	var cap := BASE_RATION_CAP
	for key: Variant in layout.cells.keys():
		cap += float(_def_at(key as Vector2i).get("ration_capacity", 0))
	return cap


func ration_rates() -> Vector2:
	## x = gain per second, y = use per second.
	var gain := CONCLAVE_RATIONS_PER_S
	var mess_working := false
	for key: Variant in layout.cells.keys():
		var cell := key as Vector2i
		if not bool(online.get(cell, false)):
			continue
		var id: String = layout.module_at(cell)
		if id == "stores":
			gain += STORES_BONUS_PER_S * (cell_efficiency(cell) - 0.4) / 0.6
		elif id == "mess" and working_count(cell) > 0:
			mess_working = true
	var use := RATIONS_PER_CREW_S * float(crew.size())
	if mess_working:
		use *= MESS_SAVING
	return Vector2(gain, use)


func has_working_module(module_id: String) -> bool:
	for key: Variant in layout.cells.keys():
		var cell := key as Vector2i
		if layout.module_at(cell) == module_id and bool(online.get(cell, false)) \
				and (slots_of(cell) == 0 or working_count(cell) > 0):
			return true
	return false


func average_morale() -> float:
	if crew.is_empty():
		return 0.0
	var total := 0.0
	for c in crew:
		total += float(c["morale"])
	return total / float(crew.size())


# --- Time -------------------------------------------------------------------

## Advance the station by dt seconds. Offline ticks use gentle rules: no warnings,
## and morale is never pushed below OFFLINE_MORALE_FLOOR.
func tick(dt: float, offline: bool = false) -> void:
	time_s += dt
	recompute()

	var air_short := is_air_short()
	var power_short := is_power_short()
	var rates := ration_rates()
	rations = clampf(rations + (rates.x - rates.y) * dt, 0.0, ration_capacity())
	var hungry := rations <= 0.0 and rates.y > rates.x

	var target := MORALE_BASE
	if has_working_module("mess"):
		target += 15.0
	if has_working_module("crew_quarters"):
		target += 10.0
	if air_short:
		target -= 25.0
	if hungry:
		target -= 15.0
	if power_short:
		target -= 10.0
	if offline:
		target = maxf(target, OFFLINE_MORALE_FLOOR)

	for c in crew:
		var fatigue := float(c["fatigue"])
		if bool(c["on_break"]):
			fatigue -= FATIGUE_REST_PER_S * dt
			if fatigue <= BACK_AT:
				c["on_break"] = false
		elif is_working(c):
			fatigue += FATIGUE_WORK_PER_S * dt * (1.5 if air_short else 1.0)
			if fatigue >= BREAK_AT:
				c["on_break"] = true
		else:
			fatigue -= FATIGUE_IDLE_PER_S * dt
		c["fatigue"] = clampf(fatigue, 0.0, 100.0)
		var morale := float(c["morale"])
		var step := MORALE_DRIFT_PER_S * dt
		morale = move_toward(morale, target, step)
		if offline:
			morale = maxf(morale, minf(float(c["morale"]), OFFLINE_MORALE_FLOOR))
		c["morale"] = clampf(morale, 0.0, 100.0)

	_arrival_timer += dt
	while _arrival_timer >= ARRIVAL_EVERY_S:
		_arrival_timer -= ARRIVAL_EVERY_S
		if crew.size() < crew_cap():
			_crew_arrives(offline)

	recompute()
	if not offline:
		_announce(power_short, air_short, hungry)
	_was_power_short = power_short
	_was_air_short = air_short
	_was_hungry = hungry


## Fast-forward after the app was closed or paused. Returns a summary for Oriel.
func catch_up(seconds: float) -> Dictionary:
	var total := clampf(seconds, 0.0, OFFLINE_MAX_S)
	var crew_before := crew.size()
	var rations_before := rations
	var left := total
	while left > 0.0:
		var step := minf(OFFLINE_STEP_S, left)
		tick(step, true)
		left -= step
	return {
		"seconds": total,
		"capped": seconds > OFFLINE_MAX_S,
		"arrivals": crew.size() - crew_before,
		"rations_change": rations - rations_before,
	}


func _crew_arrives(offline: bool) -> void:
	# Prefer a role that has an empty slot waiting for it.
	var wanted: Array[String] = []
	for key: Variant in layout.cells.keys():
		var cell := key as Vector2i
		var r := preferred_role(cell)
		if not r.is_empty() and r != "resonant" and staff_at(cell).size() < slots_of(cell):
			wanted.append(r)
	var role := ARRIVAL_ROLES[_rng.randi_range(0, ARRIVAL_ROLES.size() - 1)]
	if not wanted.is_empty():
		role = wanted[_rng.randi_range(0, wanted.size() - 1)]
	var c := add_crew(role)
	for key: Variant in layout.cells.keys():
		var cell := key as Vector2i
		if preferred_role(cell) == role and staff_at(cell).size() < slots_of(cell):
			c["assigned"] = cell
			break
	if not offline:
		messages.append("%s, %s, has arrived from the Conclave. I've found them a bunk." % [c["name"], role_name(role).to_lower()])


func _announce(power_short: bool, air_short: bool, hungry: bool) -> void:
	if power_short and not _was_power_short:
		messages.append("Power is short, Commander. I've switched off the least urgent modules. A reactor would help.")
	elif not power_short and _was_power_short:
		messages.append("Power is stable again. Everything's back online.")
	if air_short and not _was_air_short:
		messages.append("We have more lungs than air. Life support needs help, or fewer guests.")
	elif not air_short and _was_air_short:
		messages.append("Air is back within limits. Everyone may breathe normally.")
	if hungry and not _was_hungry:
		messages.append("The rations are gone. The crew are being very polite about it, for now.")


# --- Save data --------------------------------------------------------------

func to_dict() -> Dictionary:
	var cells: Array = []
	for key: Variant in layout.cells.keys():
		var cell := key as Vector2i
		cells.append([cell.x, cell.y, layout.module_at(cell)])
	var crew_out: Array = []
	for c in crew:
		var d := c.duplicate()
		var a: Vector2i = c["assigned"]
		d["assigned"] = [a.x, a.y]
		crew_out.append(d)
	return {
		"version": SAVE_VERSION,
		"time_s": time_s,
		"rations": rations,
		"next_id": _next_id,
		"arrival_timer": _arrival_timer,
		"cells": cells,
		"crew": crew_out,
	}


func from_dict(d: Dictionary) -> bool:
	if int(d.get("version", 0)) != SAVE_VERSION or not d.has("cells") or not d.has("crew"):
		return false
	layout.cells.clear()
	for entry: Variant in d["cells"]:
		var e := entry as Array
		var id := str(e[2])
		if catalog.has_module(id):
			layout.cells[Vector2i(int(e[0]), int(e[1]))] = id
	crew.clear()
	for entry: Variant in d["crew"]:
		var e := entry as Dictionary
		var a := e.get("assigned", [NONE.x, NONE.y]) as Array
		var cell := Vector2i(int(a[0]), int(a[1]))
		if cell != NONE and not layout.cells.has(cell):
			cell = NONE
		crew.append({
			"id": int(e.get("id", 0)),
			"name": str(e.get("name", "Crew")),
			"role": str(e.get("role", "engineer")),
			"skill": int(e.get("skill", 1)),
			"assigned": cell,
			"fatigue": float(e.get("fatigue", 0.0)),
			"morale": float(e.get("morale", MORALE_BASE)),
			"on_break": bool(e.get("on_break", false)),
		})
	time_s = float(d.get("time_s", 0.0))
	rations = float(d.get("rations", START_RATIONS))
	_next_id = int(d.get("next_id", crew.size() + 1))
	_arrival_timer = float(d.get("arrival_timer", 0.0))
	recompute()
	_was_power_short = is_power_short()
	_was_air_short = is_air_short()
	_was_hungry = false
	return true


# --- Helpers ----------------------------------------------------------------

func _def_at(cell: Vector2i) -> Dictionary:
	return catalog.get_def(layout.module_at(cell))


func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("StationSim: could not read %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("StationSim: bad JSON in %s" % path)
		return {}
	return parsed as Dictionary
