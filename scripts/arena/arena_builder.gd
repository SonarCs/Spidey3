class_name ArenaBuilder
extends RefCounted
## Builds the greybox arena in code. Both peers generate the same static world.
## No art assets: built-in meshes and flat colors only.

const FLOOR_SIZE := Vector3(40.0, 1.0, 40.0)
const WALL_HEIGHT := 8.0
const WALL_THICKNESS := 1.0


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

	_add_box(arena, "PlatformA", Vector3(0.0, 1.4, -6.0), Vector3(6.0, 0.4, 3.0), Color(0.55, 0.56, 0.58))
	_add_box(arena, "PlatformB", Vector3(8.0, 2.4, 2.0), Vector3(4.0, 0.4, 4.0), Color(0.50, 0.52, 0.56))
	_add_box(arena, "PlatformC", Vector3(-8.0, 3.1, -2.0), Vector3(4.0, 0.4, 4.0), Color(0.58, 0.57, 0.54))
	_add_box(arena, "PlatformD", Vector3(0.0, 3.9, 8.0), Vector3(5.0, 0.4, 2.2), Color(0.48, 0.50, 0.53))
	_add_box(arena, "Step1", Vector3(6.0, 0.35, -8.5), Vector3(2.0, 0.7, 2.0), Color(0.46, 0.47, 0.50))
	_add_box(arena, "Step2", Vector3(6.0, 0.85, -6.6), Vector3(2.0, 0.7, 1.6), Color(0.50, 0.51, 0.54))
	_add_box(arena, "Step3", Vector3(4.2, 1.25, -6.0), Vector3(2.2, 0.4, 2.0), Color(0.53, 0.54, 0.57))

	_add_light(arena)
	Log.info("arena", "greybox arena generated", {"platforms": 4, "steps": 3})
	return arena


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
	fill.position = Vector3(0.0, 6.0, 0.0)
	fill.light_energy = 0.55
	fill.omni_range = 40.0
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
