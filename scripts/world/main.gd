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
var day_night: DayNight
var ground_fog: GroundFog
var night_mist: NightMist
var spawning_stopped := false   # mantenuto per compatibilita' coi vecchi salvataggi
var wave: int = 0
var wave_quota: int = 0
var wave_spawned: int = 0
var wave_break: bool = false
var wave_break_left: float = 0.0
var game_started := false       # il director abilita il gameplay dopo la sequenza iniziale
const AUTO_LAMPS := true       # lampioni di provincia sparsi per la mappa (false = nessuno)
const LAMP_SPACING := 11.0
const MAX_LAMPS := 16   # = StreetLamp.MAX_SHADER_LAMPS
var story_director: Node
var _pending_director_save_state: Dictionary = {}
var _clock_update_timer := 0.0
var _autosave_timer := 0.0
var _mood_albedo: Array[Dictionary] = []
const AUTOSAVE_INTERVAL := 120.0


func _ready() -> void:
	add_to_group("game_world")
	GameRadio.start_background()
	# Filtro retro sopra il 3D e sotto l'interfaccia
	add_child(RetroPost.new())
	# Uniform narrative (seppia del sogno, onda della sbornia). Preload esplicito: il
	# nome globale della classe potrebbe non essere ancora nella cache dell'editor.
	add_child(preload("res://scripts/effects/shader_director.gd").new())
	add_child(FogOfWar.new())   # fog of war di radar e mappa
	add_child(LightingFX.new())   # colore morbido, alone, lanterna, pulviscolo
	add_child(CityAccents.new())   # neon, applique e finestre accese sui muri: contrasto di colore
	# Le auto guidabili vanno aggiunte prima del clutter: pubblicano le loro piazzole.
	add_child(preload("res://scripts/world/vehicle_fleet.gd").new())
	add_child(preload("res://scripts/effects/city_clutter.gd").new())   # minghiate sparse per riempire il vuoto della citta'
	add_child(preload("res://scripts/effects/horizon_glitch.gd").new())   # glitch all'orizzonte al posto della nebbia
	# Filtro PSX opzionale (dithering): spento di default, si accende dalle Impostazioni.
	add_child(preload("res://scripts/effects/psx_style.gd").new())
	# Aree fuori mappa (DINER / distributore): i modelli si caricano solo al primo teletrasporto.
	add_child(preload("res://scripts/world/offmap_areas.gd").new())
	# Nebbie basse: volumetrica con grafica avanzata, a piani altrimenti. Entrambe
	# restano spente finche' non si attiva "Nebbia atmosferica" nelle Impostazioni.
	night_mist = NightMist.new()
	add_child(night_mist)
	ground_fog = GroundFog.new()
	add_child(ground_fog)
	GameSettings.settings_changed.connect(_apply_graphics)
	GameSettings.color_mood_changed.connect(_apply_mood)
	_apply_graphics()
	day_night = DayNight.new()
	day_night.world_environment = world_environment
	day_night.sun = sun
	# La prima partita inizia alle 22:00: la notte e il clock usano lo stesso ciclo.
	day_night.time = DayNight.DAY_LENGTH + DayNight.NIGHT_LENGTH * 0.25
	add_child(day_night)
	day_night.night_fell.connect(_on_night_fell)
	day_night.dawn_broke.connect(_on_dawn_broke)
	# Sistema di ombre (preload esplicito: il nome globale potrebbe non essere in cache).
	add_child(preload("res://scripts/effects/shadow_system.gd").new())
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
	if AUTO_LAMPS:
		_place_lamps()
	_place_gothic_vegetation()
	# Il director collega la sequenza iniziale alla progressione narrativa.
	var director_script: Script = preload("res://scripts/story/story_director.gd")
	story_director = director_script.new()
	add_child(story_director)
	if story_director.has_method("setup"):
		story_director.call("setup", self, player)
	# Una partita nuova comincia con l'introduzione; i salvataggi caricati no.
	if StoryManager.take_pending_intro():
		_play_intro()
	else:
		game_started = true
		story_director.call_deferred("start_initial_story")


