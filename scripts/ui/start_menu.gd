extends CanvasLayer

# Menu principale: nebbia lenta e buia (stile Amnesia, colori del gioco), titolo che
# respira come una candela, menu a sinistra, selettore lingua in alto a destra.
# Tutti i testi arrivano da locale/testi.csv.

const FOG_SHADER := """
shader_type canvas_item;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise(p); p *= 2.02; a *= 0.5; }
	return v;
}
void fragment() {
	vec2 uv = UV * vec2(1.8, 1.0);
	float f = fbm(uv * 2.2 + vec2(TIME * 0.018, TIME * 0.008)) * fbm(uv * 3.1 - vec2(TIME * 0.012, 0.0));
	vec3 col = mix(vec3(0.07, 0.07, 0.07), vec3(0.20, 0.10, 0.10), f * 1.2);
	float v = smoothstep(1.0, 0.2, distance(UV, vec2(0.3, 0.5)));
	col *= mix(0.25, 1.0, v);
	COLOR = vec4(col, 1.0);
}
"""

var settings_menu: SettingsMenu
var missions_panel: MissionsPanel
var stats_panel: StatsPanel
var story_screen: Control
var title_label: Label
var edition_label: Label
var play_button: Button
var buttons: Array[Button] = []
var lang_buttons := {}
var hint_label: Label
var flicker_t := 0.0
var intro_done := false
var _title_taps := 0
var _last_title_tap_msec := 0
var _starting_game: bool = false
var delete_save_dialog: ConfirmationDialog
var save_slots_panel: SaveSlotsPanel
var menu_column: VBoxContainer
var dossier: PanelContainer


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bg := get_node_or_null("Background") as ColorRect
	if bg != null:
		var mat := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = FOG_SHADER
		mat.shader = sh
		bg.material = mat
	_build_menu()
	get_viewport().size_changed.connect(_resize_main_menu)
	_resize_main_menu()
	_build_language_selector()

	settings_menu = (load(GamePaths.SCENE_SETTINGS) as PackedScene).instantiate() as SettingsMenu
	add_child(settings_menu)
	settings_menu.closed.connect(_on_submenu_closed)
	missions_panel = (load(GamePaths.SCENE_MISSIONS) as PackedScene).instantiate() as MissionsPanel
	add_child(missions_panel)
	missions_panel.closed.connect(_on_submenu_closed)
	stats_panel = StatsPanel.new()
	add_child(stats_panel)
	stats_panel.closed.connect(_on_submenu_closed)
	save_slots_panel = SaveSlotsPanel.new()
	add_child(save_slots_panel)
	save_slots_panel.closed.connect(_on_submenu_closed)
	save_slots_panel.loaded.connect(_on_save_slot_loaded)
	save_slots_panel.new_game_requested.connect(_on_new_game_requested)

	play_button.pressed.connect(_on_play_button_pressed)
	buttons[1].pressed.connect(missions_panel.open)
	buttons[2].pressed.connect(settings_menu.open)
	buttons[3].pressed.connect(stats_panel.open)
	buttons[4].pressed.connect(_open_story_screen)
	buttons[5].pressed.connect(save_slots_panel.open)
	buttons[6].pressed.connect(_confirm_delete_save)
	buttons[7].pressed.connect(_on_quit_button_pressed)
	_build_delete_save_dialog()
	play_button.grab_focus()
	# Dopo il primo layout: cosi' i pivot dei pulsanti usano la loro dimensione reale.
	_intro_animation.call_deferred()


