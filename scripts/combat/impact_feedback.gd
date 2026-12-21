class_name ImpactFeedback
extends RefCounted

# Presentazione mondo di un colpo, data una HitResult (T2.1 del piano
# overhaul, docs/overhaul/02_PIANO.md). Sostituisce il feedback sparso
# che prima viveva in gun.gd: qui vive solo cio' che si vede e si sente
# nel mondo, per famiglia di superficie:
#   corpo    -> BloodFX (invariato)
#   cemento  -> polvere grigia + tick sordo + foro scuro
#   metallo  -> scintille + clang sintetico + foro piccolo
#   legno    -> schegge + thock secco + foro scuro
#   vetro    -> come cemento finche' non esistono prop di vetro (Fase 4+)
# Pool statici: un emitter particelle per famiglia, un player audio per
# famiglia, max 40 decal a rotazione. Niente spawn a raffica.

const MAX_DECALS := 40
const CULL_DIST := 55.0

# Ultimo colpo visto, per il debug overlay (F9). Solo lettura diagnostica.
static var last_surface := -1
static var last_position := Vector3.ZERO
static var last_msec := 0
static var hit_count := 0

static var _emitters := {}
static var _players := {}
static var _streams := {}
static var _decals: Array[Decal] = []
static var _decal_tweens: Array[Tween] = []
static var _decal_index := 0
static var _decal_texture: GradientTexture2D


static func play(tree: SceneTree, result: HitResult) -> void:
	if result == null or tree == null:
		return
	last_surface = result.surface
	last_position = result.position
	last_msec = Time.get_ticks_msec()
	hit_count += 1
	if not DebugLog.vfx_enabled:
		return
	if result.surface == HitSurface.Kind.FLESH:
		BloodFX.spawn_hit(tree.current_scene, result.position, result.normal)
		return
	var cam := tree.root.get_camera_3d()
	if cam != null and cam.global_position.distance_to(result.position) > CULL_DIST:
		return
	_play_fx(tree, result)


static func _play_fx(tree: SceneTree, result: HitResult) -> void:
	var host: Node = tree.current_scene
	if host == null:
		host = tree.root
	var kind := result.surface
	# Un emitter per famiglia, riavviato a ogni colpo.
	var particles := _emitter(host, kind)
	if particles != null:
		particles.global_position = result.position + result.normal * 0.03
		particles.direction = result.normal
		particles.restart()
		particles.emitting = true
	# Suono sintetico della famiglia, player dedicato riavviato.
	var player := _audio_player(host, kind)
	if player != null:
		player.pitch_scale = randf_range(0.92, 1.08)
		player.play()
	_decal(host, result)


static func _emitter(host: Node, kind: int) -> CPUParticles3D:
	if _emitters.has(kind) and is_instance_valid(_emitters[kind]):
		return _emitters[kind]
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = curve
	match kind:
		HitSurface.Kind.METAL:
			p.amount = 16
			p.lifetime = 0.3
			p.spread = 40.0
			p.initial_velocity_min = 2.5
			p.initial_velocity_max = 5.0
			p.gravity = Vector3(0.0, -9.8, 0.0)
			var sm := SphereMesh.new()
			sm.radius = 0.014
			sm.height = 0.028
			sm.radial_segments = 4
			sm.rings = 2
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(0.83, 0.60, 0.29)
			sm.material = m
			p.mesh = sm
		HitSurface.Kind.WOOD:
			p.amount = 10
			p.lifetime = 0.5
			p.spread = 55.0
			p.initial_velocity_min = 1.0
			p.initial_velocity_max = 3.0
			p.gravity = Vector3(0.0, -9.8, 0.0)
			var bm := BoxMesh.new()
			bm.size = Vector3(0.07, 0.014, 0.014)
			var m2 := StandardMaterial3D.new()
			m2.albedo_color = Color(0.46, 0.32, 0.44)
			m2.roughness = 1.0
			bm.material = m2
			p.mesh = bm
		_:
			p.amount = 10
			p.lifetime = 0.45
			p.spread = 60.0
			p.initial_velocity_min = 0.8
			p.initial_velocity_max = 2.2
			p.gravity = Vector3(0.0, -9.8, 0.0)
			var sm2 := SphereMesh.new()
			sm2.radius = 0.015
			sm2.height = 0.03
			sm2.radial_segments = 5
			sm2.rings = 2
			var m3 := StandardMaterial3D.new()
			m3.albedo_color = Color(0.55, 0.45, 0.45)
			m3.roughness = 1.0
			sm2.material = m3
			p.mesh = sm2
	host.add_child(p)
	_emitters[kind] = p
	return p


