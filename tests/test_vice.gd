extends SceneTree

# Test della predisposizione Vice (cambio personaggio + autonomia).
# Uso: godot --headless --path . --script res://tests/test_vice.gd

# Alias per path: il test gira anche senza cache delle classi (--import).
const V := preload("res://scripts/characters/vice.gd")

var _failed := 0
var _passed := 0


func _initialize() -> void:
	for t in ["test_defaults", "test_switch", "test_autonomy"]:
		if call(t) != true:
			_failed += 1
			push_error("FAIL %s: non completato (errore runtime?)" % t)
	V.reset()
	print("Passed %d failed %d" % [_passed, _failed])
	print("Results: %d failed" % _failed)
	quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + label)


func test_defaults() -> bool:
	V.reset()
	_check(V.current_id() == &"peppe", "personaggio iniziale = Peppe Esporter")
	_check(str(V.current_character().get("name", "")) == "Peppe Esporter", "nome leggibile")
	_check(V.is_known(&"toto"), "Totò è registrato")
	_check(not V.is_known(&"nessuno"), "id sconosciuto non è registrato")
	return true


func test_switch() -> bool:
	V.reset()
	_check(V.set_character(&"toto"), "passaggio a Totò accettato")
	_check(V.current_id() == &"toto", "ora si gioca Totò")
	_check(not V.set_character(&"nessuno"), "id sconosciuto rifiutato")
	_check(V.current_id() == &"toto", "stato invariato dopo un id sconosciuto")
	return true


func test_autonomy() -> bool:
	V.reset()
	_check(not V.autonomy_active(), "autonomia spenta all'inizio")
	_check(V.begin_autonomy(), "autonomia attivabile (senza id sceglie Totò)")
	_check(V.autonomy_active() and V.autonomy_character_id() == &"toto", "il vice è Totò")
	_check(not V.begin_autonomy(&"peppe"), "il personaggio giocato non può essere vice")
	V.end_autonomy()
	_check(not V.autonomy_active(), "autonomia terminata")
	return true
