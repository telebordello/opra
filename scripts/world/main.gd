extends Node3D

# Scena principale del gioco: mantiene la progressione persistente delle missioni,
# applica l'opzione "Effetti grafici avanzati" all'Environment,
# fa arrivare ondate di nemici sempre piu' fitte e anima luci/colori con lo sfaso.

const ENEMY_SCENE := preload("res://scenes/characters/enemy.tscn")
const MIN_PLAYER_SPAWN_DISTANCE := 22.0
# Primo minuto piu' gentile: i nemici restano lontani e arrivano piu' lentamente.
const ONBOARD_GRACE_SECONDS := 60.0
const ONBOARD_SPAWN_DISTANCE := 32.0
const MIN_ENEMY_SPAWN_DISTANCE := 11.0
const SPAWN_SAMPLE_ATTEMPTS := 40
const SPAWN_INTERVAL_START := 12.0
const SPAWN_INTERVAL_MIN := 6.0
const SPAWN_RAMP_SECONDS := 360.0
const MAX_ACTIVE_ENEMIES := 6
# Respiro: ogni BREATH_CYCLE secondi gli ultimi BREATH_REST non arriva nessun nemico nuovo
const BREATH_CYCLE := 75.0
const BREATH_REST := 15.0
# Direttore di ondate: niente piu' "spawn infinito" ne' silenzio dopo 5 minuti.
# Ogni ondata ha una quota; finita e ripulita l'area c'e' una pausa, poi la successiva.
const WAVE_BREAK_SECONDS := 5.0
const WAVE_BASE_QUOTA := 5
const WAVE_MAX_ACTIVE := 10

@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var enemies: Node3D = $Enemies
@onready var sun: DirectionalLight3D = $DirectionalLight3D

var spawn_timer: float = SPAWN_INTERVAL_START
var player: Player
var elapsed: float = 0.0
var day_night: NoirRender
var spawning_stopped := false   # mantenuto per compatibilita' coi vecchi salvataggi
var wave: int = 0
var wave_quota: int = 0
var wave_spawned: int = 0
var wave_break: bool = false
var wave_break_left: float = 0.0
var game_started := false       # il director abilita il gameplay dopo la sequenza iniziale
var story_director: Node
var _pending_director_save_state: Dictionary = {}
var _autosave_timer := 0.0
const AUTOSAVE_INTERVAL := 120.0


