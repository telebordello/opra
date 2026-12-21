extends CanvasLayer

# Menu di pausa traslucido: ESC apre/chiude. Mentre e' aperto il gioco e' fermo,
# la musica di gioco e' in pausa e suona il brano del menu (nodo Music di questa scena).

const TITLE_TEXT := "PAUSE_TITLE"
const RESUME_TEXT := "PAUSE_RESUME"
const MISSIONS_TEXT := "MENU_MISSIONS"
const STATS_TEXT := "MENU_STATS"
const SETTINGS_TEXT := "MENU_SETTINGS"
const MAIN_MENU_TEXT := "PAUSE_MAIN_MENU"

@onready var music: MusicPlayer = $Music

var is_open: bool = false
var main_page: Control
var resume_button: Button
var settings_menu: SettingsMenu
var missions_panel: MissionsPanel
var stats_panel: StatsPanel
var story_screen: Control
var menu_panel: PanelContainer
var objectives_panel: PanelContainer
var save_slots_panel: SaveSlotsPanel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	visible = false
	_build_main_page()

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
	save_slots_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(save_slots_panel)
	save_slots_panel.closed.connect(_on_submenu_closed)
	save_slots_panel.loaded.connect(_on_save_slot_loaded)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if not is_open:
		pause()
	elif is_instance_valid(story_screen):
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
		resume()
	get_viewport().set_input_as_handled()


func pause() -> void:
	StoryManager.save_progress()
	PlayerStats.save()
	is_open = true
	visible = true
	main_page.visible = true
	MissionView.refresh_panel(objectives_panel)
	UIStyle.pop_in(menu_panel, 0.2)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_game_music_paused(true)
	music.start()
	resume_button.grab_focus()


func resume() -> void:
	is_open = false
	music.stop()
	_set_game_music_paused(false)
	settings_menu.visible = false
	missions_panel.visible = false
	stats_panel.visible = false
	if is_instance_valid(save_slots_panel):
		save_slots_panel.visible = false
	if is_instance_valid(story_screen):
		story_screen.queue_free()
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _go_to_main_menu() -> void:
	StoryManager.save_progress()
	PlayerStats.save()
	PlayerStats.stop_run()
	SceneTransition.go(GamePaths.SCENE_START_MENU)


func _open_settings() -> void:
	main_page.visible = false
	settings_menu.open()


func _open_stats() -> void:
	main_page.visible = false
	stats_panel.open()


func _open_missions() -> void:
	main_page.visible = false
	missions_panel.open()


func _open_save_slots() -> void:
	main_page.visible = false
	save_slots_panel.open()


func _open_story_screen() -> void:
	main_page.visible = false
	if is_instance_valid(story_screen):
		return
	story_screen = UIStyle.spawn_story_screen(self)
	story_screen.tree_exited.connect(_on_submenu_closed)


func _on_submenu_closed() -> void:
	main_page.visible = true
	resume_button.grab_focus()


func _on_save_slot_loaded(_slot_id: int) -> void:
	resume()
	SceneTransition.go(GamePaths.SCENE_MAIN, true)


# Ferma/riprende la musica di gioco (i nodi MusicPlayer nel gruppo "music")
func _set_game_music_paused(paused_value: bool) -> void:
	var radio_player: AudioStreamPlayer = GameRadio.player if is_instance_valid(GameRadio) else null
	for node in get_tree().get_nodes_in_group("music"):
		var music := node as AudioStreamPlayer
		if music == radio_player:
			# La radio si ferma col menu solo se era in riproduzione; se l'hai messa tu in pausa resta in pausa
			music.stream_paused = paused_value or GameRadio.state != RadioPlayer.State.PLAYING
		else:
			music.stream_paused = paused_value or RadioPlayer.active  # radio accesa: la musica di gioco resta ferma


func _build_main_page() -> void:
	var vp := get_viewport().get_visible_rect().size
	var m := UIStyle.margin(vp)
	main_page = Control.new()
	main_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(main_page)

	# Velo scuro traslucido: si intravede il gioco dietro
	var dim := MenuStyle.modal_dim(0.74)
	main_page.add_child(dim)

	# Due pannelli: comandi a sinistra, obiettivi correnti a destra.
	# Su schermi stretti il secondo sparisce e il menu rimane centrato.
	var narrow := vp.x < UIStyle.px(1180.0, vp)
	var left0 := UIStyle.px(220.0, vp) if not narrow else m
	var left1 := -(vp.x * 0.48) if not narrow else -m
	var split := CenterContainer.new()
	split.set_anchors_preset(Control.PRESET_FULL_RECT)
	split.offset_left = left0
	split.offset_right = left1
	main_page.add_child(split)

	var panel := MenuStyle.make_slanted_panel(0.85)
	menu_panel = panel
	split.add_child(panel)
	# Margine interno come nel menu principale: il pannello inclinato non ha
	# content margin propri, il contenuto non deve uscire dal taglio.
	var panel_margin := MarginContainer.new()
	panel_margin.add_theme_constant_override("margin_left", UIStyle.fs(34) as int)
	panel_margin.add_theme_constant_override("margin_top", UIStyle.fs(26) as int)
	panel_margin.add_theme_constant_override("margin_right", UIStyle.fs(26) as int)
	panel_margin.add_theme_constant_override("margin_bottom", UIStyle.fs(26) as int)
	panel.add_child(panel_margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UIStyle.fs(11) as int)
	panel_margin.add_child(box)
	box.add_child(UIStyle.make_heading(tr(TITLE_TEXT), 46, NoirTokens.OCRA))
	box.add_child(UIStyle.rule(340.0, 2.0, 0.7))
	resume_button = _add_button(box, tr(RESUME_TEXT), resume)
	MenuStyle.style_button(resume_button, true)
	_add_button(box, tr(MISSIONS_TEXT), _open_missions)
	_add_button(box, "STORIA", _open_story_screen)
	_add_button(box, tr(STATS_TEXT), _open_stats)
	_add_button(box, "SALVATAGGI", _open_save_slots)
	_add_button(box, tr(SETTINGS_TEXT), _open_settings)
	box.add_child(UIStyle.rule(340.0, 1.0, 0.3))
	_add_button(box, tr(MAIN_MENU_TEXT), _go_to_main_menu)

	if not narrow:
		var side := CenterContainer.new()
		side.set_anchors_preset(Control.PRESET_FULL_RECT)
		side.offset_left = vp.x * 0.54
		side.offset_right = -m
		side.offset_top = vp.y * 0.16
		side.offset_bottom = -vp.y * 0.16
		main_page.add_child(side)
		objectives_panel = MissionView.create_panel(vp, 0.55)
		var objectives_style := StyleBoxFlat.new()
		objectives_style.bg_color = Color(NoirTokens.PANEL_CHARCOAL, 0.55)
		objectives_style.border_color = NoirTokens.SIGNAL_AMBER
		objectives_style.set_border_width_all(1)
		objectives_style.set_corner_radius_all(NoirTokens.RADIUS)
		objectives_panel.add_theme_stylebox_override("panel", objectives_style)
		objectives_panel.custom_minimum_size = Vector2(UIStyle.px(420.0, vp), 0.0)
		side.add_child(objectives_panel)
	else:
		objectives_panel = PanelContainer.new()
		objectives_panel.visible = false
		add_child(objectives_panel)

	main_page.set_meta("narrow", narrow)
	MenuStyle.apply_terminal(main_page)


func _add_button(parent: Control, text: String, callback: Callable) -> Button:
	var b := MenuStyle.make_button(text)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b
