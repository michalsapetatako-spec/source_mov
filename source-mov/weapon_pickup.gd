extends Node3D

@export_group("Weapon")
@export var weapon_name := "katana"
@export var held_offset := Vector3.ZERO
@export var held_rotation_degrees := Vector3.ZERO

@export_group("In World")
@export var prompt_text := "E"
@export var prompt_height := 0.5
@export var spin_in_world := false
@export var spin_speed := 0.6

@export_group("Swing")
@export var swing_range := 2.4
@export var swing_impulse := 9.0
@export var damage := 25.0
@export var attack_cooldown := 0.40

@export_group("Slash")
@export var slash_duration := 0.24
@export var windup_share := 0.20
@export var follow_share := 0.26
@export var follow_degrees := 14.0
@export var return_time := 0.35
@export var slash_arc_degrees := 40.0
@export var slash_start_angle := 10.0
@export var slash_travel := Vector3(-0.45, -0.12, -0.06)
@export var slash_depth := 0.06
@export var slash_axis := Vector3(0.0, 0.0, 1.0)
@export var slash_edge_lead := 0.0
@export var mirror_next_swing := false
@export var hit_at := 0.62

@export_group("Game Juice")
@export var fov_punch := 4.0
@export var hitstop_time := 0.05
@export var hitstop_scale := 0.05
@export var spark_enabled := true
@export var spark_color := Color(1.0, 0.82, 0.42)
@export var spark_amount := 20

@export_group("Impact")
@export var impact_enabled := true
@export var impact_core_color := Color(1.0, 0.97, 0.9, 1.0)
@export var impact_glow_color := Color(1.0, 0.58, 0.22, 0.55)
@export var impact_streak_length := 1.1
@export var impact_streak_width := 0.055
@export var impact_streak_time := 0.17

@export_group("Throw")
@export var throw_speed := 20.0
@export var throw_gravity := 16.0
@export var throw_spin_speed := 900.0
@export var stick_time := 0.8
@export var spawn_distance := 0.7

@export_group("Sound")
@export var swing_sound: AudioStream
@export var hit_sound: AudioStream
@export var throw_sound: AudioStream
@export var stick_sound: AudioStream
@export var pickup_sound: AudioStream
@export var sound_volume_db := 0.0
@export var sound_folder := "res://audio/set_mc"

var held := false
var _prompt: Label3D = null
var _cooldown := 0.0
var _swinging := false
var _swing_progress := 0.0
var _hit_done := false
var _swing_origin := Transform3D.IDENTITY
var _axis_local := Vector3.RIGHT
var _turn := 0.7
var _pivot_off := Vector3.ZERO
var _recovering := false
var _recover_progress := 0.0
var _recovery_from := Transform3D.IDENTITY
var _mirror := false
var _rest_transform := Transform3D.IDENTITY
var _flying := false
var _fly_velocity := Vector3.ZERO
var _owner_rid := RID()
var _spark: CPUParticles3D = null
var _players: Array[AudioStreamPlayer] = []
var _hitstop_active := false
var _fov_tween: Tween = null


func _ready() -> void:
	add_to_group("pickup")
	_make_prompt()
	_auto_load_sounds()
	_make_sounds()
	_make_spark()


func _exit_tree() -> void:
	if _hitstop_active:
		Engine.time_scale = 1.0
		_hitstop_active = false


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)

	if _flying:
		_process_flight(delta)
		return

	if held:
		if _swinging:
			_process_swing(delta)
		elif _recovering:
			_process_recover(delta)
		return

	if spin_in_world:
		rotate_y(spin_speed * delta)
	if _prompt != null:
		_prompt.global_position = global_position + Vector3.UP * prompt_height


func set_prompt(value: bool) -> void:
	if _prompt != null:
		_prompt.visible = value


func get_weapon_name() -> String:
	return weapon_name


func is_busy() -> bool:
	return _flying


func be_held(hand: Node3D) -> void:
	held = true
	_flying = false
	_swinging = false
	remove_from_group("pickup")
	set_prompt(false)
	_kill_swing()
	reparent(hand, false)
	_rest_transform = Transform3D(_held_basis(), held_offset)
	_swing_origin = _rest_transform
	_prepare_swing()
	transform = _rest_transform
	visible = true
	_play(pickup_sound, 0.0, 1.05)


