extends CanvasLayer
## On-screen UI: the station banner, the resource bar, Oriel's lines, and the bottom
## panel (module details with staffing buttons, the requisition picker, or the crew
## roster). Built in code so it stays easy to edit. Reads the sim; never changes it.

const PixelArt := preload("res://scripts/view/pixel_art.gd")

signal module_chosen(module_id: String)
signal panel_closed
signal add_staff_pressed
signal remove_staff_pressed
signal roster_pressed
signal reset_confirmed

const ACCENT := Color(0.50, 0.82, 0.78, 1.0)
const TEXT := Color(0.92, 0.96, 1.0, 1.0)
const TEXT_QUIET := Color(0.62, 0.72, 0.80, 1.0)
const WARN := Color(1.0, 0.48, 0.45, 1.0)
const ORIEL_COLOUR := Color(0.96, 0.84, 0.55, 1.0)
const ORIEL_HOLD := 7.0
const ORIEL_MAX_LINES := 3
const NONE := Vector2i(9999, 9999)  # matches StationState.NONE
const PANEL_SHORT := -250.0
const PANEL_TALL := -470.0

var _catalog
var _oriel_box: VBoxContainer
var _oriel_lines: Array[Dictionary] = []  # {"label": Label, "t": float}
var _res: Dictionary = {}  # key -> Label
var _panel: PanelContainer
var _panel_title: Label
var _panel_body: Label
var _staff_row: HBoxContainer
var _picker_scroll: ScrollContainer
var _picker: HBoxContainer
var _roster_scroll: ScrollContainer
var _roster: VBoxContainer
var _reset_btn: Button
var _reset_armed := false
var _hint: Label
var mode := ""  # "", "module", "picker", "roster"


func setup(catalog, art = null) -> void:
	_catalog = catalog
	if art == null:
		art = PixelArt.new()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var theme := Theme.new()
	theme.default_font = PixelArt.pixel_font(false)
	theme.default_font_size = 18
	root.theme = theme
	add_child(root)

	# Banner, top left.
	var banner := VBoxContainer.new()
	banner.position = Vector2(24, 12)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(banner)
	banner.add_child(_label("DAWNWARD", 34, ACCENT))
	banner.add_child(_label("Aethori forward station  ·  The Fracture Wars", 16, TEXT_QUIET))

	# Resource bar and crew button, top right.
	var bar := HBoxContainer.new()
	bar.anchor_left = 1.0
	bar.anchor_right = 1.0
	bar.offset_left = -760.0
	bar.offset_right = -24.0
	bar.offset_top = 16.0
	bar.offset_bottom = 64.0
	bar.alignment = BoxContainer.ALIGNMENT_END
	bar.add_theme_constant_override("separation", 18)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)
	for key in ["power", "air", "rations", "crew", "morale"]:
		var l := _label("", 18, TEXT)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		bar.add_child(l)
		_res[key] = l
	var crew_btn := _button("Crew", ACCENT)
	crew_btn.custom_minimum_size = Vector2(110, 48)
	crew_btn.pressed.connect(func() -> void: roster_pressed.emit())
	bar.add_child(crew_btn)

	# Oriel's comms log, under the banner: her glyph and her latest few lines.
	var comms := HBoxContainer.new()
	comms.position = Vector2(24, 92)
	comms.add_theme_constant_override("separation", 12)
	comms.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(comms)
	var glyph := TextureRect.new()
	glyph.texture = art.sprite_texture("oriel")
	glyph.custom_minimum_size = art.sprite_size("oriel") * 0.75
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	comms.add_child(glyph)
	_oriel_box = VBoxContainer.new()
	_oriel_box.custom_minimum_size = Vector2(900, 0)
	_oriel_box.add_theme_constant_override("separation", 4)
	_oriel_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	comms.add_child(_oriel_box)

	# Controls hint, bottom left (hidden while the panel is open).
	_hint = _label("Drag to pan  ·  Pinch or scroll to zoom  ·  Tap a module to staff it, or a glowing port to dock one", 17, TEXT_QUIET)
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 24.0
	_hint.offset_right = 1240.0
	_hint.offset_top = -46.0
	_hint.offset_bottom = -16.0
	root.add_child(_hint)

	# Bottom panel.
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 16.0
	_panel.offset_right = -16.0
	_panel.offset_top = PANEL_SHORT
	_panel.offset_bottom = -16.0
	_panel.add_theme_stylebox_override("panel", _panel_style())
	_panel.visible = false
	root.add_child(_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)

	var head := HBoxContainer.new()
	col.add_child(head)
	_panel_title = _label("", 26, TEXT)
	_panel_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_panel_title)
	var close := _button("Close", ACCENT)
	close.custom_minimum_size = Vector2(130, 52)
	close.pressed.connect(_on_close_pressed)
	head.add_child(close)

	_panel_body = _label("", 19, TEXT_QUIET)
	_panel_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_panel_body)

	# Staffing buttons (module mode).
	_staff_row = HBoxContainer.new()
	_staff_row.add_theme_constant_override("separation", 12)
	col.add_child(_staff_row)
	var add := _button("+  Add crew", ACCENT)
	add.custom_minimum_size = Vector2(200, 60)
	add.pressed.connect(func() -> void: add_staff_pressed.emit())
	_staff_row.add_child(add)
	var remove := _button("-  Remove crew", TEXT_QUIET)
	remove.custom_minimum_size = Vector2(220, 60)
	remove.pressed.connect(func() -> void: remove_staff_pressed.emit())
	_staff_row.add_child(remove)

	# Requisition picker (picker mode).
	_picker_scroll = ScrollContainer.new()
	_picker_scroll.custom_minimum_size = Vector2(0, 84)
	_picker_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_picker_scroll)
	_picker = HBoxContainer.new()
	_picker.add_theme_constant_override("separation", 10)
	_picker_scroll.add_child(_picker)
	for id: String in _catalog.buildable_ids():
		var b := _button(_catalog.display_name(id), _catalog.color_of(id).lightened(0.25))
		b.custom_minimum_size = Vector2(200, 72)
		b.pressed.connect(_on_pick.bind(id))
		_picker.add_child(b)

	# Crew roster (roster mode).
	_roster_scroll = ScrollContainer.new()
	_roster_scroll.custom_minimum_size = Vector2(0, 250)
	_roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_roster_scroll)
	_roster = VBoxContainer.new()
	_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster.add_theme_constant_override("separation", 6)
	_roster_scroll.add_child(_roster)
	_reset_btn = _button("Start over", WARN)
	_reset_btn.custom_minimum_size = Vector2(260, 52)
	_reset_btn.pressed.connect(_on_reset_pressed)
	col.add_child(_reset_btn)

	_set_mode("")


