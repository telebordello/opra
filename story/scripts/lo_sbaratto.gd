extends StoryMissionScript

## Lo Sbaratto — minigioco del flipper, senza cutscene.
## Tutta la logica vive qui e usa solo gli hook standard del framework.

var _player: Player
var _manager
var _cfg: Dictionary = {}
var _minigame: PinballMinigame
var _hud_visible := true
var _locked_before := false
var _running := false


func on_start(ctx: Dictionary) -> void:
	_player = ctx.get("player") as Player
	_manager = ctx.get("manager")
	if _player == null:
		return
	_load_cfg()
	_hud_visible = _player.ui.visible
	_locked_before = _player.story_movement_locked
	_player.ui.visible = false
	_player.story_movement_locked = true
	_running = true
	_play_music()
	_start_minigame()


func _load_cfg() -> void:
	var data: Dictionary = (_manager.missions.get(mission_id, {}) as Dictionary) if _manager != null else {}
	_cfg = data.get("pinball", {}) as Dictionary
	if not _cfg.has("audio") and data.has("audio"):
		_cfg["audio"] = data.get("audio")


# La musica del minigioco vive dentro "pinball" nel JSON (con fallback legacy).
func _play_music() -> void:
	var audio_path := str(_cfg.get("audio", ""))
	if audio_path.is_empty():
		return
	if not ResourceLoader.exists(audio_path):
		audio_path = GamePaths.resolve_story_radio_track(audio_path.get_file())
	if not audio_path.is_empty():
		GameRadio.play_story_track(audio_path)


func _start_minigame() -> void:
	_minigame = PinballMinigame.new()
	_player.get_tree().current_scene.add_child(_minigame)
	_minigame.configure(
		int(_cfg.get("target_score", 1500)),
		float(_cfg.get("sabotage_difficulty", 0.55))
	)
	if _minigame.has_signal("finished"):
		_minigame.finished.connect(_on_minigame_finished)


func _on_minigame_finished() -> void:
	if not _running:
		return
	_running = false
	if _manager != null:
		# L'obiettivo "target_score" dichiara questo evento: senza, resterebbe
		# senza produttore (la chiusura resta comunque manuale).
		_manager.report_event("lo_sbaratto_complete", 1)
		_manager.complete_mission(mission_id)
	_restore()


func on_complete(_ctx: Dictionary) -> void:
	_restore()


func on_interrupt(_ctx: Dictionary) -> void:
	_restore()


func serialize() -> Dictionary:
	return {"running": _running}


func restore(data: Dictionary) -> void:
	_running = bool(data.get("running", false))
	if _running:
		_resume_after_load.call_deferred()


# Dopo un caricamento il minigioco non esiste più: lo si ricrea appena il
# mondo è pronto, invece di lasciare la missione attiva e bloccante per sempre.
func _resume_after_load() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	while true:
		var p := tree.get_first_node_in_group("player") as Player
		if p != null:
			if StoryManager.mission_manager == null or not StoryManager.mission_manager.active_missions.has(mission_id):
				return
			_player = p
			_manager = StoryManager.mission_manager
			_load_cfg()
			_hud_visible = _player.ui.visible
			_locked_before = _player.story_movement_locked
			_player.ui.visible = false
			_player.story_movement_locked = true
			_play_music()
			_start_minigame()
			return
		await tree.create_timer(0.5, true, false, true).timeout


func _restore() -> void:
	_running = false
	if is_instance_valid(_minigame):
		_minigame.queue_free()
	_minigame = null
	if is_instance_valid(_player):
		_player.ui.visible = _hud_visible
		_player.story_movement_locked = _locked_before
		if _player.ui.has_method("hide_cinematic_text"):
			_player.ui.hide_cinematic_text()
	GameRadio.stop_story_track(0.4)
