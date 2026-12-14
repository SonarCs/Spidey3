class_name PlayerCamera
extends Node3D
## Local first-person / third-person camera. Not replicated.
## Toggle with V. Yaw and pitch are read by PlayerInputSampler.

var yaw: float = 0.0
var pitch: float = 0.0
var third_person: bool = false
var config: MovementConfig
var camera: Camera3D
var _body_mesh: MeshInstance3D
var _local_visual: Node3D
var _local_label: Label3D


func setup(movement: MovementConfig, body_mesh: MeshInstance3D, start_third: bool, local_visual: Node3D = null, local_label: Label3D = null) -> void:
	config = movement
	_body_mesh = body_mesh
	_local_visual = local_visual
	_local_label = local_label
	third_person = start_third
	name = "CameraRig"
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.current = true
	camera.fov = 75.0
	camera.near = 0.05
	camera.far = 16000.0
	add_child(camera)
	_apply_mode()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func set_third_person(enabled: bool) -> void:
	third_person = enabled
	_apply_mode()


func toggle() -> void:
	set_third_person(not third_person)
	Log.info("camera", "camera mode", {"third_person": third_person})


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.physical_keycode == KEY_V:
			toggle()
			get_viewport().set_input_as_handled()
		elif key.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		yaw -= motion.relative.x * config.mouse_sensitivity
		pitch -= motion.relative.y * config.mouse_sensitivity
		pitch = clampf(pitch, -config.pitch_limit, config.pitch_limit)


func _process(_delta: float) -> void:
	rotation = Vector3(0.0, yaw, 0.0)
	if camera != null:
		camera.rotation = Vector3(pitch, 0.0, 0.0)


func _apply_mode() -> void:
	if camera == null or config == null:
		return
	if third_person:
		camera.position = Vector3(0.0, config.third_person_height, config.third_person_distance)
		if _local_visual != null:
			_local_visual.visible = true
		if _local_label != null:
			_local_label.visible = true
		if _body_mesh != null:
			_body_mesh.visible = true
	else:
		camera.position = Vector3(0.0, config.first_person_eye_height, 0.0)
		if _local_visual != null:
			_local_visual.visible = false
		if _local_label != null:
			_local_label.visible = false
		if _body_mesh != null:
			_body_mesh.visible = false
