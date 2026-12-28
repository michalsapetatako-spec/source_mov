extends CanvasLayer

## Live tuning panel + stats HUD.
##
## Drop this script on a CanvasLayer node (or instance debug_menu.tscn) anywhere
## in your level.
##
##   F1  open / close the tuning panel
##   F2  toggle the FPS readout
##   F3  toggle the speed readout
##
## The panel scans the target node's @export variables and builds one row per
## variable (SpinBox for numbers, CheckButton for bools), writing every change
## straight back onto the live object, so you see the effect immediately.
## Number rows are grouped by their name prefix (ground_*, air_*, ...).
##
## The target is found in this order:
##   1. `target_path`, if set in the inspector
##   2. the first node in the "player" group
##   3. the first CharacterBody3D in the current scene
##
## Note: `const` values (your HEADBOB_*) are baked in at parse time and cannot
## be changed at runtime. Change them to `@export var` to tune them here.

# --- palette: edit these to restyle the whole thing ---
const COL_BG := Color(0.071, 0.082, 0.102, 0.96)
const COL_BG_SOFT := Color(1.0, 1.0, 1.0, 0.035)
const COL_BORDER := Color(1.0, 1.0, 1.0, 0.09)
const COL_ACCENT := Color(0.36, 0.79, 1.0)
const COL_TEXT := Color(0.88, 0.91, 0.95)
const COL_TEXT_DIM := Color(0.55, 0.61, 0.69)
const COL_OK := Color(0.48, 0.92, 0.60)
const COL_WARN := Color(1.0, 0.82, 0.35)
const COL_BAD := Color(1.0, 0.42, 0.42)

@export var target_path: NodePath
@export var toggle_key: Key = KEY_F1
@export var fps_key: Key = KEY_F2
@export var speed_key: Key = KEY_F3
@export var panel_width: int = 360
@export var show_fps: bool = true
@export var show_speed: bool = true

var _target: Node = null
var _panel: PanelContainer
var _rows: VBoxContainer
var _title: Label
var _subtitle: Label
var _hud: PanelContainer
var _fps_label: Label
var _speed_label: Label
var _controls: Dictionary = {}   # StringName -> Control
var _defaults: Dictionary = {}   # StringName -> Variant (value when rows were built)
var _fps_smoothed: float = 0.0


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS   # keep working if you pause the tree
	_build_hud()
	_build_panel()
	_panel.hide()
	_resolve_target()
	_refresh_hud_visibility()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key == toggle_key:
		if _panel.visible:
			close()
		else:
			open()
	elif _typing():
		return   # a SpinBox field has focus: let the text input through
	elif key == fps_key:
		show_fps = not show_fps
		_refresh_hud_visibility()
	elif key == speed_key:
		show_speed = not show_speed
		_refresh_hud_visibility()
	else:
		return
	get_viewport().set_input_as_handled()


func _typing() -> bool:
	return get_viewport().gui_get_focus_owner() is LineEdit


func _process(delta: float) -> void:
	if not is_instance_valid(_target):
		_resolve_target()
	_update_hud(delta)
	_sync_widgets()


func open() -> void:
	_resolve_target()
	if _rows.get_child_count() == 0:
		_rebuild_rows()
	_panel.show()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func close() -> void:
	_panel.hide()
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


# ------------------------------------------------------------------ stats HUD

func _build_hud() -> void:
	_hud = PanelContainer.new()
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_theme_stylebox_override("panel", _make_style(COL_BG, COL_BORDER, 8, 1, 7))
	_hud.custom_minimum_size = Vector2(132.0, 0.0)
	add_child(_hud)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_hud.add_child(box)

	_fps_label = Label.new()
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.add_theme_font_size_override("font_size", 15)
	_fps_label.add_theme_color_override("font_color", COL_OK)
	box.add_child(_fps_label)

	_speed_label = Label.new()
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.add_theme_font_size_override("font_size", 15)
	_speed_label.add_theme_color_override("font_color", COL_ACCENT)
	box.add_child(_speed_label)


func _update_hud(delta: float) -> void:
	var raw := float(Engine.get_frames_per_second())
	if _fps_smoothed <= 0.0:
		_fps_smoothed = raw
	else:
		_fps_smoothed = lerpf(_fps_smoothed, raw, clampf(delta * 6.0, 0.0, 1.0))

	if _fps_label.visible:
		var fps_color := COL_OK
		if _fps_smoothed < 50.0:
			fps_color = COL_BAD
		elif _fps_smoothed < 100.0:
			fps_color = COL_WARN
		_fps_label.add_theme_color_override("font_color", fps_color)
		_fps_label.text = "%d fps" % int(round(_fps_smoothed))

	if _speed_label.visible:
		_speed_label.text = "%5.2f m/s" % _horizontal_speed()


func _refresh_hud_visibility() -> void:
	if _hud == null:
		return
	_fps_label.visible = show_fps
	_speed_label.visible = show_speed
	_hud.visible = show_fps or show_speed


