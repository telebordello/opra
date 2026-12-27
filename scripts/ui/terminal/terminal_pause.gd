class_name TerminalPause
extends TerminalMenu

## Pausa in gioco (Fase 7): stessa pelle del terminale, aperta con ESC.
## Porta pause_menu.gd del sorgente senza MenuStyle né musica di menu:
## ferma l'albero, mostra il cursore, salva progressi e statistiche, e
## riprende o turna al terminale. I sottomenu sono le sezioni del menu.

var is_open := false


func _ready() -> void:
	in_game = true
	super._ready()
	layer = 20
	visible = false


func _build_home() -> void:
	clear_output()
	set_header(["PAUSA", "lu jocu è firmatu", "scegli chi fari"])
	print_line("ESC · cuntinua · SU-GIU scegli · INVIO accetta", &"dim")
	var items: Array[TerminalMenuItem] = [
		TerminalMenuItem.make("cuntinua", ">cuntinua", "Turna ô jocu.", close_pause),
		TerminalMenuItem.make("missioni", ">missioni", "Diariu dî missioni.", open_section.bind("missioni")),
		TerminalMenuItem.make("statistiche", ">statistiche", "Li nummira dâ partita.", open_section.bind("statistiche")),
		TerminalMenuItem.make("impostazioni", ">impostazioni", "Audio, video, accessibilità, controlli, cuncertu.", open_section.bind("impostazioni")),
		TerminalMenuItem.make("salvataggi", ">salvataggi", "Sarba o carica la partita.", open_section.bind("salvataggi")),
		TerminalMenuItem.make("turna", ">turna ô terminali", "Nèsci dâ partita e turna ô menu.", go_to_menu),
	]
	_home_items = items
	set_menu(items)
	set_hint("ESC · CUNTINUA   SU-GIU · SCEGLI   INVIO · ACCETTA")


## Apre la pausa (ESC in gioco). Ferma l'albero e libera il mouse.
func open_pause() -> void:
	if is_open:
		return
	is_open = true
	visible = true
	StoryManager.save_progress()
	PlayerStats.save()
	open_section(SECTION_HOME)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Chiude la pausa e riprende il gioco.
func close_pause() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Alias storico del sorgente.
func resume() -> void:
	close_pause()


func pause() -> void:
	open_pause()


func go_to_menu() -> void:
	StoryManager.save_progress()
	PlayerStats.save()
	PlayerStats.stop_run()
	get_tree().paused = false
	SceneTransition.go(GamePaths.SCENE_TERMINAL_MENU, true)


# ESC apre la pausa solo se l'albero non è già fermo (tutorial, game over,
# mappa aperta): gli altri consumatori di ESC restano padroni del loro evento.
func _unhandled_input(event: InputEvent) -> void:
	if is_open or get_tree().paused:
		return
	if _key_of(event) != KEY_ESCAPE:
		return
	if _world_ui_busy():
		return
	open_pause()
	get_viewport().set_input_as_handled()


func _world_ui_busy() -> bool:
	var player_node := get_tree().get_first_node_in_group("player")
	if player_node == null:
		return false
	var overlay: Variant = player_node.get("map_overlay")
	if overlay is Node and is_instance_valid(overlay) and bool((overlay as Node).get("is_open")):
		return true
	return false


func _on_back() -> void:
	if current_section_id() != SECTION_HOME:
		open_section(SECTION_HOME)
	else:
		close_pause()
