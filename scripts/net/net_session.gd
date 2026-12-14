class_name NetSession
extends Node
## Server-authoritative ENet session.
##
## Clients send input packets. The server simulates player bodies and replicates
## snapshots. Clients display those snapshots and do not simulate movement.
##
## Prediction hook: PlayerMotor.simulate is independent of networking.
## Snapshots already carry last processed input seq so a later client can
## replay unacked inputs after correcting to the server state.
##
## All RPCs live on this node. Keep the node path identical on every peer:
## /root/Main/NetSession

signal session_failed(reason: String)
signal session_connected
signal player_count_changed(count: int)

const MAX_CLIENTS := 8
const STATE_LOG_INTERVAL := 0.5

var is_host: bool = false
var local_port: int = 7777
var auto_move: bool = false
var camera_mode: String = "third"
var initial_yaw: float = 0.0
var has_initial_yaw: bool = false
var players_root: Node3D

var players: Dictionary = {} # peer_id -> ArenaPlayer
var inputs: Dictionary = {} # peer_id -> Dictionary
var slots: Dictionary = {} # peer_id -> int
var next_slot: int = 0

var sampler: PlayerInputSampler
var sword_field: SwordField
var use_scripted_input: bool = false
var scripted_input: Dictionary = {}
var scripted_seq: int = 0
var _snapshot_tick: int = 0
var _state_log_accum: float = 0.0
var _started: bool = false
var _local_ready_sent: bool = false
var _join_wait: float = 0.0
var _join_target: String = ""
const JOIN_TIMEOUT := 8.0


func _ready() -> void:
	name = "NetSession"
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	sampler = PlayerInputSampler.new()


func host(port: int) -> Error:
	is_host = true
	local_port = port
	var peer := ENetMultiplayerPeer.new()
	# Tailscale join addresses are IPv4. Binding 0.0.0.0 listens for those
	# instead of an IPv6-only wildcard socket.
	peer.set_bind_ip("0.0.0.0")
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		Log.error("net", "failed to host", {"port": port, "error": err})
		session_failed.emit("host failed on port %d" % port)
		return err
	multiplayer.multiplayer_peer = peer
	_started = true
	var engine_name := String(ProjectSettings.get_setting("physics/3d/physics_engine", ""))
	Log.info("net", "host listening", {
		"port": port,
		"bind": "0.0.0.0",
		"peer": multiplayer.get_unique_id(),
		"physics_engine": engine_name,
		"event": "host_listening",
	})
	_ensure_sword_field()
	_spawn_player(1)
	return OK


func join(ip: String, port: int) -> Error:
	is_host = false
	local_port = port
	_join_wait = 0.0
	_join_target = "%s:%d" % [ip, port]
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("0.0.0.0")
	var err := peer.create_client(ip, port)
	if err != OK:
		Log.error("net", "failed to start join", {"ip": ip, "port": port, "error": err})
		session_failed.emit("join failed")
		return err
	multiplayer.multiplayer_peer = peer
	_started = true
	_ensure_sword_field()
	Log.info("net", "join started", {"ip": ip, "port": port, "event": "join_started"})
	return OK


func _join_timeout_reason() -> String:
	var ip := _join_target.get_slice(":", 0)
	var reason := "could not reach %s" % _join_target
	if ip == "127.0.0.1" or ip == "localhost":
		return reason + ". 127.0.0.1 only reaches this computer"
	for addr in IP.get_local_addresses():
		if String(addr) == ip:
			return reason + ". That is this computer's address; join the host's address"
	return reason + ". Host must stay open and allow inbound UDP %d" % local_port


func shared_addresses() -> PackedStringArray:
	var found: PackedStringArray = []
	for addr in IP.get_local_addresses():
		var text := String(addr)
		if text.contains(":") or text.begins_with("127."):
			continue
		found.append(text)
	return found


func player_count() -> int:
	return players.size()


