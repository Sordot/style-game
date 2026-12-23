class_name MovementConfig
extends Resource

@export_group("Horizontal")
@export var max_run_speed: float = 155.0
@export var ground_accel: float = 1400.0
@export var ground_decel: float = 1600.0
@export var air_accel: float = 1000.0
@export var air_decel: float = 600.0
@export var turn_accel_multiplier: float = 1.5

@export_group("Jump & Gravity")
@export var jump_velocity: float = -310.0
@export var jump_cut_multiplier: float = 0.45
@export var gravity_rise: float = 980.0
@export var gravity_fall: float = 1350.0
@export var apex_gravity_multiplier: float = 0.55
@export var apex_velocity_threshold: float = 35.0
@export var max_fall_speed: float = 380.0
@export var coyote_ticks: int = 6
@export var jump_buffer_ticks: int = 7
@export var corner_correction_px: int = 4

@export_group("Wall Movement")
@export var wall_slide_max_speed: float = 65.0
@export var wall_jump_velocity: Vector2 = Vector2(185.0, -295.0)
@export var wall_jump_lock_ticks: int = 7
@export var wall_coyote_ticks: int = 6

@export_group("Dash")
@export var dash_speed: float = 340.0
@export var dash_duration_ticks: int = 8
@export var dash_cooldown_ticks: int = 7
@export var dash_end_velocity_factor: float = 0.55
@export var dash_hitstop_ticks: int = 2
@export var allow_8_way_dash: bool = true
@export var dash_corner_correction_px: int = 4


func reset_to_defaults() -> void:
	max_run_speed = 155.0
	ground_accel = 1400.0
	ground_decel = 1600.0
	air_accel = 1000.0
	air_decel = 600.0
	turn_accel_multiplier = 1.5

	jump_velocity = -310.0
	jump_cut_multiplier = 0.45
	gravity_rise = 980.0
	gravity_fall = 1350.0
	apex_gravity_multiplier = 0.55
	apex_velocity_threshold = 35.0
	max_fall_speed = 380.0
	coyote_ticks = 6
	jump_buffer_ticks = 7
	corner_correction_px = 4

	wall_slide_max_speed = 65.0
	wall_jump_velocity = Vector2(185.0, -295.0)
	wall_jump_lock_ticks = 7
	wall_coyote_ticks = 6

	dash_speed = 340.0
	dash_duration_ticks = 8
	dash_cooldown_ticks = 7
	dash_end_velocity_factor = 0.55
	dash_hitstop_ticks = 2
	allow_8_way_dash = true
	dash_corner_correction_px = 4