func _build_menu() -> void:
	var vp := get_viewport().get_visible_rect().size
	var m := UIStyle.margin(vp)

	# Colonna sinistra: il titolo e la lista dei comandi occupano poco piu' di un terzo.
	menu_column = VBoxContainer.new()
	menu_column.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	menu_column.grow_vertical = Control.GROW_DIRECTION_BOTH
	menu_column.offset_left = maxf(m, vp.x * 0.062)
	menu_column.offset_right = -(vp.x * 0.52)
	menu_column.offset_top = m
	menu_column.offset_bottom = -m
	menu_column.add_theme_constant_override("separation", UIStyle.fs(4) as int)
	add_child(menu_column)

	# Il titolo e' il nome del progetto (Progetto > Impostazioni progetto > Applicazione)
	title_label = UIStyle.make_heading(str(ProjectSettings.get_setting("application/config/name")), 94, GameStyle.BIANCO)
	title_label.mouse_filter = Control.MOUSE_FILTER_STOP
	title_label.gui_input.connect(_on_title_input)
	title_label.add_theme_color_override("font_outline_color", Color(GameStyle.NERO, 0.9))
	title_label.add_theme_constant_override("outline_size", UIStyle.fs(8) as int)
	menu_column.add_child(title_label)

	# Firma dell'edizione: scritta a mano, incuneata sotto il titolo.
	edition_label = UIStyle.make_label("Mon Amour Edition", 50, GameStyle.BIANCO, &"edition")
	edition_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	edition_label.rotation_degrees = -2.0
	edition_label.add_theme_color_override("font_outline_color", GameStyle.NERO)
	edition_label.add_theme_constant_override("outline_size", 2)
	edition_label.add_theme_constant_override("shadow_outline_size", 0)
	edition_label.position = Vector2(UIStyle.px(8.0, vp), -UIStyle.px(16.0, vp))
	title_label.add_child(edition_label)

	menu_column.add_child(UIStyle.rule(360.0, 3.0, 0.85))
	var gap := Control.new()
	gap.custom_minimum_size.y = UIStyle.px(16.0, vp)
	menu_column.add_child(gap)

	var keys := ["MENU_PLAY", "MENU_MISSIONS", "MENU_SETTINGS", "MENU_STATS", "MENU_STORY", "MENU_SAVES", "MENU_DELETE_SAVE", "MENU_QUIT"]
	for i in keys.size():
		var key: String = keys[i]
		var b := UIStyle.make_button("%02d   %s" % [i + 1, tr(key)])
		b.focus_mode = Control.FOCUS_ALL
		if i == 0:
			UIStyle.restyle_primary(b, 30)
			b.custom_minimum_size = Vector2(UIStyle.px(560.0, vp), UIStyle.px(74.0, vp))
		else:
			UIStyle.restyle_ghost(b, 25)
			b.custom_minimum_size = Vector2(UIStyle.px(560.0, vp), UIStyle.px(58.0, vp))
		if i == 1 or i == 6:
			var spacer := Control.new()
			spacer.custom_minimum_size.y = UIStyle.px(12.0, vp)
			menu_column.add_child(spacer)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		menu_column.add_child(b)
		buttons.append(b)
	play_button = buttons[0]

	_build_dossier(vp)

	hint_label = UIStyle.make_label(tr("MENU_HINT"), 19, Color(GameStyle.BONE, 0.72), &"mono")
	hint_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint_label.offset_left = -vp.x * 0.46
	hint_label.offset_right = vp.x * 0.46
	hint_label.offset_top = -m * 1.5
	hint_label.offset_bottom = -m * 0.4
	add_child(hint_label)


