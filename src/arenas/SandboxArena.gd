class_name SandboxArena
extends Node2D

const ARENA_SIZE := Vector2(640.0, 360.0)
const TILE_SIZE := 16
const TRAIL_SAMPLE_INTERVAL_TICKS := 2
const TRAIL_MAX_POINTS := 120
const TRAIL_LIFETIME_TICKS := 180

var trail_enabled: bool = false
var _trail_tick_counter: int = 0
var _trail_points: Array[Dictionary] = []

@onready var background_node: Node2D = $Background
@onready var trail_layer: Node2D = $TrailLayer
@onready var spawn_point: Marker2D = $SpawnPoint
@onready var player: PlayerController = $Player
@onready var tuner_overlay: MovementTunerOverlay = $MovementTunerOverlay


func _ready() -> void:
	if background_node != null and not background_node.draw.is_connected(_on_background_draw):
		background_node.draw.connect(_on_background_draw)
		background_node.queue_redraw()

	if trail_layer != null and not trail_layer.draw.is_connected(_on_trail_draw):
		trail_layer.draw.connect(_on_trail_draw)

	if player != null and spawn_point != null:
		player.global_position = spawn_point.global_position

	if tuner_overlay != null and player != null:
		tuner_overlay.bind_player(player)
		tuner_overlay.set_trail_enabled(trail_enabled)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_run"):
		reset_player()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_trail"):
		toggle_trail()
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if player == null:
		return

	_trail_tick_counter += 1

	# Age and expire existing breadcrumb trail dots
	if not _trail_points.is_empty():
		var i := _trail_points.size() - 1
		while i >= 0:
			var pt: Dictionary = _trail_points[i]
			pt["age"] = int(pt["age"]) + 1
			if int(pt["age"]) >= TRAIL_LIFETIME_TICKS:
				_trail_points.remove_at(i)
			i -= 1

	# Record a new dot every 2 physics ticks when trail is active
	if trail_enabled and (_trail_tick_counter % TRAIL_SAMPLE_INTERVAL_TICKS == 0):
		_trail_points.append({
			"pos": player.global_position + Vector2(0.0, -12.0),
			"age": 0,
			"is_dash": player.state == PlayerController.State.DASH,
		})
		while _trail_points.size() > TRAIL_MAX_POINTS:
			_trail_points.pop_front()

	if trail_layer != null and (trail_enabled or not _trail_points.is_empty()):
		trail_layer.queue_redraw()


func reset_player() -> void:
	if player != null and spawn_point != null:
		player.reset_to(spawn_point.global_position)
	_trail_points.clear()
	if trail_layer != null:
		trail_layer.queue_redraw()


func toggle_trail() -> void:
	trail_enabled = not trail_enabled
	if not trail_enabled:
		_trail_points.clear()
	if tuner_overlay != null:
		tuner_overlay.set_trail_enabled(trail_enabled)
	if trail_layer != null:
		trail_layer.queue_redraw()


func _on_background_draw() -> void:
	if background_node == null:
		return

	# Dark slate backdrop
	background_node.draw_rect(Rect2(Vector2.ZERO, ARENA_SIZE), Color(0.09, 0.10, 0.15, 1.0))

	# Subtle 16px measurement grid
	var grid_minor := Color(0.13, 0.15, 0.22, 1.0)
	var grid_major := Color(0.16, 0.19, 0.28, 1.0)
	for x in range(0, int(ARENA_SIZE.x) + 1, TILE_SIZE):
		var col := grid_major if (x % 64 == 0) else grid_minor
		background_node.draw_line(Vector2(x, 0.0), Vector2(x, ARENA_SIZE.y), col, 1.0)
	for y in range(0, int(ARENA_SIZE.y) + 1, TILE_SIZE):
		var col := grid_major if (y % 64 == 0) else grid_minor
		background_node.draw_line(Vector2(0.0, y), Vector2(ARENA_SIZE.x, y), col, 1.0)

	# Spawn floor indicator marker
	if spawn_point != null:
		var sp := spawn_point.position
		background_node.draw_rect(Rect2(sp.x - 6.0, sp.y - 2.0, 12.0, 2.0), Color(0.28, 0.92, 0.78, 0.75))


func _on_trail_draw() -> void:
	if trail_layer == null:
		return
	for pt in _trail_points:
		var pos: Vector2 = pt["pos"]
		var age: int = int(pt["age"])
		var is_dash: bool = bool(pt["is_dash"])
		var alpha := clampf(1.0 - (float(age) / float(TRAIL_LIFETIME_TICKS)), 0.0, 1.0) * 0.88
		var col := Color(1.0, 0.86, 0.36, alpha) if is_dash else Color(0.36, 0.92, 0.96, alpha)
		var size := 3.0 if is_dash else 2.0
		var half := size * 0.5
		trail_layer.draw_rect(Rect2(roundf(pos.x - half), roundf(pos.y - half), size, size), col)
