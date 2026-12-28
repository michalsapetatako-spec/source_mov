extends Node

const SETTINGS_PATH := "user://settings.cfg"

var master_volume: float = 0.8
var look_sensitivity: float = 0.001
var fullscreen: bool = false


func _ready() -> void:
	_load_settings()
	apply_volume()
	apply_fullscreen()


func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	apply_volume()
	_save_settings()


func set_look_sensitivity(value: float) -> void:
	look_sensitivity = clampf(value, 0.0005, 0.003)
	_save_settings()


func set_fullscreen(value: bool) -> void:
	fullscreen = value
	apply_fullscreen()
	_save_settings()


func apply_volume() -> void:
	var volume_db := -80.0
	if master_volume > 0.0:
		volume_db = linear_to_db(master_volume)
	AudioServer.set_bus_volume_db(0, volume_db)
	AudioServer.set_bus_mute(0, master_volume <= 0.0)


func apply_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_WINDOWED
	if fullscreen:
		mode = DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(mode)


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	master_volume = clampf(
		float(config.get_value("audio", "master_volume", master_volume)), 0.0, 1.0
	)
	look_sensitivity = clampf(
		float(config.get_value("controls", "look_sensitivity", look_sensitivity)),
		0.0005,
		0.003
	)
	fullscreen = bool(config.get_value("display", "fullscreen", fullscreen))


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "master_volume", master_volume)
	config.set_value("controls", "look_sensitivity", look_sensitivity)
	config.set_value("display", "fullscreen", fullscreen)
	config.save(SETTINGS_PATH)
