class_name TitleScreen
extends Control

## Entry screen: brand, table configuration, seat-in.

signal start_requested(config: Dictionary)
signal online_requested

var _groups: Dictionary = {}
var _config := {
	"name": "林深",
	"chips": 2000,
	"sb": 10,
	"bb": 20,
	"bots": 5,
	"mode": "cash",
}
var _name_edit: LineEdit
var _col: VBoxContainer
var compact := false
var _brand_lbl: Label
var _sub_lbl: Label
var _tagline_lbl: Label
var _start_btn: Button
var _online_btn: Button
var _hints_lbl: Label
var _option_buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.018, 0.022, 0.024, 0.962)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_col = VBoxContainer.new()
	_col.custom_minimum_size = Vector2(600, 0)
	_col.add_theme_constant_override("separation", 0)
	add_child(_col)
	var col := _col

	var brand := Design.serif_label("VELVET", 64, Design.INK, 500, 12)
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(brand)
	_brand_lbl = brand

	var sub_brand := Design.serif_label("HOLD'EM", 26, Color(Design.BRASS, 0.92), 500, 14)
	sub_brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub_brand)
	_sub_lbl = sub_brand

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	col.add_child(gap)

	var rule := ColorRect.new()
	rule.color = Design.HAIRLINE
	rule.custom_minimum_size = Vector2(420, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(rule)

	var tagline := Design.label("私 人 牌 会 　·　 八 人 桌 　·　 无 限 注 德 州", 11, Design.INK_2, 400)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tagline.custom_minimum_size = Vector2(0, 40)
	col.add_child(tagline)
	_tagline_lbl = tagline

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	col.add_child(rows)

	rows.add_child(_text_row("昵称", "林深"))
	rows.add_child(_option_row("起始筹码", "chips", [["2,000", 2000], ["5,000", 5000], ["10,000", 10000]]))
	rows.add_child(_option_row("盲注", "blinds", [["10 / 20", [10, 20]], ["25 / 50", [25, 50]], ["50 / 100", [50, 100]]]))
	rows.add_child(_option_row("陪练", "bots", [["3 位", 3], ["5 位", 5], ["7 位", 7]]))
	rows.add_child(_option_row("赛制", "mode", [["现金桌", "cash"], ["淘汰赛", "sns"]]))

	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 28)
	col.add_child(gap2)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	col.add_child(actions)

	var start := Design.button("入 座 开 局", "primary", 14, 46)
	start.custom_minimum_size = Vector2(230, 46)
	start.pressed.connect(_on_start)
	actions.add_child(start)
	_start_btn = start

	var online := Design.button("联 机 牌 桌", "ghost", 13, 46)
	online.custom_minimum_size = Vector2(150, 46)
	online.pressed.connect(func(): online_requested.emit())
	actions.add_child(online)
	_online_btn = online

	var gap3 := Control.new()
	gap3.custom_minimum_size = Vector2(0, 26)
	col.add_child(gap3)

	var hints := Design.label("滚轮缩放  ·  右键拖动视角  ·  空格切换俯视  ·  F / C / R 快速操作", 10, Design.MUTED, 400)
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hints)
	_hints_lbl = hints

	call_deferred("_layout_col")


func set_compact(on: bool) -> void:
	compact = on
	if _brand_lbl == null:
		return
	_brand_lbl.add_theme_font_size_override("font_size", 38 if on else 64)
	_brand_lbl.add_theme_font_override("font", Design.serif(500, 6 if on else 12))
	_sub_lbl.add_theme_font_size_override("font_size", 16 if on else 26)
	_sub_lbl.add_theme_font_override("font", Design.serif(500, 8 if on else 14))
	_tagline_lbl.visible = not on
	_hints_lbl.visible = not on
	_start_btn.custom_minimum_size = Vector2(200 if on else 230, 42 if on else 46)
	_start_btn.add_theme_font_size_override("font_size", 13 if on else 14)
	_online_btn.custom_minimum_size = Vector2(132 if on else 150, 42 if on else 46)
	_online_btn.add_theme_font_size_override("font_size", 12 if on else 13)
	for b in _option_buttons:
		b.custom_minimum_size = Vector2(96 if on else 118, 30 if on else 34)
		b.add_theme_font_size_override("font_size", 10 if on else 11)
	_name_edit.custom_minimum_size = Vector2(240 if on else 400, 30 if on else 34)
	call_deferred("_layout_col")


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		call_deferred("_layout_col")


