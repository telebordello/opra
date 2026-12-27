class_name SurvivorRig
extends Node3D

# Rig Survivor (Step 5): possiede il nodo SurvivorHands sotto la camera,
# i contesti a clip (accendino, porta, torcia) e i click meccanici sintetici.
# WeaponManager delega qui; il ripristino avviene a fine contesto
# (nessuna clip non-loop in corso), poi emette context_ended.

signal context_ended

const SCRIPT_PATH := "res://LESED_Survivor_Hands/godot/survivor_hands.gd"

var active := false

var _inst: Node3D
var _mech: AudioStreamPlayer


func setup(camera: Node3D) -> bool:
	var script := load(SCRIPT_PATH) as GDScript
	if script == null:
		push_warning("SurvivorRig: survivor_hands.gd non caricabile, contesti disattivati.")
		return false
	_inst = script.new() as Node3D
	_inst.set("make_camera_current", false)
	_inst.set("flashlight_range", 10.0)
	_inst.set("flashlight_energy", 5.0)
	_mech = AudioStreamPlayer.new()
	_mech.bus = GameSettings.BUS_SFX
	add_child(_mech)
	camera.add_child(_inst)
	_inst.visible = false
	_inst.connect("clip_finished", _on_clip_finished)
	return true


func show_context(left_clip: String = "", right_clip: String = "") -> bool:
	if _inst == null:
		return false
	active = true
	_inst.visible = true
	if left_clip.begins_with("lighter"):
		_play_mech(&"lighter_click")
	elif left_clip.begins_with("flashlight"):
		_play_mech(&"switch_click")
	if left_clip != "":
		_inst.call("left", left_clip)
	if right_clip != "":
		_inst.call("right", right_clip)
	return true


func _play_mech(kind: StringName) -> void:
	if _mech == null:
		return
	_mech.stream = AmbienceSynth.make_one_shot(kind)
	_mech.play()


func _on_clip_finished(_clip: StringName) -> void:
	if _inst == null:
		return
	if bool(_inst.call("is_busy")):
		return
	_inst.visible = false
	active = false
	context_ended.emit()
