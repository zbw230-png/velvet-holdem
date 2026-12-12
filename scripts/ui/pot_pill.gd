class_name PotPill
extends PanelContainer

## "底池 210 | 翻牌圈 | 3/6 人" pill above the table.

var _pot: Label
var _street: Label
var _count: Label
var _box: HBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", Design.box(Color(0.043, 0.051, 0.055, 0.88), 14, Design.HAIRLINE, 1))

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	add_child(margin)

	_box = HBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(_box)

	_pot = Design.label("底池 0", 12, Design.MUTED, 500)
	_street = Design.label("等待开局", 12, Design.INK_2, 500)
	_count = Design.label("", 12, Design.MUTED, 400)
	_box.add_child(_pot)
	_box.add_child(_sep())
	_box.add_child(_street)
	_box.add_child(_sep())
	_box.add_child(_count)


func _sep() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(1, 1, 1, 0.10)
	r.custom_minimum_size = Vector2(1, 10)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func set_data(view: Dictionary) -> void:
	var pot := int(view.get("pot", 0))
	if str(view.get("phase", "")) == "showdown":
		pot = int(view.get("pot_total", pot))
	_pot.text = "底池 " + Design.money(pot)
	_pot.add_theme_color_override("font_color", Design.MUTED)
	var street := str(view.get("phase", "waiting"))
	_street.text = str(PokerEngine.STREET_LABELS.get(street, "等待开局"))
	var players: Array = view.get("players", [])
	var in_hand := 0
	for p in players:
		if bool(p.get("in_hand", false)) and not bool(p.get("folded", false)):
			in_hand += 1
	_count.text = "%d/%d 人" % [in_hand, players.size()]
	reset_size()
