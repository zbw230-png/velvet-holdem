class_name WinnerBanner
extends Control

## Showdown result bar: winner, hand name and the next-hand countdown.

signal next_hand
signal rebuy

var title: Label
var sub: Label
var next_btn: Button
var rebuy_btn: Button
var _bg: PanelContainer
var _next_at := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(812, 52)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_bg = Design.panel(Color(0.043, 0.049, 0.052, 0.96), 10, Design.HAIRLINE_STRONG, 1)
	_bg.position = Vector2.ZERO
	_bg.size = size
	add_child(_bg)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_bg.add_child(row)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	title = Design.label("", 13, Design.INK, 500)
	sub = Design.label("", 10, Design.MUTED, 400)
	left.add_child(title)
	left.add_child(sub)
	margin.add_child(left)
	row.add_child(margin)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	var right := HBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(right)

	next_btn = Design.button("立即下一局", "primary", 12, 30)
	next_btn.pressed.connect(func(): next_hand.emit())
	right.add_child(next_btn)

	rebuy_btn = Design.button("补满筹码", "ghost", 12, 30)
	rebuy_btn.pressed.connect(func(): rebuy.emit())
	right.add_child(rebuy_btn)


func set_compact(on: bool) -> void:
	custom_minimum_size = Vector2(780 if on else 812, 44 if on else 52)
	size = custom_minimum_size
	if title != null:
		title.add_theme_font_size_override("font_size", 11 if on else 13)
		sub.visible = not on
		next_btn.custom_minimum_size = Vector2(0, 26 if on else 30)
		rebuy_btn.custom_minimum_size = Vector2(0, 26 if on else 30)
		next_btn.add_theme_font_size_override("font_size", 11 if on else 12)
		rebuy_btn.add_theme_font_size_override("font_size", 11 if on else 12)


func set_data(view: Dictionary) -> void:
	var phase := str(view.get("phase", "waiting"))
	var winners: Array = view.get("winners", [])
	if phase != "showdown" or winners.is_empty():
		visible = false
		return
	visible = true
	var w: Dictionary = winners[0]
	title.text = "%s 以【%s】赢得 %s" % [str(w["player_name"]), str(w.get("hand_name", "")), Design.money(int(w["amount"]))]
	if winners.size() > 1:
		var others: Array[String] = []
		for i in range(1, winners.size()):
			others.append(str(winners[i]["player_name"]))
		title.text += "　·　" + "、".join(others) + " 分得余池"
	sub.text = "第 %d 局 · 底池 %s" % [int(view.get("hand_number", 0)), Design.money(int(view.get("pot_total", view.get("pot", 0))))]
	_next_at = float(view.get("next_hand_at", 0.0))
	_update_countdown()


func _process(_delta: float) -> void:
	if visible:
		_update_countdown()


func _update_countdown() -> void:
	if _next_at <= 0.0:
		next_btn.text = "立即下一局"
		return
	var left := maxf(0.0, _next_at - Time.get_unix_time_from_system())
	next_btn.text = "立即下一局 (%ds)" % int(ceil(left))
