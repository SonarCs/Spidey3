class_name ArenaBuilder
extends RefCounted
## Builds the greybox arena in code. Both peers generate the same static world.
## No art assets: built-in meshes and flat colors only.

const ROOM_SCALE := 100.0
const FLOOR_SIZE := Vector3(40.0 * ROOM_SCALE, 1.0, 40.0 * ROOM_SCALE)
const WALL_HEIGHT := 8.0 * ROOM_SCALE
const WALL_THICKNESS := 1.0
const CEILING_UNDERSIDE := WALL_HEIGHT


static func build(parent: Node3D) -> Node3D:
	var arena := Node3D.new()
	arena.name = "Arena"
	parent.add_child(arena)

	_add_box(arena, "Floor", Vector3(0.0, -FLOOR_SIZE.y * 0.5, 0.0), FLOOR_SIZE, Color(0.42, 0.43, 0.45))
	_add_box(arena, "Ceiling", Vector3(0.0, WALL_HEIGHT + 0.5, 0.0), Vector3(FLOOR_SIZE.x, 1.0, FLOOR_SIZE.z), Color(0.32, 0.33, 0.36))

	var half := FLOOR_SIZE.x * 0.5
	var wall_y := WALL_HEIGHT * 0.5
	_add_box(arena, "WallNorth", Vector3(0.0, wall_y, -half), Vector3(FLOOR_SIZE.x + WALL_THICKNESS, WALL_HEIGHT, WALL_THICKNESS), Color(0.28, 0.30, 0.34))
	_add_box(arena, "WallSouth", Vector3(0.0, wall_y, half), Vector3(FLOOR_SIZE.x + WALL_THICKNESS, WALL_HEIGHT, WALL_THICKNESS), Color(0.28, 0.30, 0.34))
	_add_box(arena, "WallWest", Vector3(-half, wall_y, 0.0), Vector3(WALL_THICKNESS, WALL_HEIGHT, FLOOR_SIZE.z), Color(0.25, 0.27, 0.31))
	_add_box(arena, "WallEast", Vector3(half, wall_y, 0.0), Vector3(WALL_THICKNESS, WALL_HEIGHT, FLOOR_SIZE.z), Color(0.25, 0.27, 0.31))

	# Nearby anchors so a swing can start close to spawn.
	_add_box(arena, "PlatformA", Vector3(0.0, 6.5, -2.0), Vector3(7.0, 1.0, 5.0), Color(0.55, 0.56, 0.58))
	_add_box(arena, "PlatformB", Vector3(10.0, 8.0, 4.0), Vector3(5.0, 1.0, 5.0), Color(0.50, 0.52, 0.56))
	_add_box(arena, "PlatformC", Vector3(-11.0, 7.2, -3.0), Vector3(5.0, 1.0, 4.0), Color(0.58, 0.57, 0.54))
	_add_box(arena, "PlatformD", Vector3(2.0, 9.0, 12.0), Vector3(6.0, 1.0, 3.0), Color(0.48, 0.50, 0.53))

	var city := _add_city(arena)
	_add_light(arena)
	Log.info("arena", "greybox arena generated", {
		"platforms": 4,
		"buildings": city.get("buildings", 0),
		"bridges": city.get("bridges", 0),
		"props": city.get("props", 0),
		"floor": FLOOR_SIZE.x,
		"height": WALL_HEIGHT,
	})
	return arena


static func _add_city(arena: Node3D) -> Dictionary:
	var buildings := 0
	var bridges := 0
	var props := 0
	var half := FLOOR_SIZE.x * 0.5 - 70.0
	var ix := -16
	while ix <= 16:
		var iz := -16
		while iz <= 16:
			var x := float(ix) * 112.0
			var z := float(iz) * 112.0
			if absf(x) < half and absf(z) < half and not _city_reserved(x, z) and posmod(ix * 5 + iz * 3, 7) != 0:
				buildings += _add_building(arena, ix, iz, x, z)
				if ix < 16 and not _city_reserved(x + 112.0, z) and posmod((ix + 1) * 5 + iz * 3, 7) != 0:
					_add_bridge(arena, "BridgeX_%d_%d" % [ix, iz], Vector3(x + 56.0, 18.0 + float(posmod(ix + iz, 6)) * 8.0, z), Vector3(78.0, 1.6, 7.0))
					bridges += 1
				if iz < 16 and not _city_reserved(x, z + 112.0) and posmod(ix * 5 + (iz + 1) * 3, 7) != 0:
					_add_bridge(arena, "BridgeZ_%d_%d" % [ix, iz], Vector3(x, 22.0 + float(posmod(ix * 2 + iz, 5)) * 9.0, z + 56.0), Vector3(7.0, 1.6, 78.0))
					bridges += 1
				props += _add_street_props(arena, ix, iz, x, z)
			iz += 1
		ix += 1
	return {"buildings": buildings, "bridges": bridges, "props": props}


static func _city_reserved(x: float, z: float) -> bool:
	if absf(x) < 42.0 and absf(z) < 42.0:
		return true
	if x < -1860.0 and absf(z) < 22.0:
		return true
	return false


