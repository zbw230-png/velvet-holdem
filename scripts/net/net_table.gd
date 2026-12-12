class_name NetTable
extends Node

## Host-authoritative online table over ENet: the host runs the engine, clients
## send actions and render the sanitized view they receive.

signal client_joined(peer_id: int, pname: String)
signal client_left(peer_id: int)
signal action_received(peer_id: int, action: String, amount: int)
signal next_hand_requested(peer_id: int)
signal view_received(view: Dictionary, hero_id: String)
signal server_connected
signal server_failed
signal server_disconnected
signal table_started(room_code: String)
signal client_ready(peer_id: int)

var is_host := false
var is_client := false
var my_id := 1
var room_code := ""
var port := 7777


func host_game(p_port: int = 7777) -> bool:
	stop()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(p_port, 8)
	if err != OK:
		return false
	multiplayer.multiplayer_peer = peer
	is_host = true
	is_client = false
	port = p_port
	my_id = 1
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	return true


func join_game(ip: String, p_port: int = 7777) -> bool:
	stop()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, p_port)
	if err != OK:
		return false
	multiplayer.multiplayer_peer = peer
	is_client = true
	is_host = false
	port = p_port
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	return true


func stop() -> void:
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	is_host = false
	is_client = false
	my_id = 1


func local_ip() -> String:
	for address in IP.get_local_addresses():
		if address.begins_with("192.168.") or address.begins_with("10.") or address.begins_with("172."):
			if not address.contains(":"):
				return address
	return "127.0.0.1"


func _on_peer_connected(id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	client_left.emit(id)


func _on_connected_to_server() -> void:
	my_id = multiplayer.get_unique_id()
	server_connected.emit()


func _on_connection_failed() -> void:
	server_failed.emit()


func _on_server_disconnected() -> void:
	server_disconnected.emit()


# --- client -> host -------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func register_player(pname: String) -> void:
	if not is_host:
		return
	client_joined.emit(multiplayer.get_remote_sender_id(), pname)


@rpc("any_peer", "call_remote", "reliable")
func submit_action(action: String, amount: int) -> void:
	if not is_host:
		return
	action_received.emit(multiplayer.get_remote_sender_id(), action, amount)


@rpc("any_peer", "call_remote", "reliable")
func request_next_hand() -> void:
	if not is_host:
		return
	next_hand_requested.emit(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func push_view(view: Dictionary, hero_id: String) -> void:
	view_received.emit(view, hero_id)


@rpc("authority", "call_remote", "reliable")
func table_begun(code: String) -> void:
	room_code = code
	table_started.emit(code)


@rpc("authority", "call_remote", "reliable")
func start_request_ack(seat: int) -> void:
	client_ready.emit(seat)


# --- host helpers ---------------------------------------------------------

func send_view(peer_id: int, view: Dictionary, hero_id: String) -> void:
	push_view.rpc_id(peer_id, view, hero_id)


func broadcast_table_started(code: String) -> void:
	room_code = code
	for pid in multiplayer.get_peers():
		table_begun.rpc_id(pid, code)
