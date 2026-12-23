class_name PlayerController
extends CharacterBody2D

signal jump_performed()
signal dashed(direction: Vector2)
signal wall_jumped(wall_normal: Vector2)
signal landed(floor_touch_count: int)

enum State {
	GROUND,
	AIR,
	WALL_SLIDE,
	DASH,
}

const DEFAULT_CONFIG_PATH := "res://src/player/default_movement.tres"
const HITBOX_WIDTH := 14.0
const HITBOX_HEIGHT := 24.0
const ONE_WAY_DROP_TICKS := 8

@export var config: MovementConfig = preload("res://src/player/default_movement.tres")
@export var use_live_input: bool = true

var state: State = State.GROUND
var dashes_used: int = 0
var wall_jumps_used: int = 0
var floor_touches: int = 0
var dash_available: bool = true
var facing: int = 1

var _coyote_ticks_left: int = 0
var _jump_buffer_ticks_left: int = 0
var _wall_jump_lock_ticks_left: int = 0
var _wall_coyote_ticks_left: int = 0
var _last_wall_normal_x: int = 0
var _dash_ticks_left: int = 0
var _dash_cooldown_ticks_left: int = 0
var _dash_hitstop_ticks_left: int = 0
var _dash_dir: Vector2 = Vector2.RIGHT
var _dash_elapsed_ticks: int = 0
var _dash_afterimages_spawned: int = 0
var _drop_through_ticks_left: int = 0
var _was_on_floor: bool = false
var _first_tick: bool = true
var _run_anim_ticks: int = 0

var _visual_scale: Vector2 = Vector2.ONE
var _afterimage_list: Array[Dictionary] = []

var _wall_probe_shape: RectangleShape2D
var _floor_probe_shape: RectangleShape2D
var _shape_query: PhysicsShapeQueryParameters2D

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var visual: Node2D = $Visual
@onready var afterimages: Node2D = $Afterimages


func _ready() -> void:
	if config == null:
		var loaded := ResourceLoader.load(DEFAULT_CONFIG_PATH)
		config = loaded as MovementConfig if loaded is MovementConfig else MovementConfig.new()

	_wall_probe_shape = RectangleShape2D.new()
	_wall_probe_shape.size = Vector2(HITBOX_WIDTH, HITBOX_HEIGHT - 4.0)

	_floor_probe_shape = RectangleShape2D.new()
	_floor_probe_shape.size = Vector2(HITBOX_WIDTH - 2.0, 2.0)

	_shape_query = PhysicsShapeQueryParameters2D.new()
	_shape_query.exclude = [get_rid()]

	if visual != null and not visual.draw.is_connected(_on_visual_draw):
		visual.draw.connect(_on_visual_draw)

	if afterimages != null:
		afterimages.top_level = true
		afterimages.global_position = Vector2.ZERO
		if not afterimages.draw.is_connected(_on_afterimages_draw):
			afterimages.draw.connect(_on_afterimages_draw)

	force_update_transform()
	_was_on_floor = is_inside_tree() and test_move(global_transform, Vector2(0.0, 1.0))
	if _was_on_floor:
		state = State.GROUND
		_coyote_ticks_left = config.coyote_ticks
	else:
		state = State.AIR

	_queue_redraw_visuals()


func _physics_process(delta: float) -> void:
	if not use_live_input:
		return
	var frame := InputFrame.from_live_input()
	step_physics(frame, delta)


func get_state_name() -> String:
	match state:
		State.GROUND:
			return "GROUND"
		State.AIR:
			return "AIR"
		State.WALL_SLIDE:
			return "WALL_SLIDE"
		State.DASH:
			return "DASH"
	return "UNKNOWN"


func can_dash() -> bool:
	return dash_available and _dash_cooldown_ticks_left == 0 and state != State.DASH


