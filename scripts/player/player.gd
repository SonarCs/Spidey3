class_name ArenaPlayer
extends RigidBody3D
## A networked player body.
##
## Server simulates with PlayerMotor. Clients freeze the body and display
## replicated snapshots. The local camera is attached only for the owning peer
## on the machine that renders that peer.

var peer_id: int = 0
var display_name: String = ""
var tint: Color = Color(0.3, 0.5, 0.9)
var last_seq: int = 0
var grounded: bool = false
var replicated_yaw: float = 0.0
var replicated_pitch: float = 0.0
var sword_yaw: float = 0.0
var sword_pitch: float = 0.0
var sword_held: bool = true
var right_arm: Node3D

var motor_state: Dictionary = {"jump_held": false, "grounded": false}
var latest_input: Dictionary = {}

var visual: Node3D
var mesh_instance: MeshInstance3D
var camera_rig: PlayerCamera
var grapple: GrappleController
var label: Label3D

var _target_position: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _has_snapshot: bool = false
var _simulated: bool = false


func setup(id: int, color: Color, simulated: bool) -> void:
	peer_id = id
	tint = color
	_simulated = simulated
	display_name = "P%d" % id
	name = "Player_%d" % id


func _ready() -> void:
	var cfg: MovementConfig = GameConfig.movement
	mass = cfg.mass
	gravity_scale = cfg.gravity_scale
	lock_rotation = true
	can_sleep = false
	continuous_cd = true
	linear_damp = 0.0
	angular_damp = 0.0
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	var mat := PhysicsMaterial.new()
	mat.friction = 0.0
	mat.bounce = 0.0
	physics_material_override = mat

	var shape := CollisionShape3D.new()
	shape.name = "Collision"
	var capsule := CapsuleShape3D.new()
	capsule.radius = cfg.capsule_radius
	capsule.height = cfg.capsule_height
	shape.shape = capsule
	add_child(shape)

	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)

	var built := PlayerAvatar.build(visual, tint)
	mesh_instance = built["torso"]
	right_arm = built["right_arm"]

	label = Label3D.new()
	label.name = "Name"
	label.text = display_name
	label.position = Vector3(0.0, cfg.capsule_height * 0.5 + 0.25, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.modulate = Color.WHITE
	add_child(label)

	grapple = GrappleController.new()
	add_child(grapple)
	grapple.setup(self, cfg)

	if not _simulated:
		freeze = true
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC

	latest_input = PlayerMotor.make_input(0, 0.0, 0.0, false, 0.0, 0.0, false)
	_target_position = global_position


func attach_local_camera(start_third: bool) -> PlayerCamera:
	camera_rig = PlayerCamera.new()
	add_child(camera_rig)
	camera_rig.setup(GameConfig.movement, mesh_instance, start_third, visual, label)
	return camera_rig


func refresh_tuning() -> void:
	var cfg: MovementConfig = GameConfig.movement
	mass = cfg.mass
	gravity_scale = cfg.gravity_scale
	var collision := get_node_or_null("Collision") as CollisionShape3D
	if collision != null and collision.shape is CapsuleShape3D:
		var capsule := collision.shape as CapsuleShape3D
		capsule.radius = cfg.capsule_radius
		capsule.height = cfg.capsule_height


func apply_server_input(input: Dictionary) -> void:
	latest_input = input
	last_seq = int(input.get("seq", last_seq))
	replicated_yaw = float(input.get("yaw", replicated_yaw))
	replicated_pitch = float(input.get("pitch", replicated_pitch))
	sword_yaw = float(input.get("sword_yaw", sword_yaw))
	sword_pitch = float(input.get("sword_pitch", sword_pitch))
	_apply_sword_pose()


func simulate_tick(delta: float) -> void:
	if not _simulated:
		return
	motor_state["grapple_active"] = grapple.active
	PlayerMotor.simulate(self, latest_input, delta, GameConfig.movement, motor_state)
	grapple.step(latest_input, delta)
	if global_position.length() > ArenaBuilder.DEATH_RADIUS:
		if grapple != null:
			grapple.force_release()
		global_position = ArenaBuilder.spawn_position(peer_id)
		linear_velocity = Vector3.ZERO
		Log.info("arena", "player left the death border", {"event": "death_border", "peer": peer_id})
	motor_state["grapple_active"] = grapple.active
	grounded = bool(motor_state.get("grounded", false))
	replicated_yaw = float(latest_input.get("yaw", replicated_yaw))
	replicated_pitch = float(latest_input.get("pitch", replicated_pitch))
	sword_yaw = float(latest_input.get("sword_yaw", sword_yaw))
	sword_pitch = float(latest_input.get("sword_pitch", sword_pitch))
	if visual != null:
		visual.rotation.y = replicated_yaw
	_apply_sword_pose()


func apply_snapshot(pos: Vector3, vel: Vector3, yaw: float, on_floor: bool, seq: int, grapple_active: bool = false, grapple_anchor: Vector3 = Vector3.ZERO, grapple_length: float = 0.0, pitch: float = 0.0, next_sword_yaw: float = 0.0, next_sword_pitch: float = 0.0, next_sword_held: bool = true) -> void:
	_target_position = pos
	_target_yaw = yaw
	replicated_yaw = yaw
	replicated_pitch = pitch
	sword_yaw = next_sword_yaw
	sword_pitch = next_sword_pitch
	sword_held = next_sword_held
	grounded = on_floor
	last_seq = seq
	linear_velocity = vel
	if not _has_snapshot:
		global_position = pos
		_has_snapshot = true
	if visual != null:
		visual.rotation.y = yaw
	_apply_sword_pose()
	if grapple != null:
		grapple.apply_remote_state(grapple_active, grapple_anchor, grapple_length)


func _apply_sword_pose() -> void:
	var pitch := replicated_pitch
	var yaw_offset := sword_yaw
	var pitch_offset := sword_pitch
	if camera_rig != null:
		pitch = camera_rig.pitch
		yaw_offset = camera_rig.sword_yaw
		pitch_offset = camera_rig.sword_pitch
	PlayerAvatar.apply_pose(right_arm, pitch, yaw_offset, pitch_offset)
	PlayerAvatar.set_saber_visible(right_arm, sword_held)
	if camera_rig != null:
		camera_rig.set_held_sword_visible(sword_held)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _simulated and grapple != null:
		grapple.constrain(state)


func _physics_process(delta: float) -> void:
	if _simulated:
		simulate_tick(delta)
	elif _has_snapshot:
		var weight := 1.0 - exp(-GameConfig.movement.snapshot_lerp * delta)
		global_position = global_position.lerp(_target_position, weight)
		if visual != null:
			visual.rotation.y = lerp_angle(visual.rotation.y, _target_yaw, weight)
		_apply_sword_pose()


func snapshot_dict() -> Dictionary:
	return {
		"id": peer_id,
		"pos": global_position,
		"vel": linear_velocity,
		"yaw": replicated_yaw,
		"pitch": replicated_pitch,
		"sword_yaw": sword_yaw,
		"sword_pitch": sword_pitch,
		"sword_held": sword_held,
		"grounded": grounded,
		"seq": last_seq,
		"grapple_active": grapple.active if grapple != null else false,
		"grapple_anchor": grapple.anchor if grapple != null else Vector3.ZERO,
		"grapple_length": grapple.rope_length if grapple != null else 0.0,
	}
