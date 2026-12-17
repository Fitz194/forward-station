extends Node2D
## Draws the station side-on from the sim state, and answers "what is under this point?".
## It never changes the state itself: main.gd does that.

signal dock_finished(cell: Vector2i, module_id: String)

const StationState := preload("res://scripts/sim/station_state.gd")

const CELL_W := 240.0
const CELL_H := 140.0
const GAP := 14.0
const SPINE_H := 56.0
const DOCK_TIME := 2.4

const SPACE_TINT := Color(0.04, 0.07, 0.12, 1.0)
const SPINE_FILL := Color(0.10, 0.16, 0.22, 1.0)
const SPINE_EDGE := Color(0.50, 0.82, 0.78, 0.9)
const TEXT := Color(0.92, 0.96, 1.0, 1.0)
const TEXT_QUIET := Color(0.62, 0.72, 0.80, 1.0)
const PORT_COLOUR := Color(0.50, 0.82, 0.78, 1.0)

var state  # station_state.gd instance (the layout)
var catalog  # module_catalog.gd instance
var sim  # station_sim.gd instance (crew, power, air)
var selected_cell := StationState.NONE
var highlight_port := StationState.NONE
var show_ports := true

var _time := 0.0
var _font: Font
var _stars := PackedVector2Array()
var _star_sizes := PackedFloat32Array()
var _star_phase := PackedFloat32Array()
var _dock: Dictionary = {}
var _crew_pos: Dictionary = {}  # crew id -> world position of their feet

const WALK_SPEED := 190.0
const SPINE_WALK_Y := SPINE_H * 0.5 - 8.0


func _ready() -> void:
	_font = ThemeDB.fallback_font
	var rng := RandomNumberGenerator.new()
	rng.seed = 1977
	for i in 420:
		_stars.append(Vector2(rng.randf_range(-5200.0, 5200.0), rng.randf_range(-3000.0, 3000.0)))
		_star_sizes.append(rng.randf_range(0.8, 2.6))
		_star_phase.append(rng.randf_range(0.0, TAU))


func _process(delta: float) -> void:
	_time += delta
	if not _dock.is_empty():
		_dock["t"] = float(_dock["t"]) + delta / DOCK_TIME
		if float(_dock["t"]) >= 1.0:
			var cell: Vector2i = _dock["cell"]
			var id: String = _dock["id"]
			_dock = {}
			dock_finished.emit(cell, id)
	if sim != null:
		_move_crew(delta)
	queue_redraw()


# --- Geometry ---------------------------------------------------------------

func row_top(row: int) -> float:
	var half := SPINE_H * 0.5
	if row == -1:
		return -half - GAP - CELL_H
	if row == -2:
		return -half - GAP - CELL_H - GAP - CELL_H
	if row == 1:
		return half + GAP
	if row == 2:
		return half + GAP + CELL_H + GAP
	return -half


func col_left(col: int) -> float:
	return col * (CELL_W + GAP)


func cell_rect(cell: Vector2i, width: int = 1) -> Rect2:
	return Rect2(col_left(cell.x), row_top(cell.y), width * CELL_W + (width - 1) * GAP, CELL_H)


func spine_rect() -> Rect2:
	var span: Vector2i = state.spine_span()
	var left := col_left(span.x) - GAP
	var right := col_left(span.y) + CELL_W + GAP
	return Rect2(left, -SPINE_H * 0.5, right - left, SPINE_H)


## The station's centre, for framing the camera.
func station_centre() -> Vector2:
	var r := spine_rect()
	return Vector2(r.position.x + r.size.x * 0.5, 0.0)


## Which deck cell is under a world point, or NONE.
func cell_at(world: Vector2) -> Vector2i:
	var col := floori(world.x / (CELL_W + GAP))
	for row in StationState.DECK_ROWS:
		var cell := Vector2i(col, row)
		if cell_rect(cell).has_point(world):
			return cell
	return StationState.NONE


# --- Docking animation ------------------------------------------------------

func start_dock(cell: Vector2i, module_id: String) -> void:
	var target := cell_rect(cell).position
	var span: Vector2i = state.spine_span()
	var from := Vector2(col_left(span.y + 5), target.y - 320.0)
	_dock = {"cell": cell, "id": module_id, "t": 0.0, "from": from, "to": target}


