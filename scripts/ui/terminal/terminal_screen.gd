class_name TerminalScreen
extends CanvasLayer

## Componente unico del terminale OPRA (Fase 7).
##
## UN SOLO guscio per avvio, menu, sottomenu, pausa e game over: sfondo
## INTERFACE_BLACK, font mono VT323, cursore lampeggiante, typewriter,
## output a righe, voci di menu come dati (TerminalMenuItem), pannello
## laterale (dossier), prompt d'ingresso opzionale (solo console cheat/debug),
## scanline leggere ed effetto glitch riusabile.
##
## API pubblica (usata da boot, menu, pausa, game over e dai test):
##  set_breadcrumb(text), set_header(lines: Array[String])
##  clear_output(), print_line(text, tone=&"normal") -> Label
##  type_line(text, char_delay=0.016, tone=&"normal") -> void  (await)
##  set_menu(items: Array), item_ids() -> Array[String], get_item(id)
##  activate_item(id) -> bool, activate_selected(), adjust_item(id, dir) -> bool
##  set_side_panel(title, lines), clear_side_panel()
##  open_input(prompt=">", placeholder=""), close_input(), is_input_open()
##  set_status(text), set_hint(text)
##  glitch(duration=1.2) -> void (await), skip_glitch(), skip_typing()
##  select_index(index), selected_id()
## Segnali: command_submitted, menu_activated, selection_changed,
## back_requested.

signal command_submitted(command: String)
signal menu_activated(id: String)
signal selection_changed(id: String)
signal back_requested

const CURSOR_BLINK_SEC := 0.5
const MAX_OUTPUT_LINES := 400
const CONTENT_MARGIN := 48
const SIDE_PANEL_WIDTH := 520.0

var content_root: Control
var breadcrumb_text := ""
var header_lines: Array[String] = []
var status_text := ""
var hint_text := ""

var _bg: ColorRect
var _scan: Control
var _frame: MarginContainer
var _main_column: VBoxContainer
var _breadcrumb_label: Label
var _header_box: VBoxContainer
var _columns: HBoxContainer
var _left_column: VBoxContainer
var _right_panel: PanelContainer
var _right_box: VBoxContainer
var _output_scroll: ScrollContainer
var _output_box: VBoxContainer
var _cursor_label: Label
var _menu_scroll: ScrollContainer
var _menu_box: VBoxContainer
var _input_row: HBoxContainer
var _input_prompt: Label
var _input_field: LineEdit
var _status_label: Label
var _hint_label: Label
var _glitch_layer: Control

var _items: Array[TerminalMenuItem] = []
var _buttons: Array[Button] = []
var _selected := -1
var _keep_selection_id := ""
var _cursor_on := true
var _cursor_timer: Timer
var _typing := false
var _skip_typing := false
var _active_label: Label = null
var _active_text := ""
var _glitch_slices: Array[ColorRect] = []
var _glitch_skip := false
var _glitch_active := false
var _side_requested := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_cursor_timer = Timer.new()
	_cursor_timer.wait_time = CURSOR_BLINK_SEC
	_cursor_timer.autostart = true
	_cursor_timer.timeout.connect(_on_cursor_blink)
	add_child(_cursor_timer)
	get_viewport().size_changed.connect(_refresh_layout)


# --- Costruzione ------------------------------------------------------------------

