class_name DevMenu
extends CanvasLayer
## Primitive in-session tuning menu. Edits go through the server and replicate.

var session: NetSession
var open: bool = false
var status_label: Label
var _fields: Dictionary = {}
var _panel: PanelContainer
var _built: bool = false


func _ready() -> void:
	name = "DevMenu"
	layer = 20
	_build()
	visible = false
	GameConfig.tuning_changed.connect(_refresh_from_config)


func bind_session(active: NetSession) -> void:
	session = active


func set_open(enabled: bool) -> void:
	open = enabled
	visible = enabled
	if enabled:
		_refresh_from_config()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Log.info("tune", "developer menu opened", {"event": "dev_menu_opened"})
	elif DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle() -> void:
	set_open(not open)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.physical_keycode == KEY_F1:
			toggle()
			get_viewport().set_input_as_handled()


func _build() -> void:
	if _built:
		return
	_built = true
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.position = Vector2(16, 16)
	_panel.custom_minimum_size = Vector2(430, 660)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)

	var title := Label.new()
	title.text = "Developer tuning"
	box.add_child(title)

	var hint := Label.new()
	hint.text = "F1 closes this menu. Set applies on the server."
	box.add_child(hint)

	status_label = Label.new()
	status_label.text = "Ready"
	box.add_child(status_label)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(410, 560)
	box.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	_add_group(list, "movement")
	_add_group(list, "grapple")


func _add_group(list: VBoxContainer, group: String) -> void:
	var header := Label.new()
	header.text = group
	list.add_child(header)
	for key in GameConfig.tune_keys(group):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		list.add_child(row)
		var label := Label.new()
		label.text = key
		label.custom_minimum_size = Vector2(190, 0)
		row.add_child(label)
		var edit := LineEdit.new()
		edit.custom_minimum_size = Vector2(90, 0)
		edit.text = str(GameConfig.get_tune(group, key))
		row.add_child(edit)
		var button := Button.new()
		button.text = "Set"
		button.pressed.connect(_on_set.bind(group, key, edit))
		row.add_child(button)
		_fields["%s.%s" % [group, key]] = edit


func _on_set(group: String, key: String, edit: LineEdit) -> void:
	if session == null:
		status_label.text = "No session"
		return
	if not edit.text.is_valid_float():
		status_label.text = "Not a number"
		return
	var value := float(edit.text)
	session.submit_tune(group, key, value)
	status_label.text = "Requested %s.%s = %s" % [group, key, value]


func _refresh_from_config() -> void:
	for group in ["movement", "grapple"]:
		for key in GameConfig.tune_keys(group):
			var field: LineEdit = _fields.get("%s.%s" % [group, key])
			if field != null and not field.has_focus():
				field.text = str(GameConfig.get_tune(group, key))
	if status_label != null:
		status_label.text = "Revision %d" % GameConfig.revision
