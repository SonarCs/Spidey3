class_name SwordField
extends Node3D
## Server-side thrown swords and loose objects.
## Right click throws the held sword and pulls nearby objects in.
## Right click again pulls back the last thrown object.
## A thrown blade stays lit for 10 seconds.

const LIT_SECONDS := 10.0
const THROW_SPEED := 28.0
const PULL_RADIUS := 14.0
const PULL_SPEED := 12.0
const RECALL_SPEED := 42.0
const RECALL_ACCEL := 160.0
const RECALL_MAX_SPEED := 180.0
const CATCH_DISTANCE := 1.8
const PROP_COUNT := 6

var session: Node
var simulated: bool = false
var props: Array[RigidBody3D] = []
var swords: Dictionary = {} # owner peer id -> RigidBody3D
var _sword_age: Dictionary = {}
var _recalling: Dictionary = {}
var _recall_speed: Dictionary = {}
var _last_thrown: Dictionary = {} # owner peer id -> Node3D
var _right_was_down: Dictionary = {}
var _pull_left: Dictionary = {}
var _next_sword_id: int = 1
var _sword_ids: Dictionary = {}
var _client_swords: Dictionary = {}

func setup(owner_session: Node, server_simulated: bool) -> void:
	session = owner_session
	simulated = server_simulated
	name = "SwordField"
	_spawn_props()


func server_step(delta: float, players: Dictionary) -> void:
	if not simulated:
		return
	_drop_missing_owners(players)
	for pid in players.keys():
		var player: ArenaPlayer = players[pid]
		if player == null:
			continue
		var down := bool(player.latest_input.get("sword_throw", false))
		var was_down := bool(_right_was_down.get(pid, false))
		_right_was_down[pid] = down
		if down and not was_down:
			_on_right_click(player)
		_step_pull(player, delta)
		_step_recall(player, delta)
		_step_sword_light(int(pid), delta)
		player.sword_held = not swords.has(pid)


func snapshot() -> Dictionary:
	var prop_states: Array = []
	for prop in props:
		if not is_instance_valid(prop):
			continue
		prop_states.append({
			"name": String(prop.name),
			"pos": prop.global_position,
			"rot": prop.rotation,
		})
	var sword_states: Array = []
	for pid in swords.keys():
		var sword: RigidBody3D = swords[pid]
		if not is_instance_valid(sword):
			continue
		sword_states.append({
			"id": int(_sword_ids.get(pid, 0)),
			"owner": int(pid),
			"pos": sword.global_position,
			"rot": sword.rotation,
			"lit": float(_sword_age.get(pid, 0.0)) < LIT_SECONDS,
		})
	return {"props": prop_states, "swords": sword_states}


func apply_snapshot(state: Dictionary) -> void:
	if simulated:
		return
	var prop_states: Variant = state.get("props", [])
	if prop_states is Array:
		for item in prop_states:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var prop := get_node_or_null(String(item.get("name", ""))) as RigidBody3D
			if prop == null:
				continue
			var pos_v: Variant = item.get("pos", prop.global_position)
			var rot_v: Variant = item.get("rot", prop.rotation)
			if pos_v is Vector3:
				prop.global_position = pos_v
			if rot_v is Vector3:
				prop.rotation = rot_v
	var seen: Dictionary = {}
	var sword_states: Variant = state.get("swords", [])
	if sword_states is Array:
		for item in sword_states:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var sword_id := int(item.get("id", 0))
			seen[sword_id] = true
			var visual: Node3D = _client_swords.get(sword_id)
			if visual == null:
				visual = _make_sword_visual(sword_id)
				_client_swords[sword_id] = visual
			var pos_v: Variant = item.get("pos", Vector3.ZERO)
			var rot_v: Variant = item.get("rot", Vector3.ZERO)
			if pos_v is Vector3:
				visual.global_position = pos_v
			if rot_v is Vector3:
				visual.rotation = rot_v
			_set_lit(visual, bool(item.get("lit", true)))
	for sword_id in _client_swords.keys():
		if seen.has(sword_id):
			continue
		var stale: Node3D = _client_swords[sword_id]
		if is_instance_valid(stale):
			stale.queue_free()
		_client_swords.erase(sword_id)


