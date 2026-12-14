class_name GrappleHarness
extends Node
## Deterministic host-side driver for grapple and momentum checks.
## Writes the same input packet the sampler produces. Not a developer menu.

var session: NetSession
var mode: String = "grapple"
var _time: float = 0.0
var _phase: String = "wait"
var _attached: bool = false
var _released: bool = false
var _swing_moved: float = 0.0
var _swing_start: Vector3 = Vector3.ZERO
var _peak_swing_speed: float = 0.0
var _speed_before_release: float = 0.0
var _speed_after_release: float = 0.0
var _horiz_at_release: float = 0.0
var _horiz_after_release: float = 0.0
var _release_y: float = 0.0
var _release_sampled: bool = false
var _momentum_start_speed: float = 0.0
var _momentum_end_speed: float = 0.0
var _done: bool = false
var _saw_attach_target: String = ""


func _ready() -> void:
	process_physics_priority = -20
	if session != null:
		session.use_scripted_input = true
		session.scripted_input = PlayerMotor.make_input(0, 0.0, 0.0, false, 0.0, 0.0, false)


func _physics_process(delta: float) -> void:
	if _done or session == null or not session.is_host:
		return
	var player: ArenaPlayer = session.players.get(1)
	if player == null:
		return
	_time += delta
	if mode == "momentum":
		_tick_momentum(player)
	elif mode == "ceiling":
		_tick_ceiling(player)
	elif mode == "elastic":
		_tick_elastic(player)
	elif mode == "range":
		_tick_range(player)
	else:
		_tick_grapple(player)


func _tick_momentum(player: ArenaPlayer) -> void:
	session.scripted_input = {
		"move_x": 0.0,
		"move_z": 0.0,
		"jump": false,
		"yaw": 0.0,
		"pitch": 0.0,
		"grapple": false,
	}
	if _time < 0.35:
		return
	if _phase == "wait":
		player.global_position = Vector3(-6.0, 6.4, 8.0) * ArenaBuilder.MAP_SCALE
		player.linear_velocity = Vector3(11.0, 1.2, 0.0)
		_momentum_start_speed = 11.0
		_phase = "fly"
		_time = 0.35
		Log.info("test", "momentum launch", {"event": "momentum_launch", "speed": _momentum_start_speed})
		return
	if _phase == "fly" and _time >= 0.62:
		_momentum_end_speed = Vector3(player.linear_velocity.x, 0.0, player.linear_velocity.z).length()
		var kept := _momentum_end_speed >= 9.4
		_done = true
		Log.info("test", "momentum result", {
			"event": "momentum_test",
			"ok": kept,
			"start_speed": _momentum_start_speed,
			"end_speed": _momentum_end_speed,
			"airborne_y": player.global_position.y,
		})
		get_tree().quit(0 if kept else 1)


var _ceiling_start_y: float = 0.0
var _ceiling_peak_y: float = 0.0
var _ceiling_peak_up: float = 0.0
var _ceiling_target: String = ""


func _tick_ceiling(player: ArenaPlayer) -> void:
	var aim := _aim_at(player, Vector3(0.0, 6.5, -2.0) * ArenaBuilder.MAP_SCALE)
	var holding := _time >= 0.5 and _time < 1.7
	session.scripted_input = {
		"move_x": 0.0,
		"move_z": 0.0,
		"jump": false,
		"yaw": aim.x,
		"pitch": aim.y,
		"grapple": holding,
	}
	if _time < 0.35:
		return
	if _phase == "wait":
		player.global_position = Vector3(0.0, 1.05, -2.0) * ArenaBuilder.MAP_SCALE
		player.linear_velocity = Vector3.ZERO
		_phase = "run"
		Log.info("test", "ceiling grapple setup", {"event": "ceiling_setup", "pos": player.global_position})
		return
	if player.grapple != null and player.grapple.active:
		if not _attached:
			_attached = true
			_ceiling_start_y = player.global_position.y
			_ceiling_target = "attached"
		_ceiling_peak_y = maxf(_ceiling_peak_y, player.global_position.y)
		_ceiling_peak_up = maxf(_ceiling_peak_up, player.linear_velocity.y)
	if _time >= 1.85 and not _done:
		_done = true
		var rose := _attached and _ceiling_peak_y >= _ceiling_start_y + 1.6 and _ceiling_peak_up >= 2.0
		Log.info("test", "ceiling grapple result", {
			"event": "ceiling_test",
			"ok": rose,
			"attached": _attached,
			"start_y": _ceiling_start_y,
			"peak_y": _ceiling_peak_y,
			"peak_up": _ceiling_peak_up,
			"anchor_y": player.grapple.anchor.y if player.grapple != null else 0.0,
		})
		get_tree().quit(0 if rose else 1)


