class_name TouchControls
extends CanvasLayer

# Controlli touch per Android: joystick a sinistra (flottante), sguardo trascinando
# a destra, pulsanti per tutte le azioni. Usa le stesse azioni della tastiera
# (move_*, jump, shoot, ...), quindi il resto del gioco non cambia.

const LOOK_SENS := 0.0042
const JOY_RADIUS := 130.0
const ALPHA := 0.55

var player: Player
var pad: Control
var size_px := Vector2(1920, 1080)
var buttons: Array[Dictionary] = []
var fingers := {}              # indice dito -> {"kind": ..., ...}
var joy_finger := -1
var joy_origin := Vector2.ZERO
var joy_pos := Vector2.ZERO
var look_finger := -1
var toggles := {}              # azione -> bool (corri / accovacciati)
var font: Font
var insets := Vector4.ZERO     # margini sicuri (notch, angoli arrotondati): sinistra, alto, destra, basso
var joy_home := Vector2(150, 650)
var radar_rect := Rect2()      # area della minimappa (basso a sinistra): non avvia lo joystick


static func is_mobile() -> bool:
	return OS.has_feature("mobile")


# Margini (in pixel dello schermo di gioco) da lasciare liberi per notch e angoli arrotondati.
# Vector4(sinistra, alto, destra, basso). Fuori da mobile, o se non si sa, e' tutto zero.
static func safe_insets(view_size: Vector2) -> Vector4:
	if not is_mobile():
		return Vector4.ZERO
	var win := Vector2(DisplayServer.window_get_size())
	if win.x <= 0.0 or win.y <= 0.0:
		return Vector4.ZERO
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var k := Vector2(view_size.x / win.x, view_size.y / win.y)
	var left := clampf(safe.position.x * k.x, 0.0, 140.0)
	var top := clampf(safe.position.y * k.y, 0.0, 80.0)
	var right := clampf((win.x - safe.end.x) * k.x, 0.0, 140.0)
	var bottom := clampf((win.y - safe.end.y) * k.y, 0.0, 80.0)
	return Vector4(left, top, right, bottom)


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = NoirTokens.font()
	# Su touch lo sparo viene SOLO dal pulsante (il tocco emulato come mouse non deve sparare)
	InputMap.action_erase_events("shoot")
	for a in ["move_forward", "move_back", "move_left", "move_right"]:
		InputMap.action_set_deadzone(a, 0.12)
	pad = Control.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.draw.connect(_draw_pad)
	add_child(pad)
	get_viewport().size_changed.connect(_layout)
	_layout()
	var pm := player.get_parent().get_node_or_null("PauseMenu")
	if pm != null:
		pm.visibility_changed.connect(func(): visible = not pm.visible)


func _layout() -> void:
	size_px = get_viewport().get_visible_rect().size
	insets = safe_insets(size_px)
	# bordi utili dello schermo (dentro i margini sicuri)
	var l := insets.x
	var t := insets.y
	var r := size_px.x - insets.z
	var b := size_px.y - insets.w
	# Minimappa in alto a sinistra (come il layout desktop); joystick in basso.
	radar_rect = Rect2(
		MiniMap.RADAR_MARGIN + insets.x,
		MiniMap.RADAR_MARGIN + insets.y,
		MiniMap.DIAMETER,
		MiniMap.DIAMETER
	)
	joy_home = Vector2(l + 150.0, b - 430.0)
	buttons.clear()
	# id, etichetta, centro, raggio, modo (hold/tap/toggle/pause), azione
	# Basso a destra: azioni di combattimento. Alto a destra: servizio (nessun testo dell'HUD sta li').
	# Corri/accovacciati a destra dello joystick, fuori dalla minimappa.
	_add("shoot", "TOUCH_SHOOT", Vector2(r - 200, b - 210), 105, "hold", "shoot")
	_add("jump", "TOUCH_JUMP", Vector2(r - 440, b - 130), 72, "hold", "jump")
	_add("reload", "TOUCH_RELOAD", Vector2(r - 400, b - 330), 62, "tap", "reload")
	_add("zoom", "TOUCH_ZOOM", Vector2(r - 200, b - 440), 58, "hold", "zoom")
	_add("melee", "TOUCH_MELEE", Vector2(r - 590, b - 220), 52, "tap", "melee")
	_add("sprint", "TOUCH_SPRINT", Vector2(l + 392, b - 140), 58, "toggle", "sprint")
	_add("crouch", "TOUCH_CROUCH", Vector2(l + 392, b - 292), 58, "toggle", "crouch")
	_add("drink", "TOUCH_DRINK", Vector2(r - 90, t + 200), 58, "tap", "drink")
	_add("smoke", "TOUCH_SMOKE", Vector2(r - 230, t + 200), 58, "tap", "smoke")
	_add("phone", "TOUCH_PHONE", Vector2(r - 230, t + 70), 52, "tap", "phone")
	_add("map", "TOUCH_MAP", Vector2(r - 510, t + 70), 52, "tap", "map")
	_add("interact", "TOUCH_INTERACT", Vector2(r - 510, t + 200), 52, "tap", "interact")
	_add("back", "TOUCH_BACK", Vector2(r - 370, t + 200), 52, "hold", "look_back")
	_add("pause", "II", Vector2(r - 90, t + 70), 52, "pause", "")
	pad.queue_redraw()