func submit_tune(group: String, key: String, value: float) -> void:
	if multiplayer.is_server():
		_apply_tune(group, key, value)
	else:
		request_tune.rpc_id(1, group, key, value)


func _apply_tune(group: String, key: String, value: float) -> void:
	if not multiplayer.is_server():
		return
	if not GameConfig.set_tune(group, key, value):
		Log.warn("tune", "rejected tuning change", {"group": group, "key": key, "value": value})
		return
	_refresh_player_tuning()
	Log.info("tune", "tuning applied", {
		"event": "tune_applied",
		"group": group,
		"key": key,
		"value": value,
		"move_speed": GameConfig.movement.move_speed,
		"max_range": GameConfig.grapple.max_range,
		"revision": GameConfig.revision,
	})
	if not multiplayer.get_peers().is_empty():
		replicate_tune.rpc(GameConfig.export_tune())


func _refresh_player_tuning() -> void:
	for pid in players.keys():
		var player: ArenaPlayer = players[pid]
		if player != null:
			player.refresh_tuning()


@rpc("any_peer", "reliable")
func request_tune(group: String, key: String, value: float) -> void:
	if not multiplayer.is_server():
		return
	_apply_tune(group, key, value)


@rpc("authority", "reliable")
func replicate_tune(data: Dictionary) -> void:
	if multiplayer.is_server():
		return
	GameConfig.import_tune(data)
	_refresh_player_tuning()
	Log.info("tune", "tuning applied", {
		"event": "tune_applied",
		"move_speed": GameConfig.movement.move_speed,
		"max_range": GameConfig.grapple.max_range,
		"revision": GameConfig.revision,
		"role": "client",
	})


func _physics_process(delta: float) -> void:
	if not _started or multiplayer.multiplayer_peer == null:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		if not is_host and not _local_ready_sent:
			_join_wait += delta
			if _join_wait >= JOIN_TIMEOUT:
				_started = false
				Log.error("net", "join timed out", {"target": _join_target, "event": "join_timeout"})
				session_failed.emit(_join_timeout_reason())
		return
	_submit_local_input()
	if multiplayer.is_server() and sword_field != null:
		sword_field.server_step(delta, players)
	if multiplayer.is_server():
		_snapshot_tick += 1
		_broadcast_snapshot()
	_state_log_accum += delta
	if _state_log_accum >= STATE_LOG_INTERVAL:
		_state_log_accum = 0.0
		_log_state()


func _submit_local_input() -> void:
	var local_id := multiplayer.get_unique_id()
	sampler.peer_id = local_id
	sampler.auto_move = auto_move
	var local_player: ArenaPlayer = players.get(local_id)
	if local_player != null and local_player.camera_rig != null:
		sampler.yaw = local_player.camera_rig.yaw
		sampler.pitch = local_player.camera_rig.pitch
		sampler.sword_yaw = local_player.camera_rig.sword_yaw
		sampler.sword_pitch = local_player.camera_rig.sword_pitch
	elif auto_move and not has_initial_yaw:
		# Face -Z so forward movement is visible and repeatable in tests.
		sampler.yaw = 0.0
		sampler.pitch = 0.0
	elif auto_move and has_initial_yaw and (players.get(local_id) == null or players[local_id].camera_rig == null):
		sampler.yaw = initial_yaw
	var packet := sampler.sample()
	if use_scripted_input:
		scripted_seq += 1
		packet = PlayerMotor.make_input(
			scripted_seq,
			float(scripted_input.get("move_x", 0.0)),
			float(scripted_input.get("move_z", 0.0)),
			bool(scripted_input.get("jump", false)),
			float(scripted_input.get("yaw", 0.0)),
			float(scripted_input.get("pitch", 0.0)),
			bool(scripted_input.get("grapple", false)),
			float(scripted_input.get("sword_yaw", 0.0)),
			float(scripted_input.get("sword_pitch", 0.0)),
			bool(scripted_input.get("sword_throw", false)),
		)
	if multiplayer.is_server():
		_store_input(local_id, packet)
	else:
		submit_input.rpc_id(
			1,
			int(packet["seq"]),
			float(packet["move_x"]),
			float(packet["move_z"]),
			bool(packet["jump"]),
			float(packet["yaw"]),
			float(packet["pitch"]),
			bool(packet["grapple"]),
			float(packet.get("sword_yaw", 0.0)),
			float(packet.get("sword_pitch", 0.0)),
			bool(packet.get("sword_throw", false)),
		)