func be_dropped(world: Node, drop_position: Vector3) -> void:
	held = false
	_flying = false
	_swinging = false
	_kill_swing()
	reparent(world, false)
	transform = Transform3D(Basis.from_euler(Vector3(0.0, rotation.y, deg_to_rad(-75.0))), drop_position)
	if _prompt != null:
		_prompt.visible = false
	visible = true
	add_to_group("pickup")


func swing() -> bool:
	if not held or _flying or _swinging or _cooldown > 0.0:
		return false
	_cooldown = attack_cooldown
	_swinging = true
	_recovering = false
	_recover_progress = 0.0
	_swing_origin = transform
	_prepare_swing()
	_swing_progress = 0.0
	_hit_done = false
	if mirror_next_swing:
		_mirror = not _mirror
	_play(swing_sound, 0.0, randf_range(0.94, 1.08))
	_punch_fov()
	return true


func _process_swing(delta: float) -> void:
	_swing_progress += delta / maxf(slash_duration, 0.05)
	if _swing_progress >= 1.0:
		_begin_recovery()
		return
	transform = _slash_transform(_swing_progress)
	if not _hit_done and _swing_progress >= hit_at:
		_hit_done = true
		_hit_scan()


func _begin_recovery() -> void:
	_swinging = false
	_hit_done = false
	_swing_progress = 0.0
	_recover_progress = 0.0
	_recovery_from = transform
	_recovering = return_time > 0.0
	if not _recovering:
		transform = _rest_transform


func _process_recover(delta: float) -> void:
	_recover_progress += delta / maxf(return_time, 0.02)
	var k: float = _ease_smooth(clampf(_recover_progress, 0.0, 1.0))
	transform = _blend(_recovery_from, _rest_transform, k)
	if _recover_progress >= 1.0:
		_recovering = false
		_recover_progress = 0.0
		transform = _rest_transform


func _slash_transform(progress: float) -> Transform3D:
	var wind: float = clampf(windup_share, 0.02, 0.6)
	var strike_span: float = _strike_span()
	var p: float = clampf(progress, 0.0, 1.0)

	if p < wind:
		var pull: float = _ease_smooth(p / wind)
		return _blend(_swing_origin, _arc_transform(0.0), pull)

	if p < wind + strike_span:
		var u: float = (p - wind) / strike_span
		return _arc_transform(u * u)

	var t: float = clampf((p - wind - strike_span) / maxf(1.0 - wind - strike_span, 0.01), 0.0, 1.0)
	var fade: float = 1.0 - pow(1.0 - t, _follow_power())
	return _arc_transform(1.0 + (_arc_end_u() - 1.0) * fade)


func _strike_span() -> float:
	var wind: float = clampf(windup_share, 0.02, 0.6)
	var follow: float = clampf(follow_share, 0.02, 0.6)
	return maxf(1.0 - wind - follow, 0.05)


func _follow_power() -> float:
	var follow: float = clampf(follow_share, 0.02, 0.6)
	if follow_degrees <= 0.01:
		return 4.0
	var power: float = 2.0 * slash_arc_degrees * follow / (_strike_span() * follow_degrees)
	return clampf(power, 1.05, 8.0)


func _arc_end_u() -> float:
	return 1.0 + follow_degrees / maxf(slash_arc_degrees, 1.0)


func _prepare_swing() -> void:
	var axis: Vector3 = slash_axis.normalized()
	if axis.length() < 0.5:
		axis = Vector3(0.0, 0.0, 1.0)
	_axis_local = axis

	_turn = deg_to_rad(clampf(absf(slash_arc_degrees), 2.0, 170.0))
	var flat: Vector3 = Vector3(slash_travel.x, slash_travel.y, 0.0)
	if flat.length() < 0.01:
		flat = Vector3(-0.45, -0.12, 0.0)

	var reach: float = flat.length() / _turn
	var arm: Vector3 = flat.normalized().cross(axis)
	if arm.length() < 0.001:
		arm = Vector3(0.0, 1.0, 0.0)
	_pivot_off = -arm.normalized() * reach