# Pannello destro: riempie lo spazio che prima restava vuoto e riusa testi gia' tradotti.
func _build_dossier(vp: Vector2) -> void:
	dossier = PanelContainer.new()
	dossier.add_theme_stylebox_override("panel", UIStyle.panel_style(0.62))
	dossier.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dossier.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	dossier.offset_left = vp.x * 0.55
	dossier.offset_right = -UIStyle.margin(vp)
	dossier.offset_top = vp.y * 0.18
	dossier.offset_bottom = -vp.y * 0.18
	dossier.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(dossier)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UIStyle.fs(12) as int)
	dossier.add_child(box)
	box.add_child(UIStyle.make_heading("DOSSIER", 26, Color(GameStyle.OCRA, 0.85)))
	box.add_child(UIStyle.rule(260.0, 2.0, 0.6))
	box.add_child(UIStyle.make_label(tr("MISSION_CLEAN_TITLE"), 32, GameStyle.BIANCO, &"chronicle"))
	var desc := UIStyle.make_label("MISSION_CLEAN_DESC", 20, Color(GameStyle.BONE, 0.78), &"body")
	desc.text = tr(desc.text)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(desc)
	box.add_child(UIStyle.rule(260.0, 1.0, 0.35))
	var controls := UIStyle.make_label("WASD / MOUSE — E BIRRA — M MAPPA — T TORCIA — SU/GIÙ TELEFONO", 15, Color(GameStyle.OCRA, 0.65), &"mono")
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(controls)


func _resize_main_menu() -> void:
	if not is_instance_valid(menu_column):
		return
	var vp := get_viewport().get_visible_rect().size
	var m := UIStyle.margin(vp)
	menu_column.offset_left = maxf(m, vp.x * 0.062)
	menu_column.offset_right = -(vp.x * 0.52)
	menu_column.offset_top = m
	menu_column.offset_bottom = -m
	for button: Button in buttons:
		button.custom_minimum_size.x = UIStyle.px(560.0, vp)
	if is_instance_valid(hint_label):
		hint_label.offset_left = -vp.x * 0.46
		hint_label.offset_right = vp.x * 0.46
	if is_instance_valid(dossier):
		# Su schermi stretti il dossier sparisce e la colonna menu prende tutto lo spazio.
		var narrow := vp.x < UIStyle.px(1180.0, vp)
		dossier.visible = not narrow
		menu_column.offset_right = -(vp.x * 0.08) if narrow else -(vp.x * 0.52)
	if is_instance_valid(edition_label):
		edition_label.position.x = UIStyle.px(8.0, vp)


# Selettore bilingue: Indaliano / Sancatallisi (la scelta viene salvata)
func _build_language_selector() -> void:
	var vp := get_viewport().get_visible_rect().size
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.offset_right = -UIStyle.margin(vp)
	row.offset_top = UIStyle.px(28.0, vp)
	row.add_theme_constant_override("separation", UIStyle.fs(8) as int)
	add_child(row)
	var caption := UIStyle.make_label(tr("MENU_LANGUAGE"), 19, Color(GameStyle.BONE, 0.72))
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption)
	for pair in [["it", "LANG_IT"], ["scn", "LANG_SCN"]]:
		var b := UIStyle.make_button(tr(pair[1]))
		b.custom_minimum_size = Vector2(UIStyle.px(150.0, vp), UIStyle.px(46.0, vp))
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", UIStyle.fs(20))
		b.set_pressed_no_signal(GameSettings.language == pair[0])
		b.pressed.connect(_on_language_picked.bind(pair[0]))
		row.add_child(b)
		lang_buttons[pair[0]] = b


func _on_language_picked(code: String) -> void:
	for c in lang_buttons:
		(lang_buttons[c] as Button).set_pressed_no_signal(c == code)
	if GameSettings.language == code:
		return
	GameSettings.set_language(code)
	get_tree().reload_current_scene()  # ricostruisce il menu con i nuovi testi


# Ingresso a scatti morbidi: nessun elemento compare dissolvendosi.
func _intro_animation() -> void:
	title_label.pivot_offset = title_label.size * 0.5
	title_label.scale = Vector2.ONE * 0.88
	var tw := create_tween()
	tw.tween_interval(0.12)
	tw.tween_property(title_label, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): intro_done = true)
	var i := 0
	for b in buttons:
		_reveal_menu_control(b, 0.35 + i * 0.09)
		i += 1
	hint_label.visible = false
	_reveal_menu_control(hint_label, 1.15)