func _spawn_props() -> void:
	var spots: Array[Vector3] = [
		Vector3(-1.6, 0.0, 3.2),
		Vector3(1.8, 0.0, 3.4),
		Vector3(-4.4, 0.0, 5.6),
		Vector3(4.6, 0.0, 5.4),
		Vector3(0.2, 0.0, 1.4),
		Vector3(-2.4, 0.0, 7.2),
	]
	for i in PROP_COUNT:
		var spot := spots[i]
		var prop := RigidBody3D.new()
		prop.name = "LooseCrate%d" % i
		prop.mass = 12.0
		prop.collision_layer = 4
		prop.collision_mask = 1 | 2 | 4
		prop.continuous_cd = true
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.8, 0.8, 0.8)
		shape.shape = box
		prop.add_child(shape)
		var mesh_instance := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.8, 0.8, 0.8)
		mesh_instance.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.62, 0.46, 0.28)
		material.roughness = 1.0
		mesh_instance.material_override = material
		prop.add_child(mesh_instance)
		add_child(prop)
		prop.global_position = Vector3(spot.x, _surface_y(spot.x, spot.z) + 0.55, spot.z)
		prop.add_to_group("loose_object")
		if not simulated:
			prop.freeze = true
			prop.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		props.append(prop)


func _surface_y(x: float, z: float) -> float:
	var dx := x - ArenaBuilder.SPAWN_MOON_CENTER.x
	var dz := z - ArenaBuilder.SPAWN_MOON_CENTER.z
	var inside := ArenaBuilder.SPAWN_MOON_RADIUS * ArenaBuilder.SPAWN_MOON_RADIUS - dx * dx - dz * dz
	return ArenaBuilder.SPAWN_MOON_CENTER.y + sqrt(maxf(inside, 0.0))


func _on_right_click(player: ArenaPlayer) -> void:
	var pid := player.peer_id
	if player.sword_held or not swords.has(pid):
		_throw_sword(player)
		_pull_nearby(player)
	else:
		_begin_recall(player)


func _throw_sword(player: ArenaPlayer) -> void:
	var pid := player.peer_id
	if swords.has(pid):
		_free_sword(pid)
	var direction := _aim_direction(
		float(player.latest_input.get("yaw", player.replicated_yaw)),
		float(player.latest_input.get("pitch", player.replicated_pitch)),
		float(player.latest_input.get("sword_yaw", 0.0)),
		float(player.latest_input.get("sword_pitch", 0.0)),
	)
	var sword := RigidBody3D.new()
	sword.name = "ThrownSword_%d" % pid
	sword.mass = 4.0
	sword.collision_layer = 8
	sword.collision_mask = 1 | 2 | 4
	sword.continuous_cd = true
	sword.can_sleep = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.16, 1.9, 0.16)
	shape.shape = box
	sword.add_child(shape)
	_add_sword_mesh(sword)
	add_child(sword)
	sword.global_position = player.global_position + Vector3(0.0, 0.45, 0.0) + direction * 0.9
	sword.look_at(sword.global_position + direction, Vector3.UP)
	sword.linear_velocity = direction * THROW_SPEED + player.linear_velocity * 0.35
	sword.angular_velocity = Vector3(8.0, 2.0, 0.0)
	sword.add_collision_exception_with(player)
	sword.body_entered.connect(_on_sword_body_entered.bind(pid))
	sword.contact_monitor = true
	sword.max_contacts_reported = 4
	swords[pid] = sword
	_sword_age[pid] = 0.0
	_sword_ids[pid] = _next_sword_id
	_next_sword_id += 1
	_recalling[pid] = false
	_last_thrown[pid] = sword
	player.sword_held = false
	Log.info("sword", "sword thrown", {
		"event": "sword_thrown",
		"peer": pid,
		"pos": sword.global_position,
		"dir": direction,
	})