func reset_to(spawn_pos: Vector2) -> void:
	global_position = spawn_pos
	velocity = Vector2.ZERO
	facing = 1
	dash_available = true
	dashes_used = 0
	wall_jumps_used = 0
	floor_touches = 0

	_coyote_ticks_left = 0
	_jump_buffer_ticks_left = 0
	_wall_jump_lock_ticks_left = 0
	_wall_coyote_ticks_left = 0
	_last_wall_normal_x = 0
	_dash_ticks_left = 0
	_dash_cooldown_ticks_left = 0
	_dash_hitstop_ticks_left = 0
	_dash_dir = Vector2.RIGHT
	_dash_elapsed_ticks = 0
	_dash_afterimages_spawned = 0
	_drop_through_ticks_left = 0
	_first_tick = false
	_run_anim_ticks = 0

	set_collision_mask_value(2, true)
	_afterimage_list.clear()
	_visual_scale = Vector2.ONE
	if visual != null:
		visual.scale = Vector2.ONE

	force_update_transform()
	_was_on_floor = is_inside_tree() and test_move(global_transform, Vector2(0.0, 1.0))
	if _was_on_floor:
		state = State.GROUND
		_coyote_ticks_left = config.coyote_ticks
	else:
		state = State.AIR

	_queue_redraw_visuals()


func step_physics(frame: InputFrame, delta: float) -> void:
	if config == null:
		config = MovementConfig.new()
	if frame == null:
		frame = InputFrame.new()

	_tick_afterimages()
	_tick_visual_squash()

	# Re-enable one-way platform collision once drop-through window ends
	if _drop_through_ticks_left > 0:
		_drop_through_ticks_left -= 1
		if _drop_through_ticks_left == 0:
			set_collision_mask_value(2, true)

	# Buffer jump inputs even during dash hitstop so taps are never dropped
	if frame.jump_just_pressed:
		_jump_buffer_ticks_left = config.jump_buffer_ticks

	# Freeze-frame ticks at dash start
	if _dash_hitstop_ticks_left > 0:
		_dash_hitstop_ticks_left -= 1
		_queue_redraw_visuals()
		return

	if state != State.DASH and _dash_cooldown_ticks_left > 0:
		_dash_cooldown_ticks_left -= 1

	# Detect adjacent WorldSolid (Layer 1) wall when airborne
	var wall_normal_x := 0
	if not _was_on_floor:
		wall_normal_x = _get_solid_wall_normal_x(frame.move_dir.x)
		if wall_normal_x != 0:
			_last_wall_normal_x = wall_normal_x
			_wall_coyote_ticks_left = config.wall_coyote_ticks

	# Initiate dash
	if frame.dash_just_pressed and can_dash():
		_start_dash(frame)
		if _dash_hitstop_ticks_left > 0:
			_dash_hitstop_ticks_left -= 1
			_queue_redraw_visuals()
			return

	# Active dash execution
	if state == State.DASH:
		_step_dash(delta)
		return

	# One-way platform drop-through (Down + Jump when resting solely on Layer 2)
	var dropped_through := false
	if _was_on_floor and frame.move_dir.y > 0 and frame.jump_just_pressed and _is_standing_on_one_way_only():
		set_collision_mask_value(2, false)
		_drop_through_ticks_left = ONE_WAY_DROP_TICKS
		_jump_buffer_ticks_left = 0
		_coyote_ticks_left = 0
		_was_on_floor = false
		state = State.AIR
		global_position.y += 1.0
		velocity.y = maxf(velocity.y, 40.0)
		dropped_through = true

	# Jump resolution: ground/coyote jump has priority over wall-jump
	var jumped_this_tick := false
	if not dropped_through and _jump_buffer_ticks_left > 0:
		if _was_on_floor or _coyote_ticks_left > 0:
			_execute_ground_jump()
			jumped_this_tick = true
		elif wall_normal_x != 0 or _wall_coyote_ticks_left > 0:
			var jump_normal_x := wall_normal_x if wall_normal_x != 0 else _last_wall_normal_x
			_execute_wall_jump(jump_normal_x)
			jumped_this_tick = true

	# Variable jump height cut when releasing jump while rising
	if frame.jump_just_released and velocity.y < 0.0:
		velocity.y *= config.jump_cut_multiplier

	# Horizontal run/air control (locked briefly after wall-jump)
	if _wall_jump_lock_ticks_left > 0:
		_wall_jump_lock_ticks_left -= 1
	else:
		_apply_horizontal_movement(frame, delta)

	# Vertical gravity, apex hang-time, and wall-slide clamping
	if not _was_on_floor or jumped_this_tick:
		_apply_gravity(delta)
		if not jumped_this_tick and wall_normal_x != 0 and frame.move_dir.x == -wall_normal_x and velocity.y > 0.0:
			state = State.WALL_SLIDE
			velocity.y = minf(velocity.y, config.wall_slide_max_speed)
			facing = -wall_normal_x
		else:
			state = State.AIR
	else:
		velocity.y = minf(velocity.y + config.gravity_fall * delta, config.max_fall_speed)

	# Upward head-bonk corner correction
	_try_head_corner_correction(delta)

	var pre_move_y := global_position.y
	move_and_slide()
	var now_on_floor := is_on_floor()

	# Avoid spurious landing emission on frame 0 when spawning directly on a floor
	if _first_tick:
		_first_tick = false
		if not _was_on_floor and now_on_floor and absf(global_position.y - pre_move_y) < 0.05:
			_was_on_floor = true

	# Floor contact & landing transitions
	if now_on_floor and not jumped_this_tick:
		var just_landed := not _was_on_floor
		if just_landed:
			floor_touches += 1
			dash_available = true
			_set_visual_squash(Vector2(1.26, 0.76))
			landed.emit(floor_touches)
		else:
			dash_available = true

		_wall_coyote_ticks_left = 0
		_last_wall_normal_x = 0

		# Execute buffered jump immediately on the landing tick
		if _jump_buffer_ticks_left > 0:
			_execute_ground_jump()
			_was_on_floor = false
			_coyote_ticks_left = 0
			state = State.AIR
		else:
			_was_on_floor = true
			_coyote_ticks_left = config.coyote_ticks
			state = State.GROUND
	else:
		if _was_on_floor and not jumped_this_tick:
			_coyote_ticks_left = config.coyote_ticks
		elif not jumped_this_tick:
			_coyote_ticks_left = maxi(_coyote_ticks_left - 1, 0)

		if wall_normal_x == 0:
			_wall_coyote_ticks_left = maxi(_wall_coyote_ticks_left - 1, 0)
			if _wall_coyote_ticks_left == 0:
				_last_wall_normal_x = 0

		_was_on_floor = false
		if state != State.WALL_SLIDE:
			state = State.AIR

	if not jumped_this_tick and _jump_buffer_ticks_left > 0:
		_jump_buffer_ticks_left -= 1

	if _was_on_floor and absf(velocity.x) > 10.0:
		_run_anim_ticks += 1
	else:
		_run_anim_ticks = 0

	_queue_redraw_visuals()


