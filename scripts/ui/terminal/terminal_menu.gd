class_name TerminalMenu
extends TerminalScreen

## Menu terminale principale (Fase 7) e contenitore delle sezioni.
##
## Stesso guscio del terminale per tutto: menu principale, Salvataggi,
## Impostazioni, Missioni, Statistiche, Storia. `>gioca` apre la sezione
## SALVATAGGI (10 slot), non carica da solo. Il vecchio start_menu con la
## nebbia non esiste più: qui la logica dei pannelli è riusata nella pelle
## del terminale.
##
## API per test e sottoclassi:
##  open_section(id), current_section_id(), activate_item(id), adjust_item(...)
##  enter_game(mode, slot)  (con suppress_navigation non cambia scena)
##  open_console(), close_console(), submit_console_command(text)
## Campi-sezione: saves_section, settings_section, missions_section,
## stats_section, story_section, console.

signal game_requested(mode: String, slot: int)

const SECTION_HOME := "menu"
const DEFAULT_HINT := "SU-GIU · SCEGLI   INVIO · ACCETTA   ESC · ARRETU   F8 · CONSOLE"

## Se true enter_game non cambia scena (test).
var suppress_navigation := false
## True quando il terminale vive sopra una partita (pausa, game over).
var in_game := false
## Console cheat/debug disponibile (F8): di regola solo nelle build di debug
## (OS.is_debug_build()); un test o una build può forzarla.
var console_enabled := OS.is_debug_build()

var saves_section: TerminalSavesSection
var settings_section: TerminalSettingsSection
var missions_section: TerminalMissionsSection
var stats_section: TerminalStatsSection
var story_section: TerminalStorySection
var console: TerminalConsole
var console_open := false

var _section_id := SECTION_HOME
var _home_items: Array[TerminalMenuItem] = []


func _ready() -> void:
	super._ready()
	layer = 12
	console = TerminalConsole.new(self)
	saves_section = TerminalSavesSection.new(self)
	settings_section = TerminalSettingsSection.new(self)
	missions_section = TerminalMissionsSection.new(self)
	stats_section = TerminalStatsSection.new(self)
	story_section = TerminalStorySection.new(self)
	command_submitted.connect(_on_command_submitted)
	selection_changed.connect(_on_selection_changed)
	set_hint(DEFAULT_HINT)
	open_section(SECTION_HOME)


# --- Navigazione fra sezioni --------------------------------------------------------

func open_section(section_id: String) -> void:
	_section_id = section_id
	# Come il sorgente: chiudere le Impostazioni con una conferma video in
	# corso equivale a "Mantieni".
	if settings_section != null and settings_section.display_pending and section_id != "impostazioni":
		settings_section.resolve_display(true)
	if console_open:
		close_console()
	if settings_section != null:
		settings_section.capture_action = ""
	set_breadcrumb("opra@menu:~" if section_id == SECTION_HOME else "opra@menu:~/" + section_id)
	match section_id:
		SECTION_HOME:
			_build_home()
		"salvataggi":
			saves_section.build()
		"impostazioni":
			settings_section.build()
		"missioni":
			missions_section.build()
		"statistiche":
			stats_section.build()
		"storia":
			story_section.build()
		_:
			_build_home()


func current_section_id() -> String:
	return _section_id


## Home del menu: si sovrascrive in pausa e game over.
func _build_home() -> void:
	clear_output()
	set_header(_session_lines())
	print_line("oracchì, stasira chi c'è di fa?", &"normal")
	print_line("statu: prontu · scegli un cumannu.", &"dim")
	var items: Array[TerminalMenuItem] = [
		TerminalMenuItem.make("gioca", ">gioca",
			"Apri l'archiviu dî partiti: 10 slot, carica o cumincia una partita nova.",
			open_section.bind("salvataggi")),
		TerminalMenuItem.make("missioni", ">missioni",
			"Diariu dî missioni: catalogo, statu e avviu di prova.",
			open_section.bind("missioni")),
		TerminalMenuItem.make("impostazioni", ">impostazioni",
			"Audio, video, accessibilità, controlli e cuncertu.",
			open_section.bind("impostazioni")),
		TerminalMenuItem.make("statistiche", ">statistiche",
			"Li nummira dâ partita e dô tuttu.",
			open_section.bind("statistiche")),
		TerminalMenuItem.make("storia", ">storia",
			"Capituli, missioni e marchi dâ storia.",
			open_section.bind("storia")),
		TerminalMenuItem.make("salvataggi", ">salvataggi",
			"Sarba, carica o cancella li salvataggi.",
			open_section.bind("salvataggi")),
		TerminalMenuItem.make("esci", ">esci",
			"Chiudi l'opra e nèsci dô jocu.", _quit_game),
	]
	_home_items = items
	set_menu(items)


