class_name OverlayModal
extends Control

## Clamped, centred overlay panel (modals never get clipped by the table).

signal closed

var content: VBoxContainer
var title_label: Label
var _panel: PanelContainer
var _body: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.024, 0.026, 0.72)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", Design.box(Color("0c0f11"), 12, Design.HAIRLINE_STRONG, 1))
	_panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	_panel.add_child(margin)

	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 12)
	margin.add_child(_body)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_body.add_child(head)

	title_label = Design.label("", 16, Design.INK, 500)
	head.add_child(title_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)

	var close := Design.button("关闭", "quiet", 11, 24)
	close.pressed.connect(close_modal)
	head.add_child(close)

	_body.add_child(Design.hairline_h())

	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	_body.add_child(content)


func open(modal_title: String) -> void:
	title_label.text = modal_title
	visible = true
	modulate = Color(1, 1, 1, 0)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.16)


func close_modal() -> void:
	visible = false
	closed.emit()


func clear_content() -> void:
	for c in content.get_children():
		c.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close_modal()
		get_viewport().set_input_as_handled()
