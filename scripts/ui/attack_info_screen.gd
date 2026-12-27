class_name AttackInfoScreen
extends CanvasLayer

# Schermata che mette il gioco in pausa e spiega attacchi e abilita' di un avversario
# (qui Aldo Bellanca). Si chiude col bottone, F, Invio o Spazio e il gioco riprende.

signal closed

# Contenuti per personaggio: titolo, attacchi e abilita' (chiavi in locale/testi.csv)
const CONTENT := {
	&"aldo": {"title": "ATK_TITLE", "attacks": ["ATK_1", "ATK_2"], "abilities": ["ATK_3", "ATK_4", "ATK_5"]},
	&"lucio": {"title": "ATK_LUCIO_TITLE", "attacks": [], "abilities": ["ATK_LUCIO_1", "ATK_LUCIO_2", "ATK_LUCIO_3"]},
}

var opened_msec := 0
var kind: StringName = &"aldo"


static func open(host: Node, who: StringName = &"aldo") -> AttackInfoScreen:
	var screen := AttackInfoScreen.new()
	screen.kind = who
	host.get_tree().current_scene.add_child(screen)
	return screen


func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	opened_msec = Time.get_ticks_msec()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var dim := ColorRect.new()
	dim.color = Color(NoirTokens.NERO, 0.85)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(UIStyle.px(1040.0), 0.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = NoirTokens.NERO
	sb.border_color = NoirTokens.OCRA
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(NoirTokens.RADIUS)
	sb.set_content_margin_all(28.0)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(UIStyle.make_label(tr(CONTENT[kind]["title"]), 38, NoirTokens.OCRA, &"head"))
	box.add_child(HSeparator.new())
	if not (CONTENT[kind]["attacks"] as Array).is_empty():
		_section(box, "ATK_ATTACKS", CONTENT[kind]["attacks"], NoirTokens.BORDEAUX)
	_section(box, "ATK_ABILITIES", CONTENT[kind]["abilities"], NoirTokens.VERDE)
	var button := UIStyle.make_button(tr("ATK_CLOSE"))
	button.pressed.connect(_close)
	box.add_child(button)
	button.grab_focus()


func _section(box: VBoxContainer, header_key: String, keys: Array, color: Color) -> void:
	var header := UIStyle.make_label("▸  " + tr(header_key), 26, color, &"head")
	box.add_child(header)
	for k in keys:
		var l := UIStyle.make_label("•  " + tr(k), 23, NoirTokens.BIANCO)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 980.0
		box.add_child(l)


func _input(event: InputEvent) -> void:
	if Time.get_ticks_msec() - opened_msec < 400:
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("jump"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()
	queue_free()
