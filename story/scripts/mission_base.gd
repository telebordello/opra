class_name StoryMissionBase
extends StoryMissionScript

## Base comune a tutte le missioni giocabili del pacchetto.
## Fornisce gli strumenti standard (segnaposto, sottotitoli, eventi, pulizia)
## cosi' ogni missione deve solo dichiarare il proprio comportamento in _begin().

var _player: Player
var _manager
var _host: Node
var _waypoint_pending := false
var _waypoint_target := Vector3.ZERO


func on_start(ctx: Dictionary) -> void:
	_player = ctx.get("player") as Player
	_manager = ctx.get("manager")
	_host = _player
	if _player != null and not _player.waypoint_reached.is_connected(_on_waypoint):
		_player.waypoint_reached.connect(_on_waypoint)
	_begin(ctx)


# Le missioni concrete sovrascrivono solo questo metodo.
func _begin(_ctx: Dictionary) -> void:
	pass


func _on_waypoint(world_position: Vector3) -> void:
	if not _waypoint_pending or _manager == null:
		return
	var dxz := Vector2(world_position.x - _waypoint_target.x, world_position.z - _waypoint_target.z).length()
	if dxz > 1.0:
		# Il segnaposto è stato spostato o cancellato da un altro sistema (es.
		# mappa completa): lo ripristino invece di far avanzare la missione.
		set_waypoint(_waypoint_target)
		return
	_waypoint_pending = false
	report("waypoint_reached:" + mission_id, 1)


func set_waypoint(world_position: Vector3) -> void:
	if _player == null:
		return
	# Le coordinate delle missioni sono legacy: se cadono fuori dall'area
	# giocabile della scena corrente vengono agganciate al pavimento.
	var snapped: Vector3 = StoryWaypointPlanner.snap_to_playable_floor(_player.get_tree(), world_position)
	_waypoint_target = snapped
	_player.set_waypoint(snapped)
	_waypoint_pending = true


func clear_waypoint() -> void:
	if _player != null:
		_player.clear_waypoint()
	_waypoint_pending = false


# Punto calpestabile stabile del mondo corrente, scelto per frazione (0..1)
# sull'elenco ordinato dei punti pavimento. Le missioni non inventano
# coordinate: il livello decide dove si puo' stare in piedi.
func pick_floor_spot(fraction: float) -> Vector3:
	if _player == null:
		return Vector3.ZERO
	var world: Node = _player.get_tree().get_first_node_in_group("game_world")
	if world != null and world.has_method("get_waypoint_floor_points"):
		var points_value: Variant = world.call("get_waypoint_floor_points")
		if points_value is Array and not (points_value as Array).is_empty():
			var points: Array = (points_value as Array).duplicate()
			points.sort_custom(func(a: Vector3, b: Vector3) -> bool:
				if not is_equal_approx(a.x, b.x):
					return a.x < b.x
				return a.z < b.z
			)
			var i := clampi(int(fraction * float(points.size() - 1)), 0, points.size() - 1)
			return points[i]
	return _player.global_position


# Punto della mappa per le missioni con coordinate legacy: distribuito in modo
# stabile in base a id missione e salt, invece di finire tutte allo stesso bordo.
func pick_mission_spot(salt: int = 0) -> Vector3:
	var fraction := float(absi((mission_id + ":" + str(salt)).hash()) % 1000) / 1000.0
	return pick_floor_spot(fraction)


func caption(text: String, seconds: float = 3.0) -> void:
	if _host == null:
		return
	var box := DialogueBox.get_box(_host)
	if box != null:
		box.show_caption("", text, seconds)


# Mondo di gioco della scena corrente (o la scena stessa come fallback).
func mission_world() -> Node:
	if _player == null:
		return null
	var world: Node = _player.get_tree().get_first_node_in_group("game_world")
	return world if world != null else _player.get_tree().current_scene


# Dialogo bloccante con un solo interlocutore: attende la chiusura del box.
func talk(who: String, lines: Array) -> void:
	if _host == null or _player == null:
		return
	var box := DialogueBox.get_box(_host)
	box.open(who, lines, _player)
	await box.closed


func report(event_id: String, amount: int = 1) -> void:
	if _manager != null:
		_manager.call("report_event", event_id, amount)


# Agguato standard delle missioni: spawna `count` nemici dal mondo di gioco.
func spawn_attackers(count: int) -> void:
	if _player == null:
		return
	var world: Node = _player.get_tree().get_first_node_in_group("game_world")
	if world == null or not world.has_method("_spawn_enemy"):
		return
	for i in range(count):
		# training=false: gli agguati di missione devono contare per gli
		# obiettivi "kill" (training=true e' riservato alle ondate ARMALI).
		world.call("_spawn_enemy", false)


func complete() -> void:
	if _manager != null:
		_manager.call("complete_mission", mission_id, true)


func on_complete(_ctx: Dictionary) -> void:
	_cleanup()


func on_interrupt(_ctx: Dictionary) -> void:
	_cleanup()


func _cleanup() -> void:
	if _player != null and _player.waypoint_reached.is_connected(_on_waypoint):
		_player.waypoint_reached.disconnect(_on_waypoint)
	clear_waypoint()


func serialize() -> Dictionary:
	return {"waypoint_pending": _waypoint_pending}


func restore(data: Dictionary) -> void:
	_waypoint_pending = bool(data.get("waypoint_pending", false))
	_resume_after_load(data)


# Dopo un caricamento on_start() non viene richiamato: ricostruiamo il
# contesto appena il mondo (player) esiste e deleghiamo a _on_restored().
# Attesa senza limite di frame: il salvataggio può essere caricato mentre si è
# ancora nei menu, e il mondo nasce solo quando la partita parte davvero.
func _resume_after_load(data: Dictionary) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	if StoryManager.mission_manager == null or not StoryManager.mission_manager.active_missions.has(mission_id):
		return
	while true:
		var p := tree.get_first_node_in_group("player") as Player
		if p != null:
			if StoryManager.mission_manager == null or not StoryManager.mission_manager.active_missions.has(mission_id):
				return
			_player = p
			_manager = StoryManager.mission_manager
			_host = _player
			if not _player.waypoint_reached.is_connected(_on_waypoint):
				_player.waypoint_reached.connect(_on_waypoint)
			_on_restored(data)
			return
		await tree.create_timer(0.5, true, false, true).timeout


# Le missioni concrete ricostruiscono qui il loro stato dopo un caricamento.
# Default: si riparte dall'inizio della sequenza (gli eventi sono idempotenti,
# meglio ripetere che restare bloccati). Le missioni con stato proprio la sovrascrivono.
func _on_restored(_data: Dictionary) -> void:
	_begin({})
