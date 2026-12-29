extends Node3D

const ARC_SEGMENTS := 40
const ARC_CENTER := Vector3(0.34, -0.34, -1.27)
const ARC_RADIUS := 0.78
const ARC_WIDTH := 0.028
const ARC_START_ANGLE := 1.48352986419518
const ARC_END_ANGLE := 3.75245885917376
const VFX_DURATION := 0.3

var _arc: MeshInstance3D
var _arc_material: StandardMaterial3D
var _sparks: CPUParticles3D
var _flash: OmniLight3D
var _life := -1.0
var _direction := 1


func _ready() -> void:
	_build_arc()
	_build_sparks()
	_build_flash()


func _build_arc() -> void:
	_arc = MeshInstance3D.new()
	_arc.name = "SlashArc"
	_arc.position = ARC_CENTER
	_arc.mesh = _make_arc_mesh()
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc_material = StandardMaterial3D.new()
	_arc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_arc_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_arc_material.albedo_color = Color(0.2, 0.85, 1.0, 0.0)
	_arc_material.emission_enabled = true
	_arc_material.emission = Color(0.2, 0.85, 1.0)
	_arc_material.emission_energy_multiplier = 0.0
	_arc.material_override = _arc_material
	_arc.visible = false
	add_child(_arc)


func _make_arc_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in range(ARC_SEGMENTS + 1):
		var t := float(i) / float(ARC_SEGMENTS)
		var angle := lerpf(ARC_START_ANGLE, ARC_END_ANGLE, t)
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		var center := radial * ARC_RADIUS
		var taper := 0.3 + 0.7 * sin(PI * t)
		var half_width := ARC_WIDTH * taper
		vertices.append(center - radial * half_width)
		vertices.append(center + radial * half_width)
		normals.append(Vector3(0.0, 0.0, 1.0))
		normals.append(Vector3(0.0, 0.0, 1.0))
		if i < ARC_SEGMENTS:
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
	_sparks.position = Vector3(-0.12, 0.08, -1.12)
	_sparks.amount = 28
	_sparks.lifetime = 0.35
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
	_flash.position = Vector3(-0.12, 0.08, -1.12)
	_flash.light_color = Color(0.2, 0.8, 1.0)
	_flash.light_energy = 0.0
	_flash.omni_range = 2.5
	add_child(_flash)


func play_slash(direction: int) -> void:
	_direction = direction
	_life = 0.0
	_arc.visible = true
	_arc.rotation = Vector3.ZERO
	_arc.scale = Vector3.ONE * 0.9
	_set_arc_alpha(0.9)
	_arc_material.emission_energy_multiplier = 5.0
	_sparks.rotation = Vector3(0.0, 0.0, deg_to_rad(25.0) * direction)
	_sparks.restart()
	_sparks.emitting = true
	_flash.light_energy = 3.5


func stop() -> void:
	_life = -1.0
	_arc.visible = false
	_sparks.emitting = false
	_flash.light_energy = 0.0


func _process(delta: float) -> void:
	if _life < 0.0:
		return
	_life += delta
	var t := clampf(_life / VFX_DURATION, 0.0, 1.0)
	var fade := pow(1.0 - t, 1.4)
	_set_arc_alpha(0.9 * fade)
	_arc_material.emission_energy_multiplier = 5.0 * fade
	_arc.scale = Vector3.ONE * lerpf(0.9, 1.08, t)
	_flash.light_energy = 3.5 * (1.0 - t)
	if t >= 1.0:
		stop()


func _set_arc_alpha(alpha: float) -> void:
	_arc_material.albedo_color = Color(0.2, 0.85, 1.0, alpha)


func _exit_tree() -> void:
	stop()
