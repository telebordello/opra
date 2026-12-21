class_name WorldHeat
extends Node

# Heat/memoria locale per area (Fase 11, solo runtime, mai salvata).
# Spari e uccisioni alzano la heat della citta'; decade nel tempo. Influenza
# le soglie NPC (npc.gd) e il layer di tensione sintetico. Gestisce anche
# il riverbero del bus Ambience: la citta' aperta resta piu' asciutta.

const DECAY_PER_SEC := 0.03
const BUS_AMBIENCE := &"Ambience"

var heats := {}
var tension_level := 0.0
var area_name := "town"

var _tick := 0.0
var _tension_player: AudioStreamPlayer
var _reverb: AudioEffectReverb
var _wet := 0.08


func _ready() -> void:
	add_to_group("world_heat")
	_ensure_ambience_bus()
	_tension_player = AudioStreamPlayer.new()
	_tension_player.name = "TensionLayer"
	_tension_player.bus = BUS_AMBIENCE
	_tension_player.stream = AmbienceSynth.make_loop(&"tension")
	_tension_player.volume_db = -34.0
	_tension_player.autoplay = false
	add_child(_tension_player)
	_tension_player.play()


func _ensure_ambience_bus() -> void:
	var idx := AudioServer.get_bus_index(BUS_AMBIENCE)
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, BUS_AMBIENCE)
		AudioServer.set_bus_send(idx, GameSettings.BUS_MASTER)
	for i in range(AudioServer.get_bus_effect_count(idx)):
		var eff := AudioServer.get_bus_effect(idx, i)
		if eff is AudioEffectReverb:
			_reverb = eff
			return
	_reverb = AudioEffectReverb.new()
	_reverb.room_size = 0.4
	_reverb.damping = 0.6
	_reverb.spread = 1.0
	_reverb.wet = _wet
	_reverb.dry = 1.0
	AudioServer.add_bus_effect(idx, _reverb)


func area_at(_pos: Vector3) -> String:
	# La citta' e' un'unica area di gioco: nessuna soglia di coordinate.
	return "town"


func heat_at(pos: Vector3) -> float:
	return float(heats.get(area_at(pos), 0.0))


func current_heat() -> float:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return 0.0
	return heat_at(p.global_position)


func report_noise(pos: Vector3, intensity: float) -> void:
	var a := area_at(pos)
	heats[a] = clampf(float(heats.get(a, 0.0)) + intensity * 0.25, 0.0, 1.0)
	DebugLog.push(&"heat", "%s +%.2f -> %.2f" % [a, intensity * 0.25, float(heats[a])])


func report_violence(pos: Vector3, amount: float) -> void:
	report_noise(pos, amount * 2.0)


func _process(delta: float) -> void:
	_tick += delta
	for key in heats.keys():
		heats[key] = clampf(float(heats[key]) * exp(-DECAY_PER_SEC * delta), 0.0, 1.0)
	if _tick < 0.5:
		return
	_tick = 0.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		area_name = area_at(player.global_position)
	var heat := current_heat()
	var alerts := 0
	for node in get_tree().get_nodes_in_group("npc"):
		if int(node.get("state")) == 3:
			alerts += 1
	var combat := 0.15 if get_tree().get_nodes_in_group("enemy").size() > 0 else 0.0
	var target_tension := clampf(heat * 0.7 + float(alerts) * 0.18 + combat * heat, 0.0, 1.0)
	tension_level = lerpf(tension_level, target_tension, 0.35)
	if _tension_player != null:
		var duck := -6.0 if AudioDirector.voice_busy() else 0.0
		var vol := -34.0 + tension_level * 20.0 + duck
		if not DebugLog.ambience_enabled:
			vol = -80.0
		_tension_player.volume_db = lerpf(_tension_player.volume_db, maxf(vol, -40.0), 0.4)
	# Riverbero per area: aperto asciutto, chiuso bagnato.
	var wet_target := 0.08 if area_name == "town" else 0.38
	_wet = lerpf(_wet, wet_target, 0.25)
	if _reverb != null:
		_reverb.wet = _wet
		_reverb.room_size = lerpf(_reverb.room_size, 0.4 if area_name == "town" else 0.7, 0.25)
