class_name GrappleController
extends Node
## Server-authoritative grapple, rope constraint, and swing.
##
## The server decides attach, swing, and release. Clients only display the
## replicated anchor. Release leaves linear_velocity intact, plus release_boost.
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
var _attach_speed: float = 0.0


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
	rope_length = maxf(grapple_config.min_length, origin.distance_to(anchor))
	active = true
	_attach_speed = body.linear_velocity.length()
	var to_anchor := anchor - body.global_position
	if to_anchor.length() > 0.001 and grapple_config.attach_impulse != 0.0:
		var toward := to_anchor.normalized()
		var closing := body.linear_velocity.dot(toward)
		# A fast pull away from the hook keeps its momentum and stretches the rope.
		# Motion already heading toward the hook still gets the attach tug.
		var impulse := grapple_config.attach_impulse
		if closing < 0.0:
			impulse *= 0.75
		body.linear_velocity += toward * impulse
	Log.info("grapple", "grapple attached", {
		"event": "grapple_attached",
		"peer": _peer_id(),
		"anchor": anchor,
		"length": rope_length,
		"speed": _attach_speed,
		"target": String(collider.name) if collider != null else "",
	})


func _swing(input: Dictionary, delta: float) -> void:
	rope_length = maxf(grapple_config.min_length, rope_length - grapple_config.reel_speed * delta)
	var vel := body.linear_velocity
	var to_anchor := anchor - body.global_position
	var dist := to_anchor.length()
	if dist < 0.001:
		return
	var toward := to_anchor / dist
	var stretch := dist - rope_length
	# Strong pull, with only a slight elastic give. Momentum stays mostly tangential.
	var pull := grapple_config.pull_accel
	if stretch > -grapple_config.rope_slack:
		pull += grapple_config.reel_speed
	vel += toward * pull * delta
	if stretch > 0.0:
		var radial_speed := vel.dot(toward)
		vel += toward * stretch * grapple_config.spring_stiffness * delta
		vel -= toward * radial_speed * grapple_config.spring_damping * delta
	if toward.y > 0.15 and vel.y < toward.y * grapple_config.attach_impulse:
		vel.y += toward.y * grapple_config.pull_accel * delta
	var move := Vector2(float(input.get("move_x", 0.0)), float(input.get("move_z", 0.0)))
	if move.length() > 1.0:
		move = move.normalized()
	if move.length() > 0.01:
		var yaw := float(input.get("yaw", 0.0))
		var pitch := float(input.get("pitch", 0.0))
		var basis_yaw := Basis(Vector3.UP, yaw)
		var forward := (-basis_yaw.z).rotated(basis_yaw.x, pitch).normalized()
		var wish := basis_yaw.x * move.x + forward * move.y
		var tangent := wish - toward * wish.dot(toward)
		if tangent.length() > 0.001:
			vel += tangent.normalized() * grapple_config.swing_accel * grapple_config.swing_pump_scale * delta * move.length()
	var offset := body.global_position - anchor
	var current := offset.length()
	if current > rope_length and current > 0.001:
		var away := offset / current
		var limit := rope_length + grapple_config.max_stretch
		if current > limit:
			body.global_position = anchor + away * limit
			var radial := vel.dot(away)
			if radial > 0.0:
				vel -= away * radial * (1.0 + grapple_config.stretch_bounce)
		else:
			# Slight give while the rope stretches. Outgoing speed is kept for a moment.
			var held := rope_length + (current - rope_length) * 0.78
			body.global_position = anchor + away * held
			var outward := vel.dot(away)
			if outward > 0.0:
				vel -= away * outward * 0.22
	if vel.length() > grapple_config.max_swing_speed:
		vel = vel.normalized() * grapple_config.max_swing_speed
	body.linear_velocity = vel


func _release() -> void:
	if not active:
		return
	var vel := body.linear_velocity
	var before := vel.length()
	if before > 0.05 and grapple_config.release_boost != 0.0:
		vel += vel.normalized() * grapple_config.release_boost
	body.linear_velocity = vel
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
	material.albedo_color = Color(0.96, 0.86, 0.28)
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
	var from := body.global_position + Vector3.UP * 0.2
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
