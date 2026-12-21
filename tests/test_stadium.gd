extends Node

# Test della mappa stadio/Curva:
# - la scena si istanzia (giocatore, folla completa limitata, interpreti, zone acustiche, portale);
# - il flag di ammissione si legge/scrivere su StoryManager e apre il cancello;
# - il rientro non duplica NPC (ogni visita ricostruisce da zero);
# - i punteggi dei minigiochi sono funzioni pure verificabili senza UI;
# - ogni minigioco si chiude in sicurezza (nessuno stato bloccato).
# Uso: godot --headless --path . res://tests/test_stadium.tscn

const FLAG_ADMITTED := "curva_admitted"
const FLAG_REPUTATION := "curva_reputation"

var _failed := 0
var _passed := 0


func _ready() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	for t in ["test_scene_loads", "test_flag_flow_and_gate", "test_no_duplicate_npcs_on_reentry",
			"test_bastimie_scoring", "test_rhythm_scoring", "test_data_file", "test_minigames_exit_safely"]:
		var ok: Variant = await call(t)
		if ok != true:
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


func _spawn_stadium() -> Node:
	var packed := load(GamePaths.SCENE_STADIUM) as PackedScene
	if packed == null:
		return null
	var stadium := packed.instantiate()
	get_tree().root.add_child(stadium)
	for i in 4:
		await get_tree().process_frame
	return stadium


func _despawn(stadium: Node) -> void:
	if stadium != null and is_instance_valid(stadium):
		stadium.queue_free()
	for i in 3:
		await get_tree().process_frame


func test_scene_loads() -> bool:
	var stadium := await _spawn_stadium()
	_check(stadium != null, "scena stadio caricabile")
	if stadium == null:
		return true
	_check(get_tree().get_first_node_in_group("player") != null, "giocatore istanziato nello stadio")
	_check(get_tree().get_nodes_in_group("npc").size() == 10, "10 NPC completi (folla seduta)")
	_check(get_tree().get_nodes_in_group("story_npc").size() == 6, "6 interpreti della Curva")
	_check(get_tree().get_nodes_in_group("acoustic_zone").size() == 3, "3 zone acustiche (esterno/corridoio/Curva)")
	var portal_found := false
	for child in stadium.get_children():
		if child is Node3D and child.get_script() == load("res://scripts/interaction/test_map_portal.gd"):
			portal_found = true
			break
	_check(portal_found, "portale d'uscita verso il Sanatorio")
	await _despawn(stadium)
	return true


func test_flag_flow_and_gate() -> bool:
	var had_admitted := StoryManager.story_flags.has(FLAG_ADMITTED)
	var old_admitted: Variant = StoryManager.story_flags.get(FLAG_ADMITTED, false)
	StoryManager.story_flags[FLAG_ADMITTED] = false
	var closed := await _spawn_stadium()
	_check(closed != null and not bool(closed.call("is_admitted")), "senza flag: non ammesso")
	_check(closed != null and not bool(closed.call("gate_is_open")), "senza flag: cancello chiuso")
	await _despawn(closed)
	StoryManager.story_flags[FLAG_ADMITTED] = true
	var open := await _spawn_stadium()
	_check(open != null and bool(open.call("is_admitted")), "flag letto all'ingresso")
	_check(open != null and bool(open.call("gate_is_open")), "ammesso: cancello aperto (salta la prova)")
	await _despawn(open)
	if had_admitted:
		StoryManager.story_flags[FLAG_ADMITTED] = old_admitted
	else:
		StoryManager.story_flags.erase(FLAG_ADMITTED)
	return true


func test_no_duplicate_npcs_on_reentry() -> bool:
	var first := await _spawn_stadium()
	var npc_first := get_tree().get_nodes_in_group("npc").size()
	var named_first := get_tree().get_nodes_in_group("story_npc").size()
	await _despawn(first)
	var second := await _spawn_stadium()
	_check(get_tree().get_nodes_in_group("npc").size() == npc_first, "rientro: stessi NPC completi, nessun duplicato")
	_check(get_tree().get_nodes_in_group("story_npc").size() == named_first, "rientro: stessi interpreti, nessun duplicato")
	_check(npc_first == 10 and named_first == 6, "conteggi attesi al rientro")
	await _despawn(second)
	return true


