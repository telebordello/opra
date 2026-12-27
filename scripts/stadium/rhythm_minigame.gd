class_name RhythmMinigame
extends StadiumMinigame

# Motore ritmico condiviso da "Maestro del tamburo" e "Gara di cori":
# le note scendono su 4 corsie verso la linea di battuta, il giocatore le
# suona con le frecce (o A S D F / 1-4). La precisione del colpo decide il
# punteggio; tre "mani" di difficolta' crescente, banner tra una e l'altra.
# Le sottoclassi cambiano solo etichette, timbri e sequenze.

const LEAD_IN := 3.0
const NOTE_TRAVEL := 2.4
const HIT_WINDOW := 0.22
const PERFECT_WINDOW := 0.06
const GOOD_WINDOW := 0.12
const JUDGE_LABELS := {&"perfect": "PERFETTO!", &"good": "BENE!", &"ok": "COSI' COSI'...", &"miss": "STONATO!"}
const JUDGE_COLORS := {&"perfect": Color(0.98, 0.82, 0.28), &"good": Color(0.44, 0.78, 0.70), &"ok": Color(0.70, 0.62, 0.38), &"miss": Color(0.69, 0.29, 0.26)}

var _notes: Array[Dictionary] = []
var _next_spawn := 0
var _round := 0
var _round_active := false
var _song_time := 0.0
var _combo := 0
var _max_combo := 0
var _earned := 0
var _possible := 0
var _judges: Array = []

var _lane_area: Control
var _hit_line: ColorRect
var _pad_buttons: Array[Button] = []
var _banner: Label
var _judge_label: Label
var _score_label: Label
var _combo_label: Label
var _prompt_label: Label
var _judge_tween: Tween

var _tone_cache := {}
var _tone_players: Array[AudioStreamPlayer] = []
var _tone_index := 0


# --- Funzioni pure (testate senza UI) ----------------------------------------
static func judge_note(delta: float) -> StringName:
	var d := absf(delta)
	if d <= PERFECT_WINDOW:
		return &"perfect"
	if d <= GOOD_WINDOW:
		return &"good"
	if d <= HIT_WINDOW:
		return &"ok"
	return &"miss"


static func note_points(judge: StringName, combo: int) -> int:
	var base := {&"perfect": 100, &"good": 70, &"ok": 40}
	if not base.has(judge):
		return 0
	return roundi(float(base[judge]) * (1.0 + minf(float(combo), 20.0) * 0.05))


static func accuracy_percent(earned: int, possible: int) -> int:
	if possible <= 0:
		return 0
	return clampi(roundi(float(earned) * 100.0 / float(possible)), 0, 100)


# --- Da implementare nelle sottoclassi ---------------------------------------
func _game_title() -> String:
	return "RITMO"


func _game_subtitle() -> String:
	return ""


func _pad_labels() -> Array:
	return ["A", "B", "C", "D"]


func _pad_colors() -> Array:
	return [NoirTokens.OCRA, NoirTokens.FADED_TEAL, NoirTokens.OXIDE_RED, NoirTokens.MUTANT_OLIVE]


func _pad_freq(pad: int, hit: bool) -> float:
	return 220.0 * pow(1.25, float(pad)) * (1.0 if hit else 0.7)


func _is_drum() -> bool:
	return false


func _beat_seconds() -> float:
	return 0.6


func _round_count() -> int:
	return 3


func _pattern(round_index: int) -> Array:
	return []


func _round_prompt(round_index: int) -> String:
	return ""


func _win_threshold() -> int:
	return 60


