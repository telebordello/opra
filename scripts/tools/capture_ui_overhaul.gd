extends SceneTree

# Banco di cattura dell'overhaul UI (Task 9): apre le schermate menu reali e
# salva un PNG per schermata. Uso (finestra, non headless):
#   godot --path <progetto> -s res://scripts/tools/capture_ui_overhaul.gd -- <cartella> [WxH]
#
# Per i MENU imposta current_scene alla schermata istanziata: il watcher di
# NoirFilmFX legge get_tree().current_scene per applicare il preset CINEMA
# (in run -s la scena corrente non è impostata dal motore e resterebbe il
# preset gameplay). I parametri film effettivi vengono stampati come prova.
#
# Schermate: start menu, Impostazioni, Missioni, Statistiche, Storia,
# Salvataggi (aperti in sequenza dal menu principale), pausa da sola, game
# over, terminale di boot (a metà e completo) e pausa sopra il gameplay reale.

const WAIT_PANEL := 0.5      # apertura pannello (pop-in breve)
const MAX_SECONDS := 180.0  # watchdog: se una await si perde, il processo esce

var _outdir := ""
var _elapsed := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("CAPTURE: nessun argomento (serve la cartella di output)")
		quit(1)
		return
	_outdir = args[0]
	DirAccess.make_dir_recursive_absolute(_outdir)
	# Dopo i primi frame: GameSettings._apply_window() all'avvio ripristina la
	# risoluzione salvata e sovrascriverebbe un override fatto prima.
	await process_frame
	await process_frame
	if args.size() > 1:
		_apply_window_override(str(args[1]))
	var ui_style := load("res://scripts/ui/ui_style.gd")
	print("CAPTURE: finestra=%s scala_ui=%.2f" % [
		str(DisplayServer.window_get_size()), float(ui_style.call("scale_for"))])
	await process_frame

	await _capture_start_menu()
	await _capture_pause()
	await _capture_game_over()
	await _capture_boot_terminal()
	await _capture_pause_over_gameplay()

	print("CAPTURE: finito")
	quit(0)


# Watchdog: le await di _initialize non sono altrimenti interrompibili.
func _process(delta: float) -> bool:
	_elapsed += delta
	if _elapsed > MAX_SECONDS:
		print("CAPTURE: timeout dopo %d s, esco" % int(MAX_SECONDS))
		return true
	return false


func _apply_window_override(spec: String) -> void:
	var parts := spec.split("x")
	if parts.size() != 2:
		print("CAPTURE: risoluzione ignorata (formato atteso WxH): ", spec)
		return
	DisplayServer.window_set_size(Vector2i(int(parts[0]), int(parts[1])))


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _add_as_current(node: Node) -> void:
	root.add_child(node)
	current_scene = node


func _shot(name: String) -> void:
	await process_frame
	var image := root.get_texture().get_image()
	if image == null:
		print("SHOT: ", name, " immagine non disponibile")
		return
	var out := _outdir.path_join("%s.png" % name)
	var err := image.save_png(out)
	print("SHOT: ", out, " ", "ok" if err == OK else "errore %d" % err)


# Prova del preset menu: in -s il preset CINEMA arriva solo se il tool imposta
# current_scene (caveat Task 8b). Valori letti dal controller a runtime.
func _print_film(stage: String) -> void:
	var fx := root.get_node_or_null("NoirFilmFX")
	if fx == null:
		print("FILM %s: NoirFilmFX assente" % stage)
		return
	var vals: Dictionary = fx.call("get_values")
	print("FILM %s: preset=%s vignette=%.2f gate=%.2f chroma=%.2f halation=%.2f vhs_vignette=%.2f dust=%.2f scratch=%.2f scanline=%.2f" % [
		stage, str(fx.call("preset_name")),
		float(vals.get("vignette", -1.0)),
		float(vals.get("gate_amount", -1.0)), float(vals.get("chroma_px", -1.0)),
		float(vals.get("halation", -1.0)), float(vals.get("vhs_vignette", -1.0)),
		float(vals.get("dust_amount", -1.0)), float(vals.get("scratch_amount", -1.0)),
		float(vals.get("scanline_amount", -1.0)),
	])


