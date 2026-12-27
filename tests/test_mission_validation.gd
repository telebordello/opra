extends Node

# Validazione del sistema missioni (§15) ed economia ferro (§16):
# catalogo sano, niente sblocco forzato, completamento validato una sola volta
# con ricompense, restore senza id fantasma, vecchi salvataggi canonici,
# vendita ferro con ricontrolli e prezzi da dato unico.
# Uso: godot --headless --path . res://tests/test_mission_validation.tscn  (scena: gli autoload sono registrati)

var _failed := 0
var _passed := 0
var _mm = null


func _ready() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	# I test girano nella user dir reale: niente scritture sullo slot attivo,
	# e gli hint del tutorial vengono rimessi com'erano prima.
	if StoryManager.save_manager != null:
		StoryManager.save_manager.clear_active_slot()
	var hints_before: Dictionary = Tutorial.hints_shown.duplicate(true)
	_mm = StoryManager.mission_manager
	for t in ["test_catalog", "test_locked_rejected", "test_incomplete_rejected",
			"test_auto_complete_rewards_once", "test_chain_and_rewards",
			"test_restore_ghost_and_legacy", "test_merchant_economy"]:
		var ok: Variant = await call(t)
		if ok != true:
			_failed += 1
			push_error("FAIL %s: non completato (errore runtime?)" % t)
	Tutorial.hints_shown = hints_before
	Tutorial.call("_save")
	print("Passed %d failed %d" % [_passed, _failed])
	print("Results: %d failed" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + label)


func _reset() -> void:
	_mm.call("restore_progress", {})
	Inventory.reset_to_defaults()


func _state(id: String) -> String:
	return str((_mm.get("mission_states") as Dictionary).get(id, "?"))


func test_catalog() -> bool:
	_check((_mm.get("missions") as Dictionary).size() == 23, "catalogo con 23 missioni")
	var report: Array = _mm.call("validate_catalog_report")
	for line in report:
		print("CATALOG PROBLEM: ", line)
	_check(report.is_empty(), "report catalogo vuoto (niente cicli/irraggiungibili/script/reward rotti)")
	return true


func test_locked_rejected() -> bool:
	_reset()
	_check(_mm.call("start_story_mission", "porco_di_sandrine") == false, "avvio con prerequisito mancante rifiutato")
	_check(_state("porco_di_sandrine") == "locked", "stato resta locked (niente sblocco forzato)")
	return true


func test_incomplete_rejected() -> bool:
	_reset()
	_check(_mm.call("start_story_mission", "buonanotte_biscottino") == true, "radice avviabile")
	_check(_mm.call("complete_story_mission", "buonanotte_biscottino") == false, "completamento senza obiettivi rifiutato")
	_check(_state("buonanotte_biscottino") == "active", "resta attiva dopo il rifiuto")
	return true


func test_chain_and_rewards() -> bool:
	_reset()
	_check(_mm.call("start_story_mission", "buonanotte_biscottino") == true, "radice parte")
	_mm.call("report_event", "waypoint_reached:buonanotte_biscottino", 1)
	_check(_state("buonanotte_biscottino") == "active", "il solo waypoint non chiude più la radice narrativa")
	_mm.call("report_event", "biscottino_faded", 1)
	_mm.call("report_event", "coppola_taken", 1)
	_check(_state("buonanotte_biscottino") == "completed", "gli eventi narrativi completano la radice")
	# Puliziari ora chiude la catena demo: si sblocca solo dopo le tre missioni.
	_mm.call("restore_progress", {
		"completed_missions": ["buonanotte_biscottino", "non_ti_ho_detto_niente", "porco_di_sandrine"],
		"objective_progress": {}
	})
	_check(_mm.call("start_story_mission", "puliziari") == true, "puliziari sbloccata dal completamento della catena demo")
	var birra0 := Inventory.count("birra")
	_mm.call("report_event", "kill", 5)
	_mm.call("report_event", "drink", 1)
	_check(_state("puliziari") == "completed", "kill+drink completano puliziari")
	_check(Inventory.count("birra") == birra0 + 2, "ricompensa birra x2 erogata una volta")
	_mm.call("report_event", "kill", 5)
	_check(_mm.call("complete_story_mission", "puliziari") == false, "secondo completamento rifiutato")
	_check(Inventory.count("birra") == birra0 + 2, "nessuna ricompensa duplicata")
	return true


