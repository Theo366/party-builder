extends Control
## On-screen joystick, shown when the player picks joystick controls.

signal moved(vector: Vector2)

const RADIUS := 110.0
var _knob := Vector2.ZERO
var _dragging := false


func _init() -> void:
	custom_minimum_size = Vector2(RADIUS * 2, RADIUS * 2)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if _dragging:
			_update(event.position)
		else:
			_release()
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_update(event.position)
		accept_event()


func _update(local: Vector2) -> void:
	var centre := size / 2.0
	_knob = (local - centre).limit_length(RADIUS)
	moved.emit(_knob / RADIUS)
	queue_redraw()


func _release() -> void:
	_knob = Vector2.ZERO
	moved.emit(Vector2.ZERO)
	queue_redraw()


func _draw() -> void:
	var centre := size / 2.0
	draw_circle(centre, RADIUS, Color(1, 1, 1, 0.08))
	draw_arc(centre, RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.3), 3.0)
	draw_circle(centre + _knob, 44, Color(0.77, 0.19, 0.17, 0.8))