func _build() -> void:
	content_root = Control.new()
	content_root.name = "TerminalRoot"
	content_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(content_root)

	_bg = ColorRect.new()
	_bg.color = TerminalStyle.BLACK
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_root.add_child(_bg)

	_scan = Scanlines.new()
	content_root.add_child(_scan)

	_frame = MarginContainer.new()
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		_frame.add_theme_constant_override(side, CONTENT_MARGIN)
	content_root.add_child(_frame)

	_main_column = VBoxContainer.new()
	_main_column.add_theme_constant_override("separation", 10)
	_frame.add_child(_main_column)

	_breadcrumb_label = TerminalStyle.label("", TerminalStyle.FONT_SMALL, TerminalStyle.PHOSPHOR_DEEP)
	_main_column.add_child(_breadcrumb_label)

	_header_box = VBoxContainer.new()
	_header_box.add_theme_constant_override("separation", 2)
	_main_column.add_child(_header_box)

	_main_column.add_child(TerminalStyle.rule(0.0, 0.5))

	_columns = HBoxContainer.new()
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_columns.add_theme_constant_override("separation", 28)
	_main_column.add_child(_columns)

	_left_column = VBoxContainer.new()
	_left_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_column.add_theme_constant_override("separation", 12)
	_columns.add_child(_left_column)

	_output_scroll = ScrollContainer.new()
	_output_scroll.custom_minimum_size = Vector2(0.0, 120.0)
	_output_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_output_scroll.size_flags_vertical = Control.SIZE_FILL
	_left_column.add_child(_output_scroll)
	_output_box = VBoxContainer.new()
	_output_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_output_box.add_theme_constant_override("separation", 2)
	_output_scroll.add_child(_output_box)
	_style_scrollbar(_output_scroll.get_v_scroll_bar())
	_cursor_label = TerminalStyle.label("_", TerminalStyle.FONT_LINE, TerminalStyle.PHOSPHOR)
	_output_box.add_child(_cursor_label)

	_menu_scroll = ScrollContainer.new()
	_menu_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_menu_scroll.follow_focus = true
	_left_column.add_child(_menu_scroll)
	_style_scrollbar(_menu_scroll.get_v_scroll_bar())
	_menu_box = VBoxContainer.new()
	_menu_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_box.add_theme_constant_override("separation", 2)
	_menu_scroll.add_child(_menu_box)

	_input_row = HBoxContainer.new()
	_input_row.visible = false
	_input_row.add_theme_constant_override("separation", 8)
	_left_column.add_child(_input_row)
	_input_prompt = TerminalStyle.label(">", TerminalStyle.FONT_LINE, TerminalStyle.PHOSPHOR)
	_input_prompt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_input_row.add_child(_input_prompt)
	_input_field = LineEdit.new()
	_input_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input_field.add_theme_font_override("font", OpraTokens.font(&"mono"))
	_input_field.add_theme_font_size_override("font_size", TerminalStyle.FONT_LINE)
	_input_field.add_theme_color_override("font_color", TerminalStyle.PHOSPHOR)
	_input_field.add_theme_color_override("caret_color", TerminalStyle.AMBER)
	_input_field.add_theme_color_override("font_placeholder_color", Color(TerminalStyle.DIM, 0.8))
	_input_field.add_theme_stylebox_override("normal", TerminalStyle.line_edit_style())
	_input_field.add_theme_stylebox_override("focus", TerminalStyle.line_edit_style())
	_input_field.text_submitted.connect(_on_text_submitted)
	_input_row.add_child(_input_field)

	_status_label = TerminalStyle.label("", TerminalStyle.FONT_SMALL, TerminalStyle.DIM)
	_main_column.add_child(_status_label)
	_hint_label = TerminalStyle.label("", TerminalStyle.FONT_MICRO, Color(TerminalStyle.DIM, 0.8))
	_main_column.add_child(_hint_label)

	_right_panel = PanelContainer.new()
	_right_panel.custom_minimum_size = Vector2(SIDE_PANEL_WIDTH, 0.0)
	_right_panel.add_theme_stylebox_override("panel", TerminalStyle.panel_style())
	_right_panel.visible = false
	_columns.add_child(_right_panel)
	_right_box = VBoxContainer.new()
	_right_box.add_theme_constant_override("separation", 6)
	_right_panel.add_child(_right_box)

	_glitch_layer = Control.new()
	_glitch_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glitch_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_root.add_child(_glitch_layer)


# Scanline: righe da 1 px ogni 4, appena percettibili (identità CRT).
class Scanlines:
	extends Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var y := 0.0
		while y < size.y:
			draw_line(Vector2(0.0, y), Vector2(size.x, y), Color(0.95, 0.85, 0.62, 0.018), 1.0)
			y += 4.0


func _refresh_layout() -> void:
	_right_panel.visible = _side_requested and get_viewport().get_visible_rect().size.x >= 1280.0