func _pull_nearby(player: ArenaPlayer) -> void:
	var pulled := 0
	var before: Array = []
	for prop in props:
		if not is_instance_valid(prop):
			continue
		var offset := player.global_position - prop.global_position
		var distance := offset.length()
		if distance < 0.2 or distance > PULL_RADIUS:
			continue
		before.append(prop.global_position)
		prop.sleeping = false
		prop.linear_velocity = offset.normalized() * PULL_SPEED + Vector3(0.0, 2.0, 0.0)
		pulled += 1
	_pull_left[player.peer_id] = 0.55
	Log.info("sword", "nearby objects pulled", {
		"event": "objects_pulled",
		"peer": player.peer_id,
		"count": pulled,
		"before": before,
	})


func _step_pull(player: ArenaPlayer, delta: float) -> void:
	var left := float(_pull_left.get(player.peer_id, 0.0))
	if left <= 0.0:
		return
	_pull_left[player.peer_id] = left - delta
	for prop in props:
		if not is_instance_valid(prop):
			continue
		var offset := player.global_position - prop.global_position
		var distance := offset.length()
		if distance < 0.8 or distance > PULL_RADIUS:
			continue
		prop.linear_velocity = prop.linear_velocity.lerp(offset.normalized() * PULL_SPEED, 0.35)


func _begin_recall(player: ArenaPlayer) -> void:
	var pid := player.peer_id
	_recalling[pid] = true
	_recall_speed[pid] = RECALL_SPEED
	var target: Node3D = _last_thrown.get(pid)
	Log.info("sword", "pulling last thrown object", {
		"event": "sword_recall",
		"peer": pid,
		"target": String(target.name) if target != null and is_instance_valid(target) else "",
	})


func _step_recall(player: ArenaPlayer, delta: float) -> void:
	var pid := player.peer_id
	if not bool(_recalling.get(pid, false)):
		return
	var target: Node3D = _last_thrown.get(pid)
	if target == null or not is_instance_valid(target):
		target = swords.get(pid)
	if target == null or not is_instance_valid(target):
		_recalling[pid] = false
		return
	var offset := player.global_position + Vector3(0.0, 0.4, 0.0) - target.global_position
	var distance := offset.length()
	if target is RigidBody3D:
		var body := target as RigidBody3D
		body.sleeping = false
		body.freeze = true
		body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		if distance > 0.05:
			var speed := float(_recall_speed.get(pid, RECALL_SPEED))
			speed = minf(speed + RECALL_ACCEL * delta, RECALL_MAX_SPEED)
			_recall_speed[pid] = speed
			body.global_position = body.global_position.move_toward(
				player.global_position + Vector3(0.0, 0.4, 0.0),
				speed * delta,
			)
			offset = player.global_position + Vector3(0.0, 0.4, 0.0) - body.global_position
			distance = offset.length()
	if distance <= CATCH_DISTANCE:
		if swords.has(pid) and target == swords[pid]:
			_free_sword(pid)
			player.sword_held = true
			_last_thrown.erase(pid)
			Log.info("sword", "sword caught", {
				"event": "sword_caught",
				"peer": pid,
				"recall_speed": float(_recall_speed.get(pid, RECALL_SPEED)),
			})
		elif swords.has(pid):
			if target is RigidBody3D:
				var landed := target as RigidBody3D
				landed.freeze = false
				landed.linear_velocity = Vector3.ZERO
			_last_thrown[pid] = swords[pid]
		_recalling[pid] = false
	# Keep the recall moving even if a frame lands exactly on the catch check.
	if delta < 0.0:
		return


func _step_sword_light(pid: int, delta: float) -> void:
	if not swords.has(pid):
		return
	var previous := float(_sword_age.get(pid, 0.0))
	var age := previous + delta
	_sword_age[pid] = age
	if previous < 0.35 and age >= 0.35:
		var flying: RigidBody3D = swords[pid]
		if is_instance_valid(flying):
			Log.info("sword", "thrown sword flight", {
				"event": "sword_flight",
				"peer": pid,
				"pos": flying.global_position,
				"vel": flying.linear_velocity,
				"lit": age < LIT_SECONDS,
			})
	if previous < LIT_SECONDS and age >= LIT_SECONDS:
		Log.info("sword", "thrown sword light ended", {"event": "sword_unlit", "peer": pid, "age": age})
	var sword: RigidBody3D = swords[pid]
	if is_instance_valid(sword):
		_set_lit(sword, age < LIT_SECONDS)


