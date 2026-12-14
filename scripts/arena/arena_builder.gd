class_name ArenaBuilder
extends RefCounted
## Builds the greybox arena in code. Both peers generate the same static world.
## No art assets: built-in meshes and flat colors only.

const ROOM_SCALE := 100.0
const FLOOR_SIZE := Vector3(40.0 * ROOM_SCALE, 1.0, 40.0 * ROOM_SCALE)
const WALL_HEIGHT := 8.0 * ROOM_SCALE
const WALL_THICKNESS := 1.0
const CEILING_UNDERSIDE := WALL_HEIGHT
## Quarter of the previous 4000-wide map is about 1000 across.
const SYSTEM_RADIUS := 500.0
const MAP_SCALE := 4.0
## Closer than the previous 1000 radius, and still outside the scaled station.
const DEATH_RADIUS := 900.0
const SPAWN_MOON_CENTER := Vector3(0.0, -20.0, 4.0)
const SPAWN_MOON_RADIUS := 21.0
const STATION_DECK_TOP := 2.2


static func build(parent: Node3D) -> Node3D:
	var arena := Node3D.new()
	arena.name = "Arena"
	parent.add_child(arena)

	_add_station_deck(arena)

	# Nearby anchors so a swing can start close to spawn.
	_add_box(arena, "PlatformA", Vector3(0.0, 6.5, -2.0) * MAP_SCALE, Vector3(7.0, 1.0, 5.0) * MAP_SCALE, Color(0.55, 0.56, 0.58))
	_add_box(arena, "PlatformB", Vector3(10.0, 8.0, 4.0) * MAP_SCALE, Vector3(5.0, 1.0, 5.0) * MAP_SCALE, Color(0.50, 0.52, 0.56))
	_add_box(arena, "PlatformC", Vector3(-11.0, 7.2, -3.0) * MAP_SCALE, Vector3(5.0, 1.0, 4.0) * MAP_SCALE, Color(0.58, 0.57, 0.54))
	_add_box(arena, "PlatformD", Vector3(2.0, 9.0, 12.0) * MAP_SCALE, Vector3(6.0, 1.0, 3.0) * MAP_SCALE, Color(0.48, 0.50, 0.53))

	var station := _add_space_station(arena)
	# Keep the long-range grapple target used by the range check.
	_add_sphere(arena, "PlanetRange", Vector3(112.0, 22.0, 0.0) * MAP_SCALE, 18.0 * MAP_SCALE, Color(0.32, 0.34, 0.38))
	_add_stars(arena)
	_add_death_border(arena)
	_add_light(arena)
	Log.info("arena", "greybox arena generated", {
		"platforms": 4,
		"planets": 1,
		"rings": station["rings"],
		"modules": station["modules"],
		"spokes": station["spokes"],
		"buildings": 0,
		"bridges": 0,
		"props": station["props"],
		"system_radius": SYSTEM_RADIUS,
		"death_radius": DEATH_RADIUS,
		"floor": SYSTEM_RADIUS * 2.0,
		"height": DEATH_RADIUS,
	})
	return arena


static func _add_station_deck(arena: Node3D) -> void:
	var hull := Color(0.24, 0.26, 0.30)
	_add_box(arena, "StationDeck", Vector3(0.0, 0.55 - 0.7, 3.0) * MAP_SCALE, Vector3(42.0, 1.4, 36.0) * MAP_SCALE, hull)
	_add_box(arena, "StationDeckHull", Vector3(0.0, 0.55 - 3.4, 3.0) * MAP_SCALE, Vector3(34.0, 4.0, 28.0) * MAP_SCALE, Color(0.16, 0.17, 0.20))
	_add_box(arena, "StationDeckRailL", Vector3(-20.2, 0.55 + 0.45, 3.0) * MAP_SCALE, Vector3(0.6, 0.9, 34.0) * MAP_SCALE, Color(0.42, 0.28, 0.18))
	_add_box(arena, "StationDeckRailR", Vector3(20.2, 0.55 + 0.45, 3.0) * MAP_SCALE, Vector3(0.6, 0.9, 34.0) * MAP_SCALE, Color(0.42, 0.28, 0.18))