func _reveal_menu_control(control: Control, delay: float) -> void:
	control.visible = false
	control.pivot_offset = control.size * 0.5
	control.scale = Vector2.ONE * 0.92
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func():
		if is_instance_valid(control):
			control.visible = true
			if control == play_button:
				play_button.grab_focus()
	)
	tw.tween_property(control, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if not intro_done:
		return
	flicker_t += delta * 6.0
	var candle := 0.975 + sin(flicker_t) * 0.012 + sin(flicker_t * 2.7) * 0.008 + randf_range(-0.004, 0.004)
	title_label.modulate = Color(GameStyle.BIANCO.r * candle, GameStyle.BIANCO.g * candle, GameStyle.BIANCO.b * candle, 1.0)


# Sette tocchi rapidi sul titolo rivelano un frammento della citta' nascosta.
func _on_title_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	var tap := event as InputEventMouseButton
	if tap.button_index != MOUSE_BUTTON_LEFT or not tap.pressed:
		return
	var now := Time.get_ticks_msec()
	_title_taps = _title_taps + 1 if now - _last_title_tap_msec < 720 else 1
	_last_title_tap_msec = now
	if _title_taps >= 7:
		_title_taps = 0
		hint_label.text = "Qualcuno ha lasciato la luce accesa."
		hint_label.visible = true
		UIStyle.pop_in(hint_label)


# ESC chiude il sottomenu aperto (impostazioni, missioni o statistiche)
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if is_instance_valid(story_screen):
		story_screen.queue_free()
	elif settings_menu.visible:
		settings_menu.close()
	elif missions_panel.visible:
		missions_panel.close()
	elif stats_panel.visible:
		stats_panel.close()
	elif is_instance_valid(save_slots_panel) and save_slots_panel.visible:
		save_slots_panel.close()
	else:
		return
	get_viewport().set_input_as_handled()


func _on_submenu_closed() -> void:
	play_button.grab_focus()


func _on_save_slot_loaded(_slot_id: int) -> void:
	_starting_game = true
	play_button.disabled = true
	SceneTransition.go(GamePaths.SCENE_MAIN, true)


func _open_story_screen() -> void:
	if is_instance_valid(story_screen):
		return
	story_screen = (load("res://scenes/story/story_screen.tscn") as PackedScene).instantiate()
	add_child(story_screen)
	story_screen.tree_exited.connect(_on_submenu_closed)


func _build_delete_save_dialog() -> void:
	delete_save_dialog = ConfirmationDialog.new()
	delete_save_dialog.title = "Eliminare il salvataggio?"
	delete_save_dialog.dialog_text = "Verranno cancellati progressi della storia, missioni e statistiche totali. L'operazione non può essere annullata."
	delete_save_dialog.ok_button_text = "Elimina"
	delete_save_dialog.cancel_button_text = "Annulla"
	delete_save_dialog.confirmed.connect(_delete_save_data)
	add_child(delete_save_dialog)


func _confirm_delete_save() -> void:
	delete_save_dialog.popup_centered()


func _delete_save_data() -> void:
	var deleted: bool = StoryManager.delete_all_progress()
	if deleted:
		hint_label.text = "Salvataggio eliminato."
	else:
		hint_label.text = "Errore durante l'eliminazione del salvataggio."
	play_button.disabled = false
	_starting_game = false


func _on_play_button_pressed() -> void:
	if _starting_game:
		return
	# Ogni pressione di GIOCA richiede esplicitamente quale slot usare.
	save_slots_panel.open()
	hint_label.text = "Scegli un salvataggio oppure crea una nuova partita."


func _on_new_game_requested() -> void:
	if _starting_game:
		return
	_starting_game = true
	play_button.disabled = true
	StoryManager.start_new_game()
	var slot_id: int = StoryManager.create_save_slot("Partita nuova")
	if slot_id < 0:
		hint_label.text = "Impossibile creare il salvataggio."
		_starting_game = false
		play_button.disabled = false
		return
	SceneTransition.go(GamePaths.SCENE_MAIN, true)


func _on_quit_button_pressed() -> void:
	get_tree().quit()
