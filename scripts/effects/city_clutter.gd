class_name CityClutter
extends Node3D

# Minghiate sparse per la citta': cassonetti, casse di Tennent's, divani abbandonati, motorini caduti,
# bidoni col fuoco, paperelle giganti... servono a riempire il vuoto della mappa.
# Posizionamento "strategico": griglia con scarti casuali (stesso seme = stessa citta' a ogni partita),
# contro i muri dove ce ne sono, solo oggetti piccoli nelle vie strette, composizioni nelle piazze aperte,
# mai sul punto di partenza ne' sui punti di comparsa dei nemici. Tutte le manopole sono qui sotto.

const SEED := 20261106
const MAX_PROPS := 45
const GRID := 5.0
const KEEP_AWAY_START := 9.0
const KEEP_AWAY_SPAWN := 3.0
const MIN_GAP := 3.2
const WALL_RAY := 4.0
const NARROW_STREET := 5.0       # se i muri opposti sono piu' vicini di cosi' (m), solo oggetti piccoli
const ACCEPT_CHANCE := 0.55

const BIG_AT_WALL := [&"cassonetto", &"frigo", &"divano", &"casse", &"tv", &"bidone_fuoco", &"motorino", &"panchina", &"tires", &"tavolo"]
const SMALL := [&"cono", &"cartello", &"bidone", &"lattine"]
const OPEN_AREA := [&"party", &"paperella", &"motorino", &"tires", &"cono", &"cartello", &"bidone_fuoco", &"tavolo"]

# Asset veri dai pacchetti (low poly, texture incorporate): arredi in legno.
# Le auto non sono piu' arredo statico: sono guidabili e le piazza VehicleFleet.
const WOODEN_SCENE := "res://assets/packs/wooden/LowPolyWooden-ByHatty.blend"
const WOODEN_SCALE := 0.225   # il .blend non e' in metri: a 0.225 sedia ~0.6 m, tavolo ~0.42 m
const MAX_TAVOLI := 2
const MAX_PANCHE := 2

var rng := RandomNumberGenerator.new()
var placed: Array[Vector3] = []
var mats := {}
var ground_y := 0.0
var space: PhysicsDirectSpaceState3D
var avoid: Array[Vector3] = []
var count := 0
var tavolo_count := 0
var loose_props: Array[Node3D] = []
var ambient_motion_timer := 13.0
var _mood_glows: Array[StandardMaterial3D] = []


func _ready() -> void:
	GameSettings.color_mood_changed.connect(_apply_mood)
	rng.seed = SEED
	var map: GameMap = null
	var player: Node3D = null
	var tries := 0
	while (map == null or player == null) and tries < 60:
		await get_tree().physics_frame
		map = get_tree().get_first_node_in_group("game_map") as GameMap
		player = get_tree().get_first_node_in_group("player") as Node3D
		tries += 1
	if map == null or player == null:
		return
	await get_tree().physics_frame   # la collisione della mappa (trimesh) deve essere pronta
	await get_tree().physics_frame
	space = get_world_3d().direct_space_state
	ground_y = player.global_position.y
	avoid.append(player.global_position)
	# Piazzole delle auto guidabili: nessun oggetto deve comparire sopra o accanto.
	var vehicle_spots = get_parent().get_meta("vehicle_spots", [])
	for spot in vehicle_spots:
		avoid.append(spot)
	var spawns = get_parent().get("spawn_points")
	var spawn_list: Array[Vector3] = []
	if spawns != null:
		for s in spawns:
			spawn_list.append(s)
	var rect := map.get_bounds()
	var cells: Array[Vector2] = []
	var x := rect.position.x + GRID * 0.5
	while x < rect.end.x:
		var z := rect.position.y + GRID * 0.5
		while z < rect.end.y:
			cells.append(Vector2(x + rng.randf_range(-2.0, 2.0), z + rng.randf_range(-2.0, 2.0)))
			z += GRID
		x += GRID
	for i in range(cells.size() - 1, 0, -1):   # mescola con il nostro seme
		var j := rng.randi_range(0, i)
		var tmp := cells[i]
		cells[i] = cells[j]
		cells[j] = tmp
	# Prima i pezzi grossi: qualche panca deve comparire sempre,
	# altrimenti con questo seme la scelta casuale puo' non pescarla mai.
	var panche := 0
	for c in cells:
		if panche >= MAX_PANCHE:
			break
		if _try_place(c, spawn_list, &"panchina", true):
			panche += 1
	for c in cells:
		if count >= MAX_PROPS:
			break
		if rng.randf() > ACCEPT_CHANCE:
			continue
		_try_place(c, spawn_list)


