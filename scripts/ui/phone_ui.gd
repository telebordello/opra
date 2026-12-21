class_name PhoneUI
extends Control

# Interfaccia del telefono: vive dentro un SubViewport che fa da schermo del telefono 3D.
# Il Player gli inoltra il mouse, quindi si usa direttamente "dalla mano".
#
# Aspetto ripristinato alla versione "Barbaglio" (pulsanti ampi, margini generosi,
# interfaccia ordinata e leggibile) mantenendo pero':
#  - tutte le opzioni della versione attuale (strumenti, inventario, armali, mappa...);
#  - la color scheme "Mon Amour" (tutta presa da NoirTokens);
#  - uno scrolling serio: ogni pagina ha il suo ScrollContainer (rotellina del mouse).
# Comando: P = tira fuori / rimetti in tasca il telefono.
# (gestiti in Player._input).

signal evoca_requested(entry: Dictionary)
signal mission_accepted
signal story_reminder_selected
signal story_call_answered
signal mission_launch_requested(mission_id: String)
signal armali_spawn_requested(count: int)
signal armali_auto_requested(enabled: bool)
signal map_requested
signal scene_requested(path: String)
signal teleport_requested(destination: String)

var player: Player
var pages := {}           # chiave -> ScrollContainer (schermata della pagina)
var page_boxes := {}      # chiave -> VBoxContainer (contenuto da riempire)
var titles := {"home": "PHONE_STATUS", "strumenti": "STIGLI DEBUG", "missioni_debug": "MISSIONI · DEBUG", "evoca": "PHONE_EVOCA", "radio": "PHONE_RADIO", "missione": "PHONE_MISSION", "armali": "MODALITÀ ARMALI", "inventario": "INVENTARIO", "squadra": "SQUADRA"}
var title: Label
var clock: Label
var toast: Label
var toast_tween: Tween
var back_btn: Button
var exit_hint: Label
var radio: RadioPlayer
var home_radio_btn: Button
var radio_state_label: Label
var radio_now: Label
var radio_bar: HSlider
var radio_time: Label
var _radio_bar_setting := false
var radio_play_btn: Button
var radio_list: VBoxContainer
var replay_btn: Button
var armali_auto_btn: Button
var armali_auto_enabled := false
var mission_offer_name: Label
var mission_offer_description: Label
var mission_offer_button: Button
var mission_home_button: Button
var story_reminder_direct := false
var incoming_call_active := false
var inventory_list: VBoxContainer

const PAGE_TEXT_WIDTH := 492.0      # 540 - 48 margini root (nessuna barra di scroll visibile)
const HOME_BUTTON_HEIGHT := 72.0    # standard: altezza di TUTTE le voci di menu del telefono
const LIST_ITEM_HEIGHT := 60.0      # voci di elenco (tracce radio, inventario)


