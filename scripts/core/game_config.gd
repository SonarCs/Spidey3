extends Node
## Loads the shared movement config resource used by simulation and cameras.

const MOVEMENT_PATH := "res://config/default_movement.tres"
const GRAPPLE_PATH := "res://config/default_grapple.tres"

var movement: MovementConfig
var grapple: GrappleConfig
var revision: int = 0
signal tuning_changed


func _ready() -> void:
	var loaded_movement := load(MOVEMENT_PATH) as MovementConfig
	if loaded_movement == null:
		push_error("GameConfig: failed to load %s" % MOVEMENT_PATH)
		movement = MovementConfig.new()
	else:
		movement = loaded_movement.duplicate(true) as MovementConfig
	var loaded_grapple := load(GRAPPLE_PATH) as GrappleConfig
	if loaded_grapple == null:
		push_error("GameConfig: failed to load %s" % GRAPPLE_PATH)
		grapple = GrappleConfig.new()
	else:
		grapple = loaded_grapple.duplicate(true) as GrappleConfig
	Log.info("config", "movement config loaded", {
		"path": MOVEMENT_PATH,
		"move_speed": movement.move_speed,
		"jump_speed": movement.jump_speed,
		"air_drag": movement.air_drag,
		"ground_overspeed_friction": movement.ground_overspeed_friction,
	})
	Log.info("config", "grapple config loaded", {
		"path": GRAPPLE_PATH,
		"max_range": grapple.max_range,
		"reel_speed": grapple.reel_speed,
		"swing_accel": grapple.swing_accel,
		"release_boost": grapple.release_boost,
	})


func tune_keys(group: String) -> PackedStringArray:
	var target := _target(group)
	var keys := PackedStringArray()
	if target == null:
		return keys
	for prop in target.get_property_list():
		if int(prop.get("type", TYPE_NIL)) != TYPE_FLOAT:
			continue
		var usage := int(prop.get("usage", 0))
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		keys.append(String(prop.get("name", "")))
	return keys


func get_tune(group: String, key: String) -> float:
	var target := _target(group)
	if target == null or not (key in tune_keys(group)):
		return 0.0
	return float(target.get(key))


func set_tune(group: String, key: String, value: float) -> bool:
	if not is_finite(value):
		return false
	if absf(value) > 10000.0:
		return false
	var target := _target(group)
	if target == null or not (key in tune_keys(group)):
		return false
	target.set(key, value)
	revision += 1
	tuning_changed.emit()
	return true


func export_tune() -> Dictionary:
	var data := {"movement": {}, "grapple": {}}
	for key in tune_keys("movement"):
		data["movement"][key] = get_tune("movement", key)
	for key in tune_keys("grapple"):
		data["grapple"][key] = get_tune("grapple", key)
	return data


func import_tune(data: Dictionary) -> void:
	for group in ["movement", "grapple"]:
		var block: Variant = data.get(group, {})
		if typeof(block) != TYPE_DICTIONARY:
			continue
		for key in block.keys():
			set_tune(group, String(key), float(block[key]))
	tuning_changed.emit()


func _target(group: String) -> Object:
	if group == "movement":
		return movement
	if group == "grapple":
		return grapple
	return null