func _ready() -> void:
	add_to_group("game_world")
	GameRadio.start_background()

	# Debug overhaul (F9): inerte finche' non si accende.
	add_child(preload("res://scripts/debug/debug_overlay.gd").new())
	# Punto di partenza della citta' (GameMap pronto: e' un nodo della scena).
	var game_map := get_tree().get_first_node_in_group("game_map") as GameMap
	var spawn_point := game_map.get_spawn_point() if game_map != null else Vector3(-24.8, 0.13, 20.3)
	# Bed audio della citta' (T4.2): vento/citta' sintetico, sempre sotto.
	var bed := AudioStreamPlayer3D.new()
	bed.stream = AmbienceSynth.make_loop(&"city")
	bed.bus = GameSettings.BUS_AMBIENCE
	bed.volume_db = -26.0
	bed.set_meta("base_db", -26.0)
	bed.add_to_group("ambience_audio")
	bed.max_distance = 60.0
	bed.position = spawn_point + Vector3(0.0, 2.0, 0.0)
	add_child(bed)
	bed.play()
	# Heat per area + layer tensione/riverbero (Fase 11) ed emitter ambiente.
	add_child(preload("res://scripts/world/world_heat.gd").new())
	var piazza_amb: Node3D = preload("res://scripts/world/ambient_emitters.gd").new()
	piazza_amb.name = "AmbientEmittersGas"
	piazza_amb.position = Vector3(spawn_point.x, 0.0, spawn_point.z)
	add_child(piazza_amb)
	# Nessuna mappa aggiuntiva in scena: le vecchie mappe (citta', sanatorio,
	# test, stadio, ospedale, catacombe) sono state rimosse.
	# Parco veicoli guidabili (piazzole fisse in vehicle_fleet.gd, terreno via
	# raycast): in interni PSX (meta indoor_psx su un'eventuale GameMap)
	# niente auto dentro gli interni.
	if game_map == null or not bool(game_map.get_meta("indoor_psx", false)):
		add_child(preload("res://scripts/world/vehicle_fleet.gd").new())
	# Grafica: unico proprietario NoirRender (Environment, ciclo giorno/notte,
	# fog, post unico NoirFilmFX). _apply_graphics delega a lui.
	day_night = NoirRender.new()
	day_night.world_environment = world_environment
	day_night.sun = sun
	# La prima partita inizia alle 22:00: la notte e il clock usano lo stesso ciclo.
	day_night.time = NoirRender.DAY_LENGTH + NoirRender.NIGHT_LENGTH * 0.25
	add_child(day_night)
	day_night.night_fell.connect(_on_night_fell)
	GameSettings.settings_changed.connect(_apply_graphics)
	_apply_graphics()
	_make_matte(self)
	spawn_timer = SPAWN_INTERVAL_START
	PlayerStats.start_run()
	player = get_tree().get_first_node_in_group("player") as Player
	# Una partita nuova parte sempre con l'equipaggiamento iniziale; un salvataggio
	# successivo sovrascrive l'inventario con i suoi dati.
	Inventory.reset_to_defaults()
	var saved_state := StoryManager.take_pending_game_state()
	if not saved_state.is_empty():
		restore_save_state(saved_state)


	# Il director collega la sequenza iniziale alla progressione narrativa.
	var director_script: Script = preload("res://scripts/story/story_director.gd")
	story_director = director_script.new()
	add_child(story_director)
	if story_director.has_method("setup"):
		story_director.call("setup", self, player)
	# Lo stato del director salvato con la partita va ripristinato prima di
	# decidere se avviare la storia iniziale.
	var director_saved := take_pending_director_save_state()
	var restored_director := not director_saved.is_empty()
	if restored_director and story_director.has_method("restore_save_state"):
		story_director.call("restore_save_state", director_saved)
	# Una partita nuova comincia con l'introduzione; i salvataggi caricati no.
	if StoryManager.take_pending_intro():
		_play_intro()
	else:
		game_started = true
		if not restored_director:
			story_director.call_deferred("start_initial_story")
	call_deferred("_ground_scene_characters")