# Barre di scorrimento discrete: traccia trasparente, cursore fosforo.
func _style_scrollbar(bar: ScrollBar) -> void:
	if bar == null:
		return
	bar.custom_minimum_size.x = 8.0
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0)
	track.content_margin_left = 2.0
	track.content_margin_right = 2.0
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(TerminalStyle.PHOSPHOR_DEEP, 0.45)
	grab.set_corner_radius_all(0)
	var grab_hi := grab.duplicate() as StyleBoxFlat
	grab_hi.bg_color = Color(TerminalStyle.PHOSPHOR, 0.65)
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", grab_hi)
	bar.add_theme_stylebox_override("grabber_pressed", grab_hi)


# --- Testi e output ---------------------------------------------------------------

func set_breadcrumb(text: String) -> void:
	breadcrumb_text = text
	if _breadcrumb_label != null:
		_breadcrumb_label.text = text


func set_header(lines: Array) -> void:
	header_lines.clear()
	for line_value: Variant in lines:
		header_lines.append(str(line_value))
	if _header_box == null:
		return
	for child in _header_box.get_children():
		_header_box.remove_child(child)
		child.queue_free()
	for i in header_lines.size():
		var line := header_lines[i]
		if i == 0:
			_header_box.add_child(TerminalStyle.title(line, TerminalStyle.FONT_TITLE, TerminalStyle.AMBER))
		else:
			_header_box.add_child(TerminalStyle.label(line, TerminalStyle.FONT_SMALL, TerminalStyle.PHOSPHOR_SOFT))


func clear_output() -> void:
	if _output_box == null:
		return
	for child in _output_box.get_children():
		if child == _cursor_label:
			continue
		_output_box.remove_child(child)
		child.queue_free()


func print_line(text: String, tone: StringName = &"normal") -> Label:
	if _output_box == null:
		return null
	var label := TerminalStyle.label(text, TerminalStyle.FONT_LINE, _tone_color(tone))
	_output_box.add_child(label)
	_output_box.move_child(label, _cursor_label.get_index())
	_trim_output()
	_scroll_output()
	return label


func type_line(text: String, char_delay: float = 0.016, tone: StringName = &"normal") -> void:
	if _output_box == null:
		return
	var label := TerminalStyle.label("", TerminalStyle.FONT_LINE, _tone_color(tone))
	_output_box.add_child(label)
	_output_box.move_child(label, _cursor_label.get_index())
	_typing = true
	_skip_typing = false
	_active_label = label
	for i in text.length():
		if _skip_typing or not is_inside_tree():
			break
		_active_text = text.substr(0, i + 1)
		_refresh_active()
		await _wait(char_delay)
	_active_label = null
	_active_text = ""
	label.text = text
	_typing = false
	if _cursor_label != null and _cursor_timer != null and not _cursor_timer.is_stopped():
		_cursor_label.visible = _cursor_on
	_scroll_output()


# Cursore lampeggiante in coda alla riga che si sta scrivendo (come il sorgente).
func _refresh_active() -> void:
	if _active_label != null and is_instance_valid(_active_label):
		_active_label.text = _active_text + ("_" if _cursor_on else " ")


func _tone_color(tone: StringName) -> Color:
	match tone:
		&"amber", &"header":
			return TerminalStyle.AMBER
		&"dim":
			return TerminalStyle.DIM
		&"ok":
			return TerminalStyle.PHOSPHOR_SOFT
		&"err":
			return TerminalStyle.DANGER
		&"prompt":
			return TerminalStyle.PHOSPHOR
	return TerminalStyle.TEXT


func _trim_output() -> void:
	var excess := _output_box.get_child_count() - 1 - MAX_OUTPUT_LINES
	while excess > 0:
		var first := _output_box.get_child(0)
		_output_box.remove_child(first)
		first.queue_free()
		excess -= 1


func _scroll_output() -> void:
	await get_tree().process_frame
	if _output_scroll != null and is_instance_valid(_output_scroll):
		_output_scroll.scroll_vertical = int(_output_scroll.get_v_scroll_bar().max_value)


func _wait(seconds: float) -> void:
	if seconds <= 0.0:
		return
	await get_tree().create_timer(seconds, true, false, true).timeout


func skip_typing() -> void:
	_skip_typing = true


func _on_cursor_blink() -> void:
	_cursor_on = not _cursor_on
	if _cursor_label != null:
		_cursor_label.visible = _cursor_on and not _typing
	_refresh_active()


func cursor_off() -> void:
	if _cursor_timer != null:
		_cursor_timer.stop()
	_active_label = null
	if _cursor_label != null:
		_cursor_label.visible = false


