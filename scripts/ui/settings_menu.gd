class_name SettingsMenu
extends Control

# Menu impostazioni, usato sia dalla schermata iniziale sia dal menu di pausa.
# Si apre con open(); quando si chiude emette "closed".
# Le voci sono raggruppate per categoria; il cambio di risoluzione o modalita'
# finestra passa da una conferma di 15 s con ripristino automatico.

signal closed

const TITLE_TEXT := "MENU_SETTINGS"
const BACK_TEXT := "BACK"
const DISPLAY_CONFIRM_SECONDS := 15.0

var back_button: Button

# Stato del ciclo display: ultimo valore confermato, snapshot da ripristinare,
# timer di conferma e modale (costruito in _build_ui, nascosto).
var _last_resolution: int = 0
var _last_window_mode: int = 0
var _display_snapshot := {}
var _display_pending := false
var _display_timer: Timer
var _display_dialog: Control
var _display_countdown: Label
var _display_keep_button: Button
var _res_option: OptionButton
var _winmode_option: OptionButton
var _scroll: ScrollContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()
	_apply_layout_metrics()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_apply_layout_metrics):
		vp.size_changed.connect(_apply_layout_metrics)
	if not GameSettings.ui_scale_changed.is_connected(_apply_layout_metrics):
		GameSettings.ui_scale_changed.connect(_apply_layout_metrics)


# Il pannello deve stare nel viewport: a 1280x720 (scala UI 1.5) lo scroll
# fisso da 700 px rendeva il pannello piu' alto dello schermo e ACCESSIBILITA',
# CONTROLLI e INDIETRO finivano fuori. Lo scroll prende l'altezza libera
# (titolo, INDIETRO e margini restano fissi), con un minimo leggibile.
func _apply_layout_metrics() -> void:
	if _scroll == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var max_height := vp.y - UIStyle.px(300.0, vp)
	var min_height := minf(UIStyle.px(260.0, vp), vp.y * 0.3)
	var height := clampf(max_height, min_height, UIStyle.px(700.0, vp))
	_scroll.custom_minimum_size = Vector2(UIStyle.px(900.0, vp), height)


func _process(_delta: float) -> void:
	if not _display_pending:
		return
	_display_countdown.text = "Ripristino automatico tra %d s" % ceili(_display_timer.time_left)


func open() -> void:
	visible = true
	_last_resolution = GameSettings.resolution_index
	_last_window_mode = GameSettings.window_mode
	_sync_display_options()
	UIStyle.pop_in(self, 0.22)
	back_button.grab_focus()


func close() -> void:
	# Chiudere le impostazioni equivale a "Mantieni".
	if _display_pending:
		_resolve_display(true)
	visible = false
	GameSettings.save_settings()
	closed.emit()