func _process(delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
		if player == null:
			return
	if player.is_dead or not game_started:
		return
	elapsed += delta
	var frenzy := player.sfaso

	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_INTERVAL:
		_autosave_timer = 0.0
		if StoryManager.save_progress():
			PlayerStats.save()

	# Le missioni narrative hanno la precedenza sulle ondate ambientali:
	# niente spawn nuovi mentre una missione è attiva (i nemici presenti restano).
	if _story_mission_active():
		return

	# --- Direttore di ondate ---
	if wave <= 0:
		_begin_wave()
	if wave_break:
		wave_break_left -= delta
		if wave_break_left <= 0.0:
			_begin_wave()
	else:
		spawn_timer -= delta
		var interval := maxf(0.55, 1.5 - float(wave) * 0.06) / (1.0 + frenzy * 0.25)
		if elapsed < ONBOARD_GRACE_SECONDS:
			interval = maxf(interval, 2.2)
		if wave_spawned >= wave_quota and _alive_enemy_count() == 0:
			_end_wave()
		elif spawn_timer <= 0.0 and wave_spawned < wave_quota:
			if enemies.get_child_count() < mini(WAVE_MAX_ACTIVE, 6 + wave):
				if _spawn_enemy(false, _pick_enemy_kind()):
					wave_spawned += 1
					spawn_timer = interval
				else:
					spawn_timer = 2.0
			else:
				spawn_timer = 0.4


func _party_capture() -> Dictionary:
	var party := get_tree().root.get_node_or_null("Party")
	return party.call("capture_state") as Dictionary if party != null else {}


func _party_restore(data: Dictionary) -> void:
	var party := get_tree().root.get_node_or_null("Party")
	if party != null:
		party.call("restore_state", data)


func capture_save_state() -> Dictionary:
	var player_state: Dictionary = player.capture_save_state() if is_instance_valid(player) else {}
	var enemy_states: Array[Dictionary] = []
	for node: Node in enemies.get_children():
		if not node is Enemy:
			continue
		var enemy := node as Enemy
		if enemy.is_dead:
			continue   # sta gia' sparendo: non salvarlo come nemico vivo
		var ep := enemy.global_position
		if absf(ep.x) > 2000.0 or absf(ep.y) > 100.0 or absf(ep.z) > 2000.0:
			continue   # posizione impazzita: non propagare il danno al salvataggio
		enemy_states.append({
			"position": [ep.x, ep.y, ep.z],
			"rotation_y": enemy.rotation.y,
			"health": enemy.health,
			"attack_timer": enemy.attack_timer,
			"training": enemy.training,
			"kind": str(enemy.kind)
		})
	var stats_run: Dictionary = {}
	for key: Variant in PlayerStats.run.keys():
		stats_run[str(key)] = PlayerStats.run[key]
	return {
		"player": player_state,
		"elapsed": elapsed,
		"spawn_timer": spawn_timer,
		"spawning_stopped": spawning_stopped,
		"wave": wave,
		"wave_quota": wave_quota,
		"wave_spawned": wave_spawned,
		"wave_break": wave_break,
		"wave_break_left": wave_break_left,
		"day_time": day_night.time if is_instance_valid(day_night) else 0.0,
		"day_cycle_enabled": day_night.cycle_enabled if is_instance_valid(day_night) else true,
		"enemies": enemy_states,
		"stats_run": stats_run,
		"party": _party_capture(),
		"director": story_director.capture_save_state() if is_instance_valid(story_director) and story_director.has_method("capture_save_state") else {}
	}


func restore_save_state(state: Dictionary) -> void:
	var director_value: Variant = state.get("director", {})
	_pending_director_save_state = director_value.duplicate(true) if director_value is Dictionary else {}
	if is_instance_valid(player):
		var player_value: Variant = state.get("player", {})
		if player_value is Dictionary:
			player.restore_save_state(player_value)
	elapsed = maxf(0.0, float(state.get("elapsed", 0.0)))
	spawn_timer = maxf(0.0, float(state.get("spawn_timer", SPAWN_INTERVAL_START)))
	spawning_stopped = false
	wave = maxi(0, int(state.get("wave", 0)))
	wave_quota = maxi(0, int(state.get("wave_quota", 0)))
	wave_spawned = maxi(0, int(state.get("wave_spawned", 0)))
	wave_break = bool(state.get("wave_break", false))
	wave_break_left = maxf(0.0, float(state.get("wave_break_left", 0.0)))
	if is_instance_valid(day_night):
		day_night.set_time_of_day(float(state.get("day_time", day_night.time)))
		day_night.cycle_enabled = bool(state.get("day_cycle_enabled", true))
	PlayerStats.run.clear()
	var stats_value: Variant = state.get("stats_run", {})
	if stats_value is Dictionary:
		for key: Variant in stats_value.keys():
			PlayerStats.run[StringName(str(key))] = float(stats_value[key])
	PlayerStats.running = true
	var party_value: Variant = state.get("party", {})
	if party_value is Dictionary and not (party_value as Dictionary).is_empty():
		_party_restore(party_value as Dictionary)
	for node: Node in enemies.get_children():
		node.queue_free()
	var enemy_values: Variant = state.get("enemies", [])
	if enemy_values is Array:
		for value: Variant in enemy_values:
			if not value is Dictionary:
				continue
			var entry: Dictionary = value
			var position_value: Variant = entry.get("position", [])
			if not position_value is Array or position_value.size() < 3:
				continue
			# Salvataggi della vecchia mappa: nemici fuori dalla citta' scartati.
			var saved_pos := Vector3(float(position_value[0]), float(position_value[1]), float(position_value[2]))
			var saved_map := get_tree().get_first_node_in_group("game_map") as GameMap
			if saved_map != null and (not saved_map.is_inside(saved_pos) or saved_pos.y > 30.0 or saved_pos.y < -5.0 or not is_finite(saved_pos.x) or not is_finite(saved_pos.z)):
				continue
			var enemy := ENEMY_SCENE.instantiate() as Enemy
			if enemy == null:
				continue
			enemies.add_child(enemy)
			enemy.global_position = Vector3(float(position_value[0]), float(position_value[1]), float(position_value[2]))
			enemy.rotation.y = float(entry.get("rotation_y", 0.0))
			enemy.health = clampi(int(entry.get("health", enemy.health)), 1, 10000)
			enemy.attack_timer = maxf(0.0, float(entry.get("attack_timer", 0.0)))
			enemy.training = bool(entry.get("training", false))
			var restored_kind := StringName(str(entry.get("kind", "grunt")))
			enemy.setup(restored_kind, wave)
			if restored_kind == &"charger":
				enemy.scale *= 1.25
	_autosave_timer = 0.0


func take_pending_director_save_state() -> Dictionary:
	var result := _pending_director_save_state.duplicate(true)
	_pending_director_save_state.clear()
	return result


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if is_instance_valid(player) and player.is_dead:
			return   # non sovrascrivere l'ultimo salvataggio valido con uno stato di morte
		if StoryManager.save_progress():
			PlayerStats.save()


# Ancoraggio spawn: dopo due frame fisici, i corpi piazzati a scena che si trovano
# sotto il terreno (coordinate scalate, salvataggi) vengono appoggiati in superficie.
func _ground_scene_characters() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Salvataggi della vecchia mappa (o posizioni impazzite): chi e' fuori dalla
	# citta' torna al punto di partenza invece di cadere nel vuoto.
	var map := get_tree().get_first_node_in_group("game_map") as GameMap
	if is_instance_valid(player) and map != null:
		var pp := player.global_position
		var off_map := not map.is_inside(pp) or pp.y > 30.0 or pp.y < -5.0 or not is_finite(pp.x) or not is_finite(pp.z)
		# Salvataggi della vecchia scena interna (Sanatorio): le coordinate sono
		# piccole e cadono dentro la città, quindi i bounds da soli non bastano.
		# Se il punto è occupato da un edificio si torna allo spawn.
		if not off_map and not _is_walkable_city_point(pp):
			off_map = true
		if off_map:
			player.velocity = Vector3.ZERO
			player.global_position = map.get_spawn_point()
			player.clear_waypoint()
		elif player.has_waypoint and not _is_walkable_city_point(player.map_waypoint):
			player.clear_waypoint()
	var bodies: Array[Node3D] = []
	if is_instance_valid(player):
		bodies.append(player)
	for node in enemies.get_children():
		if node is Node3D:
			bodies.append(node as Node3D)
	for node in get_tree().get_nodes_in_group("npc"):
		if node is Node3D:
			bodies.append(node as Node3D)
	var excluded: Array[RID] = []
	for body in bodies:
		if body is CollisionObject3D:
			excluded.append((body as CollisionObject3D).get_rid())
	var space := get_world_3d().direct_space_state
	for body in bodies:
		if not is_instance_valid(body):
			continue
		var bp := body.global_position
		var off_map := map != null and (not map.is_inside(bp) or bp.y > 30.0 or bp.y < -5.0 or not is_finite(bp.x) or not is_finite(bp.z))
		if off_map:
			if body is Enemy:
				body.queue_free()
				continue
			# NPC o altri corpi rimasti fuori dalla citta': riportali allo spawn.
			var sp := map.get_spawn_point() if map != null else Vector3(-24.8, 0.13, 20.3)
			body.global_position = sp + Vector3(0.0, 0.3, 0.0)
		var from := body.global_position + Vector3(0.0, 90.0, 0.0)
		var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -280.0, 0.0))
		query.exclude = excluded
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			if body is Enemy and map != null:
				body.queue_free()
			continue
		var ground_y: float = hit["position"].y
		if body.global_position.y < ground_y:
			body.global_position.y = ground_y + 0.3