func _on_sword_body_entered(body: Node, pid: int) -> void:
	if body == null or not body.is_in_group("loose_object"):
		return
	_last_thrown[pid] = body
	if body is RigidBody3D:
		var prop := body as RigidBody3D
		var sword: RigidBody3D = swords.get(pid)
		if sword != null and is_instance_valid(sword):
			prop.linear_velocity += sword.linear_velocity * 0.45


func _drop_missing_owners(players: Dictionary) -> void:
	for pid in swords.keys():
		if players.has(pid):
			continue
		_free_sword(int(pid))


func _free_sword(pid: int) -> void:
	if swords.has(pid):
		var sword: RigidBody3D = swords[pid]
		if is_instance_valid(sword):
			sword.queue_free()
	swords.erase(pid)
	_sword_age.erase(pid)
	_sword_ids.erase(pid)
	_recalling[pid] = false


func _aim_direction(yaw: float, pitch: float, sword_yaw: float, sword_pitch: float) -> Vector3:
	var basis_yaw := Basis(Vector3.UP, yaw)
	var forward := -basis_yaw.z
	var right := basis_yaw.x
	var direction := forward.rotated(right, pitch).normalized()
	direction = direction.rotated(Vector3.UP, -sword_yaw)
	var swing_right := direction.cross(Vector3.UP)
	if swing_right.length() < 0.01:
		swing_right = right
	direction = direction.rotated(swing_right.normalized(), sword_pitch)
	if direction.length() < 0.01:
		return forward
	return direction.normalized()


func _make_sword_visual(sword_id: int) -> Node3D:
	var visual := Node3D.new()
	visual.name = "RemoteSword_%d" % sword_id
	_add_sword_mesh(visual)
	add_child(visual)
	return visual


func _add_sword_mesh(parent: Node3D) -> void:
	var hilt := MeshInstance3D.new()
	hilt.name = "Hilt"
	var hilt_mesh := BoxMesh.new()
	hilt_mesh.size = Vector3(0.06, 0.28, 0.06)
	hilt.mesh = hilt_mesh
	hilt.position = Vector3(0.0, -0.82, 0.0)
	var hilt_mat := StandardMaterial3D.new()
	hilt_mat.albedo_color = Color(0.16, 0.17, 0.2)
	hilt.material_override = hilt_mat
	parent.add_child(hilt)
	var blade := MeshInstance3D.new()
	blade.name = "Blade"
	var blade_mesh := CylinderMesh.new()
	blade_mesh.top_radius = 0.035
	blade_mesh.bottom_radius = 0.042
	blade_mesh.height = 1.7
	blade.mesh = blade_mesh
	blade.position = Vector3(0.0, 0.18, 0.0)
	var blade_mat := StandardMaterial3D.new()
	blade_mat.albedo_color = Color(0.72, 0.92, 1.0)
	blade_mat.emission_enabled = true
	blade_mat.emission = Color(0.4, 0.82, 1.0)
	blade_mat.emission_energy_multiplier = 4.5
	blade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blade.material_override = blade_mat
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(blade)
	var glow := MeshInstance3D.new()
	glow.name = "BladeGlow"
	var glow_mesh := CylinderMesh.new()
	glow_mesh.top_radius = 0.065
	glow_mesh.bottom_radius = 0.075
	glow_mesh.height = 1.76
	glow.mesh = glow_mesh
	glow.position = Vector3(0.0, 0.18, 0.0)
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(0.3, 0.7, 1.0, 0.35)
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(0.25, 0.65, 1.0)
	glow_mat.emission_energy_multiplier = 2.2
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.material_override = glow_mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glow)


func _set_lit(root: Node, lit: bool) -> void:
	var blade := root.get_node_or_null("Blade") as MeshInstance3D
	var glow := root.get_node_or_null("BladeGlow") as MeshInstance3D
	if blade != null:
		blade.visible = lit
	if glow != null:
		glow.visible = lit
