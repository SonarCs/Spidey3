extends Node
## Bootstraps logging, lobby or CLI session, arena, and optional test hooks.

var args: CliArgs
var lobby: LobbyMenu
var session: NetSession
var world: Node3D
var dev_menu: DevMenu
var host_addresses: CanvasLayer
var _tune_applied: bool = false
var _tune_phase: String = "wait"
var _tune_time: float = 0.0
var _tune_peak_speed: float = 0.0
var _tune_done: bool = false
var _elapsed: float = 0.0
var _screenshot_done: bool = false
var _quitting: bool = false


func _ready() -> void:
	Log.configure_from_args(OS.get_cmdline_user_args())
	args = CliArgs.parse()
	Log.info("boot", "startup", {
		"host": args.host,
		"join": args.join_ip,
		"port": args.port,
		"auto_move": args.auto_move,
		"physics_engine": String(ProjectSettings.get_setting("physics/3d/physics_engine", "")),
		"display": DisplayServer.get_name(),
	})
	if args.wants_session():
		_start_from_cli()
	else:
		_show_lobby()


func _process(delta: float) -> void:
	_elapsed += delta
	if args == null:
		return
	_tick_tune(delta)
	if args.screenshot != "" and not _screenshot_done and _elapsed >= args.screenshot_after:
		_screenshot_done = true
		_capture_screenshot(args.screenshot)
	if args.quit_after > 0.0 and _elapsed >= args.quit_after and not _quitting:
		_quitting = true
		Log.info("boot", "quit after timeout", {"seconds": args.quit_after, "event": "quit_after"})
		get_tree().quit(0)


func _show_lobby() -> void:
	lobby = LobbyMenu.new()
	add_child(lobby)
	lobby.host_requested.connect(_on_host_requested)
	lobby.join_requested.connect(_on_join_requested)
	Log.info("boot", "lobby shown", {"event": "lobby_shown"})


func _on_host_requested(port: int) -> void:
	if session != null:
		return
	args.host = true
	args.port = port if port > 0 else 7777
	lobby.set_status("Hosting on %d" % args.port)
	_begin_session(true, "", args.port)


func _on_join_requested(ip: String, port: int) -> void:
	if session != null:
		return
	ip = ip.strip_edges()
	args.port = port if port > 0 else 7777
	if ip.count(":") == 1:
		var parts := ip.split(":")
		if parts[1].is_valid_int():
			args.port = int(parts[1])
			ip = parts[0]
	args.join_ip = ip
	lobby.set_status("Connecting to %s:%d" % [ip, args.port])
	_begin_session(false, ip, args.port)


func _start_from_cli() -> void:
	if args.host:
		_begin_session(true, "", args.port)
	else:
		_begin_session(false, args.join_ip, args.port)


func _begin_session(as_host: bool, ip: String, port: int) -> void:
	if lobby != null and as_host:
		lobby.visible = false
	_build_world()
	session = NetSession.new()
	session.name = "NetSession"
	session.auto_move = args.auto_move
	session.camera_mode = args.camera if args.camera != "" else "third"
	session.initial_yaw = args.yaw
	session.has_initial_yaw = args.has_yaw
	session.players_root = world.get_node("Players")
	add_child(session)
	session.session_failed.connect(_on_session_failed)
	session.session_connected.connect(_on_session_connected)
	session.player_count_changed.connect(_on_player_count_changed)
	if as_host and (args.grapple_test or args.momentum_test or args.grapple_demo or args.grapple_ceiling_test or args.grapple_elastic_test or args.grapple_range_test):
		var harness := GrappleHarness.new()
		harness.name = "GrappleHarness"
		harness.session = session
		if args.momentum_test:
			harness.mode = "momentum"
		elif args.grapple_demo:
			harness.mode = "demo"
		elif args.grapple_ceiling_test:
			harness.mode = "ceiling"
		elif args.grapple_elastic_test:
			harness.mode = "elastic"
		elif args.grapple_range_test:
			harness.mode = "range"
		else:
			harness.mode = "grapple"
		add_child(harness)
	var err: Error
	if as_host:
		DisplayServer.window_set_title("Spidey Arena — Host")
		err = session.host(port)
	else:
		DisplayServer.window_set_title("Spidey Arena — Client")
		err = session.join(ip, port)
	if err != OK:
		Log.error("boot", "session start failed", {"error": err})
		get_tree().quit(1)
		return
	if as_host:
		_show_host_addresses(port)
	dev_menu = DevMenu.new()
	add_child(dev_menu)
	dev_menu.bind_session(session)
	if args.dev_menu:
		dev_menu.set_open(true)


