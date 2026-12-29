extends Control

const MAIN_MENU_SCENE := "res://main_menu.tscn"
const TEST_LEVEL_SCENE := "res://testmap.tscn"
const COMPLETION_SOUND_PATH := "res://audio/ho ho ho.wav"

var _content: VBoxContainer
var _audio: AudioStreamPlayer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_build_ui()
	_play_completion_sound()


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color(0.035, 0.047, 0.075, 1.0)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_content = VBoxContainer.new()
	_content.custom_minimum_size = Vector2(430.0, 0.0)
	_content.add_theme_constant_override("separation", 16)
	center.add_child(_content)

	_add_label("Poziom ukończony!", 32, Color(0.92, 0.95, 1.0))
	_add_label("Świecąca kula zebrana!", 20, Color(0.45, 0.8, 1.0))
	var menu_button := _add_button("Menu główne")
	menu_button.pressed.connect(_on_menu_pressed)
	var replay_button := _add_button("Zagraj ponownie")
	replay_button.pressed.connect(_on_replay_pressed)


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
	button.custom_minimum_size = Vector2(0.0, 48.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 18)
	_content.add_child(button)
	return button


func _play_completion_sound() -> void:
	_audio = AudioStreamPlayer.new()
	add_child(_audio)
	if not ResourceLoader.exists(COMPLETION_SOUND_PATH):
		push_warning("Missing completion sound: " + COMPLETION_SOUND_PATH)
		return
	var stream := load(COMPLETION_SOUND_PATH) as AudioStream
	if stream == null:
		push_warning("Could not load completion sound: " + COMPLETION_SOUND_PATH)
		return
	_audio.stream = stream
	_audio.play()


func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _on_replay_pressed() -> void:
	get_tree().change_scene_to_file(TEST_LEVEL_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_menu_pressed()
		get_viewport().set_input_as_handled()
