class_name TopBar
extends Control

signal view_toggle
signal log_toggle
signal rankings
signal settings
signal leave_table

var room_label: Label
var blind_label: Label
var hand_label: Label
var compact := false
var _left: HBoxContainer
var _right: HBoxContainer
var _brand: Label
var _bg: Panel


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bg = Panel.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.add_theme_stylebox_override("panel", Design.box(Design.CANVAS, 0, Color.TRANSPARENT, 0))
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	var line := ColorRect.new()
	line.color = Design.HAIRLINE
	line.anchor_left = 0.0
	line.anchor_right = 1.0
	line.anchor_top = 1.0
	line.anchor_bottom = 1.0
	line.offset_top = -1
	line.offset_bottom = 0
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)

	_left = HBoxContainer.new()
	_left.add_theme_constant_override("separation", 12)
	_left.position = Vector2(16, 0)
	_left.size = Vector2(620, 48)
	_left.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_left)

	var back := Design.button("← 离桌", "quiet", 12, 28)
	back.pressed.connect(func(): leave_table.emit())
	_left.add_child(back)

	room_label = Design.label("房间 VELVET", 12, Design.INK_2, 500)
	blind_label = Design.label("盲注 10/20", 12, Design.MUTED, 400)
	hand_label = Design.label("第 1 局", 12, Design.MUTED, 400)
	for node in [_sep(), room_label, _sep(), blind_label, _sep(), hand_label]:
		_left.add_child(node)

	_right = HBoxContainer.new()
	_right.add_theme_constant_override("separation", 4)
	_right.anchor_left = 1.0
	_right.anchor_right = 1.0
	_right.offset_left = -420
	_right.offset_right = -14
	_right.offset_top = 0
	_right.offset_bottom = 48
	_right.alignment = BoxContainer.ALIGNMENT_END
	add_child(_right)

	var view_btn := Design.button("视角", "quiet", 12, 28)
	view_btn.pressed.connect(func(): view_toggle.emit())
	var rank_btn := Design.button("牌型", "quiet", 12, 28)
	rank_btn.pressed.connect(func(): rankings.emit())
	var log_btn := Design.button("记录", "quiet", 12, 28)
	log_btn.pressed.connect(func(): log_toggle.emit())
	var set_btn := Design.button("设置", "quiet", 12, 28)
	set_btn.pressed.connect(func(): settings.emit())
	for b in [view_btn, rank_btn, log_btn, set_btn]:
		_right.add_child(b)

	_brand = Design.serif_label("VELVET HOLD'EM", 17, Color(Design.INK, 0.86), 500, 7)
	_brand.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_brand.offset_top = 0
	_brand.offset_bottom = 48
	_brand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_brand)


func _sep() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(1, 1, 1, 0.10)
	r.custom_minimum_size = Vector2(1, 12)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func set_compact(on: bool) -> void:
	compact = on
	_brand.visible = not on
	for l in [room_label, blind_label, hand_label]:
		l.add_theme_font_size_override("font_size", 10 if on else 12)
	_left.size = Vector2(620, 40 if on else 48)
	_left.position = Vector2(8 if on else 16, 0)
	_right.offset_bottom = 40 if on else 48


func set_data(view: Dictionary) -> void:
	room_label.text = "房间 " + str(view.get("room_id", "VELVET"))
	blind_label.text = "盲注 %d/%d" % [int(view.get("small_blind", 10)), int(view.get("big_blind", 20))]
	hand_label.text = "第 %d 局" % int(view.get("hand_number", 0))
