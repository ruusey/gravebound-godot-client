class_name ResizeGrip
extends Control

## A corner a panel is dragged bigger or smaller by: three diagonal ridges and the
## diagonal resize cursor. It reports how far the mouse has moved since the press
## (`dragged`), so the panel works out its own size from the one it had then;
## `released` when let go, to keep the result, and `reset` on a double-click.

signal pressed
signal dragged(moved: Vector2)
signal released
signal reset

const SIDE := 16.0
const RIDGE := Color(1.0, 0.85, 0.42)
## Dark behind the ridges, as the fold chips are, so it shows over any ground.
const BACKING := Color(0.0, 0.0, 0.0, 0.6)

var dragging := false
var _pressed_at := Vector2.ZERO


func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_BDIAGSIZE


func hovered() -> bool:
	return visible and get_global_rect().has_point(get_global_mouse_position())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			dragging = false
			reset.emit()
		elif event.pressed:
			dragging = true
			_pressed_at = event.global_position
			pressed.emit()
		elif dragging:
			dragging = false
			released.emit()
		accept_event()
	elif event is InputEventMouseMotion and dragging:
		dragged.emit(event.global_position - _pressed_at)
		accept_event()


## Ridges along the top-right corner, the way the panel grows.
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKING)
	for i in 3:
		var inset := 4.0 + i * 4.0
		draw_line(Vector2(inset, 2.0), Vector2(SIDE - 2.0, SIDE - inset), RIDGE, 1.0)