# --- Costruzione UI ----------------------------------------------------------
func _build_game() -> void:
	_title_label.text = _game_title()
	_subtitle_label.text = _game_subtitle()
	_hint_label.text = "FRECCE (o A S D F / 1-4) = suona   •   ESC = esci"
	_build_audio()

	_prompt_label = UIStyle.make_heading("", 32, NoirTokens.FADED_TEAL)
	_content.add_child(_prompt_label)

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", int(UIStyle.fs(18)))
	_content.add_child(line)
	_score_label = UIStyle.make_label("", 24, NoirTokens.TEXT)
	_score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_score_label)
	_combo_label = UIStyle.make_heading("", 30, NoirTokens.OCRA)
	line.add_child(_combo_label)

	_lane_area = Control.new()
	_lane_area.custom_minimum_size = Vector2(0.0, UIStyle.px(330.0))
	_lane_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lane_area.clip_contents = true
	_lane_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_lane_area)
	var lanes := _pad_labels().size()
	for i in lanes:
		var bg := ColorRect.new()
		bg.anchor_left = float(i) / float(lanes)
		bg.anchor_right = float(i + 1) / float(lanes)
		bg.anchor_top = 0.0
		bg.anchor_bottom = 1.0
		bg.offset_left = UIStyle.px(5.0)
		bg.offset_right = -UIStyle.px(5.0)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.color = Color(1.0, 1.0, 1.0, 0.035 if i % 2 == 0 else 0.06)
		_lane_area.add_child(bg)
	_hit_line = ColorRect.new()
	_hit_line.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hit_line.offset_top = -UIStyle.px(26.0)
	_hit_line.offset_bottom = -UIStyle.px(22.0)
	_hit_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_line.color = NoirTokens.OCRA
	_lane_area.add_child(_hit_line)

	_banner = UIStyle.make_heading("", 52, NoirTokens.OCRA)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.visible = false
	_content.add_child(_banner)

	_judge_label = UIStyle.make_heading("", 40, NoirTokens.OCRA)
	_judge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_judge_label.modulate.a = 0.0
	_content.add_child(_judge_label)

	var pads := HBoxContainer.new()
	pads.add_theme_constant_override("separation", int(UIStyle.fs(10)))
	_content.add_child(pads)
	for i in lanes:
		var btn := UIStyle.make_button(str(_pad_labels()[i]))
		btn.custom_minimum_size = Vector2(0.0, UIStyle.px(54.0))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_pad.bind(i))
		pads.add_child(btn)
		_pad_buttons.append(btn)


func _build_audio() -> void:
	_tone_players.clear()
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.bus = GameSettings.BUS_SFX
		p.volume_db = -7.0
		add_child(p)
		_tone_players.append(p)


# --- Partita -----------------------------------------------------------------
func _start() -> void:
	_earned = 0
	_possible = 0
	_max_combo = 0
	_judges.clear()
	_begin_round(0)


func _begin_round(index: int) -> void:
	if index >= _round_count():
		_finish_song()
		return
	_round = index
	_notes.clear()
	_next_spawn = 0
	_round_active = false
	_prompt_label.text = _round_prompt(index)
	_banner.text = "MANO %d/%d" % [index + 1, _round_count()]
	_banner.visible = true
	await get_tree().create_timer(1.4, true).timeout
	if _closed or not is_inside_tree():
		return
	_banner.visible = false
	_build_notes(index)
	_song_time = -0.6
	_round_active = true


func _build_notes(index: int) -> void:
	var beat := _beat_seconds()
	for raw in _pattern(index):
		var entry: Array = raw if raw is Array else []
		if entry.size() < 2:
			continue
		_notes.append({
			"t": LEAD_IN + float(entry[0]) * beat,
			"pad": int(entry[1]),
			"judged": false,
			"node": null,
		})
		_possible += 100


func _process(delta: float) -> void:
	if _closed:
		return
	if not _round_active:
		return
	_song_time += delta
	var lane_h := _lane_area.size.y
	var lane_w := _lane_area.size.x / maxf(1.0, float(_pad_labels().size()))
	var travel := maxf(40.0, lane_h - UIStyle.px(44.0))
	for note in _notes:
		if bool(note.judged):
			continue
		var dt: float = float(note.t) - _song_time
		if note.node == null and dt <= NOTE_TRAVEL:
			note.node = _spawn_note(note)
		if note.node != null:
			var node := note.node as ColorRect
			var k := clampf(dt / NOTE_TRAVEL, 0.0, 1.0)
			node.position = Vector2(float(int(note.pad)) * lane_w + UIStyle.px(8.0), k * travel)
			node.size = Vector2(lane_w - UIStyle.px(16.0), UIStyle.px(14.0))
		if dt < -HIT_WINDOW:
			_judge(note, &"miss")
	if _song_time > _last_note_time() + 1.3:
		_round_active = false
		_begin_round(_round + 1)


func _last_note_time() -> float:
	var last := 0.0
	for note in _notes:
		last = maxf(last, float(note.t))
	return last


func _spawn_note(note: Dictionary) -> ColorRect:
	var node := ColorRect.new()
	var colors := _pad_colors()
	node.color = colors[int(note.pad) % colors.size()]
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lane_area.add_child(node)
	return node