func _arc_transform(u: float) -> Transform3D:
	var travel: float = maxf(u, 0.0)
	var bubble: float = sin(PI * clampf(u, 0.0, 1.0))

	var sweep: float = _turn * travel - deg_to_rad(slash_start_angle)
	var spin: Basis = Basis(_axis_local, sweep)
	var offset: Vector3 = _pivot_off
	var dir: float = 1.0
	if _mirror:
		var reflect: Basis = Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 1.0))
		spin = reflect * spin * reflect
		offset = reflect * offset
		dir = -1.0

	var grip: Vector3 = _swing_origin.origin
	var pivot: Vector3 = grip + offset
	var placed: Vector3 = pivot + spin * (grip - pivot)
	placed += _swing_origin.basis * Vector3(0.0, 0.0, -slash_depth) * bubble
	placed += _swing_origin.basis * Vector3(0.0, 0.0, slash_travel.z) * minf(travel, 1.0)

	var lead: Basis = Basis.IDENTITY
	if not is_zero_approx(slash_edge_lead):
		lead = Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(slash_edge_lead) * bubble * dir)

	return Transform3D(spin * _swing_origin.basis * lead, placed)


func _blend(from_pose: Transform3D, to_pose: Transform3D, k: float) -> Transform3D:
	var t: float = clampf(k, 0.0, 1.0)
	var qa: Quaternion = from_pose.basis.get_rotation_quaternion()
	var qb: Quaternion = to_pose.basis.get_rotation_quaternion()
	var turned: Basis = Basis(qa.slerp(qb, t))
	var sa: Vector3 = from_pose.basis.get_scale()
	var sb: Vector3 = to_pose.basis.get_scale()
	if not sa.is_equal_approx(sb):
		turned = turned.scaled(sa.lerp(sb, t))
	return Transform3D(turned, from_pose.origin.lerp(to_pose.origin, t))


func _ease_smooth(t: float) -> float:
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


func throw_from(camera: Camera3D, extra_velocity: Vector3) -> void:
	if not held or camera == null:
		return
	held = false
	_swinging = false
	_flying = true
	remove_from_group("pickup")
	_kill_swing()
	set_prompt(false)
	_owner_rid = _find_owner_rid(camera)

	var world: Node = get_tree().current_scene
	if world == null:
		world = get_tree().root
	reparent(world, false)

	var forward: Vector3 = -camera.global_transform.basis.z
	global_position = camera.global_position + forward * spawn_distance
	global_transform.basis = camera.global_transform.basis.orthonormalized()
	_fly_velocity = forward * throw_speed + extra_velocity
	_play(throw_sound, 0.0, randf_range(0.95, 1.08))


func _process_flight(delta: float) -> void:
	var step: Vector3 = _fly_velocity * delta
	var from: Vector3 = global_position
	var to: Vector3 = from + step

	var exclude: Array[RID] = []
	if _owner_rid.is_valid():
		exclude.append(_owner_rid)

	var query := PhysicsRayQueryParameters3D.create(from, to, 1, exclude)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_on_flight_hit(hit)
		return

	global_position = to
	_fly_velocity.y -= throw_gravity * delta
	rotate_object_local(Vector3.RIGHT, deg_to_rad(throw_spin_speed) * delta)


func _on_flight_hit(hit: Dictionary) -> void:
	_flying = false
	var point: Vector3 = hit.get("position", global_position)
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var speed: float = _fly_velocity.length()
	global_position = point - _fly_velocity.normalized() * 0.14
	_play(stick_sound, -2.0, randf_range(0.9, 1.1))
	_spawn_spark(point, normal)

	var collider: Object = hit.get("collider")
	var rb := collider as RigidBody3D
	if rb != null:
		var push: Vector3 = _fly_velocity.normalized() * minf(speed * 1.5, 40.0) * rb.mass
		rb.sleeping = false
		rb.apply_impulse(push, point - rb.global_position)
	if collider != null and collider.has_method("take_hit"):
		collider.call("take_hit", damage, _fly_velocity.normalized())

	get_tree().create_timer(stick_time).timeout.connect(_become_pickup)


func _become_pickup() -> void:
	if not is_instance_valid(self) or held or _flying:
		return
	add_to_group("pickup")
	if _prompt != null:
		_prompt.global_position = global_position + Vector3.UP * prompt_height