func _process(delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
		if player == null:
			return
	if player.is_dead or not game_started:
		return
	elapsed += delta
	var frenzy := player.sfaso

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

	_clock_update_timer += delta
	if _clock_update_timer >= 0.25:
		_clock_update_timer = fposmod(_clock_update_timer, 0.25)
		player.ui.update_clock(day_night.clock_text(), day_night.is_night(), day_night.time / DayNight.CYCLE)

	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_INTERVAL:
		_autosave_timer = 0.0
		if StoryManager.save_progress():
			PlayerStats.save()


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
		"director": story_director.capture_save_state() if is_instance_valid(story_director) and story_director.has_method("capture_save_state") else {}
	}


func restore_save_state(state: Dictionary) -> void:
	var director_value: Variant = state.get("director", {})
	_pending_director_save_state = director_value.duplicate(true) if director_value is Dictionary else {}
	if is_instance_valid(player):
		var player_value: Variant = state.get("player", {})
		if player_value is Dictionary:
			player.restore_save_state(player_value)
			# Se il salvataggio e' stato fatto in una zona fuori mappa, costruiscila
			# adesso: le aree sono lazy e altrimenti il player cadrebbe nel vuoto.
			var offmap := get_tree().get_first_node_in_group("offmap_areas") as OffmapAreas
			if offmap != null:
				offmap.restore_player_at(player.global_position)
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


func _floor_y(pos: Vector3, fallback: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 3.0, 0.0), pos - Vector3(0.0, 4.0, 0.0))
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"].y if not hit.is_empty() else fallback


func _on_night_fell() -> void:
	if player != null:
		player.ui.show_subtle("DAY_LATE")
		PlayerStats.add(&"nights")


func _on_dawn_broke() -> void:
	if player != null:
		player.ui.show_subtle("DAY_LIGHT")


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
		if is_instance_valid(player) and player.ui != null:
			player.ui.show_subtle("PRIMI PASSI · CAMMINA CON WASD, SPARA CON IL SINISTRO", 4.0, GameStyle.VERDE, true)
	else:
		wave_quota = mini(22, WAVE_BASE_QUOTA + wave * 2)
	wave_spawned = 0
	wave_break = false
	spawn_timer = 1.0
	if is_instance_valid(player) and player.ui != null:
		player.ui.show_subtle("ONDATA %d" % wave, 2.2, GameStyle.OCRA, true)
		player.ui.play_sfx("res://assets/audio/sfx/befehl.wav", -6.0, 0.85)


func _end_wave() -> void:
	wave_break = true
	wave_break_left = WAVE_BREAK_SECONDS
	if is_instance_valid(player) and player.ui != null:
		player.ui.show_subtle("ONDATA FINITA · RESPIRA", 2.2, GameStyle.VERDE, true)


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


const ARMALI_MAX_ACTIVE_ENEMIES := 12
const ARMALI_WAVE_SIZE := 10
const ARMALI_WAVE_INTERVAL := 10.0

var armali_auto_timer: Timer


func _armali_can_spawn() -> bool:
	return game_started and is_instance_valid(player) and not player.is_dead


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


func spawn_armali_enemies(requested: int) -> int:
	if not _armali_can_spawn():
		return 0
	var spawned := 0
	var amount := clampi(requested, 1, ARMALI_WAVE_SIZE)
	for i in range(amount):
		if _alive_enemy_count() >= ARMALI_MAX_ACTIVE_ENEMIES:
			break
		if _spawn_enemy(true):
			spawned += 1
	return spawned


# Restituisce lo stato reale dell'ondata automatica (true = attiva).
func set_armali_auto_spawn(enabled: bool) -> bool:
	if enabled:
		if not _armali_can_spawn():
			return false
		if not is_instance_valid(armali_auto_timer):
			armali_auto_timer = Timer.new()
			armali_auto_timer.name = "ArmaliAutoSpawnTimer"
			armali_auto_timer.wait_time = ARMALI_WAVE_INTERVAL
			armali_auto_timer.one_shot = false
			armali_auto_timer.timeout.connect(_on_armali_auto_spawn_timeout)
			add_child(armali_auto_timer)
		if armali_auto_timer.is_stopped():
			armali_auto_timer.start()
			spawn_armali_enemies(ARMALI_WAVE_SIZE)   # prima ondata subito, poi ogni 10 secondi
		return true
	if is_instance_valid(armali_auto_timer):
		armali_auto_timer.stop()
	return false


