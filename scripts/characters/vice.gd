class_name Vice
extends RefCounted

# Predisposizione (non ancora integrata nel gameplay) al cambio del personaggio
# giocabile e all'autonomia del "vice": in certe parti del gioco il personaggio
# secondario agisce da solo mentre si gioca con quello scelto.
# - Personaggi registrati: Peppe Esporter (inizio), Totò Matricer (più avanti).
# - "Autonomia": segnaposto di stato/API; quando verrà implementata, il vice
#   riceverà un comportamento proprio dalla scena che lo attiva.
# Uso: Vice.set_character(&"toto"), Vice.begin_autonomy() / Vice.end_autonomy().

const DEFAULT_CHARACTER := &"peppe"

const CHARACTERS := {
	&"peppe": {"name": "Peppe Esporter", "scene": ""},
	&"toto": {"name": "Totò Matricer", "scene": ""},
}

static var _current_id: StringName = DEFAULT_CHARACTER
static var _autonomy_active := false
static var _autonomy_id: StringName = &""


static func is_known(id: StringName) -> bool:
	return CHARACTERS.has(id)


static func current_id() -> StringName:
	return _current_id


static func current_character() -> Dictionary:
	return CHARACTERS.get(_current_id, {})


# Cambia il personaggio giocabile. false se l'id non esiste (stato invariato).
static func set_character(id: StringName) -> bool:
	if not is_known(id):
		return false
	_current_id = id
	return true


# Il personaggio secondario agisce da solo. Con id vuoto usa il primo
# personaggio registrato diverso da quello giocabile (se esiste).
static func begin_autonomy(id: StringName = &"") -> bool:
	if id == &"":
		for candidate: StringName in CHARACTERS:
			if candidate != _current_id:
				id = candidate
				break
	if id == &"" or id == _current_id or not is_known(id):
		return false
	_autonomy_id = id
	_autonomy_active = true
	return true


static func end_autonomy() -> void:
	_autonomy_active = false
	_autonomy_id = &""


static func autonomy_active() -> bool:
	return _autonomy_active


static func autonomy_character_id() -> StringName:
	return _autonomy_id


# Riporta lo stato ai valori iniziali (utile nei test o al ritorno al menu).
static func reset() -> void:
	_current_id = DEFAULT_CHARACTER
	_autonomy_active = false
	_autonomy_id = &""