# --- Menu a dati -------------------------------------------------------------------

func set_menu(items: Array) -> void:
	_keep_selection_id = selected_id()
	_items.clear()
	for entry: Variant in items:
		if entry is TerminalMenuItem:
			_items.append(entry)
		elif entry is Dictionary:
			_items.append(TerminalMenuItem.from_dict(entry))
	_rebuild_menu()


func _rebuild_menu() -> void:
	if _menu_box == null:
		return
	for b in _buttons:
		if is_instance_valid(b):
			_menu_box.remove_child(b)
			b.queue_free()
	_buttons.clear()
	for i in _items.size():
		var item := _items[i]
		var b := TerminalStyle.menu_button(item.display_text(i))
		b.disabled = not item.enabled
		b.pressed.connect(_activate_index.bind(i))
		b.focus_entered.connect(_select_index.bind(i, false))
		b.mouse_entered.connect(_select_index.bind(i, false))
		_menu_box.add_child(b)
		_buttons.append(b)
	var has_menu := not _items.is_empty()
	_menu_scroll.visible = has_menu
	_output_scroll.size_flags_vertical = Control.SIZE_FILL if has_menu else Control.SIZE_EXPAND_FILL
	var target := -1
	for i in _items.size():
		if _items[i].id == _keep_selection_id and _is_selectable(i):
			target = i
			break
	if target < 0:
		for i in _items.size():
			if _is_selectable(i):
				target = i
				break
	_selected = -1
	if target >= 0:
		_select_index(target, true)


func _is_selectable(index: int) -> bool:
	if index < 0 or index >= _items.size():
		return false
	var item := _items[index]
	return item.enabled and item.kind != &"header"


func _select_index(index: int, grab_focus: bool = true) -> void:
	if index == _selected or not _is_selectable(index):
		return
	_selected = index
	if grab_focus and _buttons[index].is_inside_tree() and not _buttons[index].has_focus():
		_buttons[index].grab_focus()
	selection_changed.emit(_items[index].id)


func _move_selection(delta: int) -> void:
	if _items.is_empty():
		return
	var i := maxi(_selected, 0)
	for _n in _items.size():
		i = wrapi(i + delta, 0, _items.size())
		if _is_selectable(i):
			_select_index(i, true)
			return


func activate_selected() -> void:
	_activate_index(_selected)


func _activate_index(index: int) -> void:
	if not _is_selectable(index):
		return
	var item := _items[index]
	menu_activated.emit(item.id)
	if item.callback.is_valid():
		item.callback.call()


func activate_item(id: String) -> bool:
	for i in _items.size():
		if _items[i].id == id and _is_selectable(i):
			_activate_index(i)
			return true
	return false


func adjust_item(id: String, direction: int) -> bool:
	for item in _items:
		if item.id == id and item.enabled and item.adjust.is_valid():
			item.adjust.call(direction)
			return true
	return false


func item_ids() -> Array[String]:
	var out: Array[String] = []
	for item in _items:
		if item.enabled and item.kind != &"header":
			out.append(item.id)
	return out


func get_item(id: String) -> TerminalMenuItem:
	for item in _items:
		if item.id == id:
			return item
	return null


func selected_id() -> String:
	if _selected < 0 or _selected >= _items.size():
		return ""
	return _items[_selected].id


# --- Pannello laterale (dossier) -------------------------------------------------------

