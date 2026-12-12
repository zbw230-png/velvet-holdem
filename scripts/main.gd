extends Node

## Velvet Hold'em — main scene: 3D table, HUD, table session and bot loop.

const SEATS := PokerEngine.MAX_SEATS
const DECK_ORIGIN := Vector3(0, 0.02, -0.26)

var table: TableBuilder
var cam: Camera3D
var world: Node3D
var sfx: Sfx

var cam_target := Vector3(0, 0.74, -0.02)
var cam_yaw := 0.0
var cam_pitch := 0.62
var cam_dist := 3.70
var cam_yaw_goal := 0.0
var cam_pitch_goal := 0.62
var cam_dist_goal := 3.70
var top_down := false

var hud: CanvasLayer
var ui_root: Control
var top_bar: TopBar
var pot_pill: PotPill
var seat_plates: Array[SeatPlate] = []
var hero_plate: SeatPlate
var dock: ActionDock
var banner: WinnerBanner
var log_panel: LogPanel
var title_screen: TitleScreen
var ranking_modal: OverlayModal
var settings_modal: OverlayModal
var online_modal: OnlineModal
var toast_label: Label
var toast_box: PanelContainer

var net: NetTable
var net_mode := ""            # "" | "host" | "client"
var net_clients: Dictionary = {}   # peer_id -> {"name": String, "player_id": String}
var my_player_id := "hero"

var state: Dictionary = {}
var view: Dictionary = {}
var human_id := "hero"
var human_seat := 0
var session_active := false
var auto_play := false
var auto_next := true
var demo_mode := false
var _debug_ui := ""
var _auto_bots := 5
var _auto_mode := "cash"
var _host_test := false
var _join_ip := ""
var _ui_test := false
var _ui_test_done := false
var compact := false
var web_params: Dictionary = {}
var _rotate_overlay: Control
var _rotate_glyph: Control
var _rotate_title: Label
var _rotate_hint: Label
var _orbiting := false
var rng := RandomNumberGenerator.new()

var bot_think_at := 0.0
var auto_play_at := 0.0
var last_hand := -1
var last_pot := -1
var last_bets: Dictionary = {}
var board_views: Array = []
var seat_views: Dictionary = {}
var bet_chips_root: Node3D
var dealer_button: Node3D

var shot_path := ""
var shot_frames := 40
var shot_at := -1.0
var fast_mode := false
var _frame_count := 0
var _elapsed := 0.0
var _toast_tween: Tween
var _session_over := false
var _last_phase := ""


func _ready() -> void:
	rng.randomize()
	_parse_args()
	_read_web_params()
	_configure_display()
	_build_world()
	sfx = Sfx.new()
	add_child(sfx)
	net = NetTable.new()
	net.name = "NetTable"
	add_child(net)
	_connect_net()
	_build_hud()
	get_tree().root.size_changed.connect(_on_window_resized)
	if demo_mode:
		_show_demo()
	elif _host_test or _join_ip != "":
		title_screen.open()
	elif auto_play:
		_start_session({"name": str(web_params.get("name", "林深")), "chips": 2000, "sb": 10, "bb": 20, "bots": _auto_bots, "mode": _auto_mode})
	elif web_params.get("auto", "") == "1":
		_auto_bots = int(web_params.get("bots", "5"))
		_start_session({"name": str(web_params.get("name", "林深")), "chips": 2000, "sb": 10, "bb": 20, "bots": _auto_bots, "mode": "cash"})
	else:
		title_screen.open()
	set_process(true)
	if _host_test:
		_host_test_flow()
	elif _join_ip != "":
		_on_online_join(_join_ip, 7777)
	if _debug_ui != "":
		_apply_debug_ui()


## Web builds can be driven from the URL, e.g. /?auto=1&bots=5&name=Lin
func _read_web_params() -> void:
	if not OS.has_feature("web"):
		return
	var raw = JavaScriptBridge.eval(
		"JSON.stringify(Object.fromEntries(new URLSearchParams(location.search)))", true)
	if raw is String and raw != "":
		var parsed = JSON.parse_string(raw)
		if parsed is Dictionary:
			web_params = parsed


func _host_test_flow() -> void:
	_on_online_create()
	await get_tree().create_timer(7.0).timeout
	_on_online_start()


func _apply_debug_ui() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	match _debug_ui:
		"log":
			log_panel.visible = true
			log_panel.set_data(view)
		"rankings":
			_show_rankings()
		"settings":
			_show_settings()
		"start":
			title_screen._on_start()


## Phone / small-window layout: shrink the logical canvas so type and touch
## targets stay readable while the 3D framing stays the same.
func _configure_display() -> void:
	var win := get_window()
	var want := win.size.x < 1000 or win.size.y < 640
	compact = want
	var base := Vector2i(820, 462) if want else Vector2i(1440, 810)
	if win.content_scale_size != base:
		win.content_scale_size = base


func _on_window_resized() -> void:
	var win := get_window()
	var want := win.size.x < 1000 or win.size.y < 640
	var base := Vector2i(820, 462) if want else Vector2i(1440, 810)
	if win.content_scale_size != base:
		win.content_scale_size = base
	if want != compact:
		compact = want
		_apply_compact()