func _process(delta: float) -> void:
	for i in range(_oriel_lines.size() - 1, -1, -1):
		var line: Dictionary = _oriel_lines[i]
		line["t"] = float(line["t"]) - delta
		var label: Label = line["label"]
		label.modulate.a = clampf(float(line["t"]) / 1.2, 0.0, 1.0)
		if float(line["t"]) <= 0.0:
			label.queue_free()
			_oriel_lines.remove_at(i)


## Oriel speaks at once. The newest line is brightest; older lines dim and fade.
func say(text: String) -> void:
	if _oriel_box == null:
		return
	var label := _label("ORIEL:  " + text, 21, ORIEL_COLOUR)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(900, 0)
	_oriel_box.add_child(label)
	_oriel_lines.append({"label": label, "t": ORIEL_HOLD})
	while _oriel_lines.size() > ORIEL_MAX_LINES:
		var old: Dictionary = _oriel_lines.pop_front()
		(old["label"] as Label).queue_free()
	for i in _oriel_lines.size():
		var l: Label = _oriel_lines[i]["label"]
		var newest := i == _oriel_lines.size() - 1
		l.add_theme_color_override("font_color", ORIEL_COLOUR if newest else ORIEL_COLOUR.darkened(0.35))
		if not newest:
			_oriel_lines[i]["t"] = minf(float(_oriel_lines[i]["t"]), ORIEL_HOLD * 0.6)


func update_resources(sim) -> void:
	var p_short: bool = sim.is_power_short()
	_set_res("power", "POWER %.1f/%d" % [sim.power_supply, int(sim.power_demand)], p_short)
	_set_res("air", "AIR %d/%d" % [sim.crew.size(), int(sim.air_capacity)], sim.is_air_short())
	var rates: Vector2 = sim.ration_rates()
	var arrow := "+" if rates.x >= rates.y else "-"
	_set_res("rations", "RATIONS %d %s" % [int(sim.rations), arrow], sim.rations < 20.0 and rates.x < rates.y)
	_set_res("crew", "CREW %d/%d" % [sim.crew.size(), sim.crew_cap()], false)
	var m: float = sim.average_morale()
	_set_res("morale", "MORALE %d" % int(m), m < 35.0)


func _set_res(key: String, text: String, warn: bool) -> void:
	var l: Label = _res[key]
	l.text = text
	l.add_theme_color_override("font_color", WARN if warn else TEXT)