func _process(delta: float) -> void:
	# Ogni tanto un oggetto leggero sembra assestarsi da solo. Movimento raro e minimo.
	if loose_props.is_empty():
		return
	ambient_motion_timer -= delta
	if ambient_motion_timer > 0.0:
		return
	ambient_motion_timer = rng.randf_range(14.0, 27.0)
	var prop := loose_props[rng.randi_range(0, loose_props.size() - 1)]
	if not is_instance_valid(prop) or prop.is_queued_for_deletion():
		loose_props.erase(prop)
		return
	var base_yaw := prop.rotation.y
	var nudge := rng.randf_range(-0.035, 0.035)
	var tw := prop.create_tween()
	tw.tween_property(prop, "rotation:y", base_yaw + nudge, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(prop, "rotation:y", base_yaw, 0.48).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _is_free(center: Vector3, radius: float) -> bool:
	var shape := SphereShape3D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, center)
	params.collision_mask = 0xFFFFFFFF
	return space.intersect_shape(params, 1).is_empty()


# Controllo con scatola ruotata: la sfera non basta per gli oggetti larghi appoggiati al muro
# (un'auto lunga 3.6 m verrebbe scartata sempre perche' la sfera entra nel muro).
func _is_free_box(center: Vector3, half: Vector3, yaw: float) -> bool:
	var shape := BoxShape3D.new()
	shape.size = half * 2.0
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis(Vector3.UP, yaw), center)
	params.collision_mask = 0xFFFFFFFF
	return space.intersect_shape(params, 1).is_empty()


func _try_place(c: Vector2, spawn_list: Array[Vector3], force_kind: StringName = &"", require_wall: bool = false) -> bool:
	var from := Vector3(c.x, ground_y + 1.6, c.y)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -3.2, 0.0)))
	if hit.is_empty():
		return false
	var pos: Vector3 = hit["position"]
	if (hit["normal"] as Vector3).y < 0.92 or absf(pos.y - ground_y) > 0.7:
		return false
	for a in avoid:
		if Vector2(a.x, a.z).distance_to(c) < KEEP_AWAY_START:
			return false
	for s in spawn_list:
		if Vector2(s.x, s.z).distance_to(c) < KEEP_AWAY_SPAWN:
			return false
	for p in placed:
		if Vector2(p.x, p.z).distance_to(c) < MIN_GAP:
			return false
	if not _is_free(pos + Vector3(0.0, 0.95, 0.0), 0.8):
		return false
	# Muri vicini: 4 raggi orizzontali (+x, -x, +z, -z)
	var dirs := [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
	var dists: Array[float] = []
	var nearest := WALL_RAY
	var wall_normal := Vector3.ZERO
	var wall_point := Vector3.ZERO
	var eye := pos + Vector3(0.0, 0.9, 0.0)
	for d in dirs:
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + (d as Vector3) * WALL_RAY))
		var dist := WALL_RAY if h.is_empty() else eye.distance_to(h["position"])
		dists.append(dist)
		if dist < nearest:
			nearest = dist
			wall_normal = Vector3((h["normal"] as Vector3).x, 0.0, (h["normal"] as Vector3).z).normalized()
			wall_point = h["position"]
	var narrow: bool = (dists[0] + dists[1] < NARROW_STREET) or (dists[2] + dists[3] < NARROW_STREET)
	var at_wall := nearest < WALL_RAY and wall_normal != Vector3.ZERO
	if require_wall and (not at_wall or narrow):
		return false
	var pool: Array = SMALL if narrow else (BIG_AT_WALL if at_wall else OPEN_AREA)
	var kind: StringName = force_kind if force_kind != &"" else pool[rng.randi_range(0, pool.size() - 1)]
	# Le composizioni da tavolo sono pochi pezzi: oltre il limite si ripiega sulle casse.
	if kind == &"tavolo" and tavolo_count >= MAX_TAVOLI:
		if force_kind != &"":
			return false
		kind = &"casse"
	var prop := _build(kind)
	if prop == null:
		return false
	var half: Vector3 = prop.get_meta("half", Vector3(0.3, 0.3, 0.3))
	var yaw := rng.randf_range(0.0, TAU)
	if at_wall and not narrow:
		# Appoggiato al muro, col fronte verso la strada
		pos = wall_point + wall_normal * (half.z + 0.15)
		pos.y = hit["position"].y
		yaw = atan2(wall_normal.x, wall_normal.z) + rng.randf_range(-0.2, 0.2)
		if not _is_free_box(pos + Vector3(0.0, 0.95, 0.0), Vector3(half.x * 0.9, 0.45, half.z * 0.9), yaw):
			prop.queue_free()
			return false
	add_child(prop)
	prop.global_position = pos
	prop.rotation.y = yaw
	placed.append(pos)
	if kind == &"tavolo":
		tavolo_count += 1
	if kind == &"cono" or kind == &"lattine":
		loose_props.append(prop)
	count += 1
	# Satelliti: un po' di lattine o coni attorno all'oggetto principale.
	# Niente satelliti dentro auto e arredi: sono composizioni gia' complete.
	if rng.randf() < 0.4 and not narrow and kind != &"tavolo" and kind != &"panchina":
		var extra := _build(&"lattine" if rng.randf() < 0.6 else &"cono")
		if extra != null:
			add_child(extra)
			loose_props.append(extra)
			extra.global_position = pos + Vector3(rng.randf_range(-1.1, 1.1), 0.0, rng.randf_range(-1.1, 1.1))
			extra.rotation.y = rng.randf_range(0.0, TAU)
	return true


