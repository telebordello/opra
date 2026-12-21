extends Node

# Test dell'area giocabile della città per i waypoint delle missioni:
# bounds ampi, punti calpestabili generati e snap dentro la mappa.
# Uso: godot --headless --path . res://tests/test_city_waypoints.tscn

var _failed := 0
var _passed := 0
var _hints_before: Dictionary = {}


func _ready() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	# Niente scritture sullo slot reale né consumo degli hint del tutorial.
	if StoryManager.save_manager != null:
		StoryManager.save_manager.clear_active_slot()
	_hints_before = Tutorial.hints_shown.duplicate(true)
	var packed := load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "scena città caricabile")
	if packed == null:
		_finish()
		return
	var world: Node = packed.instantiate()
	add_child(world)
	for i in 10:
		await get_tree().physics_frame
	_check(world.is_in_group("game_world"), "mondo nel gruppo game_world")
	var bounds: Rect2 = world.call("get_waypoint_bounds")
	_check(bounds.size.x > 100.0 and bounds.size.y > 100.0, "bounds ampi (%.1f x %.1f)" % [bounds.size.x, bounds.size.y])
	var points: Array = world.call("get_waypoint_floor_points")
	_check(points.size() >= 40, "abbastanza punti calpestabili (%d)" % points.size())
	var all_inside := true
	for p: Vector3 in points:
		if not bounds.has_point(Vector2(p.x, p.z)):
			all_inside = false
			break
	_check(all_inside, "tutti i punti dentro i bounds")
	var snapped: Vector3 = world.call("snap_waypoint_to_floor", Vector3(9999.0, 0.0, -9999.0))
	_check(bounds.grow(0.1).has_point(Vector2(snapped.x, snapped.z)), "lo snap riporta dentro i bounds")

	# Integrazione missione: la prima missione demo parte e piazza il suo faro
	# su un punto reale della città.
	var mm = StoryManager.mission_manager
	mm.call("restore_progress", {})
	_check(mm.call("start_story_mission", "buonanotte_biscottino") == true, "missione 1 avviabile nella città")
	var player := get_tree().get_first_node_in_group("player") as Player
	_check(player != null and player.has_waypoint, "waypoint impostato sulla mappa città")
	if player != null:
		var wp: Vector3 = player.map_waypoint
		_check(bounds.grow(8.0).has_point(Vector2(wp.x, wp.z)), "waypoint dentro la mappa")
		player.clear_waypoint()
	mm.call("restore_progress", {})
	world.queue_free()
	for i in 3:
		await get_tree().process_frame
	_finish()


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("OK: ", label)
	else:
		_failed += 1
		push_error("FAIL: " + label)


func _finish() -> void:
	Tutorial.hints_shown = _hints_before
	Tutorial.call("_save")
	print("Passed %d failed %d" % [_passed, _failed])
	print("Results: %d failed" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)
