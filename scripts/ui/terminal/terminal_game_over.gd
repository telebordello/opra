class_name TerminalGameOver
extends TerminalMenu

## Game over (Fase 7): stessa pelle del terminale. Riepilogo della corsa
## (PlayerStats), riprova (ricarica l'ultimo slot valido) o torna al
## terminale. Porta game_over.gd del sorgente senza MenuStyle.

var is_open := false


func _ready() -> void:
	in_game = true
	super._ready()
	layer = 30
	visible = false


func _build_home() -> void:
	clear_output()
	set_header(["SI' A TERRA", "a partita finiu", "tempu e nummira dâ cursa:"])
	for row: Array in PlayerStats.rows():
		if str(row[0]) in ["Tempu", "Uccisioni", "Precisioni", "Birri vivuti", "Sfaso massimu"]:
			print_line("%s:  %s" % [TerminalStyle.stat_label(str(row[0])), str(row[1])], &"dim")
	var items: Array[TerminalMenuItem] = [
		TerminalMenuItem.make("riprova", ">riprova",
			"Ricarica l'ultimu salvataggio validu e arricumincia.", retry),
		TerminalMenuItem.make("turna", ">turna ô terminali",
			"Lassa la partita e turna ô menu.", go_to_terminal),
	]
	_home_items = items
	set_menu(items)
	set_hint("SU-GIU · SCEGLI   INVIO · ACCETTA")


## Mostra il game over (chiamato dal main quando la vita arriva a zero).
func trigger() -> void:
	if is_open:
		return
	is_open = true
	visible = true
	open_section(SECTION_HOME)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Chiude la schermata senza cambiare scena.
func close_screen() -> void:
	is_open = false
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func retry() -> void:
	if not is_open:
		return
	get_tree().paused = false
	if StoryManager.restart_from_save():
		SceneTransition.go(GamePaths.SCENE_MAIN, true)
		return
	# Nessun salvataggio: il giocatore è già risorto sotto, si torna al gioco.
	close_screen()


func go_to_terminal() -> void:
	get_tree().paused = false
	SceneTransition.go(GamePaths.SCENE_TERMINAL_MENU, true)


func _on_back() -> void:
	go_to_terminal()
