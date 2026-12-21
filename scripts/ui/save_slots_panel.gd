class_name SaveSlotsPanel
extends Control

# Archivio partite: pannello largo e "lean" — una griglia di slot grande e una
# sola barra di azioni in basso. Ricostruito da zero, senza riutilizzare il vecchio
# layout a colonna stretta.

signal closed
signal loaded(slot_id: int)
signal new_game_requested

const MAX_SLOTS := 10

# Tutti i colori derivano dalle tre tinte base di NoirTokens.
const BONE := NoirTokens.BIANCO
const MUTED := Color(NoirTokens.BIANCO, 0.6)
const OCRA := NoirTokens.OCRA
const WINE := NoirTokens.BORDEAUX
const GREEN := NoirTokens.VERDE

var selected_slot: int = -1

var shell: PanelContainer
var _shell_margin: MarginContainer
var grid: GridContainer
var title_edit: LineEdit
var count_label: Label
var status_label: Label
var save_button: Button
var load_button: Button
var delete_button: Button
var new_game_button: Button
var delete_dialog: ConfirmationDialog


func _ready() -> void:
	# anchors_and_offsets: vedi nota in StatsPanel (nascita da codice, size 0).
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	get_viewport().size_changed.connect(_relayout)
	_relayout()
	_refresh()
	visible = false


func open() -> void:
	selected_slot = StoryManager.save_manager.get_active_slot()
	_refresh()
	visible = true
	if title_edit != null:
		title_edit.grab_focus()


func close() -> void:
	visible = false
	closed.emit()


# --- costruzione -----------------------------------------------------------

func _build() -> void:
	add_child(MenuStyle.modal_dim(0.93))

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	shell = MenuStyle.make_slanted_panel(0.96)
	shell.custom_minimum_size = Vector2(UIStyle.px(1480.0), UIStyle.px(900.0))
	center.add_child(shell)

	# Margine interno: il pannello inclinato non ha content margin propri e
	# _relayout() lo riscala con la finestra (ex content margin dello StyleBox).
	_shell_margin = MarginContainer.new()
	shell.add_child(_shell_margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", UIStyle.fs(12) as int)
	_shell_margin.add_child(col)

	# Intestazione compatta: titolo a sinistra, contatore e chiusura a destra.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UIStyle.fs(16) as int)
	col.add_child(head)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 0)
	head.add_child(stack)
	stack.add_child(_label("ARCHIVIO DELLA PARTITA", 14, OCRA, &"head"))
	var title := _label("SALVATAGGI", 46, BONE, &"title")
	stack.add_child(title)
	count_label = _label("0 / %d SLOT" % MAX_SLOTS, 18, OCRA, &"mono")
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(count_label)
	var close_button := MenuStyle.make_button("✕")
	close_button.custom_minimum_size = Vector2(UIStyle.px(68.0), UIStyle.px(68.0))
	close_button.pressed.connect(close)
	head.add_child(close_button)
	col.add_child(UIStyle.rule(400.0, 2.0, 0.6))

	# Griglia degli slot: elementi grandi, due colonne (una su schermi stretti).
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	grid = GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", UIStyle.fs(12) as int)
	grid.add_theme_constant_override("v_separation", UIStyle.fs(12) as int)
	scroll.add_child(grid)

	# Barra azioni unica: nome + CREA + SALVA + CARICA + ELIMINA.
	col.add_child(UIStyle.rule(400.0, 1.0, 0.3))
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", UIStyle.fs(10) as int)
	col.add_child(bar)

	title_edit = LineEdit.new()
	title_edit.placeholder_text = "Nome del nuovo slot"
	title_edit.custom_minimum_size = Vector2(UIStyle.px(320.0), UIStyle.px(66.0))
	title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_edit.max_length = 32
	UIStyle.style_line_edit(title_edit)
	title_edit.text_submitted.connect(func(_v: String): _create_slot())
	bar.add_child(title_edit)

	_add_action(bar, "CREA", _create_slot, UIStyle.px(150.0))
	save_button = _add_action(bar, "SALVA", _save_selected, UIStyle.px(140.0))
	load_button = _add_action(bar, "CARICA", _load_selected, UIStyle.px(150.0))
	delete_button = _add_action(bar, "ELIMINA", _confirm_delete, UIStyle.px(150.0))

	var new_game := _add_action(bar, "NUOVA PARTITA", _request_new_game, UIStyle.px(220.0))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UIStyle.fs(12) as int)
	col.add_child(foot)
	status_label = _label("Seleziona uno slot oppure creane uno nuovo.", 16, MUTED, &"body")
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(status_label)
	var esc := _label("ESC · CHIUDI", 13, Color(MUTED, 0.7), &"mono")
	foot.add_child(esc)
	# Riferimento tenuto per compatibilita' con il vecchio pannello.
	new_game_button = new_game

	delete_dialog = ConfirmationDialog.new()
	delete_dialog.title = "Eliminare questo slot?"
	delete_dialog.dialog_text = "Il salvataggio selezionato verrà eliminato definitivamente."
	delete_dialog.ok_button_text = "Elimina"
	delete_dialog.cancel_button_text = "Annulla"
	delete_dialog.confirmed.connect(_delete_selected)
	MenuStyle.apply_to_dialog(delete_dialog)
	add_child(delete_dialog)


func _request_new_game() -> void:
	new_game_requested.emit()
	close()


