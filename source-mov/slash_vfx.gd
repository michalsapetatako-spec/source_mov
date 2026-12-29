extends Node3D

const VFX_DURATION := 0.22
const TRAIL_SIDES := 6
const TRAIL_RADIUS := 0.018

var _trail: MeshInstance3D
var _trail_material: StandardMaterial3D
var _motes: CPUParticles3D
var _sparks: CPUParticles3D
var _flash: OmniLight3D
var _points := PackedVector3Array()
var _life := -1.0
var _emit_duration := 0.10
var _trail_progress := 0.0


func _ready() -> void:
	_build_trail()
	_build_motes()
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
	_trail_material.vertex_color_use_as_albedo = true
	_trail_material.albedo_color = Color(0.25, 0.85, 1.0, 0.0)
	_trail_material.emission_enabled = true
	_trail_material.emission = Color(0.20, 0.80, 1.0)
	_trail_material.emission_energy_multiplier = 0.0
	_trail.material_override = _trail_material
	_trail.visible = false
	add_child(_trail)


## Points are in the katana root's camera-local space and follow the blade tip.
## The tube grows with the strike; the particles remain in world space afterward.
func play_slash(points: PackedVector3Array, emit_duration: float = 0.10) -> void:
	if points.size() < 2:
		return
	_points = points
	_emit_duration = clampf(emit_duration, 0.01, VFX_DURATION * 0.75)
	_life = 0.0
	_trail_progress = 0.0
	_trail.visible = false
	_motes.position = points[0]
	_motes.restart()
	_motes.emitting = true
	var impact := _point_at(0.55)
	_sparks.position = impact
	_sparks.restart()
	_sparks.emitting = true
	_flash.position = points[0]
	_flash.light_energy = 4.0


func _build_motes() -> void:
	_motes = CPUParticles3D.new()
	_motes.name = "SlashMotes"
	_motes.amount = 96
	_motes.lifetime = 0.16
	_motes.one_shot = false
	_motes.explosiveness = 0.0
	_motes.local_coords = false
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	_motes.direction = Vector3(0.0, 0.0, -1.0)
	_motes.spread = 180.0
	_motes.initial_velocity_min = 0.25
	_motes.initial_velocity_max = 1.5
	_motes.gravity = Vector3(0.0, -0.6, 0.0)
	_motes.scale_amount_min = 0.35
	_motes.scale_amount_max = 1.0
	_motes.color = Color(0.30, 0.90, 1.0)
	_motes.color_ramp = _fade_gradient()
	_motes.emitting = false
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.012
	particle_mesh.height = 0.024
	particle_mesh.radial_segments = 8
	particle_mesh.rings = 4
	particle_mesh.material = _particle_material(Color(0.30, 0.90, 1.0), 5.0)
	_motes.mesh = particle_mesh
	add_child(_motes)


func _build_sparks() -> void:
	_sparks = CPUParticles3D.new()
	_sparks.name = "SlashSparks"
	_sparks.amount = 48
	_sparks.lifetime = 0.20
	_sparks.one_shot = true
	_sparks.explosiveness = 1.0
	_sparks.local_coords = false
	_sparks.direction = Vector3(0.0, 0.0, -1.0)
	_sparks.spread = 180.0
	_sparks.initial_velocity_min = 1.2
	_sparks.initial_velocity_max = 3.8
	_sparks.gravity = Vector3(0.0, -3.0, 0.0)
	_sparks.scale_amount_min = 0.5
	_sparks.scale_amount_max = 1.3
	_sparks.color = Color(0.65, 0.95, 1.0)
	_sparks.color_ramp = _fade_gradient()
	_sparks.emitting = false
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.016
	particle_mesh.height = 0.032
	particle_mesh.radial_segments = 8
	particle_mesh.rings = 4
	particle_mesh.material = _particle_material(Color(0.65, 0.95, 1.0), 7.0)
	_sparks.mesh = particle_mesh
	add_child(_sparks)


func _fade_gradient() -> Gradient:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	return gradient


