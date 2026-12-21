class_name MissionsPanel
extends Control

# Elenco missioni con i prerequisiti di completamento.
# Usato sia dalla schermata iniziale sia dal menu di pausa.

signal closed

const TITLE_TEXT := "MISSIONS_TITLE"
const BACK_TEXT := "BACK"

var story_box: VBoxContainer
var back_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()
	refresh()
	StoryManager.mission_manager.story_mission_notice.connect(_on_story_notice)
	StoryManager.story_progress_changed.connect(_on_story_progress)


func open() -> void:
	refresh()
	visible = true
	UIStyle.pop_in(self, 0.22)
	back_button.grab_focus()


func _on_story_notice(text: String) -> void:
	refresh()


func _on_story_progress() -> void:
	if visible:
		refresh()


func close() -> void:
	visible = false
	closed.emit()


# In gameplay il diario si apre sopra il gioco in pausa: ESC deve chiudere
# questo pannello, non aprire il menu di pausa sottostante.
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func refresh() -> void:
	_refresh_story()


# Diario narrativo: mostra TUTTE le missioni dei capitoli (non solo quelle con
# gameplay_mission_id) e permette di avviarle o segnalarle come completate.
func _refresh_story() -> void:
	if story_box == null:
		return
	for child in story_box.get_children():
		story_box.remove_child(child)
		child.queue_free()

	var header := UIStyle.make_label("DIARIO DI PULIZIA", 26, UIStyle.GOLD)
	story_box.add_child(header)

	# Le scorciatoie che chiudono una missione senza giocarla restano solo nelle
	# build di sviluppo: in un gioco spedito la storia avanza solo con gli eventi.
	var debug_build := OS.is_debug_build()
	if debug_build:
		var advance := MenuStyle.make_button("▸  AVANZA ALLA PROSSIMA MISSIONE")
		advance.pressed.connect(func(): StoryManager.mission_manager.advance_story())
		story_box.add_child(advance)

	var current := StoryManager.mission_manager.current_story_mission()
	for entry: Dictionary in StoryManager.mission_manager.get_story_catalog():
		var id := str(entry.get("id", ""))
		var state := str(entry.get("state", "locked"))
		var marker: String = str({"locked": "·", "available": "▸", "active": "★", "completed": "✓"}.get(state, "·"))
		var title := "%s  %s   [%s]" % [marker, str(entry.get("title", id)), state.to_upper()]
		var label := UIStyle.make_label(title, 21, UIStyle.GOLD if id == current else NoirTokens.BIANCO)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		story_box.add_child(label)

		if state == "locked" or state == "completed":
			continue
		if state == "active" and not debug_build:
			continue
		var button := MenuStyle.make_button("   COMPLETA / AVVIA   " if state == "active" else "   AVVIA   ")
		button.pressed.connect(_on_story_action.bind(id, state))
		story_box.add_child(button)


func _on_story_action(id: String, state: String) -> void:
	if state == "active":
		StoryManager.mission_manager.complete_story_mission(id)
	else:
		StoryManager.mission_manager.start_story_mission(id)
	refresh()


func _build_ui() -> void:
	add_child(MenuStyle.modal_dim(0.7))

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := MenuStyle.make_slanted_panel(0.9)
	center.add_child(panel)

	# Il pannello inclinato non ha content margin propri: margine interno
	# esplicito (come nel menu di pausa) per non far uscire il testo dal taglio.
	var panel_margin := MarginContainer.new()
	panel_margin.add_theme_constant_override("margin_left", UIStyle.fs(34) as int)
	panel_margin.add_theme_constant_override("margin_top", UIStyle.fs(26) as int)
	panel_margin.add_theme_constant_override("margin_right", UIStyle.fs(26) as int)
	panel_margin.add_theme_constant_override("margin_bottom", UIStyle.fs(26) as int)
	panel.add_child(panel_margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel_margin.add_child(box)

	box.add_child(UIStyle.make_label(TITLE_TEXT, 44, UIStyle.GOLD))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(UIStyle.px(780.0), UIStyle.px(360.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	# Un ScrollContainer accoglie UN solo figlio: lista, divisore e diario
	# stanno in una colonna unica, altrimenti si disegnano sovrapposti.
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	scroll.add_child(column)

	story_box = VBoxContainer.new()
	story_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story_box.add_theme_constant_override("separation", 10)
	column.add_child(story_box)

	back_button = MenuStyle.make_button(BACK_TEXT)
	back_button.pressed.connect(close)
	box.add_child(back_button)
	UIStyle.apply_font(self)