static func _add_space_station(arena: Node3D) -> Dictionary:
	var hull := Color(0.22, 0.24, 0.28)
	var module := Color(0.32, 0.34, 0.38)
	var rust := Color(0.64, 0.26, 0.14)
	var spoke := Color(0.62, 0.64, 0.68)
	var counts := {"rings": 2, "modules": 0, "spokes": 0, "props": 0}
	counts["modules"] += _add_station_ring(
		arena, "StationRingA", Vector3(-8.0, 56.0, -118.0) * MAP_SCALE, Vector3(78.0, 8.0, -18.0), 70.0 * MAP_SCALE, hull, module, rust, spoke, 0
	)
	counts["modules"] += _add_station_ring(
		arena, "StationRingB", Vector3(16.0, 46.0, -86.0) * MAP_SCALE, Vector3(62.0, -22.0, 24.0), 62.0 * MAP_SCALE, hull, module, rust, spoke, 1
	)
	counts["spokes"] = 24
	var debris: Array[Vector3] = [
		Vector3(28.0, 10.0, -22.0) * MAP_SCALE,
		Vector3(34.0, 14.0, -28.0) * MAP_SCALE,
		Vector3(24.0, 8.0, -16.0) * MAP_SCALE,
		Vector3(-30.0, 12.0, -24.0) * MAP_SCALE,
		Vector3(-26.0, 9.0, -18.0) * MAP_SCALE,
	]
	for i in debris.size():
		_add_box(arena, "StationDebris%d" % i, debris[i], Vector3(2.6, 2.6, 2.6) * MAP_SCALE, module)
		counts["props"] += 1
	return counts


static func _add_station_ring(
	arena: Node3D,
	ring_name: String,
	origin: Vector3,
	tilt_degrees: Vector3,
	radius: float,
	hull: Color,
	module: Color,
	rust: Color,
	spoke: Color,
	rust_side: int,
) -> int:
	var ring := Node3D.new()
	ring.name = ring_name
	ring.position = origin
	ring.rotation_degrees = tilt_degrees
	arena.add_child(ring)
	var segments := 40
	var modules := 0
	for i in segments:
		var angle := TAU * float(i) / float(segments)
		var pos := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var segment := StaticBody3D.new()
		segment.name = "%sSeg%d" % [ring_name, i]
		segment.position = pos
		segment.rotation.y = -(angle + PI * 0.5)
		segment.collision_layer = 1
		segment.collision_mask = 0
		var length := radius * TAU / float(segments) * 1.22
		_attach_box(segment, Vector3(length, 7.2 * MAP_SCALE, 8.6 * MAP_SCALE), hull)
		ring.add_child(segment)
		var window := MeshInstance3D.new()
		window.name = "%sLight%d" % [ring_name, i]
		var light_mesh := BoxMesh.new()
		light_mesh.size = Vector3(length * 0.42, 0.35 * MAP_SCALE, 0.28 * MAP_SCALE)
		window.mesh = light_mesh
		window.position = pos - outward * 4.5 * MAP_SCALE + Vector3(0.0, 1.6 * MAP_SCALE, 0.0)
		window.rotation.y = -(angle + PI * 0.5)
		var light_mat := StandardMaterial3D.new()
		light_mat.albedo_color = Color(0.78, 0.88, 0.95)
		light_mat.emission_enabled = true
		light_mat.emission = Color(0.72, 0.86, 0.95)
		light_mat.emission_energy_multiplier = 1.6
		light_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		window.material_override = light_mat
		ring.add_child(window)
		var band := (i < 8 and rust_side == 0) or (i >= 28 and rust_side == 1) or (i >= 16 and i <= 20 and rust_side == 0)
		if i % 2 == 0 or band:
			var block := StaticBody3D.new()
			block.name = "%sMod%d" % [ring_name, i]
			var side := (5.6 if i % 4 == 0 else -5.4) * MAP_SCALE
			block.position = pos + outward * side + Vector3(0.0, (4.2 if i % 4 == 0 else -4.0) * MAP_SCALE, 0.0)
			block.rotation.y = -(angle + PI * 0.5)
			block.collision_layer = 1
			block.collision_mask = 0
			_attach_box(block, Vector3(6.2, 4.0, 4.6) * MAP_SCALE, rust if band else module)
			ring.add_child(block)
			modules += 1
		if i % 3 == 0:
			var stack := StaticBody3D.new()
			stack.name = "%sStack%d" % [ring_name, i]
			stack.position = pos + outward * 6.4 * MAP_SCALE + Vector3(0.0, 1.2 * MAP_SCALE, 0.0)
			stack.rotation.y = -(angle + PI * 0.5)
			stack.collision_layer = 1
			stack.collision_mask = 0
			_attach_box(stack, Vector3(4.4, 3.2, 3.4) * MAP_SCALE, rust if band else Color(0.26, 0.28, 0.32))
			ring.add_child(stack)
			modules += 1
	for i in 12:
		var angle := TAU * float(i) / 12.0
		var cable := StaticBody3D.new()
		cable.name = "%sSpoke%d" % [ring_name, i]
		cable.position = Vector3(cos(angle) * radius * 0.48, 0.0, sin(angle) * radius * 0.48)
		cable.rotation.y = -angle
		cable.collision_layer = 1
		cable.collision_mask = 0
		_attach_box(cable, Vector3(radius * 0.92, 0.22 * MAP_SCALE, 0.22 * MAP_SCALE), spoke)
		ring.add_child(cable)
	for i in 4:
		var angle := TAU * float(i) / 4.0 + 0.4
		var hub := StaticBody3D.new()
		hub.name = "%sHub%d" % [ring_name, i]
		hub.position = Vector3(cos(angle) * 8.0 * MAP_SCALE, 0.0, sin(angle) * 8.0 * MAP_SCALE)
		hub.rotation.y = -(angle + PI * 0.5)
		hub.collision_layer = 1
		hub.collision_mask = 0
		_attach_box(hub, Vector3(7.5, 2.4, 3.2) * MAP_SCALE, module)
		ring.add_child(hub)
		modules += 1
	return modules