func _particle_material(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _build_flash() -> void:
	_flash = OmniLight3D.new()
	_flash.name = "SlashFlash"
	_flash.light_color = Color(0.2, 0.8, 1.0)
	_flash.light_energy = 0.0
	_flash.omni_range = 3.0
	add_child(_flash)


func stop() -> void:
	_life = -1.0
	_points = PackedVector3Array()
	_trail_progress = 0.0
	if _trail != null:
		_trail.visible = false
	if _motes != null:
		_motes.emitting = false
	if _sparks != null:
		_sparks.emitting = false
	if _flash != null:
		_flash.light_energy = 0.0


func _process(delta: float) -> void:
	if _life < 0.0:
		return
	_life += delta
	var emit_t := clampf(_life / _emit_duration, 0.0, 1.0)
	_trail_progress = emit_t
	if _points.size() > 1:
		var point := _point_at(emit_t)
		_motes.position = point
		_flash.position = point
		_motes.emitting = _life <= _emit_duration
		_update_trail(emit_t)
	var fade_t := clampf(_life / VFX_DURATION, 0.0, 1.0)
	_flash.light_energy = 4.0 * (1.0 - fade_t)
	if fade_t >= 1.0:
		stop()


func _point_at(t: float) -> Vector3:
	return _sample_point(_points, t)


func _sample_point(points: PackedVector3Array, t: float) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	var index := clampf(t, 0.0, 1.0) * float(points.size() - 1)
	var first := int(floor(index))
	var last := points.size() - 1
	var second := mini(first + 1, last)
	return points[first].lerp(points[second], index - float(first))


func _update_trail(progress: float) -> void:
	var fade := 1.0
	if _life > _emit_duration:
		var fade_duration := maxf(VFX_DURATION - _emit_duration, 0.001)
		fade = 1.0 - clampf((_life - _emit_duration) / fade_duration, 0.0, 1.0)
	if progress <= 0.01 or fade <= 0.0:
		_trail.visible = false
		return
	var mesh := _make_trail_mesh(_points, progress)
	if mesh == null:
		_trail.visible = false
		return
	_trail.mesh = mesh
	_trail.visible = true
	_trail_material.albedo_color = Color(0.25, 0.85, 1.0, 0.85 * fade)
	_trail_material.emission_energy_multiplier = 4.0 * fade


## Build a real three-dimensional tube, not a textured image or screen quad.
func _make_trail_mesh(points: PackedVector3Array, progress: float) -> ArrayMesh:
	var path := PackedVector3Array()
	var last := int(floor(progress * float(points.size() - 1)))
	last = clampi(last, 0, points.size() - 1)
	for i in range(last + 1):
		path.append(points[i])
	var end := _sample_point(points, progress)
	if path.is_empty() or path[path.size() - 1].distance_squared_to(end) > 0.000001:
		path.append(end)
	if path.size() < 2:
		return null
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in range(path.size()):
		var tangent: Vector3
		if i == 0:
			tangent = path[1] - path[0]
		elif i == path.size() - 1:
			tangent = path[i] - path[i - 1]
		else:
			tangent = path[i + 1] - path[i - 1]
		if tangent.length_squared() < 0.000001:
			tangent = Vector3.FORWARD
		tangent = tangent.normalized()
		var normal := tangent.cross(Vector3.FORWARD)
		if normal.length_squared() < 0.000001:
			normal = tangent.cross(Vector3.UP)
		normal = normal.normalized()
		var binormal := tangent.cross(normal).normalized()
		var u := float(i) / float(path.size() - 1)
		var radius := TRAIL_RADIUS * (0.35 + 0.65 * sin(PI * u))
		for side in range(TRAIL_SIDES):
			var angle := TAU * float(side) / float(TRAIL_SIDES)
			var radial := normal * cos(angle) + binormal * sin(angle)
			vertices.append(path[i] + radial * radius)
			normals.append(radial.normalized())
			colors.append(Color(0.55, 0.95, 1.0, 0.25 + 0.75 * u))
		if i < path.size() - 1:
			for side in range(TRAIL_SIDES):
				var next_side := (side + 1) % TRAIL_SIDES
				var a := i * TRAIL_SIDES + side
				var b := i * TRAIL_SIDES + next_side
				var c := (i + 1) * TRAIL_SIDES + side
				var d := (i + 1) * TRAIL_SIDES + next_side
				indices.append_array(PackedInt32Array([a, c, b, b, c, d]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _exit_tree() -> void:
	stop()
