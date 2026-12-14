class_name PlayerInputSampler
extends RefCounted
## Local input sampling. Produces the input dictionary sent to the server.
## Keyboard and auto-move both go through this so tests exercise the same packet.

var seq: int = 0
var yaw: float = 0.0
var pitch: float = 0.0
var auto_move: bool = false
var peer_id: int = 1
var sword_yaw: float = 0.0
var sword_pitch: float = 0.0


func sample() -> Dictionary:
	seq += 1
	var move_x := 0.0
	var move_z := 0.0
	var jump := false
	var grapple := false
	var sword_throw := false
	if auto_move:
		# Walk forward in local look space so a session shows displacement.
		move_z = 1.0
		# Slight strafe so the two peers do not share one line forever.
		move_x = 0.15 if peer_id % 2 == 0 else -0.15
	else:
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			move_z += 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			move_z -= 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			move_x += 1.0
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			move_x -= 1.0
		jump = Input.is_physical_key_pressed(KEY_SPACE)
		grapple = Input.is_physical_key_pressed(KEY_F)
		sword_throw = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	return PlayerMotor.make_input(seq, move_x, move_z, jump, yaw, pitch, grapple, sword_yaw, sword_pitch, sword_throw)