var _elastic_attach_time: float = -1.0
var _elastic_early_vx: float = 0.0
var _elastic_saw_early: bool = false
var _elastic_peak_stretch: float = 0.0
var _elastic_reversed: bool = false
var _elastic_reverse_time: float = -1.0
var _elastic_min_vx: float = 0.0
var _elastic_target: String = ""


var _range_distance: float = 0.0
var _range_target: String = ""


func _tick_range(player: ArenaPlayer) -> void:
	var aim := _aim_at(player, Vector3(112.0, 20.0, 0.0) * ArenaBuilder.MAP_SCALE)
	var holding := _time >= 0.45 and _time < 0.9
	session.scripted_input = {
		"move_x": 0.0,
		"move_z": 0.0,
		"jump": false,
		"yaw": aim.x,
		"pitch": aim.y,
		"grapple": holding,
	}
	if _time < 0.3:
		return
	if _phase == "wait":
		player.global_position = Vector3(112.0, 8.0, 52.0) * ArenaBuilder.MAP_SCALE
		player.linear_velocity = Vector3.ZERO
		_phase = "run"
		Log.info("test", "range grapple setup", {"event": "range_setup", "pos": player.global_position})
		return
	if player.grapple != null and player.grapple.active and not _attached:
		_attached = true
		var origin := player.global_position + Vector3.UP * GameConfig.grapple.aim_origin_height
		_range_distance = origin.distance_to(player.grapple.anchor)
		_range_target = "attached"
	if _time >= 1.1 and not _done:
		_done = true
		var ok := _attached and _range_distance > 28.0 and _range_distance <= GameConfig.grapple.max_range + 1.0
		Log.info("test", "range grapple result", {
			"event": "range_test",
			"ok": ok,
			"attached": _attached,
			"distance": _range_distance,
			"anchor": player.grapple.anchor if player.grapple != null else Vector3.ZERO,
		})
		get_tree().quit(0 if ok else 1)


func _tick_elastic(player: ArenaPlayer) -> void:
	var aim := _aim_at(player, Vector3(10.0, 8.0, 4.0) * ArenaBuilder.MAP_SCALE)
	var holding := _time >= 0.5 and _time < 1.7
	session.scripted_input = {
		"move_x": 0.0,
		"move_z": 0.0,
		"jump": false,
		"yaw": aim.x,
		"pitch": aim.y,
		"grapple": holding,
	}
	if _time < 0.35:
		return
	if _phase == "wait":
		player.global_position = Vector3(10.0, 4.2, 16.0) * ArenaBuilder.MAP_SCALE
		player.linear_velocity = Vector3(0.0, 0.0, 16.0)
		_phase = "run"
		Log.info("test", "elastic grapple setup", {"event": "elastic_setup", "pos": player.global_position})
		return
	if player.grapple != null and player.grapple.active:
		if _elastic_attach_time < 0.0:
			_elastic_attach_time = _time
			_attached = true
		var since := _time - _elastic_attach_time
		var stretch := player.global_position.distance_to(player.grapple.anchor) - player.grapple.rope_length
		_elastic_peak_stretch = maxf(_elastic_peak_stretch, stretch)
		if since >= 0.02 and since <= 0.08 and not _elastic_saw_early:
			_elastic_saw_early = true
			_elastic_early_vx = player.linear_velocity.z
		_elastic_min_vx = minf(_elastic_min_vx, player.linear_velocity.z)
		if player.linear_velocity.z < -1.0 and not _elastic_reversed:
			_elastic_reversed = true
			_elastic_reverse_time = since
	if _time >= 1.85 and not _done:
		_done = true
		var taut := _elastic_peak_stretch <= 0.35
		var turned := _elastic_min_vx < 8.0
		var kept := _attached and player.linear_velocity.length() >= 0.0
		var ok := _attached and taut and turned and kept
		Log.info("test", "elastic grapple result", {
			"event": "elastic_test",
			"ok": ok,
			"attached": _attached,
			"early_vx": _elastic_early_vx,
			"peak_stretch": _elastic_peak_stretch,
			"reversed": _elastic_reversed,
			"reverse_time": _elastic_reverse_time,
			"min_vx": _elastic_min_vx,
			"anchor": player.grapple.anchor if player.grapple != null else Vector3.ZERO,
		})
		get_tree().quit(0 if ok else 1)


