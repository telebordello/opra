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
	# NB: anchors_and_offsets, non solo anchors. Questo pannello nasce da
	# codice (StatsPanel.new()): il preset nel _ready, a size ancora 0,
	# conserverebbe la rect vuota con offset = -viewport e resterebbe
	# incollato in alto a sinistra invece di coprire lo schermo.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	add_child(MenuStyle.modal_dim(0.7))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	panel = MenuStyle.make_slanted_panel(0.92)
	center.add_child(panel)
	# Margine interno: il pannello inclinato non ha content margin propri.
	var panel_margin := MarginContainer.new()
	panel_margin.add_theme_constant_override("margin_left", UIStyle.fs(34) as int)
	panel_margin.add_theme_constant_override("margin_top", UIStyle.fs(26) as int)
	panel_margin.add_theme_constant_override("margin_right", UIStyle.fs(26) as int)
	panel_margin.add_theme_constant_override("margin_bottom", UIStyle.fs(26) as int)
	panel.add_child(panel_margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel_margin.add_child(box)
	box.add_child(UIStyle.make_label("STATS_TITLE", 44, NoirTokens.GOLD))
	# Orario di gioco: letto dallo stesso ciclo giorno/notte che comanda cielo, HUD e telefono
	clock_label = _cell("", NoirTokens.OCRA, HORIZONTAL_ALIGNMENT_LEFT, 28)
	box.add_child(clock_label)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(UIStyle.px(820.0), UIStyle.px(420.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	# Margine destro: la scrollbar copriva l'ultima cifra di TOTALE.
	var margin_box := MarginContainer.new()
	margin_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin_box.add_theme_constant_override("margin_right", 18)
	margin_box.add_theme_constant_override("margin_left", 4)
	scroll.add_child(margin_box)
	grid = GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 8)
	margin_box.add_child(grid)
	back_button = MenuStyle.make_button("BACK")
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


func _cell(text: String, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, size: int = 24, expand: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	# La colonna dei nomi NON si espande: altrimenti la sua larghezza minima
	# spinge PARTITA/TOTALE oltre il bordo dello scroll (valori tagliati).
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL if expand else Control.SIZE_FILL
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", NoirTokens.font())
	return l


func _process(_delta: float) -> void:
	if visible:
		_update_clock()


# Mostra l'ora del gioco (stessa di HUD e telefono). Fuori partita la riga sparisce.
func _update_clock() -> void:
	var dn := get_tree().get_first_node_in_group("day_night") as NoirRender
	clock_label.visible = dn != null
	if dn == null:
		return
	clock_label.text = "%s:  %s" % [tr("STAT_CLOCK"), MapStyle.clock_line(get_tree())]


func _refresh() -> void:
	_update_clock()
	for c in grid.get_children():
		c.queue_free()
	grid.add_child(_cell("", NoirTokens.GREEN, HORIZONTAL_ALIGNMENT_LEFT, 24, false))
	grid.add_child(_cell("STATS_RUN", NoirTokens.PEACH, HORIZONTAL_ALIGNMENT_RIGHT, 26))
	grid.add_child(_cell("STATS_TOTAL", NoirTokens.SKY, HORIZONTAL_ALIGNMENT_RIGHT, 26))
	for r in PlayerStats.rows():
		grid.add_child(_cell(r[0], NoirTokens.BONE, HORIZONTAL_ALIGNMENT_LEFT, 24, false))
		grid.add_child(_cell(r[1], NoirTokens.PEACH, HORIZONTAL_ALIGNMENT_RIGHT))
		grid.add_child(_cell(r[2], NoirTokens.SKY, HORIZONTAL_ALIGNMENT_RIGHT))
