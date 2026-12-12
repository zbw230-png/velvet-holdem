class_name SeatPlate
extends Control

## In-game seat plate: avatar, name, chips, blind/dealer marker, live action,
## action timer — the restrained private-club style from DESIGN.md.
## `compact` switches to the phone layout (smaller plate, tighter type).

var is_hero := false
var compact := false
var pdata: Dictionary = {}
var vdata: Dictionary = {}
var active := false
var _glow := 0.0

var plate_size := Vector2(218, 68)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = plate_size
	size = plate_size
	set_process(true)


func set_compact(on: bool) -> void:
	if compact == on:
		return
	compact = on
	_apply_size()
	queue_redraw()


func _apply_size() -> void:
	if compact:
		plate_size = Vector2(216, 54) if is_hero else Vector2(152, 46)
	else:
		plate_size = Vector2(340, 84) if is_hero else Vector2(218, 68)
	custom_minimum_size = plate_size
	size = plate_size


func set_data(p: Dictionary, view: Dictionary) -> void:
	pdata = p
	vdata = view
	_apply_size()
	queue_redraw()


func _process(delta: float) -> void:
	# gentle pulse on the acting seat
	if active:
		_glow = minf(1.0, _glow + delta * 4.0)
	else:
		_glow = maxf(0.0, _glow - delta * 4.0)
	if active:
		queue_redraw()


