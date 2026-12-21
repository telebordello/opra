extends Node3D

# SANATORIO - Now built on the Imersa free hospital demo (Demo_Free).
# The modular kit layout has been replaced: the assembled Imersa scene is
# the real level (L-shaped ward, ~16x18 m). Gameplay contracts stay:
#  - group "game_world" + _spawn_enemy() for story missions and ARMALI
#  - ArmaliSpawner for waves from the phone/debug menu
#  - pause menu instantiated, F9 debug overlay, NoirRender for graphics
# Collisions are generated from the structural meshes (Wall/Floor/Ceiling/
# Door/Handrail) as trimesh shapes: the glTF itself ships none.

const PLAYER_SCALE := 2.25   # capsule 0.8u del Player -> 1.80 m

const IMERSA := "res://assets/third_party/psx-abandoned-hospital-imersa/glTF/Assembled/Scene/Demo_Free.gltf"
const ENEMY_SCENE := preload("res://scenes/characters/enemy.tscn")
const VEHICLE_SCRIPT := preload("res://scripts/world/drivable_vehicle.gd")
const SUV_MODEL := "res://assets/packs/suv/suv.glb"

const STRUCTURAL_PREFIXES := ["Wall", "Floor", "Ceiling", "Door", "Handrail"]

# Mezzo compatto per le missioni con evento vehicle_entered: il Sanatorio e' un
# ospedale (corridoi e stanze), non una strada, quindi niente SUV lungo 4.2.
const STORY_VEHICLE_LENGTH := 2.6
const STORY_VEHICLE_CLEARANCE := Vector3(1.1, 0.9, 2.0)
# Piazzola preferita: la mappa Imersa non ha un garage, ma l'area aperta della
# hall vicino all'ingresso e' il posto naturale per il mezzo (si trova subito) e
# test_party conferma che la squadra passa (2.4 m). Parcheggiarlo alla porta
# stretta (3,-1) spezza il percorso dei compagni (16.5 m, fermo): per questo si
# preferisce questa piastrella aperta e non "il piu' vicino possibile".
const STORY_VEHICLE_PREFERRED_SPOT := Vector3(7.0, 0.05, 3.0)

var _map_root: Node3D
var _enemies: Node3D
var _armali_timer: Timer
var _armali_ready := false
var _floor_points: Array[Vector3] = []
var _floor_bounds := Rect2()
var _bounds := AABB()
var story_director: Node
var _pending_director_save_state: Dictionary = {}
var _flicker: Array = []   # [light, base_energy, speed, phase, amount]
var _t := 0.0


func _ready() -> void:
	add_to_group("game_world")
	_enemies = Node3D.new()
	_enemies.name = "Enemies"
	add_child(_enemies)
	add_child((load("res://scenes/menus/pause_menu.tscn") as PackedScene).instantiate())
	_build_map()
	_build_lights()
	_build_markers()

	var env_node := WorldEnvironment.new()
	env_node.environment = Environment.new()
	add_child(env_node)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	var noir := NoirRender.new()
	noir.world_environment = env_node
	noir.sun = sun
	noir.time = NoirRender.DAY_LENGTH + NoirRender.NIGHT_LENGTH * 0.45
	add_child(noir)
	# Zone colore sul nuovo layout: stanza calda a est, corridoio freddo-verde.
	noir.register_area_tint(Vector3(0.0, -1.0, -12.0), Vector3(16.0, 3.0, 6.4), Color(0.34, 0.38, 0.30), 0.30)
	add_child(preload("res://scripts/debug/debug_overlay.gd").new())

	var player := $Player as Player
	player.scale = Vector3.ONE * PLAYER_SCALE
	player.position = _spawn_point()
	player.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	# Lo stato salvato va applicato prima del director: il suo ripristino
	# decide se avviare la storia iniziale o riprendere quella del salvataggio.
	var saved_state := StoryManager.take_pending_game_state()
	if not saved_state.is_empty():
		restore_save_state(saved_state)
	_place_story_npcs(player.position)
	_setup_story_director(player)
	_spawn_story_vehicle()
	_armali_ready = true


func _process(delta: float) -> void:
	_t += delta
	for e in _flicker:
		var light: Light3D = e[0]
		if not is_instance_valid(light):
			continue
		var base: float = e[1]
		var speed: float = e[2]
		var phase: float = e[3]
		var amount: float = e[4]
		var n := sin(_t * speed + phase) * sin(_t * speed * 2.63 + phase * 1.7)
		light.light_energy = base * (1.0 - amount * (0.5 + 0.5 * n))