func _ready() -> void:
	# La UI deve avere esattamente la dimensione dello schermo del telefono (il SubViewport).
	radio = player.radio if player != null else null
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = Vector2(get_viewport().size)
	get_viewport().size_changed.connect(func(): size = Vector2(get_viewport().size))
	theme = _make_theme()
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = NoirTokens.INK
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24.0
	root.offset_right = -24.0
	root.offset_top = 14.0
	root.offset_bottom = -18.0
	root.add_theme_constant_override("separation", 12)
	add_child(root)
	clock = Label.new()
	clock.text = "--:--   ▰  Wi-Fi"
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock.add_theme_font_size_override("font_size", 24)
	clock.add_theme_color_override("font_color", Color(NoirTokens.BIANCO, 0.9))
	root.add_child(clock)
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", NoirTokens.OCRA)
	root.add_child(title)
	root.add_child(HSeparator.new())
	var content := Control.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.clip_contents = true
	root.add_child(content)
	# Ogni pagina ha il proprio ScrollContainer: anche con TUTTE le opzioni attive
	# (home, strumenti, armali, inventario, radio...) niente resta fuori dal frame.
	for k in titles.keys():
		var scroll := ScrollContainer.new()
		scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		scroll.clip_contents = true
		scroll.visible = false
		# Niente slider visibili: si scorre solo con la rotellina del mouse.
		var bar := scroll.get_v_scroll_bar()
		if bar != null:
			bar.visible = false
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 10)  # stessa spaziatura della Home
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Niente SIZE_EXPAND_FILL in verticale: il VBox conserva l'altezza minima
		# dei figli e lo ScrollContainer calcola cosi' il vero intervallo di scorrimento.
		scroll.add_child(page)
		content.add_child(scroll)
		pages[k] = scroll
		page_boxes[k] = page
	# Lo scorrimento delle pagine avviene con la rotellina del mouse, inoltrata
	# dal Player al SubViewport: nessun pulsante o slider aggiuntivo.
	# Riga dei messaggi: posto fisso sopra il tasto Indietro.
	toast = Label.new()
	toast.custom_minimum_size.y = 64.0
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.add_theme_font_size_override("font_size", 24)
	toast.add_theme_color_override("font_color", NoirTokens.GOLD)
	toast.modulate.a = 0.0
	toast.visible = false   # non ruba spazio quando non c'e' nulla da dire
	root.add_child(toast)
	back_btn = _btn("◀  " + tr("PHONE_BACK"), func(): show_page("home"))
	back_btn.custom_minimum_size.y = 64.0
	root.add_child(back_btn)
	_build_home()
	_build_tools()
	_build_missioni_debug()
	_build_evoca()
	_build_radio()
	_build_mission_offer()
	_build_armali()
	_build_inventory()
	_build_squadra()
	show_page("home")
	var story := get_node_or_null("/root/StoryManager")
	if story != null and not story.story_progress_changed.is_connected(_refresh_home_title):
		story.story_progress_changed.connect(_refresh_home_title)


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = NoirTokens.font(&"mono_bold")   # tratto pieno: si legge nel SubViewport piccolo
	th.default_font_size = 27
	# Niente glow: fondi quasi opachi, l'accento e' solo bordo/testo, mai pieni luminosi.
	var fills := {
		"normal": [Color(NoirTokens.SMOG, 0.95), Color(NoirTokens.BORDER_ASH, 0.55)],
		"hover": [NoirTokens.RAISED_SURFACE, NoirTokens.SODIO],
		"pressed": [Color(NoirTokens.SODIO, 0.85), NoirTokens.SODIO],
		"focus": [Color(NoirTokens.SMOG, 0.98), NoirTokens.SODIO],
	}
	for state in fills.keys():
		var sb := StyleBoxFlat.new()
		sb.bg_color = fills[state][0]
		sb.border_color = fills[state][1]
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(2)
		sb.set_content_margin_all(10)
		th.set_stylebox(state, "Button", sb)
	for c in ["font_color", "font_hover_color", "font_focus_color"]:
		th.set_color(c, "Button", NoirTokens.TEXT)
	th.set_color("font_pressed_color", "Button", NoirTokens.INCHIOSTRO)
	th.set_color("font_color", "Label", NoirTokens.TEXT)
	return th