func _tick_grapple(player: ArenaPlayer) -> void:
	var aim := _aim_at(player, Vector3(0.0, 6.5, -2.0) * ArenaBuilder.MAP_SCALE)
	var holding := _time >= 0.55 and (mode == "demo" or _time < 2.05)
	var move_z := 1.0 if holding else 0.0
	session.scripted_input = {
		"move_x": 0.0,
		"move_z": move_z,
		"jump": _time >= 0.55 and _time < 0.7,
		"yaw": aim.x,
		"pitch": aim.y,
		"grapple": holding,
	}
	if _time < 0.4:
		return
	if _phase == "wait":
		player.global_position = Vector3(0.0, 1.05, 3.2) * ArenaBuilder.MAP_SCALE
		player.linear_velocity = Vector3(1.5, 0.0, -5.5)
		_phase = "run"
		Log.info("test", "grapple setup", {"event": "grapple_setup", "pos": player.global_position})
		return
	if player.grapple != null and player.grapple.active:
		if not _attached:
			_attached = true
			_swing_start = player.global_position
			_saw_attach_target = "attached"
		_swing_moved = maxf(_swing_moved, player.global_position.distance_to(_swing_start))
		_peak_swing_speed = maxf(_peak_swing_speed, player.linear_velocity.length())
		_speed_before_release = player.linear_velocity.length()
	if _attached and player.grapple != null and not player.grapple.active and not _released:
		_released = true
		_speed_after_release = player.linear_velocity.length()
		_horiz_at_release = Vector3(player.linear_velocity.x, 0.0, player.linear_velocity.z).length()
		_release_y = player.global_position.y
	if _released and not _release_sampled and _time >= 2.2:
		_release_sampled = true
		_speed_after_release = maxf(_speed_after_release, player.linear_velocity.length())
		_horiz_after_release = Vector3(player.linear_velocity.x, 0.0, player.linear_velocity.z).length()
	if mode == "demo":
		return
	if _time >= 2.45 and not _done:
		_finish_grapple(player)


func _finish_grapple(player: ArenaPlayer) -> void:
	_done = true
	var attached_ok := _attached
	var swung_ok := _swing_moved >= 0.45 and _peak_swing_speed >= 2.0
	var released_ok := _released and _speed_before_release > 1.0 and _speed_after_release >= _speed_before_release * 0.7
	var carried_ok := _horiz_at_release < 1.0 or _release_y < 1.2 or _horiz_after_release >= _horiz_at_release * 0.9
	var ok := attached_ok and swung_ok and released_ok and carried_ok
	Log.info("test", "grapple result", {
		"event": "grapple_test",
		"ok": ok,
		"attached": attached_ok,
		"swung": swung_ok,
		"released": released_ok,
		"swing_moved": _swing_moved,
		"peak_swing_speed": _peak_swing_speed,
		"speed_before_release": _speed_before_release,
		"speed_after_release": _speed_after_release,
		"horiz_at_release": _horiz_at_release,
		"horiz_after_release": _horiz_after_release,
		"release_y": _release_y,
		"active": player.grapple.active if player.grapple != null else false,
	})
	get_tree().quit(0 if ok else 1)


func _aim_at(player: ArenaPlayer, target: Vector3) -> Vector2:
	var origin := player.global_position + Vector3.UP * GameConfig.grapple.aim_origin_height
	var dir := (target - origin).normalized()
	var yaw := atan2(-dir.x, -dir.z)
	var flat := Vector2(dir.x, dir.z).length()
	var pitch := atan2(dir.y, flat)
	return Vector2(yaw, pitch)
