class_name PlayerMotor
extends RefCounted
## Server-side (and, later, client-prediction) movement step.
##
## simulate() applies horizontal control, friction, jumping, and momentum.
## It reads an input dictionary and writes velocity on the RigidBody3D.
## Client prediction can call the same function on a local body, then reconcile
## against snapshots that include last_seq. Do not put input sampling or RPCs here.
## Grapple forces stay in GrappleController. This motor only yields while a swing is active.
##
## Input dictionary keys:
##   seq: int
##   move_x: float  (strafe, -1..1)
##   move_z: float  (forward, -1..1)
##   jump: bool
##   yaw: float
##   pitch: float
##   grapple: bool
##   sword_yaw: float
##   sword_pitch: float
##   sword_throw: bool
##
## motor_state keys owned by the caller:
##   jump_held: bool
##   grapple_active: bool


static func simulate(body: RigidBody3D, input: Dictionary, delta: float, cfg: MovementConfig, motor_state: Dictionary) -> void:
	var move := Vector2(float(input.get("move_x", 0.0)), float(input.get("move_z", 0.0)))
	if move.length() > 1.0:
		move = move.normalized()
	var yaw := float(input.get("yaw", 0.0))
	var jump := bool(input.get("jump", false))
	var grounded := is_grounded(body, cfg)
	var swinging := bool(motor_state.get("grapple_active", false))
	var carrying := bool(motor_state.get("keep_release_velocity", false))
	if swinging or grounded:
		motor_state["keep_release_velocity"] = false
		carrying = false

	var basis_yaw := Basis(Vector3.UP, yaw)
	var forward := -basis_yaw.z
	var right := basis_yaw.x
	var wish := right * move.x + forward * move.y
	wish.y = 0.0
	if wish.length() > 1.0:
		wish = wish.normalized()

	var vel := body.linear_velocity
	var jump_held := bool(motor_state.get("jump_held", false))
	if jump and not jump_held and grounded:
		vel.y = cfg.jump_speed

	if grounded and not swinging:
		vel = _apply_horizontal(vel, wish, grounded, delta, cfg)
	else:
		vel = _apply_air(vel, wish, delta, cfg, carrying and wish.length() < 0.01)

	motor_state["jump_held"] = jump
	motor_state["grounded"] = grounded
	body.linear_velocity = vel


static func _apply_horizontal(vel: Vector3, wish: Vector3, _grounded: bool, delta: float, cfg: MovementConfig) -> Vector3:
	var horiz := Vector3(vel.x, 0.0, vel.z)
	var speed := horiz.length()
	if wish.length() < 0.01:
		var drop := cfg.ground_friction * delta
		if speed > 0.0:
			horiz *= maxf(0.0, speed - drop) / speed
	else:
		# Acceleration adds along the input. Moving the other way first cancels existing speed.
		horiz = _accelerate(horiz, wish, cfg.ground_accel, cfg.move_speed, delta)
		speed = horiz.length()
		if speed > cfg.move_speed + 0.05:
			var drop := cfg.ground_overspeed_friction * delta
			horiz *= maxf(0.0, speed - drop) / speed
	vel.x = horiz.x
	vel.z = horiz.z
	return vel


static func _apply_air(vel: Vector3, wish: Vector3, delta: float, cfg: MovementConfig, hold_speed: bool) -> Vector3:
	var horiz := Vector3(vel.x, 0.0, vel.z)
	if wish.length() > 0.01:
		horiz = _accelerate(horiz, wish, cfg.air_accel, cfg.air_speed_cap, delta)
	elif not hold_speed:
		horiz *= maxf(0.0, 1.0 - cfg.air_drag * delta)
	vel.x = horiz.x
	vel.z = horiz.z
	return vel


static func _accelerate(horiz: Vector3, wish: Vector3, accel: float, cap: float, delta: float) -> Vector3:
	var dir := wish.normalized()
	var before := horiz.dot(dir)
	horiz += dir * accel * wish.length() * delta
	var after := horiz.dot(dir)
	var limit := maxf(cap, before)
	if after > limit:
		horiz -= dir * (after - limit)
	return horiz


static func is_grounded(body: RigidBody3D, cfg: MovementConfig) -> bool:
	if body.get_world_3d() == null:
		return false
	var space := body.get_world_3d().direct_space_state
	if space == null:
		return false
	var from := body.global_position
	var reach := cfg.capsule_height * 0.5 + cfg.ground_ray_extra
	var to := from + Vector3.DOWN * reach
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [body.get_rid()]
	query.collision_mask = 1
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return false
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	return normal.y > 0.45


static func make_input(seq: int, move_x: float, move_z: float, jump: bool, yaw: float, pitch: float, grapple: bool = false, sword_yaw: float = 0.0, sword_pitch: float = 0.0, sword_throw: bool = false) -> Dictionary:
	return {
		"seq": seq,
		"move_x": move_x,
		"move_z": move_z,
		"jump": jump,
		"yaw": yaw,
		"pitch": pitch,
		"grapple": grapple,
		"sword_yaw": sword_yaw,
		"sword_pitch": sword_pitch,
		"sword_throw": sword_throw,
	}
