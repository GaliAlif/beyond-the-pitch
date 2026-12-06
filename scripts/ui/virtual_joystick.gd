class_name VirtualJoystick
extends Control

## Multi-touch virtual thumbstick for Android (and mouse testing on desktop).
## Emits normalized movement vectors to the shared MatchInput abstraction.

signal direction_changed(direction: Vector2)

@export var max_radius: float = 52.0
@export var deadzone: float = 0.14

var output_vector: Vector2 = Vector2.ZERO
var _active_touch_index: int = -1
var _mouse_dragging: bool = false
var _knob_offset: Vector2 = Vector2.ZERO


func _draw() -> void:
	var center: Vector2 = size * 0.5
	# Outer pixel-styled ring
	draw_circle(center, max_radius + 6.0, Color(0.06, 0.10, 0.18, 0.52))
	draw_arc(center, max_radius + 6.0, 0.0, TAU, 28, Color(0.56, 0.80, 1.0, 0.72), 3.0)
	# Subtle directional crosshair dots
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_circle(center + dir * (max_radius * 0.65), 3.0, Color(0.85, 0.92, 1.0, 0.35))
	# Inner movable thumb knob
	var knob_pos: Vector2 = center + _knob_offset
	var knob_col: Color = Color(0.98, 0.82, 0.26, 0.92) if output_vector.length() > 0.05 else Color(0.82, 0.90, 0.98, 0.78)
	draw_circle(knob_pos, 22.0, knob_col)
	draw_arc(knob_pos, 22.0, 0.0, TAU, 20, Color(0.08, 0.12, 0.20, 0.9), 2.5)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		if touch.pressed and _active_touch_index == -1:
			_active_touch_index = touch.index
			_update_knob(touch.position)
			accept_event()
		elif not touch.pressed and touch.index == _active_touch_index:
			_reset_knob()
			accept_event()
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		if drag.index == _active_touch_index:
			_update_knob(drag.position)
			accept_event()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_dragging = true
				_update_knob(mb.position)
				accept_event()
			elif _mouse_dragging:
				_mouse_dragging = false
				_reset_knob()
				accept_event()
	elif event is InputEventMouseMotion and _mouse_dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_update_knob(mm.position)
		accept_event()


func _update_knob(local_pos: Vector2) -> void:
	var center: Vector2 = size * 0.5
	var raw: Vector2 = local_pos - center
	if raw.length() > max_radius:
		raw = raw.normalized() * max_radius
	_knob_offset = raw

	var norm: Vector2 = raw / maxf(1.0, max_radius)
	if norm.length() < deadzone:
		output_vector = Vector2.ZERO
	else:
		output_vector = norm

	direction_changed.emit(output_vector)
	queue_redraw()


func _reset_knob() -> void:
	_active_touch_index = -1
	_mouse_dragging = false
	_knob_offset = Vector2.ZERO
	output_vector = Vector2.ZERO
	direction_changed.emit(Vector2.ZERO)
	queue_redraw()