# --- Panel modes ------------------------------------------------------------

func show_module(sim, room: Dictionary) -> void:
	var id := str(room["id"])
	var def: Dictionary = _catalog.get_def(id)
	var width := int(room.get("width", 1))
	var title := str(def.get("name", "Module"))
	if width > 1:
		title += "  ·  %d merged" % width
	_panel_title.text = title + "  ·  Level 1"
	var lines: Array[String] = [str(def.get("description", ""))]
	var slots: int = sim.room_slots(room)
	if slots > 0:
		var staff: Array = sim.room_staff(room)
		var role := str(def.get("role", ""))
		lines.append("Staff %d/%d  ·  best with: %s" % [staff.size(), slots, sim.role_name(role)])
		var names: Array[String] = []
		for c: Dictionary in staff:
			var state := "on break" if bool(c["on_break"]) else "tired %d%%" % int(c["fatigue"])
			names.append("%s (%s, %s)" % [c["name"], sim.role_name(str(c["role"])), state])
		if not names.is_empty():
			lines.append(", ".join(names))
	else:
		lines.append("No staff needed.")
	for cell: Vector2i in sim.room_cells(room):
		if not bool(sim.online.get(cell, true)):
			lines.append("Switched off: not enough power.")
			break
	_panel_body.text = "\n".join(lines)
	_staff_row.visible = slots > 0
	_set_mode("module")


func show_picker() -> void:
	_panel_title.text = "Requisition a module"
	_panel_body.text = "Pick a module for this port. The Conclave will send a tug to dock it."
	_picker_scroll.scroll_horizontal = 0
	_set_mode("picker")


func show_roster(sim) -> void:
	_panel_title.text = "Crew  ·  %d of %d" % [sim.crew.size(), sim.crew_cap()]
	_panel_body.text = "A new crew member arrives from the Conclave every 5 minutes while there are free bunks. Quarters add bunks."
	for child in _roster.get_children():
		child.queue_free()
	for c: Dictionary in sim.crew:
		var where := "Idle on the spine"
		var cell: Vector2i = c["assigned"]
		if bool(c["on_break"]):
			where = "On break"
		elif cell != NONE:
			where = "Working: " + _catalog.display_name(sim.layout.module_at(cell))
		var text := "%s  ·  %s, skill %d  ·  %s  ·  tired %d%%  ·  morale %d" % [
			c["name"], sim.role_name(str(c["role"])), int(c["skill"]), where,
			int(c["fatigue"]), int(c["morale"])]
		var l := _label(text, 18, sim.role_color(str(c["role"])).lightened(0.2))
		_roster.add_child(l)
	_reset_armed = false
	_reset_btn.text = "Start over"
	_set_mode("roster")


func hide_panel() -> void:
	_set_mode("")


func _set_mode(m: String) -> void:
	mode = m
	_panel.visible = m != ""
	_hint.visible = m == ""
	_staff_row.visible = _staff_row.visible and m == "module"
	_picker_scroll.visible = m == "picker"
	_roster_scroll.visible = m == "roster"
	_reset_btn.visible = m == "roster"
	_panel.offset_top = PANEL_TALL if m == "roster" else PANEL_SHORT


func _on_pick(id: String) -> void:
	module_chosen.emit(id)


func _on_close_pressed() -> void:
	hide_panel()
	panel_closed.emit()


func _on_reset_pressed() -> void:
	if not _reset_armed:
		_reset_armed = true
		_reset_btn.text = "Tap again to wipe the station"
		return
	_reset_armed = false
	_reset_btn.text = "Start over"
	hide_panel()
	reset_confirmed.emit()


# --- Small builders ---------------------------------------------------------

func _label(text: String, size: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	return l


func _button(text: String, colour: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", colour)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 1))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.12, 0.18, 1.0)
	normal.border_color = Color(colour.r, colour.g, colour.b, 0.8)
	normal.set_border_width_all(3)
	normal.set_corner_radius_all(0)
	normal.anti_aliasing = false
	normal.content_margin_left = 14.0
	normal.content_margin_right = 14.0
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.16, 0.24, 0.32, 1.0)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("pressed", pressed)
	return b


func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.07, 0.12, 0.94)
	sb.border_color = ACCENT
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(0)
	sb.anti_aliasing = false
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.6)
	sb.shadow_size = 0
	sb.shadow_offset = Vector2(4, 4)
	sb.content_margin_left = 20.0
	sb.content_margin_right = 20.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0
	return sb