func _capture_start_menu() -> void:
	var menu = (load("res://scenes/menus/start_menu.tscn") as PackedScene).instantiate()
	_add_as_current(menu)
	# Intro a scatti fino a ~1,2 s; il watcher del film gira ogni 0,5 s.
	await _wait(1.7)
	_print_film("start_menu")
	await _shot("01_start_menu")

	menu.settings_menu.open()
	await _wait(WAIT_PANEL)
	_print_film("settings")
	await _shot("02_settings")
	menu.settings_menu.close()
	await _wait(0.15)

	menu.missions_panel.open()
	await _wait(WAIT_PANEL)
	await _shot("03_missions")
	menu.missions_panel.close()
	await _wait(0.15)

	menu.stats_panel.open()
	await _wait(WAIT_PANEL)
	await _shot("04_stats")
	menu.stats_panel.close()
	await _wait(0.15)

	menu._open_story_screen()
	await _wait(WAIT_PANEL)
	await _shot("05_story")
	if is_instance_valid(menu.story_screen):
		menu.story_screen.close()
	await _wait(0.15)

	menu.save_slots_panel.open()
	await _wait(WAIT_PANEL)
	await _shot("06_save_slots")
	menu.save_slots_panel.close()
	await _wait(0.15)

	root.remove_child(menu)
	menu.queue_free()
	current_scene = null
	await _wait(0.2)


# La pausa è catturata da sola (come da brief): il velo e i pannelli coprono
# quasi tutto, quindi un'eventuale HUD dietro non aggiungerebbe lettura utile;
# l'invarianza dell'HUD è provata a hash nel report del Task 9.
# Nota: pause() salva progressi e statistiche (comportamento reale del menu).
func _capture_pause() -> void:
	var pause_menu = (load("res://scenes/menus/pause_menu.tscn") as PackedScene).instantiate()
	_add_as_current(pause_menu)
	# Prima del pause(): il watcher del film gira nel _process dell'autoload,
	# che si ferma quando l'albero va in pausa.
	await _wait(0.7)
	pause_menu.call("pause")
	await _wait(0.5)
	_print_film("pause_menu")
	await _shot("07_pause_menu")
	pause_menu.call("resume")
	await _wait(0.2)
	root.remove_child(pause_menu)
	pause_menu.queue_free()
	current_scene = null
	await _wait(0.2)


func _capture_game_over() -> void:
	var game_over = (load("res://scenes/menus/game_over.tscn") as PackedScene).instantiate()
	_add_as_current(game_over)
	# Tween di ingresso: titolo 0,36 s, statistiche 0,18 s, pulsante 0,36 s.
	await _wait(1.0)
	_print_film("game_over")
	await _shot("08_game_over")
	root.remove_child(game_over)
	game_over.queue_free()
	current_scene = null
	await _wait(0.2)


func _capture_boot_terminal() -> void:
	var boot = (load("res://scenes/menus/boot_terminal.tscn") as PackedScene).instantiate()
	boot.set("suppress_transition", true)
	_add_as_current(boot)
	# Metà del typing, non la schermata finale.
	await _wait(1.4)
	_print_film("boot_terminal")
	await _shot("09_boot_terminal")
	# Terminale completo: frase obbligatoria e comando finale visibili.
	await _wait(3.8)
	await _shot("10_boot_terminal_completo")
	root.remove_child(boot)
	boot.queue_free()
	current_scene = null
	await _wait(0.2)


# Pausa sopra il gameplay REALE (main.tscn): HUD vero dietro il velo, nessun
# HUD finto. Ultima cattura: lascia l'albero in pausa e non riprende.
# Il tutorial automatico è disattivato (solo overlay), l'HUD resta quello vero.
func _capture_pause_over_gameplay() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		print("CAPTURE: main.tscn non caricabile, pausa sopra gameplay saltata")
		return
	var tutorial := root.get_node_or_null("Tutorial")
	if tutorial != null:
		tutorial.set("skipped", true)
	var main := packed.instantiate()
	_add_as_current(main)
	await _wait(8.0)
	var pause_menu = (load("res://scenes/menus/pause_menu.tscn") as PackedScene).instantiate()
	# Non si tocca current_scene: nel gioco reale la pausa è un CanvasLayer
	# sopra la scena di gameplay (quindi preset film gameplay, non CINEMA).
	root.add_child(pause_menu)
	await _wait(0.2)
	pause_menu.call("pause")
	await _wait(0.6)
	_print_film("pause_over_gameplay")
	await _shot("11_pause_over_gameplay")