func home_item_ids() -> Array[String]:
	var out: Array[String] = []
	for item in _home_items:
		out.append(item.id)
	return out


# --- Riga di sessione ---------------------------------------------------------------

func _session_lines() -> Array[String]:
	var lines: Array[String] = ["OPRA — TERMINALE"]
	var slot := SaveSystem.active_slot
	var slot_name := ""
	var playtime := 0.0
	if slot >= 0:
		for entry: Dictionary in SaveSystem.list_slots():
			if int(entry.get("slot", -1)) == slot:
				slot_name = str(entry.get("slot_name", ""))
				playtime = float(entry.get("playtime_sec", 0.0))
				break
		if slot_name.is_empty():
			slot_name = "Partita %d" % (slot + 1)
		lines.append("sissioni: slot %02d · %s" % [slot + 1, slot_name])
	else:
		lines.append("sissioni: òspiti")
	var mission_text := "nudda"
	var current := StoryManager.current_story_mission()
	if not current.is_empty():
		var data_value: Variant = StoryManager.missions.get(current, {})
		if data_value is Dictionary:
			mission_text = str((data_value as Dictionary).get("title", current))
		else:
			mission_text = current
	lines.append("missioni: " + mission_text)
	lines.append("tempu: " + TerminalStyle.format_playtime(playtime))
	return lines


# --- Entrata in gioco ---------------------------------------------------------------

## Entra in gioco dopo carica/nuova partita. Nei test `suppress_navigation`
## ferma tutto qui (niente SceneTransition) e il segnale game_requested
## dice cosa sarebbe successo.
func enter_game(mode: String, slot: int) -> void:
	game_requested.emit(mode, slot)
	if suppress_navigation:
		print_line("partita pronta (navigazioni suspesa pî test)", &"dim")
		return
	if get_tree().paused:
		get_tree().paused = false
	SceneTransition.go(GamePaths.SCENE_MAIN, true)


func _quit_game() -> void:
	get_tree().quit()


# --- Dossier a destra ---------------------------------------------------------------

func _on_selection_changed(id: String) -> void:
	var item := get_item(id)
	if item == null:
		return
	var lines: Array[String] = []
	if not item.description.is_empty():
		lines.append(item.description)
	if _section_id == SECTION_HOME:
		lines.append("")
		lines.append("CUMANNI")
		lines.append_array(TerminalStyle.controls_lines())
	set_side_panel(item.label, lines)


# --- Console cheat/debug -------------------------------------------------------------

func open_console() -> void:
	if console_open:
		return
	if not console_enabled:
		print_line("console disattivata 'n sta build", &"dim")
		return
	console_open = true
	print_line("console aperta · scrivi «aiuto» pî cumanni.", &"dim")
	open_input(">", "scrivi un cumannu...")
	set_hint("INVIO · ESEGUI   ESC · CHIUDI CONSOLE")


func close_console() -> void:
	if not console_open:
		return
	console_open = false
	close_input()
	set_hint(DEFAULT_HINT)


## Stesso percorso della LineEdit: usato dai test.
func submit_console_command(text: String) -> String:
	var clean := text.strip_edges()
	if clean.is_empty():
		return ""
	print_line("> " + clean, &"prompt")
	var result := console.execute(clean)
	if not result.strip_edges().is_empty():
		for line in result.split("\n"):
			print_line(line, _console_tone(line))
	return result


func _console_tone(line: String) -> StringName:
	if line.begins_with("errore"):
		return &"err"
	for prefix in ["spustatu", "sordi", "sfaso", "armali", "ondata", "uccisi", "ura", "salvatu"]:
		if line.begins_with(prefix):
			return &"ok"
	return &"normal"


func _on_command_submitted(text: String) -> void:
	if console_open:
		submit_console_command(text)


func _on_input_cancel() -> void:
	if console_open:
		close_console()
	else:
		close_input()


# --- Input ----------------------------------------------------------------------------

func _handle_extra_input(event: InputEvent) -> bool:
	if _key_of(event) == KEY_F8:
		if not console_enabled:
			return false
		if console_open:
			close_console()
		else:
			open_console()
		return true
	if _section_id == "impostazioni" and settings_section != null \
			and settings_section.handle_capture(event):
		return true
	return false


func _on_back() -> void:
	if _section_id != SECTION_HOME:
		open_section(SECTION_HOME)
	else:
		back_requested.emit()
