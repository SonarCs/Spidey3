class_name MovementConfig
extends Resource
## Tunable movement and camera values.
## Edit res://config/default_movement.tres. Do not scatter these numbers in player scripts.

@export var move_speed: float = 7.0
@export var ground_accel: float = 42.0
@export var air_accel: float = 32.0
@export var ground_friction: float = 36.0
@export var jump_speed: float = 6.8
@export var mass: float = 80.0
@export var capsule_radius: float = 0.4
@export var capsule_height: float = 1.8
@export var ground_ray_extra: float = 0.18
@export var mouse_sensitivity: float = 0.0024
@export var pitch_limit: float = 1.2
@export var third_person_distance: float = 4.2
@export var third_person_height: float = 0.55
@export var first_person_eye_height: float = 0.62
@export var snapshot_lerp: float = 16.0
@export var gravity_scale: float = 1.0
@export var air_drag: float = 0.12
@export var ground_overspeed_friction: float = 5.5
@export var air_speed_cap: float = 666.0
@export var ground_steer: float = 8.0
@export var air_steer: float = 9.0