func _execute_ground_jump() -> void:
	velocity.y = config.jump_velocity
	_jump_buffer_ticks_left = 0
	_coyote_ticks_left = 0
	_wall_coyote_ticks_left = 0
	_last_wall_normal_x = 0
	state = State.AIR
	_set_visual_squash(Vector2(0.76, 1.28))
	jump_performed.emit()


func _execute_wall_jump(normal_x: int) -> void:
	velocity.x = float(normal_x) * config.wall_jump_velocity.x
	velocity.y = config.wall_jump_velocity.y
	facing = normal_x
	_wall_jump_lock_ticks_left = maxi(config.wall_jump_lock_ticks, 0)
	_jump_buffer_ticks_left = 0
	_coyote_ticks_left = 0
	_wall_coyote_ticks_left = 0
	_last_wall_normal_x = 0
	wall_jumps_used += 1
	state = State.AIR
	_set_visual_squash(Vector2(0.76, 1.28))
	wall_jumped.emit(Vector2(float(normal_x), 0.0))


func _apply_horizontal_movement(frame: InputFrame, delta: float) -> void:
	var input_x := float(frame.move_dir.x)
	var grounded := _was_on_floor

	if input_x != 0.0:
		facing = frame.move_dir.x
		var target_speed := input_x * config.max_run_speed
		var is_turning := velocity.x != 0.0 and signf(velocity.x) != signf(input_x)
		var exceeding_max := absf(velocity.x) > config.max_run_speed and not is_turning
		var rate: float
		if exceeding_max:
			rate = config.ground_decel if grounded else config.air_decel
		else:
			rate = config.ground_accel if grounded else config.air_accel
			if is_turning:
				rate *= config.turn_accel_multiplier
		velocity.x = move_toward(velocity.x, target_speed, rate * delta)
	else:
		var decel := config.ground_decel if grounded else config.air_decel
		velocity.x = move_toward(velocity.x, 0.0, decel * delta)


func _apply_gravity(delta: float) -> void:
	var grav := config.gravity_rise if velocity.y < 0.0 else config.gravity_fall
	if absf(velocity.y) <= config.apex_velocity_threshold:
		grav *= config.apex_gravity_multiplier
	velocity.y = minf(velocity.y + grav * delta, config.max_fall_speed)


