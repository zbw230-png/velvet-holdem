class_name LogPanel
extends Control

## Hand log drawer (right side): every action, street and showdown.

var _list: VBoxContainer
var _scroll: ScrollContainer
var _title: Label
var _count: Label
var compact := false


func _ready() -> void:
	custom_minimum_size = Vector2(330, 520)
	size = custom_minimum_size
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", Design.box(Color(0.043, 0.049, 0.052, 0.97), 10, Design.HAIRLINE, 1))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var head := HBoxContainer.new()
	head.position = Vector2(16, 12)
	head.size = Vector2(298, 24)
	head.add_theme_constant_override("separation", 8)
	add_child(head)

	_title = Design.label("牌局记录", 13, Design.INK, 500)
	head.add_child(_title)

	_count = Design.label("", 11, Design.MUTED, 400)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_count)

	var close := Design.button("收起", "quiet", 10, 22)
	close.pressed.connect(func(): visible = false)
	head.add_child(close)

	var rule := Design.hairline_h()
	rule.position = Vector2(16, 44)
	rule.size = Vector2(298, 1)
	add_child(rule)

	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(12, 54)
	_scroll.size = Vector2(306, 448)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	_scroll.add_child(_list)


func set_compact(on: bool) -> void:
	compact = on
	size.x = 280 if on else 330
	custom_minimum_size.x = size.x
	refit()
	queue_redraw()


func refit() -> void:
	if _scroll == null:
		return
	_scroll.position = Vector2(10, 52)
	_scroll.size = Vector2(size.x - 20, maxf(120.0, size.y - 62.0))


func set_data(view: Dictionary) -> void:
	if not visible:
		return
	var log: Array = view.get("log", [])
	_count.text = "%d 条" % log.size()
	for c in _list.get_children():
		c.queue_free()
	for entry in log:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var street := str(entry.get("street", ""))
		var color := Design.MUTED
		var text := str(entry.get("text", ""))
		if text == "":
			var label := str(entry.get("label", ""))
			var who := str(entry.get("name", ""))
			text = "%s %s" % [who, label]
			if label.begins_with("全下") or label.begins_with("加注") or label.begins_with("下注"):
				color = Design.BRASS_LIGHT
			elif label == "弃牌":
				color = Color(Design.MUTED, 0.85)
			else:
				color = Design.INK_2
		else:
			color = Design.MUTED
		var tag := Design.label(str(PokerEngine.STREET_LABELS.get(street, "")), 9, Color(Design.MUTED, 0.8), 400)
		tag.custom_minimum_size = Vector2(42, 0)
		row.add_child(tag)
		var body := Design.label(text, 11, color, 400)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(body)
		_list.add_child(row)
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
