class_name PinballMinigame
extends CanvasLayer

## Minigioco del flipper. La scena e' un SubViewport 3D isolato (own_world_3d)
## con la sala giochi e il tavolo ricostruito; l'HUD e' disegnato sopra.
## Biscottino sabota attivamente: scuote il tavolo, inverte i comandi, blocca
## le palette o lancia un tappo. I sabotaggi sono superabili con abilita'.

signal finished

const ROOM_SCRIPT := preload("res://scripts/pinball/pinball_room.gd")

var target_score: int = 1500
var sabotage_difficulty: float = 0.5

var sabotage_label := ""
var sabotage_left := 0.0
var next_sabotage := 4.0
var finished_once := false

var _viewport: SubViewport
var _stage: Node3D
var _room
var _table
var _camera: Camera3D

var _score_label: Label
var _ball_label: Label
var _status_label: Label
var _sabotage_label: Label
var _hint_label: Label
var _progress: ProgressBar
var _danger: ColorRect
var _danger_left := 0.0

var _rng := RandomNumberGenerator.new()
var _sabotage_kind := 0
var _sfx: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_index := 0


# Proxy di sola lettura usati anche dai probe e dai test automatici.
var score: int:
	get:
		return int(_table.score) if _table != null else 0
var ball_pos: Vector2:
	get:
		return _table.ball_pos if _table != null else Vector2.ZERO
var ball_vel: Vector2:
	get:
		return _table.ball_vel if _table != null else Vector2.ZERO
var tilt: float:
	get:
		return float(_table.tilt) if _table != null else 0.0
var invert_left: float:
	get:
		return float(_table.invert_left) if _table != null else 0.0
var freeze_left: float:
	get:
		return float(_table.freeze_left) if _table != null else 0.0


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_build_ui()
	_build_stage()
	_build_audio()
	_refresh_labels()


func configure(target: int, difficulty: float) -> void:
	target_score = maxi(100, target)
	sabotage_difficulty = clampf(difficulty, 0.0, 1.0)
	if _table != null:
		_table.call("configure", target_score, sabotage_difficulty)
		_table.call("reset_ball")
	if _progress != null:
		_progress.max_value = target_score
	_refresh_labels()


