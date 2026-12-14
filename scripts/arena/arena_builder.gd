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
## Death sphere diameter is about half the previous map size.
const DEATH_RADIUS := 1000.0
const SPAWN_MOON_CENTER := Vector3(0.0, -20.0, 4.0)
const SPAWN_MOON_RADIUS := 21.0


static func build(parent: Node3D) -> Node3D:
	var arena := Node3D.new()
	arena.name = "Arena"
	parent.add_child(arena)

	_add_sphere(arena, "SpawnMoon", SPAWN_MOON_CENTER, SPAWN_MOON_RADIUS, Color(0.46, 0.47, 0.50))

	# Nearby anchors so a swing can start close to spawn.
	_add_box(arena, "PlatformA", Vector3(0.0, 6.5, -2.0), Vector3(7.0, 1.0, 5.0), Color(0.55, 0.56, 0.58))
	_add_box(arena, "PlatformB", Vector3(10.0, 8.0, 4.0), Vector3(5.0, 1.0, 5.0), Color(0.50, 0.52, 0.56))
	_add_box(arena, "PlatformC", Vector3(-11.0, 7.2, -3.0), Vector3(5.0, 1.0, 4.0), Color(0.58, 0.57, 0.54))
	_add_box(arena, "PlatformD", Vector3(2.0, 9.0, 12.0), Vector3(6.0, 1.0, 3.0), Color(0.48, 0.50, 0.53))

	var planets := _add_solar_system(arena)
	_add_death_border(arena)
	_add_light(arena)
	Log.info("arena", "greybox arena generated", {
		"platforms": 4,
		"planets": planets,
		"buildings": 0,
		"bridges": 0,
		"props": 0,
		"system_radius": SYSTEM_RADIUS,
		"death_radius": DEATH_RADIUS,
		"floor": SYSTEM_RADIUS * 2.0,
		"height": DEATH_RADIUS,
	})
	return arena


static func _add_solar_system(arena: Node3D) -> int:
	var planets: Array = [
		["Sun", Vector3(0.0, 40.0, -180.0), 70.0, Color(0.92, 0.72, 0.28)],
		["Mercury", Vector3(140.0, 30.0, -80.0), 18.0, Color(0.62, 0.58, 0.52)],
		["Venus", Vector3(-160.0, 50.0, -40.0), 26.0, Color(0.78, 0.62, 0.36)],
		["Earth", Vector3(220.0, 20.0, 80.0), 32.0, Color(0.28, 0.46, 0.72)],
		["Mars", Vector3(-240.0, 10.0, 120.0), 24.0, Color(0.72, 0.36, 0.24)],
		["Jupiter", Vector3(80.0, 60.0, 280.0), 62.0, Color(0.74, 0.58, 0.40)],
		["Saturn", Vector3(-80.0, 40.0, -320.0), 54.0, Color(0.80, 0.70, 0.46)],
		["Uranus", Vector3(340.0, 30.0, -160.0), 36.0, Color(0.46, 0.70, 0.74)],
		["Neptune", Vector3(-360.0, 20.0, 200.0), 34.0, Color(0.26, 0.38, 0.74)],
		["PlanetRange", Vector3(112.0, 22.0, 0.0), 18.0, Color(0.50, 0.54, 0.58)],
		["MoonEarth", Vector3(262.0, 28.0, 96.0), 8.0, Color(0.66, 0.66, 0.68)],
		["MoonJupiter", Vector3(150.0, 72.0, 300.0), 10.0, Color(0.70, 0.64, 0.56)],
		["MoonSaturn", Vector3(-20.0, 48.0, -300.0), 9.0, Color(0.74, 0.70, 0.60)],
	]
	for item in planets:
		_add_sphere(arena, String(item[0]), item[1], float(item[2]), item[3])
	_add_box(arena, "SaturnRing", Vector3(-80.0, 40.0, -320.0), Vector3(140.0, 1.2, 140.0), Color(0.76, 0.68, 0.48))
	return planets.size()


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
	var dx := spot.x - SPAWN_MOON_CENTER.x
	var dz := spot.z - SPAWN_MOON_CENTER.z
	var inside := SPAWN_MOON_RADIUS * SPAWN_MOON_RADIUS - dx * dx - dz * dz
	var surface := SPAWN_MOON_CENTER.y + sqrt(maxf(inside, 0.0))
	return Vector3(spot.x, surface + 1.05, spot.z)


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


static func _add_light(parent: Node3D) -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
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
	env.background_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.43, 0.46)
	env.ambient_light_energy = 0.55
	env_node.environment = env
	parent.add_child(env_node)
