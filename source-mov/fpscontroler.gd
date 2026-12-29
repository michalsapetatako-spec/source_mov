extends CharacterBody3D

@export var look_sensitivity: float = 0.001

@export_group("Movement")
@export var Walk_speed := 7.0
@export var Sprint_speed := 9.0
@export var jump_velocity := 6.0
@export var AutoBhop := true

@export_group("Ground")
@export var ground_accel := 14.0
@export var ground_decel := 10.0
@export var ground_friction := 6.0

@export_group("Air")
@export var air_cap := 0.85
@export var air_accel := 800.0

@export_group("Bunnyhopping")
@export var sv_enablebunnyhopping := true
@export var sv_maxspeed := 0.0
@export var sv_maxspeed_scale := 1.0
@export var sv_maxvelocity := 80.0

@export_group("Sliding")
@export var slide_enabled := true
@export var slide_min_speed := 5.0
@export var slide_min_slope_angle := 8.0
@export var slide_end_speed := 3.0
@export var slide_boost := 1.2
@export var slide_friction := 4.0
@export var slide_max_speed := 0.0
@export var slide_exit_grace := 0.15
@export var slide_turn_rate := 2.0
@export var slide_slope_scale := 15.0
@export var stick_to_slope := false
@export var stick_force := 10.0
@export var stick_snap_length := 0.8
@export var slide_air_grace := 0.25

@export_group("Wall Jump")
@export var wall_jump_enabled := true
@export var wall_jump_vertical := 6.5
@export var wall_jump_push := 7.5
@export var wall_jump_grace := 0.12
@export var wall_jump_cooldown := 0.5
@export var wall_jump_lockout := 0.2

@export_group("Crouch")
@export var crouch_height := 1.2
@export var crouch_head_drop := 0.45
@export var crouch_speed_scale := 0.5

@export_group("Physics Push")
@export var push_rigid_bodies := true
@export var push_strength := 3.0
@export var push_max_dv := 0.8
@export var push_max_speed := 4.0
@export var push_min_speed := 0.5

@export_group("Debug")
@export var debug_physics := false

@export_group("Audio")
@export var jump_sound: AudioStream
@export var land_sound: AudioStream
@export var pitch_jitter := 0.06
@export var sfx_volume_db := 0.0
@export var land_min_impact := 3.0
@export var land_reference_speed := 12.0

const HEADBOB_MOVE_AMOUT = 0.06
const HEADBOB_FREQUENCY = 2.4
var HEADBOB_TIME := 0.0

var wish_dir := Vector3.ZERO
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _jump_this_tick := false

var _sliding := false
var _slide_air_time := 0.0
var _slide_low_time := 0.0
var _debug_timer := 0.0
var _wall_normal := Vector3.ZERO
var _last_pre_move_velocity := Vector3.ZERO
var _wall_grace_left := 0.0
var _wall_jump_cd_left := 0.0
var _wall_jump_this_tick := false
var _wall_jump_lockout_left := 0.0
var _crouched := false
var _shape: CollisionShape3D = null
var _capsule: CapsuleShape3D = null
var _shape_standing_y := 0.0
var _standing_height := 0.0
var _head: Node3D = null
var _head_standing_y := 0.0
var _jump_player: AudioStreamPlayer = null
var _land_player: AudioStreamPlayer = null
var _box_puller: Node = null
var _katana: Node = null


func get_move_speed() -> float:
	var speed: float = Sprint_speed if Input.is_action_pressed("sprint") else Walk_speed
	if _crouched:
		speed *= crouch_speed_scale
	return speed


func _ready() -> void:
	add_to_group("player")
	_box_puller = get_node_or_null("BoxPuller")
	_katana = get_node_or_null("Head/Camera3D/Katana")
	var settings := get_node_or_null("/root/GameSettings")
	if settings != null:
		look_sensitivity = float(settings.get("look_sensitivity"))
	for child in %WorldModel.find_children("*", "VisualInstance3D"):
		child.set_layer_mask_value(1, false)
		child.set_layer_mask_value(2, true)

	_shape = _find_shape()
	if _shape != null and _shape.shape is CapsuleShape3D:
		_shape.shape = _shape.shape.duplicate()
		_capsule = _shape.shape as CapsuleShape3D
		_standing_height = _capsule.height
		_shape_standing_y = _shape.position.y
	_head = _find_head()
	if _head != null:
		_head_standing_y = _head.position.y
	_ensure_crouch_action()
	_setup_audio()
	if stick_to_slope:
		floor_snap_length = maxf(floor_snap_length, stick_snap_length)
		floor_stop_on_slope = false


