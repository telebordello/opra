class_name EvocaFX
extends RefCounted

# Evocazione dal telefono: esplosione, lampo di luce, glimmer del personaggio e audio.
# Audio (facoltativo): res://assets/audio/evoca/<slug>.wav|ogg|mp3
# Immagine glimmer (facoltativa): res://assets/images/evoca/<slug>.png (altrimenti compare il nome)

static var _boom: AudioStreamWAV
static var _glow: GradientTexture2D

# Slug del telefono → kind StoryNpc: questi personaggi compaiono come modelli
# 3D veri (non come immagine glimmer, che per loro non esiste su disco).
const SLUG_KINDS := {
	"lucio_corsi": &"lucio",
	"aldo_bellanca": &"aldo",
	"turiddu_scanzu": &"turiddu",
	"roger_waters": &"roger",
}


static func spawn(player: Player, entry: Dictionary) -> void:
	var scene := player.get_parent()
	var fwd := -player.camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var root := Node3D.new()
	scene.add_child(root)
	root.global_position = player.global_position + fwd * 4.5 + Vector3(0.0, 1.3, 0.0)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.5)
	light.light_energy = 14.0
	light.omni_range = 16.0
	root.add_child(light)
	var tw := scene.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.9)

	root.add_child(_particles(150, Color(1.0, 0.95, 0.7), Color(1.0, 0.35, 0.05), 5.0, 11.0, 1.1, 0.35, 3.0))
	root.add_child(_particles(70, Color(0.7, 1.0, 0.8), Color(0.6, 0.3, 1.0), 0.6, 2.6, 2.8, 0.14, 0.2))

	# Il modello 3D (zio) arriva con un botto: esplosione e nemici azzerati.
	if str(entry.get("model", "")) != "":
		_explosion(scene, root.global_position, 4.0, player)

	# Il personaggio: immagine se presente, altrimenti il nome
	var slug := str(entry["slug"])
	var img_path := "res://assets/images/evoca/%s.png" % slug
	var who: Node3D
	var fade_target: Object
	if SLUG_KINDS.has(slug):
		EvocaFX._place_story_npc(player, scene, fwd, SLUG_KINDS[slug])   # compare il modello vero, non l'immagine
		var nothing := Label3D.new()
		nothing.text = ""
		who = nothing
		fade_target = nothing
	elif str(entry.get("model", "")) != "":
		EvocaFX._place_model(root, player, fwd, str(entry["model"]))
		var nothing := Label3D.new()
		nothing.text = ""
		who = nothing
		fade_target = nothing
	elif ResourceLoader.exists(img_path):
		var tex := load(img_path) as Texture2D
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.albedo_texture = tex
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(tex.get_width(), tex.get_height()) * (2.6 / tex.get_height())
		mi.mesh = q
		mi.material_override = m
		who = mi
		fade_target = m
	else:
		var lab := Label3D.new()
		lab.text = str(entry["name"])
		lab.font = NoirTokens.font()
		lab.font_size = 96
		lab.pixel_size = 0.011
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.no_depth_test = true
		lab.shaded = false
		lab.modulate = NoirTokens.GOLD
		lab.outline_size = 28
		lab.outline_modulate = Color.BLACK
		who = lab
		fade_target = lab
	who.scale = Vector3.ONE * 0.1
	root.add_child(who)
	var wt := scene.create_tween()
	wt.tween_property(who, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	wt.parallel().tween_property(who, "position:y", 0.7, 3.0)
	wt.tween_interval(1.8)
	wt.tween_property(fade_target, "albedo_color:a" if fade_target is StandardMaterial3D else "modulate:a", 0.0, 0.8)

	var kill := scene.create_tween()
	# I personaggi con modello 3D restano abbastanza da potercisi avvicinare e
	# interagire con F; le evocazioni con solo glimmer spariscono come prima.
	kill.tween_interval(90.0 if str(entry.get("model", "")) != "" else 5.5)
	kill.tween_callback(root.queue_free)

	# Lampo a schermo intero e scossone
	var flash := ColorRect.new()
	flash.color = Color(1.0, 1.0, 1.0, 0.18 if GameSettings.reduce_flashes else 0.6)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	player.ui.add_child(flash)
	var ft := flash.create_tween()
	ft.tween_property(flash, "color:a", 0.0, 0.6)
	ft.tween_callback(flash.queue_free)
	player.shake = 0.7

	_play(scene, _boom_stream())
	# Le voci con "audio" usano il file indicato (zio -> su_evento/befehl.mp3); i personaggi
	# di storia pescano una battuta a caso dalla loro cartella voci; le altre
	# mantengono la convenzione res://assets/audio/evoca/<slug>.wav.
	var voice_path := str(entry.get("audio", ""))
	if voice_path == "" and SLUG_KINDS.has(slug):
		voice_path = GamePaths.random_voice_in(str(StoryNpc.VOICE_DIRS.get(SLUG_KINDS[slug], "")))
	if voice_path == "":
		voice_path = "res://assets/audio/evoca/%s.wav" % slug
	_play(scene, GamePaths.load_sfx(voice_path))


# Esplosione d'arrivo: palla di fuoco, anello d'urto e lampo; i nemici nel
# raggio vengono uccisi con take_damage cosi' contano come uccisioni normali.
static func _explosion(scene: Node3D, center: Vector3, radius: float, player: Player) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_texture = _glow_texture()
	material.albedo_color = Color(1.0, 0.55, 0.12, 0.95)

	var fireball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	fireball.mesh = sphere
	fireball.material_override = material
	scene.add_child(fireball)
	fireball.global_position = center
	var fire_tw := scene.create_tween()
	fire_tw.tween_property(fireball, "scale", Vector3.ONE * radius, 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	fire_tw.parallel().tween_property(material, "albedo_color:a", 0.0, 0.5)
	fire_tw.tween_callback(fireball.queue_free)

	var ring_mat := material.duplicate() as StandardMaterial3D
	ring_mat.albedo_color = Color(1.0, 0.82, 0.42, 0.85)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.78
	torus.outer_radius = 1.0
	ring.mesh = torus
	ring.material_override = ring_mat
	scene.add_child(ring)
	ring.global_position = Vector3(center.x, 0.08, center.z)
	var ring_tw := scene.create_tween()
	ring_tw.tween_property(ring, "scale", Vector3(radius, 0.25, radius), 0.45).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	ring_tw.parallel().tween_property(ring_mat, "albedo_color:a", 0.0, 0.5)
	ring_tw.tween_callback(ring.queue_free)

	var blast := OmniLight3D.new()
	blast.light_color = Color(1.0, 0.48, 0.16)
	blast.light_energy = 26.0
	blast.omni_range = radius * 3.0
	scene.add_child(blast)
	blast.global_position = center
	var light_tw := scene.create_tween()
	light_tw.tween_property(blast, "light_energy", 0.0, 0.4)
	light_tw.tween_callback(blast.queue_free)

	var sparks := _particles(220, Color(1.0, 0.92, 0.55), Color(0.9, 0.18, 0.04), 8.0, 18.0, 0.7, 0.5, 2.0)
	scene.add_child(sparks)
	sparks.global_position = center

	for node in scene.get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not is_instance_valid(enemy):
			continue
		var dx := enemy.global_position.x - center.x
		var dz := enemy.global_position.z - center.z
		if sqrt(dx * dx + dz * dz) <= radius and enemy.has_method("take_damage"):
			enemy.call("take_damage", 9999)
	# Fase 10: l'esplosione scuote le porte nel raggio allargato.
	for node in scene.get_tree().get_nodes_in_group("door_hit_body"):
		var db := node as Node3D
		if db != null and is_instance_valid(db) and db.has_method("take_damage"):
			if db.global_position.distance_to(center) <= radius * 1.8:
				db.call("take_damage", 12)
	WorldStimulus.emit(scene.get_tree(), WorldStimulus.make(&"explosion", center, 1.6, player.get_instance_id(), 0, ["explosion"]))
	player.shake = maxf(player.shake, 1.2)


# Il personaggio di storia (Lucio, Aldo, Turiddu, Roger) compare davanti al
# giocatore con il suo modello 3D; se c'e' gia', viene spostato li'.
static func _place_story_npc(player: Player, scene: Node, fwd: Vector3, kind_name: StringName) -> void:
	var npc: StoryNpc = null
	for n in scene.get_tree().get_nodes_in_group("story_npc"):
		if (n as StoryNpc).kind == kind_name:
			npc = n as StoryNpc
	if npc == null:
		npc = StoryNpc.new()
		npc.kind = kind_name
		scene.add_child(npc)
	var pos := player.global_position + fwd * 3.2
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 3.0, 0.0), pos - Vector3(0.0, 4.0, 0.0))
	q.exclude = [npc.get_rid()]
	var hit := (scene as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
	pos.y = hit["position"].y if not hit.is_empty() else player.global_position.y
	npc.global_position = pos


# Il giocatore e' 0,64 unita' di mondo; lo zio viene volutamente piu' grande
# (circa il doppio) per essere visibile e ridicolmente imponente.
const ZIO_WORLD_HEIGHT := 1.2

# "zio": modello 3D importato (solo le parti 0-2, le altre sono una testa staccata).
# Braccia separate in pivot animabili, idle procedurale e interazione con F.
static func _place_model(root: Node3D, player: Player, fwd: Vector3, folder: String) -> void:
	var holder := Node3D.new()
	holder.name = "EvocatedModel"
	root.add_child(holder)
	# Pivot separati: l'idle non deve toccare il centraggio calcolato su "visual".
	var idle_pivot := Node3D.new()
	holder.add_child(idle_pivot)
	var visual := Node3D.new()
	idle_pivot.add_child(visual)

	var texture := load("res://assets/packs/zio/hitlerhead_colspec-2.png") as Texture2D
	var arms: Dictionary = {}
	var head_meshes: Array[Mesh] = []
	for i in range(3):
		var source := load("%smodel_%d.obj" % [folder.trim_suffix("/") + "/", i]) as Mesh
		if source == null:
			continue
		if i == 0 and source is ArrayMesh:
			arms = _split_arms(source as ArrayMesh)
		else:
			head_meshes.append(source)

	# La testa ruota attorno al proprio centro, non attorno ai piedi del modello.
	var head_center := Vector3.ZERO
	var head_has := false
	for mesh in head_meshes:
		var box := mesh.get_aabb()
		if head_has:
			head_center = head_center.lerp(box.get_center(), 0.5)
		else:
			head_center = box.get_center()
			head_has = true
	var head_pivot := Node3D.new()
	head_pivot.position = head_center
	visual.add_child(head_pivot)

	for mesh in head_meshes:
		_part(mesh, texture, head_pivot, -head_center)

	var right_pivot: Node3D = null
	var left_pivot: Node3D = null
	if arms.has("body"):
		var body: Dictionary = arms["body"]
		_part(body["mesh"] as Mesh, texture, visual, Vector3.ZERO)
		for key in ["left", "right"]:
			var arm: Dictionary = arms[key]
			var pivot := Node3D.new()
			pivot.name = "Arm_" + str(key).capitalize()
			pivot.position = arm["pivot"] as Vector3
			# Posizione di riposo: braccia giu' lungo i fianchi.
			pivot.rotation.z = -1.35 if key == "right" else 1.35
			visual.add_child(pivot)
			_part(arm["mesh"] as Mesh, texture, pivot, Vector3.ZERO)
			if key == "right":
				right_pivot = pivot
			else:
				left_pivot = pivot

	var state := {"aabb": AABB(), "has": false}
	_model_bounds(visual, Transform3D.IDENTITY, state)
	if not state["has"]:
		return
	var scale := ZIO_WORLD_HEIGHT / maxf((state["aabb"] as AABB).size.y, 0.001)
	visual.scale = Vector3(scale, scale, scale)
	var scaled := {"aabb": AABB(), "has": false}
	_model_bounds(visual, Transform3D.IDENTITY, scaled)
	var after: AABB = scaled["aabb"]
	var center := after.get_center()
	visual.position = Vector3(-center.x, -after.position.y, -center.z)

	var pos := player.global_position + fwd * 4.0
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 3.0, pos - Vector3.UP * 4.0)
	var hit := root.get_world_3d().direct_space_state.intersect_ray(query)
	var ground_y := float(hit["position"].y) if not hit.is_empty() else player.global_position.y
	holder.global_position = Vector3(pos.x, ground_y, pos.z)
	holder.rotation.y = atan2(-fwd.x, -fwd.z)

	var character := EvocaCharacter.new()
	character.name = "ZioInteractable"
	holder.add_child(character)   # in group "interactable" da Interactable._ready()
	character.setup(idle_pivot, head_pivot, right_pivot, left_pivot)