func _btn(text: String, cb: Callable, size_y := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = size_y
	b.focus_mode = Control.FOCUS_ALL
	# Testo a capo invece che tagliato: le voci lunghe (teletrasporti, missioni)
	# restano leggibili dentro lo schermo.
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.clip_text = false
	b.size_flags_horizontal = Control.SIZE_FILL
	b.pressed.connect(func(): _tap(); cb.call())
	return b


# --- Stile comune a tutte le pagine (identico alla Home) -------------------

func _section_label(text: String, size := 22, color: Color = NoirTokens.OCRA) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = PAGE_TEXT_WIDTH
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _menu_btn(text: String, cb: Callable) -> Button:
	return _btn(text, cb, HOME_BUTTON_HEIGHT)


func _list_btn(text: String, cb: Callable) -> Button:
	var b := _btn(text, cb, LIST_ITEM_HEIGHT)
	b.add_theme_font_size_override("font_size", 24)
	return b


func _tap() -> void:
	if player != null:
		player.ui.play_sfx(GamePaths.SFX_PHONE_TAP)


func set_clock(text: String) -> void:
	clock.text = text + "   ▰  Wi-Fi"


func reset() -> void:
	# Se c'e' una chiamata in arrivo, aprire il telefono deve mostrare la
	# schermata della chiamata, non la home (altrimenti l'offerta sparisce).
	if incoming_call_active and pages.has("missione"):
		show_page("missione")
		return
	show_page("home")


func show_page(name: String) -> void:
	if not pages.has(name):
		return
	for key in pages.keys():
		var page := pages[key] as Control
		page.visible = key == name
		if key == name:
			(page as ScrollContainer).scroll_vertical = 0.0
	# La barra in alto non è più un marchio fisso: sulla Home mostra la missione
	# in corso (o PHONE_STATUS se non c'è niente da fare).
	title.text = _home_title_text() if name == "home" else tr(str(titles.get(name, name)))
	back_btn.visible = name != "home"
	if name == "radio" and radio != null:
		radio.refresh()  # rilegge la cartella: le tracce nuove compaiono subito
	if name == "inventario":
		_refresh_inventory()
	call_deferred("_focus_first_button", pages[name] as Control)


func _focus_first_button(root: Control) -> void:
	for node in root.find_children("*", "Button", true, false):
		var candidate := node as Button
		if candidate != null and candidate.visible and candidate.is_visible_in_tree() and not candidate.disabled and candidate.focus_mode != Control.FOCUS_NONE:
			candidate.grab_focus()
			return
	if back_btn.visible:
		back_btn.grab_focus()


func show_toast(text: String) -> void:
	# Il toast vive dentro il telefono (SubViewport): resta il sistema locale.
	# Il presenter globale UIFeedback sta sulla schermata principale, non qui.
	toast.text = text
	toast.visible = true
	toast.modulate.a = 1.0
	if toast_tween != null and toast_tween.is_valid():
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.set_ignore_time_scale(true)
	toast_tween.tween_interval(1.6)
	toast_tween.tween_property(toast, "modulate:a", 0.0, 0.4)
	toast_tween.tween_callback(func(): toast.visible = false)


func offer_story_mission(offer_title: String, offer_description: String) -> void:
	incoming_call_active = true
	if mission_offer_name != null:
		mission_offer_name.text = "☎  " + offer_title
	if mission_offer_description != null:
		mission_offer_description.text = offer_description
	if mission_offer_button != null:
		mission_offer_button.text = "▸  RISPONDI"
		mission_offer_button.disabled = false
	show_page("missione")
	if title != null:
		title.text = "CHIAMATA IN ARRIVO"


# Schermata di chiamata in arrivo usata dalla sequenza di Totò.
# Il testo arriva dal blocco "call" del file missione.
func show_incoming_call(caller: String, message: String, answer_text: String = "RISPONDI") -> void:
	offer_story_mission(caller if caller != "" else "TOTÒ MATRICER", message)
	if mission_offer_button != null and answer_text != "":
		mission_offer_button.text = "▸  " + answer_text


func _on_mission_offer_pressed() -> void:
	if incoming_call_active:
		incoming_call_active = false
		if mission_offer_button != null:
			mission_offer_button.disabled = true
		story_call_answered.emit()
	else:
		mission_accepted.emit()


func prepare_story_mission(offer_title: String, offer_description: String) -> void:
	story_reminder_direct = false
	if mission_home_button != null:
		mission_home_button.disabled = false
	if mission_offer_name != null:
		mission_offer_name.text = "★  " + offer_title
	if mission_offer_description != null:
		mission_offer_description.text = offer_description
	if mission_offer_button != null:
		mission_offer_button.text = "▸  AVVIA MISSIONE"
	if mission_home_button != null:
		mission_home_button.text = "★  " + offer_title.to_upper()
		mission_home_button.visible = true


func prepare_story_reminder(reminder_title: String) -> void:
	# A differenza delle offerte missione, questa voce avvia la missione al primo clic.
	story_reminder_direct = true
	if mission_home_button != null:
		mission_home_button.text = "★  " + reminder_title.to_upper()
		mission_home_button.disabled = false
		mission_home_button.visible = true


func clear_story_reminder() -> void:
	story_reminder_direct = false
	if mission_home_button != null:
		mission_home_button.visible = false
		mission_home_button.disabled = false


func _on_mission_home_button_pressed() -> void:
	if story_reminder_direct:
		mission_home_button.disabled = true
		story_reminder_selected.emit()
	else:
		show_page("missione")


func clear_story_mission_offer() -> void:
	story_reminder_direct = false
	if mission_home_button != null:
		mission_home_button.visible = false
		mission_home_button.disabled = false
	if is_instance_valid(title):
		show_page("home")


func _build_mission_offer() -> void:
	var p: VBoxContainer = page_boxes["missione"]
	mission_offer_name = _section_label("★  " + tr("MISSION_CLEAN_TITLE"), 30)
	p.add_child(mission_offer_name)
	mission_offer_description = _section_label(tr("MISSION_CLEAN_DESC"), 22, NoirTokens.BIANCO)
	p.add_child(mission_offer_description)
	mission_offer_button = _menu_btn("▸  " + tr("PHONE_ACCEPT"), _on_mission_offer_pressed)
	p.add_child(mission_offer_button)


func _build_home() -> void:
	var p: VBoxContainer = page_boxes["home"]
	# Comando aggiornato: SU apre, GIU' chiude (testo fisso per non dipendere
	# dalla traduzione compilata, che potrebbe essere vecchia).
	exit_hint = _section_label("P PER USCIRE")
	p.add_child(_menu_btn("▸  " + tr("PHONE_EVOCA"), func(): show_page("evoca")))
	p.add_child(_menu_btn("▣  INVENTARIO", func(): show_page("inventario")))
	p.add_child(_menu_btn("🗺  MAPPA  (M)", func(): map_requested.emit()))
	p.add_child(_menu_btn("⚔  MODALITÀ ARMALI", func(): show_page("armali")))
	home_radio_btn = _menu_btn("▸  " + tr("PHONE_RADIO"), _on_radio_home_pressed)
	p.add_child(home_radio_btn)
	mission_home_button = _menu_btn("★  NUOVA MISSIONE", _on_mission_home_button_pressed)
	mission_home_button.visible = false
	p.add_child(mission_home_button)
	p.move_child(mission_home_button, 0) # Le missioni narrative sono la prima voce della Home.
	p.add_child(_menu_btn("▸  STIGLI DEBUG", func(): show_page("strumenti")))
	p.add_child(_menu_btn("★  MISSIONI · DEBUG", func(): show_page("missioni_debug")))
	p.add_child(exit_hint)


# Squadra: la voce in Home compare solo con almeno un compagno e resta per
# tutta la durata del Party (PartyPhoneUI riempie e aggiorna la pagina).
var _squad_home_btn: Button


func _build_squadra() -> void:
	_squad_home_btn = _menu_btn("▸  SQUADRA", func(): show_page("squadra"))
	page_boxes["home"].add_child(_squad_home_btn)
	page_boxes["home"].move_child(_squad_home_btn, page_boxes["home"].get_child_count() - 2)
	_squad_home_btn.visible = false
	var party := get_node_or_null("/root/Party")
	if party != null:
		_squad_home_btn.visible = party.members.size() > 0
		party.changed.connect(func() -> void: _squad_home_btn.visible = party.members.size() > 0)
	PartyPhoneUI.build(self)


func _build_armali() -> void:
	var p: VBoxContainer = page_boxes["armali"]
	p.add_child(_section_label("AREA DI ADDESTRAMENTO\nEvoca Maonzesi e affrontali. Non modifica le missioni."))
	p.add_child(_menu_btn("▸  EVOCA 1 MAONZESE", func(): armali_spawn_requested.emit(1)))
	p.add_child(_menu_btn("▸  EVOCA 3 MAONZESI", func(): armali_spawn_requested.emit(3)))
	armali_auto_btn = _menu_btn("▸  ONDATA: 10 OGNI 10 SEC", _toggle_armali_auto)
	p.add_child(armali_auto_btn)
	p.add_child(_section_label("I Maonzesi ti inseguiranno e potranno essere uccisi normalmente.", 19, NoirTokens.BIANCO))


# --- Inventario ------------------------------------------------------------

func _build_inventory() -> void:
	var p: VBoxContainer = page_boxes["inventario"]
	p.add_child(_section_label("Tutto quello che porti addosso."))
	inventory_list = VBoxContainer.new()
	inventory_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inventory_list.add_theme_constant_override("separation", 10)
	p.add_child(inventory_list)


func _refresh_inventory() -> void:
	if inventory_list == null:
		return
	for child in inventory_list.get_children():
		child.queue_free()
	for row in Inventory.rows():
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _note_style())
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		panel.add_child(box)
		var head := Label.new()
		head.text = "%s  %s  ×%d" % [str(row.get("icon", "•")), str(row.get("name", "?")), int(row.get("count", 0))]
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		head.custom_minimum_size.x = PAGE_TEXT_WIDTH - 40.0
		head.add_theme_font_size_override("font_size", 27)
		head.add_theme_color_override("font_color", NoirTokens.GOLD)
		box.add_child(head)
		var desc := Label.new()
		desc.text = str(row.get("desc", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size.x = PAGE_TEXT_WIDTH - 40.0
		desc.add_theme_font_size_override("font_size", 22)
		box.add_child(desc)
		inventory_list.add_child(panel)


# Riallinea il pulsante quando il mondo rifiuta (o ferma) l'ondata automatica.
func set_armali_auto_state(enabled: bool) -> void:
	armali_auto_enabled = enabled
	if armali_auto_btn != null:
		armali_auto_btn.text = "▸  FERMA ONDATA" if enabled else "▸  ONDATA: 10 OGNI 10 SEC"


func _toggle_armali_auto() -> void:
	armali_auto_enabled = not armali_auto_enabled
	armali_auto_btn.text = "■  FERMA ONDATA" if armali_auto_enabled else "⏱  ONDATA: 10 OGNI 10 SEC"
	armali_auto_requested.emit(armali_auto_enabled)


func _build_tools() -> void:
	var p: VBoxContainer = page_boxes["strumenti"]
	p.add_child(_section_label("STIGLI DEBUG · MECCANICHE E SPOSTAMENTI"))
	p.add_child(_menu_btn("★  MISSIONI · DEBUG", func(): show_page("missioni_debug")))
	p.add_child(_section_label("— MECCANICHE —", 22, NoirTokens.BIANCO))
	if OS.is_debug_build():
		p.add_child(_menu_btn("▸  IMPOSTA NOTTE", func(): _set_debug_time(true)))
	p.add_child(_menu_btn("▸  IMPOSTA GIORNO", func(): _set_debug_time(false)))
	p.add_child(_menu_btn("▸  CICLO ORARIO: ATTIVA / FERMA", _toggle_day_night_cycle))
	# Spostamenti: sia le aree fuori mappa sia i punti chiave della citta'.
	p.add_child(_section_label("— SPOSTAMENTI · TELETRASPORTO —", 22, NoirTokens.BIANCO))
	for entry: Dictionary in PhoneData.TELEPORTS:
		p.add_child(_menu_btn("▸  " + str(entry["label"]), _request_teleport.bind(str(entry["key"]))))
	# Mappe: il Sanatorio e' la scena principale; la citta' resta scena-test.
	p.add_child(_section_label("— MAPPE —", 22, NoirTokens.BIANCO))
	p.add_child(_menu_btn("▸  ENTRA: SANATORIO", func(): scene_requested.emit(GamePaths.SCENE_SANATORIO)))
	p.add_child(_menu_btn("▸  SCENA-TEST: CITTÀ", func(): scene_requested.emit(GamePaths.SCENE_CITY)))
	p.add_child(_menu_btn("▸  MAPPA TEST: ENTRA / RESET", func(): scene_requested.emit(GamePaths.SCENE_TEST_MAP)))
	p.add_child(_menu_btn("▸  ENTRA: STADIO SAN CATALDO", func(): scene_requested.emit(GamePaths.SCENE_STADIUM)))
	p.add_child(_menu_btn("▸  ESCI DALLO STADIO", func(): scene_requested.emit(GamePaths.SCENE_SANATORIO)))
	p.add_child(_menu_btn("▸  ESCI DALLA MAPPA TEST", func(): scene_requested.emit(GamePaths.SCENE_SANATORIO)))


# Pagina dedicata al debug delle missioni: tutto cio' che prima era mischiato
# tra gli stigli debug meccanici sta qui, ordinato per capitolo/blocco.
func _build_missioni_debug() -> void:
	var p: VBoxContainer = page_boxes["missioni_debug"]
	p.add_child(_section_label("MISSIONI · DEBUG\nLancia qualsiasi missione del framework."))
	p.add_child(_menu_btn("▸  AVVIA MISSIONE: TOTÒ MATRICER", func(): story_reminder_selected.emit()))
	var manager = StoryManager.mission_manager
	if manager != null:
		for chapter: Dictionary in manager.debug_catalog():
			var label := str(chapter.get("title", "Capitolo"))
			if bool(chapter.get("unassigned", false)):
				label += "  ·  DA ASSEGNARE"
			p.add_child(_section_label("— " + label + " —", 19, NoirTokens.OCRA))
			var last_block := -1
			for entry: Dictionary in chapter.get("missions", []):
				var block := int(entry.get("block", 0))
				if block != last_block and block > 0:
					p.add_child(_section_label("Blocco %d" % block, 15, NoirTokens.BIANCO))
				last_block = block
				var mission_id := str(entry.get("id", ""))
				var mission_title := str(entry.get("title", mission_id))
				var chain_suffix := "  ·  CATENA" if bool(entry.get("chain", false)) else ""
				p.add_child(_menu_btn("▸  " + mission_title + chain_suffix, _launch_mission.bind(mission_id)))


func _launch_mission(mission_id: String) -> void:
	mission_launch_requested.emit(mission_id)


func _request_teleport(key: String) -> void:
	teleport_requested.emit(key)


func _set_debug_time(night: bool) -> void:
	var day_night := get_tree().get_first_node_in_group("day_night") as NoirRender
	if day_night == null:
		show_toast("SISTEMA ORARIO NON DISPONIBILE")
		return
	day_night.set_night(night)
	show_toast("ORARIO IMPOSTATO: " + day_night.clock_text())


func _toggle_day_night_cycle() -> void:
	var day_night := get_tree().get_first_node_in_group("day_night") as NoirRender
	if day_night == null:
		show_toast("SISTEMA ORARIO NON DISPONIBILE")
		return
	var enabled := day_night.toggle_cycle()
	show_toast("CICLO AUTOMATICO " + ("ATTIVO" if enabled else "IN PAUSA"))


func _build_evoca() -> void:
	var p: VBoxContainer = page_boxes["evoca"]
	p.add_child(_section_label(tr("PHONE_PICK")))
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	p.add_child(list)
	for entry in PhoneData.EVOCA:
		list.add_child(_menu_btn("▸  " + str(entry["name"]), _pick_evoca.bind(entry)))
	# Sopravvissuti della squadra: evocali qui, poi parlagli con E per reclutarli.
	p.add_child(_section_label("SOPRAVVISSUTI"))
	for pr in PartyMemberProfile.default_profiles():
		list.add_child(_menu_btn("▸  " + pr.display_name, _evoca_survivor.bind(pr.id)))


func _evoca_survivor(profile_id: String) -> void:
	var party := get_node_or_null("/root/Party")
	if party == null:
		show_toast("SISTEMA SQUADRA NON DISPONIBILE")
		return
	var m = party.call("spawn_survivor", profile_id)
	show_toast("SOPRAVVISSUTO EVOCATO" if m != null else "EVOCAZIONE FALLITA")


func _pick_evoca(entry: Dictionary) -> void:
	show_toast(tr("PHONE_EVOKE") + "  " + str(entry["name"]).to_upper())
	evoca_requested.emit(entry)


func _note_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(NoirTokens.PANEL, 1.0)
	sb.border_color = NoirTokens.BORDER_ASH
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(NoirTokens.RADIUS)
	sb.set_content_margin_all(14)
	return sb


# --- Radio: le tracce vengono da assets/audio/radio (vedi RadioPlayer) ---

func _build_radio() -> void:
	var p: VBoxContainer = page_boxes["radio"]
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _note_style())
	panel.custom_minimum_size.y = 140.0
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	radio_state_label = Label.new()
	radio_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	radio_state_label.add_theme_font_size_override("font_size", 20)
	radio_state_label.add_theme_color_override("font_color", Color(NoirTokens.BIANCO, 0.7))
	box.add_child(radio_state_label)
	radio_now = Label.new()
	radio_now.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	radio_now.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	radio_now.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	radio_now.add_theme_font_size_override("font_size", 28)
	radio_now.add_theme_color_override("font_color", NoirTokens.GOLD)
	box.add_child(radio_now)
	p.add_child(panel)
	# Barra di avanzamento USABILE: clic/trascina per saltare avanti o indietro.
	radio_bar = HSlider.new()
	radio_bar.min_value = 0.0
	radio_bar.max_value = 1.0
	radio_bar.step = 0.001
	radio_bar.value = 0.0
	radio_bar.custom_minimum_size.y = 30.0
	radio_bar.focus_mode = Control.FOCUS_ALL
	UIStyle.style_slider(radio_bar)
	radio_bar.value_changed.connect(_on_radio_seek)
	p.add_child(radio_bar)
	radio_time = Label.new()
	radio_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	radio_time.add_theme_font_size_override("font_size", 20)
	p.add_child(radio_time)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var prev := _radio_btn("◀◀", func(): radio.previous())
	radio_play_btn = _radio_btn("▶", _radio_play_pressed)
	var stop := _radio_btn("■", func(): radio.stop())
	var nxt := _radio_btn("▶▶", func(): radio.next())
	for b in [prev, radio_play_btn, stop, nxt]:
		row.add_child(b)
	p.add_child(row)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var tracks_label := Label.new()
	tracks_label.text = tr("PHONE_RADIO_TRACKS")
	tracks_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tracks_label.add_theme_font_size_override("font_size", 22)
	tracks_label.add_theme_color_override("font_color", NoirTokens.OCRA)
	head.add_child(tracks_label)
	p.add_child(head)
	radio_list = VBoxContainer.new()
	radio_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	radio_list.add_theme_constant_override("separation", 10)
	p.add_child(radio_list)
	RadioLibraryUI.build(self)
	# Interattivita' a fine progressione: compare solo quando finisce l'ultima traccia.
	replay_btn = _menu_btn("▸  RIPARTI DALL'INIZIO", func(): radio.restart())
	replay_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	replay_btn.visible = false
	p.add_child(replay_btn)
	if radio != null:
		if not radio.changed.is_connected(_refresh_radio):
			radio.changed.connect(_refresh_radio)
		if not radio.playlist_ended.is_connected(_on_playlist_ended):
			radio.playlist_ended.connect(_on_playlist_ended)
	_refresh_radio()


# Tre pressioni consecutive di RADIO (entro 1,5 s) sbloccano la libreria:
# easter egg nascosto, nessuna combinazione di tastiera.
func _on_radio_home_pressed() -> void:
	if MusicUnlockController.press():
		show_toast("FREQUENZA SBLOCCATA — TUTTA LA LIBRERIA MUSICALE È ORA DISPONIBILE.")
		if player != null:
			player.ui.play_sfx(GamePaths.SFX_PHONE_TAP, 0.0, 0.6)
		RadioLibraryUI.refresh()
	show_page("radio")


func _radio_btn(text: String, cb: Callable) -> Button:
	var b := _btn(text, cb, LIST_ITEM_HEIGHT)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _on_radio_seek(value: float) -> void:
	if _radio_bar_setting or radio == null:
		return
	var total := radio.duration()
	if total <= 0.0 or radio.state == RadioPlayer.State.STOPPED:
		return
	radio.seek(value * total)


func _radio_play_pressed() -> void:
	if radio == null:
		return
	if radio.playlist_finished:
		radio.restart()   # a playlist finita il pulsante ▶ riavvolge e riparte
	else:
		radio.toggle()


func _on_playlist_ended() -> void:
	_refresh_radio()
	show_toast("FINE TRACCE · RIPARTI DALL'INIZIO?")


func _refresh_radio() -> void:
	if radio == null:
		return
	var playing := radio.state == RadioPlayer.State.PLAYING
	var finished := radio.playlist_finished
	home_radio_btn.text = "▸  " + tr("PHONE_RADIO") + ("  ♪" if radio.state != RadioPlayer.State.STOPPED else "")
	radio_play_btn.text = "↻" if finished else ("II" if playing else "▶")
	if finished:
		# Fine della progressione: la radio ASSETTA e chiede un'interazione
		# (pulsante ▶, ▶▶ o "RIPARTI DALL'INIZIO") invece di riavvolgersi da sola.
		radio_state_label.text = "FINE TRACCE"
		radio_now.text = "PREMI ▶ PER RIPARTIRE"
	else:
		match radio.state:
			RadioPlayer.State.PLAYING:
				radio_state_label.text = tr("PHONE_RADIO_ON")
				radio_now.text = radio.current_title()
			RadioPlayer.State.PAUSED:
				radio_state_label.text = tr("PHONE_RADIO_PAUSED")
				radio_now.text = radio.current_title()
			_:
				radio_state_label.text = ""
				radio_now.text = tr("PHONE_RADIO_EMPTY") if radio.tracks.is_empty() else tr("PHONE_RADIO_OFF")
	if replay_btn != null:
		replay_btn.visible = finished
	# Elenco tracce (la corrente e' evidenziata)
	for c in radio_list.get_children():
		c.queue_free()
	for i in radio.tracks.size():
		if not RadioLibraryUI.track_visible(radio.tracks[i]):
			continue   # brano bloccato o fuori dall'album selezionato
		var current := i == radio.index and radio.state != RadioPlayer.State.STOPPED
		var b := _list_btn(("▸  " if current else "♪  ") + RadioPlayer.title_of(radio.tracks[i]), radio.play_index.bind(i))
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if current:
			b.add_theme_color_override("font_color", NoirTokens.OCRA)
		radio_list.add_child(b)


func _process(_delta: float) -> void:
	# Barra di avanzamento della traccia (solo con la pagina radio aperta)
	if radio == null or radio_bar == null or not pages["radio"].visible:
		return
	_radio_bar_setting = true
	if radio.playlist_finished:
		radio_bar.value = 1.0
		radio_time.text = "FINE TRACCE · RIPARTI"
		_radio_bar_setting = false
		return
	var total := radio.duration()
	var now := radio.elapsed()
	radio_bar.value = now / total if total > 0.0 else 0.0
	_radio_bar_setting = false
	if radio.state == RadioPlayer.State.STOPPED:
		radio_time.text = ""
	else:
		radio_time.text = "%s / %s" % [_mmss(now), _mmss(total)]


func _mmss(seconds: float) -> String:
	return "%d:%02d" % [floori(seconds / 60.0), int(seconds) % 60]


# La vecchia voce "FRASI CELEBRI" è stata rimossa: lo spazio del titolo sulla
# Home ora mostra la missione attiva, collegata al sistema missioni narrativo.
func _home_title_text() -> String:
	var story := get_node_or_null("/root/StoryManager")
	if story != null and story.mission_manager != null:
		for key: Variant in story.mission_manager.missions.keys():
			if str(story.mission_manager.mission_states.get(str(key), "")) != "active":
				continue
			var data_value: Variant = story.mission_manager.missions.get(key, {})
			if not (data_value is Dictionary):
				continue
			var mission_title := tr(str((data_value as Dictionary).get("title", "")))
			if not mission_title.is_empty():
				return "★  " + mission_title.to_upper()
	return tr("PHONE_STATUS")


func _refresh_home_title() -> void:
	if not is_instance_valid(title):
		return
	var home_page: Control = pages.get("home", null) as Control
	if home_page != null and home_page.visible:
		title.text = _home_title_text()
