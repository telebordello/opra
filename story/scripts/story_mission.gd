class_name StoryMissionScript
extends RefCounted

# Classe base di OGNI missione narrativa. Uno script per missione, tutti uguali:
# il gestore (StoryMissionManager) carica il path "script" dal JSON, istanzia la
# classe e chiama gli hook qui sotto. Nessuna logica di missione vive fuori da story/.

var mission_id: String = ""
var context: Dictionary = {}


func setup(id: String) -> void:
	mission_id = id


# Chiamato quando la missione diventa attiva. ctx contiene player, manager, story.
func on_start(_ctx: Dictionary) -> void:
	pass


# Chiamato ogni frame mentre la missione e' attiva (se lo script lo richiede).
func on_update(_delta: float, _ctx: Dictionary) -> void:
	pass


# Chiamato quando la missione viene completata (prima di cambiare lo stato).
func on_complete(_ctx: Dictionary) -> void:
	pass


# Chiamato se la missione viene interrotta: ripristina TUTTO (HUD, camera, input, musica).
func on_interrupt(_ctx: Dictionary) -> void:
	pass


# Stato persistente della missione (viene messo nel salvataggio).
func serialize() -> Dictionary:
	return {}


func restore(_data: Dictionary) -> void:
	pass