func _build_ui() -> void:
	# Velo scuro che blocca i click sul menu sotto
	var dim := ColorRect.new()
	dim.color = Color(NoirTokens.NERO, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(0.9))
	center.add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", UIStyle.fs(14))
	panel.add_child(outer)

	var title := UIStyle.make_heading(TITLE_TEXT, 42, NoirTokens.SODIO)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(title)

	# Le voci sono troppe per stare in un pannello solo: scorrono dentro
	# una ScrollContainer, titolo e indietro restano fermi.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(UIStyle.px(900.0), UIStyle.px(700.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	_scroll = scroll
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", UIStyle.fs(12))
	scroll.add_child(box)

	box.add_child(MenuStyle.section_header("AUDIO"))
	_add_slider(box, "SET_MASTER", 0.0, 1.0, 0.01, GameSettings.master_volume, GameSettings.set_master_volume)
	_add_slider(box, "SET_MUSIC", 0.0, 1.0, 0.01, GameSettings.music_volume, GameSettings.set_music_volume)
	_add_slider(box, "SET_SFX", 0.0, 1.0, 0.01, GameSettings.sfx_volume, GameSettings.set_sfx_volume)

	box.add_child(MenuStyle.section_header("VIDEO"))
	_add_slider(box, "SET_FOV", 60.0, 110.0, 1.0, GameSettings.fov, GameSettings.set_fov, 1.0, "")
	var resolutions: Array = GameSettings.RESOLUTIONS.map(func(v: Vector2i) -> String: return "%dx%d" % [v.x, v.y])
	_res_option = _add_option(box, "SET_RES", resolutions, GameSettings.resolution_index,
		func(index: int) -> void: _on_display_option("res", index))
	_winmode_option = _add_option(box, "SET_WINMODE", [tr("WIN_WINDOWED"), tr("WIN_BORDERLESS"), tr("WIN_FULL")],
		GameSettings.window_mode, func(index: int) -> void: _on_display_option("win", index))
	_add_toggle(box, "SET_SSAO", GameSettings.ssao, GameSettings.set_ssao)
	_add_toggle(box, "SET_RETRO_LOOK", GameSettings.retro_look, GameSettings.set_retro_look)

	box.add_child(MenuStyle.section_header("ACCESSIBILITÀ"))
	_add_toggle(box, "RIDUZIONE SCOSSE CAMERA", GameSettings.reduce_shake, GameSettings.set_reduce_shake)
	_add_toggle(box, "RIDUZIONE FLASH", GameSettings.reduce_flashes, GameSettings.set_reduce_flashes)
	_add_tutorial_button(box)

	box.add_child(MenuStyle.section_header("CONTROLLI"))
	_add_slider(box, "SET_SENS", 0.2, 3.0, 0.05, GameSettings.mouse_sensitivity_scale, GameSettings.set_mouse_sensitivity_scale)
	# Tasti degli ordini squadra (rimappabili: premi il tasto e scegline un altro).
	_add_keybind_section(box)

	back_button = UIStyle.make_button(BACK_TEXT)
	back_button.pressed.connect(close)
	outer.add_child(back_button)
	UIStyle.apply_font(self)
	MenuStyle.apply_terminal(self)
	_build_display_dialog()


# --- Conferma display (risoluzione / modalita' finestra) ---------------------

func _build_display_dialog() -> void:
	_display_timer = Timer.new()
	_display_timer.one_shot = true
	_display_timer.wait_time = DISPLAY_CONFIRM_SECONDS
	_display_timer.timeout.connect(func() -> void: _resolve_display(false))
	add_child(_display_timer)

	# Ultimo figlio: resta sopra tutto il menu, velo compreso.
	_display_dialog = Control.new()
	_display_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_display_dialog.visible = false
	add_child(_display_dialog)

	_display_dialog.add_child(MenuStyle.modal_dim(0.85))

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_display_dialog.add_child(center)

	var panel := MenuStyle.make_slanted_panel(0.97)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", UIStyle.fs(34))
	margin.add_theme_constant_override("margin_top", UIStyle.fs(26))
	margin.add_theme_constant_override("margin_right", UIStyle.fs(34))
	margin.add_theme_constant_override("margin_bottom", UIStyle.fs(26))
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UIStyle.fs(16))
	margin.add_child(box)

	var title := UIStyle.make_heading("NUOVE IMPOSTAZIONI VIDEO", 30, NoirTokens.SODIO)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	_display_countdown = UIStyle.make_label("", 22, NoirTokens.BONE)
	_display_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_display_countdown)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", UIStyle.fs(18))
	box.add_child(buttons)

	_display_keep_button = MenuStyle.make_button("Mantieni", true)
	_display_keep_button.custom_minimum_size = Vector2(UIStyle.px(260.0), UIStyle.px(60.0))
	_display_keep_button.pressed.connect(func() -> void: _resolve_display(true))
	buttons.add_child(_display_keep_button)

	var revert := MenuStyle.make_button("Ripristina")
	revert.custom_minimum_size = Vector2(UIStyle.px(260.0), UIStyle.px(60.0))
	revert.pressed.connect(func() -> void: _resolve_display(false))
	buttons.add_child(revert)


