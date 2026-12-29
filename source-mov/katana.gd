extends Node3D

const EQUIP_ANIMATION := &"Equip"
const SLASH_ANIMATION := &"Slash"
const RESET_ANIMATION := &"RESET"
const VFX_START_MARKER := &"VFXStart"
const VFX_END_MARKER := &"VFXEnd"
const BLADE_TIP_LOCAL := Vector3(0.003637, 0.136728, -1.355507)
const TRAIL_SAMPLES := 32

var _pivot: Node3D
var _vfx: Node
var _player: AnimationPlayer
var _equipped := false
var _active_animation := &""
var _slash_clip: Animation
var _vfx_fired := false
var _vfx_start_time := 0.0
var _vfx_end_time := 0.0


func _ready() -> void:
	_pivot = get_node("WeaponPivot") as Node3D
	_vfx = get_node("SlashVFX")
	_player = get_node("AnimationPlayer") as AnimationPlayer
	_player.animation_finished.connect(_on_animation_finished)
	_apply_reset_pose()
	_pivot.visible = false


## Called by the player controller so weapon input takes priority over box pulling.
func handle_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_3 or event.keycode == KEY_3:
			_toggle_equip()
			return true
	if _equipped and event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_start_slash()
			return true
	return false


func _toggle_equip() -> void:
	_equipped = not _equipped
	_active_animation = &""
	_slash_clip = null
	_vfx_fired = false
	_player.stop()
	_vfx.call("stop")
	if not _equipped:
		_pivot.visible = false
		_apply_reset_pose()
		return
	_pivot.visible = true
	_play_animation(EQUIP_ANIMATION)


func _start_slash() -> void:
	if not _equipped or _active_animation != &"" or _player.is_playing():
		return
	_slash_clip = _player.get_animation(SLASH_ANIMATION) as Animation
	if _slash_clip == null:
		return
	_vfx_start_time = clampf(
		_clip_marker_time(_slash_clip, VFX_START_MARKER, _slash_clip.length * 0.18),
		0.0,
		_slash_clip.length
	)
	_vfx_end_time = clampf(
		_clip_marker_time(_slash_clip, VFX_END_MARKER, _slash_clip.length * 0.58),
		_vfx_start_time,
		_slash_clip.length
	)
	_vfx_fired = false
	if not _play_animation(SLASH_ANIMATION):
		_slash_clip = null


func _play_animation(animation_name: StringName) -> bool:
	if not _player.has_animation(animation_name):
		push_warning("Missing katana animation: %s" % animation_name)
		return false
	_active_animation = animation_name
	_player.play(animation_name)
	# Apply the first key immediately, including when equipping from hidden.
	_player.seek(0.0, true)
	return true


func _process(_delta: float) -> void:
	if _active_animation != SLASH_ANIMATION or _vfx_fired:
		return
	if _player.current_animation_position < _vfx_start_time:
		return
	_fire_slash_vfx()


func _on_animation_finished(animation_name: StringName) -> void:
	if animation_name != _active_animation:
		return
	# A low-frame-rate frame can finish the clip before _process sees the marker.
	if animation_name == SLASH_ANIMATION:
		_fire_slash_vfx()
	_active_animation = &""


func _fire_slash_vfx() -> void:
	if _vfx_fired or _slash_clip == null:
		return
	_vfx_fired = true
	var emit_duration := maxf(_slash_clip.length * 0.40, 0.01)
	_vfx.call("play_slash", _make_slash_trail(), emit_duration)


## Sample the saved animation, rather than maintaining a second procedural swing.
func _make_slash_trail() -> PackedVector3Array:
	var points := PackedVector3Array()
	if _slash_clip == null:
		return points
	for i in range(TRAIL_SAMPLES + 1):
		var time := lerpf(_vfx_start_time, _vfx_end_time, float(i) / TRAIL_SAMPLES)
		var transform := _sample_clip_transform(_slash_clip, time)
		points.append(transform * BLADE_TIP_LOCAL)
	return points


func _sample_clip_transform(clip: Animation, time: float) -> Transform3D:
	var position := _pivot.position
	var rotation := _pivot.quaternion
	var scale := _pivot.scale
	var track := clip.find_track(NodePath("WeaponPivot:position"), Animation.TYPE_POSITION_3D)
	if track >= 0:
		position = clip.position_track_interpolate(track, time)
	track = clip.find_track(NodePath("WeaponPivot:rotation"), Animation.TYPE_ROTATION_3D)
	if track >= 0:
		rotation = clip.rotation_track_interpolate(track, time)
	track = clip.find_track(NodePath("WeaponPivot:scale"), Animation.TYPE_SCALE_3D)
	if track >= 0:
		scale = clip.scale_track_interpolate(track, time)
	return Transform3D(Basis(rotation).scaled_local(scale), position)


func _clip_marker_time(clip: Animation, marker: StringName, fallback: float) -> float:
	if clip.has_marker(marker):
		return clip.get_marker_time(marker)
	return fallback


func _apply_reset_pose() -> void:
	if _player == null or _pivot == null:
		return
	var clip := _player.get_animation(RESET_ANIMATION) as Animation
	if clip != null:
		_pivot.transform = _sample_clip_transform(clip, 0.0)
