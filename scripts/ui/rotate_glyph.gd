class_name RotateGlyph
extends Control

## Drawn "rotate your phone" arrow — avoids relying on a font glyph that
## Cormorant / Noto do not carry on the web build.


func _ready() -> void:
	custom_minimum_size = Vector2(64, 64)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.34
	var start := -PI * 0.9
	var end := PI * 0.45
	draw_arc(c, r, start, end, 48, Design.BRASS, 3.0, true)

	var tip := c + Vector2(cos(end), sin(end)) * r
	var tangent := Vector2(-sin(end), cos(end))
	var normal := Vector2(cos(end), sin(end))
	draw_colored_polygon(PackedVector2Array([
		tip + tangent * 12.0,
		tip - tangent * 2.0 + normal * 9.0,
		tip - tangent * 2.0 - normal * 9.0,
	]), Design.BRASS)
