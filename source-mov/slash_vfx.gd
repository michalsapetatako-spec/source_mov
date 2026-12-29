extends Node3D

const TRAIL_WIDTH := 0.025
const VFX_DURATION := 0.32

var _trail: MeshInstance3D
var _trail_material: StandardMaterial3D
var _sparks: CPUParticles3D
var _flash: OmniLight3D
var _life := -1.0


func _ready() -> void:
	_build_trail()
	_build_sparks()
	_build_flash()


func _build_trail() -> void:
	_trail = MeshInstance3D.new()
	_trail.name = "SlashTrail"
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_material = StandardMaterial3D.new()
	_trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail_material.albedo_color = Color(0.2, 0.85, 1.0, 0.0)
	_trail_material.emission_enabled = true
	_trail_material.emission = Color(0.2, 0.85, 1.0)
	_trail_material.emission_energy_multiplier = 0.0
	_trail.material_override = _trail_material
	_trail.visible = false
	add_child(_trail)


## Points are in the katana root's camera-local space and follow the blade tip.
func play_slash(points: PackedVector3Array) -> void:
	if points.size() < 2:
		return
	_life = 0.0
	_trail.mesh = _make_trail_mesh(points)
	_trail.visible = true
	_set_trail_alpha(0.85)
	_trail_material.emission_energy_multiplier = 5.0
	var impact := points[int(points.size() * 0.5)]
	_sparks.position = impact
	_flash.position = impact
	_sparks.restart()
	_sparks.emitting = true
	_flash.light_energy = 3.5


func _make_trail_mesh(points: PackedVector3Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in range(points.size()):
		var tangent: Vector3
		if i == 0:
			tangent = points[1] - points[0]
		elif i == points.size() - 1:
			tangent = points[i] - points[i - 1]
		else:
			tangent = points[i + 1] - points[i - 1]
		var side := Vector3(-tangent.y, tangent.x, 0.0)
		if side.length_squared() < 0.000001:
			side = Vector3.RIGHT
		else:
			side = side.normalized()
		var progress := float(i) / float(points.size() - 1)
		var taper := 0.25 + 0.75 * sin(PI * progress)
		var half_width := TRAIL_WIDTH * taper
		vertices.append(points[i] - side * half_width)
		vertices.append(points[i] + side * half_width)
		normals.append(Vector3(0.0, 0.0, 1.0))
		normals.append(Vector3(0.0, 0.0, 1.0))
		if i < points.size() - 1:
			var n := i * 2
			indices.append_array(PackedInt32Array([n, n + 1, n + 2, n + 1, n + 3, n + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_sparks() -> void:
	_sparks = CPUParticles3D.new()
	_sparks.name = "SlashSparks"
	_sparks.amount = 32
	_sparks.lifetime = 0.32
	_sparks.one_shot = true
	_sparks.explosiveness = 1.0
	_sparks.local_coords = false
	_sparks.direction = Vector3(0.0, 0.0, -1.0)
	_sparks.spread = 180.0
	_sparks.initial_velocity_min = 0.7
	_sparks.initial_velocity_max = 2.2
	_sparks.gravity = Vector3(0.0, -1.8, 0.0)
	_sparks.scale_amount_min = 0.5
	_sparks.scale_amount_max = 1.4
	_sparks.color = Color(0.35, 0.9, 1.0)
	_sparks.emitting = false
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.018
	particle_mesh.height = 0.036
	particle_mesh.radial_segments = 8
	particle_mesh.rings = 4
	var particle_material := StandardMaterial3D.new()
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_material.albedo_color = Color(0.35, 0.9, 1.0)
	particle_material.emission_enabled = true
	particle_material.emission = Color(0.2, 0.8, 1.0)
	particle_material.emission_energy_multiplier = 4.0
	particle_mesh.material = particle_material
	_sparks.mesh = particle_mesh
	add_child(_sparks)


func _build_flash() -> void:
	_flash = OmniLight3D.new()
	_flash.name = "SlashFlash"
	_flash.light_color = Color(0.2, 0.8, 1.0)
	_flash.light_energy = 0.0
	_flash.omni_range = 2.5
	add_child(_flash)


func stop() -> void:
	_life = -1.0
	if _trail != null:
		_trail.visible = false
	if _sparks != null:
		_sparks.emitting = false
	if _flash != null:
		_flash.light_energy = 0.0


func _process(delta: float) -> void:
	if _life < 0.0:
		return
	_life += delta
	var t := clampf(_life / VFX_DURATION, 0.0, 1.0)
	var fade := pow(1.0 - t, 1.4)
	_set_trail_alpha(0.85 * fade)
	_trail_material.emission_energy_multiplier = 5.0 * fade
	_flash.light_energy = 3.5 * (1.0 - t)
	if t >= 1.0:
		stop()


func _set_trail_alpha(alpha: float) -> void:
	if _trail_material != null:
		_trail_material.albedo_color = Color(0.2, 0.85, 1.0, alpha)


func _exit_tree() -> void:
	stop()
