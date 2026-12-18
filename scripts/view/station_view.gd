extends Node2D
## Draws the station side-on in pixel art from the sim, and answers "what is under
## this point?". It never changes the sim itself: main.gd does that.
## One art pixel is PX world units; everything snaps to that grid.

signal dock_finished(cell: Vector2i, module_id: String)

const StationState := preload("res://scripts/sim/station_state.gd")
const PixelArt := preload("res://scripts/view/pixel_art.gd")

const PX := 4.0
const CELL_W := 240.0  # 60 art px
const CELL_H := 136.0  # 34 art px
const GAP := 16.0  # 4 art px
const SPINE_H := 56.0  # 14 art px
const FLOOR_ROW := 30.0  # art row the crew stand on, inside a room
const SPINE_WALK_Y := -SPINE_H * 0.5 + 12.0 * PX
const DOCK_TIME := 2.4
const WALK_SPEED := 150.0
const LABEL_SIZE := 16
const STAR_TILE := 1024.0

const TEXT := Color(0.92, 0.96, 1.0, 1.0)
const TEXT_QUIET := Color(0.62, 0.72, 0.80, 1.0)
const WARN := Color(1.0, 0.45, 0.45, 1.0)

var state  # station_state.gd instance (the layout)
var catalog  # module_catalog.gd instance
var sim  # station_sim.gd instance (crew, power, air)
var art  # pixel_art.gd instance
var selected_cell := StationState.NONE
var highlight_port := StationState.NONE
var show_ports := true