func _hit_scan() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var from: Vector3 = camera.global_position
	var to: Vector3 = from - camera.global_transform.basis.z * swing_range

	var exclude: Array[RID] = []
	if _owner_rid.is_valid():
		exclude.append(_owner_rid)
	var owner_rid := _find_owner_rid(camera)
	if owner_rid.is_valid() and not exclude.has(owner_rid):
		exclude.append(owner_rid)

	var query := PhysicsRayQueryParameters3D.create(from, to, 1, exclude)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return

	var point: Vector3 = hit.get("position", to)
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var collider: Object = hit.get("collider")

	_play(hit_sound, -1.0, randf_range(0.9, 1.12))
	_spawn_impact(point, normal, _cut_direction())
	_do_hitstop()

	var rb := collider as RigidBody3D
	if rb != null:
		var dir: Vector3 = (point - from).normalized()
		rb.sleeping = false
		rb.apply_impulse(dir * swing_impulse * rb.mass, point - rb.global_position)
	if collider != null and collider.has_method("take_hit"):
		collider.call("take_hit", damage, point - from)


func _held_basis() -> Basis:
	return Basis.from_euler(Vector3(
		deg_to_rad(held_rotation_degrees.x),
		deg_to_rad(held_rotation_degrees.y),
		deg_to_rad(held_rotation_degrees.z)
	))


func _find_owner_rid(camera: Camera3D) -> RID:
	var node: Node = camera
	while node != null:
		var body := node as CollisionObject3D
		if body != null:
			return body.get_rid()
		node = node.get_parent()
	return RID()


func _punch_fov() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or fov_punch <= 0.0:
		return
	var base_fov: float = camera.fov
	if _fov_tween != null and _fov_tween.is_valid():
		_fov_tween.kill()
	_fov_tween = create_tween()
	_fov_tween.set_trans(Tween.TRANS_QUAD)
	_fov_tween.tween_property(camera, "fov", base_fov + fov_punch, 0.05)
	_fov_tween.tween_property(camera, "fov", base_fov, 0.20)


func _do_hitstop() -> void:
	if hitstop_time <= 0.0 or _hitstop_active:
		return
	_hitstop_active = true
	Engine.time_scale = hitstop_scale
	get_tree().create_timer(hitstop_time, true, false, true).timeout.connect(_end_hitstop)


func _end_hitstop() -> void:
	Engine.time_scale = 1.0
	_hitstop_active = false


func _kill_swing() -> void:
	_swinging = false
	_recovering = false
	_hit_done = false
	_swing_progress = 0.0
	_recover_progress = 0.0
	_swing_origin = _rest_transform


func _make_prompt() -> void:
	_prompt = Label3D.new()
	_prompt.name = "Prompt"
	_prompt.text = "%s  %s" % [prompt_text, weapon_name]
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.font_size = 64
	_prompt.pixel_size = 0.0015
	_prompt.outline_size = 16
	_prompt.visible = false
	_prompt.top_level = true
	add_child(_prompt)


func _auto_load_sounds() -> void:
	if swing_sound == null:
		swing_sound = _try_load("swing.wav")
	if hit_sound == null:
		hit_sound = _try_load("hit.wav")
	if throw_sound == null:
		throw_sound = _try_load("throw.wav")
	if stick_sound == null:
		stick_sound = _try_load("stick.wav")
	if pickup_sound == null:
		pickup_sound = _try_load("pickup.wav")


func _try_load(file_name: String) -> AudioStream:
	var path: String = sound_folder.path_join(file_name)
	if ResourceLoader.exists(path):
		return load(path) as AudioStream
	return null


func _make_sounds() -> void:
	for i in 6:
		var player := AudioStreamPlayer.new()
		player.name = "Voice%d" % i
		player.max_polyphony = 2
		add_child(player)
		_players.append(player)


func _play(stream: AudioStream, extra_db: float = 0.0, pitch: float = 1.0) -> void:
	if stream == null or _players.is_empty():
		return
	for player in _players:
		if not player.playing:
			player.stream = stream
			player.pitch_scale = pitch
			player.volume_db = sound_volume_db + extra_db
			player.play()
			return
	var fallback: AudioStreamPlayer = _players[0]
	fallback.stream = stream
	fallback.pitch_scale = pitch
	fallback.volume_db = sound_volume_db + extra_db
	fallback.play()