func _store_input(peer_id: int, packet: Dictionary) -> void:
	inputs[peer_id] = packet
	var player: ArenaPlayer = players.get(peer_id)
	if player != null:
		player.apply_server_input(packet)


@rpc("any_peer", "unreliable_ordered")
func submit_input(seq: int, move_x: float, move_z: float, jump: bool, yaw: float, pitch: float, grapple: bool, sword_yaw: float = 0.0, sword_pitch: float = 0.0, sword_throw: bool = false) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		return
	var move := Vector2(move_x, move_z)
	if move.length() > 1.0:
		move = move.normalized()
	var packet := PlayerMotor.make_input(seq, move.x, move.y, jump, yaw, pitch, grapple, sword_yaw, sword_pitch, sword_throw)
	_store_input(sender, packet)


@rpc("any_peer", "reliable")
func client_ready() -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 1:
		return
	Log.info("net", "client ready", {"peer": sender, "event": "client_ready"})
	if not players.has(sender):
		_spawn_player(sender)
	for pid in players.keys():
		var player: ArenaPlayer = players[pid]
		spawn_player.rpc_id(sender, int(pid), player.global_position, int(slots.get(pid, 0)))
	replicate_tune.rpc_id(sender, GameConfig.export_tune())
	_notify_count()


@rpc("authority", "reliable")
func spawn_player(peer_id: int, pos: Vector3, slot: int) -> void:
	if multiplayer.is_server():
		return
	slots[peer_id] = slot
	_ensure_player(peer_id, pos, false)


@rpc("authority", "reliable")
func despawn_player(peer_id: int) -> void:
	_remove_player(peer_id)


@rpc("authority", "reliable")
func snapshot(tick: int, states: Array) -> void:
	if multiplayer.is_server():
		return
	_snapshot_tick = tick
	for item in states:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var peer_id := int(item.get("id", 0))
		var player: ArenaPlayer = players.get(peer_id)
		if player == null:
			continue
		var pos_v: Variant = item.get("pos", Vector3.ZERO)
		var vel_v: Variant = item.get("vel", Vector3.ZERO)
		var pos := _as_vec3(pos_v)
		var vel := _as_vec3(vel_v)
		var anchor := _as_vec3(item.get("grapple_anchor", Vector3.ZERO))
		player.apply_snapshot(
			pos,
			vel,
			float(item.get("yaw", 0.0)),
			bool(item.get("grounded", false)),
			int(item.get("seq", 0)),
			bool(item.get("grapple_active", false)),
			anchor,
			float(item.get("grapple_length", 0.0)),
			float(item.get("pitch", 0.0)),
			float(item.get("sword_yaw", 0.0)),
			float(item.get("sword_pitch", 0.0)),
			bool(item.get("sword_held", true)),
		)


func _broadcast_snapshot() -> void:
	if multiplayer.get_peers().is_empty():
		return
	var states: Array = []
	for pid in players.keys():
		var player: ArenaPlayer = players[pid]
		states.append(player.snapshot_dict())
	snapshot.rpc(_snapshot_tick, states)
	if sword_field != null and not multiplayer.get_peers().is_empty():
		world_snapshot.rpc(sword_field.snapshot())


@rpc("authority", "unreliable_ordered")
func world_snapshot(state: Dictionary) -> void:
	if multiplayer.is_server():
		return
	if sword_field != null:
		sword_field.apply_snapshot(state)


func _ensure_sword_field() -> void:
	if sword_field != null or players_root == null:
		return
	var world := players_root.get_parent() as Node3D
	if world == null:
		return
	sword_field = SwordField.new()
	sword_field.name = "SwordField"
	world.add_child(sword_field)
	sword_field.setup(self, multiplayer.is_server())