func _add(id: String, label: String, c: Vector2, r: float, mode: String, action: String) -> void:
	buttons.append({"id": id, "label": label, "c": c, "r": r, "mode": mode, "action": action, "down": false})


func _input(event: InputEvent) -> void:
	if get_tree().paused or player == null or player.is_dead:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touch_down(t.index, t.position)
		else:
			_touch_up(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touch_drag(d.index, d.position, d.relative)


func _touch_down(idx: int, pos: Vector2) -> void:
	for b in buttons:
		if pos.distance_to(b["c"]) <= float(b["r"]) * 1.2:
			if player.phone_out and b["id"] != "phone" and b["id"] != "pause":
				return
			fingers[idx] = {"kind": "button", "id": b["id"]}
			_press_button(b)
			get_viewport().set_input_as_handled()
			return
	if player.phone_out:
		return  # il telefono e' aperto: i tocchi vanno ai pulsanti dell'app
	if pos.x < size_px.x * 0.38 and pos.y > size_px.y * 0.2 and not radar_rect.has_point(pos) and joy_finger == -1:
		joy_finger = idx
		joy_origin = pos
		joy_pos = pos
		fingers[idx] = {"kind": "joy"}
	elif pos.x >= size_px.x * 0.38 and look_finger == -1:
		look_finger = idx
		fingers[idx] = {"kind": "look"}
	pad.queue_redraw()


func _touch_drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	if not fingers.has(idx):
		return
	match fingers[idx]["kind"]:
		"joy":
			joy_pos = pos
			var off := (joy_pos - joy_origin).limit_length(JOY_RADIUS)
			joy_pos = joy_origin + off
			_set_move(off / JOY_RADIUS)
			pad.queue_redraw()
		"look":
			player.touch_look(rel * LOOK_SENS)


func _touch_up(idx: int) -> void:
	if not fingers.has(idx):
		return
	var f: Dictionary = fingers[idx]
	fingers.erase(idx)
	match f["kind"]:
		"joy":
			joy_finger = -1
			_set_move(Vector2.ZERO)
		"look":
			look_finger = -1
		"button":
			for b in buttons:
				if b["id"] == f["id"] and b["mode"] == "hold":
					b["down"] = false
					Input.action_release(b["action"])
	pad.queue_redraw()


func _set_move(v: Vector2) -> void:
	_axis("move_right", maxf(v.x, 0.0))
	_axis("move_left", maxf(-v.x, 0.0))
	_axis("move_back", maxf(v.y, 0.0))
	_axis("move_forward", maxf(-v.y, 0.0))


func _axis(action: String, strength: float) -> void:
	if strength > 0.0:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


func _press_button(b: Dictionary) -> void:
	# Il telefono non ha un'azione nell'InputMap: si apre/chiude direttamente.
	if b["id"] == "phone":
		if player != null:
			player.toggle_phone()
		pad.queue_redraw()
		return
	var action: String = b["action"]
	match b["mode"]:
		"hold":
			b["down"] = true
			Input.action_press(action)
		"tap":
			Input.action_press(action)
			get_tree().create_timer(0.12, true, false, true).timeout.connect(func(): Input.action_release(action))
		"toggle":
			b["down"] = not b["down"]
			if b["down"]:
				Input.action_press(action)
			else:
				Input.action_release(action)
		"pause":
			_send_cancel()
	pad.queue_redraw()


# Il menu di pausa si apre/chiude con ui_cancel: lo simulo (vale anche per il tasto Indietro di Android)
func _send_cancel() -> void:
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = "ui_cancel"
	up.pressed = false
	Input.parse_input_event(up)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and player != null and not player.is_dead:
		_send_cancel()


func _exit_tree() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "shoot", "sprint", "crouch", "interact", "zoom"]:
		Input.action_release(a)


func _draw_pad() -> void:
	if player == null:
		return
	if not player.phone_out:
		# Joystick: base fissa tenue quando non si tocca, flottante quando attivo
		var base := joy_origin if joy_finger != -1 else joy_home
		var knob := joy_pos if joy_finger != -1 else base
		pad.draw_circle(base, JOY_RADIUS, Color(NoirTokens.PANEL, 0.35))
		pad.draw_arc(base, JOY_RADIUS, 0.0, TAU, 48, Color(NoirTokens.OCRA, ALPHA), 2.0)
		pad.draw_circle(knob, 52.0, Color(NoirTokens.OCRA, 0.45))
	for b in buttons:
		if player.phone_out and b["id"] != "phone" and b["id"] != "pause":
			continue
		var c: Vector2 = b["c"]
		var r: float = b["r"]
		var on: bool = b["down"]
		pad.draw_circle(c, r, Color(NoirTokens.BORDEAUX if on else NoirTokens.NERO, 0.7 if on else 0.5))
		pad.draw_arc(c, r, 0.0, TAU, 40, Color(NoirTokens.OCRA, ALPHA + 0.3), 2.0)
		var label: String = tr(b["label"])
		if b["id"] == "phone" and player.phone_out:
			label = tr("TOUCH_EXIT")
		var fs := 22 if r < 80.0 else 28
		var sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		pad.draw_string(font, c + Vector2(-sz.x / 2.0, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(NoirTokens.BONE, 0.95))