func _make_spark() -> void:
	if not spark_enabled:
		return
	_spark = CPUParticles3D.new()
	_spark.name = "HitSpark"
	_spark.emitting = false
	_spark.one_shot = true
	_spark.explosiveness = 1.0
	_spark.amount = maxi(spark_amount, 1)
	_spark.lifetime = 0.35
	_spark.local_coords = false
	_spark.direction = Vector3.UP
	_spark.spread = 60.0
	_spark.initial_velocity_min = 2.5
	_spark.initial_velocity_max = 7.0
	_spark.gravity = Vector3(0.0, -12.0, 0.0)
	_spark.scale_amount_min = 0.4
	_spark.scale_amount_max = 1.0
	_spark.color = spark_color

	var shard := QuadMesh.new()
	shard.size = Vector2(0.05, 0.05)
	var shard_mat := StandardMaterial3D.new()
	shard_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shard_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	shard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shard_mat.albedo_color = spark_color
	shard.material = shard_mat
	_spark.mesh = shard

	add_child(_spark)
	_spark.top_level = true


func _spawn_spark(point: Vector3, direction: Vector3) -> void:
	if _spark == null:
		return
	var dir: Vector3 = direction.normalized()
	if dir.length() < 0.001:
		dir = Vector3.UP
	_spark.global_position = point + dir * 0.03
	_spark.direction = dir
	_spark.restart()
	_spark.emitting = true


func _cut_direction() -> Vector3:
	var dir: Vector3 = slash_travel
	if _mirror:
		dir = Vector3(-dir.x, dir.y, dir.z)
	if dir.length() < 0.001:
		dir = Vector3(0.0, -0.12, -0.06)

	var holder: Node = get_parent()
	if holder is Node3D:
		var world_dir: Vector3 = (holder as Node3D).global_transform.basis * dir
		if world_dir.length() > 0.0001:
			return world_dir.normalized()
	return global_transform.basis.x.normalized()


func _spawn_impact(point: Vector3, normal: Vector3, cut: Vector3) -> void:
	if not impact_enabled:
		return
	var n: Vector3 = normal.normalized()
	if n.length() < 0.001:
		n = Vector3.UP
	var sweep: Vector3 = cut - n * cut.dot(n)
	if sweep.length() < 0.001:
		sweep = n.cross(Vector3.UP)
		if sweep.length() < 0.001:
			sweep = n.cross(Vector3.RIGHT)
	sweep = sweep.normalized()

	if spark_enabled:
		var spray: Vector3 = (sweep * 0.9 + n * 0.7).normalized()
		_spawn_spark(point, spray)

	_spawn_streak(point, n, sweep, impact_streak_length * 1.05, impact_streak_width * 4.2, impact_glow_color, impact_streak_time * 1.3, 0.012)
	_spawn_streak(point, n, sweep, impact_streak_length * 0.85, impact_streak_width, impact_core_color, impact_streak_time, 0.0)


func _spawn_streak(point: Vector3, normal: Vector3, cut: Vector3, length: float, width: float, color: Color, life: float, jitter: float) -> void:
	var world: Node = get_tree().current_scene
	if world == null:
		return

	var n: Vector3 = normal.normalized()
	var tangent: Vector3 = cut - n * cut.dot(n)
	if tangent.length() < 0.001:
		tangent = n.cross(Vector3.UP)
		if tangent.length() < 0.001:
			tangent = n.cross(Vector3.RIGHT)
	tangent = tangent.normalized()
	var bitangent: Vector3 = n.cross(tangent).normalized()

	var quad := QuadMesh.new()
	quad.size = Vector2(maxf(length, 0.01), maxf(width, 0.002))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mat.albedo_color = color
	quad.material = mat

	var streak := MeshInstance3D.new()
	streak.name = "ImpactStreak"
	streak.mesh = quad
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(streak)

	var place: Vector3 = point + n * 0.012
	if jitter > 0.0:
		place += Vector3(randf_range(-jitter, jitter), randf_range(-jitter, jitter), randf_range(-jitter, jitter))
	streak.global_transform = Transform3D(Basis(tangent, bitangent, n), place)
	streak.scale = Vector3(0.25, 1.0, 1.0)

	var grow: Tween = streak.create_tween()
	grow.set_parallel(true)
	grow.tween_property(streak, "scale", Vector3.ONE, maxf(life, 0.02))
	grow.tween_property(mat, "albedo_color", Color(color.r, color.g, color.b, 0.0), maxf(life, 0.02)).set_delay(life * 0.2)
	get_tree().create_timer(life + 0.15).timeout.connect(streak.queue_free)