func _draw() -> void:
	if pdata.is_empty():
		return
	var w := size.x
	var h := size.y
	var folded: bool = bool(pdata.get("folded", false))
	var all_in: bool = bool(pdata.get("all_in", false))
	var chips := int(pdata.get("chips", 0))
	var name := str(pdata.get("name", ""))
	var seat := int(pdata.get("seat", 0))
	var dealer := int(vdata.get("dealer_seat", -1)) == seat
	var sb := int(vdata.get("sb_seat", -1)) == seat
	var bb := int(vdata.get("bb_seat", -1)) == seat

	var winner_amount := 0
	var winner_hand := ""
	for win in vdata.get("winners", []):
		if str(win["player_id"]) == str(pdata.get("id", "")):
			winner_amount = int(win["amount"])
			winner_hand = str(win.get("hand_name", ""))

	var border := Design.HAIRLINE
	if winner_amount > 0:
		border = Design.BRASS
	elif active:
		border = Color(Design.BRASS, 0.75 + 0.25 * _glow)
	elif is_hero:
		border = Design.HAIRLINE_STRONG

	var bg := Color(0.078, 0.086, 0.09, 0.93) if is_hero else Color(0.062, 0.070, 0.074, 0.92)
	if folded:
		bg = Color(0.055, 0.059, 0.062, 0.86)
	draw_style_box(Design.box(bg, 10 if not compact else 8, border, 1), Rect2(Vector2.ZERO, size))

	var dim := 0.42 if folded else 1.0
	var pad := 9.0 if compact else 14.0
	var avatar_r := (11.0 if not is_hero else 13.0) if compact else (20.0 if is_hero else 17.0)
	var avatar_c := Vector2(pad + avatar_r, h * 0.5 - (1.0 if compact else 2.0))
	var ink := Color(Design.INK, dim)
	var ink2 := Color(Design.INK_2, dim)
	var brass := Color(Design.BRASS_LIGHT, dim)

	# avatar
	var avatar_fill := Color("1c2226") if not is_hero else Color("232a2d")
	if all_in:
		avatar_fill = Color("2b2118")
	draw_circle(avatar_c, avatar_r, avatar_fill)
	var ring := Design.HAIRLINE_STRONG if not is_hero else Color(Design.BRASS, 0.55)
	if active:
		ring = Design.BRASS
	draw_arc(avatar_c, avatar_r, 0, TAU, 40, ring, 1.0 if compact else 1.2, true)
	var initial := name.substr(0, 1) if name.length() > 0 else "?"
	draw_string(Design.serif(600), Vector2(avatar_c.x - avatar_r, avatar_c.y + avatar_r * 0.38),
		initial, HORIZONTAL_ALIGNMENT_CENTER, avatar_r * 2.0, int(avatar_r * 1.05), Color(Design.INK, 0.88 * dim))

	var gap := 8.0 if compact else 12.0
	var text_x := avatar_c.x + avatar_r + gap
	var name_size: float = (11.0 if is_hero else 10.0) if compact else (15.0 if is_hero else 13.0)
	var chips_size: float = (13.0 if is_hero else 11.5) if compact else (17.0 if is_hero else 15.0)
	var top_y: float = (20.0 if is_hero else 18.0) if compact else (32.0 if is_hero else 25.0)
	var chips_dy: float = (15.0 if is_hero else 14.0) if compact else 24.0
	var status_size: float = 8.5 if compact else 11.5
	var status_w := 60.0 if compact else 90.0
	var right_pad := 8.0 if compact else 14.0

	# name
	draw_string(Design.sans(500), Vector2(text_x, top_y), name, HORIZONTAL_ALIGNMENT_LEFT,
		maxf(10.0, w - text_x - (30.0 if compact else 56.0)), name_size, ink)

	# chips
	var chips_text := Design.money(chips)
	var chips_w := Design.sans(500).get_string_size(chips_text, HORIZONTAL_ALIGNMENT_LEFT, -1, chips_size).x
	draw_string(Design.sans(500), Vector2(text_x, top_y + chips_dy), chips_text, HORIZONTAL_ALIGNMENT_LEFT, -1, chips_size, brass)
	if winner_amount > 0:
		draw_string(Design.sans(500), Vector2(text_x + chips_w + 6.0, top_y + chips_dy),
			"＋" + Design.money(winner_amount), HORIZONTAL_ALIGNMENT_LEFT, -1, 9.0 if compact else 12.0, Design.SAGE)

	# live action / status, right aligned
	var status := str(pdata.get("last_action", ""))
	var status_color := ink2
	if winner_amount > 0:
		status = winner_hand
		status_color = Design.BRASS_LIGHT
	if all_in and status == "":
		status = "全下"
	if folded:
		status = "已弃牌"
		status_color = Color(Design.MUTED, 0.75)
	elif status.begins_with("全下"):
		status_color = Design.CAUTION
	if status != "":
		draw_string(Design.sans(500), Vector2(w - right_pad - status_w, top_y), status,
			HORIZONTAL_ALIGNMENT_RIGHT, status_w, status_size, status_color)

	# timer
	if active:
		var deadline := float(vdata.get("turn_deadline", 0.0))
		var timeout := maxf(1.0, float(vdata.get("turn_timeout", 30.0)))
		var frac := clampf((deadline - Time.get_unix_time_from_system()) / timeout, 0.0, 1.0)
		var bar := Rect2(1.0, h - 2.5, (w - 2.0) * frac, 1.5)
		draw_rect(bar, Design.BRASS)
		draw_string(Design.sans(500), Vector2(w - right_pad - 34.0, top_y + chips_dy),
			"%ds" % int(ceil(maxf(0.0, deadline - Time.get_unix_time_from_system()))),
			HORIZONTAL_ALIGNMENT_RIGHT, 34, status_size, Design.MUTED)
	elif status == "" and bool(pdata.get("in_hand", false)) and not folded:
		draw_string(Design.sans(400), Vector2(w - right_pad - 20.0, top_y), "·",
			HORIZONTAL_ALIGNMENT_RIGHT, 20, 12, Design.MUTED)

	# dealer / blind markers (once, top-right)
	var badge_text := ""
	if dealer:
		badge_text = "D"
	elif sb:
		badge_text = "SB"
	elif bb:
		badge_text = "BB"
	if badge_text != "":
		if compact:
			var dr := 6.0
			var dc := Vector2(w - 10.0, h - 9.0)
			draw_circle(dc, dr, Color(Design.BRASS, 0.92))
			draw_string(Design.sans(700), Vector2(dc.x - dr, dc.y + 3.5), badge_text.substr(0, 1),
				HORIZONTAL_ALIGNMENT_CENTER, dr * 2.0, 8, Color("15120b"))
		else:
			var bw := 16.0 if badge_text == "D" else 22.0
			var br := Rect2(w - bw - 8.0, h - 20.0, bw, 14.0)
			if badge_text == "D":
				draw_circle(Vector2(br.position.x + 7.0, br.position.y + 7.0), 7.5, Color(Design.BRASS, 0.92))
				draw_string(Design.sans(700), Vector2(br.position.x + 7.0 - 7.5, br.position.y + 11.0), "D",
					HORIZONTAL_ALIGNMENT_CENTER, 15, 9, Color("15120b"))
			else:
				draw_style_box(Design.box(Color(1, 1, 1, 0.05), 4, Design.HAIRLINE, 1), br)
				draw_string(Design.sans(600), Vector2(br.position.x, br.position.y + 10.5), badge_text,
					HORIZONTAL_ALIGNMENT_CENTER, bw, 8.5, Design.BRASS_LIGHT)

	if all_in and not folded and not compact:
		var tag := Rect2(w - 48.0, h - 40.0, 38.0, 15.0)
		draw_style_box(Design.box(Color(0.85, 0.65, 0.38, 0.12), 4, Color(0.85, 0.65, 0.38, 0.3), 1), tag)
		draw_string(Design.sans(600), Vector2(tag.position.x, tag.position.y + 11.0), "全下",
			HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 9, Design.CAUTION)
