class_name ActionDock
extends Control

## Bottom action dock: fold / check-call / raise slider + pot-percentage presets.

signal action_requested(action: String, amount: int)
signal rebuy_requested

var status_label: Label
var dot: Panel
var fold_btn: Button
var call_btn: Button
var raise_btn: Button
var slider: BetSlider
var amount_label: Label
var minus_btn: Button
var plus_btn: Button
var preset_row: HBoxContainer
var hint_label: Label

var _presets: Array[Button] = []
var _act: Dictionary = {}
var _my_turn := false
var _view: Dictionary = {}
var _seat_of_turn := ""
var _row1: HBoxContainer
var _row2: HBoxContainer
var _slider_box: HBoxContainer
var compact := false


func _ready() -> void:
	custom_minimum_size = Vector2(812, 148)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", Design.box(Color(0.043, 0.049, 0.052, 0.97), 12, Design.HAIRLINE_STRONG, 1))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_row1 = HBoxContainer.new()
	_row1.position = Vector2(18, 15)
	_row1.size = Vector2(776, 26)
	_row1.add_theme_constant_override("separation", 8)
	add_child(_row1)

	dot = Panel.new()
	dot.custom_minimum_size = Vector2(7, 7)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.add_theme_stylebox_override("panel", Design.box(Design.BRASS, 4))
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row1.add_child(dot)

	status_label = Design.label("等待开局", 13, Design.INK, 500)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row1.add_child(status_label)

	preset_row = HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 6)
	preset_row.alignment = BoxContainer.ALIGNMENT_END
	_row1.add_child(preset_row)

	var labels := ["最小", "1/2池", "2/3池", "满池", "全下"]
	for i in labels.size():
		var b := Design.button(labels[i], "quiet", 10, 24)
		b.add_theme_stylebox_override("normal", Design.box(Color(1, 1, 1, 0.03), 5, Design.HAIRLINE, 1, 8, 0))
		b.add_theme_stylebox_override("hover", Design.box(Color(1, 1, 1, 0.07), 5, Design.HAIRLINE_STRONG, 1, 8, 0))
		b.add_theme_stylebox_override("pressed", Design.box(Color(1, 1, 1, 0.10), 5, Design.HAIRLINE_STRONG, 1, 8, 0))
		b.pressed.connect(_on_preset.bind(i))
		preset_row.add_child(b)
		_presets.append(b)

	_row2 = HBoxContainer.new()
	_row2.position = Vector2(18, 54)
	_row2.size = Vector2(776, 44)
	_row2.add_theme_constant_override("separation", 10)
	add_child(_row2)

	fold_btn = Design.button("弃牌  F", "danger", 13, 44)
	fold_btn.custom_minimum_size = Vector2(112, 44)
	fold_btn.pressed.connect(press_fold)
	_row2.add_child(fold_btn)

	call_btn = Design.button("让牌  C", "ghost", 13, 44)
	call_btn.custom_minimum_size = Vector2(150, 44)
	call_btn.pressed.connect(press_call)
	_row2.add_child(call_btn)

	_slider_box = HBoxContainer.new()
	_slider_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider_box.add_theme_constant_override("separation", 6)
	_row2.add_child(_slider_box)

	minus_btn = Design.button("−", "quiet", 15, 32)
	minus_btn.custom_minimum_size = Vector2(30, 44)
	minus_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	minus_btn.pressed.connect(func(): slider.set_value(slider.value - (int(_view.get("big_blind", 20)) / 2)))
	_slider_box.add_child(minus_btn)

	slider = BetSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(_on_slider_changed)
	_slider_box.add_child(slider)

	plus_btn = Design.button("+", "quiet", 15, 32)
	plus_btn.custom_minimum_size = Vector2(30, 44)
	plus_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plus_btn.pressed.connect(func(): slider.set_value(slider.value + (int(_view.get("big_blind", 20)) / 2)))
	_slider_box.add_child(plus_btn)

	amount_label = Design.label("0", 13, Design.BRASS_LIGHT, 600)
	amount_label.custom_minimum_size = Vector2(72, 44)
	amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_slider_box.add_child(amount_label)

	raise_btn = Design.button("加注  R", "primary", 13, 44)
	raise_btn.custom_minimum_size = Vector2(176, 44)
	raise_btn.pressed.connect(press_raise)
	_row2.add_child(raise_btn)

	hint_label = Design.label("F 弃牌 · C 让牌/跟注 · R 加注 · 滚轮缩放 · 右键拖动视角 · 空格俯视", 10, Design.MUTED, 400)
	hint_label.position = Vector2(18, 112)
	hint_label.size = Vector2(776, 20)
	add_child(hint_label)

	_apply_layout()
	_set_enabled(false)


