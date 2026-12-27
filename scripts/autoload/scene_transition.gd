extends CanvasLayer

# Transizioni tra scene: dissolvenza e schermata di caricamento (barra + consigli).
# Uso: SceneTransition.go(percorso)  oppure  SceneTransition.go(percorso, true) con caricamento.

const TIPS := [&"TIP_1", &"TIP_2", &"TIP_3", &"TIP_4", &"TIP_5", &"TIP_6", &"TIP_7", &"TIP_8"]

var fade: ColorRect
var burn: ShaderMaterial

# "Pixel burn": lo schermo si copre a blocchi casuali con un bordo rosa che brucia, poi si scopre allo stesso modo
const BURN_SHADER := """
shader_type canvas_item;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 base_color : source_color = vec4(0.102, 0.102, 0.102, 1.0);
uniform vec4 edge_color : source_color = vec4(0.788, 0.565, 0.231, 1.0);
uniform float block = 28.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 cell = floor(FRAGCOORD.xy / block);
	float n = hash(cell + vec2(17.0, 31.0)) * 0.85 + (cell.y / 60.0) * 0.15;
	float edge = progress * 1.2 - n;
	if (progress <= 0.001 || edge < 0.0) discard;
	COLOR = edge < 0.12 ? mix(edge_color, vec4(0.478, 0.333, 0.439, 1.0), clamp(progress, 0.0, 1.0)) : base_color;
}
"""
var loading_box: Control
var loading_title: Label
var loading_tip: Label
var loading_bar: ProgressBar
var busy := false
var dots_time := 0.0
var continue_label: Label
var waiting_key := false
signal any_key


func _ready() -> void:
	# Font cattivo per TUTTO il gioco (anche i testi senza override)
	ThemeDB.get_default_theme().default_font = NoirTokens.font()
	ThemeDB.fallback_font = NoirTokens.font()
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	fade = ColorRect.new()
	var shader := Shader.new()
	shader.code = BURN_SHADER
	burn = ShaderMaterial.new()
	burn.shader = shader
	burn.set_shader_parameter("progress", 0.0)
	fade.material = burn
	fade.color = Color.WHITE
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)

	loading_box = Control.new()
	loading_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loading_box.visible = false
	fade.add_child(loading_box)

	loading_title = UIStyle.make_label(tr("LOAD_TITLE") + "...", 56, NoirTokens.BONE)
	loading_title.set_anchors_preset(Control.PRESET_CENTER)
	loading_title.offset_left = -400.0
	loading_title.offset_right = 400.0
	loading_title.offset_top = -80.0
	loading_title.offset_bottom = -10.0
	loading_box.add_child(loading_title)
	Bleed.attach(loading_title, NoirTokens.BLOOD, 12, true, 100.0)

	loading_bar = ProgressBar.new()
	loading_bar.show_percentage = false
	loading_bar.set_anchors_preset(Control.PRESET_CENTER)
	loading_bar.offset_left = -300.0
	loading_bar.offset_right = 300.0
	loading_bar.offset_top = 20.0
	loading_bar.offset_bottom = 38.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = NoirTokens.PEACH
	var back := StyleBoxFlat.new()
	back.bg_color = NoirTokens.INK.lightened(0.15)
	back.border_color = NoirTokens.OCRA
	back.set_border_width_all(2)
	loading_bar.add_theme_stylebox_override("fill", fill)
	loading_bar.add_theme_stylebox_override("background", back)
	loading_bar.max_value = 1.0
	loading_box.add_child(loading_bar)

	loading_tip = UIStyle.make_label("", 24, Color(NoirTokens.BIANCO, 0.75))
	loading_tip.set_anchors_preset(Control.PRESET_CENTER)
	loading_tip.offset_left = -500.0
	loading_tip.offset_right = 500.0
	loading_tip.offset_top = 70.0
	loading_tip.offset_bottom = 140.0
	loading_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	loading_box.add_child(loading_tip)

	continue_label = UIStyle.make_label(tr("LOAD_CONTINUE"), 30, NoirTokens.GOLD)
	continue_label.set_anchors_preset(Control.PRESET_CENTER)
	continue_label.offset_left = -500.0
	continue_label.offset_right = 500.0
	continue_label.offset_top = 170.0
	continue_label.offset_bottom = 220.0
	continue_label.visible = false
	loading_box.add_child(continue_label)

	# All'avvio del gioco: dissolvenza d'ingresso


func _process(delta: float) -> void:
	if continue_label.visible:
		# lampeggio secco
		continue_label.modulate.a = 1.0 if int(Time.get_ticks_msec() / 450) % 2 == 0 else 0.15
	if loading_box.visible and not waiting_key:
		dots_time += delta
		loading_title.text = tr("LOAD_TITLE") + ".".repeat(int(dots_time * 3.0) % 4)
		loading_title.modulate.a = 0.8 + 0.2 * sin(dots_time * 5.0)


func _input(event: InputEvent) -> void:
	if not waiting_key or event.is_echo():
		return
	if (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) and event.is_pressed():
		waiting_key = false
		get_viewport().set_input_as_handled()
		any_key.emit()


func go(path: String, with_loading: bool = false) -> void:
	if busy:
		return
	busy = true
	_go(path, with_loading)


func _go(path: String, with_loading: bool) -> void:
	get_tree().paused = false
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(burn, "shader_parameter/progress", 1.0, 0.28)
	await tw.finished
	Engine.time_scale = 1.0
	# Schermo coperto: niente voci o tracce narrative che sopravvivono al cambio scena
	AudioDirector.stop_all()
	GameRadio.stop_story_track(0.0)
	var started := Time.get_ticks_msec()
	if with_loading:
		loading_tip.text = tr(TIPS.pick_random())
		loading_bar.value = 0.0
		loading_box.modulate.a = 0.0
		loading_box.visible = true
		create_tween().tween_property(loading_box, "modulate:a", 1.0, 0.25)
		ResourceLoader.load_threaded_request(path)
		var progress := []
		var status := ResourceLoader.load_threaded_get_status(path, progress)
		while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS or Time.get_ticks_msec() - started < 1800:
			if not progress.is_empty():
				var shown := minf(float(progress[0]), float(Time.get_ticks_msec() - started) / 1800.0)
				loading_bar.value = lerpf(loading_bar.value, shown, 0.25)
			await get_tree().process_frame
			status = ResourceLoader.load_threaded_get_status(path, progress)
		loading_bar.value = 1.0
		loading_title.text = tr("LOAD_READY")
		loading_title.modulate.a = 1.0
		continue_label.visible = true
		waiting_key = true
		await any_key
		continue_label.visible = false
		var packed := ResourceLoader.load_threaded_get(path) as PackedScene
		if packed != null:
			get_tree().change_scene_to_packed(packed)
		else:
			get_tree().change_scene_to_file(path)
	else:
		get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	loading_box.visible = false
	var tw2 := create_tween()
	tw2.tween_property(burn, "shader_parameter/progress", 0.0, 0.35)
	await tw2.finished
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	busy = false
