class_name TutorialOverlay
extends Control

# Overlay del walkthrough: oscura lo schermo lasciando un "buco" sul controllo
# reale dell'HUD, disegna la cornice evidenziata e un pannello informativo con
# tasto effettivo, avanzamento e pulsanti Indietro/Avanti/Salta/Chiudi.

const DIM := Color(0.02, 0.03, 0.03, 0.55)
const ACCENT := Color("#E6A33B")   # ambra piena: cornice ben visibile
const ACCENT_SOFT := Color(0.91, 0.64, 0.23, 0.35)

var manager: Node
var _panel: PanelContainer
var _progress: Label
var _title: Label
var _text: Label
var _key: Label
var _hole := Rect2()
var _update_t := 0.0
var _was_paused := false
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _pause_taken := false


func _ready() -> void:
	# Il tutorial gira anche a gioco in pausa (i suoi pulsanti devono rispondere).
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UIStyle.panel_style(0.97))
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	_progress = UIStyle.make_label("", 18, NoirTokens.TEXT, &"mono")
	box.add_child(_progress)
	_title = UIStyle.make_heading("", 34, ACCENT)
	box.add_child(_title)
	_text = UIStyle.make_label("", 25, NoirTokens.BIANCO)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(UIStyle.px(600.0), 0.0)
	box.add_child(_text)
	_key = UIStyle.make_label("", 27, NoirTokens.OCRA, &"mono_bold")
	box.add_child(_key)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	_add_button(row, "INDIETRO", "prev")
	_add_button(row, "AVANTI", "next")
	_add_button(row, "SALTA", "skip")
	_add_button(row, "CHIUDI", "close")


func _add_button(row: Container, text: String, method: String) -> void:
	var b := UIStyle.make_button(text)
	b.pressed.connect(func() -> void: manager.call(method))
	row.add_child(b)


func open_current() -> void:
	if not _pause_taken:
		_pause_taken = true
		_was_paused = get_tree().paused
		get_tree().paused = true
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	visible = true
	_update()


# Chiude l'overlay ripristinando pausa e cursore com'erano prima.
func dismiss() -> void:
	visible = false
	if not _pause_taken:
		return
	_pause_taken = false
	if not _was_paused:
		get_tree().paused = false
		Input.mouse_mode = _prev_mouse


func _exit_tree() -> void:
	dismiss()


func _process(delta: float) -> void:
	if not visible:
		return
	_update_t -= delta
	if _update_t <= 0.0:
		_update_t = 0.25
		_update()   # segue l'interfaccia che si muove (radar, pannelli...)


func _update() -> void:
	if manager == null:
		return
	var step: Dictionary = manager.call("current_step")
	_title.text = str(step.get("title", ""))
	_text.text = str(step.get("text", ""))
	_progress.text = "%d / %d" % [int(manager.get("index")) + 1, (manager.get("steps") as Array).size()]
	var hint: String = manager.call("key_hint", str(step.get("action", "")))
	_key.text = ("TASTO: " + hint) if hint != "" else ""
	_key.visible = hint != ""
	var target := _resolve(str(step.get("target", "")))
	if target != null and target.is_visible_in_tree():
		_hole = target.get_global_rect().grow(8.0)
	else:
		_hole = Rect2(size * 0.5 - Vector2(90.0, 55.0), Vector2(180.0, 110.0))
	_place_panel()
	queue_redraw()


# Bersagli stabili: prima il gruppo "tutorial_<chiave>" (sopravvive ai
# rinominamenti dell'HUD), poi il fallback per nome/proprietà.
func _resolve(key: String) -> Control:
	var by_group := get_tree().get_first_node_in_group("tutorial_" + key) as Control
	if by_group != null:
		return by_group
	var host := get_parent()
	match key:
		"ammo":
			return host.get("ammo_panel") as Control
		"party":
			return host.get("_party_panel") as Control
		"dive":
			return host.get("_dive_box") as Control
		"minimap":
			return host.find_child("MiniMap", true, false) as Control
	return null


func _place_panel() -> void:
	_panel.reset_size()
	var want := _panel.get_combined_minimum_size()
	var pos := Vector2(_hole.position.x, _hole.end.y + 16.0)
	if pos.y + want.y > size.y - 12.0:
		pos.y = _hole.position.y - want.y - 16.0
	pos.x = clampf(pos.x, 12.0, maxf(12.0, size.x - want.x - 12.0))
	pos.y = clampf(pos.y, 12.0, maxf(12.0, size.y - want.y - 12.0))
	_panel.position = pos


func _draw() -> void:
	# Quattro rettangoli scuri attorno al buco (l'HUD sotto resta visibile lì).
	draw_rect(Rect2(0.0, 0.0, size.x, _hole.position.y), DIM)
	draw_rect(Rect2(0.0, _hole.end.y, size.x, size.y - _hole.end.y), DIM)
	draw_rect(Rect2(0.0, _hole.position.y, _hole.position.x, _hole.size.y), DIM)
	draw_rect(Rect2(_hole.end.x, _hole.position.y, size.x - _hole.end.x, _hole.size.y), DIM)
	# Evidenziazione più chiara: alone morbido + cornice piena + angoli marcati.
	draw_rect(_hole.grow(6.0), ACCENT_SOFT, false, 7.0)
	draw_rect(_hole, ACCENT, false, 3.0)
	var c := 14.0
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var p: Vector2 = _hole.position + _hole.size * corner
		var sx := 1.0 if corner.x < 0.5 else -1.0
		var sy := 1.0 if corner.y < 0.5 else -1.0
		draw_line(p, p + Vector2(c * sx, 0), ACCENT, 4.0)
		draw_line(p, p + Vector2(0, c * sy), ACCENT, 4.0)
