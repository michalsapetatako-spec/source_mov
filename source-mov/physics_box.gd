extends RigidBody3D

@export var box_size := Vector3(1.0, 1.0, 1.0)
@export var box_color := Color(0.72, 0.55, 0.32)
@export var respawn_below_y := -50.0

var _spawn_transform: Transform3D

@onready var _mesh: MeshInstance3D = $MeshInstance3D
@onready var _shape: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	add_to_group("physics_box")
	_spawn_transform = global_transform
	_apply()


func _apply() -> void:
	if _mesh != null and _mesh.mesh is BoxMesh:
		var bm := (_mesh.mesh as BoxMesh).duplicate() as BoxMesh
		bm.size = box_size
		_mesh.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = box_color
		mat.roughness = 0.85
		_mesh.material_override = mat
	if _shape != null and _shape.shape is BoxShape3D:
		var bs := (_shape.shape as BoxShape3D).duplicate() as BoxShape3D
		bs.size = box_size
		_shape.shape = bs


func _physics_process(_delta: float) -> void:
	if respawn_below_y > -100000.0 and global_position.y < respawn_below_y:
		_respawn()


func _respawn() -> void:
	global_transform = _spawn_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false
