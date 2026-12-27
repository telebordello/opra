class_name SandrineInvestigationUI
extends CanvasLayer

## Interfaccia del computer del garage: elenco profili a sinistra, indizi e
## dettaglio del profilo a destra. Il giocatore marca i candidati e verifica.
## Generalizzabile: configure() accetta qualsiasi caso nello stesso formato
## di story/investigation/sandrine_case.json.

signal solved
signal closed

var _data: Dictionary = {}
var _clues: Array = []
var _profiles: Array = []
var _selected: Dictionary = {}
var _rows: Array[Button] = []
var _detail: Label
var _feedback: Label
var _verify_button: Button
var _done := false


func configure(data: Dictionary) -> void:
	_data = data
	var clues_value: Variant = data.get("clues", [])
	_clues = clues_value if clues_value is Array else []
	var profiles_value: Variant = data.get("profiles", [])
	_profiles = profiles_value if profiles_value is Array else []


# Un profilo corrisponde quando soddisfa TUTTI gli indizi.
static func matches(profile: Dictionary, clues: Array) -> bool:
	for clue_value: Variant in clues:
		if not (clue_value is Dictionary):
			continue
		var clue: Dictionary = clue_value
		var field := str(clue.get("field", ""))
		var op := str(clue.get("op", "eq"))
		var expected: Variant = clue.get("value")
		var actual: Variant = profile.get(field)
		match op:
			"range":
				if not (expected is Array) or (expected as Array).size() < 2:
					return false
				var n := float(actual)
				if n < float((expected as Array)[0]) or n > float((expected as Array)[1]):
					return false
			"in":
				if not (expected is Array) or not (expected as Array).has(actual):
					return false
			_:
				if str(actual) != str(expected):
					return false
	return true


static func matching_indices(profiles: Array, clues: Array) -> Array[int]:
	var out: Array[int] = []
	for i in range(profiles.size()):
		if profiles[i] is Dictionary and matches(profiles[i], clues):
			out.append(i)
	return out


func _ready() -> void:
	layer = 120
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(0.98))
	panel.custom_minimum_size = Vector2(UIStyle.px(1180.0), UIStyle.px(760.0))
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(UIStyle.px(28.0)))
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", int(UIStyle.px(12.0)))
	margin.add_child(col)

	col.add_child(UIStyle.make_heading(str(_data.get("title", "TERMINALE")), 40, NoirTokens.OCRA))
	var brief := UIStyle.make_label(str(_data.get("brief", "")), 24, NoirTokens.TEXT)
	brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(brief)
	col.add_child(UIStyle.separator())

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", int(UIStyle.px(24.0)))
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", int(UIStyle.px(8.0)))
	body.add_child(left)
	left.add_child(UIStyle.make_label("PROFILI RACCOLTI", 26, NoirTokens.SODIO, &"head"))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(UIStyle.px(560.0), UIStyle.px(430.0))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", int(UIStyle.px(6.0)))
	scroll.add_child(rows)
	for i in range(_profiles.size()):
		var b := UIStyle.make_button(_row_text(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_toggle.bind(i))
		rows.add_child(b)
		_rows.append(b)

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = UIStyle.px(520.0)
	right.add_theme_constant_override("separation", int(UIStyle.px(8.0)))
	body.add_child(right)
	right.add_child(UIStyle.make_label("INFORMAZIONI NOTE", 26, NoirTokens.SODIO, &"head"))
	for clue_value: Variant in _clues:
		if clue_value is Dictionary:
			right.add_child(UIStyle.make_label("· " + str((clue_value as Dictionary).get("text", "")), 23, NoirTokens.BIANCO))
	right.add_child(UIStyle.separator())
	right.add_child(UIStyle.make_label("DETTAGLIO PROFILO", 26, NoirTokens.SODIO, &"head"))
	_detail = UIStyle.make_label("Seleziona un profilo dall'elenco.", 22, NoirTokens.TEXT)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size = Vector2(0.0, UIStyle.px(240.0))
	right.add_child(_detail)

	_feedback = UIStyle.make_label("", 24, NoirTokens.OCRA)
	col.add_child(_feedback)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", int(UIStyle.px(12.0)))
	col.add_child(actions)
	_verify_button = UIStyle.make_button("VERIFICA CORRISPONDENZE")
	_verify_button.pressed.connect(_verify)
	actions.add_child(_verify_button)
	var close_button := UIStyle.make_button("CHIUDI")
	close_button.pressed.connect(_close)
	actions.add_child(close_button)


func _row_text(i: int) -> String:
	var value: Variant = _profiles[i] if i >= 0 and i < _profiles.size() else {}
	var p: Dictionary = value if value is Dictionary else {}
	var mark := "[✓] " if _selected.has(i) else "[ ] "
	return mark + str(p.get("nome", "?")) + "  ·  " + str(int(p.get("eta", 0))) + " anni  ·  " + str(p.get("nazionalita", "?"))


func _toggle(i: int) -> void:
	if _done:
		return
	if _selected.has(i):
		_selected.erase(i)
	else:
		_selected[i] = true
	if i >= 0 and i < _rows.size():
		_rows[i].text = _row_text(i)
	_show_detail(i)


func _show_detail(i: int) -> void:
	if i < 0 or i >= _profiles.size():
		return
	var value: Variant = _profiles[i]
	var p: Dictionary = value if value is Dictionary else {}
	var lines: Array[String] = []
	for key: String in ["nome", "eta", "nazionalita", "capelli", "occhi", "professione", "ultimo_avvistamento"]:
		lines.append("%s: %s" % [key.replace("_", " ").to_upper(), str(p.get(key, "-"))])
	_detail.text = "\n".join(lines)


func _verify() -> void:
	if _done:
		return
	var matching := matching_indices(_profiles, _clues)
	var chosen: Array = _selected.keys()
	chosen.sort()
	var ok := chosen.size() == matching.size()
	if ok:
		for i: Variant in chosen:
			if not matching.has(int(i)):
				ok = false
				break
	if ok:
		_done = true
		if _verify_button != null:
			_verify_button.disabled = true
		_feedback.text = "CORRISPONDENZA CONFERMATA · PROFILI AGGANCIATI: %d" % matching.size()
		_feedback.add_theme_color_override("font_color", NoirTokens.SODIO)
		AudioDirector.play("res://assets/audio/su_evento/sandrine_notification.wav", -2.0)
		await get_tree().create_timer(0.9, true, false, true).timeout
		if not is_inside_tree() or is_queued_for_deletion():
			return
		solved.emit()
		_close()
	else:
		_feedback.text = "QUALCOSA NON TORNA. Rileggi gli indizi e riprova."
		_feedback.add_theme_color_override("font_color", Color(0.76, 0.33, 0.29))
		AudioDirector.play(GamePaths.SFX_CASH_FAIL, -4.0)


func _close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
