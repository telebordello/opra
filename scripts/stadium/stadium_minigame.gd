class_name StadiumMinigame
extends CanvasLayer

# Base comune dei minigiochi della Curva (overlay a schermo intero, come il
# flipper): guscio UI coerente col resto del gioco, uscita SEMPRE possibile
# (ESC/BACKSPACE), risultato finale con chiusura automatica di sicurezza.
# I sottoclassi riempiono _build_game() e chiamano _finish().

signal finished(win: bool, score: int)

var _content: VBoxContainer
var _title_label: Label
var _subtitle_label: Label
var _status_label: Label
var _hint_label: Label
var _result_box: VBoxContainer
var _closed := false
var _result_win := false
var _result_score := 0


func _ready() -> void:
	layer = 121
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_shell()
	_build_game()
	_start()


func _build_shell() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.012, 0.018, 0.014, 0.90)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(UIStyle.px(56.0)))
	add_child(margin)

	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation", int(UIStyle.fs(12)))
	margin.add_child(frame)

	_title_label = UIStyle.make_heading("", 58, NoirTokens.OCRA)
	frame.add_child(_title_label)
	_subtitle_label = UIStyle.make_label("", 23, NoirTokens.TEXT_DIM)
	frame.add_child(_subtitle_label)
	frame.add_child(UIStyle.rule(760.0, 2.0, 0.8))

	_status_label = UIStyle.make_label("", 26, NoirTokens.TEXT)
	frame.add_child(_status_label)

	_content = VBoxContainer.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", int(UIStyle.fs(10)))
	frame.add_child(_content)

	_hint_label = UIStyle.make_label("", 20, NoirTokens.TEXT_DIM)
	frame.add_child(_hint_label)


# --- Da implementare nelle sottoclassi ---------------------------------------
func _build_game() -> void:
	pass


func _start() -> void:
	pass


func _current_score() -> int:
	return 0


# --- Vita del minigioco -------------------------------------------------------
func _input(event: InputEvent) -> void:
	if _closed:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_cancel()


func _on_cancel() -> void:
	if _result_box != null:
		_finish(_result_win, _result_score)
	else:
		_finish(false, _current_score())


# Mostra il pannello finale; il minigioco si chiude col bottone o da solo.
func _show_result(headline: String, detail: String, win: bool, score: int) -> void:
	if _result_box != null:
		return
	_result_win = win
	_result_score = score
	_result_box = VBoxContainer.new()
	_result_box.add_theme_constant_override("separation", int(UIStyle.fs(10)))
	_content.add_child(_result_box)
	_result_box.add_child(UIStyle.make_heading(headline, 44, NoirTokens.OCRA if win else NoirTokens.DANGER))
	_result_box.add_child(UIStyle.make_label(detail, 23, NoirTokens.TEXT))
	var btn := UIStyle.make_button("CHIUDI")
	btn.custom_minimum_size = Vector2(260.0, UIStyle.px(52.0))
	btn.pressed.connect(func() -> void: _finish(_result_win, _result_score))
	_result_box.add_child(btn)
	btn.grab_focus()
	var t := get_tree().create_timer(8.0)
	t.timeout.connect(func() -> void: _finish(_result_win, _result_score))


func _finish(win: bool, score: int) -> void:
	if _closed:
		return
	_closed = true
	finished.emit(win, score)
	queue_free()