func _horizontal_speed() -> float:
	if not is_instance_valid(_target):
		return 0.0
	var v: Variant = _target.get("velocity")
	if v is Vector3:
		var hv := Vector2((v as Vector3).x, (v as Vector3).z)
		return hv.length()
	return 0.0


func _sync_widgets() -> void:
	if not _panel.visible or not is_instance_valid(_target):
		return
	for prop_name in _controls:
		var c: Control = _controls[prop_name]
		if c is SpinBox:
			var le := (c as SpinBox).get_line_edit()
			if not le.has_focus():
				(c as SpinBox).set_value_no_signal(float(_target.get(prop_name)))
		elif c is CheckButton:
			(c as CheckButton).set_pressed_no_signal(bool(_target.get(prop_name)))


# --------------------------------------------------------------- panel shell

func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(16.0, 16.0)
	_panel.custom_minimum_size = Vector2(panel_width, 0.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP   # clicks on the panel never reach the player
	_panel.add_theme_stylebox_override("panel", _make_style(COL_BG, COL_BORDER, 10, 1, 6))
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(vbox)

	# --- header ---
	var header := HBoxContainer.new()
	vbox.add_child(header)

	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)

	_title = Label.new()
	_title.text = "PLAYER TUNING"
	_title.add_theme_font_size_override("font_size", 15)
	_title.add_theme_color_override("font_color", COL_ACCENT)
	titles.add_child(_title)

	_subtitle = Label.new()
	_subtitle.text = "no target"
	_subtitle.add_theme_font_size_override("font_size", 11)
	_subtitle.add_theme_color_override("font_color", COL_TEXT_DIM)
	titles.add_child(_subtitle)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(28.0, 28.0)
	_style_button(close_btn)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)

	var rule := ColorRect.new()
	rule.color = COL_BORDER
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	vbox.add_child(rule)

	# --- scrolling body ---
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 400.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows)

	# --- footer ---
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	vbox.add_child(buttons)

	var copy_btn := Button.new()
	copy_btn.text = "Copy values"
	copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_btn.focus_mode = Control.FOCUS_NONE
	_style_button(copy_btn)
	copy_btn.pressed.connect(_on_copy_pressed)
	buttons.add_child(copy_btn)

	var reset_btn := Button.new()
	reset_btn.text = "Reset"
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.focus_mode = Control.FOCUS_NONE
	_style_button(reset_btn)
	reset_btn.pressed.connect(_on_reset_pressed)
	buttons.add_child(reset_btn)

	var hint := Label.new()
	hint.text = "F1 menu    F2 fps    F3 speed"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", COL_TEXT_DIM)
	vbox.add_child(hint)


# ------------------------------------------------------------- rows / groups

func _resolve_target() -> void:
	_target = null
	if not target_path.is_empty():
		_target = get_node_or_null(target_path)
	if not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(_target):
		var root := get_tree().current_scene
		if root != null:
			var found := root.find_children("*", "CharacterBody3D", true, false)
			if not found.is_empty():
				_target = found[0]
	if not is_instance_valid(_target):
		_target = null
		if _subtitle != null:
			_subtitle.text = "no target: set target_path or add the player to group \"player\""
	else:
		_subtitle.text = String(_target.name)


func _exported_properties() -> Array[StringName]:
	var out: Array[StringName] = []
	if not is_instance_valid(_target):
		return out
	for prop in _target.get_property_list():
		var usage: int = int(prop["usage"])
		if not (usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		if not (usage & PROPERTY_USAGE_EDITOR):      # skip non-@export members
			continue
		match int(prop["type"]):
			TYPE_FLOAT, TYPE_INT, TYPE_BOOL:
				out.append(StringName(prop["name"]))
	return out


func _rebuild_rows() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_controls.clear()
	_defaults.clear()

	_add_display_section()
	if _target == null:
		return

	# how many vars share each prefix? (ground_accel/ground_decel -> "ground")
	var props := _exported_properties()
	var counts: Dictionary = {}
	for prop_name in props:
		var prefix := _prefix_of(prop_name)
		counts[prefix] = int(counts.get(prefix, 0)) + 1

	# collect in first-seen order; a prefix used only once folds into "general"
	var buckets: Dictionary = {}
	var order: Array[String] = []
	for prop_name in props:
		var prefix := _prefix_of(prop_name)
		if int(counts[prefix]) < 2:
			prefix = "general"
		if not buckets.has(prefix):
			buckets[prefix] = []
			order.append(prefix)
		buckets[prefix].append(prop_name)

	for key in order:
		_add_section(key.to_upper(), buckets[key])


func _prefix_of(prop_name: StringName) -> String:
	var s := String(prop_name)
	var cut := s.find("_")
	return "general" if cut <= 0 else s.substr(0, cut)


func _add_display_section() -> void:
	_add_section_header("DISPLAY")
	var grid := _new_grid()
	_add_bool_row_in(grid, "Show FPS  (F2)", show_fps, func(on: bool) -> void:
		show_fps = on
		_refresh_hud_visibility()
	)
	_add_bool_row_in(grid, "Show speed  (F3)", show_speed, func(on: bool) -> void:
		show_speed = on
		_refresh_hud_visibility()
	)
	_add_separator()


func _add_section(title: String, prop_names: Array) -> void:
	_add_section_header(title)
	var grid := _new_grid()
	for prop_name in prop_names:
		var value: Variant = _target.get(prop_name)
		_defaults[prop_name] = value
		if value is bool:
			_add_bool_row_in(grid, String(prop_name), bool(value), func(on: bool) -> void:
				if is_instance_valid(_target):
					_target.set(prop_name, on)
			)
		else:
			_add_number_row_in(grid, prop_name, value is int)
	_add_separator()


func _add_section_header(title: String) -> void:
	var label := Label.new()
	label.text = "  " + title
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", COL_TEXT_DIM)
	_rows.add_child(label)


func _new_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 4)
	_rows.add_child(grid)
	return grid