# --- Mappa Imersa: istanza, bounds, punti calpestabili, collisioni ------------

func _build_map() -> void:
	var packed := load(IMERSA) as PackedScene
	if packed == null:
		push_error("Sanatorio: Demo_Free Imersa non caricabile: " + IMERSA)
		return
	_map_root = packed.instantiate() as Node3D
	add_child(_map_root)
	var have := false
	for n in _map_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		_bounds = box if not have else _bounds.merge(box)
		have = true
		var nm := String(mi.name)
		if nm.begins_with("Floor"):
			var c := box.get_center()
			if absf(c.y) < 1.5:   # solo piano terra
				_floor_points.append(Vector3(c.x, 0.05, c.z))
	_compute_floor_bounds()
	_generate_collisions()
	_build_nav_graph()


func _compute_floor_bounds() -> void:
	if _floor_points.is_empty():
		_floor_bounds = Rect2()
		return
	var min_xz := Vector2(_floor_points[0].x, _floor_points[0].z)
	var max_xz := min_xz
	for p in _floor_points:
		min_xz = Vector2(minf(min_xz.x, p.x), minf(min_xz.y, p.z))
		max_xz = Vector2(maxf(max_xz.x, p.x), maxf(max_xz.y, p.z))
	_floor_bounds = Rect2(min_xz, max_xz - min_xz)


func _generate_collisions() -> void:
	var bodies := 0
	for n in _map_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := String(mi.name)
		var structural := false
		for prefix in STRUCTURAL_PREFIXES:
			if nm.begins_with(prefix):
				structural = true
				break
		if not structural:
			continue
		var faces := mi.mesh.get_faces()
		if faces.is_empty():
			continue
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var body := StaticBody3D.new()
		body.name = "Col_" + nm
		body.transform = mi.global_transform
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		add_child(body)
		bodies += 1
	print("Sanatorio: %d collider trimesh su %d punti pavimento." % [bodies, _floor_points.size()])


# --- Navigazione: grafo sui punti pavimento + A* (porte consapevoli) ---------
# I compagni seguono i waypoint del percorso quando il grafo esiste
# (gruppo "nav_graph", metodo nav_find_path); altrimenti steering diretto.

var _nav_adj := {}


func _build_nav_graph() -> void:
	add_to_group("nav_graph")
	_nav_adj.clear()
	for i in range(_floor_points.size()):
		_nav_adj[i] = []
	for i in range(_floor_points.size()):
		for j in range(i + 1, _floor_points.size()):
			if _floor_points[i].distance_to(_floor_points[j]) > 3.3:
				continue
			if _nav_clear(_floor_points[i], _floor_points[j]):
				(_nav_adj[i] as Array).append(j)
				(_nav_adj[j] as Array).append(i)
	print("Sanatorio: grafo navigazione con %d nodi." % _nav_adj.size())


