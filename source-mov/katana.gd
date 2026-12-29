extends Node3D

const EQUIP_DURATION := 0.32
const SLASH_DURATION := 0.48
const WEAPON_SCALE := 0.72

var _pivot: Node3D
var _vfx: Node
var _base_position := Vector3.ZERO
var _base_rotation := Vector3.ZERO
var _equipped := false
var _equip_elapsed := -1.0
var _slash_elapsed := -1.0
var _slash_direction := 1
var _combo_index := 0
var _vfx_fired := false


func _ready() -> void:
	_pivot = get_node("WeaponPivot") as Node3D
	_vfx = get_node("SlashVFX")
	_base_position = Vector3(0.34, -0.34, -0.68)
	_base_rotation = Vector3(
		deg_to_rad(18.0), deg_to_rad(48.0), deg_to_rad(-12.0)
	)
	_reset_pose()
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
	_slash_elapsed = -1.0
	if _equipped:
		_equip_elapsed = 0.0
		_pivot.visible = true
		_pivot.scale = Vector3.ONE * 0.45
	else:
		_equip_elapsed = -1.0
		_pivot.visible = false
		_reset_pose()
		_vfx.call("stop")


func _start_slash() -> void:
	if _equip_elapsed >= 0.0 or _slash_elapsed >= 0.0:
		return
	_slash_elapsed = 0.0
	_vfx_fired = false
	_slash_direction = 1 if _combo_index % 2 == 0 else -1
	_combo_index += 1


func _process(delta: float) -> void:
	if not _equipped:
		return
	if _equip_elapsed >= 0.0:
		_update_equip(delta)
	elif _slash_elapsed >= 0.0:
		_update_slash(delta)
	else:
		_update_idle()


func _update_equip(delta: float) -> void:
	_equip_elapsed += delta
	var t := clampf(_equip_elapsed / EQUIP_DURATION, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - t, 3.0)
	_pivot.position = _base_position + Vector3(0.18, -0.25, 0.12) * (1.0 - eased)
	_pivot.rotation = _base_rotation + Vector3(-0.5, 0.4, -0.8) * (1.0 - eased)
	_pivot.scale = Vector3.ONE * lerpf(0.45, WEAPON_SCALE, eased)
	if t >= 1.0:
		_equip_elapsed = -1.0
		_reset_pose()


func _update_slash(delta: float) -> void:
	_slash_elapsed += delta
	var t := clampf(_slash_elapsed / SLASH_DURATION, 0.0, 1.0)
	_pose_slash(t)
	if not _vfx_fired and t >= 0.38:
		_vfx_fired = true
		_vfx.call("play_slash", _slash_direction)
	if t >= 1.0:
		_slash_elapsed = -1.0
		_reset_pose()


func _pose_slash(t: float) -> void:
	var direction := float(_slash_direction)
	# Rotate around the view axis for a broad diagonal slash, never a thrust.
	var windup_rotation := _base_rotation + Vector3(0.0, 0.0, deg_to_rad(-50.0) * direction)
	var strike_rotation := _base_rotation + Vector3(0.0, 0.0, deg_to_rad(65.0) * direction)
	var windup_position := _base_position + Vector3(-0.08, 0.06, 0.0) * direction
	var strike_position := _base_position + Vector3(0.12, -0.08, 0.0) * direction
	if t < 0.24:
		var u := _smooth(t / 0.24)
		_pivot.rotation = _base_rotation.lerp(windup_rotation, u)
		_pivot.position = _base_position.lerp(windup_position, u)
	elif t < 0.56:
		var u := _smooth((t - 0.24) / 0.32)
		_pivot.rotation = windup_rotation.lerp(strike_rotation, u)
		_pivot.position = windup_position.lerp(strike_position, u)
	else:
		var u := _smooth((t - 0.56) / 0.44)
		_pivot.rotation = strike_rotation.lerp(_base_rotation, u)
		_pivot.position = strike_position.lerp(_base_position, u)
	_pivot.scale = Vector3.ONE * WEAPON_SCALE


func _update_idle() -> void:
	var time := float(Time.get_ticks_msec()) * 0.001
	_pivot.position = _base_position + Vector3(0.0, sin(time * 2.2) * 0.008, 0.0)
	_pivot.rotation = _base_rotation + Vector3(0.0, 0.0, sin(time * 1.7) * 0.025)


func _reset_pose() -> void:
	if _pivot == null:
		return
	_pivot.position = _base_position
	_pivot.rotation = _base_rotation
	_pivot.scale = Vector3.ONE * WEAPON_SCALE


func _smooth(value: float) -> float:
	return value * value * (3.0 - 2.0 * value)
