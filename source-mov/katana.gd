extends Node3D

const EQUIP_DURATION := 0.18
const SLASH_DURATION := 0.24
const WEAPON_SCALE := 0.65
const EQUIP_START_SCALE := 0.42

# The GLB blade runs along local -Z. This basis turns that axis upward and
# puts the broad face toward the camera, keeping the ready sword at the right.
const BASE_POSITION := Vector3(0.97, -0.50, -1.04)
const BASE_PITCH := -0.366519143 # -21 degrees
const BASE_ROLL := -0.575958653 # -33 degrees
const WINDUP_POSITION := Vector3(0.98, -0.58, -1.04)
const WINDUP_ROLL := -0.349065850 # -20 degrees
const STRIKE_POSITION := Vector3(-0.48, -0.35, -1.0)
const STRIKE_ROLL := 2.094395102 # 120 degrees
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
		_pivot.transform = _transform_for_roll(
			BASE_POSITION + Vector3(0.10, -0.20, 0.08),
			BASE_ROLL,
			EQUIP_START_SCALE
		)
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
	var position := BASE_POSITION + Vector3(0.10, -0.20, 0.08) * (1.0 - eased)
	var scale := lerpf(EQUIP_START_SCALE, WEAPON_SCALE, eased)
	# Set the complete transform so position and scale cannot be applied twice.
	_pivot.transform = _transform_for_roll(position, BASE_ROLL, scale)
	if t >= 1.0:
		_equip_elapsed = -1.0
		_reset_pose()


func _update_slash(delta: float) -> void:
	_slash_elapsed += delta
	var t := clampf(_slash_elapsed / SLASH_DURATION, 0.0, 1.0)
	_pivot.transform = _slash_transform(t)
	if not _vfx_fired and t >= 0.18:
		_vfx_fired = true
		_vfx.call("play_slash", _make_slash_trail(), SLASH_DURATION * 0.40)
	if t >= 1.0:
		_slash_elapsed = -1.0
		_reset_pose()


## One continuous down-left sweep, followed by a quick return to the ready pose.
func _slash_transform(t: float) -> Transform3D:
	var position := BASE_POSITION
	var roll := BASE_ROLL
	if t < 0.18:
		var u := _smooth(t / 0.18)
		position = BASE_POSITION.lerp(WINDUP_POSITION, u)
		roll = lerpf(BASE_ROLL, WINDUP_ROLL, u)
	elif t < 0.58:
		var value := (t - 0.18) / 0.40
		# The roll leads slightly while the grip travels across the view. This
		# produces a diagonal arc instead of an alternating rotation/wiggle.
		position = WINDUP_POSITION.lerp(STRIKE_POSITION, _position_ease(value))
		roll = lerpf(WINDUP_ROLL, STRIKE_ROLL, _roll_ease(value))
	else:
		var u := _smooth((t - 0.58) / 0.42)
		position = STRIKE_POSITION.lerp(BASE_POSITION, u)
		roll = lerpf(STRIKE_ROLL, BASE_ROLL, u)
	return _transform_for_roll(position, roll, WEAPON_SCALE)


func _upright_basis() -> Basis:
	# Local blade -Z points up; local X (the blade's broad-face normal) faces the camera.
	return Basis(
		Vector3(0.0, 0.0, 1.0),
		Vector3(-1.0, 0.0, 0.0),
		Vector3(0.0, -1.0, 0.0)
	)


func _transform_for_roll(
	position: Vector3, roll: float, scale: float = WEAPON_SCALE
) -> Transform3D:
	# Godot's default YXZ order applies pitch before roll: Rz * Rx.
	var basis := Basis.from_euler(Vector3(BASE_PITCH, 0.0, roll)) * _upright_basis()
	return Transform3D(basis.scaled(Vector3.ONE * scale), position)


func _base_transform() -> Transform3D:
	return _transform_for_roll(BASE_POSITION, BASE_ROLL, WEAPON_SCALE)


## Sample the actual blade tip along the strike so the VFX follows the same arc.
func _make_slash_trail() -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in range(TRAIL_SAMPLES + 1):
		var t := lerpf(0.18, 0.58, float(i) / float(TRAIL_SAMPLES))
		points.append(_slash_transform(t) * BLADE_TIP_LOCAL)
	return points


func _update_idle() -> void:
	# Keep the ready pose steady; the attack itself supplies the movement.
	_pivot.transform = _base_transform()


func _reset_pose() -> void:
	if _pivot == null:
		return
	_pivot.transform = _base_transform()


func _smooth(value: float) -> float:
	var v := clampf(value, 0.0, 1.0)
	return v * v * (3.0 - 2.0 * v)


func _position_ease(value: float) -> float:
	return pow(clampf(value, 0.0, 1.0), 2.5)


func _roll_ease(value: float) -> float:
	var v := clampf(value, 0.0, 1.0)
	return 1.0 - pow(1.0 - v, 1.5)