func is_docking() -> bool:
	return not _dock.is_empty()


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	if state == null or catalog == null:
		return
	_draw_stars()
	_draw_connectors()
	_draw_spine()
	if show_ports and not is_docking():
		_draw_ports()
	for room: Dictionary in state.rooms():
		_draw_room(room)
	if sim != null:
		_draw_crew()
	if is_docking():
		_draw_dock()


func _draw_stars() -> void:
	for i in _stars.size():
		var a := 0.35 + 0.35 * sin(_time * 1.3 + _star_phase[i])
		draw_circle(_stars[i], _star_sizes[i], Color(0.85, 0.9, 1.0, a))


func _draw_connectors() -> void:
	# Short access tubes from each deck room to the spine, or to the deck inside it.
	for key: Variant in state.cells.keys():
		var cell := key as Vector2i
		var r := cell_rect(cell)
		var x := r.position.x + r.size.x * 0.5 - 14.0
		var y0: float
		if cell.y < 0:
			y0 = r.end.y
		else:
			y0 = r.position.y - GAP
		draw_rect(Rect2(x, y0, 28.0, GAP), SPINE_FILL)


func _draw_spine() -> void:
	var r := spine_rect()
	_box(r, SPINE_FILL, SPINE_EDGE, 2, 16)
	var label := "SPINE  ·  corridors  ·  lifts  ·  power  ·  air"
	draw_string(_font, Vector2(r.position.x, r.position.y + SPINE_H * 0.5 + 7.0), label,
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20, TEXT_QUIET)
	# Lift cars sliding along the spine.
	for i in 3:
		var t := fposmod(_time * 0.07 + i * 0.33, 1.0)
		var x := r.position.x + 20.0 + (r.size.x - 60.0) * t
		draw_rect(Rect2(x, r.position.y + 8.0, 20.0, 8.0), Color(0.5, 0.82, 0.78, 0.8))


func _draw_ports() -> void:
	var pulse := 0.45 + 0.35 * sin(_time * 3.0)
	for cell: Vector2i in state.free_ports():
		var r := cell_rect(cell).grow(-6.0)
		var c := PORT_COLOUR
		var w := 2.0
		if cell == highlight_port:
			c = Color(1.0, 1.0, 1.0, 1.0)
			w = 4.0
			draw_rect(r, Color(0.5, 0.82, 0.78, 0.12))
		c.a = maxf(pulse, 0.25) if cell != highlight_port else 1.0
		_dashed_rect(r, c, w)
		draw_string(_font, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 8.0), "+  Free port",
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20, Color(c.r, c.g, c.b, c.a))


func _draw_room(room: Dictionary) -> void:
	var id := str(room["id"])
	var width: int = room["width"]
	var cell := Vector2i(int(room["col"]), int(room["row"]))
	var r := cell_rect(cell, width)
	var colour: Color = catalog.color_of(id)
	var fill := SPACE_TINT.lerp(colour, 0.16)
	var selected := false
	for k in width:
		if Vector2i(cell.x + k, cell.y) == selected_cell:
			selected = true
	var edge := colour if not selected else Color(1, 1, 1, 1)
	_box(r, fill, edge, 4 if selected else 2, 14)

	# Name and subtitle.
	draw_string(_font, Vector2(r.position.x, r.position.y + 34.0), catalog.display_name(id),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, TEXT)
	draw_string(_font, Vector2(r.position.x, r.position.y + 58.0), _room_subtitle(room),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, TEXT_QUIET)

	# Floor line the crew stand on.
	var floor_y := _floor_y(cell)
	draw_line(Vector2(r.position.x + 10.0, floor_y + 2.0), Vector2(r.end.x - 10.0, floor_y + 2.0),
			Color(colour.r, colour.g, colour.b, 0.35), 2.0)

	# Unpowered rooms go dark.
	if sim != null and _room_offline(room):
		draw_rect(r.grow(-2.0), Color(0.0, 0.0, 0.0, 0.55))
		var blink := 0.6 + 0.4 * sin(_time * 4.0)
		draw_string(_font, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 8.0), "NO POWER",
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22, Color(1.0, 0.45, 0.45, blink))


