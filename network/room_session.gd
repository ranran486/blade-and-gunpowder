# Host/join and connection lifecycle adapted from the MIT Godot multiplayer_bomber demo.
# Copyright (c) Godot Engine contributors. Full license in third_party/godot-demo-projects.
class_name RoomSession
extends Node

signal connected()
signal ended(reason: String)
signal snapshot_received(data: Dictionary)
signal effect_received(data: Dictionary)

const PORT: int = 10567
const PROTOCOL: String = "blade-lan-43"
const MAX_SNAPSHOT_BYTES: int = 65536
const MAX_UNRELIABLE_PAYLOAD: int = 1200
var role: String = "offline"
var is_ready: bool = false
var peer: ENetMultiplayerPeer
var remote_id: int = 0
var connection_wait: float = 0.0
var sequence: int = 0
var snapshot_sequence: int = 0
var received_snapshot: int = -1
var gate := CommandGate.new()
var accepted_commands: int = 0
var rejected_commands: int = 0
var rejected_handshakes: int = 0
var silence_time: float = 0.0

func _ready() -> void:
	multiplayer.connected_to_server.connect(on_connected)
	multiplayer.connection_failed.connect(func() -> void: close("连接失败：检查房主地址和 Wi-Fi"))
	multiplayer.server_disconnected.connect(func() -> void: close("房主已退出"))
	multiplayer.peer_disconnected.connect(func(_id: int) -> void:
		if role == "host": close("对方已断开连接"))

func host() -> Error:
	close()
	peer = ENetMultiplayerPeer.new()
	var error: Error = peer.create_server(PORT, 1)
	if error != OK:
		peer = null
		return error
	role = "host"
	multiplayer.multiplayer_peer = peer
	return OK

func join(ip: String) -> Error:
	if not ip.is_valid_ip_address() or ":" in ip:
		return ERR_INVALID_PARAMETER
	close()
	peer = ENetMultiplayerPeer.new()
	var error: Error = peer.create_client(ip, PORT)
	if error != OK:
		peer = null
		return error
	role = "client"
	connection_wait = 0.0
	multiplayer.multiplayer_peer = peer
	return OK

func on_connected() -> void:
	hello.rpc_id(1, PROTOCOL)

@rpc("any_peer", "call_remote", "reliable")
func hello(protocol: String) -> void:
	if role != "host":
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if protocol != PROTOCOL:
		rejected_handshakes += 1
		rejected.rpc_id(sender, "版本不一致，请使用同一试玩版")
		return
	remote_id = sender
	is_ready = true
	silence_time = 0.0
	accepted.rpc_id(sender)
	connected.emit()

@rpc("authority", "call_remote", "reliable")
func accepted() -> void:
	if role == "client":
		is_ready = true
		silence_time = 0.0
		connected.emit()

@rpc("authority", "call_remote", "reliable")
func rejected(reason: String) -> void:
	close(reason)

func _process(delta: float) -> void:
	if is_ready:
		silence_time += delta
		if silence_time > 3.0:
			close("网络中断，已返回房间界面")
	if role == "client" and not is_ready:
		connection_wait += delta
		if connection_wait > 8.0:
			close("连接超时：确认同一 Wi-Fi，检查地址或网络隔离")

func close(reason: String = "") -> void:
	var was_active: bool = role != "offline"
	role = "offline"
	is_ready = false
	silence_time = 0.0
	remote_id = 0
	sequence = 0
	snapshot_sequence = 0
	received_snapshot = -1
	if peer != null:
		peer.close()
		peer = null
	if is_inside_tree():
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	gate.reset(1)
	if was_active and not reason.is_empty():
		ended.emit(reason)

func send_command(command: Dictionary, input_round: int) -> void:
	if role == "client" and is_ready:
		sequence += 1
		input_command.rpc_id(1, input_round, sequence, command)

@rpc("any_peer", "call_remote", "reliable", 1)
func input_command(input_round: int, input_sequence: int, command: Dictionary) -> void:
	if role == "host" and is_ready and multiplayer.get_remote_sender_id() == remote_id:
		silence_time = 0.0
		if gate.accept(input_round, input_sequence, command):
			accepted_commands += 1
		else:
			rejected_commands += 1

func send_snapshot(data: Dictionary) -> void:
	if role == "host" and is_ready:
		snapshot_sequence += 1
		var payload: PackedByteArray = encode_snapshot(data)
		# Corpse masks plus physical properties can exceed one ENet datagram.
		# Preserve their data on a separate reliable channel; ordinary small
		# fight snapshots retain the low-latency ordered channel.
		if payload.size() > MAX_UNRELIABLE_PAYLOAD:
			world_snapshot_large.rpc_id(remote_id,snapshot_sequence,payload)
		else: world_snapshot.rpc_id(remote_id,snapshot_sequence,payload)

static func encode_snapshot(data: Dictionary) -> PackedByteArray:
	var raw: PackedByteArray = var_to_bytes(data)
	var payload := PackedByteArray()
	payload.resize(4)
	payload.encode_u32(0,raw.size())
	payload.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return payload

static func decode_snapshot(payload: PackedByteArray) -> Dictionary:
	if payload.size() < 4: return {}
	var size: int = payload.decode_u32(0)
	if size < 4 or size > MAX_SNAPSHOT_BYTES: return {}
	var raw: PackedByteArray = payload.slice(4).decompress(size,FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size or not raw.has_encoded_var(0): return {}
	var data: Variant = bytes_to_var(raw)
	return data if data is Dictionary else {}

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func world_snapshot(input_sequence: int, payload: PackedByteArray) -> void:
	if role == "client" and input_sequence > received_snapshot:
		var data: Dictionary = decode_snapshot(payload)
		if data.is_empty(): return
		silence_time = 0.0
		received_snapshot = input_sequence
		snapshot_received.emit(data)

@rpc("authority", "call_remote", "reliable", 4)
func world_snapshot_large(input_sequence: int, payload: PackedByteArray) -> void:
	# Both channels share the sequence gate. A delayed corpse packet cannot
	# rewind a newer round/position already received through the small channel.
	world_snapshot(input_sequence,payload)

func send_effect(data: Dictionary) -> void:
	if role == "host" and is_ready:
		world_effect.rpc_id(remote_id, data)

@rpc("authority", "call_remote", "reliable", 3)
func world_effect(data: Dictionary) -> void:
	if role == "client":
		effect_received.emit(data)

func local_addresses() -> String:
	var addresses: PackedStringArray = []
	for ip in IP.get_local_addresses():
		if not ":" in ip and ip != "127.0.0.1" and not ip.begins_with("169.254."):
			addresses.append(ip)
	return " / ".join(addresses)

func _exit_tree() -> void:
	close()
