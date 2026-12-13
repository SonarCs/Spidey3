extends Node
## Structured runtime logging.
##
## Lines are JSON objects, one per line, so agents can grep and parse them:
## {"t":"...","level":"INFO","tag":"net","msg":"peer connected","peer":2}
##
## Default file: <project>/logs/runtime-<pid>.log when that directory is writable,
## otherwise user://logs/runtime-<pid>.log. Override with --log-file <path>.
## The absolute path is printed at startup and written as the first log line.
## A copy of the latest session is also written to user://logs/game.log.

enum Level { DEBUG, INFO, WARN, ERROR }

const LEVEL_NAMES := ["DEBUG", "INFO", "WARN", "ERROR"]

var min_level: int = Level.DEBUG
var log_path: String = ""
var user_log_path: String = ""

var _file: FileAccess
var _user_file: FileAccess
var _ready_done: bool = false
var _pending: Array[String] = []


func _ready() -> void:
	_open_default()
	_ready_done = true
	configure_from_args(OS.get_cmdline_user_args())


func configure_from_args(args: PackedStringArray) -> void:
	var path := ""
	var level_name := ""
	var i := 0
	while i < args.size():
		var a := args[i]
		if a == "--log-file" and i + 1 < args.size():
			path = args[i + 1]
			i += 1
		elif a == "--log-level" and i + 1 < args.size():
			level_name = args[i + 1].to_upper()
			i += 1
		i += 1
	if level_name != "":
		var idx := LEVEL_NAMES.find(level_name)
		if idx >= 0:
			min_level = idx
	if path != "":
		_open_path(path)
	info("log", "logger ready", {"path": log_path, "user_path": user_log_path})


func debug(tag: String, msg: String, fields: Dictionary = {}) -> void:
	_write(Level.DEBUG, tag, msg, fields)


func info(tag: String, msg: String, fields: Dictionary = {}) -> void:
	_write(Level.INFO, tag, msg, fields)


func warn(tag: String, msg: String, fields: Dictionary = {}) -> void:
	_write(Level.WARN, tag, msg, fields)


func error(tag: String, msg: String, fields: Dictionary = {}) -> void:
	_write(Level.ERROR, tag, msg, fields)


func _open_default() -> void:
	var project_logs := ProjectSettings.globalize_path("res://logs")
	DirAccess.make_dir_recursive_absolute(project_logs)
	var candidate := project_logs.path_join("runtime-%d.log" % OS.get_process_id())
	var probe := FileAccess.open(candidate, FileAccess.WRITE)
	if probe != null:
		probe.close()
		_open_path(candidate)
	else:
		var fallback_dir := ProjectSettings.globalize_path("user://logs")
		DirAccess.make_dir_recursive_absolute(fallback_dir)
		_open_path(fallback_dir.path_join("runtime-%d.log" % OS.get_process_id()))


func _open_path(path: String) -> void:
	if _file != null:
		_file.close()
		_file = null
	var abs_path := path
	if not path.is_absolute_path():
		abs_path = ProjectSettings.globalize_path("res://").path_join(path)
	var dir := abs_path.get_base_dir()
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	_file = FileAccess.open(abs_path, FileAccess.WRITE)
	log_path = abs_path
	if _file == null:
		push_error("Log: cannot open %s" % abs_path)
		log_path = ""
	var user_dir := ProjectSettings.globalize_path("user://logs")
	DirAccess.make_dir_recursive_absolute(user_dir)
	user_log_path = user_dir.path_join("game.log")
	_user_file = FileAccess.open(user_log_path, FileAccess.WRITE)
	print("LOG_FILE=%s" % log_path)
	print("LOG_USER_FILE=%s" % user_log_path)
	for line in _pending:
		_emit_line(line)
	_pending.clear()


func _write(level: int, tag: String, msg: String, fields: Dictionary) -> void:
	if level < min_level:
		return
	var record := {
		"t": Time.get_datetime_string_from_system(true, true),
		"level": LEVEL_NAMES[level],
		"tag": tag,
		"msg": msg,
		"pid": OS.get_process_id(),
	}
	for key in fields.keys():
		record[str(key)] = _sanitize(fields[key])
	var line := JSON.stringify(record)
	if not _ready_done or (log_path == "" and _file == null and _pending.size() < 64 and not _ready_done):
		pass
	if _file == null and not _ready_done:
		_pending.append(line)
		print(line)
		return
	_emit_line(line)
	print(line)


func _emit_line(line: String) -> void:
	if _file != null:
		_file.store_line(line)
		_file.flush()
	if _user_file != null:
		_user_file.store_line(line)
		_user_file.flush()


func _sanitize(value: Variant) -> Variant:
	match typeof(value):
		TYPE_VECTOR2:
			return [snappedf(value.x, 0.001), snappedf(value.y, 0.001)]
		TYPE_VECTOR3:
			return [snappedf(value.x, 0.001), snappedf(value.y, 0.001), snappedf(value.z, 0.001)]
		TYPE_COLOR:
			return value.to_html(false)
		TYPE_FLOAT:
			return snappedf(value, 0.001)
		TYPE_DICTIONARY:
			var out := {}
			for key in value.keys():
				out[str(key)] = _sanitize(value[key])
			return out
		TYPE_ARRAY:
			var arr: Array = []
			for item in value:
				arr.append(_sanitize(item))
			return arr
		_:
			return value