static func _part(mesh: Mesh, texture: Texture2D, parent: Node3D, at: Vector3) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.roughness = 0.9
	part.material_override = material
	parent.add_child(part)


# Il OBJ del corpo e' in T-pose e non ha scheletro: separo le braccia in tre mesh
# (corpo, braccio sinistro, braccio destro) con vertici centrati sulla spalla.
# Cosi' i due pivot possono ruotare: riposo giu', gesto a 45 gradi.
static func _split_arms(src: ArrayMesh) -> Dictionary:
	var box := src.get_aabb()
	var shoulder_y := box.position.y + box.size.y * 0.84
	var shoulder_x := box.size.x * 0.13
	var buckets := {"body": [], "left": [], "right": []}
	for surface in range(src.get_surface_count()):
		var arrays: Array = src.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var t := 0
		while t + 2 < indices.size():
			var ids := [indices[t], indices[t + 1], indices[t + 2]]
			var cx := 0.0
			var cy := 0.0
			for id in ids:
				cx += vertices[id].x / 3.0
				cy += vertices[id].y / 3.0
			var key := "body"
			if absf(cx) > shoulder_x and cy > shoulder_y - 8.0:
				key = "right" if cx > 0.0 else "left"
			var tris: Array = buckets[key]
			for id in ids:
				tris.append({
					"v": vertices[id],
					"n": normals[id] if id < normals.size() else Vector3.UP,
					"uv": uvs[id] if id < uvs.size() else Vector2.ZERO,
				})
			t += 3

	var result := {}
	for key in buckets.keys():
		var tris: Array = buckets[key]
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var coords := PackedVector2Array()
		var idx := PackedInt32Array()
		var pivot := Vector3((1.0 if key == "right" else -1.0) * shoulder_x, shoulder_y, 0.0)
		var n := 0
		for entry: Dictionary in tris:
			var offset := Vector3.ZERO if key == "body" else pivot
			verts.append((entry["v"] as Vector3) - offset)
			norms.append(entry["n"] as Vector3)
			coords.append(entry["uv"] as Vector2)
			idx.append(n)
			n += 1
		var array_data := []
		array_data.resize(Mesh.ARRAY_MAX)
		array_data[Mesh.ARRAY_VERTEX] = verts
		array_data[Mesh.ARRAY_NORMAL] = norms
		array_data[Mesh.ARRAY_TEX_UV] = coords
		array_data[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, array_data)
		result[key] = {"mesh": mesh, "pivot": pivot}
	return result