func _spawn_player(peer_id: int) -> void:
	if players.has(peer_id):
		return
	var slot := next_slot
	next_slot += 1
	slots[peer_id] = slot
	var pos := ArenaBuilder.spawn_position(slot)
	_ensure_player(peer_id, pos, true)
	if multiplayer.is_server():
		for other in multiplayer.get_peers():
			spawn_player.rpc_id(other, peer_id, pos, slot)
	_notify_count()


func _ensure_player(peer_id: int, pos: Vector3, simulated: bool) -> void:
	if players.has(peer_id):
		return
	if players_root == null:
		Log.error("net", "players root missing")
		return
	var player := ArenaPlayer.new()
	var slot := int(slots.get(peer_id, 0))
	player.setup(peer_id, ArenaBuilder.color_for_peer(slot), simulated)
	players_root.add_child(player)
	player.global_position = pos
	players[peer_id] = player
	var local_id := multiplayer.get_unique_id()
	if peer_id == local_id:
		var start_third := camera_mode != "first"
		player.attach_local_camera(start_third)
		if camera_mode == "first":
			player.camera_rig.set_third_person(false)
		if has_initial_yaw:
			player.camera_rig.yaw = initial_yaw
			sampler.yaw = initial_yaw
	Log.info("net", "player spawned", {
		"peer": peer_id,
		"pos": pos,
		"simulated": simulated,
		"count": players.size(),
		"event": "player_spawned",
	})


func _remove_player(peer_id: int) -> void:
	if not players.has(peer_id):
		return
	var player: ArenaPlayer = players[peer_id]
	players.erase(peer_id)
	inputs.erase(peer_id)
	slots.erase(peer_id)
	if is_instance_valid(player):
		player.queue_free()
	Log.info("net", "player despawned", {
		"peer": peer_id,
		"count": players.size(),
		"event": "player_despawned",
	})
	_notify_count()


func _notify_count() -> void:
	player_count_changed.emit(players.size())
	Log.info("net", "player count", {"count": players.size(), "event": "player_count"})


func _on_peer_connected(id: int) -> void:
	Log.info("net", "peer connected", {"peer": id, "event": "peer_connected"})
	# Spawn happens when the client reports ready, so RPCs are not lost.


func _on_peer_disconnected(id: int) -> void:
	Log.info("net", "peer disconnected", {"peer": id, "event": "peer_disconnected"})
	if multiplayer.is_server():
		_remove_player(id)
		despawn_player.rpc(id)


func _on_connected_to_server() -> void:
	Log.info("net", "connected to server", {
		"peer": multiplayer.get_unique_id(),
		"event": "join_connected",
	})
	session_connected.emit()
	if not _local_ready_sent:
		_local_ready_sent = true
		client_ready.rpc_id(1)


func _on_connection_failed() -> void:
	_started = false
	Log.error("net", "connection failed", {"event": "connection_failed"})
	session_failed.emit("connection failed")


func _on_server_disconnected() -> void:
	Log.warn("net", "server disconnected", {"event": "server_disconnected"})
	session_failed.emit("server disconnected")


func _log_state() -> void:
	var list: Array = []
	for pid in players.keys():
		var player: ArenaPlayer = players[pid]
		list.append({
			"id": pid,
			"pos": player.global_position,
			"vel": player.linear_velocity,
			"yaw": player.replicated_yaw,
			"grapple_active": player.grapple.active if player.grapple != null else false,
			"grapple_anchor": player.grapple.anchor if player.grapple != null else Vector3.ZERO,
			"speed": player.linear_velocity.length(),
		})
	Log.info("net", "state", {
		"event": "state",
		"count": players.size(),
		"tick": _snapshot_tick,
		"players": list,
		"role": "host" if multiplayer.is_server() else "client",
	})


func _as_vec3(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and value.size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.ZERO