func _build_ui() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "PinballGameViewport"
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.size = Vector2i(1920, 1080)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	var screen := TextureRect.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.texture = _viewport.get_texture()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen)

	var top_band := ColorRect.new()
	top_band.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_band.offset_bottom = 136.0
	top_band.color = Color(0.005, 0.006, 0.008, 0.62)
	top_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_band)

	var bottom_band := ColorRect.new()
	bottom_band.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_band.offset_top = -92.0
	bottom_band.color = Color(0.005, 0.006, 0.008, 0.66)
	bottom_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_band)

	_danger = ColorRect.new()
	_danger.set_anchors_preset(Control.PRESET_FULL_RECT)
	_danger.color = Color(0.70, 0.08, 0.10, 0.0)
	_danger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_danger)

	var title := Label.new()
	title.text = "PINBALL WIZARD"
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.offset_left = -520.0
	title.offset_right = 520.0
	title.offset_top = 8.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", NoirTokens.font(&"title"))
	title.add_theme_font_size_override("font_size", UIStyle.fs(46))
	title.add_theme_color_override("font_color", NoirTokens.OCRA)
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02, 0.95))
	add_child(title)

	var subtitle := Label.new()
	subtitle.text = "SALA GIOCHI  —  LO SBARATTO"
	subtitle.set_anchors_preset(Control.PRESET_CENTER_TOP)
	subtitle.offset_left = -420.0
	subtitle.offset_right = 420.0
	subtitle.offset_top = 66.0
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_override("font", NoirTokens.font())
	subtitle.add_theme_font_size_override("font_size", UIStyle.fs(20))
	subtitle.add_theme_color_override("font_color", UIStyle.GREY)
	add_child(subtitle)

	_ball_label = Label.new()
	_ball_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_ball_label.offset_left = 38.0
	_ball_label.offset_top = 26.0
	_ball_label.add_theme_font_override("font", NoirTokens.font(&"head"))
	_ball_label.add_theme_font_size_override("font_size", UIStyle.fs(30))
	_ball_label.add_theme_color_override("font_color", NoirTokens.PEACH)
	add_child(_ball_label)

	_status_label = Label.new()
	_status_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_status_label.offset_left = 38.0
	_status_label.offset_top = 68.0
	_status_label.add_theme_font_override("font", NoirTokens.font())
	_status_label.add_theme_font_size_override("font_size", UIStyle.fs(21))
	_status_label.add_theme_color_override("font_color", NoirTokens.BORDEAUX.lightened(0.22))
	add_child(_status_label)

	_score_label = Label.new()
	_score_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_score_label.offset_left = -470.0
	_score_label.offset_right = -38.0
	_score_label.offset_top = 20.0
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_label.add_theme_font_override("font", NoirTokens.font(&"head"))
	_score_label.add_theme_font_size_override("font_size", UIStyle.fs(32))
	_score_label.add_theme_color_override("font_color", NoirTokens.BIANCO)
	add_child(_score_label)

	_progress = ProgressBar.new()
	_progress.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_progress.offset_left = -430.0
	_progress.offset_right = -38.0
	_progress.offset_top = 74.0
	_progress.offset_bottom = 88.0
	_progress.max_value = target_score
	_progress.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.02, 0.025, 0.9)
	bg.border_color = Color(0.20, 0.18, 0.12, 1.0)
	bg.border_width_bottom = 1
	bg.border_width_top = 1
	bg.border_width_left = 1
	bg.border_width_right = 1
	var fill := StyleBoxFlat.new()
	fill.bg_color = NoirTokens.OCRA
	fill.corner_radius_top_left = 1
	fill.corner_radius_top_right = 1
	fill.corner_radius_bottom_left = 1
	fill.corner_radius_bottom_right = 1
	_progress.add_theme_stylebox_override("background", bg)
	_progress.add_theme_stylebox_override("fill", fill)
	add_child(_progress)

	_sabotage_label = Label.new()
	_sabotage_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_sabotage_label.offset_left = -720.0
	_sabotage_label.offset_right = 720.0
	_sabotage_label.offset_top = 150.0
	_sabotage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sabotage_label.add_theme_font_override("font", NoirTokens.font(&"head"))
	_sabotage_label.add_theme_font_size_override("font_size", UIStyle.fs(38))
	_sabotage_label.add_theme_color_override("font_color", NoirTokens.BORDEAUX.lightened(0.25))
	_sabotage_label.add_theme_constant_override("outline_size", 14)
	_sabotage_label.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.01, 0.98))
	add_child(_sabotage_label)

	_hint_label = Label.new()
	_hint_label.text = "← → / A D = PALETTE   •   SPAZIO = LANCIA   •   OBIETTIVO %d" % target_score
	_hint_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.offset_left = -760.0
	_hint_label.offset_right = 760.0
	_hint_label.offset_bottom = -24.0
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_override("font", NoirTokens.font())
	_hint_label.add_theme_font_size_override("font_size", UIStyle.fs(22))
	_hint_label.add_theme_color_override("font_color", UIStyle.GREY)
	add_child(_hint_label)


func _build_stage() -> void:
	_stage = Node3D.new()
	_stage.name = "PinballGameStage"
	_viewport.add_child(_stage)
	_room = ROOM_SCRIPT.new()
	_room.name = "PinballRoom"
	_stage.add_child(_room)
	_room.call("setup_play")
	_table = _room.get("table")
	_camera = _room.get("camera") as Camera3D
	if _camera != null:
		_camera.current = true
	if _table != null:
		_table.call("configure", target_score, sabotage_difficulty)
		_table.call("reset_ball")
		_table.bumper_hit.connect(_on_bumper_hit)
		_table.sling_hit.connect(_on_sling_hit)
		_table.target_hit.connect(_on_target_hit)
		_table.flipper_hit.connect(_on_flipper_hit)
		_table.ball_drained.connect(_on_ball_drained)
		_table.launched.connect(_on_launched)
	_room.call("set_camera", "play")


func _process(delta: float) -> void:
	if finished_once:
		return
	if _table == null:
		return
	var left := Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var right := Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	var launch := Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_ENTER)
	_table.call("tick", delta, left, right, launch)
	_room.call("update_play_camera", delta)
	_sabotage(delta)
	_fade_danger(delta)
	_refresh_labels()
	if int(_table.score) >= target_score:
		_finish()


func _sabotage(delta: float) -> void:
	sabotage_left = maxf(0.0, sabotage_left - delta)
	if sabotage_left <= 0.0:
		sabotage_label = ""
	next_sabotage -= delta
	if next_sabotage > 0.0:
		return
	var interval := lerpf(7.5, 2.5, sabotage_difficulty) * _rng.randf_range(0.90, 1.15)
	next_sabotage = interval
	# Ciclo fisso: in una partita si vedono tutti e quattro i sabotaggi.
	var kinds: Array[String] = ["shake", "invert", "lock", "cap"]
	var kind: String = kinds[_sabotage_kind % kinds.size()]
	_sabotage_kind += 1
	var duration := 1.0
	var strength := 1.0
	match kind:
		"shake":
			duration = lerpf(1.2, 2.2, sabotage_difficulty)
			strength = lerpf(0.45, 0.95, sabotage_difficulty)
		"invert":
			duration = lerpf(1.6, 3.2, sabotage_difficulty)
		"lock":
			duration = lerpf(0.7, 1.6, sabotage_difficulty)
		"cap":
			duration = lerpf(2.2, 3.6, sabotage_difficulty)
	_table.call("start_sabotage", kind, duration, strength)
	_room.call("react_sabotage", kind)
	sabotage_label = str(_table.sabotage_label)
	sabotage_left = maxf(2.6, duration)
	_danger_left = 0.45
	_danger.color.a = 0.11
	_play_sfx("sabotage")


