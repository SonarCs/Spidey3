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
var _view_model: Node3D
var _sword_pivot: Node3D
var sword_yaw: float = 0.0
var sword_pitch: float = 0.0
var _swinging: bool = false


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
	_build_view_model()
	_build_crosshair()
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
		if _swing_held():
			sword_yaw += motion.relative.x * config.mouse_sensitivity * 1.6
			sword_pitch -= motion.relative.y * config.mouse_sensitivity * 1.6
			sword_yaw = clampf(sword_yaw, -1.35, 1.35)
			sword_pitch = clampf(sword_pitch, -1.05, 1.05)
			_swinging = true
		else:
			yaw -= motion.relative.x * config.mouse_sensitivity
			pitch -= motion.relative.y * config.mouse_sensitivity
			pitch = clampf(pitch, -config.pitch_limit, config.pitch_limit)


func _swing_held() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _process(delta: float) -> void:
	if not _swing_held():
		var snap := 1.0 - exp(-22.0 * delta)
		sword_yaw = lerpf(sword_yaw, 0.0, snap)
		sword_pitch = lerpf(sword_pitch, 0.0, snap)
		if absf(sword_yaw) < 0.002:
			sword_yaw = 0.0
		if absf(sword_pitch) < 0.002:
			sword_pitch = 0.0
		_swinging = absf(sword_yaw) > 0.0 or absf(sword_pitch) > 0.0
	_apply_sword_view()
	rotation = Vector3(0.0, yaw, 0.0)
	if camera != null:
		camera.rotation = Vector3(pitch, 0.0, 0.0)
	var owner_player := get_parent() as ArenaPlayer
	if owner_player != null:
		owner_player._apply_sword_pose()


func set_held_sword_visible(held: bool) -> void:
	if _sword_pivot == null:
		return
	var saber := _sword_pivot.find_child("Lightsaber", true, false) as Node3D
	if saber != null:
		saber.visible = held


func _apply_sword_view() -> void:
	if _sword_pivot == null:
		return
	# Rest pose points the blade along the look direction. Offsets swing it away from center.
	_sword_pivot.rotation = Vector3(sword_pitch, -sword_yaw, 0.0)


func _build_view_model() -> void:
	_view_model = Node3D.new()
	_view_model.name = "ViewModel"
	camera.add_child(_view_model)
	var skin := Color(0.86, 0.68, 0.54)
	_add_hand(_view_model, "LeftHand", Vector3(-0.30, -0.28, -0.58), skin, false)
	_sword_pivot = Node3D.new()
	_sword_pivot.name = "SwordPivot"
	_sword_pivot.position = Vector3(0.28, -0.30, -0.50)
	_view_model.add_child(_sword_pivot)
	var right := _add_hand(_sword_pivot, "RightHand", Vector3.ZERO, skin, true)
	_add_lightsaber(right)
	_apply_sword_view()


func _add_hand(parent: Node3D, hand_name: String, pos: Vector3, skin: Color, right: bool) -> Node3D:
	var hand := Node3D.new()
	hand.name = hand_name
	hand.position = pos
	hand.rotation_degrees = Vector3(-28.0, 22.0 if right else -16.0, -6.0 if right else 8.0)
	parent.add_child(hand)
	_add_part(hand, "Palm", Vector3.ZERO, Vector3(0.13, 0.055, 0.16), skin)
	_add_part(hand, "Forearm", Vector3(0.0, -0.03, 0.16), Vector3(0.095, 0.08, 0.26), skin.darkened(0.08))
	var side := 1.0 if right else -1.0
	_add_part(hand, "Thumb", Vector3(side * 0.085, 0.012, -0.02), Vector3(0.042, 0.036, 0.09), skin)
	for i in 4:
		var x := -0.042 + float(i) * 0.028
		_add_part(hand, "Finger%d" % i, Vector3(x, 0.016, -0.115), Vector3(0.024, 0.028, 0.085), skin)
	return hand


func _aim_blade_forward(saber: Node3D) -> void:
	# Point the blade from the right hand toward the look center, just under the crosshair.
	var target := Vector3(0.0, -0.04, -2.2)
	var direction := (target - _sword_pivot.position).normalized()
	var y_axis := direction
	var x_axis := Vector3.UP.cross(y_axis)
	if x_axis.length() < 0.01:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	saber.basis = Basis(x_axis, y_axis, z_axis)


func _add_lightsaber(hand: Node3D) -> void:
	var saber := Node3D.new()
	saber.name = "Lightsaber"
	saber.position = Vector3(0.0, 0.0, -0.04)
	_aim_blade_forward(saber)
	hand.add_child(saber)
	_add_part(saber, "Hilt", Vector3(0.0, 0.12, 0.0), Vector3(0.055, 0.24, 0.055), Color(0.16, 0.17, 0.2))
	_add_part(saber, "Guard", Vector3(0.0, 0.26, 0.0), Vector3(0.11, 0.035, 0.11), Color(0.62, 0.64, 0.68))
	var blade := MeshInstance3D.new()
	blade.name = "Blade"
	var blade_mesh := CylinderMesh.new()
	blade_mesh.top_radius = 0.038
	blade_mesh.bottom_radius = 0.046
	blade_mesh.height = 2.6
	blade.mesh = blade_mesh
	blade.position = Vector3(0.0, 1.58, 0.0)
	var blade_mat := StandardMaterial3D.new()
	blade_mat.albedo_color = Color(0.72, 0.92, 1.0)
	blade_mat.emission_enabled = true
	blade_mat.emission = Color(0.4, 0.82, 1.0)
	blade_mat.emission_energy_multiplier = 5.0
	blade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blade.material_override = blade_mat
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	saber.add_child(blade)
	var glow := MeshInstance3D.new()
	glow.name = "BladeGlow"
	var glow_mesh := CylinderMesh.new()
	glow_mesh.top_radius = 0.07
	glow_mesh.bottom_radius = 0.08
	glow_mesh.height = 2.68
	glow.mesh = glow_mesh
	glow.position = Vector3(0.0, 1.58, 0.0)
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(0.3, 0.7, 1.0, 0.38)
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(0.25, 0.65, 1.0)
	glow_mat.emission_energy_multiplier = 2.6
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.material_override = glow_mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	saber.add_child(glow)


func _add_part(parent: Node3D, part_name: String, pos: Vector3, size: Vector3, color: Color) -> void:
	var part := MeshInstance3D.new()
	part.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.position = pos
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)


func _build_crosshair() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Crosshair"
	layer.layer = 10
	add_child(layer)
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var color := Color(0.95, 0.95, 0.92, 0.9)
	_add_crosshair_bar(root, Vector2(-7, -1), Vector2(5, 2), color)
	_add_crosshair_bar(root, Vector2(2, -1), Vector2(5, 2), color)
	_add_crosshair_bar(root, Vector2(-1, -7), Vector2(2, 5), color)
	_add_crosshair_bar(root, Vector2(-1, 2), Vector2(2, 5), color)


func _add_crosshair_bar(root: Control, offset: Vector2, size: Vector2, color: Color) -> void:
	var bar := ColorRect.new()
	bar.color = color
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_preset(Control.PRESET_CENTER)
	bar.offset_left = offset.x
	bar.offset_top = offset.y
	bar.offset_right = offset.x + size.x
	bar.offset_bottom = offset.y + size.y
	root.add_child(bar)


func _apply_mode() -> void:
	if camera == null or config == null:
		return
	if _view_model != null:
		_view_model.visible = not third_person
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
