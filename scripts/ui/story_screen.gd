class_name StoryScreen
extends Control

## Schermata "Storia": elenco dei capitoli e delle missioni del framework.
## Si apre dal menu principale e dalla pausa; si chiude con ESC o con Indietro.

signal closed

var _list: VBoxContainer
var _back: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(MenuStyle.modal_dim(0.9))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := MenuStyle.make_slanted_panel(0.95)
	panel.custom_minimum_size = Vector2(720.0, 620.0)
	center.add_child(panel)
	# Margine interno: il pannello inclinato non ha content margin propri.
	var panel_margin := MarginContainer.new()
	panel_margin.add_theme_constant_override("margin_left", UIStyle.fs(34) as int)
	panel_margin.add_theme_constant_override("margin_top", UIStyle.fs(26) as int)
	panel_margin.add_theme_constant_override("margin_right", UIStyle.fs(26) as int)
	panel_margin.add_theme_constant_override("margin_bottom", UIStyle.fs(26) as int)
	panel.add_child(panel_margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel_margin.add_child(box)
	box.add_child(UIStyle.make_label(tr("MENU_STORY"), 40, NoirTokens.OCRA, &"head"))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(680.0, 480.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	_back = MenuStyle.make_button(tr("BACK"))
	_back.custom_minimum_size = Vector2(260.0, 64.0)
	_back.pressed.connect(close)
	box.add_child(_back)
	_refresh()
	UIStyle.apply_font(self)
	# Allineamento circoscritto (Task 7): all'apertura il focus parte da Indietro,
	# così ESC/Invio non restano senza un controllo attivo.
	_back.grab_focus()


func _refresh() -> void:
	if _list == null:
		return
	for child in _list.get_children():
		child.queue_free()
	var manager = StoryManager.mission_manager
	if manager == null:
		return
	for chapter: Dictionary in manager.debug_catalog():
		var head := UIStyle.make_label(str(chapter.get("title", "")), 24, NoirTokens.OCRA, &"head")
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_list.add_child(head)
		for entry: Dictionary in chapter.get("missions", []):
			var state := str(entry.get("state", "locked"))
			var mark := "○"
			if state == "completed":
				mark = "✓"
			elif state == "active":
				mark = "▸"
			var row := UIStyle.make_label("%s  %s" % [mark, str(entry.get("title", ""))], 19, NoirTokens.BIANCO)
			row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			_list.add_child(row)


func close() -> void:
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