func test_auto_complete_rewards_once() -> bool:
	_reset()
	_check(_mm.call("start_story_mission", "barbaglio") == true, "secondaria avviabile")
	var birra0 := Inventory.count("birra")
	_mm.call("report_event", "waypoint_reached:barbaglio", 1)
	_mm.call("report_event", "kill", 3)
	_check(_state("barbaglio") == "completed", "secondaria completata dagli eventi")
	_check(Inventory.count("birra") == birra0 + 1, "ricompensa oggetto una volta (auto-complete)")
	_check(bool((StoryManager.get("story_flags") as Dictionary).get("barbaglio_done", false)), "ricompensa flag registrata")
	_mm.call("report_event", "kill", 3)
	_check(Inventory.count("birra") == birra0 + 1, "eventi duplicati non duplicano ricompense")
	return true


func test_restore_ghost_and_legacy() -> bool:
	_reset()
	_mm.call("restore_progress", {"active_missions": ["missione_fantasma"], "completed_missions": [], "objective_progress": {}})
	_check(not (_mm.get("active_missions") as Array).has("missione_fantasma"), "id attivo fantasma potato al restore")
	_check(_mm.call("start_story_mission", "buonanotte_biscottino") == true, "nessun blocco residuo dopo la potatura")
	_mm.call("restore_progress", {"active_missions": [], "completed_missions": ["mission_0_puliziari"], "objective_progress": {}})
	_check((_mm.get("completed_missions") as Array).has("puliziari"), "vecchio id canonizzato in puliziari")
	_reset()
	return true


func test_merchant_economy() -> bool:
	_reset()
	_check(absf(float(Inventory.info("ferro_vecchio").get("sell_price", -1.0)) - 2.0) < 0.001, "prezzo ferro da dato oggetto (2.0)")
	var packed := load(GamePaths.SCENE_TEST_MAP) as PackedScene
	_check(packed != null, "scena mappa test caricabile")
	if packed == null:
		return true
	var map: Node = packed.instantiate()
	get_tree().root.add_child(map)
	for i in 60:
		await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("player") as Player
	_check(player != null, "player nella mappa test")
	var merchant := _find_by_class(map, "ScrapMerchant")
	_check(merchant != null, "mercante presente nella mappa test")
	if player == null or merchant == null:
		map.queue_free()
		return true
	Inventory.add("ferro_vecchio", 3)
	var box := DialogueBox.get_box(map)
	var money0: float = player.money
	merchant.call("_sell", 2, box)
	_check(Inventory.count("ferro_vecchio") == 1, "vendita 2: ferro residuo 1")
	_check(is_equal_approx(player.money, money0 + 4.0), "vendita 2: +4 euro (prima %s dopo %s)" % [money0, player.money])
	merchant.call("_sell", 5, box)
	_check(Inventory.count("ferro_vecchio") == 0, "vendita oltre possesso: vende solo l'esistente")
	_check(is_equal_approx(player.money, money0 + 6.0), "vendita oltre possesso: pagato solo il presente")
	merchant.call("_sell", 1, box)
	_check(is_equal_approx(player.money, money0 + 6.0), "vendita a inventario vuoto: nessun pagamento")
	var event_ids: Array = StoryManager.event_manager.get_event_ids()
	_check(event_ids.has("sell_scrap"), "evento sell_scrap registrato a transazione riuscita")
	box.hide_box()
	map.queue_free()
	for i in 3:
		await get_tree().process_frame
	return true


func _find_by_class(root_node: Node, class_name_str: String) -> Node:
	for n in root_node.find_children("*", class_name_str, true, false):
		return n
	return null

