class_name InputFrame
extends RefCounted

var move_dir: Vector2i = Vector2i.ZERO
var jump_held: bool = false
var jump_just_pressed: bool = false
var jump_just_released: bool = false
var dash_just_pressed: bool = false


static func from_live_input() -> InputFrame:
	var frame := InputFrame.new()
	var x := int(Input.is_action_pressed("move_right")) - int(Input.is_action_pressed("move_left"))
	var y := int(Input.is_action_pressed("move_down")) - int(Input.is_action_pressed("move_up"))
	frame.move_dir = Vector2i(clampi(x, -1, 1), clampi(y, -1, 1))
	frame.jump_held = Input.is_action_pressed("jump")
	frame.jump_just_pressed = Input.is_action_just_pressed("jump")
	frame.jump_just_released = Input.is_action_just_released("jump")
	frame.dash_just_pressed = Input.is_action_just_pressed("dash")
	return frame


static func create(
	p_move_dir: Vector2i = Vector2i.ZERO,
	p_jump_held: bool = false,
	p_jump_just_pressed: bool = false,
	p_jump_just_released: bool = false,
	p_dash_just_pressed: bool = false
) -> InputFrame:
	var frame := InputFrame.new()
	frame.move_dir = Vector2i(clampi(p_move_dir.x, -1, 1), clampi(p_move_dir.y, -1, 1))
	frame.jump_held = p_jump_held
	frame.jump_just_pressed = p_jump_just_pressed
	frame.jump_just_released = p_jump_just_released
	frame.dash_just_pressed = p_dash_just_pressed
	return frame
