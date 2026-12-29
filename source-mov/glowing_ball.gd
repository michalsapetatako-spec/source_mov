extends Area3D

const LEVEL_COMPLETE_SCENE := "res://level_complete.tscn"

var _collected := false


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _collected or not body.is_in_group("player"):
		return
	_collected = true
	set_deferred("monitoring", false)
	_finish_level.call_deferred()


func _finish_level() -> void:
	get_tree().change_scene_to_file(LEVEL_COMPLETE_SCENE)
