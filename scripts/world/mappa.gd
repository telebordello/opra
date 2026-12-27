class_name GameMap
extends Node3D

# Mappa di gioco: una citta' completa (assets/models/mappa/city.glb, Low-Poly City Kit).
# La minimappa e la mappa a schermo intero (tasto M) usano i bounds della citta'.
# I marker facoltativi sono nodi MapMarker nel gruppo "map_marker".
#
# Collisioni: il modello non viene mai usato come trimesh (1836 mesh, spigoli a
# scala ridotta). Il suolo e' un unico piano orizzontale; ogni oggetto solido
# del kit (edifici, auto, lampioni, panchine...) diventa una scatola AABB;
# strade, prato, piazze, alberi e arredi "morbidi" non hanno collisione.

const CITY_SCENE_PATH := "res://assets/models/mappa/city.glb"
# MISURA D'UOMO: il protagonista e' alto ~0,64 unita' (una persona di ~1,70 m),
# quindi 1 unita' di gioco = ~2,65 m reali. Il kit e' modellato in metri veri:
# moltiplicarlo per 0,376 lo porta a misura d'uomo (strade ~7,5 m, palazzi 3-7 m).
const CITY_SCALE := 0.376
# Quota del piano d'appoggio: le strade visibili stanno a 0.15*CITY_SCALE (~0.056).
const GROUND_Y := 0.07
const GROUND_HALF_X := 86.0
const GROUND_HALF_Z := 78.0
# Muri perimetrali invisibili (le mura del kit sono alte solo 1,3 m in metri veri).
const WALL_X := 75.2
const WALL_Z := 66.2
const WALL_HEIGHT := 14.0
# Punto di partenza: incrocio aperto verificato sul kit (locale -66, 54), scalato.
const SPAWN_LOCAL := Vector3(-24.8, GROUND_Y + 0.06, 20.3)

# Categorie "morbide": suolo, strade, verde e arredi senza collisione dedicata.
const SOFT_KINDS := [
	"city", "ground", "road", "roadtile", "road2way", "road3way", "road4way",
	"lawn", "plaza", "parking", "parkinglot", "path", "tree", "bush", "hedge",
	"flower", "flowerbed", "grass", "planter", "sidewalk", "curb", "crosswalk",
	"manhole", "drain", "marking", "decal", "park_fence", "park_gate", "park_pillar",
	"awning", "sign_parking", "umbrella_big", "bulbs_string", "person",
	"person_sitting", "playground", "cityedge_wall", "fastfood_shop_open",
	"park_washroom_door",
]
const DAMP_KINDS := ["sidewalk", "curb", "plaza", "parking", "parkinglot", "path"]
const MARKING_KINDS := ["marking", "decal", "crosswalk"]
const VEG_KINDS := ["lawn", "grass", "tree", "bush", "hedge", "flower", "flowerbed", "planter"]
const GRIME_SHADER := preload("res://rendering/shaders/grime_gradient.gdshader")
# Oggetti piu' bassi di cosi' (in metri veri) sono arredi a terra: ci passa sopra il piano.
const MIN_SOLID_HEIGHT := 0.5
const MIN_SOLID_FOOTPRINT := 0.35

# Crea le collisioni semplificate all'avvio.
@export var generate_collision: bool = true
# Nome mostrato sulla mappa (chiave di traduzione o testo)
@export var map_name: String = "MAP_TITLE"
# Area della mappa sul piano XZ in metri (posizione + dimensione). Vuota = calcolata dai mesh.
@export var bounds_override: Rect2 = Rect2(-76.0, -67.0, 152.0, 134.0)
# Margine aggiunto ai modelli quando l'area e' calcolata in automatico
@export var bounds_margin: float = 4.0

var city_root: Node3D
var collider_count := 0
var _grime_mat: ShaderMaterial

# Risultato bounds calcolato in modo ricorsivo (fallback senza override)
var result_found := false
var result_box := AABB()
var _bounds_cache := Rect2()
var _bounds_cached := false


func _ready() -> void:
	add_to_group("game_map")
	_load_city()
	if generate_collision:
		_build_collisions()


func _load_city() -> void:
	if not ResourceLoader.exists(CITY_SCENE_PATH):
		push_warning("GameMap: modello citta' mancante (%s)." % CITY_SCENE_PATH)
		return
	var packed := load(CITY_SCENE_PATH) as PackedScene
	if packed == null:
		push_warning("GameMap: impossibile caricare %s." % CITY_SCENE_PATH)
		return
	city_root = packed.instantiate() as Node3D
	if city_root == null:
		return
	city_root.name = "City"
	city_root.scale = Vector3.ONE * CITY_SCALE
	add_child(city_root)
	_tune_city_materials(city_root)


