class_name MovementTunerOverlay
extends CanvasLayer

const DEFAULT_CONFIG_PATH := "res://src/player/default_movement.tres"

var player: PlayerController
var trail_enabled: bool = false

var _syncing_ui: bool = false
var _status_clear_timer: float = 0.0
var _field_widgets: Dictionary = {}

@onready var hud_label: Label = $HudPanel/HudMargin/HudLabel
@onready var tuner_panel: PanelContainer = $TunerPanel
@onready var fields_container: VBoxContainer = $TunerPanel/TunerMargin/TunerVBox/ScrollContainer/FieldsVBox
@onready var save_button: Button = $TunerPanel/TunerMargin/TunerVBox/ButtonsRow/SaveButton
@onready var reset_button: Button = $TunerPanel/TunerMargin/TunerVBox/ButtonsRow/ResetButton
@onready var status_label: Label = $TunerPanel/TunerMargin/TunerVBox/StatusLabel


func _ready() -> void:
	tuner_panel.visible = false
	save_button.focus_mode = Control.FOCUS_NONE
	reset_button.focus_mode = Control.FOCUS_NONE
	save_button.pressed.connect(_on_save_pressed)
	reset_button.pressed.connect(_on_reset_pressed)
	status_label.text = ""
	if player != null:
		_build_tuner_fields()


func bind_player(target_player: PlayerController) -> void:
	player = target_player
	if is_node_ready():
		_build_tuner_fields()
		_update_hud()


func set_trail_enabled(enabled: bool) -> void:
	trail_enabled = enabled
	_update_hud()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_tuner"):
		tuner_panel.visible = not tuner_panel.visible
		if tuner_panel.visible:
			_refresh_tuner_values()
		else:
			_release_any_ui_focus()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		if get_viewport().gui_get_focus_owner() != null:
			_release_any_ui_focus()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_update_hud()
	if _status_clear_timer > 0.0:
		_status_clear_timer -= delta
		if _status_clear_timer <= 0.0:
			status_label.text = ""


func _update_hud() -> void:
	if hud_label == null:
		return
	if player == null:
		hud_label.text = "No Player bound"
		return

	var dash_ready_text := "YES" if player.can_dash() else "NO"
	var trail_text := "ON" if trail_enabled else "OFF"
	var tuner_text := "ON" if tuner_panel.visible else "OFF"
	hud_label.text = (
		"State: %s\n"
		+ "Vel: (%.0f, %.0f)\n"
		+ "Dash Ready: %s\n"
		+ "Floor Touches: %d\n"
		+ "Wall Jumps: %d\n"
		+ "Dashes Used: %d\n"
		+ "[F1] Tuner:%s  [F2] Trail:%s  [R] Reset"
	) % [
		player.get_state_name(),
		player.velocity.x,
		player.velocity.y,
		dash_ready_text,
		player.floor_touches,
		player.wall_jumps_used,
		player.dashes_used,
		tuner_text,
		trail_text,
	]