func _fade_danger(delta: float) -> void:
	_danger_left = maxf(0.0, _danger_left - delta)
	if _danger_left <= 0.0:
		_danger.color.a = maxf(0.0, _danger.color.a - delta * 0.35)


func _refresh_labels() -> void:
	if _table == null:
		return
	_score_label.text = "PUNTEGGIO  %05d  /  %d" % [int(_table.score), target_score]
	_ball_label.text = "PALLA %d" % int(_table.ball_number)
	_progress.value = mini(int(_table.score), target_score)
	_sabotage_label.text = sabotage_label
	_sabotage_label.visible = sabotage_label != ""
	var statuses: Array[String] = []
	if float(_table.invert_left) > 0.0:
		statuses.append("COMANDI INVERTITI")
	if float(_table.freeze_left) > 0.0:
		statuses.append("PALETTE BLOCCATE")
	if bool(_table.cap_active):
		statuses.append("TAPPO IN CAMPO")
	_status_label.text = "   •   ".join(statuses)
	_status_label.visible = not statuses.is_empty()
	if _hint_label.text.find(str(target_score)) < 0:
		_hint_label.text = "← → / A D = PALETTE   •   SPAZIO = LANCIA   •   OBIETTIVO %d" % target_score


func _on_bumper_hit(_index: int) -> void:
	_play_sfx("bumper")


func _on_sling_hit(_side: int) -> void:
	_play_sfx("sling")


func _on_target_hit(_index: int) -> void:
	_play_sfx("target")


func _on_flipper_hit(_side: int) -> void:
	_play_sfx("flipper")


func _on_ball_drained() -> void:
	_play_sfx("drain")
	_room.call("flash_sabotage", NoirTokens.BORDEAUX)


func _on_launched() -> void:
	_play_sfx("launch")


func _build_audio() -> void:
	_sfx["flipper"] = _make_wav(0.055, 900.0, 520.0, 0.04, false, 0.42)
	_sfx["bumper"] = _make_wav(0.16, 260.0, 120.0, 0.10, true, 0.48)
	_sfx["sling"] = _make_wav(0.14, 420.0, 180.0, 0.14, true, 0.44)
	_sfx["target"] = _make_wav(0.18, 700.0, 980.0, 0.02, false, 0.34)
	_sfx["drain"] = _make_wav(0.55, 300.0, 55.0, 0.06, false, 0.48)
	_sfx["launch"] = _make_wav(0.20, 140.0, 520.0, 0.08, false, 0.44)
	_sfx["sabotage"] = _make_wav(0.38, 180.0, 55.0, 0.24, true, 0.55)
	for i in range(4):
		var p := AudioStreamPlayer.new()
		p.bus = GameSettings.BUS_SFX
		p.volume_db = -10.0
		add_child(p)
		_sfx_players.append(p)


func _play_sfx(kind: String) -> void:
	if _sfx_players.is_empty():
		return
	var stream: AudioStream = _sfx.get(kind, null)
	if stream == null:
		return
	var p := _sfx_players[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_players.size()
	p.stream = stream
	p.play()


func _make_wav(duration: float, freq_from: float, freq_to: float,
		noise: float, square: bool, gain: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(duration * rate)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var local := RandomNumberGenerator.new()
	local.seed = int(freq_from * 7919.0 + duration * 1000.0)
	for i in range(count):
		var t := float(i) / float(rate)
		var env := pow(maxf(0.0, 1.0 - t / duration), 2.0)
		var f := lerpf(freq_from, freq_to, t / duration)
		var s := sin(TAU * f * t)
		if square:
			s = 0.68 * signf(s) + 0.32 * s
		s = s * (1.0 - noise) + local.randf_range(-1.0, 1.0) * noise
		var v := int(clampf(s * env * gain, -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = bytes
	return wav


func _finish() -> void:
	if finished_once:
		return
	finished_once = true
	if _table != null:
		_table.score = maxi(int(_table.score), target_score)
	_refresh_labels()
	finished.emit()
	queue_free()
