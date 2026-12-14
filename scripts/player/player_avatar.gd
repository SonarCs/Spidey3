class_name PlayerAvatar
extends RefCounted
## Builds a primitive human holding a lightsaber on a player visual.
## Parts are display only. The capsule stays the physics body.


static func build(visual: Node3D, tint: Color) -> Dictionary:
	var skin := Color(0.86, 0.68, 0.54)
	var cloth := tint
	var pants := tint.darkened(0.28)

	var torso := _box(visual, "BodyMesh", Vector3(0.0, 0.16, 0.0), Vector3(0.46, 0.62, 0.28), cloth)
	_box(visual, "Hips", Vector3(0.0, -0.22, 0.0), Vector3(0.42, 0.18, 0.26), pants)
	_sphere(visual, "Head", Vector3(0.0, 0.64, 0.0), 0.18, skin)
	_box(visual, "LeftLeg", Vector3(-0.12, -0.58, 0.0), Vector3(0.16, 0.62, 0.16), pants)
	_box(visual, "RightLeg", Vector3(0.12, -0.58, 0.0), Vector3(0.16, 0.62, 0.16), pants)
	_box(visual, "LeftFoot", Vector3(-0.12, -0.90, -0.04), Vector3(0.16, 0.08, 0.26), pants.darkened(0.15))
	_box(visual, "RightFoot", Vector3(0.12, -0.90, -0.04), Vector3(0.16, 0.08, 0.26), pants.darkened(0.15))

	var left_arm := Node3D.new()
	left_arm.name = "LeftArm"
	left_arm.position = Vector3(-0.34, 0.36, 0.0)
	left_arm.rotation_degrees = Vector3(18.0, 8.0, 8.0)
	visual.add_child(left_arm)
	_box(left_arm, "Upper", Vector3(0.0, 0.0, -0.16), Vector3(0.13, 0.13, 0.34), cloth.darkened(0.08))
	_box(left_arm, "Forearm", Vector3(0.0, 0.0, -0.46), Vector3(0.11, 0.11, 0.30), skin)
	_box(left_arm, "Hand", Vector3(0.0, 0.0, -0.66), Vector3(0.12, 0.08, 0.14), skin)

	var right_arm := Node3D.new()
	right_arm.name = "RightArm"
	right_arm.position = Vector3(0.34, 0.36, 0.0)
	visual.add_child(right_arm)
	_box(right_arm, "Upper", Vector3(0.0, 0.0, -0.16), Vector3(0.13, 0.13, 0.34), cloth.darkened(0.08))
	_box(right_arm, "Forearm", Vector3(0.0, 0.0, -0.46), Vector3(0.11, 0.11, 0.30), skin)
	_box(right_arm, "Hand", Vector3(0.0, 0.0, -0.66), Vector3(0.12, 0.08, 0.14), skin)
	_lightsaber(right_arm)
	apply_pose(right_arm, 0.0, 0.0, 0.0)
	return {"torso": torso, "right_arm": right_arm}


static func set_saber_visible(right_arm: Node3D, held: bool) -> void:
	if right_arm == null:
		return
	var saber := right_arm.get_node_or_null("Lightsaber") as Node3D
	if saber != null:
		saber.visible = held


static func apply_pose(right_arm: Node3D, look_pitch: float, sword_yaw: float, sword_pitch: float) -> void:
	if right_arm == null:
		return
	# Positive look pitch looks up. The arm points along -Z, so the pitch sign is flipped.
	right_arm.rotation.x = -(look_pitch + sword_pitch)
	right_arm.rotation.y = -sword_yaw
	right_arm.rotation.z = 0.0


static func _lightsaber(arm: Node3D) -> void:
	var saber := Node3D.new()
	saber.name = "Lightsaber"
	saber.position = Vector3(0.0, 0.02, -0.72)
	saber.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	arm.add_child(saber)
	_box(saber, "Hilt", Vector3(0.0, 0.10, 0.0), Vector3(0.05, 0.22, 0.05), Color(0.16, 0.17, 0.2))
	_box(saber, "Guard", Vector3(0.0, 0.23, 0.0), Vector3(0.12, 0.035, 0.12), Color(0.62, 0.64, 0.68))
	var blade := MeshInstance3D.new()
	blade.name = "Blade"
	var blade_mesh := CylinderMesh.new()
	blade_mesh.top_radius = 0.035
	blade_mesh.bottom_radius = 0.042
	blade_mesh.height = 1.7
	blade.mesh = blade_mesh
	blade.position = Vector3(0.0, 1.10, 0.0)
	var blade_mat := StandardMaterial3D.new()
	blade_mat.albedo_color = Color(0.72, 0.92, 1.0)
	blade_mat.emission_enabled = true
	blade_mat.emission = Color(0.4, 0.82, 1.0)
	blade_mat.emission_energy_multiplier = 4.0
	blade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blade.material_override = blade_mat
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	saber.add_child(blade)
	var glow := MeshInstance3D.new()
	glow.name = "BladeGlow"
	var glow_mesh := CylinderMesh.new()
	glow_mesh.top_radius = 0.065
	glow_mesh.bottom_radius = 0.075
	glow_mesh.height = 1.76
	glow.mesh = glow_mesh
	glow.position = Vector3(0.0, 1.10, 0.0)
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(0.3, 0.7, 1.0, 0.35)
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(0.25, 0.65, 1.0)
	glow_mat.emission_energy_multiplier = 2.2
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.material_override = glow_mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	saber.add_child(glow)


static func _box(parent: Node3D, part_name: String, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.position = pos
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	part.material_override = material
	parent.add_child(part)
	return part


static func _sphere(parent: Node3D, part_name: String, pos: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	part.mesh = mesh
	part.position = pos
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	part.material_override = material
	parent.add_child(part)
	return part
