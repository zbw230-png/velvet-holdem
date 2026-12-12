class_name Design
extends RefCounted

## Velvet Hold'em design tokens + theme, matching the repo's DESIGN.md
## ("Restrained Private-Club Editorial": obsidian canvas, brushed brass, hairlines).

const CANVAS := Color("0a0c0d")
const CANVAS_DEEP := Color("070909")
const SURFACE := Color("0d1012")
const SURFACE_2 := Color("111518")
const HAIRLINE := Color(1.0, 1.0, 1.0, 0.08)
const HAIRLINE_STRONG := Color(1.0, 1.0, 1.0, 0.14)
const INK := Color("f3f1ec")
const INK_2 := Color("9aa5a0")
const MUTED := Color("76807b")
const BRASS := Color("d4a853")
const BRASS_LIGHT := Color("e8cf96")
const BRASS_DARK := Color("8f6b1e")
const SAGE := Color("8cc9aa")
const CRIMSON := Color("e07a7a")
const CRIMSON_DIM := Color(0.878, 0.478, 0.478, 0.35)
const CAUTION := Color("d9a760")
const FELT := Color("35705a")

const FONT_SANS := "res://assets/fonts/NotoSansSC.ttf"
const FONT_SANS_BOLD := "res://assets/fonts/NotoSansSC-Bold.otf"
const FONT_SERIF := "res://assets/fonts/CormorantGaramond.ttf"

static var _sans_cache: Dictionary = {}
static var _serif_cache: Dictionary = {}
static var _bold_font: Font = null


static func sans(weight: int = 400) -> Font:
	if _sans_cache.has(weight):
		return _sans_cache[weight]
	var base: FontFile = load(FONT_SANS)
	var fv := FontVariation.new()
	fv.base_font = base
	fv.variation_opentype = {"wght": weight}
	_sans_cache[weight] = fv
	return fv


static func sans_bold() -> Font:
	if _bold_font == null:
		var f = load(FONT_SANS_BOLD)
		if f == null:
			f = sans(700)
		_bold_font = f
	return _bold_font


static func serif(weight: int = 500, tracking: int = 0) -> Font:
	var key := "%d_%d" % [weight, tracking]
	if _serif_cache.has(key):
		return _serif_cache[key]
	var base: FontFile = load(FONT_SERIF)
	var fv := FontVariation.new()
	fv.base_font = base
	fv.variation_opentype = {"wght": weight}
	if tracking != 0:
		fv.spacing_glyph = tracking
	_serif_cache[key] = fv
	return fv


static func box(bg: Color, radius: int = 8, border: Color = Color.TRANSPARENT, border_w: int = 0,
		pad_h: int = 0, pad_v: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border_w > 0:
		sb.border_color = border
		sb.set_border_width_all(border_w)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.anti_aliasing = true
	return sb


static func font_size_style(fs: int, color: Color) -> Dictionary:
	return {"font": sans(400), "font_size": fs, "font_color": color}


static func label(text: String, fs: int = 13, color: Color = INK, weight: int = 400) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", sans(weight))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func serif_label(text: String, fs: int = 22, color: Color = INK, weight: int = 500, tracking: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", serif(weight, tracking))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func panel(bg: Color = SURFACE, radius: int = 8, border: Color = HAIRLINE, border_w: int = 1) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg, radius, border, border_w))
	return p


static func flat_panel(bg: Color, radius: int = 8, border: Color = HAIRLINE, border_w: int = 1) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", box(bg, radius, border, border_w))
	return p


## kind: "primary" | "ghost" | "danger" | "quiet"
static func button(text: String, kind: String = "ghost", fs: int = 13, h: int = 36) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_font_override("font", sans(600 if kind == "primary" else 500))
	b.add_theme_font_size_override("font_size", fs)

	var normal: StyleBoxFlat
	var hover: StyleBoxFlat
	var pressed: StyleBoxFlat
	var fg: Color
	match kind:
		"primary":
			normal = box(BRASS, 6, Color(0, 0, 0, 0), 0, 16, 0)
			hover = box(BRASS_LIGHT, 6, Color(0, 0, 0, 0), 0, 16, 0)
			pressed = box(BRASS_DARK, 6, Color(0, 0, 0, 0), 0, 16, 0)
			fg = Color("15120b")
		"danger":
			normal = box(Color(1, 1, 1, 0.02), 6, Color(1, 1, 1, 0.10), 1, 14, 0)
			hover = box(Color(0.878, 0.478, 0.478, 0.10), 6, CRIMSON_DIM, 1, 14, 0)
			pressed = box(Color(0.878, 0.478, 0.478, 0.16), 6, CRIMSON_DIM, 1, 14, 0)
			fg = CRIMSON
		"quiet":
			normal = box(Color(1, 1, 1, 0.0), 6, Color(0, 0, 0, 0), 0, 8, 0)
			hover = box(Color(1, 1, 1, 0.05), 6, Color(0, 0, 0, 0), 0, 8, 0)
			pressed = box(Color(1, 1, 1, 0.08), 6, Color(0, 0, 0, 0), 0, 8, 0)
			fg = INK_2
		_:
			normal = box(Color(1, 1, 1, 0.02), 6, Color(1, 1, 1, 0.12), 1, 14, 0)
			hover = box(Color(1, 1, 1, 0.06), 6, Color(1, 1, 1, 0.20), 1, 14, 0)
			pressed = box(Color(1, 1, 1, 0.09), 6, Color(1, 1, 1, 0.24), 1, 14, 0)
			fg = INK

	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", box(Color(1, 1, 1, 0.02), 6, Color(1, 1, 1, 0.06), 1, 14, 0))
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg if kind != "quiet" else INK)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.22))
	return b


static func hairline_h() -> ColorRect:
	var r := ColorRect.new()
	r.color = HAIRLINE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func hairline_v(height: int) -> ColorRect:
	var r := ColorRect.new()
	r.color = HAIRLINE
	r.custom_minimum_size = Vector2(1, height)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if n < 0 else "") + out


static func money(n: int) -> String:
	return fmt(n)