func _start_dash(frame: InputFrame) -> void:
	var dir_i := frame.move_dir
	if dir_i == Vector2i.ZERO:
		_dash_dir = Vector2(float(facing), 0.0)
	elif config.allow_8_way_dash:
		_dash_dir = Vector2(float(dir_i.x), float(dir_i.y)).normalized()
	else:
		if dir_i.x != 0:
			_dash_dir = Vector2(float(dir_i.x), 0.0)
		else:
			_dash_dir = Vector2(0.0, float(dir_i.y))

	if _dash_dir.x > 0.01:
		facing = 1
	elif _dash_dir.x < -0.01:
		facing = -1

	state = State.DASH
	dash_available = false
	dashes_used += 1
	_dash_hitstop_ticks_left = maxi(config.dash_hitstop_ticks, 0)
	_dash_ticks_left = maxi(config.dash_duration_ticks, 1)
	_dash_elapsed_ticks = 0
	_dash_afterimages_spawned = 0
	_wall_jump_lock_ticks_left = 0
	_coyote_ticks_left = 0
	_wall_coyote_ticks_left = 0
	velocity = Vector2.ZERO

	if absf(_dash_dir.x) > 0.5 and absf(_dash_dir.y) < 0.1:
		_set_visual_squash(Vector2(1.34, 0.72))
	elif absf(_dash_dir.y) > 0.5 and absf(_dash_dir.x) < 0.1:
		_set_visual_squash(Vector2(0.72, 1.34))
	else:
		_set_visual_squash(Vector2(1.18, 0.84))

	dashed.emit(_dash_dir)


func _step_dash(delta: float) -> void:
	velocity = _dash_dir * config.dash_speed

	# Emit 3 evenly spaced fading afterimages across dash duration
	var total_ticks := maxi(config.dash_duration_ticks, 1)
	var interval := maxi(int(floor(float(total_ticks) / 3.0)), 1)
	if _dash_afterimages_spawned < 3 and (_dash_elapsed_ticks % interval == 0):
		_spawn_afterimage()
		_dash_afterimages_spawned += 1
	_dash_elapsed_ticks += 1

	_try_dash_corner_correction(delta)

	var pre_move_y := global_position.y
	move_and_slide()
	var now_on_floor := is_on_floor()

	if _first_tick:
		_first_tick = false
		if not _was_on_floor and now_on_floor and absf(global_position.y - pre_move_y) < 0.05:
			_was_on_floor = true

	if now_on_floor and not _was_on_floor:
		floor_touches += 1
		landed.emit(floor_touches)
	_was_on_floor = now_on_floor

	_dash_ticks_left -= 1
	if _dash_ticks_left <= 0:
		velocity *= config.dash_end_velocity_factor
		_dash_cooldown_ticks_left = maxi(config.dash_cooldown_ticks, 0)
		if now_on_floor:
			state = State.GROUND
			dash_available = true
			_coyote_ticks_left = config.coyote_ticks
		else:
			state = State.AIR

	if _jump_buffer_ticks_left > 0:
		_jump_buffer_ticks_left -= 1

	_queue_redraw_visuals()


func _try_head_corner_correction(delta: float) -> void:
	if velocity.y >= 0.0 or config.corner_correction_px <= 0:
		return
	var motion := velocity * delta
	var horiz := Vector2(motion.x, 0.0)
	if test_move(global_transform, horiz):
		return
	var at_horiz := global_transform.translated(horiz)
	var vert := Vector2(0.0, motion.y)
	if not test_move(at_horiz, vert):
		return

	for offset in range(1, config.corner_correction_px + 1):
		var right_clear := not test_move(at_horiz, Vector2(float(offset), 0.0)) \
			and not test_move(at_horiz.translated(Vector2(float(offset), 0.0)), vert)
		var left_clear := not test_move(at_horiz, Vector2(-float(offset), 0.0)) \
			and not test_move(at_horiz.translated(Vector2(-float(offset), 0.0)), vert)
		if right_clear and not left_clear:
			global_position.x += float(offset)
			return
		if left_clear and not right_clear:
			global_position.x -= float(offset)
			return