func _nav_clear(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a + Vector3.UP * 0.9, b + Vector3.UP * 0.9)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _nearest_floor(p: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in range(_floor_points.size()):
		var d := _floor_points[i].distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = i
	return best


func nav_find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if _nav_adj.is_empty() or _floor_points.is_empty():
		return out
	var si := _nearest_floor(from)
	var ti := _nearest_floor(to)
	if si < 0 or ti < 0:
		return out
	if si == ti:
		out.append(_floor_points[si])
		return out
	# A* semplice sull'array aperto (50 nodi: nessuna coda heap necessaria).
	var open: Array = [si]
	var came := {}
	var g := {si: 0.0}
	var f := {si: _floor_points[si].distance_to(_floor_points[ti])}
	while not open.is_empty():
		var bi := 0
		for k in range(1, open.size()):
			if float(f.get(open[k], INF)) < float(f.get(open[bi], INF)):
				bi = k
		var cur: int = open[bi]
		open.remove_at(bi)
		if cur == ti:
			break
		for nb in (_nav_adj.get(cur, []) as Array):
			var tentative := float(g[cur]) + _floor_points[cur].distance_to(_floor_points[nb])
			if tentative < float(g.get(nb, INF)):
				came[nb] = cur
				g[nb] = tentative
				f[nb] = tentative + _floor_points[nb].distance_to(_floor_points[ti])
				if not open.has(nb):
					open.append(nb)
	if not came.has(ti):
		return out
	var rev: Array = []
	var walk := ti
	while walk != si and came.has(walk):
		rev.append(_floor_points[walk])
		walk = int(came[walk])
	rev.append(_floor_points[si])
	for i in range(rev.size() - 1, -1, -1):
		out.append(rev[i])
	return out


func _spawn_point() -> Vector3:
	if _floor_points.is_empty():
		return Vector3(8.0, 0.1, -3.0)
	# Ingresso: piastrella più vicina all'angolo sud-ovest della mappa.
	var target := Vector3(_bounds.position.x + 1.0, 0.0, _bounds.end.z - 1.0)
	var best := _floor_points[0]
	for p in _floor_points:
		if p.distance_squared_to(target) < best.distance_squared_to(target):
			best = p
	return best + Vector3(0.0, 0.1, 0.0)


# --- Area giocabile: dati per waypoint e sistemi che devono restare nel livello ---
# Il Sanatorio non ha una GameMap: chi deve piazzare un segnaposto usa questi
# dati invece di inventare coordinate nel vuoto.

func get_waypoint_bounds() -> Rect2:
	return _floor_bounds


func get_waypoint_floor_points() -> Array[Vector3]:
	return _floor_points.duplicate()


func snap_waypoint_to_floor(point: Vector3) -> Vector3:
	if _floor_points.is_empty():
		return point
	var clamped := Vector2(
		clampf(point.x, _floor_bounds.position.x, _floor_bounds.end.x),
		clampf(point.z, _floor_bounds.position.y, _floor_bounds.end.y)
	)
	var best := _floor_points[0]
	var best_d := INF
	for p in _floor_points:
		var d := Vector2(p.x - clamped.x, p.z - clamped.y).length_squared()
		if d < best_d:
			best_d = d
			best = p
	return best


# --- Storia: stesso cablaggio della vecchia scena principale (main.gd) -------

func _setup_story_director(player: Player) -> void:
	var director_script: Script = preload("res://scripts/story/story_director.gd")
	story_director = director_script.new()
	story_director.name = "StoryDirector"
	add_child(story_director)
	if story_director.has_method("setup"):
		story_director.call("setup", self, player)
	# Il Sanatorio non ha la sequenza d'apertura della vecchia mappa citta':
	# il flag dell'intro viene consumato qui.
	StoryManager.take_pending_intro()
	# Salvataggi vecchi senza "director": ripristino vuoto e catena iniziale
	# come prima (start_initial_story e' idempotente sugli stati avanzati).
	var director_saved := take_pending_director_save_state()
	if not director_saved.is_empty() and story_director.has_method("restore_save_state"):
		story_director.call("restore_save_state", director_saved)
	else:
		story_director.call_deferred("start_initial_story")


# --- Salvataggio: stato del director nel payload (stesso contratto di main.gd) -
# Prima il Sanatorio non esponeva capture/restore: StoryManager ripiegava sullo
# stato gia' salvato e il director ripartiva sempre da start_initial_story.

func _story_player() -> Player:
	return get_node_or_null("Player") as Player


func capture_save_state() -> Dictionary:
	var story_player := _story_player()
	var player_state: Dictionary = story_player.capture_save_state() if is_instance_valid(story_player) else {}
	var director_state: Dictionary = {}
	if is_instance_valid(story_director) and story_director.has_method("capture_save_state"):
		director_state = story_director.call("capture_save_state")
	return {
		"player": player_state,
		"director": director_state
	}


func restore_save_state(state: Dictionary) -> void:
	var director_value: Variant = state.get("director", {})
	_pending_director_save_state = director_value.duplicate(true) if director_value is Dictionary else {}
	var story_player := _story_player()
	var player_value: Variant = state.get("player", {})
	if is_instance_valid(story_player) and player_value is Dictionary:
		story_player.restore_save_state(player_value as Dictionary)
		# Salvataggi della vecchia mappa citta': coordinate fuori dal Sanatorio.
		if not _inside_floor_area(story_player.global_position):
			story_player.clear_waypoint()
			story_player.global_position = _spawn_point() + Vector3.UP * 0.1
			story_player.velocity = Vector3.ZERO


func take_pending_director_save_state() -> Dictionary:
	var result := _pending_director_save_state.duplicate(true)
	_pending_director_save_state.clear()
	return result


func _inside_floor_area(p: Vector3) -> bool:
	if _floor_points.is_empty():
		return true
	return _floor_bounds.grow(2.0).has_point(Vector2(p.x, p.z)) and p.y > -5.0 and p.y < 10.0


# --- Veicolo delle missioni (vehicle_entered): uno solo, piazzola aperta ------
# La piazzola preferita e' la hall vicino all'ingresso; se occupata si ricade
# sul punto piu' lontano dallo spawn tra quelli con spazio e pavimento reale.

func _spawn_story_vehicle() -> void:
	# Le collisioni (trimesh, NPC) entrano nello spazio fisico solo dopo un paio
	# di frame: cercare la piazzola subito troverebbe "libero" sopra un NPC.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if _floor_points.is_empty():
		return
	var spot := _find_vehicle_spot()
	if spot.is_empty():
		push_warning("Sanatorio: nessuna piazzola libera per il veicolo delle missioni.")
		return
	var vehicle := VEHICLE_SCRIPT.new() as Node3D
	if vehicle == null:
		return
	vehicle.name = "StoryVehicle"
	vehicle.set("display_name", "SUV")
	vehicle.set("model_path", SUV_MODEL)
	vehicle.set("target_length", STORY_VEHICLE_LENGTH)
	vehicle.set("model_yaw", PI)
	vehicle.set("spawn_position", spot["position"])
	vehicle.set("spawn_yaw", spot["yaw"])
	# Con i raggi di default (da y=160) il veicolo si appoggerebbe sul soffitto.
	vehicle.set("ground_probe_from", 2.0)
	vehicle.set("ground_probe_to", -2.0)
	add_child(vehicle)


func _find_vehicle_spot() -> Dictionary:
	var space := get_world_3d().direct_space_state
	if space == null:
		return {}
	for yaw in [0.0, PI * 0.5]:
		if _vehicle_fits(space, STORY_VEHICLE_PREFERRED_SPOT, float(yaw)):
			return {"position": STORY_VEHICLE_PREFERRED_SPOT, "yaw": float(yaw)}
	var entrance := _spawn_point()
	var candidates := _floor_points.duplicate()
	candidates.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_squared_to(entrance) > b.distance_squared_to(entrance)
	)
	for p: Vector3 in candidates:
		if Vector2(p.x - entrance.x, p.z - entrance.z).length() < 1.5:
			continue   # non addosso allo spawn del giocatore
		for yaw in [0.0, PI * 0.5]:
			if _vehicle_fits(space, p, float(yaw)):
				return {"position": p, "yaw": float(yaw)}
	return {}