var _time := 0.0
var _font: Font
var _stars: Array[Dictionary] = []  # one star tile, repeated
var _dock: Dictionary = {}
var _walkers: Dictionary = {}  # crew id -> {"pos", "key", "path", "dist", "face"}


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if art == null:
		art = PixelArt.new()
	_font = PixelArt.pixel_font(false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1977
	for i in 70:
		_stars.append({
			"p": Vector2(rng.randf_range(0.0, STAR_TILE), rng.randf_range(0.0, STAR_TILE)).snapped(Vector2(PX, PX)),
			"big": rng.randf() < 0.12,
			"phase": rng.randf_range(0.0, TAU),
			"bright": rng.randf() < 0.35,
		})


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


func station_centre() -> Vector2:
	var r := spine_rect()
	return Vector2(r.position.x + r.size.x * 0.5, 0.0)


func floor_y(cell: Vector2i) -> float:
	return row_top(cell.y) + FLOOR_ROW * PX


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
	_draw_background()
	_draw_shafts()
	_draw_spine()
	if show_ports and not is_docking():
		_draw_ports()
	for room: Dictionary in state.rooms():
		_draw_room(room)
	if sim != null:
		_draw_crew()
	for room: Dictionary in state.rooms():
		_draw_room_labels(room)
	if is_docking():
		_draw_dock()


func _camera_centre() -> Vector2:
	var cam := get_viewport().get_camera_2d()
	return cam.get_screen_center_position() if cam != null else Vector2.ZERO


func _view_rect() -> Rect2:
	var cam := get_viewport().get_camera_2d()
	var size := get_viewport().get_visible_rect().size
	var z := cam.zoom.x if cam != null else 1.0
	var half := size * 0.5 / z
	return Rect2(_camera_centre() - half, half * 2.0)


func _draw_background() -> void:
	var centre := _camera_centre()
	var view := _view_rect()
	# Far stars drift slowly with the camera (parallax), tiled so they never run out.
	var drift := centre * 0.85
	var base_rect := Rect2(view.position - drift, view.size)
	var tx0 := floori(base_rect.position.x / STAR_TILE)
	var ty0 := floori(base_rect.position.y / STAR_TILE)
	var tx1 := floori(base_rect.end.x / STAR_TILE)
	var ty1 := floori(base_rect.end.y / STAR_TILE)
	var star: Color = art.col("star")
	var star2: Color = art.col("star2")
	for ty in range(ty0, ty1 + 1):
		for tx in range(tx0, tx1 + 1):
			var origin := Vector2(tx * STAR_TILE, ty * STAR_TILE) + drift
			for s: Dictionary in _stars:
				var p: Vector2 = (origin + s["p"]).snapped(Vector2(PX, PX))
				var on := sin(_time * 1.1 + float(s["phase"])) > -0.6
				var c := star if bool(s["bright"]) and on else star2
				if not on and not bool(s["bright"]):
					c = c.darkened(0.4)
				var size := PX * (2.0 if bool(s["big"]) else 1.0)
				draw_rect(Rect2(p, Vector2(size, size)), c)
	# A gas giant hangs far behind the station.
	var planet: Texture2D = art.planet_texture(96)
	var ppos := (Vector2(700.0, -900.0) + centre * 0.9).snapped(Vector2(PX, PX))
	draw_texture_rect(planet, Rect2(ppos, Vector2(96, 96) * PX), false)


func _draw_shafts() -> void:
	# Access shafts from each deck room to the spine, or to the deck inside it.
	var hull1: Color = art.col("hull1")
	var hull3: Color = art.col("hull3")
	var teal: Color = art.col("teal")
	for key: Variant in state.cells.keys():
		var cell := key as Vector2i
		var r := cell_rect(cell)
		var x := r.get_center().x - 3.0 * PX
		var y0 := r.end.y if cell.y < 0 else r.position.y - GAP
		draw_rect(Rect2(x, y0, 6.0 * PX, GAP), hull1)
		draw_rect(Rect2(x, y0, PX, GAP), hull3)
		draw_rect(Rect2(x + 5.0 * PX, y0, PX, GAP), hull3)
		if int(_time * 2.0 + cell.x) % 2 == 0:
			draw_rect(Rect2(x + 2.0 * PX, y0 + PX, PX, PX), teal)


func _draw_spine() -> void:
	var r := spine_rect()
	var hull0: Color = art.col("hull0")
	var hull1: Color = art.col("hull1")
	var hull2: Color = art.col("hull2")
	var hull3: Color = art.col("hull3")
	draw_rect(r.grow(PX), hull0)
	draw_rect(r, hull1)
	draw_rect(Rect2(r.position.x, r.position.y, r.size.x, PX), hull3)
	draw_rect(Rect2(r.position.x, r.position.y + 12.0 * PX, r.size.x, PX), hull3)
	draw_rect(Rect2(r.position.x, r.position.y + 13.0 * PX, r.size.x, PX), hull2)
	# Ceiling lights, chasing along the spine.
	var teal: Color = art.col("teal")
	var n := int(r.size.x / (8.0 * PX))
	var lit := int(_time * 6.0) % 12
	for i in n:
		var c := teal if (i % 12) != lit else Color.WHITE
		draw_rect(Rect2(r.position.x + (2.0 + i * 8.0) * PX, r.position.y + 2.0 * PX, PX, PX), c)
	# Lift cars sliding along the rail.
	for i in 2:
		var t := fposmod(_time * 0.05 + i * 0.5, 1.0)
		var x := snappedf(r.position.x + 4.0 * PX + (r.size.x - 14.0 * PX) * t, PX)
		draw_rect(Rect2(x, r.position.y + 4.0 * PX, 6.0 * PX, 2.0 * PX), art.col("silver"))
		draw_rect(Rect2(x + PX, r.position.y + 4.0 * PX, PX, PX), teal)


func _draw_ports() -> void:
	var teal: Color = art.col("teal")
	var march := int(_time * 8.0)
	for cell: Vector2i in state.free_ports():
		var r := cell_rect(cell).grow(-2.0 * PX)
		var hot := cell == highlight_port
		var c := Color.WHITE if hot else teal
		if hot:
			draw_rect(r, Color(teal.r, teal.g, teal.b, 0.15))
		# Marching pixel dashes around the edge.
		var w := int(r.size.x / PX)
		var h := int(r.size.y / PX)
		for i in w:
			if (i + march) % 4 < 2:
				draw_rect(Rect2(r.position.x + i * PX, r.position.y, PX, PX), c)
				draw_rect(Rect2(r.end.x - (i + 1) * PX, r.end.y - PX, PX, PX), c)
		for j in h:
			if (j + march) % 4 < 2:
				draw_rect(Rect2(r.end.x - PX, r.position.y + j * PX, PX, PX), c)
				draw_rect(Rect2(r.position.x, r.end.y - (j + 1) * PX, PX, PX), c)
		# A pixel "+" in the middle.
		var m := r.get_center().snapped(Vector2(PX, PX))
		var a := 1.0 if hot else 0.55 + 0.45 * sin(_time * 3.0)
		var pc := Color(c.r, c.g, c.b, a)
		draw_rect(Rect2(m.x - PX, m.y - 4.0 * PX, 2.0 * PX, 8.0 * PX), pc)
		draw_rect(Rect2(m.x - 4.0 * PX, m.y - PX, 8.0 * PX, 2.0 * PX), pc)
		_text(Vector2(r.position.x, m.y + 9.0 * PX), "FREE PORT", LABEL_SIZE, pc, r.size.x)


func _draw_room(room: Dictionary) -> void:
	var id := str(room["id"])
	var width := int(room["width"])
	var cell := Vector2i(int(room["col"]), int(room["row"]))
	var r := cell_rect(cell, width)
	var accent: Color = catalog.color_of(id)
	var tokens: Dictionary = art.room_tokens(accent)

	# Hull frame: dark outer edge, lighter inner trim (white when selected).
	var selected := false
	for k in width:
		if Vector2i(cell.x + k, cell.y) == selected_cell:
			selected = true
	draw_rect(r.grow(2.0 * PX), art.col("hull0"))
	draw_rect(r.grow(PX), Color.WHITE if selected else art.col("hull3"))

	# Interiors, one texture per cell; the gaps between merged cells become room.
	var tex: Texture2D = art.room_texture(id, accent)
	for k in width:
		var cr := cell_rect(Vector2i(cell.x + k, cell.y))
		draw_texture_rect(tex, cr, false)
		if k < width - 1:
			var gx := cr.end.x
			draw_rect(Rect2(gx, r.position.y, GAP, CELL_H), tokens["$wall"])
			draw_rect(Rect2(gx, r.position.y, GAP, 3.0 * PX), art.col("hull1"))
			draw_rect(Rect2(gx, r.position.y + 30.0 * PX, GAP, 4.0 * PX), art.col("hull2"))
			draw_rect(Rect2(gx, r.position.y + 30.0 * PX, GAP, PX), art.col("hull3"))

	# Running lights on the top corners blink in the module's colour.
	var on := int(_time * 1.5 + cell.x * 0.7) % 2 == 0
	var light: Color = accent if on else accent.darkened(0.6)
	draw_rect(Rect2(r.position.x - PX, r.position.y - 2.0 * PX, PX, PX), light)
	draw_rect(Rect2(r.end.x, r.position.y - 2.0 * PX, PX, PX), light)

	# Unpowered rooms go dark.
	if sim != null and _room_offline(room):
		draw_rect(r, Color(0.0, 0.0, 0.0, 0.62))
		if int(_time * 2.0) % 2 == 0:
			_text(Vector2(r.position.x, r.get_center().y + 6.0), "NO POWER", 24, WARN, r.size.x)


func _draw_room_labels(room: Dictionary) -> void:
	var id := str(room["id"])
	var width := int(room["width"])
	var cell := Vector2i(int(room["col"]), int(room["row"]))
	var r := cell_rect(cell, width)
	var accent: Color = catalog.color_of(id)
	# Name plate riveted to the top of the hull frame.
	var label := str(catalog.display_name(id)).to_upper()
	var tw := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x
	var plate := Rect2(r.position.x + 2.0 * PX, r.position.y - 3.0 * PX, snappedf(tw + 4.0 * PX, PX), 5.0 * PX)
	draw_rect(plate.grow(PX), art.col("hull0"))
	draw_rect(plate, accent.lerp(art.col("hull1"), 0.65))
	draw_rect(Rect2(plate.position, Vector2(PX, plate.size.y)), accent)
	_text(Vector2(plate.position.x + 2.0 * PX, plate.position.y + 4.0 * PX), label, LABEL_SIZE, TEXT)
	# Status plate at the bottom: staff and power.
	var status := _room_status(room)
	if status.is_empty():
		return
	var sw := _font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x
	var splate := Rect2(r.end.x - snappedf(sw + 6.0 * PX, PX), r.end.y - 2.0 * PX, snappedf(sw + 4.0 * PX, PX), 5.0 * PX)
	draw_rect(splate.grow(PX), art.col("hull0"))
	draw_rect(splate, art.col("hull1"))
	_text(Vector2(splate.position.x + 2.0 * PX, splate.position.y + 4.0 * PX), status, LABEL_SIZE, TEXT_QUIET)


func _room_status(room: Dictionary) -> String:
	if sim == null:
		return ""
	var parts: Array[String] = []
	var width := int(room["width"])
	var slots: int = sim.room_slots(room)
	if slots > 0:
		parts.append("STAFF %d/%d" % [sim.room_staff(room).size(), slots])
	var def: Dictionary = catalog.get_def(str(room["id"]))
	var p := float(def.get("power", 0))
	if p > 0.0:
		var made := 0.0
		for c: Vector2i in sim.room_cells(room):
			made += p * sim.cell_efficiency(c)
		parts.append("+%.1f PWR" % made)
	elif p < 0.0:
		parts.append("%d PWR" % int(p * width))
	var air := float(def.get("air", 0))
	if air > 0.0:
		var made_air := 0.0
		for c: Vector2i in sim.room_cells(room):
			made_air += air * sim.cell_efficiency(c)
		parts.append("AIR %d" % int(made_air))
	return "  ".join(parts)


func _room_offline(room: Dictionary) -> bool:
	for cell: Vector2i in sim.room_cells(room):
		if not bool(sim.online.get(cell, true)):
			return true
	return false


# --- Crew -------------------------------------------------------------------

## Where a crew member wants to stand, and a key that changes when their post does.
func _crew_goal(c: Dictionary) -> Dictionary:
	var id := int(c["id"])
	var wander := sin(_time * (0.22 + 0.05 * float(id % 4)) + float(id) * 1.3)
	if bool(c["on_break"]):
		var bunk := _first_cell_of("crew_quarters")
		if bunk != StationState.NONE:
			var rq := cell_rect(bunk)
			var bx := rq.position.x + rq.size.x * (0.2 + 0.6 * fposmod(float(id) * 0.37, 1.0))
			return {"key": "break:%s" % str(bunk), "pos": Vector2(bx, floor_y(bunk)), "cell": bunk}
		var sr := spine_rect()
		var sx := sr.position.x + 8.0 * PX + fposmod(float(id) * 53.0, maxf(sr.size.x - 16.0 * PX, 1.0))
		return {"key": "break:spine", "pos": Vector2(sx, SPINE_WALK_Y), "cell": StationState.NONE}
	var cell: Vector2i = c["assigned"]
	if cell != StationState.NONE:
		var r := cell_rect(cell)
		var mates: Array = sim.staff_at(cell)
		var slot := 0
		for i in mates.size():
			if int(mates[i]["id"]) == id:
				slot = i
		var slots := maxi(sim.slots_of(cell), 1)
		var x := r.position.x + r.size.x * float(slot + 1) / float(slots + 1) + wander * 14.0
		return {"key": "post:%s" % str(cell), "pos": Vector2(x, floor_y(cell)), "cell": cell}
	var spine := spine_rect()
	var half := maxf(spine.size.x * 0.5 - 10.0 * PX, 10.0)
	return {"key": "idle", "pos": Vector2(spine.get_center().x + wander * half, SPINE_WALK_Y), "cell": StationState.NONE}


func _first_cell_of(module_id: String) -> Vector2i:
	for key: Variant in state.cells.keys():
		if state.module_at(key as Vector2i) == module_id:
			return key as Vector2i
	return StationState.NONE


## A fixed route: walk to this room's door, through the shaft to the spine, along the
## spine to the next door, then into the room. Built once each time the post changes,
## so crew heading for an outer deck no longer turn back halfway.
func _route(from: Vector2, goal: Vector2, goal_cell: Vector2i) -> Array:
	var path: Array = []
	if absf(from.y - goal.y) < 1.0:
		path.append(goal)
		return path
	var on_spine := absf(from.y - SPINE_WALK_Y) < 1.0
	if not on_spine:
		var here := cell_at(from + Vector2(0.0, -4.0 * PX))
		var door_x := from.x
		if here != StationState.NONE:
			door_x = cell_rect(here).get_center().x
		path.append(Vector2(door_x, from.y))
		path.append(Vector2(door_x, SPINE_WALK_Y))
	var goal_door := goal.x
	if goal_cell != StationState.NONE:
		goal_door = cell_rect(goal_cell).get_center().x
	path.append(Vector2(goal_door, SPINE_WALK_Y))
	if absf(goal.y - SPINE_WALK_Y) >= 1.0:
		path.append(Vector2(goal_door, goal.y))
	path.append(goal)
	return path


func _move_crew(delta: float) -> void:
	var alive := {}
	for c: Dictionary in sim.crew:
		var id := int(c["id"])
		alive[id] = true
		var goal := _crew_goal(c)
		var goal_pos: Vector2 = goal["pos"]
		if not _walkers.has(id):
			var sr := spine_rect()
			_walkers[id] = {"pos": Vector2(sr.position.x + 4.0 * PX, SPINE_WALK_Y), "key": "", "path": [], "dist": 0.0, "face": 1.0}
		var w: Dictionary = _walkers[id]
		var p: Vector2 = w["pos"]
		if str(w["key"]) != str(goal["key"]):
			w["key"] = goal["key"]
			w["path"] = _route(p, goal_pos, goal["cell"])
		var path: Array = w["path"]
		if path.is_empty():
			path.append(goal_pos)
		# The last waypoint follows the goal, so crew keep pottering about at their post.
		if path.size() == 1:
			path[0] = goal_pos
		var budget := WALK_SPEED * delta
		while budget > 0.0 and not path.is_empty():
			var next: Vector2 = path[0]
			var d := p.distance_to(next)
			if absf(next.x - p.x) > 0.5:
				w["face"] = signf(next.x - p.x)
			if d <= budget:
				p = next
				budget -= d
				w["dist"] = float(w["dist"]) + d
				if path.size() > 1:
					path.pop_front()
				else:
					break
			else:
				p = p.move_toward(next, budget)
				w["dist"] = float(w["dist"]) + budget
				budget = 0.0
		w["path"] = path
		w["pos"] = p
	for id: Variant in _walkers.keys():
		if not alive.has(id):
			_walkers.erase(id)


## Where the view has drawn a crew member (for tests and debugging).
func crew_position(id: int) -> Vector2:
	if _walkers.has(id):
		return (_walkers[id] as Dictionary)["pos"]
	return Vector2.INF


func _draw_crew() -> void:
	var size: Vector2 = art.crew_size()
	for c: Dictionary in sim.crew:
		var id := int(c["id"])
		if not _walkers.has(id):
			continue
		var w: Dictionary = _walkers[id]
		var raw: Vector2 = w["pos"]
		var p := raw.snapped(Vector2(PX, PX))
		var uniform: Color = sim.role_color(str(c["role"]))
		if bool(c["on_break"]):
			uniform = uniform.darkened(0.35)
		var path: Array = w["path"]
		var moving := path.size() > 1 or (not path.is_empty() and (path[0] as Vector2).distance_to(raw) > 2.0)
		var frame := 0
		if moving:
			frame = int(float(w["dist"]) / (3.0 * PX)) % 2
		var tex: Texture2D = art.crew_texture(uniform, id, id * 7 + 3, frame)
		var pos := Vector2(p.x - snappedf(size.x * 0.5, PX), p.y - size.y)
		if float(w["face"]) < 0.0:
			draw_set_transform(Vector2(pos.x + size.x, pos.y), 0.0, Vector2(-1.0, 1.0))
			draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_texture_rect(tex, Rect2(pos, size), false)
		if float(c["fatigue"]) > 75.0 and not bool(c["on_break"]):
			draw_rect(Rect2(p.x, pos.y - 3.0 * PX, PX, PX), art.col("amber"))
		if bool(c["on_break"]):
			_text(Vector2(p.x + 2.0 * PX, pos.y - PX), "z", LABEL_SIZE, TEXT_QUIET)


func _draw_dock() -> void:
	var t := clampf(float(_dock["t"]), 0.0, 1.0)
	var e := t * t * (3.0 - 2.0 * t)
	var from: Vector2 = _dock["from"]
	var to: Vector2 = _dock["to"]
	var pos := from.lerp(to, e).snapped(Vector2(PX, PX))
	var id := str(_dock["id"])
	var accent: Color = catalog.color_of(id)
	var r := Rect2(pos, Vector2(CELL_W, CELL_H))
	var target := cell_rect(_dock["cell"])
	# The port flashes while the tug lines up.
	if int(_time * 6.0) % 2 == 0:
		draw_rect(target.grow(PX), Color(1, 1, 1, 0.25))
	# The module being towed: frame and interior, a little dimmed.
	draw_rect(r.grow(2.0 * PX), art.col("hull0"))
	draw_rect(r.grow(PX), art.col("hull3"))
	draw_texture_rect(art.room_texture(id, accent), r, false, Color(0.8, 0.85, 0.95, 1.0))
	_text(Vector2(r.position.x, r.position.y - 4.0 * PX), str(catalog.display_name(id)).to_upper() + "  INBOUND", LABEL_SIZE, TEXT, r.size.x)
	# The tug on the right, tethered; it peels away at the end.
	var tug_size: Vector2 = art.sprite_size("tug")
	var peel := maxf(0.0, e - 0.85) / 0.15
	var tug_pos := (Vector2(r.end.x + 8.0 * PX, r.get_center().y - tug_size.y * 0.5) + Vector2(160.0, -90.0) * peel).snapped(Vector2(PX, PX))
	var tether_y := snappedf(r.get_center().y, PX)
	var x := r.end.x
	while x < tug_pos.x:
		draw_rect(Rect2(x, tether_y, PX, PX), art.col("teal"))
		x += 2.0 * PX
	draw_texture_rect(art.sprite_texture("tug"), Rect2(tug_pos, tug_size), false)
	if int(_time * 12.0) % 2 == 0:
		draw_rect(Rect2(tug_pos.x + tug_size.x, tug_pos.y + 3.0 * PX, PX, PX), art.col("glass"))
		draw_rect(Rect2(tug_pos.x + tug_size.x, tug_pos.y + 8.0 * PX, PX, PX), art.col("glass"))


# --- Helpers ----------------------------------------------------------------

## Text with its baseline at pos.y; centred in width when width > 0.
func _text(pos: Vector2, text: String, size: int, colour: Color, width: float = -1.0) -> void:
	var align := HORIZONTAL_ALIGNMENT_CENTER if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(_font, pos.snapped(Vector2(PX * 0.5, PX * 0.5)), text, align, width, size, colour)