func _apply_compact() -> void:
	if dock == null:
		return
	dock.set_compact(compact)
	for plate in seat_plates:
		plate.set_compact(compact)
	hero_plate.set_compact(compact)
	top_bar.set_compact(compact)
	title_screen.set_compact(compact)
	log_panel.set_compact(compact)
	banner.set_compact(compact)
	log_panel.visible = false


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot_path = arg.substr(7)
		elif arg.begins_with("--frames="):
			shot_frames = int(arg.substr(9))
		elif arg == "--demo":
			demo_mode = true
		elif arg == "--auto":
			auto_play = true
		elif arg == "--fast":
			fast_mode = true
		elif arg.begins_with("--shot-at="):
			shot_at = float(arg.substr(10))
		elif arg.begins_with("--seed="):
			rng.seed = int(arg.substr(7))
		elif arg.begins_with("--ui="):
			_debug_ui = arg.substr(5)
		elif arg.begins_with("--bots="):
			_auto_bots = int(arg.substr(7))
		elif arg.begins_with("--mode="):
			_auto_mode = arg.substr(7)
		elif arg == "--host":
			_host_test = true
		elif arg.begins_with("--join="):
			_join_ip = arg.substr(7)
		elif arg == "--uitest":
			_ui_test = true


# ---------------------------------------------------------------------------
# World
# ---------------------------------------------------------------------------

func _build_world() -> void:
	world = Node3D.new()
	world.name = "World"
	add_child(world)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("07090a")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("2a3438")
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 0.88
	e.glow_enabled = true
	e.glow_intensity = 0.3
	e.glow_bloom = 0.05
	e.glow_hdr_threshold = 1.2
	e.ssao_enabled = true
	e.ssao_intensity = 1.4
	e.ssao_radius = 1.1
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.05
	e.adjustment_saturation = 1.0
	env.environment = e
	world.add_child(env)

	table = TableBuilder.new()
	world.add_child(table)
	table.build()
	bet_chips_root = Node3D.new()
	bet_chips_root.position.y = TableBuilder.TABLE_TOP_Y
	table.add_child(bet_chips_root)
	dealer_button = table.make_dealer_button(table.seats_root)

	var key := SpotLight3D.new()
	key.position = Vector3(0, 4.0, 0.6)
	key.rotation_degrees = Vector3(-90, 0, 0)
	key.light_color = Color("ffe2b8")
	key.light_energy = 2.0
	key.spot_range = 12.0
	key.spot_angle = 58.0
	key.spot_angle_attenuation = 0.85
	key.spot_attenuation = 1.0
	key.shadow_enabled = true
	key.shadow_bias = 0.02
	key.shadow_blur = 1.4
	key.light_specular = 0.5
	world.add_child(key)

	var warm := OmniLight3D.new()
	warm.position = Vector3(-2.6, 1.7, -1.6)
	warm.light_color = Color("d4a853")
	warm.light_energy = 3.0
	warm.omni_range = 7.0
	warm.light_specular = 0.3
	world.add_child(warm)

	var cool := OmniLight3D.new()
	cool.position = Vector3(2.8, 1.2, 2.0)
	cool.light_color = Color("93b7c9")
	cool.light_energy = 1.4
	cool.omni_range = 8.0
	world.add_child(cool)

	cam = Camera3D.new()
	cam.name = "Camera"
	cam.fov = 42.0
	cam.near = 0.05
	cam.far = 60.0
	world.add_child(cam)
	_update_camera(0.0)


