class_name LobbyMenu
extends CanvasLayer
## Minimal host/join screen. Not production UI.

signal host_requested(port: int)
signal join_requested(ip: String, port: int)

var status_label: Label
var ip_edit: LineEdit
var port_edit: LineEdit


func _ready() -> void:
	name = "Lobby"
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var panel := PanelContainer.new()
	panel.position = Vector2(40, 40)
	panel.custom_minimum_size = Vector2(460, 280)
	root.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var title := Label.new()
	title.text = "Spidey Arena"
	box.add_child(title)

	var hint := Label.new()
	hint.text = "Join the host Tailscale 100.x address, port 7777."
	box.add_child(hint)

	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "IP"
	ip_edit.text = "127.0.0.1"
	box.add_child(ip_edit)

	port_edit = LineEdit.new()
	port_edit.placeholder_text = "Port"
	port_edit.text = "7777"
	box.add_child(port_edit)

	var host_btn := Button.new()
	host_btn.text = "Host"
	host_btn.pressed.connect(_on_host)
	box.add_child(host_btn)

	var join_btn := Button.new()
	join_btn.text = "Join"
	join_btn.pressed.connect(_on_join)
	box.add_child(join_btn)

	status_label = Label.new()
	status_label.text = "Idle"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size = Vector2(420, 0)
	box.add_child(status_label)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func set_status(text: String) -> void:
	if status_label != null:
		status_label.text = text


func _on_host() -> void:
	host_requested.emit(int(port_edit.text))


func _on_join() -> void:
	join_requested.emit(ip_edit.text.strip_edges(), int(port_edit.text))
