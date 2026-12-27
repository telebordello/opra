extends StoryMissionBase

# Tutorial di Totò: promemoria, chiamata e segnaposto li gestisce StoryDirector;
# qui si aggiunge l'unica cosa che il framework non fa: i Maonzesi da affrontare.
# Obiettivi JSON: kill x5 + drink x1.

const ATTACKERS := 5

var _spawned := false


func _begin(_ctx: Dictionary) -> void:
	caption("Incontrati con Totò Matricer - Tutorial", 4.0)
	Tutorial.hint_once("puliziari_fight", "Maonzesi in arrivo: combatti col tasto sinistro, Q cambia arma.", 6.0)


# Il director mette il waypoint; all'arrivo entra la banda del tutorial.
func _on_waypoint(world_position: Vector3) -> void:
	super._on_waypoint(world_position)
	if _spawned:
		return
	_spawned = true
	caption("Totò: «Pe', questi ti stavano cercando». Maonzesi alle porte.", 4.0)
	spawn_attackers(ATTACKERS)
