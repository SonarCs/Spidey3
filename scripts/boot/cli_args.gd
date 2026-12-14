class_name CliArgs
extends RefCounted
## Parses arguments after `--`.
##
##   --host
##   --join <ip>
##   --port <port>
##   --log-file <path>
##   --log-level debug|info|warn|error
##   --auto-move
##   --quit-after <seconds>
##   --camera first|third
##   --screenshot <path>
##   --screenshot-after <seconds>
##   --test-role host|client
##   --yaw <radians>   initial look yaw, useful for demos
##   --grapple-test
##   --momentum-test
##   --grapple-demo
##   --grapple-ceiling-test
##   --grapple-elastic-test
##   --grapple-range-test
##   --dev-menu
##   --tune-test
##   --set-tune <group.key=value>

var host: bool = false
var yaw: float = 0.0
var has_yaw: bool = false
var join_ip: String = ""
var port: int = 7777
var log_file: String = ""
var auto_move: bool = false
var quit_after: float = 0.0
var camera: String = ""
var screenshot: String = ""
var screenshot_after: float = 2.5
var test_role: String = ""
var grapple_test: bool = false
var momentum_test: bool = false
var grapple_demo: bool = false
var grapple_ceiling_test: bool = false
var grapple_elastic_test: bool = false
var grapple_range_test: bool = false
var dev_menu: bool = false
var tune_test: bool = false
var set_tune: PackedStringArray = PackedStringArray()


static func parse(argv: PackedStringArray = OS.get_cmdline_user_args()) -> CliArgs:
	var args := CliArgs.new()
	var i := 0
	while i < argv.size():
		var a := String(argv[i])
		match a:
			"--host":
				args.host = true
			"--join":
				i += 1
				if i < argv.size():
					args.join_ip = String(argv[i])
			"--port":
				i += 1
				if i < argv.size():
					args.port = int(argv[i])
			"--log-file":
				i += 1
				if i < argv.size():
					args.log_file = String(argv[i])
			"--log-level":
				i += 1
			"--auto-move":
				args.auto_move = true
			"--quit-after":
				i += 1
				if i < argv.size():
					args.quit_after = float(argv[i])
			"--camera":
				i += 1
				if i < argv.size():
					args.camera = String(argv[i])
			"--screenshot":
				i += 1
				if i < argv.size():
					args.screenshot = String(argv[i])
			"--screenshot-after":
				i += 1
				if i < argv.size():
					args.screenshot_after = float(argv[i])
			"--test-role":
				i += 1
				if i < argv.size():
					args.test_role = String(argv[i])
			"--grapple-test":
				args.grapple_test = true
			"--momentum-test":
				args.momentum_test = true
			"--grapple-demo":
				args.grapple_demo = true
			"--grapple-ceiling-test":
				args.grapple_ceiling_test = true
			"--grapple-elastic-test":
				args.grapple_elastic_test = true
			"--grapple-range-test":
				args.grapple_range_test = true
			"--dev-menu":
				args.dev_menu = true
			"--tune-test":
				args.tune_test = true
			"--set-tune":
				i += 1
				if i < argv.size():
					args.set_tune.append(String(argv[i]))
			"--yaw":
				i += 1
				if i < argv.size():
					args.yaw = float(argv[i])
					args.has_yaw = true
			_:
				Log.warn("boot", "unknown argument", {"arg": a})
		i += 1
	return args


func wants_session() -> bool:
	return host or join_ip != ""
