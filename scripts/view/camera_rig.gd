extends Camera2D
## Touch-first camera: one finger (or the mouse) drags to pan, two fingers pinch
## to zoom, the mouse wheel zooms on PC, and a short press without movement is a tap.
## Android turns the first finger into mouse events, so panning and tapping share
## one code path on phone and PC; only the pinch reads raw touches.

signal tapped(world_pos: Vector2)

const MIN_ZOOM := 0.22
const MAX_ZOOM := 2.0
const TAP_SLOP := 14.0
const WHEEL_STEP := 1.1
const BOUNDS := Rect2(-5000.0, -2600.0, 10000.0, 5200.0)

var _touches: Dictionary = {}  # finger index -> screen position
var _pinching := false
var _pinch_start_dist := 1.0
var _pinch_start_zoom := 1.0
var _mouse_down := false
var _dragged := false
var _press_pos := Vector2.ZERO


func screen_to_world(p: Vector2) -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	return position + (p - vp * 0.5) / zoom.x


func set_zoom_level(z: float) -> void:
	z = clampf(z, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2(z, z)


## Zoom while keeping the world point under screen_p fixed.
func zoom_at(screen_p: Vector2, z: float) -> void:
	var before := screen_to_world(screen_p)
	set_zoom_level(z)
	var after := screen_to_world(screen_p)
	position += before - after
	_clamp_position()


func _clamp_position() -> void:
	position = position.clamp(BOUNDS.position, BOUNDS.end)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		if _touches.size() >= 2:
			_begin_pinch()
		elif _touches.is_empty():
			_pinching = false
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _pinching and _touches.size() >= 2:
			_update_pinch()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_at(mb.position, zoom.x * WHEEL_STEP)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_at(mb.position, zoom.x / WHEEL_STEP)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_down = true
				_dragged = _pinching
				_press_pos = mb.position
			else:
				if _mouse_down and not _dragged and not _pinching:
					tapped.emit(screen_to_world(mb.position))
				_mouse_down = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _mouse_down and not _pinching:
			if not _dragged and mm.position.distance_to(_press_pos) > TAP_SLOP:
				_dragged = true
			if _dragged:
				position -= mm.relative / zoom.x
				_clamp_position()


func _begin_pinch() -> void:
	var pts := _touches.values()
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	_pinch_start_dist = maxf(a.distance_to(b), 1.0)
	_pinch_start_zoom = zoom.x
	_pinching = true
	_dragged = true


func _update_pinch() -> void:
	var pts := _touches.values()
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	var d := maxf(a.distance_to(b), 1.0)
	zoom_at((a + b) * 0.5, _pinch_start_zoom * d / _pinch_start_dist)