func _build_tuner_fields() -> void:
	for child in fields_container.get_children():
		child.queue_free()
	_field_widgets.clear()

	if player == null or player.config == null:
		return

	_add_group_header("Horizontal")
	_add_float_field("max_run_speed", "Max Run Speed", 20.0, 500.0, 5.0)
	_add_float_field("ground_accel", "Ground Accel", 100.0, 5000.0, 50.0)
	_add_float_field("ground_decel", "Ground Decel", 100.0, 5000.0, 50.0)
	_add_float_field("air_accel", "Air Accel", 50.0, 5000.0, 50.0)
	_add_float_field("air_decel", "Air Decel", 50.0, 5000.0, 50.0)
	_add_float_field("turn_accel_multiplier", "Turn Accel Mult", 0.5, 5.0, 0.05)

	_add_group_header("Jump & Gravity")
	_add_float_field("jump_velocity", "Jump Velocity", -800.0, -50.0, 5.0)
	_add_float_field("jump_cut_multiplier", "Jump Cut Mult", 0.05, 1.0, 0.05)
	_add_float_field("gravity_rise", "Gravity Rise", 100.0, 3000.0, 20.0)
	_add_float_field("gravity_fall", "Gravity Fall", 100.0, 3500.0, 20.0)
	_add_float_field("apex_gravity_multiplier", "Apex Grav Mult", 0.1, 1.5, 0.05)
	_add_float_field("apex_velocity_threshold", "Apex Threshold", 0.0, 150.0, 5.0)
	_add_float_field("max_fall_speed", "Max Fall Speed", 80.0, 900.0, 10.0)
	_add_int_field("coyote_ticks", "Coyote Ticks", 0, 20)
	_add_int_field("jump_buffer_ticks", "Jump Buffer Ticks", 0, 20)
	_add_int_field("corner_correction_px", "Corner Correct Px", 0, 12)

	_add_group_header("Wall Movement")
	_add_float_field("wall_slide_max_speed", "Wall Slide Max", 10.0, 250.0, 5.0)
	_add_vector2_field("wall_jump_velocity", "Wall Jump Vel", -600.0, 600.0, 5.0)
	_add_int_field("wall_jump_lock_ticks", "Wall Lock Ticks", 0, 25)
	_add_int_field("wall_coyote_ticks", "Wall Coyote Ticks", 0, 20)

	_add_group_header("Dash")
	_add_float_field("dash_speed", "Dash Speed", 80.0, 800.0, 10.0)
	_add_int_field("dash_duration_ticks", "Dash Dur Ticks", 1, 30)
	_add_int_field("dash_cooldown_ticks", "Dash CD Ticks", 0, 30)
	_add_float_field("dash_end_velocity_factor", "Dash End Factor", 0.0, 1.5, 0.05)
	_add_int_field("dash_hitstop_ticks", "Dash Hitstop Ticks", 0, 10)
	_add_bool_field("allow_8_way_dash", "Allow 8-Way Dash")
	_add_int_field("dash_corner_correction_px", "Dash Corner Px", 0, 12)

	_refresh_tuner_values()


func _add_group_header(title: String) -> void:
	var header := Label.new()
	header.text = "— %s —" % title
	header.add_theme_font_size_override("font_size", 9)
	header.add_theme_color_override("font_color", Color(0.55, 0.90, 0.98, 1.0))
	fields_container.add_child(header)


func _make_row(label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 8)
	row.add_child(lbl)
	fields_container.add_child(row)
	return row


func _configure_spinbox(spin: SpinBox, min_val: float, max_val: float, step_val: float, rounded: bool) -> void:
	spin.min_value = min_val
	spin.max_value = max_val
	spin.step = step_val
	spin.rounded = rounded
	spin.custom_minimum_size = Vector2(68.0, 18.0)
	spin.focus_mode = Control.FOCUS_NONE
	var line_edit := spin.get_line_edit()
	if line_edit != null:
		line_edit.add_theme_font_size_override("font_size", 8)
		line_edit.select_all_on_focus = true
		line_edit.text_submitted.connect(func(_new_text: String) -> void:
			spin.apply()
			line_edit.release_focus()
		)
		line_edit.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventKey and ev.pressed and (ev as InputEventKey).keycode == KEY_SPACE:
				line_edit.release_focus()
		)


func _add_float_field(prop: String, label_text: String, min_val: float, max_val: float, step_val: float) -> void:
	var row := _make_row(label_text)
	var spin := SpinBox.new()
	_configure_spinbox(spin, min_val, max_val, step_val, false)
	spin.value_changed.connect(func(val: float) -> void:
		if _syncing_ui or player == null or player.config == null:
			return
		player.config.set(prop, val)
		_release_spinbox_focus_if_not_typing(spin)
	)
	row.add_child(spin)
	_field_widgets[prop] = spin