func _add_action(parent: Control, text: String, callback: Callable, width: float) -> Button:
	var b := MenuStyle.make_button(text)
	b.custom_minimum_size = Vector2(width, UIStyle.px(68.0))
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _relayout() -> void:
	if not is_instance_valid(shell) or not is_instance_valid(_shell_margin):
		return
	var vp := get_viewport().get_visible_rect().size
	var m := UIStyle.margin(vp)
	shell.custom_minimum_size = Vector2(
		minf(UIStyle.px(1180.0, vp), vp.x - m * 2.0),
		minf(UIStyle.px(720.0, vp), vp.y - m * 2.0)
	)
	grid.columns = 1 if vp.x < UIStyle.px(1080.0, vp) else 2
	var pad := int(UIStyle.px(28.0, vp))
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		_shell_margin.add_theme_constant_override(side, pad)


func _label(text_value: String, size: int, color: Color, role: StringName = &"body") -> Label:
	var l := Label.new()
	l.text = text_value
	l.add_theme_font_size_override("font_size", UIStyle.fs(size))
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", NoirTokens.font(role))
	return l


# --- dati -----------------------------------------------------------------

func _refresh() -> void:
	if grid == null:
		return
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var entries: Array[Dictionary] = StoryManager.get_save_slots()
	var active: int = StoryManager.save_manager.get_active_slot()
	if selected_slot < 0 and active >= 0:
		selected_slot = active
	count_label.text = "%d / %d SLOT" % [entries.size(), MAX_SLOTS]
	if entries.is_empty():
		var empty := _label("Nessuna partita salvata. Crea il primo slot qui sotto.", 19, MUTED, &"body")
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.custom_minimum_size = Vector2(0.0, UIStyle.px(160.0))
		grid.add_child(empty)
	for entry: Dictionary in entries:
		grid.add_child(_slot_card(entry, active))
	_refresh_actions()


func _slot_card(entry: Dictionary, active: int) -> Button:
	var id: int = int(entry.get("id", -1))
	var is_active := id == active
	var is_selected := id == selected_slot
	var name_value := str(entry.get("name", "Partita senza nome"))
	var updated := str(entry.get("updated", "Data sconosciuta"))
	var card := Button.new()
	card.text = "%02d   %s\n      %s%s" % [
		id + 1, name_value, updated, "   •  IN USO" if is_active else ""
	]
	card.custom_minimum_size = Vector2(0.0, UIStyle.px(112.0))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.add_theme_font_size_override("font_size", UIStyle.fs(19))
	card.add_theme_font_override("font", NoirTokens.font(&"mono"))
	MenuStyle.style_button(card)
	if is_selected:
		# Stato selezionato: bordo ambra 2px su tutti gli stati interattivi,
		# così la selezione si legge anche con focus/hover. "IN USO" resta nel testo.
		var selected_box := (card.get_theme_stylebox("normal") as StyleBoxFlat).duplicate() as StyleBoxFlat
		selected_box.bg_color = Color(NoirTokens.RAISED_SURFACE, 0.92)
		selected_box.border_color = NoirTokens.SIGNAL_AMBER
		selected_box.set_border_width_all(2)
		for state in ["normal", "hover", "focus", "pressed"]:
			card.add_theme_stylebox_override(state, selected_box)
	card.pressed.connect(_select_slot.bind(id))
	return card


func _select_slot(slot_id: int) -> void:
	selected_slot = slot_id
	_set_status("Slot %02d selezionato. Scegli un'azione qui sotto." % (slot_id + 1), OCRA)
	_refresh()


func _refresh_actions() -> void:
	var valid := selected_slot >= 0
	if save_button != null:
		save_button.disabled = not valid
	if load_button != null:
		load_button.disabled = not valid
	if delete_button != null:
		delete_button.disabled = not valid


func _set_status(message: String, color: Color) -> void:
	status_label.text = message
	status_label.add_theme_color_override("font_color", color)


func _create_slot() -> void:
	var slot_name := title_edit.text.strip_edges()
	var slot_id: int = StoryManager.create_save_slot(slot_name)
	if slot_id < 0:
		_set_status("Impossibile creare lo slot: tutti i posti sono occupati.", WINE)
		return
	selected_slot = slot_id
	title_edit.clear()
	_set_status("Slot %02d creato. Ora puoi salvarci la partita." % (slot_id + 1), GREEN)
	_refresh()


func _save_selected() -> void:
	if selected_slot < 0:
		selected_slot = StoryManager.save_manager.get_active_slot()
	if selected_slot < 0:
		selected_slot = StoryManager.create_save_slot("Partita")
		if selected_slot < 0:
			_set_status("Impossibile creare un salvataggio: gli slot sono pieni.", WINE)
			return
		_set_status("Creato il primo slot: salva di nuovo per registrare la partita.", OCRA)
		_refresh()
		return
	if StoryManager.save_to_slot(selected_slot):
		_set_status("Partita salvata correttamente.", GREEN)
		_refresh()
	else:
		_set_status("Errore durante il salvataggio.", WINE)


func _load_selected() -> void:
	if selected_slot < 0:
		return
	if StoryManager.load_from_slot(selected_slot):
		loaded.emit(selected_slot)
		close()
	else:
		_set_status("Impossibile caricare questo salvataggio.", WINE)


func _confirm_delete() -> void:
	if selected_slot < 0:
		return
	delete_dialog.dialog_text = "Lo slot %02d verrà eliminato definitivamente. Questa azione non si può annullare." % (selected_slot + 1)
	delete_dialog.popup_centered()


func _delete_selected() -> void:
	if StoryManager.delete_save_slot(selected_slot):
		selected_slot = -1
		_set_status("Salvataggio eliminato.", GREEN)
		_refresh()
	else:
		_set_status("Errore durante l'eliminazione.", WINE)