# Il pavimento sotto la piazzola deve essere davvero il piano terra (un tavolo
# o un soppalco a meta' altezza renderebbe il mezzo inutilizzabile) e la sagoma
# del veicolo deve stare libera.
func _vehicle_fits(space: PhysicsDirectSpaceState3D, p: Vector3, yaw: float) -> bool:
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		p + Vector3.UP * 2.0,
		p - Vector3.UP * 2.0,
		1
	))
	if ground.is_empty() or absf(float(ground["position"].y) - p.y) > 0.5:
		return false
	var shape := BoxShape3D.new()
	shape.size = STORY_VEHICLE_CLEARANCE
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis(Vector3.UP, yaw), p + Vector3.UP * 0.45)
	params.collision_mask = 1
	return space.intersect_shape(params, 1).is_empty()


# --- Luci: una fluorescente dominante ogni gruppo di stanze, positivo caldo ----

func _build_lights() -> void:
	var idx := 0
	for p in _floor_points:
		if idx % 9 != 0:
			idx += 1
			continue
		idx += 1
		var spot := SpotLight3D.new()
		spot.light_color = Color(0.78, 0.98, 0.85)
		spot.light_energy = 3.2
		spot.spot_range = 8.5
		spot.spot_angle = 52.0
		spot.spot_attenuation = 1.5
		spot.spot_angle_attenuation = 0.7
		spot.position = Vector3(p.x, 2.9, p.z)
		spot.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		spot.shadow_enabled = true
		add_child(spot)
		_flicker.append([spot, 3.2, 4.5, randf() * 20.0, 0.18])
	# Positivo caldo: una radio/lampada ambra in una stanza lontana dall'ingresso.
	if _floor_points.size() > 4:
		var warm_pos: Vector3 = _floor_points[_floor_points.size() - 1]
		var warm := OmniLight3D.new()
		warm.light_color = Color(1.0, 0.62, 0.26)
		warm.light_energy = 0.9
		warm.omni_range = 4.5
		warm.position = Vector3(warm_pos.x, 1.2, warm_pos.z)
		add_child(warm)