func _on_night_fell() -> void:
	if player != null:
		PlayerStats.add(&"nights")





# Materiali opachi: niente riflessi lucidi, superfici "di plastica vecchia"
func _make_matte(node: Node) -> void:
	var mi := node as MeshInstance3D
	if mi != null:
		var m := mi.material_override as StandardMaterial3D
		if m != null:
			_matte_material(m)
		if mi.mesh != null:
			for i in range(mi.mesh.get_surface_count()):
				var sm := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if sm != null:
					_matte_material(sm)
	for c in node.get_children():
		_make_matte(c)


func _matte_material(m: StandardMaterial3D) -> void:
	m.roughness = 1.0
	m.metallic = 0.0
	m.metallic_specular = 0.1


func _begin_wave() -> void:
	wave += 1
	if elapsed < ONBOARD_GRACE_SECONDS:
		# Prima ondata: pochi nemici, distanti, con un messaggio che insegna cosa fare.
		wave_quota = 3
	else:
		wave_quota = mini(22, WAVE_BASE_QUOTA + wave * 2)
	wave_spawned = 0
	wave_break = false
	spawn_timer = 1.0
	if is_instance_valid(player) and player.ui != null:
		player.ui.play_sfx("res://assets/audio/su_evento/befehl.mp3", -6.0, 0.85)