func _layout_col() -> void:
	if _col == null or not is_inside_tree():
		return
	var s := size
	if s.x < 32.0 or s.y < 32.0:
		s = get_viewport_rect().size
	_col.reset_size()
	_col.position = ((s - _col.size) * 0.5).floor()


func _text_row(title: String, value: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := Design.label(title, 12, Design.MUTED, 400)
	l.custom_minimum_size = Vector2(86, 0)
	row.add_child(l)

	_name_edit = LineEdit.new()
	_name_edit.text = value
	_name_edit.custom_minimum_size = Vector2(400, 34)
	_name_edit.add_theme_font_override("font", Design.sans(500))
	_name_edit.add_theme_font_size_override("font_size", 13)
	_name_edit.add_theme_color_override("font_color", Design.INK)
	_name_edit.add_theme_color_override("caret_color", Design.BRASS)
	_name_edit.add_theme_stylebox_override("normal", Design.box(Color(1, 1, 1, 0.03), 6, Design.HAIRLINE, 1, 12, 6))
	_name_edit.add_theme_stylebox_override("focus", Design.box(Color(1, 1, 1, 0.04), 6, Color(Design.BRASS, 0.55), 1, 12, 6))
	row.add_child(_name_edit)
	return row


func _option_row(title: String, key: String, options: Array) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := Design.label(title, 12, Design.MUTED, 400)
	l.custom_minimum_size = Vector2(86, 0)
	row.add_child(l)

	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	row.add_child(box)

	var buttons: Array[Button] = []
	for i in options.size():
		var label: String = options[i][0]
		var value = options[i][1]
		var b := Design.button(label, "ghost", 11, 34)
		b.custom_minimum_size = Vector2(118, 34)
		b.pressed.connect(func():
			_config[key] = value
			_refresh_group(key, buttons, i))
		box.add_child(b)
		buttons.append(b)
		_option_buttons.append(b)
	_groups[key] = buttons
	_config[key] = options[0][1]
	_refresh_group(key, buttons, 0)
	return row


func _refresh_group(key: String, buttons: Array, selected: int) -> void:
	for i in buttons.size():
		var b: Button = buttons[i]
		var on := i == selected
		if on:
			b.add_theme_stylebox_override("normal", Design.box(Color(0.83, 0.66, 0.33, 0.12), 6, Color(Design.BRASS, 0.7), 1, 14, 0))
			b.add_theme_color_override("font_color", Design.BRASS_LIGHT)
			b.add_theme_color_override("font_hover_color", Design.BRASS_LIGHT)
		else:
			b.add_theme_stylebox_override("normal", Design.box(Color(1, 1, 1, 0.02), 6, Design.HAIRLINE, 1, 14, 0))
			b.add_theme_color_override("font_color", Design.INK_2)
			b.add_theme_color_override("font_hover_color", Design.INK)


func _on_start() -> void:
	if _name_edit != null and _name_edit.text.strip_edges() != "":
		_config["name"] = _name_edit.text.strip_edges().substr(0, 12)
	var blinds: Array = _config.get("blinds", [10, 20])
	_config["sb"] = int(blinds[0])
	_config["bb"] = int(blinds[1])
	start_requested.emit(_config.duplicate(true))


func open() -> void:
	show()
	call_deferred("_layout_col")
	modulate = Color(1, 1, 1, 0)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.25)
