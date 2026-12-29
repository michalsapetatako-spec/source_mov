extends Node3D

const EQUIP_DURATION := 0.32
const SLASH_DURATION := 0.48
const WEAPON_SCALE := 0.48

# First-person grip: upright on the right, with the blade pointing upward.
const BASE_POSITION := Vector3(0.88, -0.45, -0.95)
const BASE_ROLL := -0.174532925 # -10 degrees
const WINDUP_POSITION := Vector3(0.82, -0.38, -0.95)
const WINDUP_ROLL := -0.349065850 # -20 degrees
const STRIKE_POSITION := Vector3(-0.05, -0.40, -1.0)
const STRIKE_ROLL := 1.745329252 # 100 degrees
const BLADE_TIP_LOCAL := Vector3(0.003637, 0.136728, -1.355507)
const TRAIL_SAMPLES := 32

var _pivot: Node3D
var _vfx: Node
var _equipped := false
var _equip_elapsed := -1.0
var _slash_elapsed := -1.0
var _vfx_fired := false


func _ready() -> void:
	_pivot = get_node("WeaponPivot") as Node3D
	_vfx = get_node("SlashVFX")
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
		_pivot.scale = Vector3.ONE * 0.30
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
	_pivot.transform = _base_transform()
	_pivot.position = BASE_POSITION + Vector3(0.15, -0.35, 0.10) * (1.0 - eased)
	_pivot.scale = Vector3.ONE * lerpf(0.30, WEAPON_SCALE, eased)
	if t >= 1.0:
		_equip_elapsed = -1.0
		_reset_pose()


func _update_slash(delta: float) -> void:
	_slash_elapsed += delta
	var t := clampf(_slash_elapsed / SLASH_DURATION, 0.0, 1.0)
	_pose_slash(t)
	if not _vfx_fired and t >= 0.18:
		_vfx_fired = true
		_vfx.call("play_slash", _make_slash_trail())
	if t >= 1.0:
		_slash_elapsed = -1.0
		_reset_pose()


func _pose_slash(t: float) -> void:
	_pivot.transform = _slash_transform(t)


## A single continuous sweep: wind up on the right, slash down-left, recover upright.
func _slash_transform(t: float) -> Transform3D:
	var position := BASE_POSITION
	var roll := BASE_ROLL
	if t < 0.18:
		var u := _smooth(t / 0.18)
		position = BASE_POSITION.lerp(WINDUP_POSITION, u)
		roll = lerpf(BASE_ROLL, WINDUP_ROLL, u)
	elif t < 0.58:
		var u := _smooth((t - 0.18) / 0.40)
		position = WINDUP_POSITION.lerp(STRIKE_POSITION, u)
		roll = lerpf(WINDUP_ROLL, STRIKE_ROLL, u)
	else:
		var u := _smooth((t - 0.58) / 0.42)
		position = STRIKE_POSITION.lerp(BASE_POSITION, u)
		roll = lerpf(STRIKE_ROLL, BASE_ROLL, u)
	return _transform_for_roll(position, roll)


func _upright_basis() -> Basis:
	# Local blade -Z points up; local X (the blade's broad-face normal) faces the camera.
	return Basis(
		Vector3(0.0, 0.0, 1.0),
		Vector3(-1.0, 0.0, 0.0),
		Vector3(0.0, -1.0, 0.0)
	)


func _transform_for_roll(position: Vector3, roll: float) -> Transform3D:
	var basis := Basis.from_euler(Vector3(0.0, 0.0, roll)) * _upright_basis()
	return Transform3D(basis.scaled(Vector3.ONE * WEAPON_SCALE), position)


func _base_transform() -> Transform3D:
	return _transform_for_roll(BASE_POSITION, BASE_ROLL)


## Sample the actual blade tip along the strike so the VFX follows the same arc.
func _make_slash_trail() -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in range(TRAIL_SAMPLES + 1):
		var t := lerpf(0.18, 0.58, float(i) / float(TRAIL_SAMPLES))
		points.append(_slash_transform(t) * BLADE_TIP_LOCAL)
	return points


func _update_idle() -> void:
	var time := float(Time.get_ticks_msec()) * 0.001
	_pivot.transform = _base_transform()
	_pivot.position += Vector3(0.0, sin(time * 2.2) * 0.004, 0.0)


func _reset_pose() -> void:
	if _pivot == null:
		return
	_pivot.transform = _base_transform()


func _smooth(value: float) -> float:
	return value * value * (3.0 - 2.0 * value)
