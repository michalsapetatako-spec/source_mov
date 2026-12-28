extends Node3D

@export_group("Inventory")
@export var slot_count := 2

@export_group("Hand")
@export var hand_offset := Vector3(0.30, -0.24, -0.45)
@export var hand_rotation_degrees := Vector3.ZERO

@export_group("Interaction")
@export var pickup_range := 2.6
@export var pickup_key: Key = KEY_E
@export var attack_button: MouseButton = MOUSE_BUTTON_LEFT
@export var throw_key: Key = KEY_F
@export var drop_key: Key = KEY_Q
@export var mouse_wheel_switch := true
@export var swap_drops_current := true
@export var throw_carry_velocity := 0.6

@export_group("Debug")
@export var debug_print := true

var _hand: Node3D = null
var _slots: Array[Node3D] = []
var _current := -1
var _prompt_target: Node3D = null
var _keys: Dictionary = {}
var _buttons: Dictionary = {}


func _ready() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		push_warning("WeaponManager: no Camera3D in the viewport, weapons will not show.")
		return
	_hand = Node3D.new()
	_hand.name = "Hand"
	camera.add_child(_hand)
	_hand.position = hand_offset
	_hand.rotation_degrees = hand_rotation_degrees


func _process(_delta: float) -> void:
	if _hand == null:
		return
	_update_prompt()
	_handle_keys()
	_handle_mouse()


func _unhandled_input(event: InputEvent) -> void:
	if not mouse_wheel_switch or _slots.is_empty():
		return
	var button := event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	if button.button_index == MOUSE_BUTTON_WHEEL_UP:
		_cycle(-1)
	elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_cycle(1)


func _update_prompt() -> void:
	var target := _find_pickup()
	if target == _prompt_target:
		return
	if _prompt_target != null and is_instance_valid(_prompt_target):
		_prompt_target.call(&"set_prompt", false)
	_prompt_target = target
	if _prompt_target != null:
		_prompt_target.call(&"set_prompt", true)


func _find_pickup() -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var best: Node3D = null
	var best_dist: float = pickup_range
	for node in get_tree().get_nodes_in_group("pickup"):
		var item := node as Node3D
		if item == null:
			continue
		if item.has_method(&"is_busy") and bool(item.call(&"is_busy")):
			continue
		var dist: float = item.global_position.distance_to(camera.global_position)
		if dist < best_dist:
			best_dist = dist
			best = item
	return best


func _handle_keys() -> void:
	if _just_pressed(pickup_key) and _prompt_target != null:
		_pick_up(_prompt_target)
	for i in slot_count:
		if _just_pressed(KEY_1 + i):
			_equip(i)
	if _just_pressed(throw_key) and _current >= 0:
		_throw_current()
	elif _just_pressed(drop_key) and _current >= 0:
		_drop_current()


func _handle_mouse() -> void:
	if _current < 0:
		return
	if _just_pressed_button(attack_button):
		var weapon: Node3D = _slots[_current]
		if is_instance_valid(weapon) and weapon.has_method(&"swing"):
			weapon.call(&"swing")


func _just_pressed(key: Key) -> bool:
	var down: bool = Input.is_physical_key_pressed(key)
	var was: bool = bool(_keys.get(key, false))
	_keys[key] = down
	return down and not was


func _just_pressed_button(button: MouseButton) -> bool:
	var down: bool = Input.is_mouse_button_pressed(button)
	var was: bool = bool(_buttons.get(button, false))
	_buttons[button] = down
	return down and not was


func _pick_up(item: Node3D) -> void:
	if not item.has_method(&"be_held"):
		return
	if _slots.size() >= slot_count:
		if swap_drops_current:
			_drop_current()
		else:
			if debug_print:
				print("weapon: slots full, cannot take %s" % item.name)
			return
	item.call(&"be_held", _hand)
	_slots.append(item)
	_equip(_slots.size() - 1)


func _equip(index: int) -> void:
	if index < 0 or index >= _slots.size():
		return
	for i in _slots.size():
		var weapon: Node3D = _slots[i]
		if is_instance_valid(weapon):
			weapon.visible = (i == index)
	_current = index
	if debug_print:
		print("weapon: equipped slot %d (%s)" % [index, _weapon_name(_slots[index])])


func _cycle(step: int) -> void:
	if _slots.is_empty():
		return
	var next: int = (_current + step + _slots.size()) % _slots.size()
	_equip(next)


func _throw_current() -> void:
	if _current < 0 or _current >= _slots.size():
		return
	var weapon: Node3D = _slots[_current]
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(weapon) or camera == null:
		return
	if not weapon.has_method(&"throw_from"):
		return
	var carry: Vector3 = Vector3.ZERO
	var body := owner as CharacterBody3D
	if body != null:
		carry = body.velocity * throw_carry_velocity
	_slots.remove_at(_current)
	_current = -1
	weapon.call(&"throw_from", camera, carry)
	if debug_print:
		print("weapon: threw '%s'" % _weapon_name(weapon))
	if not _slots.is_empty():
		_equip(0)


func _drop_current() -> void:
	if _current < 0 or _current >= _slots.size():
		return
	var weapon: Node3D = _slots[_current]
	_slots.remove_at(_current)
	_current = -1
	if is_instance_valid(weapon):
		var camera := get_viewport().get_camera_3d()
		var world: Node = get_tree().current_scene
		if camera != null and world != null:
			var forward: Vector3 = -camera.global_transform.basis.z
			var spot: Vector3 = camera.global_position + forward * 1.0
			weapon.call(&"be_dropped", world, spot)
			if debug_print:
				print("weapon: dropped '%s'" % _weapon_name(weapon))
	if not _slots.is_empty():
		_equip(0)


func _weapon_name(weapon: Node3D) -> String:
	if weapon != null and weapon.has_method(&"get_weapon_name"):
		return str(weapon.call(&"get_weapon_name"))
	if weapon != null:
		return str(weapon.name)
	return "?"
