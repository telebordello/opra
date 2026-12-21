extends SceneTree

# Verifica headless della doppia W: due premute di move_forward entro la
# finestra attivano la velocita' arena (dash_until_msec) e current_move_speed
# sale da walk_speed verso speed. Uso:
#   godot --headless --path . --script res://tests/test_arena_speed.gd

var _failed := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("OK: ", msg)
	else:
		_failed += 1
		push_error("FAIL: " + msg)


func _frames(n: int) -> void:
	for i in range(n):
		await physics_frame


func _initialize() -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(60.0, 1.0, 60.0)
	cs.shape = shape
	cs.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(cs)
	root.add_child(body)

	var packed := load("res://scenes/characters/player.tscn") as PackedScene
	var player := packed.instantiate()
	root.add_child(player)
	player.global_position = Vector3(0.0, 1.2, 0.0)

	await _frames(60)   # atterraggio + setup input
	_check(absf(float(player.get("current_move_speed")) - float(player.get("walk_speed"))) < 0.8,
		"parte alla velocita' di passo (%.2f)" % float(player.get("current_move_speed")))

	Input.action_press("move_forward")
	await _frames(2)
	Input.action_release("move_forward")
	await _frames(15)
	Input.action_press("move_forward")
	await _frames(5)
	_check(int(player.get("dash_until_msec")) > Time.get_ticks_msec(),
		"doppia W attiva la velocita' arena")
	Input.action_release("move_forward")

	Input.action_press("move_forward")
	var reached := false
	for i in range(220):
		await physics_frame
		if float(player.get("current_move_speed")) > 6.5:
			reached = true
			break
	Input.action_release("move_forward")
	_check(reached, "current_move_speed sale oltre 6.5 (ora %.2f)" % float(player.get("current_move_speed")))

	print("Results: %d failed" % _failed)
	quit(1 if _failed > 0 else 0)