func _judge(note: Dictionary, kind: StringName) -> void:
	if bool(note.judged):
		return
	note.judged = true
	if note.node != null:
		(note.node as Node).queue_free()
		note.node = null
	_judges.append(kind)
	if kind == &"miss":
		_combo = 0
	else:
		_combo += 1
		_max_combo = maxi(_max_combo, _combo)
		_earned += note_points(kind, _combo)
	_flash_judge(kind)
	_play_tone(int(note.pad), kind != &"miss")
	_update_hud()


func _flash_judge(kind: StringName) -> void:
	_judge_label.text = str(JUDGE_LABELS.get(kind, ""))
	_judge_label.add_theme_color_override("font_color", JUDGE_COLORS.get(kind, NoirTokens.TEXT))
	_judge_label.modulate.a = 1.0
	if _judge_tween != null and _judge_tween.is_valid():
		_judge_tween.kill()
	_judge_tween = create_tween()
	_judge_tween.tween_interval(0.25)
	_judge_tween.tween_property(_judge_label, "modulate:a", 0.0, 0.35)


func _update_hud() -> void:
	var acc := accuracy_percent(_earned, _possible)
	_score_label.text = "PUNTI %d   •   PRECISIONE %d%%" % [_earned, acc]
	_combo_label.text = "COMBO x%d" % _combo if _combo > 1 else ""


func _on_pad(pad: int) -> void:
	if _closed or not _round_active:
		return
	var btn := _pad_buttons[pad] if pad < _pad_buttons.size() else null
	if btn != null:
		btn.modulate = Color(1.6, 1.6, 1.6)
		var tw := create_tween()
		tw.tween_property(btn, "modulate", Color.WHITE, 0.15)
	var best: Dictionary = {}
	var best_dt := INF
	for note in _notes:
		if bool(note.judged) or int(note.pad) != pad:
			continue
		var d := absf(float(note.t) - _song_time)
		if d < best_dt:
			best_dt = d
			best = note
	if not best.is_empty() and best_dt <= HIT_WINDOW:
		_judge(best, judge_note(float(best.t) - _song_time))
	else:
		_play_tone(pad, false)


func _pad_for_key(code: int) -> int:
	match code:
		KEY_LEFT, KEY_A, KEY_1:
			return 0
		KEY_UP, KEY_S, KEY_2:
			return 1
		KEY_RIGHT, KEY_D, KEY_3:
			return 2
		KEY_DOWN, KEY_F, KEY_4:
			return 3
	return -1


func _input(event: InputEvent) -> void:
	super._input(event)
	if _closed or not _round_active:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var code := key.keycode if key.keycode != 0 else key.physical_keycode
	var pad := _pad_for_key(code)
	if pad >= 0:
		get_viewport().set_input_as_handled()
		_on_pad(pad)


func _finish_song() -> void:
	_round_active = false
	var acc := accuracy_percent(_earned, _possible)
	var win := acc >= _win_threshold()
	_show_result("MANI AL CIELO!" if win else "IL GRUPPO SI GUARDA...",
		"Precisione %d%% (soglia %d%%) - combo massimo x%d. %s" % [acc, _win_threshold(), _max_combo,
			"La Curva canta con te." if win else "Riprova: il tempo si impara."], win, acc)


func _current_score() -> int:
	return accuracy_percent(_earned, _possible)


# --- Suoni -------------------------------------------------------------------
func _play_tone(pad: int, hit: bool) -> void:
	if _tone_players.is_empty():
		return
	var key := "%d|%s" % [pad, str(hit)]
	if not _tone_cache.has(key):
		_tone_cache[key] = _make_tone(_pad_freq(pad, hit), 0.18 if hit else 0.09, _is_drum())
	var p := _tone_players[_tone_index % _tone_players.size()]
	_tone_index += 1
	p.stream = _tone_cache[key]
	p.play()


func _make_tone(freq: float, duration: float, drum: bool) -> AudioStreamWAV:
	var rate := 22050
	var count := int(duration * rate)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var t := float(i) / rate
		var env := pow(maxf(0.0, 1.0 - t / duration), 2.2)
		var v := 0.0
		if drum:
			v = sin(TAU * freq * t) * 0.72 + randf_range(-1.0, 1.0) * 0.28 * exp(-t * 42.0)
		else:
			v = sin(TAU * freq * t) * 0.42 + sin(TAU * freq * 2.0 * t) * 0.16 + sin(TAU * freq * 3.0 * t) * 0.06
		bytes.encode_s16(i * 2, int(clampf(v * env, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = bytes
	return wav