# Stile coerente col resto del gioco: texture nearest, superfici trattate
# per famiglia di oggetti (palette unica Noir: damp su marciapiedi e piazze,
# segnature vissute, vegetazione smorzata, edifici con grime alla base).
# I materiali del kit sono condivisi: duplicato per (sorgente, kind) e riuso.
func _tune_city_materials(root: Node3D) -> void:
	var tuned := {}
	for wrapper in root.get_children():
		var w3 := wrapper as Node3D
		if w3 == null:
			continue
		var kind := String(w3.name).to_lower().split("_")[0]
		var meshes: Array = [w3] if w3 is MeshInstance3D else w3.find_children("*", "MeshInstance3D", true, false)
		for node in meshes:
			var mi := node as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for surface in range(mi.mesh.get_surface_count()):
				var source := mi.get_active_material(surface) as BaseMaterial3D
				if source == null:
					continue
				var key := str(source.get_instance_id()) + ":" + kind
				var material := tuned.get(key) as BaseMaterial3D
				if material == null:
					material = source.duplicate() as BaseMaterial3D
					if material == null:
						continue
					_apply_kind_tune(material, source, kind)
					tuned[key] = material
				mi.set_surface_override_material(surface, material)


func _kind_in(kind: String, list: Array) -> bool:
	for k: String in list:
		if kind == k or kind.begins_with(k):
			return true
	return false


func _is_vehicle_kind(kind: String) -> bool:
	return kind.contains("car") or kind in ["bus", "truck", "van", "vehicle", "taxi"]


func _apply_kind_tune(mat: BaseMaterial3D, source: BaseMaterial3D, kind: String) -> void:
	if not (mat is StandardMaterial3D):
		return
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var c := source.albedo_color
	if _kind_in(kind, ["road", "roadtile", "road2way", "road3way", "road4way", "street", "asphalt"]):
		# Le strade vengono rivestite dal wet-asphalt di NoirRender: qui resta
		# solo la base scurita coerente.
		mat.roughness = 1.0
		mat.metallic = 0.0
		mat.albedo_color = c * Color(0.60, 0.58, 0.62)
	elif _kind_in(kind, DAMP_KINDS):
		mat.roughness = 0.55
		mat.albedo_color = c * Color(0.60, 0.59, 0.63)
		(mat as StandardMaterial3D).metallic_specular = 0.35
	elif _kind_in(kind, MARKING_KINDS):
		mat.roughness = 0.38
		mat.albedo_color = c * Color(0.38, 0.38, 0.40)
		(mat as StandardMaterial3D).metallic_specular = 0.3
	elif _kind_in(kind, VEG_KINDS):
		var g := c.get_luminance()
		mat.roughness = 1.0
		mat.albedo_color = Color(g, g, g).lerp(c, 0.55) * Color(0.55, 0.55, 0.52)
	elif _is_vehicle_kind(kind):
		mat.roughness = 0.42
		mat.metallic = 0.25
		var vg := c.get_luminance()
		mat.albedo_color = Color(vg, vg, vg).lerp(c, 0.45) * Color(0.62, 0.60, 0.62)
		(mat as StandardMaterial3D).metallic_specular = 0.6
	else:
		mat.roughness = 0.88
		mat.metallic = 0.0
		var h := fmod(float(source.get_instance_id() % 97) / 97.0, 1.0)
		mat.albedo_color = c * Color(0.60 + h * 0.05, 0.58, 0.62 - h * 0.04)
		(mat as StandardMaterial3D).metallic_specular = 0.12
		if _grime_mat == null:
			_grime_mat = ShaderMaterial.new()
			_grime_mat.shader = GRIME_SHADER
		mat.next_pass = _grime_mat


# Toggle debug (menu F9): 0 = grime spento, 1 = attivo.
func set_grime_amount(v: float) -> void:
	if _grime_mat != null:
		_grime_mat.set_shader_parameter("amount", v)


# --- Collisioni -------------------------------------------------------------

