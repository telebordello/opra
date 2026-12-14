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
	var data: Dictionary = (_manager.missions.get(mission_id, {}) as Dictionary) if _manager != null else {}
	_cfg = data.get("pinball", {}) as Dictionary
	_hud_visible = _player.ui.visible
	_locked_before = _player.story_movement_locked
	_player.ui.visible = false
	_player.story_movement_locked = true
	_running = true
	_start_minigame()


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