func _try_dash_corner_correction(delta: float) -> void:
	if config.dash_corner_correction_px <= 0:
		return

	# Horizontal dash clipping a ledge edge -> vertical nudge
	if absf(_dash_dir.x) > 0.5 and absf(_dash_dir.y) < 0.01:
		var horiz := Vector2(velocity.x * delta, 0.0)
		if not test_move(global_transform, horiz):
			return
		for offset in range(1, config.dash_corner_correction_px + 1):
			var up_clear := not test_move(global_transform, Vector2(0.0, -float(offset))) \
				and not test_move(global_transform.translated(Vector2(0.0, -float(offset))), horiz)
			var down_clear := not test_move(global_transform, Vector2(0.0, float(offset))) \
				and not test_move(global_transform.translated(Vector2(0.0, float(offset))), horiz)
			if up_clear and not down_clear:
				global_position.y -= float(offset)
				return
			if down_clear and not up_clear:
				global_position.y += float(offset)
				return

	# Purely upward dash clipping a ceiling edge -> horizontal nudge
	elif _dash_dir.y < -0.5 and absf(_dash_dir.x) < 0.01:
		var vert := Vector2(0.0, velocity.y * delta)
		if not test_move(global_transform, vert):
			return
		for offset in range(1, config.dash_corner_correction_px + 1):
			var right_clear := not test_move(global_transform, Vector2(float(offset), 0.0)) \
				and not test_move(global_transform.translated(Vector2(float(offset), 0.0)), vert)
			var left_clear := not test_move(global_transform, Vector2(-float(offset), 0.0)) \
				and not test_move(global_transform.translated(Vector2(-float(offset), 0.0)), vert)
			if right_clear and not left_clear:
				global_position.x += float(offset)
				return
			if left_clear and not right_clear:
				global_position.x -= float(offset)
				return


func _get_solid_wall_normal_x(input_x: int) -> int:
	if not is_inside_tree() or _wall_probe_shape == null:
		return 0
	var space_state := get_world_2d().direct_space_state
	if space_state == null:
		return 0

	var center := global_position + Vector2(0.0, -HITBOX_HEIGHT * 0.5)
	_shape_query.shape = _wall_probe_shape
	_shape_query.collision_mask = 1 # WorldSolid (Layer 1) only

	_shape_query.transform = Transform2D(0.0, center + Vector2(-1.5, 0.0))
	var hit_left := not space_state.intersect_shape(_shape_query, 1).is_empty()

	_shape_query.transform = Transform2D(0.0, center + Vector2(1.5, 0.0))
	var hit_right := not space_state.intersect_shape(_shape_query, 1).is_empty()

	if hit_left and hit_right:
		if input_x != 0:
			return -input_x
		return -facing
	if hit_left:
		return 1
	if hit_right:
		return -1
	return 0


func _is_standing_on_one_way_only() -> bool:
	if not is_inside_tree() or _floor_probe_shape == null:
		return false
	var space_state := get_world_2d().direct_space_state
	if space_state == null:
		return false

	_shape_query.shape = _floor_probe_shape
	_shape_query.transform = Transform2D(0.0, global_position + Vector2(0.0, 1.0))

	_shape_query.collision_mask = 1 # WorldSolid
	if not space_state.intersect_shape(_shape_query, 1).is_empty():
		return false

	_shape_query.collision_mask = 2 # OneWayPlatform
	return not space_state.intersect_shape(_shape_query, 1).is_empty()


func _set_visual_squash(target_scale: Vector2) -> void:
	_visual_scale = target_scale
	if visual != null:
		visual.scale = _visual_scale


func _tick_visual_squash() -> void:
	_visual_scale = _visual_scale.lerp(Vector2.ONE, 0.22)
	if absf(_visual_scale.x - 1.0) < 0.005 and absf(_visual_scale.y - 1.0) < 0.005:
		_visual_scale = Vector2.ONE
	if visual != null:
		visual.scale = _visual_scale


func _spawn_afterimage() -> void:
	_afterimage_list.append({
		"pos": global_position,
		"alpha": 0.65,
	})
	while _afterimage_list.size() > 3:
		_afterimage_list.pop_front()


func _tick_afterimages() -> void:
	if _afterimage_list.is_empty():
		return
	var i := _afterimage_list.size() - 1
	while i >= 0:
		var item: Dictionary = _afterimage_list[i]
		item["alpha"] = float(item["alpha"]) - 0.065
		if float(item["alpha"]) <= 0.0:
			_afterimage_list.remove_at(i)
		i -= 1


func _queue_redraw_visuals() -> void:
	if visual != null:
		visual.queue_redraw()
	if afterimages != null:
		afterimages.queue_redraw()