static func _model_bounds(node: Node3D, parent: Transform3D, state: Dictionary) -> void:
	var here := parent * node.transform
	var part := node as MeshInstance3D
	if part != null and part.mesh != null:
		var box := here * part.mesh.get_aabb()
		if state["has"]:
			state["aabb"] = (state["aabb"] as AABB).merge(box)
		else:
			state["aabb"] = box
			state["has"] = true
	for child in node.get_children():
		if child is Node3D:
			_model_bounds(child as Node3D, here, state)


static func _play(scene: Node, stream: AudioStream) -> void:
	if stream == null:
		return
	var a := AudioStreamPlayer.new()
	a.stream = stream
	a.bus = GameSettings.BUS_SFX
	scene.add_child(a)
	a.finished.connect(a.queue_free)
	a.play()


static func _particles(count: int, c1: Color, c2: Color, vmin: float, vmax: float, life: float, size: float, damp: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = count
	p.lifetime = life
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.damping_min = damp
	p.damping_max = damp * 1.5
	p.gravity = Vector3(0.0, -1.5, 0.0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ramp := Gradient.new()
	ramp.set_color(0, c1)
	ramp.set_color(1, Color(c2, 0.0))
	ramp.add_point(0.4, c2)
	p.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _glow_texture()
	q.material = m
	p.mesh = q
	p.emitting = true
	return p


static func _glow_texture() -> GradientTexture2D:
	if _glow == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 128
		_glow.height = 128
	return _glow


# Esplosione sintetica (rumore filtrato + botto basso + tintinnio): nessun file audio necessario
static func _boom_stream() -> AudioStreamWAV:
	if _boom != null:
		return _boom
	var rate := 22050
	var data := PackedByteArray()
	data.resize(rate * 2)
	var lp := 0.0
	for i in rate:
		var t := float(i) / rate
		lp += (randf() * 2.0 - 1.0 - lp) * 0.12
		var v := (lp * 1.6 + sin(TAU * (70.0 - 40.0 * t) * t) * 0.9) * exp(-t * 3.5)
		v += sin(TAU * 1800.0 * t) * exp(-t * 9.0) * 0.25
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	_boom = AudioStreamWAV.new()
	_boom.format = AudioStreamWAV.FORMAT_16_BITS
	_boom.mix_rate = rate
	_boom.stereo = false
	_boom.data = data
	return _boom