func _add_separator() -> void:
	var sep := ColorRect.new()
	sep.color = COL_BORDER
	sep.custom_minimum_size = Vector2(0.0, 1.0)
	_rows.add_child(sep)


func _row_label(text: String, dim: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(156.0, 0.0)
	label.clip_text = true
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", COL_TEXT_DIM if dim else COL_TEXT)
	return label


func _add_number_row_in(grid: GridContainer, prop_name: StringName, is_int: bool) -> void:
	var value: Variant = _target.get(prop_name)
	_defaults[prop_name] = value

	grid.add_child(_row_label(String(prop_name)))

	var spin := SpinBox.new()
	spin.min_value = -1000000.0
	spin.max_value = 1000000.0
	spin.allow_lesser = true
	spin.allow_greater = true
	spin.step = 1.0 if is_int else _step_for(float(value))
	spin.value = float(value)
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.custom_minimum_size = Vector2(130.0, 0.0)
	spin.get_line_edit().add_theme_color_override("font_color", COL_TEXT)
	spin.get_line_edit().add_theme_font_size_override("font_size", 12)
	spin.get_line_edit().add_theme_stylebox_override("normal", _make_style(COL_BG_SOFT, COL_BORDER, 5, 1, 5))
	spin.get_line_edit().add_theme_stylebox_override("focus", _make_style(COL_BG_SOFT, COL_ACCENT, 5, 1, 5))
	spin.value_changed.connect(func(new_value: float) -> void:
		if not is_instance_valid(_target):
			return
		if is_int:
			_target.set(prop_name, int(round(new_value)))
		else:
			_target.set(prop_name, new_value)
	)
	grid.add_child(spin)
	_controls[prop_name] = spin


func _add_bool_row_in(grid: GridContainer, text: String, value: bool, on_toggled: Callable) -> void:
	grid.add_child(_row_label(text))
	var cb := CheckButton.new()
	cb.button_pressed = value
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_font_size_override("font_size", 12)
	cb.toggled.connect(on_toggled)
	grid.add_child(cb)


func _step_for(v: float) -> float:
	var a := absf(v)
	if a == 0.0:
		return 0.01
	if a < 0.05:
		return 0.0005
	if a < 1.0:
		return 0.005
	if a < 10.0:
		return 0.1
	if a < 100.0:
		return 0.5
	return 1.0


# -------------------------------------------------------------------- styles

func _make_style(bg: Color, border: Color, radius: int, border_w: int = 1, pad: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.anti_aliasing = true
	return sb


func _style_button(btn: Button) -> void:
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", COL_ACCENT)
	btn.add_theme_stylebox_override("normal", _make_style(COL_BG_SOFT, COL_BORDER, 6, 1, 6))
	btn.add_theme_stylebox_override("hover", _make_style(Color(1, 1, 1, 0.08), COL_ACCENT, 6, 1, 6))
	btn.add_theme_stylebox_override("pressed", _make_style(Color(1, 1, 1, 0.04), COL_ACCENT, 6, 1, 6))
	btn.add_theme_stylebox_override("focus", _make_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 6, 0, 6))


# ------------------------------------------------------------------- buttons

func _on_copy_pressed() -> void:
	if not is_instance_valid(_target):
		return
	var lines := PackedStringArray()
	for prop_name in _exported_properties():
		lines.append("@export var %s = %s" % [prop_name, var_to_str(_target.get(prop_name))])
	var text := "\n".join(lines)
	DisplayServer.clipboard_set(text)
	print("DebugMenu: tuned values copied to clipboard:\n", text)
	_subtitle.text = "values copied to clipboard"


func _on_reset_pressed() -> void:
	if not is_instance_valid(_target):
		return
	for prop_name in _defaults:
		_target.set(prop_name, _defaults[prop_name])
	_sync_widgets()
