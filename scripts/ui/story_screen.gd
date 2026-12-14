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
	var dim := ColorRect.new()
	dim.color = Color(GameStyle.NERO, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720.0, 620.0)
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(0.95))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.add_child(UIStyle.make_label(tr("MENU_STORY"), 40, GameStyle.OCRA, &"head"))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(680.0, 480.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	_back = UIStyle.make_button(tr("BACK"))
	_back.custom_minimum_size = Vector2(220.0, 50.0)
	_back.pressed.connect(close)
	box.add_child(_back)
	_refresh()
	UIStyle.apply_font(self)


func _refresh() -> void:
	if _list == null:
		return
	for child in _list.get_children():
		child.queue_free()
	var manager = StoryManager.mission_manager
	if manager == null:
		return
	for chapter: Dictionary in manager.debug_catalog():
		var head := UIStyle.make_label(str(chapter.get("title", "")), 24, GameStyle.OCRA, &"head")
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_list.add_child(head)
		for entry: Dictionary in chapter.get("missions", []):
			var state := str(entry.get("state", "locked"))
			var mark := "○"
			if state == "completed":
				mark = "✓"
			elif state == "active":
				mark = "▸"
			var row := UIStyle.make_label("%s  %s" % [mark, str(entry.get("title", ""))], 19, GameStyle.BIANCO)
			row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			_list.add_child(row)


func close() -> void:
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
