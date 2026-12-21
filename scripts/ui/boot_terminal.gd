extends Control

signal finished

const PHRASE := "lo scheletro ponderante si risolverà mai?"
const COMMAND := ">cumina l'opra"
const LINES: Array[String] = [
	"OPRA — TERMINALE",
	"",
	"sessione aperta: ospite",
	"stato: in attesa",
	"",
	"lo scheletro ponderante si risolverà mai?",
	">cumina l'opra",
]

var suppress_transition := false
var skip_grace_msec := 350

var _done := false
var _start_msec := 0
var _box: VBoxContainer
var _active_label: Label
var _active_text := ""
var _cursor_on := true
var _type_timer: Timer
var _cursor_timer: Timer


func _ready() -> void:
	set_meta("no_focus_needed", true)
	_start_msec = Time.get_ticks_msec()

	var bg := ColorRect.new()
	bg.color = NoirTokens.INTERFACE_BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_box = VBoxContainer.new()
	_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var margin := UIStyle.px(64.0)
	_box.offset_left = margin
	_box.offset_top = margin
	_box.offset_right = margin + UIStyle.px(1100.0)
	_box.offset_bottom = margin + UIStyle.px(700.0)
	_box.add_theme_constant_override("separation", UIStyle.fs(6))
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)

	var prompt := Label.new()
	prompt.text = "INVIO · CLICK — SALTA"
	prompt.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prompt.offset_left = -UIStyle.px(460.0)
	prompt.offset_right = -UIStyle.px(64.0)
	prompt.offset_top = -UIStyle.px(90.0)
	prompt.offset_bottom = -UIStyle.px(40.0)
	prompt.add_theme_font_override("font", NoirTokens.font(&"mono"))
	prompt.add_theme_font_size_override("font_size", UIStyle.fs(19))
	prompt.add_theme_color_override("font_color", NoirTokens.MUTED_TEXT)
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(prompt)

	_type_timer = Timer.new()
	_type_timer.one_shot = true
	add_child(_type_timer)
	_cursor_timer = Timer.new()
	_cursor_timer.wait_time = 0.5
	_cursor_timer.timeout.connect(_on_cursor_timeout)
	add_child(_cursor_timer)
	_cursor_timer.start()

	_run()


func _make_line_label(is_header: bool) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", NoirTokens.font(&"mono"))
	label.add_theme_font_size_override("font_size", UIStyle.fs(30))
	label.add_theme_color_override("font_color",
		NoirTokens.SIGNAL_AMBER if is_header else NoirTokens.PRIMARY_TEXT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(label)
	return label


func _refresh_active() -> void:
	if _active_label == null or not is_instance_valid(_active_label):
		return
	_active_label.text = _active_text + ("_" if _cursor_on else "")


func _on_cursor_timeout() -> void:
	if _done:
		return
	_cursor_on = not _cursor_on
	_refresh_active()


func _wait(seconds: float) -> void:
	if _type_timer == null:
		return
	_type_timer.wait_time = seconds
	_type_timer.start()
	await _type_timer.timeout


func _run() -> void:
	var header_done := false
	for line in LINES:
		if _done:
			return
		var is_header := false
		if not header_done and line.strip_edges() != "":
			is_header = true
			header_done = true
		_active_label = _make_line_label(is_header)
		_active_text = ""
		_refresh_active()
		for i in line.length():
			if _done:
				return
			_active_text = line.substr(0, i + 1)
			_refresh_active()
			await _wait(0.016)
			if _done:
				return
		_active_text = line
		_refresh_active()
		await _wait(0.3)
		if _done:
			return
	await _wait(0.6)
	if _done:
		return
	_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	_cursor_on = false
	if _type_timer != null:
		_type_timer.stop()
	if _cursor_timer != null:
		_cursor_timer.stop()
	if _active_label != null and is_instance_valid(_active_label):
		_active_label.text = _active_text
	finished.emit()
	if not suppress_transition:
		SceneTransition.go(GamePaths.SCENE_START_MENU, false)


func _input(event: InputEvent) -> void:
	if _done:
		return
	if Time.get_ticks_msec() - _start_msec < skip_grace_msec:
		return
	var is_key := event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo
	var is_click := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		is_click = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if is_key or is_click:
		get_viewport().set_input_as_handled()
		_finish()