func _end_wave() -> void:
	wave_break = true
	wave_break_left = WAVE_BREAK_SECONDS


func _pick_enemy_kind() -> StringName:
	var r := randf()
	if wave >= 3 and r < minf(0.12 + float(wave) * 0.015, 0.35):
		return &"charger"
	if wave >= 2 and r < 0.42:
		return &"spitter"
	return &"grunt"


func _spawn_enemy(training: bool = false, what: StringName = &"grunt") -> bool:
	if not is_instance_valid(player):
		return false
	var spawn_position := _find_enemy_spawn_position()
	if spawn_position == Vector3.INF:
		# Fallback deterministico: un punto calpestabile vicino al giocatore.
		spawn_position = _nearest_waypoint_point(player.global_position, 8.0)
	if spawn_position == Vector3.INF:
		return false

	var enemy := ENEMY_SCENE.instantiate() as Enemy
	if enemy == null:
		return false
	enemy.training = training   # ARMALI: le uccisioni non fanno avanzare le missioni
	enemies.add_child(enemy)
	enemy.global_transform = Transform3D(
		Basis().scaled(Vector3.ONE * 0.8),
		spawn_position + Vector3.UP * 0.3
	)
	enemy.setup(what, wave)
	if what == &"charger":
		enemy.scale *= 1.25
	return true


var armali_auto_timer: Timer


func _armali_can_spawn() -> bool:
	return ArmaliSpawner.can_spawn(game_started, player)


func _alive_enemy_count() -> int:
	# I nemici gia' morti restano figli fino al frame successivo (queue_free): non contano.
	var count := 0
	for node: Node in enemies.get_children():
		if node.is_queued_for_deletion():
			continue
		var enemy := node as Enemy
		if enemy != null and enemy.is_dead:
			continue
		count += 1
	return count


func _armali_spawn_one() -> bool:
	return _spawn_enemy(true)


func _armali_spawn_now() -> void:
	spawn_armali_enemies(ArmaliSpawner.WAVE_SIZE)


func spawn_armali_enemies(requested: int) -> int:
	if not _armali_can_spawn():
		return 0
	return ArmaliSpawner.spawn_wave(requested, _alive_enemy_count, _armali_spawn_one)


# Restituisce lo stato reale dell'ondata automatica (true = attiva).
func set_armali_auto_spawn(enabled: bool) -> bool:
	if enabled:
		if not _armali_can_spawn():
			return false
		if not is_instance_valid(armali_auto_timer):
			armali_auto_timer = ArmaliSpawner.make_timer(self, ArmaliSpawner.WAVE_INTERVAL, _on_armali_auto_spawn_timeout)
		if armali_auto_timer.is_stopped():
			armali_auto_timer.start()
			_armali_spawn_now()   # prima ondata subito, poi ogni 10 secondi
		return true
	if is_instance_valid(armali_auto_timer):
		armali_auto_timer.stop()
	return false