func _on_armali_auto_spawn_timeout() -> void:
	# Morte del giocatore o fine partita: l'ondata automatica si ferma da sola.
	if not _armali_can_spawn():
		armali_auto_timer.stop()
		return
	spawn_armali_enemies(ARMALI_WAVE_SIZE)


func _find_enemy_spawn_position() -> Vector3:
	var map := get_tree().get_first_node_in_group("game_map") as GameMap
	if map == null:
		push_warning("Main: nessun GameMap disponibile per lo spawn.")
		return Vector3.INF
	var bounds := map.get_bounds().grow(-6.0)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		bounds = map.get_bounds()

	var excluded: Array[RID] = [player.get_rid()]
	for enemy_node: Node in enemies.get_children():
		if enemy_node is CollisionObject3D:
			excluded.append((enemy_node as CollisionObject3D).get_rid())

	var space := get_world_3d().direct_space_state
	for attempt in SPAWN_SAMPLE_ATTEMPTS:
		var x := randf_range(bounds.position.x, bounds.end.x)
		var z := randf_range(bounds.position.y, bounds.end.y)
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(x, player.global_position.y + 55.0, z),
			Vector3(x, player.global_position.y - 90.0, z)
		)
		query.exclude = excluded
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var hit_normal: Vector3 = hit["normal"]
		if hit_normal.y < 0.88:
			continue
		var candidate: Vector3 = hit["position"]
		var min_distance: float = MIN_PLAYER_SPAWN_DISTANCE
		if elapsed < ONBOARD_GRACE_SECONDS:
			min_distance = ONBOARD_SPAWN_DISTANCE
		if Vector2(candidate.x, candidate.z).distance_to(Vector2(player.global_position.x, player.global_position.z)) < min_distance:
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


func _apply_graphics() -> void:
	var env := world_environment.environment
	if env == null:
		return
	var enabled := GameSettings.advanced_graphics
	env.ssr_enabled = false   # niente riflessi lucidi
	env.ssao_enabled = enabled
	env.glow_enabled = enabled
	# Con la nebbia atmosferica attiva: volumetrica se la grafica e' avanzata,
	# a piani (piu' economica) altrimenti.
	if is_instance_valid(ground_fog):
		ground_fog.visible = GameSettings.atmospheric_fog and not enabled
	if is_instance_valid(night_mist):
		night_mist.visible = GameSettings.atmospheric_fog


# Riapplica i colori dello slider alla vegetazione gia' creata.
func _apply_mood() -> void:
	for entry in _mood_albedo:
		var mat := entry["material"] as StandardMaterial3D
		if not is_instance_valid(mat):
			continue
		match entry["role"]:
			&"bark":
				mat.albedo_color = ColorMood.bark()
			&"foliage":
				mat.albedo_color = ColorMood.foliage(int(entry["index"]))
			&"bush":
				mat.albedo_color = ColorMood.bush()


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


# Lampioni al sodio: una griglia sulla mappa, tenendo solo i punti su terreno piano e senza tetti sopra
func _place_lamps() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var map := get_tree().get_first_node_in_group("game_map") as GameMap
	if map == null:
		return
	var b := map.get_bounds().grow(-6.0)
	var space := get_world_3d().direct_space_state
	var ground_y := ($Player as Player).global_position.y
	var placed := 0
	var x := b.position.x
	while x < b.end.x and placed < MAX_LAMPS:
		var z := b.position.y
		while z < b.end.y and placed < MAX_LAMPS:
			var jitter := Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
			var from := Vector3(x + jitter.x, ground_y + 40.0, z + jitter.y)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -80.0, 0.0)))
			if not hit.is_empty() and hit.normal.y > 0.92 and absf(hit.position.y - ground_y) < 2.5:
				var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(hit.position + Vector3(0.0, 0.2, 0.0), hit.position + Vector3(0.0, 4.4, 0.0)))
				if up.is_empty():
					var lamp := StreetLamp.new()
					add_child(lamp)
					lamp.global_position = hit.position
					placed += 1
			z += LAMP_SPACING
		x += LAMP_SPACING


