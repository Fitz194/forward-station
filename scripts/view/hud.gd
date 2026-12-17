extends CanvasLayer
## On-screen UI: the station banner, Oriel's lines, and the bottom panel that shows
## a selected module or the requisition picker. Built in code so it stays easy to edit.

signal module_chosen(module_id: String)
signal panel_closed

const ACCENT := Color(0.50, 0.82, 0.78, 1.0)
const TEXT := Color(0.92, 0.96, 1.0, 1.0)
const TEXT_QUIET := Color(0.62, 0.72, 0.80, 1.0)
const ORIEL_COLOUR := Color(0.96, 0.84, 0.55, 1.0)
const ORIEL_HOLD := 9.0

var _catalog
var _oriel: Label
var _oriel_timer := 0.0
var _panel: PanelContainer
var _panel_title: Label
var _panel_body: Label
var _picker_scroll: ScrollContainer
var _picker: HBoxContainer
var _hint: Label
var _count: Label


func setup(catalog) -> void:
	_catalog = catalog
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Banner, top left.
	var banner := VBoxContainer.new()
	banner.position = Vector2(24, 16)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(banner)
	banner.add_child(_label("DAWNWARD", 34, ACCENT))
	banner.add_child(_label("Aethori forward station  ·  The Fracture Wars", 18, TEXT_QUIET))

	# Module count, top right.
	_count = _label("", 18, TEXT_QUIET)
	_count.anchor_left = 1.0
	_count.anchor_right = 1.0
	_count.offset_left = -300.0
	_count.offset_right = -24.0
	_count.offset_top = 24.0
	_count.offset_bottom = 54.0
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_count)

	# Oriel's line, under the banner.
	_oriel = _label("", 22, ORIEL_COLOUR)
	_oriel.position = Vector2(24, 96)
	_oriel.size = Vector2(900, 64)
	_oriel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_oriel)

	# Controls hint, bottom left (hidden while the panel is open).
	_hint = _label("Drag to pan  ·  Pinch or scroll to zoom  ·  Tap a module, or a glowing port to dock one", 18, TEXT_QUIET)
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 24.0
	_hint.offset_right = 1240.0
	_hint.offset_top = -48.0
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
	_panel.offset_top = -250.0
	_panel.offset_bottom = -16.0
	_panel.add_theme_stylebox_override("panel", _panel_style())
	_panel.visible = false
	root.add_child(_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)

	var head := HBoxContainer.new()
	col.add_child(head)
	_panel_title = _label("", 28, TEXT)
	_panel_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_panel_title)
	var close := _button("Close", ACCENT)
	close.custom_minimum_size = Vector2(130, 56)
	close.pressed.connect(_on_close_pressed)
	head.add_child(close)

	_panel_body = _label("", 20, TEXT_QUIET)
	_panel_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_panel_body)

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


func _process(delta: float) -> void:
	if _oriel == null:
		return
	if _oriel_timer > 0.0:
		_oriel_timer -= delta
		_oriel.modulate.a = clampf(_oriel_timer / 1.5, 0.0, 1.0)


func say(text: String) -> void:
	_oriel.text = "ORIEL:  " + text
	_oriel.modulate.a = 1.0
	_oriel_timer = ORIEL_HOLD


func set_module_count(n: int) -> void:
	_count.text = "%d modules docked" % n


func show_module(def: Dictionary, width: int) -> void:
	var title := str(def.get("name", "Module"))
	if width > 1:
		title += "  ·  %d merged" % width
	_panel_title.text = title + "  ·  Level 1"
	_panel_body.text = "%s\nStaffed by: %s" % [str(def.get("description", "")), str(def.get("staff", "None"))]
	_picker_scroll.visible = false
	_open_panel()


func show_picker() -> void:
	_panel_title.text = "Requisition a module"
	_panel_body.text = "Pick a module for this port. The Conclave will send a tug to dock it."
	_picker_scroll.visible = true
	_picker_scroll.scroll_horizontal = 0
	_open_panel()


func hide_panel() -> void:
	_panel.visible = false
	_hint.visible = true


func _open_panel() -> void:
	_panel.visible = true
	_hint.visible = false


func _on_pick(id: String) -> void:
	module_chosen.emit(id)


func _on_close_pressed() -> void:
	hide_panel()
	panel_closed.emit()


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
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(10)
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
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 20.0
	sb.content_margin_right = 20.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0
	return sb