static func _add_building(arena: Node3D, ix: int, iz: int, x: float, z: float) -> int:
	var width := 26.0 + float(posmod(ix * 3 + iz, 16))
	var depth := 26.0 + float(posmod(ix + iz * 4, 18))
	var height := 32.0 + float(posmod(ix * 7 + iz * 5, 13)) * 12.0
	var shade := 0.34 + float(posmod(ix + iz * 2, 6)) * 0.035
	var color := Color(shade, shade + 0.015, shade + 0.03)
	var added := 0
	if posmod(ix + iz, 4) == 0:
		var gap := 10.0
		var side := maxf(6.0, (width - gap) * 0.5)
		_add_box(arena, "BuildingL_%d_%d" % [ix, iz], Vector3(x - (gap + side) * 0.5, height * 0.5, z), Vector3(side, height, depth), color)
		_add_box(arena, "BuildingR_%d_%d" % [ix, iz], Vector3(x + (gap + side) * 0.5, height * 0.5, z), Vector3(side, height, depth), color)
		_add_box(arena, "BuildingTop_%d_%d" % [ix, iz], Vector3(x, height - 3.0, z), Vector3(width, 6.0, depth), color.lightened(0.06))
		added += 3
	else:
		_add_box(arena, "Building_%d_%d" % [ix, iz], Vector3(x, height * 0.5, z), Vector3(width, height, depth), color)
		added += 1
	if posmod(ix * 2 + iz, 3) == 0:
		_add_box(arena, "Roof_%d_%d" % [ix, iz], Vector3(x, height + 3.5, z), Vector3(width * 0.45, 7.0, depth * 0.4), color.lightened(0.1))
		added += 1
	if posmod(ix + iz * 3, 5) == 0:
		_add_box(arena, "Antenna_%d_%d" % [ix, iz], Vector3(x + width * 0.2, height + 10.0, z), Vector3(1.2, 16.0, 1.2), Color(0.62, 0.58, 0.50))
		added += 1
	return added


static func _add_bridge(arena: Node3D, node_name: String, pos: Vector3, size: Vector3) -> void:
	_add_box(arena, node_name, pos, size, Color(0.46, 0.44, 0.40))
	_add_box(arena, node_name + "_Rail", pos + Vector3(0.0, 1.4, 0.0), Vector3(size.x, 0.5, 0.45) if size.x > size.z else Vector3(0.45, 0.5, size.z), Color(0.58, 0.52, 0.42))


static func _add_street_props(arena: Node3D, ix: int, iz: int, x: float, z: float) -> int:
	var added := 0
	var street := Vector3(x + 46.0, 0.0, z + 18.0)
	if _city_reserved(street.x, street.z):
		return 0
	if posmod(ix + iz, 2) == 0:
		_add_box(arena, "Crate_%d_%d" % [ix, iz], street + Vector3(0.0, 2.2, 0.0), Vector3(4.4, 4.4, 4.4), Color(0.50, 0.42, 0.32))
		_add_box(arena, "CrateTop_%d_%d" % [ix, iz], street + Vector3(0.6, 5.6, 0.4), Vector3(3.2, 2.4, 3.2), Color(0.56, 0.46, 0.34))
		added += 2
	if posmod(ix * 3 + iz, 4) == 0:
		_add_box(arena, "Pillar_%d_%d" % [ix, iz], Vector3(x - 40.0, 9.0, z + 36.0), Vector3(2.4, 18.0, 2.4), Color(0.48, 0.47, 0.44))
		added += 1
	if posmod(ix + iz * 2, 5) == 0:
		_add_box(arena, "Sign_%d_%d" % [ix, iz], Vector3(x + 38.0, 14.0, z - 34.0), Vector3(10.0, 6.0, 0.7), Color(0.72, 0.58, 0.28))
		_add_box(arena, "SignPost_%d_%d" % [ix, iz], Vector3(x + 38.0, 6.0, z - 34.0), Vector3(0.8, 12.0, 0.8), Color(0.40, 0.40, 0.42))
		added += 2
	if posmod(ix * 4 + iz, 6) == 0:
		_add_box(arena, "Block_%d_%d" % [ix, iz], Vector3(x - 36.0, 5.0, z - 38.0), Vector3(14.0, 10.0, 8.0), Color(0.42, 0.40, 0.38))
		added += 1
	return added


static func spawn_position(slot: int) -> Vector3:
	var spots: Array[Vector3] = [
		Vector3(-3.0, 1.05, 6.0),
		Vector3(3.0, 1.05, 6.0),
		Vector3(-3.0, 1.05, 2.0),
		Vector3(3.0, 1.05, 2.0),
		Vector3(0.0, 1.05, 8.0),
		Vector3(-6.0, 1.05, 4.0),
		Vector3(6.0, 1.05, 4.0),
		Vector3(0.0, 1.05, 4.0),
	]
	return spots[slot % spots.size()]


static func color_for_peer(peer_id: int) -> Color:
	var palette: Array[Color] = [
		Color(0.20, 0.46, 0.92),
		Color(0.92, 0.42, 0.16),
		Color(0.22, 0.74, 0.38),
		Color(0.86, 0.76, 0.22),
		Color(0.72, 0.32, 0.78),
		Color(0.20, 0.72, 0.76),
		Color(0.90, 0.32, 0.48),
		Color(0.62, 0.62, 0.66),
	]
	return palette[abs(peer_id) % palette.size()]


static func _add_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	parent.add_child(body)


static func _add_light(parent: Node3D) -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = false
	parent.add_child(sun)

	var fill := OmniLight3D.new()
	fill.name = "Fill"
	fill.position = Vector3(0.0, 12.0, 0.0)
	fill.light_energy = 0.55
	fill.omni_range = 80.0
	parent.add_child(fill)

	var env_node := WorldEnvironment.new()
	env_node.name = "Environment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.57, 0.62)
	env.ambient_light_energy = 0.7
	env_node.environment = env
	parent.add_child(env_node)
