extends Node2D
## Wires the sim to the screen: builds the station, camera and HUD, ticks the sim once
## a second, saves often, catches up on time spent away, and turns taps into actions.

const StationState := preload("res://scripts/sim/station_state.gd")
const StationSim := preload("res://scripts/sim/station_sim.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")
const StationView := preload("res://scripts/view/station_view.gd")
const CameraRig := preload("res://scripts/view/camera_rig.gd")
const Hud := preload("res://scripts/view/hud.gd")
const PixelArt := preload("res://scripts/view/pixel_art.gd")

const WELCOME := "Welcome aboard Dawnward, Commander. I'm Oriel. Tap a module to staff it, or a glowing port and I'll ask the Conclave for a new one."
const TICK := 1.0
const AUTOSAVE_EVERY := 15.0
const MIN_AWAY_TO_REPORT := 60.0

var sim
var art
var view
var cam
var hud
var _pending_port := StationState.NONE
var _selected_cell := StationState.NONE
var _tick_accum := 0.0
var _save_accum := 0.0
var _paused_at := 0.0


func _ready() -> void:
	sim = StationSim.new()
	var loaded: Dictionary = SaveGame.load_into(sim)

	art = PixelArt.new()
	view = StationView.new()
	view.art = art
	view.state = sim.layout
	view.catalog = sim.catalog
	view.sim = sim
	add_child(view)
	view.dock_finished.connect(_on_dock_finished)

	cam = CameraRig.new()
	add_child(cam)
	cam.make_current()
	cam.tapped.connect(_on_tapped)

	hud = Hud.new()
	add_child(hud)
	hud.setup(sim.catalog, art)
	hud.module_chosen.connect(_on_module_chosen)
	hud.panel_closed.connect(_clear_selection)
	hud.add_staff_pressed.connect(_on_add_staff)
	hud.remove_staff_pressed.connect(_on_remove_staff)
	hud.roster_pressed.connect(_on_roster)
	hud.reset_confirmed.connect(_on_reset)

	if bool(loaded["ok"]):
		var away := Time.get_unix_time_from_system() - float(loaded["saved_unix"])
		_report_catch_up(away, true)
	else:
		sim.new_game()
		hud.say(WELCOME)
	_frame_station()
	hud.update_resources(sim)


func _frame_station() -> void:
	cam.position = view.station_centre()
	cam.set_zoom_level(0.75)


func _process(delta: float) -> void:
	_tick_accum = minf(_tick_accum + delta, 5.0)
	var ticked := false
	while _tick_accum >= TICK:
		_tick_accum -= TICK
		sim.tick(TICK)
		ticked = true
	if ticked:
		for line: String in sim.messages:
			hud.say(line)
		sim.messages.clear()
		hud.update_resources(sim)
		_refresh_panel()
	_save_accum += delta
	if _save_accum >= AUTOSAVE_EVERY:
		_save_accum = 0.0
		SaveGame.save(sim)


func _notification(what: int) -> void:
	if sim == null:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		SaveGame.save(sim)
		_paused_at = Time.get_unix_time_from_system()
	elif what == NOTIFICATION_APPLICATION_RESUMED and _paused_at > 0.0:
		var away := Time.get_unix_time_from_system() - _paused_at
		_paused_at = 0.0
		_tick_accum = 0.0
		_report_catch_up(away, false)
		hud.update_resources(sim)


## Fast-forward the sim and have Oriel sum up what happened.
func _report_catch_up(away: float, on_launch: bool) -> void:
	if away < 5.0:
		if on_launch:
			hud.say("Welcome back, Commander.")
		return
	var summary: Dictionary = sim.catch_up(away)
	sim.messages.clear()
	if away < MIN_AWAY_TO_REPORT and not on_launch:
		return
	var parts: Array[String] = []
	var arrivals := int(summary["arrivals"])
	if arrivals > 0:
		parts.append("%d new crew arrived" % arrivals)
	var change := float(summary["rations_change"])
	if absf(change) >= 1.0:
		parts.append("rations %s by %d" % ["rose" if change > 0.0 else "fell", int(absf(change))])
	var text := "Welcome back. You were away %s." % _duration(float(summary["seconds"]))
	if bool(summary["capped"]):
		text = "Welcome back. You were away a long time; I kept things ticking over for the first 8 hours."
	if not parts.is_empty():
		text += " While you were gone, " + ", and ".join(parts) + "."
	else:
		text += " All quiet."
	hud.say(text)


