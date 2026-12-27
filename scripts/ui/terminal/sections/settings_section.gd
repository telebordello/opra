class_name TerminalSettingsSection
extends TerminalSection

## Sezione IMPOSTAZIONI (Fase 7): porta la logica di settings_menu.gd del
## sorgente dentro il terminale, senza UIStyle/MenuStyle e senza localizzazione.
##
## Gruppi: AUDIO (6 bus), VIDEO (FOV, risoluzione, modalità finestra con
## conferma di 15 s e ripristino), ACCESSIBILITÀ (riduzione scosse/flash,
## riavvio tutorial), CONTROLLI (sensibilità mouse, cattura tasti,
## ripristino predefiniti), CUNCERTU (testo, velocità note, calibrazione,
## regia). Tutto passa da GameSettings, con salvataggio immediato.
##
## Interazione: </-> cambia il valore della voce selezionata, INVIO accetta o
## commuta, ESC annulla la cattura tasto o turna indietro.

const DISPLAY_CONFIRM_SECONDS := 15.0
const WINDOW_MODE_LABELS: Array[String] = ["FINESTRA", "SENZA BORDI", "SCHERMU INTERU"]

var capture_action := ""
var display_pending := false
var display_snapshot: Dictionary = {}
var display_timer: Timer


func id() -> String:
	return "impostazioni"


func build() -> void:
	host.clear_output()
	host.set_header(["IMPOSTAZIONI", "audio · video · accessibilità · controlli"])
	host.set_side_panel("IMPOSTAZIONI", [
		"< > cambia lu valori.",
		"INVIO accetta o commuta.",
		"ESC arretu (o annulla cattura).",
	])
	var items: Array[TerminalMenuItem] = []

	items.append(_header("AUDIO"))
	_volume_row(items, "audio_master", "AUDIO GENERALE", "master")
	_volume_row(items, "audio_music", "MUSICA", "music")
	_volume_row(items, "audio_sfx", "EFFETTI", "sfx")
	_volume_row(items, "audio_ambience", "AMBIENTE", "ambience")
	_volume_row(items, "audio_dialogue", "DIALOGHI", "dialogue")
	_volume_row(items, "audio_ui", "INTERFACCIA", "ui")

	items.append(_header("VIDEO"))
	items.append(_adjust_row("video_fov", "CAMPO VISIVU (FOV)", str(roundi(GameSettings.fov)),
		_fov_step, "Da 60 a 110."))
	items.append(_adjust_row("video_resolution", "RISOLUZIONE",
		"%dx%d" % [GameSettings.RESOLUTIONS[GameSettings.resolution_index].x,
			GameSettings.RESOLUTIONS[GameSettings.resolution_index].y],
		_resolution_step, "Conferma di 15 secondi, poi arritornu."))
	items.append(_adjust_row("video_window", "MODU FINESTRA",
		str(WINDOW_MODE_LABELS[clampi(GameSettings.window_mode, 0, 2)]),
		_window_step, "Conferma di 15 secondi, poi arritornu."))

	items.append(_header("ACCESSIBILITÀ"))
	_toggle_row(items, "access_reduce_shake", "RIDUZIONI SCOSSI CAMERA", "access_reduce_shake", GameSettings.reduce_shake)
	_toggle_row(items, "access_reduce_flashes", "RIDUZIONI FLASH", "access_reduce_flashes", GameSettings.reduce_flashes)
	items.append(plain(TerminalMenuItem.make("access_tutorial", ">arricumincia lu tutoriali",
		"Arricumincia lu tutoriali, si c'è.", _restart_tutorial)))

	items.append(_header("CONTROLLI"))
	items.append(_adjust_row("controls_sensitivity", "SENSIBILITÀ MOUSE",
		"%d%%" % roundi(GameSettings.mouse_sensitivity_scale * 100.0),
		_sensitivity_step, "Da 20% a 300%."))
	InputRegistry.ensure_actions()
	for action: String in InputRegistry.DEFAULTS:
		items.append(_keybind_row(action))
	items.append(TerminalMenuItem.make("controls_reset", ">ripristina li predefiniti",
		"Riporta tutti li tasti a chî valori d'urìgini.", _reset_keybinds))

	# Gruppo CUNCERTU rimosso: nel progetto target GameSettings non ha
	# concert_* (testo canzoni, calibrazione, regia) — vedi ANALISI file.

	if display_pending:
		host.print_line("ATTENZIONI: novi impostazioni video · arritornu automaticu tra %d s" % int(DISPLAY_CONFIRM_SECONDS), &"amber")
		items.append(plain(TerminalMenuItem.make("display_keep", ">mantieni",
			"Tieni sta risoluzione e stu modu.", resolve_display.bind(true))))
		items.append(plain(TerminalMenuItem.make("display_revert", ">arritorna",
			"Turna a comu era prima.", resolve_display.bind(false))))

	items.append(plain(TerminalMenuItem.make("arretu", ">arretu", "Turna ô menu.", back)))
	host.set_menu(items)


