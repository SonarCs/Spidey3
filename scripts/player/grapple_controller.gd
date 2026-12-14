class_name GrappleController
extends Node
## Server-authoritative web swing.
##
## A web attaches to aimed geometry and stays taut. The player swings as a
## pendulum: tangential speed is kept, the web removes outward motion, and
## gravity carries the arc. Release keeps that velocity, plus release_boost.
## Clients only display the replicated anchor.
## Tunables live on GrappleConfig, loaded from res://config/default_grapple.tres.

var body: RigidBody3D
var config: MovementConfig
var grapple_config: GrappleConfig
var active: bool = false
var anchor: Vector3 = Vector3.ZERO
var rope_length: float = 0.0

var _held: bool = false
var _cooldown: float = 0.0
var _rope: MeshInstance3D


func setup(owner_body: RigidBody3D, movement: MovementConfig) -> void:
	body = owner_body
	config = movement
	grapple_config = GameConfig.grapple
	if grapple_config == null:
		grapple_config = GrappleConfig.new()
	name = "GrappleController"
	_build_rope()


func step(input: Dictionary, delta: float) -> void:
	if body == null:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	var want := bool(input.get("grapple", false))
	if want and not _held and not active and _cooldown <= 0.0:
		_try_attach(input)
	elif not want and active:
		_release()
	_held = want
	if active:
		_swing(input, delta)
	_update_rope()


func constrain(state: PhysicsDirectBodyState3D) -> void:
	if not active or state == null or grapple_config == null:
		return
	var pos := state.transform.origin
	var offset := pos - anchor
	var dist := offset.length()
	if dist < 0.001:
		return
	var away := offset / dist
	var vel := state.linear_velocity
	if dist > rope_length:
		var xf := state.transform
		xf.origin = anchor + away * rope_length
		state.transform = xf
		var radial := vel.dot(away)
		if radial > 0.0:
			vel -= away * radial
		state.linear_velocity = vel
	elif dist >= rope_length - grapple_config.rope_slack:
		var radial := vel.dot(away)
		if radial > 0.0:
			state.linear_velocity = vel - away * radial


func apply_remote_state(is_active: bool, remote_anchor: Vector3, length: float) -> void:
	var changed := active != is_active
	active = is_active
	anchor = remote_anchor
	rope_length = length
	if changed:
		Log.info("grapple", "remote grapple state", {
			"event": "grapple_remote",
			"active": active,
			"anchor": anchor,
			"length": rope_length,
			"peer": body.peer_id if body != null and "peer_id" in body else 0,
		})
	_update_rope()


func state_dict() -> Dictionary:
	return {
		"active": active,
		"anchor": anchor,
		"length": rope_length,
	}


func _try_attach(input: Dictionary) -> void:
	var yaw := float(input.get("yaw", 0.0))
	var pitch := float(input.get("pitch", 0.0))
	var origin := body.global_position + Vector3.UP * grapple_config.aim_origin_height
	var direction := aim_direction(yaw, pitch)
	var space := body.get_world_3d().direct_space_state
	if space == null:
		return
	var reach := maxf(grapple_config.max_range, 1.0)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * reach)
	query.exclude = [body.get_rid()]
	query.collision_mask = 1
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		Log.info("grapple", "grapple miss", {"event": "grapple_miss", "peer": _peer_id()})
		_cooldown = grapple_config.attach_cooldown
		return
	var collider: Object = hit.get("collider")
	if collider != null and String(collider.name) == "Floor":
		Log.info("grapple", "grapple miss", {"event": "grapple_miss", "peer": _peer_id(), "reason": "floor"})
		_cooldown = grapple_config.attach_cooldown
		return
	anchor = hit.get("position", origin)
	rope_length = maxf(grapple_config.min_length, body.global_position.distance_to(anchor))
	active = true
	var vel := body.linear_velocity
	# Keep travel speed. A short hop only lifts the player off the floor so the arc can start.
	if config != null and PlayerMotor.is_grounded(body, config) and vel.y < grapple_config.attach_impulse:
		vel.y = grapple_config.attach_impulse
	body.linear_velocity = vel
	Log.info("grapple", "grapple attached", {
		"event": "grapple_attached",
		"peer": _peer_id(),
		"anchor": anchor,
		"length": rope_length,
		"speed": vel.length(),
		"target": String(collider.name) if collider != null else "",
	})


