class_name RainSystem
extends Node3D

# Pioggia locale leggera (P2 look organico): GPUParticles in scatola attorno
# al giocatore, intensita' guidata da NoirRender (stato meteo con pause) e
# spegnimento automatico sotto i tetti (raycast verso l'alto periodico).

var _particles: GPUParticles3D
var _target := 0.0
var _current := 0.0
var _player: Node3D
var _ceiling_timer := 0.0
var _covered := false


func _ready() -> void:
	_particles = GPUParticles3D.new()
	_particles.amount = 900
	_particles.lifetime = 1.05
	_particles.preprocess = 1.05
	_particles.randomness = 0.5
	_particles.visibility_aabb = AABB(Vector3(-16.0, -4.0, -16.0), Vector3(32.0, 20.0, 32.0))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(-0.08, -1.0, 0.02)
	pm.spread = 3.0
	pm.gravity = Vector3(0.0, -3.0, 0.0)
	pm.initial_velocity_min = 8.5
	pm.initial_velocity_max = 10.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(12.0, 0.5, 12.0)
	pm.particle_flag_align_y = true
	pm.scale_min = 0.8
	pm.scale_max = 1.2
	_particles.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.012, 0.42)
	var grad := Gradient.new()
	grad.set_color(0, Color(0.75, 0.82, 0.92, 0.0))
	grad.set_color(1, Color(0.75, 0.82, 0.92, 0.55))
	grad.add_point(0.45, Color(0.75, 0.82, 0.92, 0.55))
	grad.add_point(0.85, Color(0.75, 0.82, 0.92, 0.25))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_LINEAR
	gtex.fill_from = Vector2(0.5, 0.0)
	gtex.fill_to = Vector2(0.5, 1.0)
	gtex.width = 4
	gtex.height = 64
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = gtex
	mat.albedo_color = Color(0.75, 0.82, 0.92, 0.5)
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.no_depth_test = false
	quad.material = mat
	_particles.draw_pass_1 = quad
	add_child(_particles)
	_particles.amount_ratio = 0.0
	_particles.emitting = false


func set_intensity(v: float) -> void:
	_target = clampf(v, 0.0, 1.0)


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	# Segue il giocatore, agganciato alla griglia 2m (niente nuoto delle gocce).
	var p := _player.global_position
	global_position = Vector3(floorf(p.x / 2.0) * 2.0, p.y + 7.0, floorf(p.z / 2.0) * 2.0)
	_ceiling_timer -= delta
	if _ceiling_timer <= 0.0:
		_ceiling_timer = 0.5
		_covered = _check_ceiling(p)
	var goal := 0.0 if _covered else _target
	_current = move_toward(_current, goal, delta * 1.5)
	_particles.amount_ratio = _current
	_particles.emitting = _current > 0.02


func _check_ceiling(p: Vector3) -> bool:
	# Sonde a 15 m: centro + 4 punti a 3 m — gli interni alti (atri, hall)
	# non devono far piovere dentro; basta la maggioranza coperta.
	var hits := 0
	for off: Vector3 in [Vector3.ZERO, Vector3(3.0, 0.0, 0.0), Vector3(-3.0, 0.0, 0.0), Vector3(0.0, 0.0, 3.0), Vector3(0.0, 0.0, -3.0)]:
		var from: Vector3 = p + off + Vector3(0.0, 0.3, 0.0)
		var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, 15.0, 0.0))
		query.collide_with_areas = false
		query.exclude = [_player.get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			hits += 1
	return hits >= 3