# --- Righe -----------------------------------------------------------------------

func _header(text: String) -> TerminalMenuItem:
	return TerminalMenuItem.make("hdr_" + text.to_lower().replace(" ", "_"), "[ %s ]" % text).as_header()


func _adjust_row(id_value: String, label_text: String, value_text: String,
		adjust_cb: Callable, description: String = "") -> TerminalMenuItem:
	var text := "%s %s" % [TerminalStyle.dotted(label_text), value_text]
	var item := TerminalMenuItem.make(id_value, text, description)
	item.numbered = false
	item.adjust = adjust_cb
	item.callback = adjust_cb.bind(1)
	item.kind = &"adjust"
	return item


func _toggle_row(items: Array[TerminalMenuItem], id_value: String, label_text: String,
		key: String, value: bool) -> void:
	var mark := "[X]" if value else "[ ]"
	var item := TerminalMenuItem.make(id_value, "%s %s" % [mark, label_text],
		"INVIO commuta · statu: %s" % ("ACCESU" if value else "SPENTU"), toggle_value.bind(key))
	item.numbered = false
	items.append(item)


func _volume_row(items: Array[TerminalMenuItem], id_value: String, label_text: String, key: String) -> void:
	var value := _volume_get(key)
	var item := TerminalMenuItem.make(id_value,
		"%s %3d%%" % [TerminalStyle.dotted(label_text), roundi(value * 100.0)],
		"< > abbassa o arta lu volumu.")
	item.numbered = false
	item.adjust = _volume_adjust.bind(key)
	item.callback = _volume_bump.bind(key)
	item.kind = &"adjust"
	items.append(item)


func _keybind_row(action: String) -> TerminalMenuItem:
	var label_text := str(InputRegistry.LABELS.get(action, action))
	var binding := "PREMI UN TASTU..." if action == capture_action else _binding_text(action)
	var item := TerminalMenuItem.make("key_" + action, "%s: %s" % [label_text, binding],
		"INVIO: pigghia un novu tasto · ESC annulla.", arm_capture.bind(action))
	item.numbered = false
	return item


# In headless DisplayServer non sa tradurre i tasti fisici: etichetta neutra
# (stesso binding, solo non mostrabile).
func _binding_text(action: String) -> String:
	if DisplayServer.get_name() == "headless":
		return "-"
	return InputRegistry.binding_label(action)


# --- AUDIO -------------------------------------------------------------------------

func _volume_get(key: String) -> float:
	match key:
		"master": return GameSettings.master_volume
		"music": return GameSettings.music_volume
		"sfx": return GameSettings.sfx_volume
		"ambience": return GameSettings.ambience_volume
		"dialogue": return GameSettings.dialogue_volume
		"ui": return GameSettings.ui_volume
	return 0.0


func _volume_set(key: String, value: float) -> void:
	match key:
		"master": GameSettings.set_master_volume(value)
		"music": GameSettings.set_music_volume(value)
		"sfx": GameSettings.set_sfx_volume(value)
		"ambience": GameSettings.set_ambience_volume(value)
		"dialogue": GameSettings.set_dialogue_volume(value)
		"ui": GameSettings.set_ui_volume(value)


func _volume_adjust(direction: int, key: String) -> void:
	var value := clampf(_volume_get(key) + float(direction) * 0.05, 0.0, 1.0)
	_volume_set(key, value)
	GameSettings.save_settings()
	build()


func _volume_bump(key: String) -> void:
	_volume_adjust(1, key)


## API per i test: imposta un volume come farebbe lo slider.
func set_volume_value(key: String, value: float) -> void:
	_volume_set(key, clampf(value, 0.0, 1.0))
	GameSettings.save_settings()
	build()


