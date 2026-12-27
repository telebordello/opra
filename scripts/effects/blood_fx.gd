class_name BloodFX
extends RefCounted

# Effetti di sangue: CPUParticles3D + Decal dell'engine, più la splat PSX del
# pacchetto Vefects (texture e shader inclusi) agganciata ai punti di impatto.




# Piccolo schizzo quando un nemico viene colpito (parte dal punto di impatto)
static func spawn_hit(scene: Node, pos: Vector3, normal: Vector3) -> void:
	_burst(scene, pos, normal, 12, 0.5, 1.5, 3.5)
	_spray(scene, pos, normal)
	_vefects_splat(scene, pos, normal)


# Esplosione di sangue e macchie a terra quando un nemico muore
static func spawn_death(scene: Node, pos: Vector3) -> void:
	_burst(scene, pos, Vector3.UP, 45, 0.9, 2.0, 6.5)
	_splat(scene, pos)
	_vefects_splat(scene, pos, Vector3.UP)
	for a in 2:
		_spray(scene, pos + Vector3(0.0, 0.8, 0.0), Vector3(cos(a * PI), 0.1, sin(a * PI)))


# Splat PSX una tantum: la scena Vefects e' pensata per il pavimento, quindi
# la riorientiamo sulla normale d'impatto (pareti) e la spostiamo di 1 cm.
# Caricata pigramente da GamePaths.VFX_BLOOD_SPLAT con controllo di esistenza
# (prima LAB_BLOOD_SPLAT non era definita e la scena mancava: errore di parsing).
static var _splat_scene: PackedScene


static func _vefects_splat(scene: Node, pos: Vector3, normal: Vector3) -> void:
	if scene == null:
		return
	if _splat_scene == null:
		if not ResourceLoader.exists(GamePaths.VFX_BLOOD_SPLAT):
			return
		_splat_scene = load(GamePaths.VFX_BLOOD_SPLAT) as PackedScene
		if _splat_scene == null:
			return
	var fx := _splat_scene.instantiate()
	scene.add_child(fx)
	var n := normal.normalized()
	if n.length_squared() < 0.1:
		n = Vector3.UP
	var up := n if absf(n.dot(Vector3.UP)) < 0.8 else Vector3.UP
	fx.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), pos + n * 0.01)
	for p in fx.find_children("*", "GPUParticles3D", true, false):
		var particle := p as GPUParticles3D
		# La scena "Once" non si libera da sola: senza questo i nodi si
		# accumulano a ogni sparo (9/s con la mitraglietta).
		particle.finished.connect(fx.queue_free)
		particle.restart()


static func _burst(scene: Node, pos: Vector3, dir: Vector3, count: int, life: float, v_min: float, v_max: float) -> void:
	if scene == null:
		return
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.amount = count
	particles.lifetime = life
	particles.explosiveness = 1.0
	particles.direction = dir
	particles.spread = 55.0
	particles.initial_velocity_min = v_min
	particles.initial_velocity_max = v_max
	particles.gravity = Vector3(0.0, -9.8, 0.0)
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.4
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Le gocce si rimpiccioliscono man mano che cadono
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = curve

	var mesh := SphereMesh.new()
	mesh.radius = 0.03
	mesh.height = 0.06
	mesh.radial_segments = 6
	mesh.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = NoirTokens.blood()
	material.roughness = 0.2
	mesh.material = material
	particles.mesh = mesh

	scene.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	particles.finished.connect(particles.queue_free)


static func _splat(scene: Node, pos: Vector3) -> void:
	if scene == null:
		return
	# Macchia tonda sfumata: 3 decal sovrapposti, stirati a caso, sembrano una chiazza
	var gradient := Gradient.new()
	gradient.set_color(0, Color(NoirTokens.blood(), 0.95))
	gradient.set_color(1, Color(NoirTokens.blood(), 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 128
	texture.height = 128

	for i in 3:
		var decal := Decal.new()
		decal.texture_albedo = texture
		decal.size = Vector3(randf_range(0.5, 1.1), 1.0, randf_range(0.5, 1.1))
		scene.add_child(decal)
		decal.global_position = pos + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3))
		decal.rotation.y = randf() * TAU
		# Dopo un po' la macchia svanisce
		var tween := scene.create_tween()
		tween.tween_interval(10.0)
		tween.tween_property(decal, "modulate:a", 0.0, 4.0)
		tween.tween_callback(decal.queue_free)


const MAX_DECALS := 70
static var _tex: GradientTexture2D


static func _texture() -> GradientTexture2D:
	if _tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(NoirTokens.blood(), 0.5))
		g.set_color(1, Color(NoirTokens.blood(), 0.0))
		_tex = GradientTexture2D.new()
		_tex.gradient = g
		_tex.fill = GradientTexture2D.FILL_RADIAL
		_tex.fill_from = Vector2(0.5, 0.5)
		_tex.fill_to = Vector2(1.0, 0.5)
		_tex.width = 96
		_tex.height = 96
	return _tex


# Schizzo "dietro" il bersaglio: una chiazza sulla parete e una sul pavimento
static func _spray(scene: Node, pos: Vector3, normal: Vector3) -> void:
	var s3 := scene as Node3D
	if s3 == null:
		return
	var space := s3.get_world_3d().direct_space_state
	for dir in [-normal.normalized(), Vector3.DOWN]:
		var q := PhysicsRayQueryParameters3D.create(pos, pos + dir * 4.0, 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		var x := n.cross(Vector3.RIGHT if absf(n.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD).normalized()
		var d := Decal.new()
		d.texture_albedo = _texture()
		d.size = Vector3(randf_range(0.25, 0.6), 0.6, randf_range(0.25, 0.6))
		d.add_to_group("blood_decal")
		scene.add_child(d)
		d.global_transform = Transform3D(Basis(x, n, x.cross(n)).rotated(n, randf() * TAU), hit["position"] + n * 0.2)
		var all := scene.get_tree().get_nodes_in_group("blood_decal")
		if all.size() > MAX_DECALS:
			all[0].queue_free()