# --- Costruzione degli oggetti (low poly, materiali del gioco) ---

func _mat(color: Color) -> ShaderMaterial:
	var key := color.to_html()
	if not mats.has(key):
		mats[key] = PlayerSkins.material(color)
	return mats[key]


func _box(parent: Node3D, size: Vector3, color: Color, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = PlayerSkins.box(size)
	mi.material_override = _mat(color)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, radius: float, height: float, color: Color, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, top_radius: float = -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(color)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _glow(parent: Node3D, size: Vector3, color: Color, pos: Vector3) -> StandardMaterial3D:
	var mi := MeshInstance3D.new()
	mi.mesh = PlayerSkins.box(size)
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.6
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return m


# Riapplica il colore dello slider al bagliore del bidone col fuoco.
func _apply_mood() -> void:
	var c := ColorMood.fire_glow()
	for m in _mood_glows:
		if is_instance_valid(m):
			m.albedo_color = c
			m.emission = c


# Radice con collisione a scatola (half = semi-dimensioni); solid=false per i dettagli da calpestare
func _root(half: Vector3, solid: bool = true) -> Node3D:
	var root: Node3D
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = half * 2.0
		shape.shape = box
		shape.position.y = half.y
		body.add_child(shape)
		root = body
	else:
		root = Node3D.new()
	root.set_meta("half", half)
	return root


func _wooden_source() -> Node:
	var scene := load(WOODEN_SCENE) as PackedScene
	if scene == null:
		return null
	return scene.instantiate()


# Copia un singolo mobile dal .blend (che contiene tutti i pezzi sparsi nella scena originale)
# dentro un pivot compatto: centrato in X/Z e appoggiato a terra. Scala fissa WOODEN_SCALE.
func _wooden_piece(parent: Node3D, source: Node, piece: String, at: Vector3, yaw_deg: float = 0.0) -> void:
	var found := source.find_child(piece, true, false) as MeshInstance3D
	if found == null:
		return
	var copy := found.duplicate() as MeshInstance3D
	copy.rotation = Vector3.ZERO
	copy.scale = Vector3.ONE
	_texture_nearest(copy)
	var pivot := Node3D.new()
	pivot.position = at
	pivot.rotation_degrees.y = yaw_deg
	pivot.scale = Vector3.ONE * WOODEN_SCALE
	parent.add_child(pivot)
	var aabb := found.mesh.get_aabb()
	copy.position = Vector3(-aabb.get_center().x, -aabb.position.y, -aabb.get_center().z)
	pivot.add_child(copy)


func _has_wooden_piece(source: Node, piece: String) -> bool:
	return source.find_child(piece, true, false) is MeshInstance3D


# Filtro nearest sulle texture incorporate: il resto della citta' e' in stile PSX.
func _texture_nearest(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for i in range(mi.mesh.get_surface_count()):
		var mat := mi.mesh.surface_get_material(i)
		if mat is BaseMaterial3D:
			var dup := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			dup.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			mi.set_surface_override_material(i, dup)


# Applica il filtro nearest a tutto cio' che sta sotto un nodo importato.
func _texture_nearest_tree(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		_texture_nearest(n as MeshInstance3D)


func _build(kind: StringName) -> Node3D:
	match kind:
		&"cassonetto":
			var r := _root(Vector3(0.55, 0.6, 0.4))
			_box(r, Vector3(1.0, 1.1, 0.7), Color(0.15, 0.34, 0.2), Vector3(0, 0.55, 0))
			_box(r, Vector3(1.06, 0.1, 0.76), Color(0.1, 0.22, 0.14), Vector3(0, 1.15, 0))
			return r
		&"frigo":
			var r := _root(Vector3(0.4, 0.8, 0.4))
			_box(r, Vector3(0.7, 1.6, 0.65), Color(0.82, 0.8, 0.74), Vector3(0, 0.8, 0), Vector3(0, 0, rng.randf_range(-6.0, 6.0)))
			_box(r, Vector3(0.04, 0.5, 0.06), Color(0.2, 0.2, 0.2), Vector3(0.25, 1.0, 0.34))
			return r
		&"divano":
			var r := _root(Vector3(0.9, 0.45, 0.4))
			_box(r, Vector3(1.8, 0.4, 0.8), Color(0.55, 0.22, 0.22), Vector3(0, 0.2, 0))
			_box(r, Vector3(1.8, 0.55, 0.2), Color(0.45, 0.17, 0.17), Vector3(0, 0.65, -0.3))
			for sx in [-0.9, 0.9]:
				_box(r, Vector3(0.18, 0.5, 0.8), Color(0.45, 0.17, 0.17), Vector3(sx, 0.45, 0))
			return r
		&"casse":
			var r := _root(Vector3(0.5, 0.45, 0.3))
			var crate := Color(0.78, 0.2, 0.16)   # casse di birra rosse
			_box(r, Vector3(0.5, 0.4, 0.35), crate, Vector3(-0.26, 0.2, 0))
			_box(r, Vector3(0.5, 0.4, 0.35), crate, Vector3(0.26, 0.2, 0))
			_box(r, Vector3(0.5, 0.4, 0.35), Color(0.83, 0.7, 0.33), Vector3(0.0, 0.6, 0), Vector3(0, rng.randf_range(-12.0, 12.0), 0))
			return r
		&"tv":
			var r := _root(Vector3(0.4, 0.45, 0.3))
			_box(r, Vector3(0.7, 0.4, 0.5), Color(0.36, 0.26, 0.18), Vector3(0, 0.2, 0))
			_box(r, Vector3(0.6, 0.5, 0.45), Color(0.3, 0.3, 0.3), Vector3(0, 0.65, 0))
			_glow(r, Vector3(0.44, 0.32, 0.02), Color(0.25, 0.8, 0.6), Vector3(0, 0.65, 0.23))
			return r
		&"bidone_fuoco":
			var r := _root(Vector3(0.35, 0.5, 0.35))
			_cyl(r, 0.3, 0.9, Color(0.22, 0.2, 0.2), Vector3(0, 0.45, 0))
			var fire := _glow(r, Vector3(0.36, 0.1, 0.36), ColorMood.fire_glow(), Vector3(0, 0.92, 0))
			_mood_glows.append(fire)
			var light := FlickerLight.new()
			light.base_energy = 1.4
			light.flicker_amount = 0.25
			light.omni_range = 7.0
			light.light_color = Color(1.0, 0.55, 0.2)
			light.shadow_enabled = false
			light.position = Vector3(0, 1.3, 0)
			r.add_child(light)
			return r
		&"bidone":
			var r := _root(Vector3(0.3, 0.45, 0.3))
			_cyl(r, 0.28, 0.9, Color(0.25, 0.3, 0.33), Vector3(0, 0.45, 0))
			return r
		&"tires":
			var r := _root(Vector3(0.4, 0.3, 0.4))
			var rub := Color(0.1, 0.1, 0.11)
			_cyl(r, 0.36, 0.2, rub, Vector3(0, 0.1, 0))
			_cyl(r, 0.36, 0.2, rub, Vector3(0.03, 0.3, 0.02))
			_cyl(r, 0.34, 0.2, rub, Vector3(0.45, 0.28, 0.1), Vector3(0, 0, 70.0))
			return r
		&"motorino":
			var r := _root(Vector3(0.45, 0.5, 0.65))
			var paint: Color = [Color(0.78, 0.62, 0.2), Color(0.3, 0.5, 0.6), Color(0.6, 0.25, 0.25)][rng.randi_range(0, 2)]
			var tilt := Vector3(0, 0, 14.0)   # caduto di lato contro qualcosa
			_box(r, Vector3(0.36, 0.45, 1.1), paint, Vector3(0, 0.5, 0), tilt)
			_box(r, Vector3(0.34, 0.1, 0.5), Color(0.1, 0.1, 0.1), Vector3(0, 0.82, -0.1), tilt)
			_cyl(r, 0.27, 0.12, Color(0.08, 0.08, 0.08), Vector3(0.05, 0.27, 0.5), Vector3(0, 0, 90.0))
			_cyl(r, 0.27, 0.12, Color(0.08, 0.08, 0.08), Vector3(0.05, 0.27, -0.5), Vector3(0, 0, 90.0))
			_box(r, Vector3(0.6, 0.05, 0.05), Color(0.2, 0.2, 0.2), Vector3(0, 0.95, 0.45), tilt)
			return r
		&"panchina":
			# Panca vera dal pacchetto in legno (0.75 x 0.24 x 0.26 m a scala 0.225).
			var r := _root(Vector3(0.38, 0.24, 0.14))
			var source := _wooden_source()
			var real := source != null and _has_wooden_piece(source, "Bench")
			if real:
				_wooden_piece(r, source, "Bench", Vector3.ZERO)
			if source != null:
				source.free()
			if not real:
				# Segnaposto se il .blend non e' disponibile.
				var wood := Color(0.4, 0.28, 0.18)
				_box(r, Vector3(0.75, 0.04, 0.21), wood, Vector3(0, 0.225, 0))
				_box(r, Vector3(0.75, 0.18, 0.03), wood, Vector3(0, 0.375, -0.1), Vector3(-8, 0, 0))
				for lx in [-0.33, 0.33]:
					_box(r, Vector3(0.03, 0.225, 0.2), Color(0.15, 0.15, 0.15), Vector3(lx, 0.11, 0))
			return r
		&"tavolo":
			# Tavolo largo + due sedie dal .blend. Il piano e' a ~0.42 m: sopra restano un paio di lattine.
			var r := _root(Vector3(0.53, 0.3, 0.65))
			var source := _wooden_source()
			if source != null:
				_wooden_piece(r, source, "Wide Table", Vector3.ZERO)
				_wooden_piece(r, source, "Chair", Vector3(0.0, 0.0, 0.42), 180.0)
				_wooden_piece(r, source, "Chair 2", Vector3(0.0, 0.0, -0.42), 0.0)
				source.free()
			for i in range(2):
				_cyl(r, 0.025, 0.06, Color(0.8, 0.12, 0.1), Vector3(rng.randf_range(-0.22, 0.22), 0.45, rng.randf_range(-0.18, 0.18)))
			return r
		&"cono":
			var r := _root(Vector3(0.2, 0.3, 0.2), false)
			_box(r, Vector3(0.42, 0.04, 0.42), Color(0.9, 0.4, 0.1), Vector3(0, 0.02, 0))
			_cyl(r, 0.18, 0.6, Color(0.95, 0.42, 0.08), Vector3(0, 0.34, 0), Vector3.ZERO, 0.03)
			_cyl(r, 0.1, 0.1, Color(0.9, 0.9, 0.88), Vector3(0, 0.38, 0), Vector3.ZERO, 0.08)
			if rng.randf() < 0.3:
				r.rotation_degrees.z = 80.0   # cono a terra
			return r
		&"cartello":
			var r := _root(Vector3(0.1, 1.0, 0.1))
			_cyl(r, 0.03, 2.0, Color(0.35, 0.37, 0.38), Vector3(0, 1.0, 0))
			var plate: Color = [Color(0.15, 0.3, 0.6), Color(0.7, 0.15, 0.15), Color(0.85, 0.7, 0.2)][rng.randi_range(0, 2)]
			_box(r, Vector3(0.5, 0.5, 0.03), plate, Vector3(0, 1.85, 0.05), Vector3(rng.randf_range(-6.0, 6.0), 0, rng.randf_range(-10.0, 10.0)))
			_box(r, Vector3(0.3, 0.06, 0.035), Color(0.92, 0.92, 0.9), Vector3(0, 1.85, 0.075))
			return r
		&"lattine":
			var r := _root(Vector3(0.2, 0.06, 0.2), false)
			for i in range(rng.randi_range(3, 5)):
				_cyl(r, 0.05, 0.12, Color(0.8, 0.12, 0.1), Vector3(rng.randf_range(-0.4, 0.4), 0.05, rng.randf_range(-0.4, 0.4)), Vector3(88.0 * rng.randi_range(0, 1), rng.randf_range(0, 180.0), 0.0))
			return r
		&"paperella":
			var r := _root(Vector3(0.55, 0.7, 0.55))
			var yellow := Color(0.95, 0.8, 0.15)
			var body := MeshInstance3D.new()
			body.mesh = PlayerSkins.ball(0.55)
			body.material_override = _mat(yellow)
			body.position = Vector3(0, 0.55, 0)
			r.add_child(body)
			var head := MeshInstance3D.new()
			head.mesh = PlayerSkins.ball(0.3)
			head.material_override = _mat(yellow)
			head.position = Vector3(0, 1.1, 0.35)
			r.add_child(head)
			_box(r, Vector3(0.22, 0.07, 0.25), Color(0.9, 0.4, 0.1), Vector3(0, 1.08, 0.7))
			return r
		&"party":
			var r := _root(Vector3(0.9, 0.5, 0.9))
			# Tavolino di plastica con sedie, ombrellone e lattine: la festa e' gia' finita
			_cyl(r, 0.45, 0.05, Color(0.9, 0.9, 0.88), Vector3(0, 0.72, 0))
			_cyl(r, 0.04, 0.72, Color(0.85, 0.85, 0.83), Vector3(0, 0.36, 0))
			for sx in [-0.8, 0.8]:
				_box(r, Vector3(0.4, 0.05, 0.4), Color(0.9, 0.9, 0.88), Vector3(sx, 0.42, 0.1), Vector3(0, rng.randf_range(-30.0, 30.0), 0))
				_box(r, Vector3(0.4, 0.4, 0.05), Color(0.9, 0.9, 0.88), Vector3(sx, 0.65, 0.3), Vector3(0, 0, 0))
			_cyl(r, 0.03, 2.2, Color(0.3, 0.3, 0.3), Vector3(0, 1.1, 0))
			_cyl(r, 1.1, 0.3, Color(0.6, 0.15, 0.2), Vector3(0, 2.15, 0), Vector3.ZERO, 0.05)
			for i in range(4):
				_cyl(r, 0.05, 0.12, Color(0.8, 0.12, 0.1), Vector3(rng.randf_range(-0.3, 0.3), 0.8, rng.randf_range(-0.3, 0.3)))
			return r
	return null
