extends Node3D

const CrosshairScript = preload("res://crosshair.gd")

@export var pull_range := 12.0
@export var hold_distance := 2.5
@export var pull_stiffness := 12.0
@export var max_pull_speed := 20.0
@export var pull_response := 14.0
@export var min_pull_height := 0.5

var _pulled_body: RigidBody3D = null
var _pull_requested := false
var _saved_gravity_scale := 1.0
var _crosshair_layer: CanvasLayer = null


func _ready() -> void:
	_create_crosshair()
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _exit_tree() -> void:
	_release_pull()


func is_pulling() -> bool:
	return _pulled_body != null


func _player_on_rigid_body() -> bool:
	var player := get_parent()
	if player != null and player.has_method("is_on_rigid_body"):
		return bool(player.call("is_on_rigid_body"))
	return false


func handle_input(event: InputEvent) -> bool:
	if event.is_action_pressed("ui_cancel"):
		_pull_requested = false
		_release_pull()
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return true
	if event is InputEventMouseButton:
		return _handle_mouse_button(event as InputEventMouseButton)
	return false


func _handle_mouse_button(event: InputEventMouseButton) -> bool:
	if event.button_index == MOUSE_BUTTON_LEFT:
		return _handle_left_button(event)
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		return true
	return false


func _handle_left_button(event: InputEventMouseButton) -> bool:
	if event.pressed:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_pull_requested = true
	else:
		_pull_requested = false
		_release_pull()
	return true


func _try_start_pull() -> void:
	if _pulled_body != null:
		return
	if _player_on_rigid_body():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return

	var center := get_viewport().get_visible_rect().size * 0.5
	var from := camera.project_ray_origin(center)
	var direction := camera.project_ray_normal(center)
	var to := from + direction * pull_range
	var exclude: Array[RID] = []
	var player := get_parent() as CollisionObject3D
	if player != null:
		exclude.append(player.get_rid())

	var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return

	var body := hit.get("collider") as RigidBody3D
	if body == null or not body.is_in_group("physics_box"):
		return

	_pulled_body = body
	_saved_gravity_scale = body.gravity_scale
	body.gravity_scale = 0.0
	# Preserve existing momentum when grabbing; rotation is handled by physics.
	body.sleeping = false


func _physics_process(delta: float) -> void:
	if _pull_requested:
		_pull_requested = false
		_try_start_pull()

	if _pulled_body == null:
		return
	if not is_instance_valid(_pulled_body):
		_pulled_body = null
		return
	if _player_on_rigid_body():
		_release_pull()
		return
	if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
		_release_pull()
		return

	var camera := get_viewport().get_camera_3d()
	if camera == null:
		_release_pull()
		return

	var body_position := _pulled_body.global_position
	if camera.global_position.distance_to(body_position) > pull_range:
		_release_pull()
		return

	var target := camera.global_position - camera.global_transform.basis.z * hold_distance
	target.y = maxf(target.y, min_pull_height)
	var offset := target - body_position
	var distance := offset.length()
	var desired_velocity := Vector3.ZERO
	if distance > 0.001:
		# Farther from the crosshair's hold point means a faster pull.
		var speed := minf(distance * pull_stiffness, max_pull_speed)
		desired_velocity = offset / distance * speed

	var weight := clampf(delta * pull_response, 0.0, 1.0)
	var velocity_error := desired_velocity - _pulled_body.linear_velocity
	# A central impulse pulls without inventing torque or erasing angular momentum.
	_pulled_body.sleeping = false
	_pulled_body.apply_central_impulse(velocity_error * _pulled_body.mass * weight)


func _release_pull() -> void:
	if _pulled_body == null:
		return
	if is_instance_valid(_pulled_body):
		var body := _pulled_body
		body.gravity_scale = _saved_gravity_scale
		# Keep both velocities: releasing is a throw, not a stop.
		body.sleeping = false
	_pulled_body = null


func _create_crosshair() -> void:
	_crosshair_layer = CanvasLayer.new()
	_crosshair_layer.layer = 10
	add_child(_crosshair_layer)
	var crosshair := CrosshairScript.new() as Control
	_crosshair_layer.add_child(crosshair)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
