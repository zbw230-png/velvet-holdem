class_name OnlineModal
extends Control

## Host / join dialog for the LAN table.

signal create_requested(port: int)
signal start_requested
signal join_requested(ip: String, port: int)
signal closed

var _panel: PanelContainer
var _tabs: HBoxContainer
var _host_box: VBoxContainer
var _join_box: VBoxContainer
var _status: Label
var _host_status: Label
var _start_btn: Button
var _create_btn: Button
var _join_btn: Button
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _tab_host: Button
var _tab_join: Button
var _addr: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.024, 0.026, 0.78)
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", Design.box(Color("0c0f11"), 12, Design.HAIRLINE_STRONG, 1))
	_panel.custom_minimum_size = Vector2(600, 0)
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	_panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	var head := HBoxContainer.new()
	col.add_child(head)
	var title := Design.label("联机牌桌", 16, Design.INK, 500)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Design.button("关闭", "quiet", 11, 24)
	close.pressed.connect(_on_close)
	head.add_child(close)

	col.add_child(Design.hairline_h())

	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	col.add_child(_tabs)
	_tab_host = Design.button("创建房间", "ghost", 12, 32)
	_tab_host.custom_minimum_size = Vector2(120, 32)
	_tab_host.pressed.connect(func(): _switch(0))
	_tabs.add_child(_tab_host)
	_tab_join = Design.button("加入房间", "ghost", 12, 32)
	_tab_join.custom_minimum_size = Vector2(120, 32)
	_tab_join.pressed.connect(func(): _switch(1))
	_tabs.add_child(_tab_join)

	# --- host pane
	_host_box = VBoxContainer.new()
	_host_box.add_theme_constant_override("separation", 10)
	col.add_child(_host_box)

	_addr = Design.label("本机地址 127.0.0.1:7777", 12, Design.INK_2, 400)
	_host_box.add_child(_addr)
	var note := Design.label("同一 Wi-Fi 下的朋友用「加入房间」填这个地址即可；房主开局后陪练会自动补满空座。", 10, Design.MUTED, 400)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(552, 0)
	_host_box.add_child(note)

	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 10)
	_host_box.add_child(host_row)
	_create_btn = Design.button("创建房间", "ghost", 12, 38)
	_create_btn.pressed.connect(func(): create_requested.emit(7777))
	host_row.add_child(_create_btn)
	_start_btn = Design.button("开始牌局", "primary", 13, 38)
	_start_btn.disabled = true
	_start_btn.pressed.connect(func(): start_requested.emit())
	host_row.add_child(_start_btn)

	_host_status = Design.label("尚未创建房间", 11, Design.MUTED, 400)
	_host_box.add_child(_host_status)

	# --- join pane
	_join_box = VBoxContainer.new()
	_join_box.add_theme_constant_override("separation", 10)
	_join_box.visible = false
	col.add_child(_join_box)

	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 10)
	_join_box.add_child(ip_row)
	_ip_edit = _line_edit("127.0.0.1", 300)
	ip_row.add_child(_ip_edit)
	_port_edit = _line_edit("7777", 100)
	ip_row.add_child(_port_edit)
	_join_btn = Design.button("连接", "ghost", 12, 34)
	_join_btn.pressed.connect(func():
		join_requested.emit(_ip_edit.text.strip_edges(), int(_port_edit.text)))
	ip_row.add_child(_join_btn)

	_status = Design.label("输入房主屏幕上显示的地址。", 11, Design.MUTED, 400)
	_join_box.add_child(_status)

	col.add_child(Design.hairline_h())
	var foot := Design.label("局域网直连 · ENet 传输 · 房主为牌桌裁判", 10, Design.MUTED, 400)
	col.add_child(foot)

	_switch(0)


func _line_edit(default_text: String, width: int) -> LineEdit:
	var e := LineEdit.new()
	e.text = default_text
	e.custom_minimum_size = Vector2(width, 34)
	e.add_theme_font_override("font", Design.sans(500))
	e.add_theme_font_size_override("font_size", 13)
	e.add_theme_color_override("font_color", Design.INK)
	e.add_theme_color_override("caret_color", Design.BRASS)
	e.add_theme_stylebox_override("normal", Design.box(Color(1, 1, 1, 0.03), 6, Design.HAIRLINE, 1, 10, 4))
	e.add_theme_stylebox_override("focus", Design.box(Color(1, 1, 1, 0.05), 6, Color(Design.BRASS, 0.55), 1, 10, 4))
	return e


func _switch(index: int) -> void:
	_host_box.visible = index == 0
	_join_box.visible = index == 1
	_tab_host.add_theme_color_override("font_color", Design.BRASS_LIGHT if index == 0 else Design.INK_2)
	_tab_join.add_theme_color_override("font_color", Design.BRASS_LIGHT if index == 1 else Design.INK_2)


func open(mode: int = 0) -> void:
	visible = true
	_switch(mode)
	modulate = Color(1, 1, 1, 0)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.16)


func _on_close() -> void:
	visible = false
	closed.emit()


func on_host_created(ip: String, port: int) -> void:
	_create_btn.disabled = true
	_start_btn.disabled = false
	_addr.text = "本机地址 %s:%d" % [ip, port]
	_host_status.text = "房间已创建 · 等待玩家加入（0 人）"


func set_client_count(n: int) -> void:
	if _start_btn.disabled:
		_host_status.text = "房间已创建 · 已连接 %d 人" % n
		return
	_host_status.text = "房间已创建 · 已连接 %d 人" % n


func on_join_status(text: String, ok: bool = false) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Design.SAGE if ok else Design.MUTED)


func on_host_failed(text: String) -> void:
	_host_status.text = text


func close_modal() -> void:
	visible = false
