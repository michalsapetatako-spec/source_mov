extends Node3D

@export var drag_range := 12.0
@export var drag_follow_speed := 14.0
@export var drag_height_step := 0.35
@export var min_drag_height := 0.5
@export var max_drag_height := 12.0

var _dragged_body: RigidBody3D = null
var _drag_requested := false
var _drag_plane_normal := Vector3.FORWARD
var _drag_plane_point := Vector3.ZERO
var _drag_offset := Vector3.ZERO
var _drag_target := Vector3.ZERO
var _drag_height_offset := 0.0
var _saved_freeze := false
var _saved_freeze_mode: int = RigidBody3D.FREEZE_MODE_STATIC
var _saved_gravity_scale := 1.0


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _exit_tree() -> void:
	_release_drag()


func is_dragging() -> bool:
	return _dragged_body != null


func handle_input(event: InputEvent) -> bool:
	if event is InputEventKey and _handle_key_input(event as InputEventKey):
		return true
	if event.is_action_pressed("ui_cancel"):
		_drag_requested = false
		_release_drag()
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return true
	if event is InputEventMouseButton:
		return _handle_mouse_button(event as InputEventMouseButton)
	if event is InputEventMouseMotion:
		return Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE
	return false


func _handle_key_input(event: InputEventKey) -> bool:
	if not event.pressed or event.echo:
		return false
	var is_tab := event.keycode == KEY_TAB
	is_tab = is_tab or event.physical_keycode == KEY_TAB
	if not is_tab:
		return false
	_drag_requested = false
	_release_drag()
	_set_cursor_visible(Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE)
	return true


func _handle_mouse_button(event: InputEventMouseButton) -> bool:
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_drag_requested = false
		_release_drag()
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		return true
	if event.button_index == MOUSE_BUTTON_LEFT:
		return _handle_left_button(event)
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return _handle_wheel(event)
	return false


func _handle_left_button(event: InputEventMouseButton) -> bool:
	if not event.pressed:
		_drag_requested = false
		_release_drag()
		return true
	if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
		return false
	if _dragged_body != null:
		_release_drag()
	else:
		_drag_requested = true
	return true


func _handle_wheel(event: InputEventMouseButton) -> bool:
	if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
		return false
	if _dragged_body != null:
		var direction := 1.0
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			direction = -1.0
		_drag_height_offset += direction * drag_height_step
		var min_offset := min_drag_height - _drag_plane_point.y
		var max_offset := max_drag_height - _drag_plane_point.y
		_drag_height_offset = clampf(_drag_height_offset, min_offset, max_offset)
	return true


func _set_cursor_visible(value: bool) -> void:
	if value:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _try_start_drag(screen_position: Vector2) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return

	var from := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	var to := from + direction * drag_range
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

	_dragged_body = body
	_drag_plane_normal = camera.global_transform.basis.z.normalized()
	_drag_plane_point = body.global_position
	_drag_height_offset = 0.0
	_drag_offset = body.global_position - _plane_point(screen_position)
	_drag_target = body.global_position

	_saved_freeze = body.freeze
	_saved_freeze_mode = body.freeze_mode
	_saved_gravity_scale = body.gravity_scale
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.freeze = true


func _plane_point(screen_position: Vector2) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return _drag_plane_point

	var origin := camera.project_ray_origin(screen_position)
	var direction := camera.project_ray_normal(screen_position)
	var denominator := direction.dot(_drag_plane_normal)
	if absf(denominator) < 0.0001:
		return _drag_plane_point

	var distance := (_drag_plane_point - origin).dot(_drag_plane_normal) / denominator
	if distance < 0.0:
		return _drag_plane_point
	return origin + direction * distance


func _physics_process(delta: float) -> void:
	if _drag_requested:
		_drag_requested = false
		_try_start_drag(get_viewport().get_mouse_position())

	if _dragged_body == null:
		return
	if not is_instance_valid(_dragged_body):
		_dragged_body = null
		return
	if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
		_release_drag()
		return

	var camera := get_viewport().get_camera_3d()
	if camera == null:
		_release_drag()
		return

	var point := _plane_point(get_viewport().get_mouse_position())
	_drag_target = point + _drag_offset + Vector3.UP * _drag_height_offset
	var from_camera := _drag_target - camera.global_position
	if from_camera.length() > drag_range:
		_drag_target = camera.global_position + from_camera.normalized() * drag_range
	_drag_target.y = clampf(_drag_target.y, min_drag_height, max_drag_height)

	var weight := clampf(delta * drag_follow_speed, 0.0, 1.0)
	_dragged_body.global_position = _dragged_body.global_position.lerp(_drag_target, weight)


func _release_drag() -> void:
	if _dragged_body == null:
		return
	if is_instance_valid(_dragged_body):
		var body := _dragged_body
		body.freeze = false
		body.freeze_mode = _saved_freeze_mode
		body.gravity_scale = _saved_gravity_scale
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.sleeping = false
		body.freeze = _saved_freeze
	_dragged_body = null