func _sync_display_options() -> void:
	# select() senza far ripartire item_selected: nessun nuovo ciclo.
	if _res_option != null:
		_res_option.set_block_signals(true)
		_res_option.select(GameSettings.resolution_index)
		_res_option.set_block_signals(false)
	if _winmode_option != null:
		_winmode_option.set_block_signals(true)
		_winmode_option.select(GameSettings.window_mode)
		_winmode_option.set_block_signals(false)


func _on_display_option(kind: String, index: int) -> void:
	if not _display_pending:
		_display_snapshot = {"res": _last_resolution, "win": _last_window_mode}
	if kind == "res":
		GameSettings.set_resolution(index)
	elif kind == "win":
		GameSettings.set_window_mode(index)
	_display_pending = true
	_display_dialog.visible = true
	_display_keep_button.grab_focus()
	_display_countdown.text = "Ripristino automatico tra %d s" % int(DISPLAY_CONFIRM_SECONDS)
	_display_timer.start(DISPLAY_CONFIRM_SECONDS)


func _resolve_display(keep: bool) -> void:
	if keep:
		_last_resolution = GameSettings.resolution_index
		_last_window_mode = GameSettings.window_mode
	else:
		# Prima la modalita' (evita un transitorio fullscreen), poi la risoluzione.
		GameSettings.set_window_mode(int(_display_snapshot.get("win", _last_window_mode)))
		GameSettings.set_resolution(int(_display_snapshot.get("res", _last_resolution)))
		_sync_display_options()
		_last_resolution = int(_display_snapshot.get("res", _last_resolution))
		_last_window_mode = int(_display_snapshot.get("win", _last_window_mode))
	_display_timer.stop()
	_display_dialog.visible = false
	_display_pending = false
	_display_snapshot = {}
	if visible:
		back_button.grab_focus()


# --- Controlli: registro centrale, conflitti bloccati ------------------------

var _key_buttons := {}
var _capture_action := ""
var _conflict_label: Label


func _label_of(action: String) -> String:
	return str(InputRegistry.LABELS.get(action, action))


func _add_tutorial_button(parent: Control) -> void:
	var b := UIStyle.make_button("RIAVVIA TUTORIAL")
	b.pressed.connect(func() -> void:
		var t := get_tree().root.get_node_or_null("Tutorial")
		if t != null:
			t.call("restart")
		close())
	parent.add_child(b)


func _add_keybind_section(parent: Control) -> void:
	InputRegistry.ensure_actions()
	var title := Label.new()
	title.text = "CONTROLLI (clicca un comando e premi il nuovo tasto)"
	title.add_theme_font_size_override("font_size", UIStyle.fs(24))
	parent.add_child(title)
	_conflict_label = Label.new()
	_conflict_label.add_theme_font_size_override("font_size", UIStyle.fs(20))
	_conflict_label.add_theme_color_override("font_color", NoirTokens.PERICOLO)
	parent.add_child(_conflict_label)
	var flow := HFlowContainer.new()
	parent.add_child(flow)
	for action: String in InputRegistry.DEFAULTS:
		var b := Button.new()
		b.text = "%s: %s" % [_label_of(action), InputRegistry.binding_label(action)]
		UIStyle.restyle(b, 22)
		b.custom_minimum_size = Vector2(UIStyle.px(300.0), UIStyle.px(50.0))
		b.pressed.connect(_arm_capture.bind(action))
		flow.add_child(b)
		_key_buttons[action] = b
	var reset := UIStyle.make_button("RIPRISTINA PREDEFINITI")
	reset.pressed.connect(func() -> void:
		InputRegistry.reset_defaults()
		_capture_action = ""
		_conflict_label.text = ""
		_refresh_key_buttons())
	flow.add_child(reset)