func _room_subtitle(room: Dictionary) -> String:
	var parts: Array[String] = []
	var width := int(room["width"])
	if width > 1:
		parts.append("%d merged" % width)
	if sim == null:
		parts.append("Level 1")
		return "  ·  ".join(parts)
	var slots: int = sim.room_slots(room)
	if slots > 0:
		parts.append("Staff %d/%d" % [sim.room_staff(room).size(), slots])
	var def: Dictionary = catalog.get_def(str(room["id"]))
	var p := float(def.get("power", 0)) * width
	if p > 0.0:
		var made := 0.0
		for cell: Vector2i in sim.room_cells(room):
			made += float(def.get("power", 0)) * sim.cell_efficiency(cell)
		parts.append("+%.1f power" % made)
	elif p < 0.0:
		parts.append("%d power" % int(p))
	if float(def.get("air", 0)) > 0.0:
		parts.append("air for %d" % int(float(def.get("air", 0)) * width))
	return "  ·  ".join(parts)


func _room_offline(room: Dictionary) -> bool:
	for cell: Vector2i in sim.room_cells(room):
		if not bool(sim.online.get(cell, true)):
			return true
	return false


func _floor_y(cell: Vector2i) -> float:
	return cell_rect(cell).end.y - 14.0


# --- Crew -------------------------------------------------------------------

## Where a crew member wants to stand right now.
func _crew_target(c: Dictionary) -> Vector2:
	var id := int(c["id"])
	var wander := sin(_time * (0.25 + 0.05 * float(id % 4)) + float(id) * 1.3)
	if bool(c["on_break"]):
		var bunk := _first_cell_of("crew_quarters")
		if bunk != StationState.NONE:
			var rq := cell_rect(bunk)
			return Vector2(rq.position.x + rq.size.x * (0.2 + 0.6 * fposmod(float(id) * 0.37, 1.0)), _floor_y(bunk))
		var sr := spine_rect()
		return Vector2(sr.position.x + 30.0 + fposmod(float(id) * 53.0, maxf(sr.size.x - 60.0, 1.0)), SPINE_WALK_Y)
	var cell: Vector2i = c["assigned"]
	if cell != StationState.NONE:
		var r := cell_rect(cell)
		var mates: Array = sim.staff_at(cell)
		var slot := 0
		for i in mates.size():
			if int(mates[i]["id"]) == id:
				slot = i
		var slots := maxi(sim.slots_of(cell), 1)
		var x := r.position.x + r.size.x * float(slot + 1) / float(slots + 1)
		return Vector2(x + wander * 22.0, _floor_y(cell))
	var spine := spine_rect()
	var half := maxf(spine.size.x * 0.5 - 40.0, 10.0)
	return Vector2(spine.position.x + spine.size.x * 0.5 + wander * half, SPINE_WALK_Y)


func _first_cell_of(module_id: String) -> Vector2i:
	for key: Variant in state.cells.keys():
		if state.module_at(key as Vector2i) == module_id:
			return key as Vector2i
	return StationState.NONE


## Crew walk to the spine, along it to the right door, then up or down to their room.
func _next_waypoint(p: Vector2, target: Vector2) -> Vector2:
	if absf(p.y - target.y) < 2.0:
		return target
	var target_cell := cell_at(target + Vector2(0.0, -20.0))
	var target_door := target.x
	if target_cell != StationState.NONE:
		target_door = cell_rect(target_cell).get_center().x
	if absf(p.y - SPINE_WALK_Y) < 2.0:
		if absf(p.x - target_door) > 2.0:
			return Vector2(target_door, SPINE_WALK_Y)
		return Vector2(target_door, target.y)
	var here := cell_at(p + Vector2(0.0, -20.0))
	var door := p.x
	if here != StationState.NONE:
		door = cell_rect(here).get_center().x
	if absf(p.x - door) > 2.0:
		return Vector2(door, p.y)
	return Vector2(door, SPINE_WALK_Y)


func _move_crew(delta: float) -> void:
	var alive := {}
	for c: Dictionary in sim.crew:
		var id := int(c["id"])
		alive[id] = true
		var target := _crew_target(c)
		if not _crew_pos.has(id):
			# New arrivals step off the left end of the spine.
			var sr := spine_rect()
			_crew_pos[id] = Vector2(sr.position.x + 16.0, SPINE_WALK_Y)
		var p: Vector2 = _crew_pos[id]
		var budget := WALK_SPEED * delta
		for _i in 4:
			if budget <= 0.0:
				break
			var next := _next_waypoint(p, target)
			var d := p.distance_to(next)
			if d <= budget:
				p = next
				budget -= d
				if p.distance_to(target) < 0.5:
					break
			else:
				p = p.move_toward(next, budget)
				budget = 0.0
		_crew_pos[id] = p
	for id: Variant in _crew_pos.keys():
		if not alive.has(id):
			_crew_pos.erase(id)


