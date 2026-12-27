extends SceneTree

# MenuStyle (Task 2 UI overhaul): pannello inclinato, pulsanti menu-only,
# velo modale, dialoghi di conferma, intestazioni di sezione.
# Uso:
#   godot --headless --path . --script res://tests/test_ui_overhaul.gd

var _passed := 0
var _failed := 0
var _boot_finished := 0


func _on_boot_finished() -> void:
	_boot_finished += 1


func _check(cond: bool, label: String) -> bool:
	if cond:
		_passed += 1
		print("OK: ", label)
	else:
		_failed += 1
		print("FAIL: ", label)
	return cond


func _initialize() -> void:
	await process_frame

	# a. Pannello inclinato in SubViewport con Label figlia.
	var vp := SubViewport.new()
	vp.size = Vector2i(800, 600)
	root.add_child(vp)
	var panel := MenuStyle.make_slanted_panel(0.9, 18.0)
	panel.custom_minimum_size = Vector2(400.0, 300.0)
	var panel_label := Label.new()
	panel_label.text = "PROVA"
	panel.add_child(panel_label)
	vp.add_child(panel)
	await process_frame
	await process_frame
	_check(panel.is_visible_in_tree(), "a: pannello inclinato visibile in tree")
	_check(panel.size.x > 0.0 and panel.size.y > 0.0, "a: pannello ha dimensione assegnata (%s)" % str(panel.size))
	_check(panel.get_global_rect().encloses(panel_label.get_global_rect()),
		"a: rect globale label contenuto in quello del pannello (%s dentro %s)" % [str(panel_label.get_global_rect()), str(panel.get_global_rect())])
	vp.free()

	# b. make_button / style_button.
	var btn := MenuStyle.make_button("PROVA")
	_check(btn != null, "b: make_button non nullo")
	if btn != null:
		_check(btn.get_theme_stylebox("focus") != null, "b: stylebox focus non nullo")
		_check(btn.pressed.get_connections().size() >= 1, "b: pressed ha almeno una connessione (%d)" % btn.pressed.get_connections().size())
		btn.free()
	var plain := Button.new()
	MenuStyle.style_button(plain)
	_check(plain.get_theme_stylebox("normal") != null, "b: style_button su Button.new() imposta normal")
	plain.free()
	var primary_btn := MenuStyle.make_button("PRIMARIO", true)
	_check(primary_btn != null and primary_btn.get_theme_stylebox("normal") != null, "b: make_button primary imposta normal")
	if primary_btn != null:
		primary_btn.free()

	# b2. style_slider: override ambra (slider + grabber_area).
	var slider := HSlider.new()
	MenuStyle.style_slider(slider)
	var slider_box := slider.get_theme_stylebox("slider") as StyleBoxFlat
	var grabber_box := slider.get_theme_stylebox("grabber_area") as StyleBoxFlat
	_check(slider_box != null and slider_box.bg_color.is_equal_approx(NoirTokens.SIGNAL_AMBER),
		"b2: stylebox slider ambra")
	_check(grabber_box != null and grabber_box.bg_color.is_equal_approx(NoirTokens.SIGNAL_AMBER),
		"b2: stylebox grabber_area ambra")
	slider.free()

	# c. modal_dim.
	var dim := MenuStyle.modal_dim(0.7)
	_check(dim.mouse_filter == Control.MOUSE_FILTER_STOP, "c: modal_dim mouse_filter STOP")
	_check(is_equal_approx(dim.color.a, 0.7), "c: modal_dim alpha 0.7 (%s)" % str(dim.color.a))
	dim.free()

	# d. apply_to_dialog (due chiamate: nessuna connessione duplicata).
	var dialog := ConfirmationDialog.new()
	MenuStyle.apply_to_dialog(dialog)
	_check(dialog.get_ok_button().get_theme_stylebox("normal") != null,
		"d: apply_to_dialog imposta normal sul pulsante OK")
	var ok_conns_before := dialog.get_ok_button().pressed.get_connections().size()
	var cancel_conns_before := dialog.get_cancel_button().pressed.get_connections().size()
	MenuStyle.apply_to_dialog(dialog)
	_check(dialog.get_ok_button().pressed.get_connections().size() == ok_conns_before,
		"d: seconda apply_to_dialog non duplica connessione OK (%d)" % dialog.get_ok_button().pressed.get_connections().size())
	_check(dialog.get_cancel_button().pressed.get_connections().size() == cancel_conns_before,
		"d: seconda apply_to_dialog non duplica connessione Cancel (%d)" % dialog.get_cancel_button().pressed.get_connections().size())
	dialog.free()

	# e. section_header.
	var header := MenuStyle.section_header("X")
	_check(header != null and header.get_child_count() >= 2,
		"e: section_header contiene almeno 2 figli (%d)" % (header.get_child_count() if header != null else -1))
	if header != null:
		header.free()

	# f. Terminale di boot: LINES esatte, skip via InputEventKey una sola volta.
	_boot_finished = 0
	var boot_packed := load("res://scenes/menus/boot_terminal.tscn") as PackedScene
	_check(boot_packed != null, "f: scena boot_terminal caricabile")
	if boot_packed != null:
		var bvp := SubViewport.new()
		bvp.size = Vector2i(1280, 720)
		root.add_child(bvp)
		var boot = boot_packed.instantiate()
		boot.set("suppress_transition", true)
		boot.set("skip_grace_msec", 0)
		boot.finished.connect(_on_boot_finished)
		bvp.add_child(boot)
		await process_frame
		await process_frame
		var lines_val = boot.get("LINES")
		if lines_val == null:
			var bscr = boot.get_script()
			if bscr != null:
				lines_val = (bscr.get_script_constant_map() as Dictionary).get("LINES", null)
		var lines_arr: Array = lines_val if lines_val is Array else []
		_check(lines_arr.has("lo scheletro ponderante si risolverà mai?"),
			"f: LINES contiene PHRASE esatta (%s)" % str(lines_arr))
		var last_nonempty := ""
		for li in lines_arr.size():
			if str(lines_arr[li]).strip_edges() != "":
				last_nonempty = str(lines_arr[li])
		_check(last_nonempty == ">cumina l'opra",
			"f: ultima riga non vuota == COMMAND esatta ('%s')" % last_nonempty)
		_check(lines_arr.size() <= 9, "f: LINES <= 9 righe (%d)" % lines_arr.size())
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.keycode = KEY_ENTER
		Input.parse_input_event(ev)
		bvp.push_input(ev)
		await process_frame
		await process_frame
		_check(_boot_finished == 1, "f: finished emesso una volta dopo ENTER (%d)" % _boot_finished)
		var ev2 := InputEventKey.new()
		ev2.pressed = true
		ev2.keycode = KEY_ENTER
		Input.parse_input_event(ev2)
		bvp.push_input(ev2)
		await process_frame
		await process_frame
		_check(_boot_finished == 1 and is_instance_valid(boot) and boot.is_inside_tree(),
			"f: secondo ENTER ignorato, istanza ancora in albero (conteggio %d)" % _boot_finished)
		bvp.free()

	# g. Pausa (caratterizzazione): pause()/resume() sulla scena reale.
	# Tocca lo stato globale SceneTree.paused: il ripristino e' incondizionato.
	var pause_packed := load("res://scenes/menus/pause_menu.tscn") as PackedScene
	_check(pause_packed != null, "g: scena pause_menu caricabile")
	if pause_packed != null:
		var pvp := SubViewport.new()
		pvp.size = Vector2i(1920, 1080)
		root.add_child(pvp)
		var pause_menu = pause_packed.instantiate()
		pvp.add_child(pause_menu)
		await process_frame
		await process_frame
		var tree := pause_menu.get_tree()
		tree.paused = false
		pause_menu.pause()
		await process_frame
		_check(pause_menu.is_open == true, "g: pause() imposta is_open")
		_check(tree.paused == true, "g: pause() ferma l'albero")
		pause_menu.resume()
		await process_frame
		var resumed_is_open: bool = pause_menu.is_open == false
		var resumed_unpaused: bool = tree.paused == false
		# "finally" logico: qualunque esito sopra, l'albero non resta in pausa.
		tree.paused = false
		_check(resumed_is_open, "g: resume() azzera is_open")
		_check(resumed_unpaused, "g: resume() riprende l'albero")
		pvp.free()

	# h. Settings: conferma display con revert (Task 6).
	# GameSettings e' un autoload condiviso: salva i valori e ripristinali a fine test.
	# (In --script l'identificatore globale non esiste in compilazione: nodo a runtime.)
	var gs := root.get_node_or_null("GameSettings")
	_check(gs != null, "h: autoload GameSettings raggiungibile")
	var orig_res: int = int(gs.get("resolution_index")) if gs != null else 0
	var orig_win: int = int(gs.get("window_mode")) if gs != null else 0
	var settings_packed := load("res://scenes/menus/settings_menu.tscn") as PackedScene
	_check(settings_packed != null, "h: scena settings_menu caricabile")
	var settings: Node = settings_packed.instantiate() if settings_packed != null else null
	if settings != null:
		root.add_child(settings)
		await process_frame
		await process_frame
		settings.call("open")
		await process_frame
	var has_display_api: bool = settings != null and settings.has_method("_on_display_option") and settings.has_method("_resolve_display")
	_check(has_display_api, "h: SettingsMenu espone la macchina a stati display")
	if has_display_api and gs != null:
		settings.call("_on_display_option", "res", 0)
		await process_frame
		_check(int(gs.get("resolution_index")) == 0,
			"h: risoluzione applicata subito (index %d)" % int(gs.get("resolution_index")))
		_check(bool(settings.get("_display_pending")), "h: display pending dopo il cambio")
		var display_dialog := settings.get("_display_dialog") as Control
		_check(display_dialog != null and display_dialog.visible, "h: modale di conferma visibile")
		settings.call("_resolve_display", false)
		await process_frame
		_check(int(gs.get("resolution_index")) == orig_res,
			"h: revert ripristina la risoluzione (index %d atteso %d)" % [int(gs.get("resolution_index")), orig_res])
		_check(not bool(settings.get("_display_pending")), "h: pending azzerato dopo il revert")
		var selected_indices: Array = (settings.find_children("*", "OptionButton", true, false) as Array).map(
			func(o: OptionButton) -> int: return o.selected)
		_check(selected_indices.has(orig_res) and selected_indices.has(orig_win),
			"h: OptionButton display allineati (%s)" % str(selected_indices))
	if settings != null:
		settings.queue_free()
		await process_frame
	if gs != null:
		gs.set("resolution_index", orig_res)
		gs.set("window_mode", orig_win)

	# i. MissionsPanel (Task 7, caratterizzazione): open()/close() -> closed x1.
	# Gli script dei pannelli referenziano autoload (StoryManager, PlayerStats):
	# in --script l'identificatore globale non esiste in compilazione, quindi si
	# caricano a runtime (stesso script reale, autoload reali: nessuno stub).
	# Contatore in Array: le lambda GDScript catturano i locali per valore.
	var missions_closed := [0]
	var missions_script = load("res://scripts/ui/missions_panel.gd")
	var missions = missions_script.new() if missions_script != null else null
	_check(missions != null, "i: MissionsPanel istanziabile")
	if missions != null:
		missions.closed.connect(func(): missions_closed[0] += 1)
		var mvp := SubViewport.new()
		mvp.size = Vector2i(1920, 1080)
		root.add_child(mvp)
		mvp.add_child(missions)
		await process_frame
		await process_frame
		missions.open()
		await process_frame
		missions.close()
		await process_frame
		_check(missions_closed[0] == 1, "i: MissionsPanel closed emesso una volta (%d)" % missions_closed[0])
		_check(not missions.visible, "i: MissionsPanel non visibile dopo close")
		mvp.free()

	# j. StatsPanel (Task 7, caratterizzazione): open()/close() -> closed x1.
	var stats_closed := [0]
	var stats_script = load("res://scripts/ui/stats_panel.gd")
	var stats = stats_script.new() if stats_script != null else null
	_check(stats != null, "j: StatsPanel istanziabile")
	if stats != null:
		stats.closed.connect(func(): stats_closed[0] += 1)
		var stvp := SubViewport.new()
		stvp.size = Vector2i(1920, 1080)
		root.add_child(stvp)
		stvp.add_child(stats)
		await process_frame
		await process_frame
		stats.open()
		await process_frame
		stats.close()
		await process_frame
		_check(stats_closed[0] == 1, "j: StatsPanel closed emesso una volta (%d)" % stats_closed[0])
		_check(not stats.visible, "j: StatsPanel non visibile dopo close")
		stvp.free()

	# k. SaveSlotsPanel (Task 7, caratterizzazione): open()/close() -> closed x1.
	var saves_closed := [0]
	var saves_script = load("res://scripts/ui/save_slots_panel.gd")
	var saves = saves_script.new() if saves_script != null else null
	_check(saves != null, "k: SaveSlotsPanel istanziabile")
	if saves != null:
		saves.closed.connect(func(): saves_closed[0] += 1)
		var savp := SubViewport.new()
		savp.size = Vector2i(1920, 1080)
		root.add_child(savp)
		savp.add_child(saves)
		await process_frame
		await process_frame
		saves.open()
		await process_frame
		saves.close()
		await process_frame
		_check(saves_closed[0] == 1, "k: SaveSlotsPanel closed emesso una volta (%d)" % saves_closed[0])
		_check(not saves.visible, "k: SaveSlotsPanel non visibile dopo close")
		savp.free()

	# l. StoryScreen (Task 7): scena aperta -> Back esiste; (b2) focus sul Back.
	# ATTESO RED prima del fix: oggi story_screen.gd non fa grab_focus.
	var story_packed := load("res://scenes/story/story_screen.tscn") as PackedScene
	_check(story_packed != null, "l: scena story_screen caricabile")
	if story_packed != null:
		var svp := SubViewport.new()
		svp.size = Vector2i(1920, 1080)
		root.add_child(svp)
		var story: Control = story_packed.instantiate()
		svp.add_child(story)
		await process_frame
		await process_frame
		var back := story.get("_back") as Button
		_check(back != null, "l: pulsante Back presente")
		if back != null:
			_check(back.has_focus(), "l (b2): Back ha il focus all'apertura (RED atteso pre-fix)")
		svp.free()

	# m. MissionsPanel in gameplay (Task 11): ESC chiude il diario e non resta aperto.
	# Il pannello vive in un SubViewport: l'evento va inoltrato con push_input
	# (stessa tecnica della sezione f), altrimenti in headless non lo raggiunge.
	var esc_closed := [0]
	var esc_script = load("res://scripts/ui/missions_panel.gd")
	var esc_panel = esc_script.new() if esc_script != null else null
	_check(esc_panel != null, "m: MissionsPanel istanziabile per il test ESC")
	if esc_panel != null:
		esc_panel.closed.connect(func(): esc_closed[0] += 1)
		var evp := SubViewport.new()
		evp.size = Vector2i(1920, 1080)
		root.add_child(evp)
		evp.add_child(esc_panel)
		await process_frame
		await process_frame
		esc_panel.open()
		await process_frame
		var cancel := InputEventAction.new()
		cancel.action = "ui_cancel"
		cancel.pressed = true
		Input.parse_input_event(cancel)
		evp.push_input(cancel)
		await process_frame
		await process_frame
		_check(not esc_panel.visible, "m: ESC chiude il MissionsPanel (visible=false)")
		_check(esc_closed[0] == 1, "m: ESC emette closed una volta (%d)" % esc_closed[0])
		evp.free()

	print("Passed: %d" % _passed)
	print("Results: %d failed" % _failed)
	quit(1 if _failed > 0 else 0)