func _on_armali_auto_spawn_timeout() -> void:
	ArmaliSpawner.tick(_armali_can_spawn(), armali_auto_timer, _armali_spawn_now)


func _find_enemy_spawn_position() -> Vector3:
	var map := get_tree().get_first_node_in_group("game_map") as GameMap
	if map == null:
		push_warning("Main: nessun GameMap disponibile per lo spawn.")
		return Vector3.INF
	var bounds := map.get_bounds().grow(-6.0)

	var excluded: Array[RID] = [player.get_rid()]
	for enemy_node: Node in enemies.get_children():
		if enemy_node is CollisionObject3D:
			excluded.append((enemy_node as CollisionObject3D).get_rid())

	var space := get_world_3d().direct_space_state
	var min_distance: float = MIN_PLAYER_SPAWN_DISTANCE
	if elapsed < ONBOARD_GRACE_SECONDS:
		min_distance = ONBOARD_SPAWN_DISTANCE
	# Il paese copre oltre mille unita: campionare uniforme nei bounds metterebbe
	# i nemici a centinaia di unita dal giocatore. Meglio un anello attorno a lui:
	# distanza minima di sicurezza, massimo 38 unita oltre, dentro i bounds validi.
	for attempt in SPAWN_SAMPLE_ATTEMPTS:
		var ang := randf() * TAU
		var dist := randf_range(min_distance, min_distance + 38.0)
		var x := player.global_position.x + cos(ang) * dist
		var z := player.global_position.z + sin(ang) * dist
		if x < bounds.position.x or x > bounds.end.x or z < bounds.position.y or z > bounds.end.y:
			continue
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(x, player.global_position.y + 90.0, z),
			Vector3(x, player.global_position.y - 170.0, z)
		)
		query.exclude = excluded
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var hit_normal: Vector3 = hit["normal"]
		if hit_normal.y < 0.88:
			continue
		var candidate: Vector3 = hit["position"]
		# I raggi dall'alto colpiscono anche i tetti dei palazzi: spawn solo a terra.
		# Il suolo della città è piatto a GROUND_Y, quindi ogni quota più alta è un tetto/oggetto.
		if absf(candidate.y - GameMap.GROUND_Y) > 1.0:
			continue
		var crowded := false
		for enemy_node: Node in enemies.get_children():
			var existing := enemy_node as Node3D
			if existing != null and Vector2(candidate.x, candidate.z).distance_to(Vector2(existing.global_position.x, existing.global_position.z)) < MIN_ENEMY_SPAWN_DISTANCE:
				crowded = true
				break
		if not crowded:
			return candidate
	return Vector3.INF


func _story_mission_active() -> bool:
	return StoryManager.mission_manager != null and not StoryManager.mission_manager.active_missions.is_empty()


# --- Superficie per waypoint e prop delle missioni ---------------------------
# Stesso contratto del Sanatorio: le missioni chiedono punti calpestabili veri
# invece di inventare coordinate. La città ha un piano unico a GROUND_Y, quindi
# si campiona una griglia e si scartano i punti occupati da edifici/auto.

var _waypoint_points: Array[Vector3] = []


func get_waypoint_bounds() -> Rect2:
	var map := get_tree().get_first_node_in_group("game_map") as GameMap
	if map == null:
		return Rect2(Vector2(-40.0, -40.0), Vector2(80.0, 80.0))
	return map.get_bounds().grow(-4.0)