func _on_visual_draw() -> void:
	if visual == null:
		return

	# 32x32 placeholder canvas anchored at bottom-center (x in [-16, 16], y in [-32, 0])
	var outline_color := Color(0.08, 0.10, 0.18, 1.0)
	var body_color: Color
	var highlight_color: Color
	var shadow_color: Color

	if state == State.DASH and _dash_hitstop_ticks_left > 0:
		body_color = Color(1.0, 0.96, 0.78, 1.0)
		highlight_color = Color(1.0, 1.0, 1.0, 1.0)
		shadow_color = Color(0.95, 0.80, 0.45, 1.0)
	elif state == State.DASH:
		body_color = Color(0.45, 0.96, 1.0, 1.0)
		highlight_color = Color(0.88, 1.0, 1.0, 1.0)
		shadow_color = Color(0.18, 0.75, 0.92, 1.0)
	elif dash_available:
		body_color = Color(0.22, 0.90, 0.82, 1.0)
		highlight_color = Color(0.62, 0.99, 0.94, 1.0)
		shadow_color = Color(0.11, 0.63, 0.61, 1.0)
	else:
		body_color = Color(0.45, 0.50, 0.67, 1.0)
		highlight_color = Color(0.62, 0.68, 0.84, 1.0)
		shadow_color = Color(0.30, 0.34, 0.48, 1.0)

	# Ears / mascot tufts (within 32x32 top bounds)
	visual.draw_rect(Rect2(-8, -29, 5, 5), outline_color)
	visual.draw_rect(Rect2(3, -29, 5, 5), outline_color)
	visual.draw_rect(Rect2(-7, -28, 3, 4), body_color)
	visual.draw_rect(Rect2(4, -28, 3, 4), body_color)

	# Main silhouette outline (16x25 around 14x24 hitbox, flush at y = 0)
	visual.draw_rect(Rect2(-8, -25, 16, 25), outline_color)
	visual.draw_rect(Rect2(-7, -24, 14, 23), body_color)

	# Top highlight and bottom shading
	visual.draw_rect(Rect2(-7, -24, 14, 3), highlight_color)
	visual.draw_rect(Rect2(-7, -5, 14, 4), shadow_color)

	# Subtle animated feet separation when running
	var foot_step := (_run_anim_ticks / 5) % 2
	if _was_on_floor and absf(velocity.x) > 10.0:
		if foot_step == 0:
			visual.draw_rect(Rect2(-2, -2, 4, 2), outline_color)
		else:
			visual.draw_rect(Rect2(-7, -2, 3, 2), outline_color)
			visual.draw_rect(Rect2(4, -2, 3, 2), outline_color)
	else:
		visual.draw_rect(Rect2(-1, -2, 2, 2), outline_color)

	# Directional visor and pixel eyes
	var visor_x := -1 if facing >= 0 else -7
	visual.draw_rect(Rect2(visor_x, -20, 8, 6), Color(0.09, 0.11, 0.20, 1.0))

	var eye_left_x := visor_x + (2 if facing >= 0 else 1)
	var eye_right_x := visor_x + (5 if facing >= 0 else 4)
	var eye_color := Color(1.0, 1.0, 1.0, 1.0) if dash_available else Color(0.84, 0.88, 0.96, 1.0)
	visual.draw_rect(Rect2(eye_left_x, -18, 2, 2), eye_color)
	visual.draw_rect(Rect2(eye_right_x, -18, 2, 2), eye_color)

	# Small bandana/scarf accent stripe for crisp directionality
	var tail_x := -9 if facing >= 0 else 7
	visual.draw_rect(Rect2(tail_x, -13, 2, 3), Color(0.96, 0.36, 0.45, 1.0))


func _on_afterimages_draw() -> void:
	if afterimages == null:
		return
	for item in _afterimage_list:
		var pos: Vector2 = item["pos"]
		var alpha: float = clampf(float(item["alpha"]), 0.0, 1.0)
		var fill := Color(0.32, 0.92, 0.96, alpha)
		var border := Color(0.82, 1.0, 1.0, alpha * 0.85)
		afterimages.draw_rect(Rect2(pos.x - 7.0, pos.y - 24.0, 14.0, 24.0), fill)
		afterimages.draw_rect(Rect2(pos.x - 7.0, pos.y - 24.0, 14.0, 24.0), border, false, 1.0)
