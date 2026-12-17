extends Node2D
## Wires the sim to the view: builds the station, camera and HUD, turns taps into
## selections or requisitions, and commits a module to the state when its tug docks.

const StationState := preload("res://scripts/sim/station_state.gd")
const ModuleCatalog := preload("res://scripts/sim/module_catalog.gd")
const StationView := preload("res://scripts/view/station_view.gd")
const CameraRig := preload("res://scripts/view/camera_rig.gd")
const Hud := preload("res://scripts/view/hud.gd")

const WELCOME := "Welcome aboard Dawnward, Commander. I'm Oriel. Tap a glowing port and I'll ask the Conclave for a module."

var state
var catalog
var view
var cam
var hud
var _pending_port := StationState.NONE


func _ready() -> void:
	catalog = ModuleCatalog.new()
	state = StationState.new()
	state.setup_default()

	view = StationView.new()
	view.state = state
	view.catalog = catalog
	add_child(view)
	view.dock_finished.connect(_on_dock_finished)

	cam = CameraRig.new()
	add_child(cam)
	cam.make_current()
	cam.position = view.station_centre()
	cam.set_zoom_level(0.75)
	cam.tapped.connect(_on_tapped)

	hud = Hud.new()
	add_child(hud)
	hud.setup(catalog)
	hud.module_chosen.connect(_on_module_chosen)
	hud.panel_closed.connect(_clear_selection)
	hud.set_module_count(state.module_count())
	hud.say(WELCOME)


func _on_tapped(world: Vector2) -> void:
	if view.is_docking():
		return
	var cell: Vector2i = view.cell_at(world)
	if cell == StationState.NONE:
		_clear_selection()
		hud.hide_panel()
		return
	if state.is_occupied(cell):
		var room: Dictionary = state.room_containing(cell)
		view.selected_cell = cell
		view.highlight_port = StationState.NONE
		_pending_port = StationState.NONE
		hud.show_module(catalog.get_def(state.module_at(cell)), int(room.get("width", 1)))
	elif state.can_place(cell):
		_pending_port = cell
		view.highlight_port = cell
		view.selected_cell = StationState.NONE
		hud.show_picker()
	else:
		_clear_selection()
		hud.hide_panel()


func _on_module_chosen(module_id: String) -> void:
	if _pending_port == StationState.NONE or not state.can_place(_pending_port):
		return
	hud.hide_panel()
	view.start_dock(_pending_port, module_id)
	hud.say("Tug inbound with your %s. Clear the port, please." % catalog.display_name(module_id))
	_pending_port = StationState.NONE
	view.highlight_port = StationState.NONE


func _on_dock_finished(cell: Vector2i, module_id: String) -> void:
	if state.place(cell, module_id):
		view.selected_cell = cell
		hud.set_module_count(state.module_count())
		hud.say(str(catalog.get_def(module_id).get("dock_line", "Module docked.")))


func _clear_selection() -> void:
	view.selected_cell = StationState.NONE
	view.highlight_port = StationState.NONE
	_pending_port = StationState.NONE