func get_waypoint_floor_points() -> Array[Vector3]:
	if not _waypoint_points.is_empty():
		return _waypoint_points.duplicate()
	var bounds := get_waypoint_bounds()
	var space := get_world_3d().direct_space_state
	if space == null:
		return []
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.2, 2.0, 1.2)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.collision_mask = 1
	var step := 9.0
	var x := bounds.position.x + step * 0.5
	while x < bounds.end.x:
		var z := bounds.position.y + step * 0.5
		while z < bounds.end.y:
			params.transform = Transform3D(Basis(), Vector3(x, GameMap.GROUND_Y + 1.25, z))
			if space.intersect_shape(params, 1).is_empty():
				_waypoint_points.append(Vector3(x, GameMap.GROUND_Y, z))
			z += step
		x += step
	return _waypoint_points.duplicate()


func snap_waypoint_to_floor(point: Vector3) -> Vector3:
	var bounds := get_waypoint_bounds()
	var clamped := Vector3(
		clampf(point.x, bounds.position.x, bounds.end.x),
		GameMap.GROUND_Y,
		clampf(point.z, bounds.position.y, bounds.end.y)
	)
	# Il punto più vicino davvero calpestabile: le vecchie coordinate delle
	# missioni finiscono così su una strada, non dentro un palazzo.
	var points := get_waypoint_floor_points()
	if points.is_empty():
		return clamped
	var best: Vector3 = points[0]
	var best_d := INF
	for p: Vector3 in points:
		var d := Vector2(p.x - clamped.x, p.z - clamped.z).length_squared()
		if d < best_d:
			best_d = d
			best = p
	return best


# Punto calpestabile più vicino, almeno `min_distance` lontano se possibile.
func _nearest_waypoint_point(from: Vector3, min_distance: float = 0.0) -> Vector3:
	var points := get_waypoint_floor_points()
	var best := Vector3.INF
	var best_d := INF
	var fallback := Vector3.INF
	var fallback_d := INF
	for p: Vector3 in points:
		var d := p.distance_squared_to(from)
		if d < fallback_d:
			fallback_d = d
			fallback = p
		if d >= min_distance * min_distance and d < best_d:
			best_d = d
			best = p
	return best if best != Vector3.INF else fallback


# True se il punto (a quota strada) è libero per un corpo delle dimensioni del
# giocatore: serve a riconoscere i salvataggi della vecchia scena interna.
func _is_walkable_city_point(p: Vector3) -> bool:
	if p.y > GameMap.GROUND_Y + 3.0 or p.y < -2.0:
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, 1.2, 0.6)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis(), Vector3(p.x, GameMap.GROUND_Y + 0.6, p.z))
	params.collision_mask = 1
	return space.intersect_shape(params, 1).is_empty()


func _apply_graphics() -> void:
	# Environment, post e risoluzione interna hanno un unico proprietario:
	# NoirRender (vedi rendering/noir_render.gd). Qui si delega soltanto.
	if is_instance_valid(day_night):
		day_night.apply_settings()
		return
	var env := world_environment.environment
	if env != null:
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC


# Introduzione di una nuova partita: testo, sequenza d'apertura, poi il gioco appare.
# Il mondo resta fermo (game_started = false) finche' non finisce o viene saltata.
func _play_intro() -> void:
	var intro := preload("res://scripts/ui/intro_sequence.gd").new() as IntroSequence
	add_child(intro)
	# L'intro dura circa 15 secondi: senza congelare il mondo i nemici presenti
	# nella scena raggiungevano il giocatore immobilizzato e lo uccidevano.
	var saved_enemy_mode := enemies.process_mode
	var saved_day_mode := day_night.process_mode if is_instance_valid(day_night) else Node.PROCESS_MODE_INHERIT
	enemies.process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(day_night):
		day_night.process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(player):
		player.story_movement_locked = true
		if is_instance_valid(player.ui):
			player.ui.visible = false
	var on_finished := func() -> void:
		enemies.process_mode = saved_enemy_mode
		if is_instance_valid(day_night):
			day_night.process_mode = saved_day_mode
		if is_instance_valid(player):
			player.story_movement_locked = false
			player.velocity = Vector3.ZERO
			if is_instance_valid(player.ui):
				player.ui.visible = true
		game_started = true
		if is_instance_valid(story_director):
			story_director.call_deferred("start_initial_story")
	intro.finished.connect(on_finished, CONNECT_ONE_SHOT)
	intro.run()