static func _audio_player(host: Node, kind: int) -> AudioStreamPlayer:
	if _players.has(kind) and is_instance_valid(_players[kind]):
		return _players[kind]
	var p := AudioStreamPlayer.new()
	p.bus = GameSettings.BUS_SFX
	p.volume_db = -6.0
	p.stream = _stream(kind)
	host.add_child(p)
	_players[kind] = p
	return p


static func _stream(kind: int) -> AudioStreamWAV:
	if _streams.has(kind):
		return _streams[kind]
	var wav := AudioStreamWAV.new()
	var rate := 22050
	var duration := 0.15
	match kind:
		HitSurface.Kind.METAL:
			duration = 0.3
		HitSurface.Kind.WOOD:
			duration = 0.13
		_:
			duration = 0.09
	var count := int(rate * duration)
	var samples := PackedByteArray()
	for i in range(count):
		var t := float(i) / rate
		var frac := float(i) / float(count)
		var value := 0.0
		match kind:
			HitSurface.Kind.METAL:
				var decay := exp(-t * 16.0)
				for f in [1240.0, 1870.0, 2630.0, 3420.0]:
					value += sin(TAU * f * t) * decay * 0.16
				value += randf_range(-1.0, 1.0) * decay * decay * 0.25
			HitSurface.Kind.WOOD:
				var env := pow(1.0 - frac, 2.0)
				var freq := lerpf(430.0, 180.0, frac)
				value = sin(TAU * freq * t) * env * 0.5 + randf_range(-1.0, 1.0) * env * 0.16
			_:
				var env2 := pow(1.0 - frac, 1.6)
				value = randf_range(-1.0, 1.0) * env2 * 0.5 + sin(TAU * 170.0 * t) * env2 * 0.18
		var sample := int(clampf(value, -1.0, 1.0) * 32767.0)
		samples.append(sample & 0xff)
		samples.append((sample >> 8) & 0xff)
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = samples
	_streams[kind] = wav
	return wav


static func _make_decal_texture() -> GradientTexture2D:
	if _decal_texture == null:
		var g := Gradient.new()
		g.set_color(0, Color(0.09, 0.07, 0.12, 0.9))
		g.set_color(1, Color(0.09, 0.07, 0.12, 0.0))
		g.add_point(0.55, Color(0.13, 0.07, 0.12, 0.55))
		_decal_texture = GradientTexture2D.new()
		_decal_texture.gradient = g
		_decal_texture.fill = GradientTexture2D.FILL_RADIAL
		_decal_texture.fill_from = Vector2(0.5, 0.5)
		_decal_texture.fill_to = Vector2(1.0, 0.5)
		_decal_texture.width = 64
		_decal_texture.height = 64
	return _decal_texture


static func _decal(host: Node, result: HitResult) -> void:
	# Cambio scena: i decal del mondo vecchio non esistono piu', si ricrea il pool.
	for i in range(_decals.size() - 1, -1, -1):
		if not is_instance_valid(_decals[i]):
			_decals.remove_at(i)
			_decal_tweens.remove_at(i)
	if _decal_index >= _decals.size():
		_decal_index = 0
	var decal: Decal
	if _decals.size() < MAX_DECALS:
		decal = Decal.new()
		decal.texture_albedo = _make_decal_texture()
		host.add_child(decal)
		_decals.append(decal)
		_decal_tweens.append(null)
	else:
		decal = _decals[_decal_index]
		var old_tw: Tween = _decal_tweens[_decal_index]
		if old_tw != null and old_tw.is_valid():
			old_tw.kill()
		decal.modulate.a = 1.0
		_decal_index = (_decal_index + 1) % MAX_DECALS
	if not is_instance_valid(decal):
		return
	var size := 0.24
	match result.surface:
		HitSurface.Kind.METAL:
			size = 0.16
		HitSurface.Kind.WOOD:
			size = 0.2
	size *= randf_range(0.8, 1.3)
	decal.size = Vector3(size, 0.12, size)
	var n := result.normal.normalized()
	if n.length_squared() < 0.1:
		n = Vector3.UP
	var x := n.cross(Vector3.RIGHT if absf(n.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD).normalized()
	decal.global_transform = Transform3D(Basis(x, n, x.cross(n)).rotated(n, randf() * TAU), result.position + n * 0.02)
	var tw := decal.create_tween()
	tw.tween_interval(16.0)
	tw.tween_property(decal, "modulate:a", 0.0, 4.0)
	_decal_tweens[_decals.find(decal)] = tw
