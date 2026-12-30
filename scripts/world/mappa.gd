class_name GameMap
extends Node3D

# San Cataldo. I settori mantengono le coordinate del GLB. Le collisioni sono
# già trasformate in unità di gioco e restano disponibili per missioni lontane.
const TILES := preload("res://san_cataldo/sectors.gd").TILES
const CITY_SCALE := 0.376
const BASE_Y := 634.0
const HALF := 1560.0 * CITY_SCALE
const SPAWN_LOCAL := Vector3(1.128, -0.10, 2.256)
const TERRAIN_MASK := 1 << 14
const VIEW_RADIUS := 175.0
var city_root: Node3D
var collider_count := 0
var _tiles := {}
var districts
var _finish := preload("res://san_cataldo/hd/finish.gd").shared()
var _pending := {}
var _last := Vector2.INF
var _focus := Vector2.ZERO

func _ready() -> void:
	add_to_group("game_map")
	city_root = Node3D.new()
	city_root.name = "SanCataldo"
	city_root.scale = Vector3.ONE * CITY_SCALE
	city_root.position.y = -BASE_Y * CITY_SCALE
	add_child(city_root)
	for tile in TILES:
		var terrain := StaticBody3D.new()
		terrain.collision_layer = 1 | TERRAIN_MASK
		terrain.add_to_group("map_ground")
		var shape := CollisionShape3D.new()
		shape.shape = load("res://san_cataldo/physics/%s.res" % tile[0])
		terrain.add_child(shape)
		add_child(terrain)
		collider_count += 1
	var square := preload("res://san_cataldo/hd/piazza.gd").new()
	square.name = "Piazza"
	add_child(square)
	add_child(preload("res://san_cataldo/hd/architecture.gd").new())
	districts = preload("res://san_cataldo/hd/districts.gd").new()
	add_child(districts)
	focus_at(SPAWN_LOCAL)

func get_spawn_point() -> Vector3:
	return to_global(SPAWN_LOCAL)

func get_bounds() -> Rect2:
	return Rect2(-HALF, -HALF, 2.0 * HALF, 2.0 * HALF)

func is_inside(pos: Vector3) -> bool:
	return pos.is_finite() and pos.y > -65.0 and pos.y < 60.0 and get_bounds().has_point(Vector2(pos.x, pos.z))

# La maschera supplementare evita che tetti di auto o personaggi diventino suolo.
func surface(pos: Vector3, min_normal := 0.0) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(Vector3(pos.x, 70, pos.z), Vector3(pos.x, -70, pos.z), TERRAIN_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.normal.y < min_normal:
		return Vector3.INF
	return hit.position

func street(pos: Vector3) -> Vector3:
	var p := surface(pos, 0.82)
	if not p.is_finite():
		return Vector3.INF
	# Scarta tetti e bordi di scarpate se la strada intorno è molto più bassa.
	for axis in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var neighbor := surface(p + axis * 4.5)
		if neighbor.is_finite() and p.y - neighbor.y > 1.65:
			return Vector3.INF
	return p

func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null and Vector2(player.position.x, player.position.z).distance_to(_last) > 10:
		focus_at(player.global_position)
	for path in _pending.keys():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var tile: Array = _pending[path]
		_pending.erase(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var scene := ResourceLoader.load_threaded_get(path) as PackedScene
			if _near(tile, VIEW_RADIUS + 35.0):
				_attach(tile[0], scene)
		else:
			push_error("Settore non caricato: " + str(path))
		break

func _near(tile: Array, radius: float) -> bool:
	var rect: Rect2 = tile[1]
	return tile[0] == "Centro" or rect.grow(radius / CITY_SCALE).has_point(_focus)

func focus_at(pos: Vector3) -> void:
	districts.focus_at(pos)
	_last = Vector2(pos.x, pos.z)
	_focus = _last / CITY_SCALE
	for tile in TILES:
		var key: String = tile[0]
		if _tiles.has(key):
			if not _near(tile, VIEW_RADIUS + 45.0):
				_tiles[key].queue_free()
				_tiles.erase(key)
			continue
		if not _near(tile, VIEW_RADIUS):
			continue
		var path := "res://san_cataldo/%s.glb" % key
		if _near(tile, 50.0):
			var scene: PackedScene
			if _pending.erase(path):
				scene = ResourceLoader.load_threaded_get(path) as PackedScene
			else:
				scene = load(path) as PackedScene
			_attach(key, scene)
		elif not _pending.has(path) and ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
			_pending[path] = tile

func _attach(key: String, scene: PackedScene) -> void:
	if scene == null or _tiles.has(key):
		return
	var root := scene.instantiate() as Node3D
	root.name = key.replace(".", "_")
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(i) as StandardMaterial3D
			if mat != null:
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
				if mat.albedo_texture == null and mat.emission_enabled:
					mat.albedo_texture = mat.emission_texture
				mat.emission_enabled = false
				mat.roughness = 1.0
				mat.metallic = 0.0
				mat.metallic_specular = 0.1
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				if key == "Centro":
					var label := mat.resource_name.to_lower()
					var kind := "timber" if "door" in label or "fin_" in label else "concrete"
					var amount := .12 if mat.albedo_texture else .55
					if mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
						mesh.set_surface_override_material(i,preload("res://san_cataldo/hd/finish.gd").object_surface(kind,mat,false,amount))
					else:
						mat.normal_enabled = true
						mat.normal_texture = preload("res://san_cataldo/hd/concrete_wall_004_nor_gl.jpg")
						mat.normal_scale = .025
				elif mat.albedo_texture != null:
					var detail := _finish.duplicate() as ShaderMaterial
					detail.set_shader_parameter("survey", mat.albedo_texture)
					mesh.set_surface_override_material(i, detail)
	city_root.add_child(root)
	_tiles[key] = root

func _exit_tree() -> void:
	# Rilascia le richieste ancora in corso se si torna al menu durante un viaggio.
	for path in _pending:
		ResourceLoader.load_threaded_get(path)
	_pending.clear()
