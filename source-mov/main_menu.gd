extends Control

const TEST_LEVEL_SCENE := "res://testmap.tscn"

var _content: VBoxContainer
var _volume_value_label: Label
var _sensitivity_value_label: Label
var _settings_visible := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_build_ui()
	_show_main_menu()


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color(0.035, 0.047, 0.075, 1.0)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(430.0, 0.0)
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 32)
	panel.add_child(margin)

	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 14)
	margin.add_child(_content)


func _make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.13, 0.98)
	style.border_color = Color(0.25, 0.35, 0.48, 1.0)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_right = 12
	style.corner_radius_bottom_left = 12
	return style


func _clear_content() -> void:
	_volume_value_label = null
	_sensitivity_value_label = null
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()


func _show_main_menu() -> void:
	_settings_visible = false
	_clear_content()
	_add_label("SOURCE MOV", 34, Color(0.92, 0.95, 1.0))
	_add_label("Testowy poziom", 18, Color(0.45, 0.8, 1.0))
	_add_label(
		"Zbierz świecącą kulę, aby ukończyć poziom.", 14, Color(0.65, 0.72, 0.82)
	)
	var play_button := _add_button("Play")
	play_button.pressed.connect(_on_play_pressed)
	var settings_button := _add_button("Ustawienia")
	settings_button.pressed.connect(_show_settings)
	var quit_button := _add_button("Wyjście")
	quit_button.pressed.connect(_on_quit_pressed)


func _show_settings() -> void:
	_settings_visible = true
	_clear_content()
	_add_label("Ustawienia", 28, Color(0.92, 0.95, 1.0))

	_volume_value_label = _add_label("", 16, Color(0.65, 0.72, 0.82))
	var volume_slider := HSlider.new()
	volume_slider.min_value = 0.0
	volume_slider.max_value = 1.0
	volume_slider.step = 0.01
	volume_slider.value = GameSettings.master_volume
	volume_slider.value_changed.connect(_on_volume_changed)
	_content.add_child(volume_slider)
	_update_volume_label(GameSettings.master_volume)

	_sensitivity_value_label = _add_label("", 16, Color(0.65, 0.72, 0.82))
	var sensitivity_slider := HSlider.new()
	sensitivity_slider.min_value = 0.0005
	sensitivity_slider.max_value = 0.003
	sensitivity_slider.step = 0.0001
	sensitivity_slider.value = GameSettings.look_sensitivity
	sensitivity_slider.value_changed.connect(_on_sensitivity_changed)
	_content.add_child(sensitivity_slider)
	_update_sensitivity_label(GameSettings.look_sensitivity)

	var fullscreen_button := CheckButton.new()
	fullscreen_button.text = "Pełny ekran"
	fullscreen_button.button_pressed = GameSettings.fullscreen
	fullscreen_button.toggled.connect(_on_fullscreen_toggled)
	_content.add_child(fullscreen_button)

	_add_label(
		"Zmiany zapisują się automatycznie.", 13, Color(0.55, 0.61, 0.69)
	)
	var back_button := _add_button("Wróć")
	back_button.pressed.connect(_show_main_menu)


func _add_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	_content.add_child(label)
	return label


func _add_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0.0, 46.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 18)
	_content.add_child(button)
	return button


func _on_play_pressed() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file(TEST_LEVEL_SCENE)


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_volume_changed(value: float) -> void:
	GameSettings.set_master_volume(value)
	_update_volume_label(value)


func _update_volume_label(value: float) -> void:
	if is_instance_valid(_volume_value_label):
		_volume_value_label.text = "Głośność: %d%%" % int(round(value * 100.0))


func _on_sensitivity_changed(value: float) -> void:
	GameSettings.set_look_sensitivity(value)
	_update_sensitivity_label(value)


func _update_sensitivity_label(value: float) -> void:
	if is_instance_valid(_sensitivity_value_label):
		_sensitivity_value_label.text = "Czułość myszy: %.4f" % value


func _on_fullscreen_toggled(value: bool) -> void:
	GameSettings.set_fullscreen(value)


func _unhandled_input(event: InputEvent) -> void:
	if _settings_visible and event.is_action_pressed("ui_cancel"):
		_show_main_menu()
		get_viewport().set_input_as_handled()