# --- Marker e pickup sulla nuova mappa ---------------------------------------

func _build_markers() -> void:
	if _floor_points.is_empty():
		return
	_marker_at(_floor_points[0] + Vector3(0.0, 1.0, 0.0), "INGRESSO", Color(0.95, 0.65, 0.20))
	var far: Vector3 = _floor_points[_floor_points.size() - 1]
	_marker_at(far + Vector3(0.0, 1.0, 0.0), "RADIO", Color(0.35, 0.80, 0.95))
	if _floor_points.size() > 6:
		var mid: Vector3 = _floor_points[_floor_points.size() / 2]
		_marker_at(mid + Vector3(0.0, 1.0, 0.0), "PROVE", Color(0.45, 0.95, 0.55))


func _marker_at(pos: Vector3, label: String, col: Color) -> void:
	var m := MapMarker.new()
	m.position = pos
	m.label = label
	m.color = col
	add_child(m)


# --- ARMALI (telefono debug): stessa API di main.gd, spawn nei punti pavimento -

func _armali_can_spawn() -> bool:
	return ArmaliSpawner.can_spawn(_armali_ready, $Player as Player)


func _armali_alive_count() -> int:
	return get_tree().get_nodes_in_group("enemy").size()


func _armali_spawn_now() -> void:
	spawn_armali_enemies(ArmaliSpawner.WAVE_SIZE)


# Aldo e Lucio: NPC di storia piazzati nel livello (prima non venivano
# spawnati da nessuna scena: esistevano solo nel codice degli StoryNpc).
# La scala si abbina al giocatore in _ready di StoryNpc.
func _place_story_npcs(near: Vector3) -> void:
	var used: Array[Vector3] = []
	for kind_name in [&"aldo", &"lucio"]:
		var at := _floor_point_near(near, used)
		var npc := StoryNpc.new()
		npc.kind = kind_name
		add_child(npc)
		npc.global_position = at


func _floor_point_near(near: Vector3, used: Array[Vector3]) -> Vector3:
	var best := near
	var best_score := INF
	for p in _floor_points:
		if used.has(p):
			continue
		var d := Vector2(p.x - near.x, p.z - near.z).length()
		if d < 2.0:
			continue
		var score := absf(d - 3.5)
		if score < best_score:
			best_score = score
			best = p
	used.append(best)
	return best + Vector3(0.0, 0.05, 0.0)


func _spawn_sanatorio_enemy(training: bool = false) -> bool:
	if _floor_points.is_empty():
		return false
	var cand: Vector3 = _floor_points[randi() % _floor_points.size()]
	var enemy := ENEMY_SCENE.instantiate() as Node3D
	if enemy == null:
		return false
	# Scala del mondo Sanatorio (player x2.25): senza, il modello resta nano.
	enemy.scale = Vector3.ONE * 1.7
	_enemies.add_child(enemy)
	enemy.global_position = cand + Vector3.UP * 0.3
	if enemy.has_method("setup"):
		enemy.call("setup", &"grunt", 1)
	if enemy is Enemy:
		(enemy as Enemy).training = training
	return true


# Contratto delle missioni narrative (game_world): spawna un nemico ARMALI.
func _spawn_enemy(training: bool = false) -> bool:
	return _spawn_sanatorio_enemy(training)


func spawn_armali_enemies(requested: int) -> int:
	if not _armali_can_spawn():
		return 0
	return ArmaliSpawner.spawn_wave(requested, _armali_alive_count, func() -> bool: return _spawn_sanatorio_enemy(true))


func set_armali_auto_spawn(enabled: bool) -> bool:
	if enabled:
		if not _armali_can_spawn():
			return false
		if not is_instance_valid(_armali_timer):
			_armali_timer = ArmaliSpawner.make_timer(self, ArmaliSpawner.WAVE_INTERVAL, _on_armali_auto_timeout)
		if _armali_timer.is_stopped():
			_armali_timer.start()
			_armali_spawn_now()
		return true
	if is_instance_valid(_armali_timer):
		_armali_timer.stop()
	return false


func _on_armali_auto_timeout() -> void:
	ArmaliSpawner.tick(_armali_can_spawn(), _armali_timer, _armali_spawn_now)
