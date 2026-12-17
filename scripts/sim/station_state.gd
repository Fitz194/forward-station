extends RefCounted
## The station's layout, side-on. Pure rules: no nodes, no drawing.
##
## Cells are Vector2i(col, row). Rows -2 and -1 are decks above the spine,
## rows 1 and 2 are decks below it. The spine (row 0) runs under every column
## that holds a module and grows automatically as modules dock at its ends.

signal changed

const NONE := Vector2i(9999, 9999)
const DECK_ROWS: Array[int] = [-2, -1, 1, 2]
const MIN_COL := -12
const MAX_COL := 12
const MAX_MERGE := 3

var cells: Dictionary = {}  # Vector2i -> module id (String)


func setup_default() -> void:
	cells.clear()
	cells[Vector2i(0, -1)] = "command_deck"
	cells[Vector2i(1, -1)] = "triage_bay"
	cells[Vector2i(0, 1)] = "reactor"
	cells[Vector2i(1, 1)] = "life_support"
	changed.emit()


func is_occupied(cell: Vector2i) -> bool:
	return cells.has(cell)


func module_at(cell: Vector2i) -> String:
	return str(cells.get(cell, ""))


func module_count() -> int:
	return cells.size()


## Lowest and highest occupied column, as Vector2i(lo, hi).
func spine_span() -> Vector2i:
	if cells.is_empty():
		return Vector2i(0, 0)
	var lo := MAX_COL
	var hi := MIN_COL
	for key: Variant in cells.keys():
		var cell := key as Vector2i
		lo = mini(lo, cell.x)
		hi = maxi(hi, cell.x)
	return Vector2i(lo, hi)


## A free docking port: empty, on a deck row, inside the column limits, and either
## on an inner deck next to the spine (which can grow by one at each end) or on an
## outer deck stacked on an occupied inner cell.
func can_place(cell: Vector2i) -> bool:
	if cells.has(cell):
		return false
	if not DECK_ROWS.has(cell.y):
		return false
	if cell.x < MIN_COL or cell.x > MAX_COL:
		return false
	if absi(cell.y) == 1:
		if cells.is_empty():
			return true
		var span := spine_span()
		return cell.x >= span.x - 1 and cell.x <= span.y + 1
	var inner := Vector2i(cell.x, signi(cell.y))
	return cells.has(inner)


func place(cell: Vector2i, module_id: String) -> bool:
	if module_id.is_empty() or not can_place(cell):
		return false
	cells[cell] = module_id
	changed.emit()
	return true


func free_ports() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var span := spine_span()
	for row in DECK_ROWS:
		for col in range(span.x - 1, span.y + 2):
			var cell := Vector2i(col, row)
			if can_place(cell):
				out.append(cell)
	return out


## Side-by-side cells of the same module merge into one room, up to MAX_MERGE wide.
## Returns an Array of Dictionaries: {"id", "row", "col", "width"}.
func rooms() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in DECK_ROWS:
		var cols: Array[int] = []
		for key: Variant in cells.keys():
			var cell := key as Vector2i
			if cell.y == row:
				cols.append(cell.x)
		cols.sort()
		var i := 0
		while i < cols.size():
			var start: int = cols[i]
			var id := module_at(Vector2i(start, row))
			var width := 1
			while i + width < cols.size() and width < MAX_MERGE \
					and cols[i + width] == start + width \
					and module_at(Vector2i(start + width, row)) == id:
				width += 1
			out.append({"id": id, "row": row, "col": start, "width": width})
			i += width
	return out


## The room (merged run) that contains a cell, or an empty Dictionary.
func room_containing(cell: Vector2i) -> Dictionary:
	for room in rooms():
		var col: int = room["col"]
		var width: int = room["width"]
		if room["row"] == cell.y and cell.x >= col and cell.x < col + width:
			return room
	return {}