func set_compact(on: bool) -> void:
	if compact == on:
		return
	compact = on
	_apply_layout()


func _apply_layout() -> void:
	if _row2 == null:
		return
	if compact:
		size = Vector2(780, 120)
		custom_minimum_size = size
		_row1.position = Vector2(14, 8)
		_row1.size = Vector2(752, 24)
		_row2.position = Vector2(14, 36)
		_row2.size = Vector2(752, 54)
		_row2.add_theme_constant_override("separation", 8)
		fold_btn.custom_minimum_size = Vector2(92, 54)
		call_btn.custom_minimum_size = Vector2(124, 54)
		raise_btn.custom_minimum_size = Vector2(150, 54)
		for b in [fold_btn, call_btn, raise_btn]:
			b.custom_minimum_size.y = 54
			b.add_theme_font_size_override("font_size", 13)
		minus_btn.custom_minimum_size = Vector2(34, 54)
		plus_btn.custom_minimum_size = Vector2(34, 54)
		amount_label.custom_minimum_size = Vector2(58, 54)
		amount_label.add_theme_font_size_override("font_size", 12)
		status_label.add_theme_font_size_override("font_size", 12)
		for b in _presets:
			b.custom_minimum_size.y = 22
			b.add_theme_font_size_override("font_size", 9)
		hint_label.visible = false
	else:
		size = Vector2(812, 148)
		custom_minimum_size = size
		_row1.position = Vector2(18, 15)
		_row1.size = Vector2(776, 26)
		_row2.position = Vector2(18, 54)
		_row2.size = Vector2(776, 44)
		_row2.add_theme_constant_override("separation", 10)
		fold_btn.custom_minimum_size = Vector2(112, 44)
		call_btn.custom_minimum_size = Vector2(150, 44)
		raise_btn.custom_minimum_size = Vector2(176, 44)
		for b in [fold_btn, call_btn, raise_btn]:
			b.custom_minimum_size.y = 44
			b.add_theme_font_size_override("font_size", 13)
		minus_btn.custom_minimum_size = Vector2(30, 44)
		plus_btn.custom_minimum_size = Vector2(30, 44)
		amount_label.custom_minimum_size = Vector2(72, 44)
		amount_label.add_theme_font_size_override("font_size", 13)
		status_label.add_theme_font_size_override("font_size", 13)
		for b in _presets:
			b.custom_minimum_size.y = 24
			b.add_theme_font_size_override("font_size", 10)
		hint_label.visible = true


func _set_enabled(on: bool, can_raise: bool = true) -> void:
	fold_btn.disabled = not on
	call_btn.disabled = not on
	raise_btn.disabled = not on or not can_raise
	slider.visible = true
	slider.mouse_filter = Control.MOUSE_FILTER_STOP if on and can_raise else Control.MOUSE_FILTER_IGNORE
	minus_btn.disabled = not on or not can_raise
	plus_btn.disabled = not on or not can_raise
	for b in _presets:
		b.disabled = not on or not can_raise


func set_data(view: Dictionary, human: Dictionary, act: Dictionary) -> void:
	_view = view
	_act = act
	_my_turn = not act.is_empty()
	_set_enabled(_my_turn, bool(act.get("can_raise", false)) if _my_turn else false)

	var phase := str(view.get("phase", "waiting"))
	var hand_name := str(view.get("hero_eval", {}).get("category_name", ""))

	if not human.is_empty() and bool(human.get("folded", false)) and phase != "showdown":
		status_label.text = "你已弃牌 · 等待本局结束"
		status_label.add_theme_color_override("font_color", Design.MUTED)
		dot.add_theme_stylebox_override("panel", Design.box(Design.MUTED, 4))
	elif not human.is_empty() and bool(human.get("all_in", false)) and phase != "showdown":
		status_label.text = "你已全下 · 等待发牌"
		status_label.add_theme_color_override("font_color", Design.CAUTION)
		dot.add_theme_stylebox_override("panel", Design.box(Design.CAUTION, 4))
	elif _my_turn:
		status_label.text = "轮到你行动" + (" · " + hand_name if hand_name != "" else "")
		status_label.add_theme_color_override("font_color", Design.INK)
		dot.add_theme_stylebox_override("panel", Design.box(Design.BRASS, 4))
		_configure_actions()
	elif phase == "showdown":
		var winners: Array = view.get("winners", [])
		if winners.is_empty():
			status_label.text = "本局结束"
		else:
			var w: Dictionary = winners[0]
			var extra := ""
			if winners.size() > 1:
				extra = " 等 %d 人" % winners.size()
			status_label.text = "%s%s 赢得 %s" % [str(w["player_name"]), extra, Design.money(int(w["amount"]))]
		status_label.add_theme_color_override("font_color", Design.INK_2)
		dot.add_theme_stylebox_override("panel", Design.box(Design.BRASS_DARK, 4))
		_reset_action_labels()
	else:
		var turn_name := ""
		var turn_id := str(view.get("current_turn", ""))
		for p in view.get("players", []):
			if str(p["id"]) == turn_id:
				turn_name = str(p["name"])
		status_label.text = ("等待 %s 行动" % turn_name) if turn_name != "" else "等待开局"
		status_label.add_theme_color_override("font_color", Design.INK_2)
		dot.add_theme_stylebox_override("panel", Design.box(Design.MUTED, 4))
		_reset_action_labels()


