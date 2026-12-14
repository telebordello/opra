class_name DialogueBox
extends CanvasLayer

# L'UNICO pannello di dialogo del gioco: nome in alto, testo che si scrive man mano, eventuali
# scelte sotto. Tre modi d'uso (tutti con lo stesso aspetto e la stessa posizione):
#  - open(nome, righe, player): dialogo con un personaggio. Il giocatore e' fermo, F / Invio /
#    click completano la riga e passano alla successiva. Alla fine emette "closed".
#  - show_caption(nome, testo, durata): didascalia che non blocca nulla e sparisce da sola
#    (battute del protagonista, notiziario...). Il nome puo' essere "".
#  - present(nome, testo) + set_choices(opzioni, callback) + hide_box(): dialoghi a scelte
#    pilotati da un'altra classe (missioni narrative). Resta finche' non si chiama hide_box().

signal closed

const CHARS_PER_SEC := 38.0
const SIDE_MARGIN := 180.0
const BOTTOM_MARGIN := 150.0   # lascia libera la parte bassa dell'HUD (vita, munizioni)

static var is_open := false   # true durante un dialogo "bloccante" (open)

var panel: PanelContainer
var name_label: Label
var separator: HSeparator
var text_label: Label
var choices_box: VBoxContainer
var hint_label: Label
var npc_voice: AudioStreamPlayer
var npc_voice_dir := ""
var lines: Array = []
var index := 0
var shown := 0.0
var typing := false
var blocking := false
var closed_msec := -10000
var player: Player
var fade_tween: Tween


static func get_box(host: Node) -> DialogueBox:
	var box := host.get_tree().get_first_node_in_group("dialogue_box") as DialogueBox
	if box == null:
		box = DialogueBox.new()
		host.get_tree().current_scene.add_child(box)
	return box


func _ready() -> void:
	layer = 60
	add_to_group("dialogue_box")
	npc_voice = AudioStreamPlayer.new()
	npc_voice.bus = GameSettings.BUS_SFX
	add_child(npc_voice)
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = UIStyle.px(SIDE_MARGIN)
	panel.offset_right = -UIStyle.px(SIDE_MARGIN)
	panel.offset_top = -UIStyle.px(BOTTOM_MARGIN)
	panel.offset_bottom = -UIStyle.px(BOTTOM_MARGIN)
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(0.9))
	panel.visible = false
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UIStyle.fs(10))
	panel.add_child(box)
	name_label = UIStyle.make_label("", UIStyle.fs(26), GameStyle.OCRA, &"head")
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(name_label)
	separator = UIStyle.separator()
	box.add_child(separator)
	text_label = UIStyle.make_label("", UIStyle.fs(26), GameStyle.BIANCO)
	text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.custom_minimum_size.y = UIStyle.px(64.0)
	box.add_child(text_label)
	choices_box = VBoxContainer.new()
	choices_box.add_theme_constant_override("separation", UIStyle.fs(8))
	box.add_child(choices_box)
	hint_label = UIStyle.make_label("F  ▸", UIStyle.fs(16), Color(GameStyle.BIANCO, 0.5))
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(hint_label)


# --- Dialogo con un personaggio (bloccante) ---
func open(who: String, texts: Array, p: Player, voice_dir: String = "") -> void:
	player = p
	npc_voice_dir = voice_dir
	lines = texts
	index = 0
	is_open = true
	blocking = true
	p.ui.hide_prompt()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	_prepare(who, true)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_start_line()


func _start_line() -> void:
	_type(str(lines[index]))
	var line_path := GamePaths.random_voice_in(npc_voice_dir) if npc_voice_dir != "" else ""
	npc_voice.stream = GamePaths.load_sfx(line_path) if line_path != "" else null
	if npc_voice.stream != null:
		npc_voice.play()


# --- Didascalia che non blocca nulla ---
func show_caption(who: String, text: String, hold: float = 3.0) -> void:
	if is_open:
		return   # un dialogo in corso ha la precedenza
	_prepare(who, false)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_type(text)
	fade_tween = create_tween()
	fade_tween.set_ignore_time_scale(true)
	fade_tween.tween_interval(float(text.length()) / CHARS_PER_SEC + hold)
	fade_tween.tween_callback(hide_box)


# --- Dialogo a scelte pilotato dall'esterno ---
func present(who: String, text: String) -> void:
	_prepare(who, false)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_type(text)


# Mostra bottoni di scelta; callback(index) viene chiamato alla pressione
func set_choices(options: Array, callback: Callable) -> void:
	_clear_choices()
	for i in options.size():
		var b := UIStyle.make_button(str(options[i]))
		b.custom_minimum_size = Vector2(0.0, UIStyle.px(46.0))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(callback.bind(i))
		choices_box.add_child(b)
	if choices_box.get_child_count() > 0:
		(choices_box.get_child(0) as Button).grab_focus()


func hide_box() -> void:
	if fade_tween != null and fade_tween.is_valid():
		fade_tween.kill()
	typing = false
	panel.visible = false
	_clear_choices()


func _prepare(who: String, show_hint: bool) -> void:
	if fade_tween != null and fade_tween.is_valid():
		fade_tween.kill()
	_clear_choices()
	name_label.text = who
	name_label.visible = who != ""
	separator.visible = who != ""
	hint_label.visible = show_hint
	panel.modulate.a = 1.0
	panel.visible = true


func _type(text: String) -> void:
	text_label.text = text
	text_label.visible_characters = 0
	shown = 0.0
	typing = true


func _clear_choices() -> void:
	for c in choices_box.get_children():
		choices_box.remove_child(c)
		c.queue_free()


func _process(delta: float) -> void:
	if not typing:
		return
	shown += delta * CHARS_PER_SEC
	if int(shown) >= text_label.text.length():
		_finish_typing()
	else:
		text_label.visible_characters = int(shown)


func _finish_typing() -> void:
	typing = false
	text_label.visible_characters = -1


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	var press := event.is_action_pressed("interact") or event.is_action_pressed("ui_accept")
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press = true
	if not press:
		return
	get_viewport().set_input_as_handled()
	if typing:
		_finish_typing()
	elif index + 1 < lines.size():
		index += 1
		_start_line()
	else:
		_close()


func _close() -> void:
	is_open = false
	blocking = false
	panel.visible = false
	npc_voice.stop()
	closed_msec = Time.get_ticks_msec()
	if is_instance_valid(player):
		player.process_mode = Node.PROCESS_MODE_INHERIT
	closed.emit()
