extends StoryMissionBase

## ce_un_passiu - agguato a ondate a Pian del Lago.
## Il giocatore arriva al punto d'incontro, poi affronta due ondate di
## assalitori. I compagni del Party (evocati dal telefono) combattono con lui:
## la missione non ne crea nessuno per conto proprio.
## Obiettivi nel JSON: waypoint_reached:ce_un_passiu x1 + kill x7 (3 + 4).

const WAVE_ONE := 3
const WAVE_TWO := 4

var _wave_one_spawned := false
var _wave_two_spawned := false
var _kills_at_waypoint := 0


func _begin(_ctx: Dictionary) -> void:
	var text := "Pian del Lago sembra tranquilla solo da lontano. Al punto d'incontro qualcuno ti aspetta."
	if Party.members.is_empty():
		text += " Sei da solo: dal telefono (EVOCA) puoi chiamare un sopravvissuto."
	caption(text, 6.0)
	set_waypoint(pick_mission_spot(0))


func _on_waypoint(_world_position: Vector3) -> void:
	super._on_waypoint(_world_position)
	if _wave_one_spawned or not _is_active():
		return
	_wave_one_spawned = true
	_kills_at_waypoint = _kill_progress()
	caption("Prima ondata: %d uomini ti chiudono la strada. Tieni la posizione." % WAVE_ONE, 4.0)
	spawn_attackers(WAVE_ONE)
	if _manager != null and not _manager.mission_progress_changed.is_connected(_on_progress):
		_manager.mission_progress_changed.connect(_on_progress)


# La seconda ondata entra quando la prima e' caduta: il conteggio parte dal
# kill registrati all'arrivo, cosi' un evento kill precedente non la anticipa.
func _on_progress(mission: String, objective: String, progress: int, target: int) -> void:
	if mission != mission_id or objective != "settle_debts":
		return
	if not _wave_one_spawned or _wave_two_spawned:
		return
	if progress >= target:
		return   # l'ultimo kill chiude la missione: niente ondata postuma
	if progress - _kills_at_waypoint < WAVE_ONE:
		return
	_wave_two_spawned = true
	caption("Seconda ondata: %d uomini. Il Party copre le spalle." % WAVE_TWO, 4.0)
	spawn_attackers(WAVE_TWO)


func _kill_progress() -> int:
	if _manager == null:
		return 0
	var progress: Dictionary = _manager.objective_progress.get(mission_id, {})
	return int(progress.get("settle_debts", 0))


func _is_active() -> bool:
	return _manager != null and str(_manager.mission_states.get(mission_id, "")) == "active"


func _cleanup() -> void:
	if _manager != null and _manager.mission_progress_changed.is_connected(_on_progress):
		_manager.mission_progress_changed.disconnect(_on_progress)
	super._cleanup()