func test_bastimie_scoring() -> bool:
	var fragments := {
		"a": {"id": "a", "slot": 0, "punch": 5},
		"b": {"id": "b", "slot": 1, "punch": 4},
		"c": {"id": "c", "slot": 2, "punch": 3},
		"d": {"id": "d", "slot": 0, "punch": 2},
	}
	var recipes := [{"combo": ["a", "b", "c"], "bonus": 10, "line": "prova"}]
	var full := BastimieMinigame.score_phrase(["a", "b", "c"], fragments, recipes, 10.0, 10.0, [])
	# base 12 + combo 10 + tempismo 6 + varieta' 9 = 37
	_check(int(full["score"]) == 37, "frase completa: combo e tempismo premiati")
	var slow := BastimieMinigame.score_phrase(["a", "b", "c"], fragments, recipes, 0.0, 10.0, [])
	_check(int(slow["score"]) == 31 and int(slow["timing"]) == 0, "risposta lenta: niente bonus tempismo")
	var repeated := BastimieMinigame.score_phrase(["a", "b", "c"], fragments, recipes, 10.0, 10.0, ["a", "b", "c"])
	_check(int(repeated["penalty"]) == 18 and int(repeated["variety"]) == 0, "ripetere gli stessi frammenti: penalita'")
	var incoherent := BastimieMinigame.score_phrase(["a", "d"], fragments, recipes, 5.0, 10.0, [])
	_check(int(incoherent["penalty"]) >= 4, "due frammenti dello stesso slot: penalita' coerenza")
	var short := BastimieMinigame.score_phrase(["a"], fragments, recipes, 5.0, 10.0, [])
	_check(int(short["penalty"]) >= 8, "frase troppo corta: penalita'")
	_check(BastimieMinigame.reaction_for(0, [{"min": 0, "label": "FISCHI"}, {"min": 10, "label": "OH!"}]) == "FISCHI", "reazione bassa")
	_check(BastimieMinigame.reaction_for(40, [{"min": 0, "label": "FISCHI"}, {"min": 10, "label": "OH!"}]) == "OH!", "reazione alta")
	return true


func test_rhythm_scoring() -> bool:
	_check(RhythmMinigame.judge_note(0.02) == &"perfect", "finestra perfetto")
	_check(RhythmMinigame.judge_note(0.09) == &"good", "finestra bene")
	_check(RhythmMinigame.judge_note(-0.18) == &"ok", "finestra cosi' cosi' (anche in anticipo)")
	_check(RhythmMinigame.judge_note(0.6) == &"miss", "fuori finestra: miss")
	_check(RhythmMinigame.note_points(&"perfect", 0) == 100, "punti base perfetto")
	_check(RhythmMinigame.note_points(&"perfect", 4) == 120, "combo moltiplica i punti")
	_check(RhythmMinigame.note_points(&"miss", 10) == 0, "miss: zero punti")
	_check(RhythmMinigame.accuracy_percent(150, 300) == 50, "precisione 50%")
	_check(RhythmMinigame.accuracy_percent(500, 300) == 100, "precisione limitata a 100")
	_check(RhythmMinigame.accuracy_percent(0, 0) == 0, "precisione senza note: 0")
	return true


func test_data_file() -> bool:
	var path := "res://story/stadium/insulti.json"
	_check(FileAccess.file_exists(path), "insulti.json presente")
	var file := FileAccess.open(path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
	_check(parsed is Dictionary, "insulti.json valido")
	if parsed is Dictionary:
		var data: Dictionary = parsed
		_check((data.get("fragments", []) as Array).size() >= 15, "frammenti sufficienti")
		_check((data.get("recipes", []) as Array).size() >= 4, "combo scritte")
		_check((data.get("prompts", []) as Array).size() >= 4, "bersagli scritti")
	return true


func test_minigames_exit_safely() -> bool:
	for script in [BastimieMinigame, RhythmMinigame, TamburoMinigame]:
		var game: StadiumMinigame = (script as GDScript).new() as StadiumMinigame
		var closed: Array = []
		game.finished.connect(func(win: bool, score: int) -> void: closed.append([win, score]))
		get_tree().root.add_child(game)
		await get_tree().process_frame
		game.call("_on_cancel")
		await get_tree().process_frame
		_check(closed.size() == 1, "%s: uscita con ESC emette il risultato" % script.get_global_name())
		_check(not is_instance_valid(game), "%s: nodo liberato, nessuno stato bloccato" % script.get_global_name())
	# Un minigioco del tamburo completo (non una classe astratta) esiste.
	var drum := TamburoMinigame.new() as StadiumMinigame
	_check(drum is RhythmMinigame, "il tamburo usa il motore ritmico condiviso")
	drum.free()
	return true
