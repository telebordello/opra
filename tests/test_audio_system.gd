extends Node

# Test del sistema audio spaziale/ambienti/anti-accavallamento.
# Uso: godot --headless --path . res://tests/test_audio_system.tscn
# (scena: gli autoload AudioDirector/AudioEnv/GameSettings devono esistere)

var _failed := 0
var _passed := 0


func _ready() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	for t in ["test_buses", "test_routing", "test_cooldown_stats", "test_limits",
			"test_acoustic_zones", "test_settings_persistence"]:
		if await call(t) != true:
			_failed += 1
			push_error("FAIL %s: non completato (errore runtime?)" % t)
	print("Passed %d failed %d" % [_passed, _failed])
	print("Results: %d failed" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + label)


func test_buses() -> bool:
	for name in ["Master", "Music", "SFX", "Ambience", "Dialogue", "UI", "Reverb"]:
		_check(AudioServer.get_bus_index(name) != -1, "bus presente: " + name)
	var idx := AudioServer.get_bus_index("Reverb")
	var has_reverb := false
	for i in AudioServer.get_bus_effect_count(idx):
		if AudioServer.get_bus_effect(idx, i) is AudioEffectReverb:
			has_reverb = true
	_check(has_reverb, "bus Reverb con AudioEffectReverb")
	return true


func test_routing() -> bool:
	_check(AudioDirector.bus_for(&"ui") == &"UI", "ui -> UI")
	_check(AudioDirector.bus_for(&"voice") == &"Dialogue", "voice -> Dialogue")
	_check(AudioDirector.bus_for(&"voice_low") == &"Dialogue", "voice_low -> Dialogue")
	_check(AudioDirector.bus_for(&"fx") == &"SFX", "fx -> SFX")
	return true


func test_cooldown_stats() -> bool:
	AudioDirector.last_play.clear()
	AudioDirector.last_kind_play.clear()
	var played0 := AudioDirector.stats_played
	var rej0 := AudioDirector.stats_rejected_cooldown
	AudioDirector.play(GamePaths.SFX_PHONE_TAP)
	_check(AudioDirector.stats_played == played0 + 1, "primo suono riprodotto")
	AudioDirector.play(GamePaths.SFX_PHONE_TAP)
	_check(AudioDirector.stats_rejected_cooldown == rej0 + 1, "ripetizione immediata rifiutata dal cooldown")
	return true


func test_limits() -> bool:
	_check(AudioDirector.active_total() <= AudioDirector.MAX_TOTAL_VOICES, "voci attive entro il limite globale")
	_check(AudioDirector.MAX_PER_KIND.has(&"fx") and AudioDirector.MAX_PER_KIND.has(&"ui"), "limiti per categoria definiti")
	_check(int(AudioDirector.MAX_PER_KIND[&"voice"]) == 1, "una sola voce alla volta")
	var st: Dictionary = AudioDirector.stats()
	_check(st.has("active") and st.has("kinds") and st.has("rejected_limit"), "statistiche esposte per il debug")
	return true


func test_acoustic_zones() -> bool:
	var z1 := AcousticZone.new()
	z1.ac_profile = "stanza_piccola"
	z1.priority = 1
	var z2 := AcousticZone.new()
	z2.ac_profile = "tunnel"
	z2.priority = 5
	AudioEnv.enter_zone(z1)
	_check(AudioEnv.active_profile() == "stanza_piccola", "zona singola applicata")
	AudioEnv.enter_zone(z2)
	_check(AudioEnv.active_profile() == "tunnel", "priorità più alta vince")
	AudioEnv.exit_zone(z2)
	_check(AudioEnv.active_profile() == "stanza_piccola", "all'uscita torna il profilo precedente")
	AudioEnv.exit_zone(z1)
	_check(AudioEnv.active_profile() == "esterno", "senza zone si torna all'esterno")
	# Ordine d'ingresso inverso: stesso esito (deterministico).
	AudioEnv.enter_zone(z2)
	AudioEnv.enter_zone(z1)
	_check(AudioEnv.active_profile() == "tunnel", "ordine d'ingresso irrilevante")
	AudioEnv.exit_zone(z1)
	AudioEnv.exit_zone(z2)
	_check(AudioEnv.active_profile() == "esterno", "ripristino finale")
	z1.free()
	z2.free()
	return true


func test_settings_persistence() -> bool:
	var old_amb := GameSettings.ambience_volume
	var old_dlg := GameSettings.dialogue_volume
	var old_ui := GameSettings.ui_volume
	GameSettings.set_ambience_volume(0.42)
	GameSettings.set_dialogue_volume(0.66)
	GameSettings.set_ui_volume(0.77)
	GameSettings.save_settings()
	GameSettings.ambience_volume = 1.0
	GameSettings.dialogue_volume = 1.0
	GameSettings.ui_volume = 1.0
	GameSettings.load_settings()
	_check(is_equal_approx(GameSettings.ambience_volume, 0.42), "volume ambiente persistito")
	_check(is_equal_approx(GameSettings.dialogue_volume, 0.66), "volume dialoghi persistito")
	_check(is_equal_approx(GameSettings.ui_volume, 0.77), "volume UI persistito")
	GameSettings.set_ambience_volume(old_amb)
	GameSettings.set_dialogue_volume(old_dlg)
	GameSettings.set_ui_volume(old_ui)
	GameSettings.save_settings()
	return true