# --- Toggle e valori --------------------------------------------------------------

func toggle_value(key: String) -> void:
	match key:
		"access_reduce_shake": GameSettings.set_reduce_shake(not GameSettings.reduce_shake)
		"access_reduce_flashes": GameSettings.set_reduce_flashes(not GameSettings.reduce_flashes)
	GameSettings.save_settings()
	build()


func _fov_step(direction: int) -> void:
	GameSettings.set_fov(clampf(GameSettings.fov + float(direction), 60.0, 110.0))
	GameSettings.save_settings()
	build()


func _sensitivity_step(direction: int) -> void:
	GameSettings.set_mouse_sensitivity_scale(
		clampf(GameSettings.mouse_sensitivity_scale + float(direction) * 0.05, 0.2, 3.0))
	GameSettings.save_settings()
	build()


# --- VIDEO: conferma 15 s con ripristino ------------------------------------------

func _resolution_step(direction: int) -> void:
	if display_pending:
		return
	display_snapshot = {"res": GameSettings.resolution_index, "win": GameSettings.window_mode}
	var next := wrapi(GameSettings.resolution_index + direction, 0, GameSettings.RESOLUTIONS.size())
	GameSettings.set_resolution(next)
	_begin_display_confirm()


func _window_step(direction: int) -> void:
	if display_pending:
		return
	display_snapshot = {"res": GameSettings.resolution_index, "win": GameSettings.window_mode}
	var next := wrapi(GameSettings.window_mode + direction, 0, WINDOW_MODE_LABELS.size())
	GameSettings.set_window_mode(next)
	_begin_display_confirm()


func _begin_display_confirm() -> void:
	display_pending = true
	if display_timer == null:
		display_timer = Timer.new()
		display_timer.one_shot = true
		display_timer.timeout.connect(_on_display_timeout)
		host.add_child(display_timer)
	display_timer.start(DISPLAY_CONFIRM_SECONDS)
	build()


func _on_display_timeout() -> void:
	resolve_display(false)


func resolve_display(keep: bool) -> void:
	if not display_pending:
		return
	display_pending = false
	if display_timer != null:
		display_timer.stop()
	if not keep:
		GameSettings.set_window_mode(int(display_snapshot.get("win", GameSettings.window_mode)))
		GameSettings.set_resolution(int(display_snapshot.get("res", GameSettings.resolution_index)))
	GameSettings.save_settings()
	display_snapshot = {}
	if host.current_section_id() == "impostazioni":
		build()


# --- Tutorial ----------------------------------------------------------------------

func _restart_tutorial() -> void:
	var tutorial: Node = host.get_tree().root.find_child("Tutorial", true, false)
	if tutorial != null and tutorial.has_method("restart"):
		tutorial.restart()
		host.print_line("tutoriali arricuminciatu", &"ok")
	else:
		host.print_line("nuddu tutoriali attivu", &"dim")


# --- CONTROLLI: cattura tasto --------------------------------------------------------

func arm_capture(action: String) -> void:
	capture_action = action
	host.set_status("PREMI UN TASTU PE «%s» · ESC ANNULLA" % str(InputRegistry.LABELS.get(action, action)))
	build()


func cancel_capture() -> void:
	capture_action = ""
	host.set_status("")
	build()


func is_capturing() -> bool:
	return capture_action != ""


## Riceve gli eventi mentre la cattura è armata. true = evento consumato.
func handle_capture(event: InputEvent) -> bool:
	if capture_action == "":
		return false
	var is_key: bool = event is InputEventKey and event.pressed and not (event as InputEventKey).echo
	var is_mouse: bool = event is InputEventMouseButton and event.pressed
	if not (is_key or is_mouse):
		return false
	if is_key and (event as InputEventKey).keycode == KEY_ESCAPE:
		cancel_capture()
		return true
	var conflict := InputRegistry.set_binding(capture_action, event)
	if conflict != "":
		host.set_status("TASTU GIÀ USATU DA: %s" % str(InputRegistry.LABELS.get(conflict, conflict)))
	else:
		host.set_status("")
	capture_action = ""
	build()
	return true


func _reset_keybinds() -> void:
	InputRegistry.reset_defaults()
	capture_action = ""
	host.set_status("tasti ripristinati")
	build()
