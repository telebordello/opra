extends SceneTree

# Test di CharacterModel senza dipendere da modelli esterni:
#  - senza clip: fallback procedurale muove il visual ruotandolo, senza Y;
#  - con clip "idle": riproduce il clip;
#  - locomozione guidata dalla velocita' del parent;
#  - il fit appoggia i piedi tenendo conto della posizione del wrapper;
#  - un one-shot (pugno) riprende poi l'idle.
# Uso: godot --headless --path . --script res://tests/test_character_model.gd

var _failed := 0
var _passed := 0


func _initialize() -> void:
	for t in ["test_procedural_fallback", "test_animation_clip", "test_locomotion_switch", "test_fit_wrapper_offset", "test_oneshot_resumes_idle"]:
		var ok: Variant = await call(t)
		if ok != true:
			_failed += 1
			push_error("FAIL %s: non completato (errore runtime?)" % t)
	print("Passed %d failed %d" % [_passed, _failed])
	print("Results: %d failed" % _failed)
	quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + label)


func _make_wrapper(child: Node3D) -> CharacterModel:
	var wrapper := CharacterModel.new()
	wrapper.add_child(child)
	root.add_child(wrapper)
	return wrapper


func test_procedural_fallback() -> bool:
	var visual := Node3D.new()
	var wrapper := _make_wrapper(visual)
	await process_frame
	await process_frame
	_check(visual.rotation.z != 0.0, "il fallback procedurale ruota il visual")
	_check(absf(visual.position.y) < 0.01, "il fallback da fermo non solleva il visual oltre la compensazione del roll")
	wrapper.queue_free()
	await process_frame
	return true


func test_locomotion_switch() -> bool:
	var body := CharacterBody3D.new()
	root.add_child(body)
	var visual := Node3D.new()
	var anim := AnimationPlayer.new()
	var lib := AnimationLibrary.new()
	lib.add_animation("Idle", Animation.new())
	lib.add_animation("Walk", Animation.new())
	anim.add_animation_library("", lib)
	visual.add_child(anim)
	var wrapper := CharacterModel.new()
	wrapper.drive_by_parent_velocity = true
	wrapper.walk_speed_reference = 2.0
	wrapper.add_child(visual)
	body.add_child(wrapper)
	await process_frame
	await process_frame
	_check(anim.current_animation == "Idle", "da fermo riproduce Idle")
	body.velocity = Vector3(1.5, 0, 0)
	await process_frame
	await process_frame
	_check(anim.current_animation == "Walk", "in movimento riproduce Walk")
	body.velocity = Vector3.ZERO
	await process_frame
	await process_frame
	_check(anim.current_animation == "Idle", "tornato fermo riproduce Idle")
	body.queue_free()
	await process_frame
	return true


func test_animation_clip() -> bool:
	var visual := Node3D.new()
	var anim := AnimationPlayer.new()
	var clip := Animation.new()
	clip.loop_mode = Animation.LOOP_LINEAR
	clip.length = 1.0
	clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(0, NodePath("../IdlePivot"))
	clip.track_insert_key(0, 0.0, Vector3.ZERO)
	clip.track_insert_key(0, 1.0, Vector3(0.0, 0.05, 0.0))
	var lib := AnimationLibrary.new()
	lib.add_animation("idle_loop", clip)
	anim.add_animation_library("", lib)
	visual.add_child(anim)
	var pivot := Node3D.new()
	pivot.name = "IdlePivot"
	visual.add_child(pivot)
	var wrapper := _make_wrapper(visual)
	await process_frame
	_check(anim.current_animation == "idle_loop", "il clip idle viene riprodotto")
	_check(anim.is_playing(), "l'AnimationPlayer è in riproduzione")
	wrapper.queue_free()
	await process_frame
	return true


func test_fit_wrapper_offset() -> bool:
	var parent := Node3D.new()
	root.add_child(parent)
	var visual := Node3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.2, 1.0, 0.2)
	mi.mesh = box
	mi.position = Vector3(0.0, 0.5, 0.0)
	visual.add_child(mi)
	var wrapper := CharacterModel.new()
	wrapper.target_height = 1.0
	wrapper.feet_y_in_parent = 0.0
	wrapper.position = Vector3(0.0, 0.3, 0.0)
	wrapper.add_child(visual)
	parent.add_child(wrapper)
	await process_frame
	await process_frame
	_check(absf(wrapper.floor_gap_in_parent()) < 0.01, "fit: piedi a terra malgrado wrapper a y=0.3 (gap=%.4f)" % wrapper.floor_gap_in_parent())
	_check(absf(visual.position.y + 0.3) < 0.01, "fit: il visual compensa la posizione wrapper")
	parent.queue_free()
	await process_frame
	return true


func test_oneshot_resumes_idle() -> bool:
	var visual := Node3D.new()
	var anim := AnimationPlayer.new()
	var idle := Animation.new()
	idle.loop_mode = Animation.LOOP_LINEAR
	idle.length = 1.0
	var punch := Animation.new()
	punch.length = 0.05
	var lib := AnimationLibrary.new()
	lib.add_animation("Idle", idle)
	lib.add_animation("Punch_Cross", punch)
	anim.add_animation_library("", lib)
	visual.add_child(anim)
	var wrapper := _make_wrapper(visual)
	await process_frame
	_check(anim.current_animation == "Idle", "one-shot: idle iniziale")
	_check(wrapper.play_oneshot(["punch"]), "one-shot: play_oneshot trova la clip")
	_check(anim.current_animation == "Punch_Cross", "one-shot: clip di pugno in corso")
	await create_timer(0.45).timeout
	await process_frame
	_check(anim.current_animation == "Idle", "one-shot: scaduto riprende Idle")
	wrapper.queue_free()
	await process_frame
	return true