func _swing(input: Dictionary, delta: float) -> void:
	var previous_length := rope_length
	rope_length = maxf(grapple_config.min_length, rope_length - grapple_config.reel_speed * delta)
	var reeled := previous_length - rope_length
	var vel := body.linear_velocity
	var to_anchor := anchor - body.global_position
	var dist := to_anchor.length()
	if dist < 0.001:
		return
	var toward := to_anchor / dist
	var away := -toward
	var taut := dist >= rope_length - grapple_config.rope_slack

	# Extra gravity makes a fast arc snap through the bottom. A diagonal pull
	# stays on the line to the attach point instead of sagging toward the base.
	if vel.length() > 14.0:
		vel.y -= grapple_config.pull_accel * delta

	# Pull along the web in 3D, so a diagonal shot travels diagonally to the hit.
	var toward_speed := vel.dot(toward)
	var pull := grapple_config.reel_speed * 2.4
	if toward_speed < pull:
		vel += toward * (pull - maxf(toward_speed, 0.0)) * clampf(delta * 8.0, 0.0, 1.0)
	if taut and reeled > 0.0 and rope_length > grapple_config.min_length and toward_speed < grapple_config.reel_speed:
		vel += toward * (grapple_config.reel_speed - toward_speed)
	if toward.y > 0.08 and vel.y < toward.y * pull:
		vel.y = lerpf(vel.y, toward.y * pull, clampf(delta * 10.0, 0.0, 1.0))

	var move := Vector2(float(input.get("move_x", 0.0)), float(input.get("move_z", 0.0)))
	if move.length() > 1.0:
		move = move.normalized()
	var yaw := float(input.get("yaw", 0.0))
	var basis_yaw := Basis(Vector3.UP, yaw)
	var forward := -basis_yaw.z
	var right := basis_yaw.x
	if move.length() > 0.01:
		var wish := right * move.x + forward * move.y
		wish.y = 0.0
		var tangent := wish - away * wish.dot(away)
		if tangent.length() > 0.001:
			vel += tangent.normalized() * grapple_config.swing_accel * grapple_config.swing_pump_scale * delta * move.length()
	if move.y > 0.05:
		var arc := vel - away * vel.dot(away)
		if arc.length() > 0.35:
			vel += arc.normalized() * grapple_config.swing_accel * 0.65 * delta * move.y

	if taut:
		var radial := vel.dot(away)
		if radial > 0.0:
			vel -= away * radial
	if vel.length() > grapple_config.max_swing_speed:
		vel = vel.normalized() * grapple_config.max_swing_speed
	body.linear_velocity = vel


func force_release() -> void:
	if active:
		_release()


func _release() -> void:
	if not active:
		return
	var vel := body.linear_velocity
	var to_anchor := anchor - body.global_position
	var dist := to_anchor.length()
	# Reel pulls along the web while it is held. That inward pull is not swing
	# momentum, so release keeps the tangent the player was swinging along.
	if dist > 0.001 and dist >= rope_length - grapple_config.rope_slack:
		var toward := to_anchor / dist
		var inward := vel.dot(toward)
		if inward > 0.0:
			vel -= toward * inward
	var before := vel.length()
	body.linear_velocity = vel
	if body != null and "motor_state" in body:
		body.motor_state["keep_release_velocity"] = true
	active = false
	_cooldown = grapple_config.attach_cooldown
	Log.info("grapple", "grapple released", {
		"event": "grapple_released",
		"peer": _peer_id(),
		"speed_before": before,
		"speed_after": vel.length(),
		"vel": vel,
	})
	_update_rope()


func aim_direction(yaw: float, pitch: float) -> Vector3:
	var basis_yaw := Basis(Vector3.UP, yaw)
	var forward := -basis_yaw.z
	var right := basis_yaw.x
	return forward.rotated(right, pitch).normalized()


func _build_rope() -> void:
	_rope = MeshInstance3D.new()
	_rope.name = "GrappleRope"
	_rope.top_level = true
	var mesh := CylinderMesh.new()
	mesh.top_radius = grapple_config.rope_radius
	mesh.bottom_radius = grapple_config.rope_radius
	mesh.height = 1.0
	_rope.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.93, 0.94, 0.96)
	material.roughness = 1.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rope.material_override = material
	_rope.visible = false
	add_child(_rope)


func _update_rope() -> void:
	if _rope == null or body == null:
		return
	if not active:
		_rope.visible = false
		return
	var from := body.global_position + Vector3.UP * 0.35
	var to := anchor
	var delta := to - from
	var length := delta.length()
	if length < 0.05:
		_rope.visible = false
		return
	var y := delta / length
	var x := y.cross(Vector3.UP)
	if x.length() < 0.05:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	_rope.global_transform = Transform3D(Basis(x, y, z), (from + to) * 0.5)
	_rope.scale = Vector3(1.0, length, 1.0)
	_rope.visible = true


func _process(_delta: float) -> void:
	_update_rope()


func _peer_id() -> int:
	if body != null and "peer_id" in body:
		return int(body.peer_id)
	return 0
