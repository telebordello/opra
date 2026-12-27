class_name DialogueBox
extends CanvasLayer

# L'UNICO pannello di dialogo del gioco, in stile film/didascalia: testo giallo
# su fondo nero, compare in dissolvenza e sparisce in dissolvenza, testo intero
# subito (niente typewriter). Tre modi d'uso (stesso aspetto e stessa posizione):
#  - open(nome, righe, player): dialogo con un personaggio. Il giocatore e' fermo, F / Invio /
#    click passano alla riga successiva. Alla fine emette "closed".
#  - show_caption(nome, testo, durata): didascalia che non blocca nulla e sparisce da sola
#    dopo un tempo di lettura proporzionato alla lunghezza (minimo 3 s).
#  - present(nome, testo) + set_choices(opzioni, callback) + hide_box(): dialoghi a scelte
#    pilotati da un'altra classe (missioni narrative). Resta finche' non si chiama hide_box().

signal closed

const FILM_YELLOW := Color(0.98, 0.82, 0.28)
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
		var host_node: Node = host.get_tree().current_scene
		if host_node == null:
			host_node = host.get_tree().root
		host_node.add_child(box)
	return box


func _ready() -> void:
	layer = 115   # sopra il passaggio VHS (110): il testo resta netto, niente sdoppiamenti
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
	var film_bg := StyleBoxFlat.new()
	film_bg.bg_color = Color(0.0, 0.0, 0.0, 0.82)
	film_bg.set_corner_radius_all(4)
	film_bg.content_margin_left = UIStyle.px(18.0)
	film_bg.content_margin_right = UIStyle.px(18.0)
	film_bg.content_margin_top = UIStyle.px(12.0)
	film_bg.content_margin_bottom = UIStyle.px(10.0)
	panel.add_theme_stylebox_override("panel", film_bg)
	panel.visible = false
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UIStyle.fs(10))
	panel.add_child(box)
	# NB: make_label applica gia' UIStyle.fs(): qui i numeri sono "grezzi".
	name_label = UIStyle.make_label("", 25, NoirTokens.SODIO, &"head")
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	# Stile terminale: nome in mono ambra, come un prompt.
	name_label.add_theme_font_override("font", NoirTokens.font(&"mono"))
	name_label.add_theme_font_size_override("font_size", UIStyle.fs(30))
	box.add_child(name_label)
	separator = UIStyle.separator()
	box.add_child(separator)
	text_label = UIStyle.make_label("", 25, FILM_YELLOW)
	text_label.add_theme_font_override("font", NoirTokens.font(&"mono"))
	text_label.add_theme_font_size_override("font_size", UIStyle.fs(30))
	text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.add_theme_constant_override("line_spacing", 6)
	text_label.add_theme_color_override("font_outline_color", Color.BLACK)
	text_label.add_theme_constant_override("outline_size", UIStyle.fs(8))
	text_label.custom_minimum_size.y = UIStyle.px(64.0)
	box.add_child(text_label)
	choices_box = VBoxContainer.new()
	choices_box.add_theme_constant_override("separation", UIStyle.fs(8))
	box.add_child(choices_box)
	hint_label = UIStyle.make_label("INVIO · CLICK ▸", 16, NoirTokens.TEXT_FAINT, &"head")
	hint_label.add_theme_font_override("font", NoirTokens.font(&"mono"))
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
	# Tempo di lettura vero: mai meno di 3 s, proporzionato alla lunghezza.
	var total := maxf(hold, clampf(float(text.length()) * 0.05, 3.0, 9.0))
	fade_tween = create_tween()
	fade_tween.set_ignore_time_scale(true)
	fade_tween.tween_interval(total)
	fade_tween.tween_callback(_fade_out)


# --- Dialogo a scelte pilotato dall'esterno ---
func present(who: String, text: String) -> void:
	_prepare(who, false)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_type(text)


# Mostra bottoni di scelta; callback(index) viene chiamato alla pressione
func set_choices(options: Array, callback: Callable) -> void:
	_clear_choices()
	for i in options.size():
		var b := Button.new()
		b.text = "> " + str(options[i])
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(0.0, UIStyle.px(40.0))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_override("font", NoirTokens.font(&"mono"))
		b.add_theme_font_size_override("font_size", UIStyle.fs(28))
		b.add_theme_color_override("font_color", Color(FILM_YELLOW, 0.72))
		b.add_theme_color_override("font_hover_color", FILM_YELLOW)
		b.add_theme_color_override("font_focus_color", FILM_YELLOW)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		var band := StyleBoxFlat.new()
		band.bg_color = Color(0.0, 0.0, 0.0, 0.55)
		band.content_margin_left = UIStyle.px(10.0)
		band.content_margin_right = UIStyle.px(10.0)
		var focus_band := band.duplicate() as StyleBoxFlat
		focus_band.border_width_left = 2
		focus_band.border_color = FILM_YELLOW
		b.add_theme_stylebox_override("hover", band)
		b.add_theme_stylebox_override("pressed", band)
		b.add_theme_stylebox_override("focus", focus_band)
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
	separator.visible = false   # stile film: niente separatori
	hint_label.visible = show_hint
	panel.visible = true
	panel.modulate.a = 0.0
	fade_tween = create_tween()
	fade_tween.set_ignore_time_scale(true)
	fade_tween.tween_property(panel, "modulate:a", 1.0, 0.18)


func _fade_out() -> void:
	fade_tween = create_tween()
	fade_tween.set_ignore_time_scale(true)
	fade_tween.tween_property(panel, "modulate:a", 0.0, 0.3)
	fade_tween.tween_callback(hide_box)


# Testo intero subito leggibile (niente typewriter): il progresso di scrittura
# non e' piu' legato al time_scale e nulla sparisce a meta' frase.
func _type(text: String) -> void:
	text_label.text = text
	text_label.visible_characters = -1
	typing = false


func _clear_choices() -> void:
	for c in choices_box.get_children():
		choices_box.remove_child(c)
		c.queue_free()


func _finish_typing() -> void:
	typing = false
	text_label.visible_characters = -1


# Rivela subito la riga al pilot esterno (manager dialoghi): F avanza.
func complete_typing() -> void:
	if typing:
		_finish_typing()


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	var press := event.is_action_pressed("interact") or event.is_action_pressed("ui_accept")
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press = true
	if not press:
		return
	get_viewport().set_input_as_handled()
	if index + 1 < lines.size():
		index += 1
		_start_line()
	else:
		_close()


func _close() -> void:
	is_open = false
	blocking = false
	_fade_out()
	npc_voice.stop()
	closed_msec = Time.get_ticks_msec()
	if is_instance_valid(player):
		player.process_mode = Node.PROCESS_MODE_INHERIT
	closed.emit()
