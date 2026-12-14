class_name MissionsPanel
extends Control

# Elenco missioni con i prerequisiti di completamento.
# Usato sia dalla schermata iniziale sia dal menu di pausa.

signal closed

const TITLE_TEXT := "MISSIONS_TITLE"
const BACK_TEXT := "BACK"

var list_box: VBoxContainer
var story_box: VBoxContainer
var back_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()
	refresh()
	MissionManager.mission_updated.connect(_on_mission_updated)
	MissionManager.story_mission_notice.connect(_on_story_notice)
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


func refresh() -> void:
	for child in list_box.get_children():
		list_box.remove_child(child)
		child.queue_free()
	for mission in MissionManager.missions:
		list_box.add_child(_build_entry(mission))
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

	var advance := UIStyle.make_button("▸  AVANZA ALLA PROSSIMA MISSIONE")
	advance.pressed.connect(func(): MissionManager.advance_story())
	story_box.add_child(advance)

	var current := MissionManager.current_story_mission()
	for entry: Dictionary in MissionManager.get_story_catalog():
		var id := str(entry.get("id", ""))
		var state := str(entry.get("state", "locked"))
		var marker: String = str({"locked": "·", "available": "▸", "active": "★", "completed": "✓"}.get(state, "·"))
		var title := "%s  %s   [%s]" % [marker, str(entry.get("title", id)), state.to_upper()]
		var label := UIStyle.make_label(title, 21, UIStyle.GOLD if id == current else GameStyle.BIANCO)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		story_box.add_child(label)

		if state == "locked" or state == "completed":
			continue
		var button := UIStyle.make_button("   COMPLETA / AVVIA   " if state == "active" else "   AVVIA   ")
		button.pressed.connect(_on_story_action.bind(id, state))
		story_box.add_child(button)


func _on_story_action(id: String, state: String) -> void:
	if state == "active":
		MissionManager.complete_story_mission(id)
	else:
		MissionManager.start_story_mission(id)
	refresh()


func _on_mission_updated(_mission: Mission) -> void:
	if visible:
		refresh()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(GameStyle.NERO, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(0.9))
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	box.add_child(UIStyle.make_label(TITLE_TEXT, 44, UIStyle.GOLD))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(UIStyle.px(780.0), UIStyle.px(360.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 12)
	scroll.add_child(list_box)

	var divider := UIStyle.rule(700.0, 2.0, 0.6)
	scroll.add_child(divider)

	story_box = VBoxContainer.new()
	story_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story_box.add_theme_constant_override("separation", 10)
	scroll.add_child(story_box)

	back_button = UIStyle.make_button(BACK_TEXT)
	back_button.pressed.connect(close)
	box.add_child(back_button)
	UIStyle.apply_font(self)


func _build_entry(mission: Mission) -> Control:
	var done := mission.state == Mission.State.COMPLETED

	var style := StyleBoxFlat.new()
	style.bg_color = Color(GameStyle.PANEL, 0.9)
	style.set_corner_radius_all(GameStyle.RADIUS)
	style.set_content_margin_all(16.0)

	var entry := PanelContainer.new()
	entry.add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	entry.add_child(box)

	var heading := Label.new()
	heading.text = "%s  -  %s" % [mission.title, tr("MISSION_DONE") if done else tr("MISSION_ACTIVE")]
	heading.add_theme_font_size_override("font_size", UIStyle.fs(30))
	heading.add_theme_color_override("font_color", UIStyle.GREEN if done else UIStyle.GOLD)
	box.add_child(heading)

	var description := Label.new()
	description.text = mission.description
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size = Vector2(UIStyle.px(700.0), 0.0)
	description.add_theme_font_size_override("font_size", UIStyle.fs(20))
	description.add_theme_color_override("font_color", UIStyle.GREY)
	box.add_child(description)

	for objective in mission.objectives:
		var line := Label.new()
		var mark := "[x]" if objective.is_done() else "[ ]"
		line.text = "%s  %s  (%d/%d)" % [mark, objective.text, objective.progress, objective.target]
		line.add_theme_font_size_override("font_size", UIStyle.fs(24))
		line.add_theme_color_override("font_color", UIStyle.GREEN if objective.is_done() else GameStyle.BIANCO)
		box.add_child(line)

	UIStyle.apply_font(entry)
	return entry