func _find_shape() -> CollisionShape3D:
	var found := find_children("*", "CollisionShape3D", true, false)
	if found.is_empty():
		return null
	return found[0] as CollisionShape3D


func _find_head() -> Node3D:
	var unique := get_node_or_null("%Head")
	if unique is Node3D:
		return unique as Node3D
	var found := find_children("Head", "Node3D", true, false)
	if found.is_empty():
		return null
	return found[0] as Node3D


func _ensure_crouch_action() -> void:
	if InputMap.has_action("crouch"):
		return
	InputMap.add_action("crouch")
	for key in [KEY_CTRL, KEY_C]:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event("crouch", ev)


func _setup_audio() -> void:
	_jump_player = _make_audio_player("JumpSound")
	_land_player = _make_audio_player("LandSound")


func _make_audio_player(player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = &"Master"
	player.max_polyphony = 4
	add_child(player)
	return player


func _play_sound(player: AudioStreamPlayer, stream: AudioStream, extra_db: float = 0.0) -> void:
	if player == null or stream == null:
		return
	player.stream = stream
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.volume_db = sfx_volume_db + extra_db
	player.play()


func _unhandled_input(event) -> void:
	if _katana != null and _katana.has_method("handle_input"):
		if bool(_katana.call(&"handle_input", event)):
			return
	if _box_puller != null and bool(_box_puller.call(&"handle_input", event)):
		return

	if event.is_action_pressed("ui_cancel"):
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseMotion:
			rotate_y(-event.relative.x * look_sensitivity)
			%Camera3D.rotate_x(-event.relative.y * look_sensitivity)
			%Camera3D.rotation.x = clamp(%Camera3D.rotation.x, deg_to_rad(-90), deg_to_rad(90))


func _headbob_effect(delta: float) -> void:
	HEADBOB_TIME += delta * self.velocity.length()
	%Camera3D.transform.origin = Vector3(
		cos(HEADBOB_TIME * HEADBOB_FREQUENCY * 0.5) * HEADBOB_MOVE_AMOUT,
		sin(HEADBOB_TIME * HEADBOB_FREQUENCY) * HEADBOB_MOVE_AMOUT,
		0
	)


func _process(_delta: float) -> void:
	pass


func _bhop_speed_cap() -> float:
	var base: float = sv_maxspeed if sv_maxspeed > 0.0 else get_move_speed()
	return base * sv_maxspeed_scale


func _horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func _clamp_horizontal_speed(max_speed: float) -> void:
	if max_speed <= 0.0:
		return
	var speed: float = _horizontal_speed()
	if speed > max_speed:
		var factor: float = max_speed / speed
		velocity.x *= factor
		velocity.z *= factor


func _air_accelerate(wishdir: Vector3, wishspeed: float, accel: float, delta: float) -> void:
	var wishspd: float = minf(wishspeed, air_cap)
	var current: float = velocity.dot(wishdir)
	var addspeed: float = wishspd - current
	if addspeed <= 0.0:
		return
	var accelspeed: float = accel * wishspeed * delta
	accelspeed = minf(accelspeed, addspeed)
	velocity += accelspeed * wishdir


func clip_velocity(normal: Vector3, overbounce: float, _delta: float) -> void:
	var backoff: float = self.velocity.dot(normal) * overbounce
	if backoff >= 0:
		return
	var change: Vector3 = normal * backoff
	self.velocity -= change
	var adjust: float = self.velocity.dot(normal)
	if adjust < 0.0:
		self.velocity -= normal * adjust


func is_surface_too_steep(normal: Vector3) -> bool:
	var max_slope_ang_dot: float = Vector3(0, 1, 0).rotated(Vector3(1.0, 0, 0), self.floor_max_angle).dot(Vector3(0, 1, 0))
	if normal.dot(Vector3(0, 1, 0)) < max_slope_ang_dot:
		return true
	return false


func _set_crouched(value: bool) -> void:
	if value == _crouched:
		return
	if not value and not _can_stand_up():
		return
	_crouched = value
	if _capsule != null and _shape != null:
		var target := crouch_height if value else _standing_height
		target = maxf(target, _capsule.radius * 2.0)
		_capsule.height = target
		_shape.position.y = _shape_standing_y - (_standing_height - target) * 0.5
	if _head != null:
		_head.position.y = _head_standing_y - (crouch_head_drop if value else 0.0)


func _can_stand_up() -> bool:
	if _shape == null:
		return true
	var rise: float = _standing_height - crouch_height
	if rise <= 0.0:
		return true
	return not test_move(global_transform, Vector3.UP * rise)


func _slope_angle_deg() -> float:
	if not is_on_floor():
		return 0.0
	return rad_to_deg(acos(clampf(get_floor_normal().y, -1.0, 1.0)))


func _on_steep_slope() -> bool:
	return _slope_angle_deg() >= slide_min_slope_angle


func _can_start_slide() -> bool:
	if not is_on_floor():
		return false
	if _horizontal_speed() >= slide_min_speed:
		return true
	return _on_steep_slope()


func _debug_tick(delta: float) -> void:
	if not debug_physics:
		return
	_debug_timer += delta
	if _debug_timer < 0.5:
		return
	_debug_timer = 0.0
	var theta: float = deg_to_rad(_slope_angle_deg())
	var slope_push: float = _gravity * slide_slope_scale * sin(theta) * cos(theta)
	print("floor=%s wall=%s crouch=%s speed=%.2f angle=%.1f sliding=%s push=%.1f friction=%.1f grace=%.2f cd=%.2f" % [
		is_on_floor(),
		is_on_wall(),
		Input.is_action_pressed("crouch"),
		_horizontal_speed(),
		_slope_angle_deg(),
		_sliding,
		slope_push,
		slide_friction,
		_wall_grace_left,
		_wall_jump_cd_left
	])


func _start_slide() -> void:
	_sliding = true
	_slide_low_time = 0.0
	_set_crouched(true)
	var speed: float = _horizontal_speed()
	if speed > 0.0:
		velocity.x *= slide_boost
		velocity.z *= slide_boost


func _end_slide() -> void:
	_sliding = false
	_slide_air_time = 0.0
	_slide_low_time = 0.0


func _moving_downhill() -> bool:
	if not is_on_floor():
		return false
	var n: Vector3 = get_floor_normal()
	var down: Vector3 = Vector3(n.x, 0.0, n.z)
	if down.length_squared() < 0.0001:
		return false
	var flat_vel: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	return flat_vel.dot(down) > 0.0


func _handle_slide_physics(delta: float) -> void:
	var speed_before: float = self.velocity.length()
	var normal: Vector3 = get_floor_normal()

	var flat_speed: float = _horizontal_speed()
	var wish_flat: Vector3 = Vector3(wish_dir.x, 0.0, wish_dir.z)
	if flat_speed > 0.01 and wish_flat.length_squared() > 0.0001:
		var current_dir: Vector3 = Vector3(velocity.x, 0.0, velocity.z) / flat_speed
		var turn: float = current_dir.signed_angle_to(wish_flat.normalized(), Vector3.UP)
		turn = clampf(turn, -slide_turn_rate * delta, slide_turn_rate * delta)
		var new_dir: Vector3 = current_dir.rotated(Vector3.UP, turn)
		velocity.x = new_dir.x * flat_speed
		velocity.z = new_dir.z * flat_speed

	var gravity_vector: Vector3 = Vector3.DOWN * _gravity
	var downhill: Vector3 = gravity_vector - normal * gravity_vector.dot(normal)
	velocity += downhill * delta * slide_slope_scale

	var speed: float = _horizontal_speed()
	var new_speed: float = maxf(speed - slide_friction * delta, 0.0)
	if speed > 0.0:
		var factor: float = new_speed / speed
		velocity.x *= factor
		velocity.z *= factor

	if stick_to_slope:
		velocity = velocity.slide(normal)
		velocity -= normal * stick_force * delta

	if slide_max_speed > 0.0:
		_clamp_horizontal_speed(slide_max_speed)

	if not _moving_downhill():
		var speed_after: float = self.velocity.length()
		if speed_after > speed_before and speed_before > 0.0:
			self.velocity *= speed_before / speed_after

	_headbob_effect(delta)

	if new_speed < slide_end_speed and not _on_steep_slope():
		_slide_low_time += delta
		if _slide_low_time > slide_exit_grace:
			_end_slide()
	else:
		_slide_low_time = 0.0


func _push_rigid_bodies(push_velocity: Vector3, _delta: float) -> void:
	if not push_rigid_bodies:
		return
	if _box_puller != null and bool(_box_puller.call(&"is_pulling")):
		return
	var flat: Vector3 = Vector3(push_velocity.x, 0.0, push_velocity.z)
	var speed: float = flat.length()
	if speed < push_min_speed:
		return
	for i in get_slide_collision_count():
		var col: KinematicCollision3D = get_slide_collision(i)
		var body: Object = col.get_collider()
		if not (body is RigidBody3D):
			continue
		var rb := body as RigidBody3D
		var push_dir: Vector3 = -col.get_normal()
		push_dir.y = 0.0
		if push_dir.length_squared() < 0.0001:
			continue
		push_dir = push_dir.normalized()
		if push_dir.dot(flat) <= 0.0:
			continue
		var push_speed := minf(speed * push_strength, push_max_speed)
		var current_push_speed := rb.linear_velocity.dot(push_dir)
		if current_push_speed >= push_speed:
			continue
		var dv := minf(push_speed - current_push_speed, push_max_dv)
		rb.sleeping = false
		rb.apply_central_impulse(push_dir * dv * rb.mass)
		if debug_physics:
			print("push %s dv=%.3f speed=%.2f" % [rb.name, dv, speed])


func _try_wall_jump(jump_pressed: bool) -> bool:
	if not wall_jump_enabled or not jump_pressed:
		return false
	if _wall_jump_cd_left > 0.0 or _wall_grace_left <= 0.0:
		return false
	var n: Vector3 = _wall_normal
	if n.length_squared() < 0.01:
		return false
	if absf(n.y) > 0.7:
		return false
	_end_slide()
	var jump_velocity := velocity
	if _last_pre_move_velocity.length_squared() > 0.0001:
		jump_velocity = _last_pre_move_velocity
	var horizontal_speed := Vector2(jump_velocity.x, jump_velocity.z).length()
	var wall_normal := Vector3(n.x, 0.0, n.z).normalized()
	var horizontal_velocity := Vector3(jump_velocity.x, 0.0, jump_velocity.z)
	var tangent := horizontal_velocity - wall_normal * horizontal_velocity.dot(wall_normal)
	var jump_horizontal := tangent + wall_normal * wall_jump_push
	if horizontal_speed > 0.001:
		# Redirect the existing horizontal momentum instead of damping or capping it.
		if jump_horizontal.length_squared() > 0.0001:
			jump_horizontal = jump_horizontal.normalized() * horizontal_speed
		else:
			jump_horizontal = wall_normal * horizontal_speed
	velocity = jump_horizontal
	velocity.y = maxf(wall_jump_vertical, jump_velocity.y)
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	_wall_jump_cd_left = wall_jump_cooldown
	_wall_jump_lockout_left = wall_jump_lockout
	_wall_grace_left = 0.0
	_jump_this_tick = true
	_wall_jump_this_tick = true
	_play_sound(_jump_player, jump_sound)
	return true


func _handle_air_physics(delta: float) -> void:
	self.velocity.y -= _gravity * delta

	var air_wish: Vector3 = wish_dir
	if _wall_jump_lockout_left > 0.0 and _wall_normal.length_squared() > 0.01:
		air_wish -= _wall_normal * air_wish.dot(_wall_normal)
		var into_wall: float = self.velocity.dot(_wall_normal)
		if into_wall < 0.0:
			self.velocity -= _wall_normal * into_wall

	_air_accelerate(air_wish, get_move_speed(), air_accel, delta)

	if not sv_enablebunnyhopping:
		_clamp_horizontal_speed(_bhop_speed_cap())

	if is_on_wall():
		if is_surface_too_steep(get_wall_normal()):
			self.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		else:
			self.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
		clip_velocity(get_wall_normal(), 1, delta)


func _handle_ground_physics(delta: float) -> void:
	var wishspeed: float = get_move_speed()
	var cur_speed_in_wish_dir: float = self.velocity.dot(wish_dir)
	var add_speed_till_cap: float = wishspeed - cur_speed_in_wish_dir
	if add_speed_till_cap > 0:
		var accel_speed: float = ground_accel * delta * wishspeed
		accel_speed = minf(accel_speed, add_speed_till_cap)
		self.velocity += accel_speed * wish_dir

	if not _jump_this_tick:
		var speed: float = _horizontal_speed()
		var control: float = maxf(speed, ground_decel)
		var drop: float = control * ground_friction * delta
		var new_speed: float = maxf(speed - drop, 0.0)
		if speed > 0.0:
			var factor: float = new_speed / speed
			velocity.x *= factor
			velocity.z *= factor

	_headbob_effect(delta)


func is_on_rigid_body() -> bool:
	if not is_on_floor():
		return false
	var floor_threshold := cos(floor_max_angle)
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if collision.get_normal().dot(up_direction) >= floor_threshold:
			return collision.get_collider() is RigidBody3D
	return false


func _physics_process(delta: float) -> void:
	var input_dir = Input.get_vector("left", "right", "up", "down").normalized()
	wish_dir = self.global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)
	wish_dir.y = 0.0

	_debug_tick(delta)

	var was_on_floor: bool = is_on_floor()
	var crouching: bool = Input.is_action_pressed("crouch")
	var jump_just_pressed := Input.is_action_just_pressed("jump")
	var jump_held := Input.is_action_pressed("jump")
	# Held jump must not repeatedly launch the player from a rigid body.
	var on_rigid_body := is_on_rigid_body()
	var jump_pressed := jump_just_pressed or (AutoBhop and jump_held and not on_rigid_body)

	_jump_this_tick = false
	_wall_jump_this_tick = false
	_wall_grace_left = maxf(_wall_grace_left - delta, 0.0)
	_wall_jump_cd_left = maxf(_wall_jump_cd_left - delta, 0.0)
	_wall_jump_lockout_left = maxf(_wall_jump_lockout_left - delta, 0.0)

	var wall_hit_normal: Vector3 = Vector3.ZERO
	if is_on_wall():
		wall_hit_normal = get_wall_normal()
	if wall_hit_normal.length_squared() < 0.01:
		for i in get_slide_collision_count():
			var hit: KinematicCollision3D = get_slide_collision(i)
			var hit_normal: Vector3 = hit.get_normal()
			if absf(hit_normal.y) < 0.7:
				wall_hit_normal = hit_normal
				break
	if wall_hit_normal.length_squared() > 0.01:
		_wall_normal = wall_hit_normal
		_wall_grace_left = wall_jump_grace

	if is_on_floor():
		motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED

		if jump_pressed:
			_end_slide()
			self.velocity.y = jump_velocity
			_jump_this_tick = true
			_play_sound(_jump_player, jump_sound)

		if slide_enabled and not _sliding and not _jump_this_tick and crouching:
			if _can_start_slide():
				_start_slide()

		if _sliding and (not crouching or _jump_this_tick):
			_end_slide()

		_set_crouched(_sliding or crouching)
		_slide_air_time = 0.0

		if _sliding:
			_handle_slide_physics(delta)
		else:
			_handle_ground_physics(delta)
	else:
		_try_wall_jump(jump_pressed)

		if _sliding and not _wall_jump_this_tick:
			_slide_air_time += delta
			if not crouching or _slide_air_time > slide_air_grace:
				_end_slide()

		_set_crouched(_sliding or crouching)

		if not _wall_jump_this_tick:
			_handle_air_physics(delta)

	var falling_speed: float = self.velocity.y
	var total: float = self.velocity.length()
	if sv_maxvelocity > 0.0 and total > sv_maxvelocity:
		self.velocity *= sv_maxvelocity / total

	var pre_move_velocity: Vector3 = self.velocity
	# Keep the pre-collision velocity for a wall jump on the next physics tick.
	_last_pre_move_velocity = pre_move_velocity
	move_and_slide()
	_push_rigid_bodies(pre_move_velocity, delta)

	if stick_to_slope and not _jump_this_tick and is_on_floor():
		apply_floor_snap()

	if not was_on_floor and is_on_floor():
		var impact: float = absf(falling_speed)
		if impact >= land_min_impact:
			var gain: float = clampf(impact / land_reference_speed, 0.25, 1.0)
			_play_sound(_land_player, land_sound, linear_to_db(gain))
