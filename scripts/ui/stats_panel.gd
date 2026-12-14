class_name StatsPanel
extends Control

# Pannello statistiche (partita corrente + totale di sempre).
# Per aggiungere statistiche modifica DEFS in scripts/autoload/player_stats.gd

signal closed

var grid: GridContainer
var back_button: Button
var panel: PanelContainer
var clock_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(GameStyle.NERO, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(0.92))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	box.add_child(UIStyle.make_label("STATS_TITLE", 44, GameStyle.GOLD))
	# Orario di gioco: letto dallo stesso ciclo giorno/notte che comanda cielo, HUD e telefono
	clock_label = _cell("", GameStyle.OCRA, HORIZONTAL_ALIGNMENT_LEFT, 28)
	box.add_child(clock_label)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(UIStyle.px(760.0), UIStyle.px(420.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	back_button = UIStyle.make_button("BACK")
	back_button.pressed.connect(close)
	box.add_child(back_button)


func open() -> void:
	_refresh()
	visible = true
	UIStyle.pop_in(panel)
	back_button.grab_focus()


func close() -> void:
	visible = false
	closed.emit()


func _cell(text: String, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, size: int = 24) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", GameStyle.font())
	return l


func _process(_delta: float) -> void:
	if visible:
		_update_clock()


# Mostra l'ora del gioco (stessa di HUD e telefono). Fuori partita la riga sparisce.
func _update_clock() -> void:
	var dn := get_tree().get_first_node_in_group("day_night") as DayNight
	clock_label.visible = dn != null
	if dn == null:
		return
	var phase := tr("STAT_NIGHT") if dn.is_night() else tr("STAT_DAY")
	clock_label.text = "%s:  %s   (%s)" % [tr("STAT_CLOCK"), dn.clock_text(), phase]


func _refresh() -> void:
	_update_clock()
	for c in grid.get_children():
		c.queue_free()
	grid.add_child(_cell("", GameStyle.GREEN))
	grid.add_child(_cell("STATS_RUN", GameStyle.PEACH, HORIZONTAL_ALIGNMENT_RIGHT, 26))
	grid.add_child(_cell("STATS_TOTAL", GameStyle.SKY, HORIZONTAL_ALIGNMENT_RIGHT, 26))
	for r in PlayerStats.rows():
		grid.add_child(_cell(r[0], GameStyle.BONE))
		grid.add_child(_cell(r[1], GameStyle.PEACH, HORIZONTAL_ALIGNMENT_RIGHT))
		grid.add_child(_cell(r[2], GameStyle.SKY, HORIZONTAL_ALIGNMENT_RIGHT))
