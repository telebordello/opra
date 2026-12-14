class_name StoryMissionBase
extends StoryMissionScript

## Base comune a tutte le missioni giocabili del pacchetto.
## Fornisce gli strumenti standard (segnaposto, sottotitoli, eventi, pulizia)
## cosi' ogni missione deve solo dichiarare il proprio comportamento in _begin().

var _player: Player
var _manager
var _host: Node
var _waypoint_pending := false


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


func _on_waypoint(_world_position: Vector3) -> void:
	if _waypoint_pending and _manager != null:
		_waypoint_pending = false
		_manager.call("report_event", "waypoint_reached:" + mission_id, 1)


func set_waypoint(world_position: Vector3) -> void:
	if _player == null:
		return
	_player.set_waypoint(world_position)
	_waypoint_pending = true


func clear_waypoint() -> void:
	if _player != null:
		_player.clear_waypoint()
	_waypoint_pending = false


func caption(text: String, seconds: float = 3.0) -> void:
	if _host == null:
		return
	var box := DialogueBox.get_box(_host)
	if box != null:
		box.show_caption("", text, seconds)


func report(event_id: String, amount: int = 1) -> void:
	if _manager != null:
		_manager.call("report_event", event_id, amount)


func complete() -> void:
	if _manager != null:
		_manager.call("complete_mission", mission_id)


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