# Vegetazione mediterranea low-poly: silhouettes scure ai margini e foglie rade.
# Tutti gli elementi sono generati da primitive, senza dipendenze da asset esterni.
func _place_gothic_vegetation() -> void:
	await get_tree().physics_frame
	var map := get_tree().get_first_node_in_group("game_map") as GameMap
	if map == null:
		return
	var bounds := map.get_bounds()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var count := 18
	for i in range(count):
		var side := i % 4
		var p := Vector3.ZERO
		match side:
			0: p = Vector3(rng.randf_range(bounds.position.x + 5.0, bounds.end.x - 5.0), 0.0, bounds.position.y + 5.0)
			1: p = Vector3(rng.randf_range(bounds.position.x + 5.0, bounds.end.x - 5.0), 0.0, bounds.end.y - 5.0)
			2: p = Vector3(bounds.position.x + 5.0, 0.0, rng.randf_range(bounds.position.y + 5.0, bounds.end.y - 5.0))
			_: p = Vector3(bounds.end.x - 5.0, 0.0, rng.randf_range(bounds.position.y + 5.0, bounds.end.y - 5.0))
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 25.0, p - Vector3.UP * 25.0)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y < 0.88:
			continue
		var tree := Node3D.new()
		tree.name = "GothicOliveTree_%02d" % i
		add_child(tree)
		tree.global_position = hit.position
		tree.rotation.y = rng.randf_range(0.0, TAU)
		var height := rng.randf_range(3.0, 5.2)
		var trunk := MeshInstance3D.new()
		var trunk_mesh := CylinderMesh.new()
		trunk_mesh.top_radius = 0.10
		trunk_mesh.bottom_radius = 0.19
		trunk_mesh.height = height * 0.72
		trunk.mesh = trunk_mesh
		var bark := StandardMaterial3D.new()
		bark.albedo_color = ColorMood.bark()
		bark.roughness = 1.0
		_mood_albedo.append({"material": bark, "role": &"bark", "index": 0})
		trunk.material_override = bark
		trunk.position.y = height * 0.36
		tree.add_child(trunk)
		for j in range(4):
			var crown := MeshInstance3D.new()
			var crown_mesh := SphereMesh.new()
			crown_mesh.radius = rng.randf_range(0.75, 1.15)
			crown_mesh.height = crown_mesh.radius * 1.35
			crown.mesh = crown_mesh
			var foliage := StandardMaterial3D.new()
			foliage.albedo_color = ColorMood.foliage(j)
			foliage.roughness = 1.0
			_mood_albedo.append({"material": foliage, "role": &"foliage", "index": j})
			crown.material_override = foliage
			crown.position = Vector3(rng.randf_range(-0.8, 0.8), height * rng.randf_range(0.72, 1.08), rng.randf_range(-0.8, 0.8))
			crown.scale = Vector3(1.0, rng.randf_range(0.7, 1.0), 1.0)
			tree.add_child(crown)
	# Piccoli cespugli scuri, senza invadere il centro giocabile.
	for i in range(24):
		var p := Vector3(rng.randf_range(bounds.position.x + 4.0, bounds.end.x - 4.0), 0.0, rng.randf_range(bounds.position.y + 4.0, bounds.end.y - 4.0))
		if rng.randf() < 0.65:
			continue
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 15.0, p - Vector3.UP * 15.0))
		if hit.is_empty() or hit.normal.y < 0.9:
			continue
		var bush := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = rng.randf_range(0.28, 0.48)
		mesh.height = mesh.radius * 1.1
		bush.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = ColorMood.bush()
		mat.roughness = 1.0
		_mood_albedo.append({"material": mat, "role": &"bush", "index": 0})
		bush.material_override = mat
		add_child(bush)
		bush.global_position = hit.position + Vector3.UP * 0.22
