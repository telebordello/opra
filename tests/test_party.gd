extends SceneTree

# Test Party: reclutamento, limite massimo, inseguimento, ordini, telefono.
# Uso: godot --headless --path . --script res://tests/test_party.gd

var _fails := 0


func _check(cond: bool, label: String) -> void:
	if cond:
		print("OK: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	for i in range(10):
		await process_frame

	var party := root.get_node_or_null("Party")
	_check(party != null, "autoload Party presente")
	if party == null:
		print("Results: ", _fails, " failed")
		quit(1)
		return

	# I sopravvissuti non sono pre-piazzati: si evocano dal menu EVOCA del telefono.
	var m0 := party.call("spawn_survivor", "rosa") as PartyMember
	var m1 := party.call("spawn_survivor", "dino") as PartyMember
	_check(m0 != null and m1 != null, "evocazione sopravvissuti dal telefono")
	if m0 == null or m1 == null:
		print("Results: ", _fails, " failed")
		quit(1)
		return
	# Scala del giocatore: il modello (1.7) si scala sull'altezza del player
	# della scena caricata (formula di PartyMember._match_player_scale).
	# Nel vecchio Sanatorio il player era a 2.25 (atteso ~1.06); in main.tscn
	# (ospedale, scala 0.8) l'atteso è ~0.38.
	var player_scale_y := float((inst.get_node("Player") as Node3D).scale.y)
	var expected_scale := clampf(0.8 * player_scale_y / 1.7, 0.25, 3.0)
	_check(absf(m0.scale.y - expected_scale) < 0.15, "sopravvissuto in scala del giocatore (%.2f, atteso %.2f)" % [m0.scale.y, expected_scale])
	_check(party.add_member(m0), "reclutamento del primo compagno")
	_check(m0.recruited, "il compagno passa a recruited")
	_check(not party.add_member(m0), "niente duplicati: lo stesso membro non entra due volte")

	# Inseguimento: il giocatore si allontana, il compagno deve avvicinarsi.
	var player := inst.get_node("Player") as Node3D
	# Sposta il giocatore su un punto pavimento lontano (mai nel vuoto).
	# Sanatorio aveva _floor_points; main.gd espone get_waypoint_floor_points().
	var pts: Array = []
	if inst.has_method("get_waypoint_floor_points"):
		pts = inst.call("get_waypoint_floor_points")
	elif inst.get("_floor_points") is Array:
		pts = inst.get("_floor_points")
	_check(not pts.is_empty(), "punti pavimento disponibili (%d)" % pts.size())
	if pts.is_empty():
		print("Results: ", _fails, " failed")
		quit(1)
		return
	var target_pt: Vector3 = pts[0]
	var far_d := 0.0
	for q in pts:
		var dd: float = (q as Vector3).distance_to(m0.global_position)
		if dd > far_d:
			far_d = dd
			target_pt = q
	player.global_position = target_pt + Vector3.UP * 0.5
	for i in range(480):
		await physics_frame
	var d1 := m0.global_position.distance_to(player.global_position)
	# Segue restando a distanza di formazione (non si incolla, non si perde).
	# Soglia larga: formazione + micro-esitazioni umane variano la distanza.
	_check(d1 < 12.0, "il compagno segue restando vicino (%.1f m, pos %s)" % [d1, str(m0.global_position.round())])

	# Ordine tramite telefono (bypassa la distanza).
	_check(party.issue_order(PartyMember.Order.HOLD, m0, true), "ordine a distanza dal telefono")
	_check(m0.order == PartyMember.Order.HOLD, "il compagno riceve MANTENERE LA POSIZIONE")
	# Perlustra e richiamo.
	_check(party.issue_order(PartyMember.Order.SCOUT, m0, true), "ordine PERLUSTRA")
	_check(m0.order == PartyMember.Order.SCOUT, "il compagno perlustra")
	_check(party.issue_order(PartyMember.Order.REGROUP, m0, true), "richiamo dal telefono")
	_check(m0.order == PartyMember.Order.REGROUP, "il compagno viene richiamato")

	# Limite massimo.
	for i in range(10):
		party.add_member(m1)
	_check(party.members.size() <= int(party.max_members), "limite massimo rispettato (%d)" % party.members.size())

	# Voce SQUADRA nel telefono.
	var phone = player.get("phone_ui")
	_check(phone != null and (phone.get("page_boxes") as Dictionary).has("squadra"), "sezione SQUADRA nel telefono")
	if phone != null:
		PartyPhoneUI.build(phone)
		var box := (phone.get("page_boxes") as Dictionary).get("squadra") as VBoxContainer
		_check(box != null and box.get_child_count() > 0, "pagina SQUADRA popolata")

	# Navigazione: il vecchio Sanatorio esponeva nav_find_path (A*); main.gd
	# non ha un grafo A*: usa i punti pavimento campionati (waypoint) e lo
	# steering diretto dei compagni (il check di inseguimento sopra copre
	# il comportamento reale nella scena ospedale).
	_check(inst.has_method("get_waypoint_floor_points") and pts.size() >= 2, "punti pavimento per la navigazione disponibili (%d)" % pts.size())
	if inst.has_method("nav_find_path"):
		if pts.size() > 8:
			var path: PackedVector3Array = inst.call("nav_find_path", pts[0], pts[pts.size() - 1])
			print("  path ", pts[0], " -> ", pts[pts.size() - 1], " = ", path.size(), " waypoint")
	# Fuoco amico: firma a 2 argomenti valida (era un errore runtime) e danno ridotto.
	var hp_before := m0.health
	m0.take_damage(30, &"pistol")
	_check(m0.health == hp_before - 6, "fuoco amico ridotto (30 -> %d)" % (hp_before - m0.health))
	# Abbattuto: resta nel Party a terra, poi si rianima.
	m0.take_damage(999)
	_check(m0.downed, "compagno abbattuto (a terra, non rimosso)")
	_check(party.members.has(m0), "resta nel Party mentre e' a terra")
	m0.revive()
	_check(not m0.downed and m0.health > 0, "rianimazione del compagno")

	# Rimozione: la voce resta solo finche' il Party esiste.
	party.remove_member(m0)
	_check(not m0.recruited, "rimozione del compagno")

	print("Results: ", _fails, " failed")
	quit(0 if _fails == 0 else 1)