func _refresh_key_buttons() -> void:
	for a: String in _key_buttons:
		var b := _key_buttons[a] as Button
		b.text = ("PREMI UN TASTO..." if a == _capture_action else "%s: %s" % [_label_of(a), InputRegistry.binding_label(a)])


func _arm_capture(action: String) -> void:
	_capture_action = action
	_conflict_label.text = ""
	get_viewport().gui_release_focus()
	_refresh_key_buttons()


func _input(event: InputEvent) -> void:
	# ESC sul modale display = Mantieni, senza chiudere le Impostazioni.
	if _display_pending and event.is_action_pressed("ui_cancel"):
		_resolve_display(true)
		get_viewport().set_input_as_handled()
		return
	if _capture_action == "":
		return
	var is_key: bool = event is InputEventKey and event.pressed and not event.echo
	var is_mouse: bool = event is InputEventMouseButton and event.pressed
	if not (is_key or is_mouse):
		return
	get_viewport().set_input_as_handled()
	if is_key and (event as InputEventKey).keycode == KEY_ESCAPE:
		_capture_action = ""
		_refresh_key_buttons()
		return
	var conflict := InputRegistry.set_binding(_capture_action, event)
	if conflict != "":
		# Non salva nulla di ambiguo e dice chi usa gia' quel tasto.
		_conflict_label.text = "TASTO GIA' USATO DA: %s" % _label_of(conflict)
		return
	_capture_action = ""
	_conflict_label.text = ""
	_refresh_key_buttons()


func _add_slider(parent: Control, text: String, min_value: float, max_value: float, step_value: float, start_value: float, on_change: Callable, display_scale: float = 100.0, suffix: String = "%") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UIStyle.fs(20))
	parent.add_child(row)

	var label := UIStyle.make_label(tr(text), 24)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.custom_minimum_size = Vector2(UIStyle.px(300.0), 0.0)
	row.add_child(label)

	var slider := HSlider.new()
	UIStyle.style_slider(slider)
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step_value
	slider.value = start_value
	slider.custom_minimum_size = Vector2(UIStyle.px(400.0), UIStyle.px(48.0))
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)

	var value_label := Label.new()
	value_label.text = "%d%s" % [roundi(start_value * display_scale), suffix]
	value_label.custom_minimum_size = Vector2(UIStyle.px(80.0), 0.0)
	value_label.add_theme_font_size_override("font_size", UIStyle.fs(24))
	row.add_child(value_label)

	slider.value_changed.connect(func(new_value: float) -> void:
		value_label.text = "%d%s" % [roundi(new_value * display_scale), suffix]
		on_change.call(new_value)
	)


func _add_option(parent: Control, text: String, items: Array, selected: int, on_select: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UIStyle.fs(20))
	parent.add_child(row)

	var label := UIStyle.make_label(tr(text), 24)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.custom_minimum_size = Vector2(UIStyle.px(300.0), 0.0)
	row.add_child(label)

	var option := OptionButton.new()
	UIStyle.restyle(option, 24)
	for item in items:
		option.add_item(str(item))
	option.selected = selected
	option.custom_minimum_size = Vector2(UIStyle.px(400.0), UIStyle.px(56.0))
	row.add_child(option)
	option.item_selected.connect(on_select)
	return option


func _add_toggle(parent: Control, text: String, start_value: bool, on_toggle: Callable) -> void:
	var check := CheckButton.new()
	UIStyle.restyle(check, 24)
	# Acceso = bordo di spettro, non blocco giallo: il sodio resta un solo
	# accento per volta e una colonna di toggle resta fredda e leggibile.
	var on_box := UIStyle._button_box(Color(NoirTokens.SMOG, 0.9), Color(NoirTokens.SPETTRO, 0.7))
	check.add_theme_stylebox_override("pressed", on_box)
	check.add_theme_color_override("font_pressed_color", NoirTokens.TEXT)
	check.text = tr(text)
	check.button_pressed = start_value
	parent.add_child(check)
	check.toggled.connect(on_toggle)