func _update_camera(delta: float) -> void:
	var t := clampf(delta * 8.0, 0.0, 1.0) if delta > 0.0 else 1.0
	cam_yaw = lerp(cam_yaw, cam_yaw_goal, t)
	cam_pitch = lerp(cam_pitch, cam_pitch_goal, t)
	cam_dist = lerp(cam_dist, cam_dist_goal, t)
	var dir := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch))
	cam.global_position = cam_target + dir * cam_dist
	cam.look_at(cam_target, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			cam_dist_goal = clampf(cam_dist_goal - 0.22, 1.9, 6.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			cam_dist_goal = clampf(cam_dist_goal + 0.22, 1.9, 6.0)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_orbiting = mb.pressed
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _orbiting or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			cam_yaw_goal -= mm.relative.x * 0.006
			cam_pitch_goal = clampf(cam_pitch_goal + mm.relative.y * 0.004, 0.10, 1.50)
	elif event is InputEventScreenDrag:
		# native touch drag (some platforms do not emulate a mouse)
		var sd := event as InputEventScreenDrag
		cam_yaw_goal -= sd.relative.x * 0.006
		cam_pitch_goal = clampf(cam_pitch_goal + sd.relative.y * 0.004, 0.10, 1.50)
	elif event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event.keycode)


func _handle_key(key: int) -> void:
	match key:
		KEY_SPACE:
			_toggle_view()
		KEY_F:
			dock.press_fold()
		KEY_C:
			dock.press_call()
		KEY_R:
			dock.press_raise()
		KEY_L:
			_toggle_log()
		KEY_ESCAPE:
			if ranking_modal.visible:
				ranking_modal.close_modal()
			elif settings_modal.visible:
				settings_modal.close_modal()
			elif log_panel.visible:
				log_panel.visible = false


func _toggle_view() -> void:
	top_down = not top_down
	if top_down:
		cam_pitch_goal = 1.48
		cam_dist_goal = 4.0
		cam_yaw_goal = 0.0
	else:
		cam_pitch_goal = 0.62
		cam_dist_goal = 3.70


func _toggle_log() -> void:
	log_panel.visible = not log_panel.visible
	if log_panel.visible:
		log_panel.set_data(view)


# ---------------------------------------------------------------------------
# HUD
# ---------------------------------------------------------------------------

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "HUD"
	add_child(hud)

	ui_root = Control.new()
	ui_root.name = "UIRoot"
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(ui_root)

	var vig := ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vig_mat := ShaderMaterial.new()
	vig_mat.shader = load("res://scripts/ui/vignette.gdshader")
	vig.material = vig_mat
	ui_root.add_child(vig)

	top_bar = TopBar.new()
	ui_root.add_child(top_bar)
	top_bar.view_toggle.connect(_toggle_view)
	top_bar.log_toggle.connect(_toggle_log)
	top_bar.rankings.connect(_show_rankings)
	top_bar.settings.connect(_show_settings)
	top_bar.leave_table.connect(_leave_table)

	pot_pill = PotPill.new()
	pot_pill.visible = false
	ui_root.add_child(pot_pill)

	for i in SEATS:
		var plate := SeatPlate.new()
		plate.visible = false
		ui_root.add_child(plate)
		seat_plates.append(plate)

	hero_plate = SeatPlate.new()
	hero_plate.is_hero = true
	hero_plate.visible = false
	ui_root.add_child(hero_plate)

	dock = ActionDock.new()
	ui_root.add_child(dock)
	dock.visible = false
	dock.action_requested.connect(_on_human_action)

	banner = WinnerBanner.new()
	ui_root.add_child(banner)
	banner.next_hand.connect(_start_next_hand)
	banner.rebuy.connect(_rebuy_human)

	log_panel = LogPanel.new()
	ui_root.add_child(log_panel)

	ranking_modal = OverlayModal.new()
	ui_root.add_child(ranking_modal)

	settings_modal = OverlayModal.new()
	ui_root.add_child(settings_modal)

	online_modal = OnlineModal.new()
	ui_root.add_child(online_modal)
	online_modal.create_requested.connect(_on_online_create)
	online_modal.start_requested.connect(_on_online_start)
	online_modal.join_requested.connect(_on_online_join)

	toast_box = PanelContainer.new()
	toast_box.add_theme_stylebox_override("panel", Design.box(Color(0.043, 0.049, 0.052, 0.96), 8, Design.HAIRLINE_STRONG, 1, 14, 8))
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.visible = false
	ui_root.add_child(toast_box)
	toast_label = Design.label("", 12, Design.INK, 500)
	toast_box.add_child(toast_label)

	title_screen = TitleScreen.new()
	ui_root.add_child(title_screen)
	title_screen.hide()
	title_screen.start_requested.connect(_on_start_requested)
	title_screen.online_requested.connect(_on_online_requested)

	_build_rotate_overlay()
	_apply_compact()


func _build_rotate_overlay() -> void:
	_rotate_overlay = Control.new()
	_rotate_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rotate_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_rotate_overlay.visible = false
	ui_root.add_child(_rotate_overlay)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.031, 0.036, 0.039, 0.985)
	_rotate_overlay.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rotate_overlay.add_child(center)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	center.add_child(col)

	var center_box := CenterContainer.new()
	center_box.custom_minimum_size = Vector2(0, 64)
	col.add_child(center_box)
	var glyph := RotateGlyph.new()
	center_box.add_child(glyph)
	_rotate_glyph = glyph

	var title := Design.label("请将手机横屏", 16, Design.INK, 500)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	_rotate_title = title

	var hint := Design.label("横屏后牌桌会自动铺满屏幕", 11, Design.INK_2, 400)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)
	_rotate_hint = hint


func _process(delta: float) -> void:
	_elapsed += delta
	_update_camera(delta)
	_tick_game()
	_layout_hud()
	if _ui_test and not _ui_test_done:
		_run_ui_test()
	if shot_path != "":
		_frame_count += 1
		if shot_at >= 0.0:
			if _elapsed >= shot_at:
				_capture(shot_path)
				get_tree().quit()
		elif _frame_count == shot_frames:
			_capture(shot_path)
			get_tree().quit()


