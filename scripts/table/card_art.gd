class_name CardArt
extends Node

## Builds all 52 card faces + the card back as SubViewport textures once at
## startup, so 3D cards can be simple quads with crisp, font-rendered faces.

const DW := 256          # design units (drawing coordinates)
const DH := 358
const SCALE := 1.0       # texture resolution multiplier
const W := int(DW * SCALE)
const H := int(DH * SCALE)

var _viewports: Dictionary = {}      # card_id -> SubViewport
var _back_vp: SubViewport


class CardFace extends Control:
	var card_id: int = 0
	var back: bool = false

	func _draw() -> void:
		var s := size.x / float(CardArt.DW)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
		var w := float(CardArt.DW)
		var h := float(CardArt.DH)
		var r := 16.0
		var rect := Rect2(Vector2(2, 2), Vector2(w - 4, h - 4))
		if back:
			_draw_back(rect, r, s)
			return

		var face_color := Color("faf8f2")
		var edge := Color("ded7c6")
		draw_style_box(_rounded(face_color, r, edge, 1.5), rect)

		var suit: int = HandEval.suit_of(card_id)
		var rank: int = HandEval.rank_of(card_id)
		var ink := Color("a3151f") if suit == 1 or suit == 2 else Color("0f1116")
		var glyph: String = HandEval.SUIT_GLYPHS[suit]
		var rank_text: String = HandEval.rank_label(rank)

		var f_rank := Design.sans_bold()
		var f_pip := Design.sans(400)

		# top-left index
		draw_string(f_rank, Vector2(14, 78), rank_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 68, ink)
		draw_string(f_pip, Vector2(18, 124), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, ink)

		# bottom-right mirrored index
		draw_set_transform(Vector2(w * s, h * s), PI, Vector2(s, s))
		draw_string(f_rank, Vector2(20, 78), rank_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 68, ink)
		draw_string(f_pip, Vector2(24, 124), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, ink)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))

		# centre motif
		if rank >= 11 and rank <= 13:
			draw_string(f_rank, Vector2(0, 244), rank_text, HORIZONTAL_ALIGNMENT_CENTER, w, 124, ink)
			draw_string(f_pip, Vector2(0, 296), glyph, HORIZONTAL_ALIGNMENT_CENTER, w, 42, ink)
		elif rank == 14:
			draw_string(f_pip, Vector2(0, 246), glyph, HORIZONTAL_ALIGNMENT_CENTER, w, 132, ink)
		else:
			draw_string(f_pip, Vector2(0, 248), glyph, HORIZONTAL_ALIGNMENT_CENTER, w, 118, ink)

	func _draw_back(rect: Rect2, r: float, s: float) -> void:
		draw_style_box(_rounded(Color("1b4a37"), r, Color("d8b271"), 3.0), rect)
		var inner := rect.grow(-14)
		draw_style_box(_rounded(Color(0, 0, 0, 0), 10, Color(0.88, 0.75, 0.47, 0.75), 1.5), inner)
		# guilloche lattice
		var col := Color(0.88, 0.75, 0.47, 0.13)
		var step := 26.0
		var x := inner.position.x - inner.size.y
		while x < inner.position.x + inner.size.x:
			draw_line(Vector2(x, inner.position.y), Vector2(x + inner.size.y, inner.position.y + inner.size.y), col, 1.0)
			draw_line(Vector2(x, inner.position.y + inner.size.y), Vector2(x + inner.size.y, inner.position.y), col, 1.0)
			x += step
		# centre medallion
		var c := rect.get_center()
		draw_circle(c, 62, Color("0f2a20"))
		draw_arc(c, 62, 0, TAU, 64, Color(0.88, 0.75, 0.47, 0.8), 1.4, true)
		draw_arc(c, 52, 0, TAU, 64, Color(0.88, 0.75, 0.47, 0.4), 1.0, true)
		draw_string(Design.serif(500), Vector2(c.x - 62, c.y + 30), "V", HORIZONTAL_ALIGNMENT_CENTER, 124, 92, Color("e8cf96"))
		draw_string(Design.sans(500), Vector2(c.x - 62, c.y + 52), "VELVET", HORIZONTAL_ALIGNMENT_CENTER, 124, 14, Color(0.91, 0.81, 0.59, 0.8))

	func _rounded(bg: Color, radius: float, border: Color, bw: float) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.set_corner_radius_all(int(radius))
		sb.border_color = border
		sb.set_border_width_all(int(bw))
		sb.anti_aliasing = true
		return sb


func _ready() -> void:
	name = "CardArt"
	for i in 52:
		_viewports[i] = _make_viewport(false, i)
	_back_vp = _make_viewport(true, -1)
	# Let the tiny control-based faces lay out and draw once, then freeze them.
	await get_tree().process_frame
	await get_tree().process_frame
	for vp in _viewports.values():
		(vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	_back_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _make_viewport(is_back: bool, card_id: int) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.msaa_2d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.gui_disable_input = true
	var face := CardFace.new()
	face.card_id = card_id
	face.back = is_back
	face.size = Vector2(W, H)
	vp.add_child(face)
	add_child(vp)
	return vp


func face_texture(card_id: int) -> Texture2D:
	var vp: SubViewport = _viewports.get(card_id)
	return vp.get_texture() if vp != null else null


func back_texture() -> Texture2D:
	return _back_vp.get_texture() if _back_vp != null else null