func _duration(seconds: float) -> String:
	var mins := int(seconds / 60.0)
	if mins < 1:
		return "less than a minute"
	if mins < 60:
		return "%d min" % mins
	return "%dh %02dm" % [mins / 60, mins % 60]


# --- Taps and panels --------------------------------------------------------

func _on_tapped(world: Vector2) -> void:
	if view.is_docking():
		return
	var cell: Vector2i = view.cell_at(world)
	if cell == StationState.NONE:
		_clear_selection()
		hud.hide_panel()
		return
	if sim.layout.is_occupied(cell):
		_selected_cell = cell
		_pending_port = StationState.NONE
		view.selected_cell = cell
		view.highlight_port = StationState.NONE
		hud.show_module(sim, sim.layout.room_containing(cell))
	elif sim.layout.can_place(cell):
		_pending_port = cell
		_selected_cell = StationState.NONE
		view.highlight_port = cell
		view.selected_cell = StationState.NONE
		hud.show_picker()
	else:
		_clear_selection()
		hud.hide_panel()


func _refresh_panel() -> void:
	if hud.mode == "module" and _selected_cell != StationState.NONE and sim.layout.is_occupied(_selected_cell):
		hud.show_module(sim, sim.layout.room_containing(_selected_cell))
	elif hud.mode == "roster":
		pass  # The roster rebuilds when opened; refreshing every second would reset its scroll.


func _on_add_staff() -> void:
	if _selected_cell == StationState.NONE:
		return
	var room: Dictionary = sim.layout.room_containing(_selected_cell)
	if sim.add_staff_to_room(room):
		hud.show_module(sim, room)
		hud.update_resources(sim)
	elif sim.room_staff(room).size() >= sim.room_slots(room):
		hud.say("That module is fully staffed, Commander.")
	else:
		hud.say("Nobody is idle. Take someone off another module first, or wait for the next arrival.")


func _on_remove_staff() -> void:
	if _selected_cell == StationState.NONE:
		return
	var room: Dictionary = sim.layout.room_containing(_selected_cell)
	if sim.remove_staff_from_room(room):
		hud.show_module(sim, room)
		hud.update_resources(sim)


func _on_roster() -> void:
	_clear_selection()
	hud.show_roster(sim)


func _on_reset() -> void:
	SaveGame.delete()
	sim.new_game()
	_clear_selection()
	_frame_station()
	hud.update_resources(sim)
	hud.say("Fresh start. " + WELCOME)
	SaveGame.save(sim)


func _on_module_chosen(module_id: String) -> void:
	if _pending_port == StationState.NONE or not sim.layout.can_place(_pending_port):
		return
	hud.hide_panel()
	view.start_dock(_pending_port, module_id)
	hud.say("Tug inbound with your %s. Clear the port, please." % sim.catalog.display_name(module_id))
	_pending_port = StationState.NONE
	view.highlight_port = StationState.NONE


func _on_dock_finished(cell: Vector2i, module_id: String) -> void:
	if sim.layout.place(cell, module_id):
		sim.on_module_docked(cell)
		_selected_cell = cell
		view.selected_cell = cell
		hud.update_resources(sim)
		hud.say(str(sim.catalog.get_def(module_id).get("dock_line", "Module docked.")))
		SaveGame.save(sim)


func _clear_selection() -> void:
	_selected_cell = StationState.NONE
	_pending_port = StationState.NONE
	view.selected_cell = StationState.NONE
	view.highlight_port = StationState.NONE
