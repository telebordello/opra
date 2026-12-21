class_name NotificationPresenter
extends CanvasLayer

# Sistema notifiche unico (autoload UIFeedback): eventi di gioco in pannelli
# Noir coerenti con HUD/menu — vetro scuro, filetto colorato per tipo, testo
# pulito, entrata/uscita in dissolvenza. Sostituisce il vecchio presenter
# (melt per-lettera, schizzi di sangue, shake) e i testi-evento sparsi.
# Uso: UIFeedback.notify("testo", {"kind": "warn", "id": "x"}) — kind:
# info (ambra) | warn/danger (ossido) | story (verde acqua) | success.
# Opzioni legacy accettate: color (accento), duration, size, strong, blood.

const KIND_INFO := "info"
const KIND_WARN := "warn"
const KIND_DANGER := "danger"
const KIND_STORY := "story"
const KIND_SUCCESS := "success"
const MAX_VISIBLE := 3
const MAX_QUEUE := 6

var _box: VBoxContainer
var _queue: Array = []
var _active: Array = []


func _init() -> void:
	layer = 90


func _ready() -> void:
	_ensure_ui()


func _ensure_ui() -> void:
	if _box != null and is_instance_valid(_box):
		return
	_box = VBoxContainer.new()
	_box.name = "NotifyBox"
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_box.offset_left = -340.0
	_box.offset_right = 340.0
	_box.offset_top = UIStyle.px(64.0)
	_box.offset_bottom = UIStyle.px(64.0)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.add_theme_constant_override("separation", int(UIStyle.px(8.0)))
	add_child(_box)


func notify(text: String, opts: Dictionary = {}) -> void:
	_ensure_ui()
	if text.is_empty():
		return
	var kind := str(opts.get("kind", ""))
	if kind.is_empty():
		kind = KIND_WARN if bool(opts.get("blood", false)) else KIND_INFO
	var entry := {
		"text": text,
		"kind": kind,
		"color": opts.get("color", null),
		"duration": float(opts.get("duration", _kind_duration(kind))),
		"size": float(opts.get("size", 19.0)),
		"id": str(opts.get("id", "")),
	}
	if bool(opts.get("strong", false)):
		entry["duration"] = float(entry["duration"]) + 0.8
	var id := str(entry["id"])
	if id != "":
		for i in range(_active.size()):
			if str(_active[i]["id"]) == id:
				_kill_active(i)
				break
		for i in range(_queue.size()):
			if str(_queue[i]["id"]) == id:
				_queue.remove_at(i)
				break
	_queue.append(entry)
	while _queue.size() > MAX_QUEUE:
		var dropped := false
		for i in range(_queue.size()):
			if str(_queue[i]["kind"]) != KIND_STORY:
				_queue.remove_at(i)
				dropped = true
				break
		if not dropped:
			_queue.pop_front()
	_pump()


func notify_warn(text: String, id: String = "", duration: float = 0.0) -> void:
	var opts := {"kind": KIND_WARN, "id": id}
	if duration > 0.0:
		opts["duration"] = duration
	notify(text, opts)


func notify_story(text: String, id: String = "", duration: float = 0.0) -> void:
	var opts := {"kind": KIND_STORY, "id": id}
	if duration > 0.0:
		opts["duration"] = duration
	notify(text, opts)


func _kind_duration(kind: String) -> float:
	match kind:
		KIND_STORY: return 7.0
		KIND_WARN, KIND_DANGER: return 5.5
		_: return 4.5


func _kind_accent(entry: Dictionary) -> Color:
	if entry["color"] != null:
		return entry["color"]
	match str(entry["kind"]):
		KIND_WARN, KIND_DANGER: return NoirTokens.OXIDE_RED
		KIND_STORY, KIND_SUCCESS: return NoirTokens.FADED_TEAL
		_: return NoirTokens.SIGNAL_AMBER


func _pump() -> void:
	while _active.size() < MAX_VISIBLE and not _queue.is_empty():
		_spawn(_queue.pop_front())


func _kill_active(idx: int) -> void:
	var act: Dictionary = _active[idx]
	if act.get("tween") != null and is_instance_valid(act["tween"]):
		act["tween"].kill()
	if act.get("node") != null and is_instance_valid(act["node"]):
		act["node"].queue_free()
	_active.remove_at(idx)


func _spawn(entry: Dictionary) -> void:
	var accent := _kind_accent(entry)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.07, 0.08, 0.86)
	style.border_color = Color(accent.r, accent.g, accent.b, 0.38)
	style.border_width_left = 3
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(2)
	style.content_margin_left = UIStyle.px(14.0)
	style.content_margin_right = UIStyle.px(16.0)
	style.content_margin_top = UIStyle.px(9.0)
	style.content_margin_bottom = UIStyle.px(10.0)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0.0, 2.0)
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", int(UIStyle.px(10.0)))
	panel.add_child(row)
	var diamond := Label.new()
	diamond.text = "◆"
	diamond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diamond.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	diamond.add_theme_font_override("font", NoirTokens.font(&"head"))
	diamond.add_theme_font_size_override("font_size", UIStyle.fs(13))
	diamond.add_theme_color_override("font_color", accent)
	row.add_child(diamond)
	var label := Label.new()
	label.text = str(entry["text"])
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var text_w := clampf(float(str(entry["text"]).length()) * UIStyle.fs(19) * 0.52, UIStyle.px(170.0), UIStyle.px(460.0))
	label.custom_minimum_size.x = text_w
	label.add_theme_font_override("font", NoirTokens.font(&"head", 1))
	label.add_theme_font_size_override("font_size", UIStyle.fs(int(entry["size"])))
	label.add_theme_color_override("font_color", NoirTokens.PRIMARY_TEXT)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.06, 0.9))
	label.add_theme_constant_override("outline_size", int(UIStyle.px(4.0)))
	row.add_child(label)
	_box.add_child(panel)
	var id := str(entry["id"])
	if id == "":
		id = "n%d" % Time.get_ticks_msec()
	var act := {"id": id, "node": panel, "tween": null, "entry": entry}
	_active.append(act)
	var tween := panel.create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_method(_anim_pop.bind(panel), 0.0, 1.0, 0.18)
	tween.tween_property(panel, "modulate:a", 1.0, 0.22)
	tween.set_parallel(false)
	tween.tween_interval(float(entry["duration"]))
	tween.set_parallel(true)
	tween.tween_property(panel, "modulate:a", 0.0, 0.35)
	tween.set_parallel(false)
	tween.tween_callback(_on_finished.bind(panel))
	act["tween"] = tween
	panel.modulate.a = 0.0


func _on_finished(panel: PanelContainer) -> void:
	for i in range(_active.size()):
		if _active[i].get("node") == panel:
			_active.remove_at(i)
			break
	if is_instance_valid(panel):
		panel.queue_free()
	_pump()


func _anim_pop(t: float, node: Control) -> void:
	if not is_instance_valid(node):
		return
	node.pivot_offset = node.size * 0.5
	node.scale = Vector2.ONE * lerpf(0.97, 1.0, t)