func _build_collisions() -> void:
	# 1) Piano unico d'appoggio (top a GROUND_Y).
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.add_to_group("map_ground")
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(GROUND_HALF_X * 2.0, 1.0, GROUND_HALF_Z * 2.0)
	ground_shape.shape = ground_box
	ground_shape.position = Vector3(0.0, GROUND_Y - 0.5, 0.0)
	ground.add_child(ground_shape)
	add_child(ground)

	# 2) Muri perimetrali invisibili.
	var span_x := WALL_X * 2.0 + 1.0
	var span_z := WALL_Z * 2.0 + 1.0
	_add_wall(Vector3(0.0, WALL_HEIGHT * 0.5, -WALL_Z), Vector3(span_x, WALL_HEIGHT, 1.0))
	_add_wall(Vector3(0.0, WALL_HEIGHT * 0.5, WALL_Z), Vector3(span_x, WALL_HEIGHT, 1.0))
	_add_wall(Vector3(-WALL_X, WALL_HEIGHT * 0.5, 0.0), Vector3(1.0, WALL_HEIGHT, span_z))
	_add_wall(Vector3(WALL_X, WALL_HEIGHT * 0.5, 0.0), Vector3(1.0, WALL_HEIGHT, span_z))

	# 3) Una scatola per ogni oggetto solido del kit.
	if city_root == null:
		return
	var bodies := StaticBody3D.new()
	bodies.name = "CityColliders"
	add_child(bodies)
	for child in city_root.get_children():
		if not (child is Node3D):
			continue
		var wrapper := child as Node3D
		var kind := String(wrapper.name).to_lower().split("_")[0]
		if _is_soft_kind(kind):
			continue
		var bounds := _wrapper_aabb(wrapper, city_root)
		if bounds.size == Vector3.ZERO:
			continue
		if bounds.size.y < MIN_SOLID_HEIGHT:
			continue
		if bounds.size.x < MIN_SOLID_FOOTPRINT and bounds.size.z < MIN_SOLID_FOOTPRINT:
			continue
		var world_size := bounds.size * CITY_SCALE
		var body := StaticBody3D.new()
		body.name = "Col_" + String(wrapper.name)
		body.position = bounds.get_center() * CITY_SCALE
		var shape := CollisionShape3D.new()
		var shape_box := BoxShape3D.new()
		shape_box.size = Vector3(maxf(world_size.x, 0.05), maxf(world_size.y, 0.05), maxf(world_size.z, 0.05))
		shape.shape = shape_box
		body.add_child(shape)
		bodies.add_child(body)
		collider_count += 1


func _is_soft_kind(kind: String) -> bool:
	for soft: String in SOFT_KINDS:
		if kind.begins_with(soft):
			return true
	return false


func _add_wall(at: Vector3, size: Vector3) -> void:
	var wall := StaticBody3D.new()
	wall.name = "Boundary"
	wall.position = at
	add_child(wall)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)


# AABB della mesh del wrapper, in coordinate locali di city_root (senza scala).
func _wrapper_aabb(wrapper: Node3D, root: Node3D) -> AABB:
	var merged := AABB()
	var found := false
	for node in wrapper.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var current: Node = mi
		while current != null and current != root:
			if current is Node3D:
				xf = (current as Node3D).transform * xf
			current = current.get_parent()
		var box: AABB = xf * mi.mesh.get_aabb()
		if found:
			merged = merged.merge(box)
		else:
			merged = box
			found = true
	return merged if found else AABB()


# --- Punti della mappa ------------------------------------------------------

# Punto di partenza (coordinate di mondo): strada aperta vicino al centro citta'.
func get_spawn_point() -> Vector3:
	return to_global(SPAWN_LOCAL)


# Area coperta dalla mappa (piano XZ, coordinate di mondo)
func get_bounds() -> Rect2:
	if bounds_override.size.x > 0.0 and bounds_override.size.y > 0.0:
		return bounds_override
	if _bounds_cached:
		return _bounds_cache
	result_found = false
	result_box = AABB()
	_collect_aabbs_rec(self)
	if not result_found:
		_bounds_cache = Rect2(Vector2(-40.0, -40.0), Vector2(80.0, 80.0))
	else:
		var rect := Rect2(Vector2(result_box.position.x, result_box.position.z), Vector2(result_box.size.x, result_box.size.z))
		_bounds_cache = rect.grow(bounds_margin)
	_bounds_cached = true
	return _bounds_cache


func is_inside(pos: Vector3) -> bool:
	return get_bounds().grow(1.0).has_point(Vector2(pos.x, pos.z))


func _collect_aabbs_rec(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh == null:
				continue
			var b: AABB = mi.global_transform * mi.mesh.get_aabb()
			if result_found:
				result_box = result_box.merge(b)
			else:
				result_box = b
				result_found = true
		elif child.get_child_count() > 0:
			_collect_aabbs_rec(child)