static func _attach_box(body: StaticBody3D, size: Vector3, color: Color) -> void:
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


static func _add_death_border(arena: Node3D) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "DeathBorder"
	var mesh := SphereMesh.new()
	mesh.radius = DEATH_RADIUS
	mesh.height = DEATH_RADIUS * 2.0
	mesh.radial_segments = 32
	mesh.rings = 16
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.55, 0.08, 0.08, 0.08)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(mesh_instance)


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
	var spot := spots[slot % spots.size()]
	return Vector3(spot.x, STATION_DECK_TOP + 1.05, spot.z)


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


static func _add_sphere(parent: Node3D, node_name: String, pos: Vector3, radius: float, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	shape.shape = sphere
	body.add_child(shape)
	var mesh_instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	parent.add_child(body)


static func _add_stars(parent: Node3D) -> void:
	var stars := Node3D.new()
	stars.name = "Stars"
	parent.add_child(stars)
	for i in 48:
		var star := MeshInstance3D.new()
		star.name = "Star%d" % i
		var mesh := SphereMesh.new()
		mesh.radius = 4.4 if i % 5 == 0 else 2.4
		mesh.height = mesh.radius * 2.0
		star.mesh = mesh
		var yaw := float(i) * 2.399
		var pitch := -0.9 + float(i % 11) * 0.16
		var dist := 1680.0 + float(i % 7) * 72.0
		star.position = Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch)) * dist
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.86, 0.90, 0.96)
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		star.material_override = material
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stars.add_child(star)


static func _add_light(parent: Node3D) -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = false
	parent.add_child(sun)

	var fill := OmniLight3D.new()
	fill.name = "Fill"
	fill.position = Vector3(0.0, 12.0, 0.0) * MAP_SCALE
	fill.light_energy = 0.7
	fill.omni_range = 80.0 * MAP_SCALE
	parent.add_child(fill)

	var env_node := WorldEnvironment.new()
	env_node.name = "Environment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.43, 0.46)
	env.ambient_light_energy = 0.55
	env_node.environment = env
	parent.add_child(env_node)