func _draw_crew() -> void:
	for c: Dictionary in sim.crew:
		var id := int(c["id"])
		if not _crew_pos.has(id):
			continue
		var p: Vector2 = _crew_pos[id]
		var colour: Color = sim.role_color(str(c["role"]))
		var bob := absf(sin(_time * 6.0 + float(id))) * 2.0
		if bool(c["on_break"]):
			bob = 0.0
			colour = colour.darkened(0.35)
		# Body, head, and a fatigue pip above tired crew.
		draw_rect(Rect2(p.x - 5.0, p.y - 16.0 - bob, 10.0, 16.0), colour)
		draw_circle(Vector2(p.x, p.y - 23.0 - bob), 6.0, Color(0.95, 0.97, 1.0, 0.95))
		if float(c["fatigue"]) > 75.0 and not bool(c["on_break"]):
			draw_circle(Vector2(p.x, p.y - 36.0 - bob), 3.0, Color(1.0, 0.7, 0.3, 0.9))
		if bool(c["on_break"]):
			draw_string(_font, Vector2(p.x + 6.0, p.y - 30.0), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, TEXT_QUIET)


func _draw_dock() -> void:
	var t := clampf(float(_dock["t"]), 0.0, 1.0)
	var e := t * t * (3.0 - 2.0 * t)  # smoothstep
	var from: Vector2 = _dock["from"]
	var to: Vector2 = _dock["to"]
	var pos := from.lerp(to, e)
	var id := str(_dock["id"])
	var colour: Color = catalog.color_of(id)
	var r := Rect2(pos, Vector2(CELL_W, CELL_H))
	var target := cell_rect(_dock["cell"]).grow(-6.0)

	# Target port glows while the tug lines up.
	_dashed_rect(target, Color(1, 1, 1, 0.5 + 0.5 * sin(_time * 8.0)), 3.0)

	# The module being towed.
	_box(r, SPACE_TINT.lerp(colour, 0.12), Color(colour.r, colour.g, colour.b, 0.9), 2, 14)
	draw_string(_font, Vector2(r.position.x, r.position.y + 38.0), catalog.display_name(id),
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, TEXT)
	draw_string(_font, Vector2(r.position.x, r.position.y + 64.0), "Inbound from the Conclave",
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, TEXT_QUIET)

	# The tug, on the right, pushing it in. It peels away at the end.
	var tug_off := Vector2(CELL_W + 26.0, CELL_H * 0.5 - 26.0) + Vector2(160.0, -80.0) * maxf(0.0, e - 0.85) / 0.15
	var tug := Rect2(pos + tug_off, Vector2(92.0, 52.0))
	_box(tug, Color(0.12, 0.18, 0.26, 1.0), Color(0.5, 0.82, 0.78, 1.0), 2, 10)
	draw_line(Vector2(r.end.x, r.position.y + CELL_H * 0.5), Vector2(tug.position.x, tug.position.y + 26.0),
			Color(0.5, 0.82, 0.78, 0.8), 3.0)
	var flame := 18.0 + 8.0 * sin(_time * 30.0)
	draw_rect(Rect2(tug.end.x, tug.position.y + 16.0, flame, 20.0), Color(0.55, 0.85, 1.0, 0.75))
	draw_string(_font, Vector2(tug.position.x, tug.position.y + 33.0), "TUG",
			HORIZONTAL_ALIGNMENT_CENTER, tug.size.x, 16, TEXT)


# --- Helpers ----------------------------------------------------------------

func _box(rect: Rect2, fill: Color, edge: Color, edge_w: int, radius: int) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.set_border_width_all(edge_w)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	draw_style_box(sb, rect)


func _dashed_rect(rect: Rect2, colour: Color, width: float) -> void:
	var a := rect.position
	var b := Vector2(rect.end.x, rect.position.y)
	var c := rect.end
	var d := Vector2(rect.position.x, rect.end.y)
	draw_dashed_line(a, b, colour, width, 14.0)
	draw_dashed_line(b, c, colour, width, 14.0)
	draw_dashed_line(c, d, colour, width, 14.0)
	draw_dashed_line(d, a, colour, width, 14.0)