func _add_int_field(prop: String, label_text: String, min_val: int, max_val: int) -> void:
	var row := _make_row(label_text)
	var spin := SpinBox.new()
	_configure_spinbox(spin, float(min_val), float(max_val), 1.0, true)
	spin.value_changed.connect(func(val: float) -> void:
		if _syncing_ui or player == null or player.config == null:
			return
		player.config.set(prop, int(round(val)))
		_release_spinbox_focus_if_not_typing(spin)
	)
	row.add_child(spin)
	_field_widgets[prop] = spin


func _add_vector2_field(prop: String, label_text: String, min_val: float, max_val: float, step_val: float) -> void:
	var row := _make_row(label_text)
	var spin_x := SpinBox.new()
	_configure_spinbox(spin_x, min_val, max_val, step_val, false)
	spin_x.custom_minimum_size = Vector2(54.0, 18.0)
	spin_x.prefix = "X"

	var spin_y := SpinBox.new()
	_configure_spinbox(spin_y, min_val, max_val, step_val, false)
	spin_y.custom_minimum_size = Vector2(54.0, 18.0)
	spin_y.prefix = "Y"

	spin_x.value_changed.connect(func(val: float) -> void:
		if _syncing_ui or player == null or player.config == null:
			return
		var current: Vector2 = player.config.get(prop)
		player.config.set(prop, Vector2(val, current.y))
		_release_spinbox_focus_if_not_typing(spin_x)
	)
	spin_y.value_changed.connect(func(val: float) -> void:
		if _syncing_ui or player == null or player.config == null:
			return
		var current: Vector2 = player.config.get(prop)
		player.config.set(prop, Vector2(current.x, val))
		_release_spinbox_focus_if_not_typing(spin_y)
	)

	row.add_child(spin_x)
	row.add_child(spin_y)
	_field_widgets[prop] = [spin_x, spin_y]


func _add_bool_field(prop: String, label_text: String) -> void:
	var row := _make_row(label_text)
	var checkbox := CheckBox.new()
	checkbox.focus_mode = Control.FOCUS_NONE
	checkbox.toggled.connect(func(pressed_state: bool) -> void:
		if _syncing_ui or player == null or player.config == null:
			return
		player.config.set(prop, pressed_state)
	)
	row.add_child(checkbox)
	_field_widgets[prop] = checkbox


func _release_spinbox_focus_if_not_typing(spin: SpinBox) -> void:
	var line_edit := spin.get_line_edit()
	if line_edit != null and line_edit.has_focus() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		line_edit.release_focus()


func _release_any_ui_focus() -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner != null:
		focus_owner.release_focus()


func _refresh_tuner_values() -> void:
	if player == null or player.config == null:
		return
	_syncing_ui = true
	for prop in _field_widgets.keys():
		var widget: Variant = _field_widgets[prop]
		var val: Variant = player.config.get(prop)
		if widget is SpinBox:
			(widget as SpinBox).set_value_no_signal(float(val))
		elif widget is CheckBox:
			(widget as CheckBox).set_pressed_no_signal(bool(val))
		elif widget is Array and val is Vector2:
			var pair: Array = widget
			(pair[0] as SpinBox).set_value_no_signal((val as Vector2).x)
			(pair[1] as SpinBox).set_value_no_signal((val as Vector2).y)
	_syncing_ui = false


func _on_save_pressed() -> void:
	_release_any_ui_focus()
	if player == null or player.config == null:
		return
	var err := ResourceSaver.save(player.config, DEFAULT_CONFIG_PATH)
	if err == OK:
		_show_status("Saved to default_movement.tres", Color(0.45, 0.96, 0.62, 1.0))
	else:
		_show_status("Save failed (err %d)" % err, Color(1.0, 0.45, 0.45, 1.0))


func _on_reset_pressed() -> void:
	_release_any_ui_focus()
	if player == null or player.config == null:
		return
	player.config.reset_to_defaults()
	_refresh_tuner_values()
	_show_status("Reset to defaults", Color(0.98, 0.85, 0.42, 1.0))


func _show_status(msg: String, color: Color) -> void:
	status_label.text = msg
	status_label.add_theme_color_override("font_color", color)
	_status_clear_timer = 2.5