func _reset_action_labels() -> void:
	var names := ["最小", "1/2池", "2/3池", "满池", "全下"]
	for i in _presets.size():
		_presets[i].text = names[i]
	amount_label.text = "—"
	raise_btn.text = "加注  R"
	call_btn.text = "跟注  C"
	fold_btn.text = "弃牌  F"


func _configure_actions() -> void:
	var can_check := bool(_act.get("can_check", false))
	var can_call := bool(_act.get("can_call", false))
	var call_amount := int(_act.get("call_amount", 0))
	var is_opening := bool(_act.get("is_opening", false))
	var min_to := int(_act.get("min_raise_to", 0))
	var max_to := int(_act.get("max_raise_to", 0))
	var can_raise := bool(_act.get("can_raise", false))

	fold_btn.text = "弃牌  F"
	call_btn.text = ("让牌  C" if can_check else "跟注 %s  C" % Design.money(call_amount))
	if not can_call and not can_check:
		call_btn.text = "让牌  C"

	var pot := int(_view.get("pot", 0))
	var current := int(_view.get("current_bet", 0))
	var half := clampi(current + int(pot * 0.5), min_to, max_to)
	var two_thirds := clampi(current + int(pot * 0.666), min_to, max_to)
	var full := clampi(current + pot, min_to, max_to)
	var targets := [min_to, half, two_thirds, full, max_to]
	var names := ["最小", "1/2池", "2/3池", "满池", "全下"]
	for i in _presets.size():
		_presets[i].text = "%s %s" % [names[i], Design.money(int(targets[i]))]
		_presets[i].disabled = not can_raise

	slider.set_range(min_to, max_to, 1)
	var default_to := min_to
	if max_to > min_to:
		default_to = clampi(int(pot * 0.6) + current, min_to, max_to)
	slider.set_value(default_to)
	amount_label.text = Design.money(slider.value)
	_update_raise_label()


func _update_raise_label() -> void:
	if not _my_turn:
		return
	var is_opening := bool(_act.get("is_opening", false))
	var verb := "下注" if is_opening else "加注至"
	if slider.value >= int(_act.get("max_raise_to", 0)):
		verb = "全下"
		raise_btn.text = "全下 %s  R" % Design.money(slider.value)
	else:
		raise_btn.text = "%s %s  R" % [verb, Design.money(slider.value)]


func _on_slider_changed(v: int) -> void:
	amount_label.text = Design.money(v)
	_update_raise_label()


func _on_preset(index: int) -> void:
	var min_to := int(_act.get("min_raise_to", 0))
	var max_to := int(_act.get("max_raise_to", 0))
	var pot := int(_view.get("pot", 0))
	var current := int(_view.get("current_bet", 0))
	var targets := [min_to, current + int(pot * 0.5), current + int(pot * 0.666), current + pot, max_to]
	slider.set_value(clampi(int(targets[index]), min_to, max_to))


func press_fold() -> void:
	if _my_turn:
		action_requested.emit("fold", 0)


func press_call() -> void:
	if not _my_turn:
		return
	if bool(_act.get("can_check", false)):
		action_requested.emit("check", 0)
	else:
		action_requested.emit("call", 0)


func press_raise() -> void:
	if not _my_turn or not bool(_act.get("can_raise", false)):
		return
	if slider.value >= int(_act.get("max_raise_to", 0)):
		action_requested.emit("raise", int(_act.get("max_raise_to", 0)))
	else:
		action_requested.emit("raise", slider.value)