func set_side_panel(title_text: String, lines: Array) -> void:
	_side_requested = not lines.is_empty()
	if _right_box == null:
		return
	for child in _right_box.get_children():
		_right_box.remove_child(child)
		child.queue_free()
	_refresh_layout()
	if not _side_requested:
		return
	_right_box.add_child(TerminalStyle.label(title_text.to_upper(), TerminalStyle.FONT_LINE, TerminalStyle.AMBER))
	_right_box.add_child(TerminalStyle.rule(0.0, 0.5))
	for line_value: Variant in lines:
		var line := str(line_value)
		if line.is_empty():
			_right_box.add_child(TerminalStyle.label(" ", TerminalStyle.FONT_MICRO, TerminalStyle.DIM))
			continue
		var l := TerminalStyle.label(line, TerminalStyle.FONT_SMALL, TerminalStyle.PHOSPHOR_SOFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_right_box.add_child(l)


func clear_side_panel() -> void:
	set_side_panel("", [])


# --- Prompt d'ingresso (solo console) ----------------------------------------------------

func open_input(prompt_text: String = ">", placeholder: String = "scrivi un cumannu...") -> void:
	if _input_row == null:
		return
	_input_prompt.text = prompt_text
	_input_field.placeholder_text = placeholder
	_input_field.clear()
	_input_row.visible = true
	_input_field.grab_focus()


func close_input() -> void:
	if _input_row == null:
		return
	_input_field.release_focus()
	_input_row.visible = false


func is_input_open() -> bool:
	return _input_row != null and _input_row.visible


func _on_text_submitted(text: String) -> void:
	var clean := text.strip_edges()
	_input_field.clear()
	if clean.is_empty():
		return
	command_submitted.emit(clean)


# --- Stato e hint -----------------------------------------------------------------------

func set_status(text: String) -> void:
	status_text = text
	if _status_label != null:
		_status_label.text = text


func set_hint(text: String) -> void:
	hint_text = text
	if _hint_label != null:
		_hint_label.text = text


# --- Glitch ---------------------------------------------------------------------------

func glitch(duration: float = 1.2) -> void:
	if _glitch_active:
		return
	_glitch_active = true
	_glitch_skip = false
	var end_msec := Time.get_ticks_msec() + int(duration * 1000.0)
	while Time.get_ticks_msec() < end_msec and not _glitch_skip:
		_spawn_glitch_slice()
		if _frame != null:
			_frame.position.x = randf_range(-9.0, 9.0)
		await _wait(0.045)
	if _frame != null:
		_frame.position.x = 0.0
	_clear_glitch()
	_glitch_active = false


func skip_glitch() -> void:
	_glitch_skip = true


func _spawn_glitch_slice() -> void:
	if _glitch_layer == null:
		return
	var view := get_viewport().get_visible_rect().size
	var rect := ColorRect.new()
	rect.position = Vector2(0.0, randf_range(0.0, view.y))
	rect.size = Vector2(view.x, randf_range(2.0, 12.0))
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var colors := [
		Color(TerminalStyle.PHOSPHOR, 0.10),
		Color(TerminalStyle.AMBER, 0.10),
		Color(0, 0, 0, 0.55),
		Color(TerminalStyle.TEAL, 0.08),
	]
	rect.color = colors[randi() % colors.size()]
	_glitch_layer.add_child(rect)
	_glitch_slices.append(rect)


func _clear_glitch() -> void:
	for rect in _glitch_slices:
		if is_instance_valid(rect):
			rect.queue_free()
	_glitch_slices.clear()


# --- Input ----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _handle_extra_input(event):
		get_viewport().set_input_as_handled()
		return
	if is_input_open() and _input_field.has_focus():
		if _key_of(event) == KEY_ESCAPE:
			_on_input_cancel()
			get_viewport().set_input_as_handled()
		return
	if _items.is_empty() or _typing:
		return
	var key := _key_of(event)
	if key == 0:
		return
	var handled := true
	match key:
		KEY_UP, KEY_W:
			_move_selection(-1)
		KEY_DOWN, KEY_S:
			_move_selection(1)
		KEY_LEFT, KEY_A:
			adjust_item(selected_id(), -1)
		KEY_RIGHT, KEY_D:
			adjust_item(selected_id(), 1)
		KEY_ENTER, KEY_KP_ENTER:
			activate_selected()
		KEY_ESCAPE:
			_on_back()
		_:
			if key >= KEY_1 and key <= KEY_9:
				_activate_index(key - KEY_1)
			else:
				handled = false
	if handled:
		get_viewport().set_input_as_handled()


# Hook per le sottoclassi (boot: salto; menu: console F8; impostazioni: cattura tasto).
func _handle_extra_input(_event: InputEvent) -> bool:
	return false


# Hook per ESC: il menu torna alla home, la pausa riprende, il game over sceglie.
func _on_back() -> void:
	back_requested.emit()


# Hook per ESC mentre la console ha il focus.
func _on_input_cancel() -> void:
	close_input()


func _key_of(event: InputEvent) -> int:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		return k.keycode if k.keycode != 0 else k.physical_keycode
	return 0