func _tick_tune(delta: float) -> void:
	if session == null or args == null:
		return
	if not _tune_applied and args.set_tune.size() > 0 and _elapsed >= 0.4:
		_tune_applied = true
		for spec in args.set_tune:
			_apply_tune_spec(String(spec))
	if not args.tune_test or not args.host or _tune_done:
		return
	_tune_time += delta
	if _tune_phase == "wait":
		if session.player_count() >= 2:
			_tune_phase = "change"
		elif _tune_time > 4.0:
			_tune_done = true
			Log.error("tune", "tune test never saw a client", {"event": "tune_test", "ok": false})
			get_tree().quit(1)
		return
	if _tune_phase == "change":
		session.submit_tune("movement", "move_speed", 14.0)
		session.submit_tune("grapple", "max_range", 19.0)
		session.use_scripted_input = true
		session.scripted_input = {
			"move_x": 0.0,
			"move_z": 1.0,
			"jump": false,
			"yaw": 0.0,
			"pitch": 0.0,
			"grapple": false,
		}
		var player: ArenaPlayer = session.players.get(1)
		if player != null:
			player.global_position = Vector3(0.0, 1.05, 10.0)
			player.linear_velocity = Vector3.ZERO
		_tune_phase = "run"
		_tune_time = 0.0
		return
	if _tune_phase == "run":
		var runner: ArenaPlayer = session.players.get(1)
		if runner != null:
			var horiz := Vector3(runner.linear_velocity.x, 0.0, runner.linear_velocity.z).length()
			_tune_peak_speed = maxf(_tune_peak_speed, horiz)
		if _tune_time >= 1.0:
			_tune_done = true
			var used_new_speed := _tune_peak_speed > 11.0
			var ok := used_new_speed and is_equal_approx(GameConfig.movement.move_speed, 14.0)
			Log.info("tune", "tune test result", {
				"event": "tune_test",
				"ok": ok,
				"peak_speed": _tune_peak_speed,
				"move_speed": GameConfig.movement.move_speed,
				"max_range": GameConfig.grapple.max_range,
			})
			get_tree().quit(0 if ok else 1)


func _apply_tune_spec(spec: String) -> void:
	var parts := spec.split("=")
	if parts.size() != 2:
		Log.warn("tune", "bad --set-tune", {"spec": spec})
		return
	var path := parts[0].split(".")
	if path.size() != 2:
		Log.warn("tune", "bad --set-tune", {"spec": spec})
		return
	session.submit_tune(path[0], path[1], float(parts[1]))


func _build_world() -> void:
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	ArenaBuilder.build(world)
	var players := Node3D.new()
	players.name = "Players"
	world.add_child(players)


func _show_host_addresses(port: int) -> void:
	var addresses := session.shared_addresses()
	var tailscale: PackedStringArray = []
	var other: PackedStringArray = []
	for addr in addresses:
		var parts := String(addr).split(".")
		var second := int(parts[1]) if parts.size() == 4 else -1
		if parts.size() == 4 and parts[0] == "100" and second >= 64 and second <= 127:
			tailscale.append(String(addr))
		else:
			other.append(String(addr))
	var lines: PackedStringArray = ["Hosting on port %d" % port]
	if tailscale.is_empty():
		lines.append("No Tailscale 100.x address found")
	else:
		lines.append("Join this Tailscale address: %s" % ", ".join(tailscale))
	if not other.is_empty():
		lines.append("Same network: %s" % ", ".join(other))
	lines.append("If join times out, allow inbound UDP %d on this computer" % port)
	Log.info("net", "host addresses", {
		"event": "host_addresses",
		"tailscale": ",".join(tailscale),
		"other": ",".join(other),
		"port": port,
	})
	host_addresses = CanvasLayer.new()
	host_addresses.name = "HostAddresses"
	add_child(host_addresses)
	var label := Label.new()
	label.text = "\n".join(lines)
	label.position = Vector2(16, 16)
	label.add_theme_color_override("font_color", Color(1, 1, 1))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 6)
	host_addresses.add_child(label)


func _on_session_connected() -> void:
	if lobby != null:
		lobby.visible = false
		lobby.set_status("Connected")


func _on_session_failed(reason: String) -> void:
	Log.error("boot", "session failed", {"reason": reason})
	if session != null:
		session.queue_free()
		session = null
	if world != null:
		world.queue_free()
		world = null
	if dev_menu != null:
		dev_menu.queue_free()
		dev_menu = null
	if host_addresses != null:
		host_addresses.queue_free()
		host_addresses = null
	if lobby != null:
		lobby.visible = true
		lobby.set_status(reason)
	elif args.quit_after > 0.0 or args.test_role != "":
		get_tree().quit(1)


func _on_player_count_changed(count: int) -> void:
	if lobby != null:
		lobby.set_status("Players: %d" % count)


func _capture_screenshot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		Log.warn("boot", "screenshot skipped on headless", {"path": path})
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null:
		Log.error("boot", "screenshot failed", {"path": path})
		return
	var abs_path := path
	if not path.is_absolute_path():
		abs_path = ProjectSettings.globalize_path("res://").path_join(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := image.save_png(abs_path)
	Log.info("boot", "screenshot saved", {"path": abs_path, "error": err, "event": "screenshot_saved"})
