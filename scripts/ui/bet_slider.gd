class_name BetSlider
extends Control

## Hairline bet slider with a brass knob.

signal value_changed(value: int)

var min_value := 0
var max_value := 100
var step := 1
var value := 0

var _dragging := false
var _hover := false


func _ready() -> void:
	custom_minimum_size = Vector2(80, 30)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	set_process(false)


func set_range(lo: int, hi: int, new_step: int = 1) -> void:
	min_value = mini(lo, hi)
	max_value = maxi(lo, hi)
	step = maxi(1, new_step)
	set_value(clampi(value, min_value, max_value))


func set_value(v: int) -> void:
	var snapped := v
	if step > 1:
		snapped = int(round(float(v) / float(step))) * step
	snapped = clampi(snapped, min_value, max_value)
	if snapped != value:
		value = snapped
		queue_redraw()
		value_changed.emit(value)
	elif value == 0:
		value = snapped
		queue_redraw()


func _x_for(v: int) -> float:
	var span := maxf(1.0, float(max_value - min_value))
	var frac := clampf(float(v - min_value) / span, 0.0, 1.0)
	return lerpf(12.0, size.x - 12.0, frac)


func _value_for(x: float) -> int:
	var span := maxf(1.0, size.x - 24.0)
	var frac := clampf((x - 12.0) / span, 0.0, 1.0)
	return int(round(lerpf(float(min_value), float(max_value), frac)))


func _draw() -> void:
	var y := size.y * 0.5
	var x0 := 12.0
	var x1 := size.x - 12.0
	draw_line(Vector2(x0, y), Vector2(x1, y), Color(1, 1, 1, 0.10), 2.0)
	var kx := _x_for(value)
	draw_line(Vector2(x0, y), Vector2(kx, y), Color(Design.BRASS, 0.85), 2.0)
	draw_circle(Vector2(kx, y), 7.0, Color(0.05, 0.055, 0.06, 0.9))
	draw_circle(Vector2(kx, y), 5.5, Design.BRASS)
	draw_arc(Vector2(kx, y), 7.0, 0, TAU, 32, Color(Design.BRASS_LIGHT, 0.7), 1.0, true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				set_value(_value_for(mb.position.x))
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		set_value(_value_for((event as InputEventMouseMotion).position.x))
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER:
		_hover = true
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_hover = false
		queue_redraw()
