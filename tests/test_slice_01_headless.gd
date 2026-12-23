extends SceneTree

const FIXED_DELTA := 1.0 / 60.0
const CONFIG_PATH := "res://src/player/default_movement.tres"
const ARENA_PATH := "res://src/arenas/SandboxArena.tscn"

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	call_deferred("_run_all_tests")


func _record(test_name: String, condition: bool, details: String = "") -> void:
	if condition:
		_passed += 1
		print("PASS | %s" % test_name)
	else:
		_failed += 1
		printerr("FAIL | %s%s" % [test_name, (" — " + details) if not details.is_empty() else ""])


func _run_all_tests() -> void:
	print("=== S-T-Y-L-E Slice 0.1 Headless Verification ===")

	# 1. default_movement.tres loads as MovementConfig with valid defaults
	var loaded_res := ResourceLoader.load(CONFIG_PATH)
	var cfg := loaded_res as MovementConfig
	var cfg_ok := cfg != null \
		and is_equal_approx(cfg.max_run_speed, 155.0) \
		and is_equal_approx(cfg.ground_accel, 1400.0) \
		and is_equal_approx(cfg.ground_decel, 1600.0) \
		and is_equal_approx(cfg.air_accel, 1000.0) \
		and is_equal_approx(cfg.air_decel, 600.0) \
		and is_equal_approx(cfg.turn_accel_multiplier, 1.5) \
		and is_equal_approx(cfg.jump_velocity, -310.0) \
		and is_equal_approx(cfg.jump_cut_multiplier, 0.45) \
		and is_equal_approx(cfg.gravity_rise, 980.0) \
		and is_equal_approx(cfg.gravity_fall, 1350.0) \
		and is_equal_approx(cfg.apex_gravity_multiplier, 0.55) \
		and is_equal_approx(cfg.apex_velocity_threshold, 35.0) \
		and is_equal_approx(cfg.max_fall_speed, 380.0) \
		and cfg.coyote_ticks == 6 \
		and cfg.jump_buffer_ticks == 7 \
		and cfg.corner_correction_px == 4 \
		and is_equal_approx(cfg.wall_slide_max_speed, 65.0) \
		and cfg.wall_jump_velocity == Vector2(185.0, -295.0) \
		and cfg.wall_jump_lock_ticks == 7 \
		and cfg.wall_coyote_ticks == 6 \
		and is_equal_approx(cfg.dash_speed, 340.0) \
		and cfg.dash_duration_ticks == 8 \
		and cfg.dash_cooldown_ticks == 7 \
		and is_equal_approx(cfg.dash_end_velocity_factor, 0.55) \
		and cfg.dash_hitstop_ticks == 2 \
		and cfg.allow_8_way_dash == true \
		and cfg.dash_corner_correction_px == 4
	_record(
		"1. default_movement.tres loads as MovementConfig with valid defaults",
		cfg_ok,
		"Loaded=%s" % [str(loaded_res)]
	)

	# 2. SandboxArena.tscn instantiates cleanly with a Player node
	var arena_scene := ResourceLoader.load(ARENA_PATH) as PackedScene
	var arena: SandboxArena = arena_scene.instantiate() as SandboxArena if arena_scene != null else null
	if arena != null:
		root.add_child(arena)
		await physics_frame
		await physics_frame

	var player: PlayerController = arena.get_node_or_null("Player") as PlayerController if arena != null else null
	var spawn: Marker2D = arena.get_node_or_null("SpawnPoint") as Marker2D if arena != null else null
	var tilemap: TileMapLayer = arena.get_node_or_null("TileMapLayer") as TileMapLayer if arena != null else null
	var overlay: MovementTunerOverlay = arena.get_node_or_null("MovementTunerOverlay") as MovementTunerOverlay if arena != null else null
	var arena_ok := arena != null and player != null and spawn != null and tilemap != null and overlay != null and player.config != null
	_record(
		"2. SandboxArena.tscn instantiates cleanly with Player node",
		arena_ok,
		"arena=%s player=%s spawn=%s tilemap=%s overlay=%s" % [arena != null, player != null, spawn != null, tilemap != null, overlay != null]
	)

	if not arena_ok:
		_finish()
		return

	# Switch player to deterministic test-driven stepping
	player.use_live_input = false

	# Track signals across all tests
	var jump_count: Array[int] = [0]
	var dash_dirs: Array[Vector2] = []
	var wall_normals: Array[Vector2] = []
	var land_counts: Array[int] = []

	player.jump_performed.connect(func() -> void:
		jump_count[0] += 1
	)
	player.dashed.connect(func(dir: Vector2) -> void:
		dash_dirs.append(dir)
	)
	player.wall_jumped.connect(func(normal: Vector2) -> void:
		wall_normals.append(normal)
	)
	player.landed.connect(func(count: int) -> void:
		land_counts.append(count)
	)

	# 3. Stepping a jump input raises the player and emits jump_performed
	jump_count[0] = 0
	player.reset_to(spawn.global_position)
	for _i in range(2):
		player.step_physics(InputFrame.new(), FIXED_DELTA)
	var start_y := player.global_position.y
	player.step_physics(InputFrame.create(Vector2i.ZERO, true, true, false, false), FIXED_DELTA)
	for _i in range(10):
		player.step_physics(InputFrame.create(Vector2i.ZERO, true, false, false, false), FIXED_DELTA)
	var jump_ok := jump_count[0] == 1 and player.global_position.y < start_y - 25.0
	_record(
		"3. Stepping jump input raises player and emits jump_performed",
		jump_ok,
		"jump_count=%d start_y=%.2f end_y=%.2f" % [jump_count[0], start_y, player.global_position.y]
	)

	# 4. Stepping off a ledge and jumping within coyote_ticks succeeds
	jump_count[0] = 0
	# GapDeckLeft top is y=288, right edge is x=288
	player.reset_to(Vector2(280.0, 288.0))
	for _i in range(2):
		player.step_physics(InputFrame.new(), FIXED_DELTA)
	var stepped_off := false
	for _i in range(25):
		player.step_physics(InputFrame.create(Vector2i(1, 0)), FIXED_DELTA)
		if not player.is_on_floor():
			stepped_off = true
			break
	# Wait 3 airborne ticks (strictly inside coyote_ticks = 6)
	var airborne_ticks := 0
	for _i in range(3):
		player.step_physics(InputFrame.create(Vector2i(1, 0)), FIXED_DELTA)
		if not player.is_on_floor():
			airborne_ticks += 1
	player.step_physics(InputFrame.create(Vector2i(1, 0), true, true, false, false), FIXED_DELTA)
	var coyote_ok := stepped_off and airborne_ticks == 3 and jump_count[0] == 1 and player.velocity.y < 0.0
	_record(
		"4. Stepping off ledge and jumping within coyote_ticks succeeds",
		coyote_ok,
		"stepped_off=%s airborne_ticks=%d jump_count=%d vel_y=%.2f" % [stepped_off, airborne_ticks, jump_count[0], player.velocity.y]
	)

	# 5. Pressing jump within jump_buffer_ticks before touching ground executes jump on the landing tick
	jump_count[0] = 0
	land_counts.clear()
	player.reset_to(Vector2(64.0, 290.0))
	# Fall until ~12px above floor (y = 336), so landing occurs within 3-4 ticks (< jump_buffer_ticks = 7)
	var approached := false
	for _i in range(40):
		player.step_physics(InputFrame.new(), FIXED_DELTA)
		if not player.is_on_floor() and (336.0 - player.global_position.y) <= 14.0 and (336.0 - player.global_position.y) > 2.0:
			approached = true
			break
	# Press jump while still airborne
	player.step_physics(InputFrame.create(Vector2i.ZERO, true, true, false, false), FIXED_DELTA)
	var premature_jump := jump_count[0] > 0 and land_counts.is_empty()
	var jumped_on_landing_tick := false
	var ticks_to_land := 0
	if not premature_jump:
		if not land_counts.is_empty() and jump_count[0] == 1 and player.velocity.y < 0.0:
			jumped_on_landing_tick = true
		else:
			for tick in range(1, player.config.jump_buffer_ticks + 1):
				ticks_to_land = tick
				var prev_lands := land_counts.size()
				var prev_jumps: int = jump_count[0]
				player.step_physics(InputFrame.create(Vector2i.ZERO, true, false, false, false), FIXED_DELTA)
				if land_counts.size() > prev_lands:
					jumped_on_landing_tick = (jump_count[0] == prev_jumps + 1) and player.velocity.y < 0.0
					break
	var buffer_ok := approached and not premature_jump and jumped_on_landing_tick
	_record(
		"5. Pressing jump within jump_buffer_ticks executes jump on the landing tick",
		buffer_ok,
		"approached=%s premature=%s jumped_on_land=%s ticks=%d vel_y=%.2f lands=%d jumps=%d" % [
			approached, premature_jump, jumped_on_landing_tick, ticks_to_land, player.velocity.y, land_counts.size(), jump_count[0]
		]
	)

	# 6. Triggering dash emits dashed, blocks a second mid-air dash, and re-enables dash upon landing (emitting landed)
	dash_dirs.clear()
	land_counts.clear()
	player.reset_to(Vector2(28.0, 210.0))
	# Trigger first air dash rightwards
	player.step_physics(InputFrame.create(Vector2i(1, 0), false, false, false, true), FIXED_DELTA)
	var first_dash_emitted := dash_dirs.size() == 1 and dash_dirs[0].is_equal_approx(Vector2.RIGHT)
	var spent_after_dash := not player.dash_available and player.dashes_used == 1
	# Advance through hitstop + dash duration + cooldown while still airborne
	var air_dash_total_ticks := player.config.dash_hitstop_ticks + player.config.dash_duration_ticks + player.config.dash_cooldown_ticks
	for _i in range(air_dash_total_ticks):
		player.step_physics(InputFrame.new(), FIXED_DELTA)
	var still_airborne := not player.is_on_floor()
	# Attempt a second mid-air dash -> must be blocked
	player.step_physics(InputFrame.create(Vector2i(1, 0), false, false, false, true), FIXED_DELTA)
	var second_air_dash_blocked := dash_dirs.size() == 1 and not player.dash_available
	# Fall until landing on FloorMain (y=336)
	var landed_after_dash := false
	for _i in range(60):
		player.step_physics(InputFrame.new(), FIXED_DELTA)
		if not land_counts.is_empty():
			landed_after_dash = true
			break
	var reenabled_on_land := landed_after_dash and player.dash_available and player.can_dash()
	# Verify dash can actually be triggered again after landing
	player.step_physics(InputFrame.create(Vector2i(1, 0), false, false, false, true), FIXED_DELTA)
	var redash_after_land_ok := dash_dirs.size() == 2
	var dash_ok := first_dash_emitted and spent_after_dash and still_airborne and second_air_dash_blocked and reenabled_on_land and redash_after_land_ok
	_record(
		"6. Dash emits dashed, blocks 2nd mid-air dash, re-enables on landing (emitting landed)",
		dash_ok,
		"first=%s spent=%s air=%s blocked=%s landed=%s reenabled=%s redash=%s dashes=%d lands=%d" % [
			first_dash_emitted, spent_after_dash, still_airborne, second_air_dash_blocked,
			landed_after_dash, reenabled_on_land, redash_after_land_ok, dash_dirs.size(), land_counts.size()
		]
	)

	# 7. Pushing against a vertical wall and jumping emits wall_jumped and applies opposing horizontal velocity
	wall_normals.clear()
	# WallLeft inner face is at x=16; player hitbox half-width is 7 -> x=23 is flush with WallLeft
	player.reset_to(Vector2(24.0, 220.0))
	for _i in range(4):
		player.step_physics(InputFrame.create(Vector2i(-1, 0)), FIXED_DELTA)
	var sliding_state := player.state == PlayerController.State.WALL_SLIDE
	player.step_physics(InputFrame.create(Vector2i(-1, 0), true, true, false, false), FIXED_DELTA)
	var wall_jump_ok := sliding_state \
		and wall_normals.size() == 1 \
		and wall_normals[0].is_equal_approx(Vector2.RIGHT) \
		and player.velocity.x > 100.0 \
		and player.velocity.y < 0.0 \
		and player.wall_jumps_used == 1
	_record(
		"7. Pushing against vertical wall and jumping emits wall_jumped with opposing velocity",
		wall_jump_ok,
		"sliding=%s normals=%s vel=%s wall_jumps=%d" % [sliding_state, str(wall_normals), str(player.velocity), player.wall_jumps_used]
	)

	_finish()


func _finish() -> void:
	print("=== Summary: %d PASSED, %d FAILED ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