func _capture(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("saved screenshot: ", path, " ", img.get_size())


## Drives the real dock buttons once it is the human's turn, so the click path
## (dock -> engine -> refresh) is exercised in an automated run.
func _run_ui_test() -> void:
	if state.is_empty() or str(state["phase"]) in ["waiting", "showdown"]:
		return
	if str(state["current_turn"]) != human_id:
		return
	var act := PokerEngine.available_actions(state, human_id)
	if act.is_empty():
		return
	_ui_test_done = true
	if bool(act["can_check"]):
		dock.press_call()
	else:
		dock.press_call()
	print("UI-ACTION-OK after=", str(state["last_action"].get("label", "")), " pot=", int(state["pot"]))
	if shot_path == "":
		await get_tree().create_timer(0.4).timeout
		get_tree().quit()


## Seats are drawn relative to the viewer, so the local player always sits at the
## bottom of the table (the host's seat 0 stays put).
func _slot(seat: int) -> int:
	return posmod(seat - human_seat, SEATS)


func _layout_hud() -> void:
	var vp := get_viewport().get_visible_rect().size
	ui_root.size = vp
	title_screen.size = vp
	ranking_modal.size = vp
	settings_modal.size = vp
	online_modal.size = vp
	if _rotate_overlay != null:
		_rotate_overlay.size = vp
		_rotate_overlay.visible = vp.x < vp.y * 0.95
		var base_size := clampf(minf(vp.x, vp.y) * 0.09, 14.0, 40.0)
		if _rotate_title != null:
			_rotate_glyph.custom_minimum_size = Vector2(base_size * 2.4, base_size * 2.4)
			_rotate_title.add_theme_font_size_override("font_size", int(base_size))
			_rotate_hint.add_theme_font_size_override("font_size", int(base_size * 0.55))
	top_bar.visible = not title_screen.visible and not _rotate_overlay.visible
	top_bar.position = Vector2.ZERO
	top_bar.size = Vector2(vp.x, 40 if compact else 48)

	if compact:
		pot_pill.position = Vector2(vp.x * 0.5 - pot_pill.size.x * 0.5, 50)
	else:
		pot_pill.position = Vector2(vp.x * 0.5 - pot_pill.size.x * 0.5, 74)

	for i in SEATS:
		var plate := seat_plates[i]
		if not plate.visible:
			continue
		var anchor := table.seat_top_anchors[_slot(i)]
		if cam.is_position_behind(anchor):
			continue
		var screen := cam.unproject_position(anchor)
		var offset := Vector2(-plate.size.x * 0.5, -plate.size.y - (10.0 if compact else 18.0))
		plate.position = (screen + offset).round()

	if compact:
		dock.position = Vector2(vp.x * 0.5 - dock.size.x * 0.5, vp.y - 126)
		hero_plate.position = Vector2(vp.x * 0.5 - hero_plate.size.x * 0.5, vp.y - 186)
		banner.position = Vector2(vp.x * 0.5 - banner.size.x * 0.5, vp.y - 176)
		log_panel.position = Vector2(vp.x - log_panel.size.x - 8, 44)
		log_panel.size.y = vp.y - 60
		log_panel.refit()
		toast_box.position = Vector2(vp.x * 0.5 - toast_box.size.x * 0.5, vp.y - 200)
	else:
		hero_plate.position = Vector2(vp.x * 0.5 - hero_plate.size.x * 0.5, vp.y - 246)
		dock.position = Vector2(vp.x * 0.5 - dock.size.x * 0.5, vp.y - 162)
		banner.position = Vector2(vp.x * 0.5 - banner.size.x * 0.5, vp.y - 216)
		log_panel.position = Vector2(vp.x - log_panel.size.x - 16, 64)
		log_panel.size.y = vp.y - 290
		log_panel.refit()
		toast_box.position = Vector2(vp.x * 0.5 - toast_box.size.x * 0.5, vp.y - 300)


func _toast(text: String) -> void:
	toast_label.text = text
	toast_box.visible = true
	toast_box.reset_size()
	toast_box.modulate = Color(1, 1, 1, 1)
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(toast_box, "modulate", Color(1, 1, 1, 0), 0.4)
	_toast_tween.tween_callback(func(): toast_box.visible = false)


# ---------------------------------------------------------------------------
# Session
# ---------------------------------------------------------------------------

func _on_start_requested(config: Dictionary) -> void:
	title_screen.hide()
	_start_session(config)


func _on_online_requested() -> void:
	# browsers cannot open UDP sockets, so the ENet table is desktop-only
	if OS.has_feature("web"):
		_toast("网页版为单机牌桌 · 局域网联机请使用桌面版")
		return
	online_modal.open(0)


# ---------------------------------------------------------------------------
# Online table (host authoritative)
# ---------------------------------------------------------------------------

func _connect_net() -> void:
	net.client_joined.connect(_on_net_client_joined)
	net.client_left.connect(_on_net_client_left)
	net.action_received.connect(_on_net_action)
	net.next_hand_requested.connect(_on_net_next_hand)
	net.view_received.connect(_on_net_view)
	net.server_connected.connect(_on_net_connected)
	net.server_failed.connect(func():
		online_modal.on_join_status("连接失败：检查地址、端口与防火墙"))
	net.server_disconnected.connect(func():
		net_mode = ""
		_leave_table()
		_toast("房主已断开连接"))
	net.table_started.connect(func(_code: String):
		_toast("房主已开局"))


func _on_online_create() -> void:
	if net.host_game(7777):
		net_mode = "host"
		online_modal.on_host_created(net.local_ip(), 7777)
	else:
		online_modal.on_host_failed("端口 7777 被占用，无法创建房间")


func _on_online_start() -> void:
	online_modal.close_modal()
	net.broadcast_table_started("VELVET")
	_start_session({"name": "林深", "chips": 2000, "sb": 10, "bb": 20, "bots": 5, "mode": "cash"}, true)


func _on_online_join(ip: String, port: int) -> void:
	if ip == "":
		online_modal.on_join_status("请填写房主地址")
		return
	if net.join_game(ip, port):
		online_modal.on_join_status("正在连接 %s:%d …" % [ip, port])
	else:
		online_modal.on_join_status("无法发起连接")


func _on_net_connected() -> void:
	net_mode = "client"
	net.register_player.rpc_id(1, "客人")
	online_modal.on_join_status("已连接，等待房主开局…", true)


func _on_net_client_joined(peer_id: int, pname: String) -> void:
	if session_active:
		return
	var pid := "p_%d" % peer_id
	net_clients[peer_id] = {"name": pname, "player_id": pid}
	online_modal.set_client_count(net_clients.size())
	_toast("%s 已加入房间" % pname)


func _on_net_client_left(peer_id: int) -> void:
	if not net_clients.has(peer_id):
		return
	var info: Dictionary = net_clients[peer_id]
	net_clients.erase(peer_id)
	if not state.is_empty() and not info["player_id"].is_empty():
		PokerEngine.remove_player(state, str(info["player_id"]))
		if session_active:
			_refresh()
	_toast("%s 已离开" % str(info["name"]))


func _on_net_action(peer_id: int, action: String, amount: int) -> void:
	if not net_clients.has(peer_id) or state.is_empty():
		return
	var info: Dictionary = net_clients[peer_id]
	var res := PokerEngine.apply_action(state, str(info["player_id"]), action, amount)
	if res["ok"]:
		_after_action()


func _on_net_next_hand(_peer_id: int) -> void:
	if net_mode == "host":
		_start_next_hand()


func _on_net_view(v: Dictionary, hero_id: String) -> void:
	human_id = hero_id
	my_player_id = hero_id
	if not session_active:
		session_active = true
		title_screen.hide()
		online_modal.close_modal()
		dock.visible = true
		pot_pill.visible = true
		last_hand = -1
		last_pot = -1
		last_bets.clear()
	_apply_view(v)


func _broadcast_views() -> void:
	if net_mode != "host" or state.is_empty():
		return
	for peer_id in net_clients.keys():
		var info: Dictionary = net_clients[peer_id]
		var player_id := str(info["player_id"])
		if PokerEngine.find_player(state, player_id).is_empty():
			continue
		var v := PokerEngine.sanitize(state, player_id)
		net.send_view(int(peer_id), v, player_id)


func _start_session(config: Dictionary, online: bool = false) -> void:
	var chips := int(config.get("chips", 2000))
	var sb := int(config.get("sb", 10))
	var bb := int(config.get("bb", 20))
	var bots := int(config.get("bots", 5))
	var mode := str(config.get("mode", "cash"))
	var pname := str(config.get("name", "林深"))
	human_id = "hero"
	my_player_id = "hero"
	human_seat = 0
	_session_over = false

	state = PokerEngine.create_table({
		"room_id": _make_room_id(),
		"host_id": human_id,
		"small_blind": sb,
		"big_blind": bb,
		"starting_chips": chips,
		"table_mode": mode,
		"allow_rebuy": mode == "cash",
		"sns_rounds_per_player": 3,
		"sns_raise_multiplier": 1.3,
	})
	PokerEngine.add_player(state, human_id, pname, false, {"seat": 0, "chips": chips})

	# online guests take the seats next to the host; bots fill whatever is left
	var next_seat := 1
	if online and net_mode == "host":
		for peer_id in net_clients.keys():
			if next_seat >= SEATS:
				break
			var info: Dictionary = net_clients[peer_id]
			var pid := str(info["player_id"])
			if not PokerEngine.find_player(state, pid).is_empty():
				continue
			PokerEngine.add_player(state, pid, str(info["name"]), false, {"seat": next_seat, "chips": chips})
			next_seat += 1

	var pool: Array = BotAI.NAMES.duplicate(true)
	pool.shuffle()
	var bot_count := 0
	while next_seat < SEATS and bot_count < bots:
		var info: Dictionary = pool[bot_count % pool.size()]
		var bid := "bot_%d" % bot_count
		PokerEngine.add_player(state, bid, str(info["name"]), true, {
			"seat": next_seat,
			"chips": chips,
			"personality": str(info["personality"]),
		})
		next_seat += 1
		bot_count += 1

	session_active = true
	title_screen.hide()
	dock.visible = true
	pot_pill.visible = true
	auto_next = true
	last_hand = -1
	last_pot = -1
	last_bets.clear()
	_start_next_hand(true)


func _make_room_id() -> String:
	var charset := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var s := ""
	for i in 6:
		s += charset[rng.randi_range(0, charset.length() - 1)]
	return s


func _start_next_hand(initial: bool = false) -> void:
	if net_mode == "client":
		net.request_next_hand.rpc_id(1)
		return
	if state.is_empty() or _session_over:
		return
	if not PokerEngine.can_start_hand(state):
		_end_session("牌桌人数不足")
		return
	# auto top up in cash games so the table stays alive, like the original
	for p in state["players"]:
		if int(p["chips"]) <= 0 and str(state["table_mode"]) == "cash":
			p["chips"] = int(state["starting_chips"])
	var res := PokerEngine.start_hand(state, rng)
	if not res["ok"]:
		_toast(str(res.get("error", "无法开始牌局")))
		return
	bot_think_at = 0.0
	auto_play_at = 0.0
	last_hand = -1
	_refresh()


func _after_action() -> void:
	bot_think_at = 0.0
	auto_play_at = 0.0
	_play_action_sfx()
	if fast_mode and str(state["phase"]) == "showdown":
		state["next_hand_at"] = Time.get_unix_time_from_system() + 2.5
	_refresh()
	_check_session_end()


func _play_action_sfx() -> void:
	var last: Dictionary = state.get("last_action", {})
	var action := str(last.get("action", ""))
	var label := str(last.get("label", ""))
	if label.begins_with("全下"):
		sfx.play("allin", -9.0)
		return
	match action:
		"fold":
			sfx.play("fold", -14.0)
		"check":
			sfx.play("knock", -11.0)
		"call", "raise", "bet":
			sfx.play("chip", -10.0)


func _on_human_action(action: String, amount: int) -> void:
	if net_mode == "client":
		net.submit_action.rpc_id(1, action, amount)
		return
	if state.is_empty() or _session_over:
		return
	var res := PokerEngine.apply_action(state, human_id, action, amount)
	if not res["ok"]:
		_toast(str(res.get("error", "操作无效")))
		return
	_after_action()


func _rebuy_human() -> void:
	if state.is_empty():
		return
	PokerEngine.rebuy_player(state, human_id, int(state["starting_chips"]))
	_refresh()
	_banner_hide_if_needed()


func _banner_hide_if_needed() -> void:
	pass


func _tick_game() -> void:
	if net_mode == "client":
		# online guest: the host owns the clock, we only auto-play for QA runs
		if auto_play and not view.is_empty() and str(view.get("current_turn", "")) == human_id:
			var now_c := Time.get_unix_time_from_system()
			if auto_play_at <= 0.0:
				auto_play_at = now_c + 0.7
			elif now_c >= auto_play_at:
				auto_play_at = 0.0
				var act := PokerEngine.available_actions_view(view, human_id)
				if not act.is_empty():
					if bool(act["can_check"]):
						net.submit_action.rpc_id(1, "check", 0)
					else:
						net.submit_action.rpc_id(1, "call", 0)
		return
	if state.is_empty() or not session_active or _session_over:
		return
	if _rotate_overlay != null and _rotate_overlay.visible:
		return
	var now := Time.get_unix_time_from_system()

	if str(state["phase"]) == "showdown":
		if auto_next and float(state["next_hand_at"]) > 0.0 and now >= float(state["next_hand_at"]):
			_start_next_hand()
		return

	var turn := str(state["current_turn"])
	if turn == "":
		return
	var player := PokerEngine.find_player(state, turn)
	if player.is_empty():
		return

	if bool(player["is_bot"]) or auto_play:
		if bot_think_at <= 0.0:
			bot_think_at = now + (rng.randf_range(0.12, 0.3) if fast_mode else rng.randf_range(0.65, 1.7))
		elif now >= bot_think_at:
			bot_think_at = 0.0
			var decision := BotAI.decide(state, turn, rng)
			if str(decision["action"]) == "":
				return
			var res := PokerEngine.apply_action(state, turn, str(decision["action"]), int(decision["amount"]))
			if res["ok"]:
				_after_action()
			else:
				PokerEngine.apply_action(state, turn, "fold")
				_after_action()
	else:
		var deadline := float(state["turn_deadline"])
		if deadline > 0.0 and now >= deadline:
			var avail := PokerEngine.available_actions(state, human_id)
			if not avail.is_empty():
				var auto_action := "check" if bool(avail["can_check"]) else "fold"
				PokerEngine.apply_action(state, human_id, auto_action)
				_after_action()


func _check_session_end() -> void:
	if str(state["table_mode"]) != "sns":
		return
	var alive: Array = []
	for p in state["players"]:
		if int(p["chips"]) > 0:
			alive.append(p)
	if alive.size() <= 1:
		var winner := ""
		if alive.size() == 1:
			winner = str(alive[0]["name"])
		_end_session("淘汰赛结束 · %s 获得冠军" % winner if winner != "" else "淘汰赛结束")


func _end_session(reason: String) -> void:
	_session_over = true
	session_active = false
	show_settings_reason(reason)


func show_settings_reason(reason: String) -> void:
	_show_settings()
	settings_modal.title_label.text = "牌局结束"
	settings_modal.clear_content()
	var l := Design.label(reason, 13, Design.INK_2, 500)
	settings_modal.content.add_child(l)
	var btn := Design.button("返回大厅", "primary", 13, 40)
	btn.pressed.connect(func():
		settings_modal.close_modal()
		_leave_table())
	settings_modal.content.add_child(btn)


func _leave_table() -> void:
	session_active = false
	state.clear()
	view.clear()
	net_clients.clear()
	net_mode = ""
	net.stop()
	_clear_table_views()
	dock.visible = false
	pot_pill.visible = false
	hero_plate.visible = false
	banner.visible = false
	for plate in seat_plates:
		plate.visible = false
	title_screen.open()


# ---------------------------------------------------------------------------
# View refresh
# ---------------------------------------------------------------------------

func _refresh() -> void:
	if state.is_empty():
		return
	var v := PokerEngine.sanitize(state, human_id)
	_apply_view(v)
	_broadcast_views()


func _apply_view(v: Dictionary) -> void:
	view = v
	# the hero's seat follows the view, so online guests sit at the bottom too
	for p in view.get("players", []):
		if str(p["id"]) == human_id:
			human_seat = int(p["seat"])
	view["hero_eval"] = _hero_eval_view()
	if str(view["phase"]) == "showdown" and _last_phase != "showdown" and not (view["winners"] as Array).is_empty():
		sfx.play("win", -12.0)
	_last_phase = str(view["phase"])
	top_bar.set_data(view)
	pot_pill.set_data(view)
	_refresh_plates()
	dock.set_data(view, _human_player(), _act_for_view())
	banner.set_data(view)
	if banner.visible:
		hero_plate.visible = false
	if log_panel.visible:
		log_panel.set_data(view)
	_sync_table()


func _act_for_view() -> Dictionary:
	if net_mode == "client" or state.is_empty():
		return PokerEngine.available_actions_view(view, human_id)
	return PokerEngine.available_actions(state, human_id)


func _human_player() -> Dictionary:
	for p in view.get("players", []):
		if str(p["id"]) == human_id:
			return p
	return {}


func _hero_eval_view() -> Dictionary:
	var p := _human_player()
	if p.is_empty():
		return {}
	var hole: Array = p.get("hole", [])
	if hole.size() < 2:
		return {}
	var cards: Array = hole.duplicate()
	cards.append_array(view.get("community", []))
	if cards.size() < 5:
		return {}
	return HandEval.evaluate(cards)


func _refresh_plates() -> void:
	var by_seat := {}
	for p in view.get("players", []):
		by_seat[int(p["seat"])] = p
	for i in SEATS:
		var plate := seat_plates[i]
		if i == human_seat:
			plate.visible = false
			continue
		if by_seat.has(i):
			var p: Dictionary = by_seat[i]
			plate.visible = true
			plate.set_data(p, view)
		else:
			plate.visible = false
	if by_seat.has(human_seat):
		hero_plate.visible = true
		hero_plate.set_data(by_seat[human_seat], view)
	else:
		hero_plate.visible = false


# ---------------------------------------------------------------------------
# 3D table sync
# ---------------------------------------------------------------------------

func _clear_table_views() -> void:
	for v in board_views:
		if is_instance_valid(v):
			v.queue_free()
	board_views.clear()
	for seat in seat_views.keys():
		for v in seat_views[seat]:
			if is_instance_valid(v):
				v.queue_free()
	seat_views.clear()
	for root in bet_chips_root.get_children():
		root.queue_free()
	TableBuilder.clear_children(table.pot_root)
	last_pot = -1
	last_bets.clear()


func _sync_table() -> void:
	if view.is_empty():
		return
	var hand := int(view.get("hand_number", 0))
	if hand != last_hand:
		_clear_table_views()
		last_hand = hand
	_sync_board()
	_sync_seat_cards()
	_sync_chips()
	_sync_dealer()


func _sync_board() -> void:
	var board: Array = view.get("community", [])
	for i in board.size():
		var target := table.board_slot(i)
		if i >= board_views.size():
			var holder := table.make_card(int(board[i]), true, table.board_root)
			holder.position = DECK_ORIGIN
			holder.rotation.y = (float(i) - 2.0) * 0.03
			holder.scale = Vector3(0.6, 1.0, 0.6)
			var tween := create_tween().bind_node(holder)
			tween.set_parallel(true)
			tween.tween_property(holder, "position", target, 0.34).set_delay(0.05 * i).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.tween_property(holder, "scale", Vector3.ONE, 0.22).set_delay(0.05 * i)
			board_views.append(holder)
			sfx.play("deal", -17.0)
		else:
			var holder: Node3D = board_views[i]
			table.set_card_face(holder, int(board[i]), true)
			holder.position = target


func _sync_seat_cards() -> void:
	for p in view.get("players", []):
		var seat := int(p["seat"])
		var hole: Array = p.get("hole", [])
		var count: int = int(p.get("card_count", hole.size()))
		if count == 0 and bool(p.get("in_hand", false)) and not bool(p.get("folded", false)):
			count = 2
		var folded := bool(p.get("folded", false))
		var hero := seat == human_seat
		var list: Array = seat_views.get(seat, [])
		if count == 0 or (folded and not hero):
			for v in list:
				if is_instance_valid(v):
					v.visible = false
			continue
		var face_up := hole.size() > 0
		for k in count:
			var card_id := int(hole[k]) if k < hole.size() else -1
			var target: Vector3
			var rot_y: float
			var rot_x := 0.0
			var scl := Vector3(1, 1, 1)
			if hero:
				var side := -1.0 if k == 0 else 1.0
				var card_z := 0.27 if compact else 0.56
				var hero_scale := 1.55 if compact else 1.26
				target = Vector3(side * (0.14 if compact else 0.125), 0.02, card_z)
				rot_y = side * -0.10
				rot_x = 0.20
				scl = Vector3(hero_scale, 1.0, hero_scale)
			else:
				var slot := _slot(seat)
				var origin := table.seat_card_origin(slot)
				var dx := (float(k) - 0.5) * 0.088
				target = origin + Vector3(dx * cos(table.seat_angles[slot]), 0.002, dx * sin(table.seat_angles[slot]) * 0.4)
				rot_y = table.seat_angles[slot] - PI * 0.5 + (float(k) - 0.5) * 0.16
				scl = Vector3(0.80, 1.0, 0.80)
				if bool(p.get("revealed", false)) and face_up:
					scl = Vector3(1.05, 1.0, 1.05)
			if k >= list.size():
				var holder := table.make_card(card_id if face_up else -1, face_up, table.seats_root)
				holder.position = DECK_ORIGIN
				holder.rotation = Vector3(rot_x, rot_y, 0)
				holder.scale = scl * 0.7
				holder.visible = true
				var tween := create_tween().bind_node(holder)
				tween.set_parallel(true)
				tween.tween_property(holder, "position", target, 0.3).set_delay(0.04 * k).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				tween.tween_property(holder, "scale", scl, 0.2).set_delay(0.04 * k)
				list.append(holder)
				sfx.play("deal", -18.0)
			else:
				var holder: Node3D = list[k]
				holder.visible = true
				table.set_card_face(holder, card_id, face_up)
				holder.position = target
				holder.rotation = Vector3(rot_x, rot_y, 0)
				holder.scale = scl
		seat_views[seat] = list


func _sync_chips() -> void:
	var pot := int(view.get("pot", 0))
	if pot != last_pot:
		last_pot = pot
		TableBuilder.clear_children(table.pot_root)
		if pot > 0:
			var root := table.spawn_chips(pot, Vector3(0, 0.0, TableBuilder.POT_Z), table.pot_root, 9)
			root.scale = Vector3(0.6, 1.0, 0.6)
			var tween := create_tween().bind_node(root)
			tween.tween_property(root, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			sfx.play("chip", -16.0)

	var bets: Dictionary = {}
	var changed := false
	var showdown := str(view.get("phase", "")) == "showdown"
	for p in view.get("players", []):
		var seat := int(p["seat"])
		var bet := 0 if showdown else int(p.get("current_bet", 0))
		if bet > 0:
			bets[seat] = bet
		if int(last_bets.get(seat, -1)) != bet:
			changed = true
	if changed:
		last_bets = bets.duplicate()
		for child in bet_chips_root.get_children():
			child.queue_free()
		for seat in bets.keys():
			var slot := _slot(int(seat))
			var origin: Vector3 = table.seat_bet_origin(slot)
			if slot == 0:
				origin += Vector3(0.40, 0.0, -0.04)
			table.spawn_chips(int(bets[seat]), origin, bet_chips_root, 6)


func _sync_dealer() -> void:
	if dealer_button == null:
		return
	var seat := int(view.get("dealer_seat", -1))
	if seat < 0:
		dealer_button.visible = false
		return
	dealer_button.visible = true
	var angle := table.seat_angles[_slot(seat)] + 0.20
	var pos := Vector3(1.58 * cos(angle) * 0.66, 0.0, 0.96 * sin(angle) * 0.66)
	dealer_button.position = pos


# ---------------------------------------------------------------------------
# Modals
# ---------------------------------------------------------------------------

func _show_rankings() -> void:
	ranking_modal.open("牌型一览")
	ranking_modal.clear_content()
	var rows := [
		["皇家同花顺", "同花色的 A K Q J 10", "最大"],
		["同花顺", "五张同花色的顺子", "次之"],
		["四条", "四张同点数 + 任意一张", ""],
		["葫芦", "三条 + 一对", ""],
		["同花", "五张同花色", ""],
		["顺子", "五张连续点数", ""],
		["三条", "三张同点数", ""],
		["两对", "两组对子", ""],
		["一对", "两张同点数", ""],
		["高牌", "无成对，比最大单张", "最小"],
	]
	for row in rows:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var name_label := Design.label(str(row[0]), 12, Design.BRASS_LIGHT, 600)
		name_label.custom_minimum_size = Vector2(96, 0)
		h.add_child(name_label)
		var desc := Design.label(str(row[1]), 12, Design.INK_2, 400)
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(desc)
		if str(row[2]) != "":
			h.add_child(Design.label(str(row[2]), 10, Design.MUTED, 400))
		ranking_modal.content.add_child(h)


func _show_settings() -> void:
	settings_modal.open("牌桌设置")
	settings_modal.clear_content()
	if state.is_empty():
		var back := Design.button("返回大厅", "ghost", 12, 36)
		back.pressed.connect(func(): settings_modal.close_modal())
		settings_modal.content.add_child(back)
		return
	var info := [
		["房间", str(state["room_id"])],
		["盲注", "%d / %d" % [int(state["small_blind"]), int(state["big_blind"])]],
		["赛制", "现金桌" if str(state["table_mode"]) == "cash" else "淘汰赛"],
		["起始筹码", Design.money(int(state["starting_chips"]))],
		["手数", str(int(state["hand_number"]))],
	]
	for row in info:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var k := Design.label(str(row[0]), 12, Design.MUTED, 400)
		k.custom_minimum_size = Vector2(96, 0)
		h.add_child(k)
		h.add_child(Design.label(str(row[1]), 12, Design.INK, 500))
		settings_modal.content.add_child(h)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	settings_modal.content.add_child(spacer)
	var leave := Design.button("离桌并返回大厅", "ghost", 12, 38)
	leave.pressed.connect(func():
		settings_modal.close_modal()
		_leave_table())
	settings_modal.content.add_child(leave)


# ---------------------------------------------------------------------------
# Demo (static layout preview, used by screenshot QA)
# ---------------------------------------------------------------------------

func _show_demo() -> void:
	session_active = true
	dock.visible = true
	pot_pill.visible = true
	human_id = "hero"
	view = {
		"phase": "flop",
		"hand_number": 1,
		"small_blind": 10,
		"big_blind": 20,
		"pot": 260,
		"pot_total": 260,
		"current_bet": 0,
		"community": [HandEval.make_card(0, 11), HandEval.make_card(2, 9), HandEval.make_card(3, 13)],
		"dealer_seat": 0,
		"sb_seat": 1,
		"bb_seat": 2,
		"current_turn": "hero",
		"turn_deadline": Time.get_unix_time_from_system() + 24.0,
		"turn_timeout": 30.0,
		"hero_eval": {"category_name": "高牌"},
		"players": [
			{"id": "hero", "name": "林深", "seat": 0, "chips": 1870, "hole": [HandEval.make_card(2, 10), HandEval.make_card(2, 14)], "card_count": 2, "in_hand": true, "folded": false, "all_in": false, "current_bet": 0, "last_action": "", "is_bot": false},
			{"id": "b1", "name": "陈默", "seat": 1, "chips": 1870, "hole": [], "card_count": 2, "in_hand": true, "folded": false, "all_in": false, "current_bet": 0, "last_action": "", "is_bot": true},
			{"id": "b2", "name": "林澈", "seat": 2, "chips": 1980, "hole": [], "card_count": 2, "in_hand": true, "folded": true, "all_in": false, "current_bet": 0, "last_action": "弃牌", "is_bot": true},
			{"id": "b3", "name": "周屿", "seat": 3, "chips": 2000, "hole": [], "card_count": 2, "in_hand": true, "folded": true, "all_in": false, "current_bet": 0, "last_action": "弃牌", "is_bot": true},
			{"id": "b4", "name": "苏砚", "seat": 4, "chips": 2000, "hole": [HandEval.make_card(1, 13), HandEval.make_card(0, 13)], "card_count": 2, "in_hand": true, "folded": false, "all_in": false, "current_bet": 0, "last_action": "", "is_bot": true, "revealed": true},
			{"id": "b5", "name": "陆沉", "seat": 5, "chips": 2000, "hole": [], "card_count": 2, "in_hand": true, "folded": false, "all_in": false, "current_bet": 0, "last_action": "", "is_bot": true},
		],
		"winners": [],
	}
	_refresh_demo()


func _refresh_demo() -> void:
	top_bar.set_data(view)
	pot_pill.set_data(view)
	_refresh_plates()
	dock.set_data(view, _demo_player(view, "hero"), {
		"can_fold": true, "can_check": true, "can_call": false, "call_amount": 0,
		"to_call": 0, "can_raise": true, "is_opening": true,
		"min_raise_to": 20, "max_raise_to": 1870,
		"pot": 260, "current_bet": 0, "my_bet": 0, "my_chips": 1870,
	})
	banner.set_data(view)
	_sync_table()


func _demo_player(v: Dictionary, pid: String) -> Dictionary:
	for p in v.get("players", []):
		if str(p["id"]) == pid:
			return p
	return {}


func _on_online_placeholder() -> void:
	pass
