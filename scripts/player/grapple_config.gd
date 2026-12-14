class_name GrappleConfig
extends Resource
## Tunable grappling and swing values.
## Edit res://config/default_grapple.tres. Do not hardcode these in the player motor.

@export var max_range: float = 140.0
@export var min_length: float = 1.6
@export var reel_speed: float = 11.0
@export var pull_accel: float = 80.0
@export var swing_accel: float = 80.0
@export var release_boost: float = 1.2
@export var max_swing_speed: float = 30.0
@export var attach_cooldown: float = 0.12
@export var rope_radius: float = 0.045
@export var aim_origin_height: float = 0.55
@export var rope_slack: float = 0.02
@export var swing_pump_scale: float = 1.0
@export var attach_impulse: float = 8.0
@export var spring_stiffness: float = 140.0
@export var spring_damping: float = 12.0
@export var max_stretch: float = 0.35
@export var stretch_bounce: float = 0.04
