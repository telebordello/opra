class_name GameUI
extends CanvasLayer

@onready var health_bar: ProgressBar = $HealthBar
@onready var ammo_label: Label = $AmmoLabel
@onready var crosshair: Label = $Crosshair

# Elementi creati da codice
var dialogue_audio: AudioStreamPlayer
var dialogue_tween: Tween

var drink_label: Label
var drink_audio: AudioStreamPlayer
var drink_tween: Tween

var banner_label: Label
var banner_audio: AudioStreamPlayer
var banner_tween: Tween

var mission_done_label: Label
var mission_done_audio: AudioStreamPlayer
var mission_done_tween: Tween

var kills_label: Label
var status_bar: PanelContainer
var top_row: HBoxContainer
var health_value: Label
var ammo_panel: PanelContainer
var weapon_label: Label
var tracker_panel: PanelContainer
var face_label: Label
var prompt_label: Label

var damage_flash: ColorRect
var damage_tween: Tween
var vitals_label: Label
var drunk_bar: ProgressBar
var haze_bar: ProgressBar
var clock_label: Label
var audio_label: Label
var _audio_timer := 0.0
var _tracker_shown := true
var _tracker_tween: Tween
var shown_cash: float = 20.0
var pending_spend: float = 0.0
var _cash_true: float = 20.0
var _cash_target: float = 20.0
var _cash_tween: Tween
var _drunk_v := 0.0
var _haze_v := 0.0
var _last_ammo := -1
var rage_overlay: ColorRect
var rage_level := 0.0
var subtle_label: Label
var subtle_tween: Tween
var kill_feed: VBoxContainer

# Avvisi di ebbrezza/sfaso: tre livelli (1 lieve, 2 serio, 3 critico), con isteresi e pausa tra un avviso e l'altro
const WARN_DRUNK := [0.35, 0.65, 0.90]
const WARN_HAZE := [0.40, 0.70, 0.92]
const WARN_REARM := 0.08
const WARN_GAP := 7.0
var warn_panel: PanelContainer
var warn_label: Label
var warn_tween: Tween
var _drunk_stage := 0
var _haze_stage := 0
var _warn_cooldown := 0.0
var _warn_pending_key := ""
var _warn_pending_level := 0


func _ready() -> void:
	_layout_hud()
	_build_damage_flash()
	_build_kills_counter()
	_build_reticle()
	_build_vitals()
	_build_dialogue()
	_build_drink_message()
	_build_banner()
	_build_mission_done()
	_build_mission_tracker()
	_build_prompt()
	_build_kill_feed()
	_build_warning()
	MissionManager.mission_updated.connect(_on_mission_updated)
	MissionManager.mission_completed.connect(_on_mission_completed)
	Inventory.item_added.connect(_on_item_changed)
	Inventory.item_removed.connect(_on_item_changed)
	StoryManager.story_progress_changed.connect(_refresh_mission_tracker)
	_refresh_mission_tracker()
	if TouchControls.is_mobile():
		_apply_touch_layout()
	UIStyle.apply_font(self)


var _hp_tween: Tween


func update_health(current: float, maximum: float = 100.0) -> void:
	health_bar.max_value = maximum
	# La barra scorre invece di scattare (e' piu' elegante da leggere)
	if _hp_tween != null and _hp_tween.is_valid():
		_hp_tween.kill()
	_hp_tween = create_tween()
	_hp_tween.tween_property(health_bar, "value", current, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	health_value.text = "%d" % int(current)
	_update_face()
	# Con poca vita i bordi dello schermo pulsano di rosso (filtro retro)
	var post := get_tree().get_first_node_in_group("retro_post") as RetroPost
	if post != null:
		post.set_danger(clampf(1.0 - current / maximum * 2.0, 0.0, 1.0))


func update_ammo(count: int, maximum: int, melee: bool = false) -> void:
	_last_ammo = count
	if melee:
		ammo_label.text = "—"
		ammo_label.modulate = GameStyle.BIANCO
		return
	ammo_label.text = "%d / %d" % [count, maximum]
	# Poche cartucce: il contatore vira al rosso
	ammo_label.modulate = GameStyle.BORDEAUX if maximum > 0 and float(count) / float(maximum) <= 0.2 else GameStyle.BIANCO


# Feedback visivo quando si ricarica o si raccolgono munizioni.
func pulse_ammo() -> void:
	if ammo_label == null:
		return
	ammo_label.pivot_offset = Vector2(0.0, ammo_label.size.y / 2.0)
	ammo_label.scale = Vector2.ONE * 1.3
	var tw := create_tween()
	tw.tween_property(ammo_label, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


func _on_item_changed(id: String, amount: int) -> void:
	var info: Dictionary = Inventory.info(id)
	var label: String = str(info.get("name", id))
	var sign: String = "+" if amount > 0 else "-"
	show_subtle(label + " " + sign + str(abs(amount)), 1.6)


# Nome dell'arma selezionata, aggiornato dalla rotellina del mouse.
func update_weapon(name: String, melee: bool = false) -> void:
	if weapon_label == null:
		return
	weapon_label.text = name if not melee else "MANI NUDE"


func set_ammo_visible(value: bool) -> void:
	if is_instance_valid(ammo_panel):
		ammo_panel.visible = value


func update_vitals(cash: float, drunk: float, haze: float) -> void:
	if vitals_label == null:
		return
	_cash_true = cash
	_drunk_v = drunk
	_haze_v = haze
	_sync_cash()
	_drunk_stage = _next_stage(_drunk_stage, drunk, WARN_DRUNK, "WARN_DRUNK_")
	_haze_stage = _next_stage(_haze_stage, haze, WARN_HAZE, "WARN_HAZE_")


# Il display mostra i soldi veri + le spese ancora "in attesa" di essere addebitate
func _sync_cash() -> void:
	var target := _cash_true + pending_spend
	if is_equal_approx(target, _cash_target):
		return
	var gained := target > _cash_target
	_cash_target = target
	if _cash_tween != null and _cash_tween.is_valid():
		_cash_tween.kill()
	_cash_tween = create_tween()
	_cash_tween.tween_method(_set_shown_cash, shown_cash, target, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_pulse_cash(GameStyle.GREEN if gained else GameStyle.BLOOD)


func _set_shown_cash(value: float) -> void:
	shown_cash = value
	vitals_label.text = "€ %.2f" % value


# Colpo di colore e di scala sul contatore dei soldi
func _pulse_cash(color: Color) -> void:
	vitals_label.pivot_offset = Vector2(0.0, vitals_label.size.y / 2.0)
	vitals_label.add_theme_color_override("font_color", color)
	vitals_label.scale = Vector2.ONE * 1.35
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(vitals_label, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(c: Color): vitals_label.add_theme_color_override("font_color", c), color, GameStyle.GOLD, 0.8)


# Registra una spesa: il suono e l'addebito sul display arrivano dopo "delay" secondi
func queue_spend(amount: float, delay: float, sound_path: String = "") -> void:
	pending_spend += amount
	_sync_cash()
	await get_tree().create_timer(delay, true, false, true).timeout
	pending_spend = maxf(0.0, pending_spend - amount)
	if sound_path != "":
		play_sfx(sound_path)
	_sync_cash()
	_floating_text("-€ %.2f" % amount, GameStyle.BLOOD)


# Scritta che scivola verso il basso e svanisce, accanto al contatore
func _floating_text(text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.position = vitals_label.global_position + Vector2(190.0, 0.0)
	l.add_theme_font_size_override("font_size", UIStyle.fs(30))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", GameStyle.NERO)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_font_override("font", GameStyle.font())
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "position:y", l.position.y + 46.0, 1.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)


func _process(delta: float) -> void:
	_audio_timer -= delta
	if _audio_timer <= 0.0:
		_audio_timer = 0.5
		_refresh_audio_label()
	_warn_cooldown = maxf(0.0, _warn_cooldown - delta / maxf(Engine.time_scale, 0.05))
	if _warn_pending_level > 0 and _warn_cooldown <= 0.0:
		_show_warning(_warn_pending_key + str(_warn_pending_level), _warn_pending_level)
		_warn_pending_level = 0
	# Barre ebbrezza/sfaso scorrono morbide verso il valore reale
	if drunk_bar != null:
		drunk_bar.value = lerpf(drunk_bar.value, _drunk_v, minf(1.0, 6.0 * delta))
		haze_bar.value = lerpf(haze_bar.value, _haze_v, minf(1.0, 6.0 * delta))
	# Munizioni quasi finite: lampeggiano
	if _last_ammo >= 0 and _last_ammo <= 5:
		ammo_label.modulate = GameStyle.BORDEAUX.lerp(GameStyle.BIANCO, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012))
	else:
		ammo_label.modulate = GameStyle.BIANCO


# Calcola il livello d'allerta con isteresi: scatta salendo oltre la soglia, si riarma
# solo dopo essere scesi sotto la soglia precedente (meno WARN_REARM). Avvisa solo in salita.
func _next_stage(stage: int, value: float, thresholds: Array, key: String) -> int:
	var new_stage := stage
	while new_stage < thresholds.size() and value >= thresholds[new_stage]:
		new_stage += 1
	while new_stage > 0 and value < thresholds[new_stage - 1] - WARN_REARM:
		new_stage -= 1
	if new_stage > stage:
		# Un solo avviso in coda: vince quello piu' grave
		if new_stage >= _warn_pending_level:
			_warn_pending_key = key
			_warn_pending_level = new_stage
		# Il livello critico passa subito, gli altri aspettano la pausa
		if new_stage >= 3:
			_warn_cooldown = 0.0
	return new_stage


func _show_warning(text: String, level: int) -> void:
	_warn_cooldown = WARN_GAP
	warn_label.text = tr(text)
	var color := GameStyle.BONE if level == 1 else (GameStyle.OCRA if level == 2 else GameStyle.BLOOD)
	warn_label.add_theme_color_override("font_color", color)
	var box := _glass(0.4, 18.0)
	box.border_color = Color(color, 0.8)
	warn_panel.add_theme_stylebox_override("panel", box)
	if warn_tween != null and warn_tween.is_valid():
		warn_tween.kill()
	warn_panel.visible = true
	warn_panel.modulate.a = 1.0
	warn_panel.scale = Vector2.ONE * 0.94
	warn_tween = create_tween()
	warn_tween.tween_property(warn_panel, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	warn_tween.tween_interval(2.2 + 0.8 * level)
	warn_tween.tween_callback(warn_panel.hide)


func _build_warning() -> void:
	warn_panel = PanelContainer.new()
	warn_panel.visible = false
	warn_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	warn_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	warn_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	warn_panel.offset_top = 24.0
	warn_panel.add_theme_stylebox_override("panel", _glass(0.4, 18.0))
	add_child(warn_panel)
	warn_label = Label.new()
	warn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	warn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warn_label.add_theme_font_override("font", GameStyle.font(&"head"))
	warn_label.add_theme_font_size_override("font_size", 24)
	warn_label.add_theme_color_override("font_color", GameStyle.BONE)
	warn_panel.add_child(warn_label)


# Orologio quasi invisibile in basso a destra: piccolo, spento, si intravede appena
func update_clock(text: String, _night: bool, _cycle_progress: float = 0.0) -> void:
	if clock_label != null and clock_label.text != text:
		clock_label.text = text


# Frase sussurrata a bassa visibilita' (sostituisce i banner dell'ora): compare, resta, svanisce piano
func show_subtle(text: String, duration: float = 5.0, color: Color = Color.TRANSPARENT, strong: bool = false) -> void:
	subtle_label.text = tr(text)
	if color.a > 0.0:
		subtle_label.add_theme_color_override("font_color", color)
	else:
		subtle_label.add_theme_color_override("font_color", GameStyle.PEACH)
	subtle_label.add_theme_font_size_override("font_size", UIStyle.fs(96 if strong else 34))
	subtle_label.add_theme_font_override("font", GameStyle.font(&"title" if strong else &"pixel"))
	if subtle_tween != null and subtle_tween.is_valid():
		subtle_tween.kill()
	subtle_label.visible = true
	subtle_label.modulate.a = 1.0
	subtle_label.scale = Vector2.ONE * (0.90 if strong else 0.96)
	subtle_tween = create_tween()
	subtle_tween.tween_property(subtle_label, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	subtle_tween.tween_interval(duration)
	subtle_tween.tween_callback(func():
		subtle_label.visible = false
		subtle_label.scale = Vector2.ONE
	)


# Rabbia (0..1): velo rosa pulsante sullo schermo e faccina arrabbiata
func set_rage(level: float) -> void:
	var was := rage_level
	rage_level = level
	if was > 0.01 and level <= 0.01:
		_update_face()
	rage_overlay.visible = level > 0.01
	if level > 0.01:
		var flick := 1.0 if int(Time.get_ticks_msec() / 90) % 5 != 0 else 0.4
		rage_overlay.color = Color(GameStyle.PINK, 0.18 * level * flick)
		face_label.text = "(ò_ó)"


# Mirino: lampo rosso e ingrandimento quando colpisci un nemico
func hit_marker() -> void:
	crosshair.pivot_offset = crosshair.size / 2.0
	crosshair.modulate = GameStyle.OCRA
	crosshair.scale = Vector2.ONE * 1.8
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(crosshair, "scale", Vector2.ONE, 0.18)
	tw.tween_property(crosshair, "modulate", GameStyle.BIANCO, 0.18)


func _build_vitals() -> void:
	var left_box := status_bar.get_meta("left_box") as VBoxContainer
	vitals_label = UIStyle.make_label("€ 20.00", 30, GameStyle.OCRA, &"head")
	vitals_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vitals_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(vitals_label)
	drunk_bar = _make_stat_bar(left_box, "HUD_DRUNK", GameStyle.PEACH)
	haze_bar = _make_stat_bar(left_box, "HUD_HAZE", GameStyle.SKY)
	# Frasi sussurrate (voce della coscienza): sopra i pannelli, al centro
	subtle_label = Label.new()
	subtle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtle_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	subtle_label.offset_left = -500.0
	subtle_label.offset_right = 500.0
	subtle_label.offset_top = -560.0
	subtle_label.offset_bottom = -510.0
	subtle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtle_label.add_theme_font_override("font", GameStyle.font(&"pixel"))
	subtle_label.add_theme_font_size_override("font_size", 34)
	subtle_label.add_theme_color_override("font_color", GameStyle.PEACH)
	subtle_label.visible = false
	add_child(subtle_label)
	rage_overlay = ColorRect.new()
	rage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rage_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	rage_overlay.visible = false
	add_child(rage_overlay)
	move_child(rage_overlay, 0)
	update_vitals(20.0, 0.0, 0.0)


func _make_stat_bar(parent: Control, title: String, color: Color) -> ProgressBar:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	var l := UIStyle.make_label(title, 17, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.custom_minimum_size.x = 120.0
	row.add_child(l)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.custom_minimum_size = Vector2(0.0, 8.0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(GameStyle.RADIUS)
	var back := StyleBoxFlat.new()
	back.set_corner_radius_all(GameStyle.RADIUS)
	back.bg_color = Color(GameStyle.NERO, 0.9)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	row.add_child(bar)
	return bar


# Schizzi di sangue sullo schermo (sotto gli elementi dell'interfaccia)
func splat_screen(count: int) -> void:
	for i in count:
		var sp := ScreenSplat.new()
		add_child(sp)
		move_child(sp, 1)


func update_kills(count: int) -> void:
	kills_label.text = tr("HUD_KILLS") % count


func set_crosshair_active(enabled: bool) -> void:
	crosshair.modulate = GameStyle.OCRA if enabled else GameStyle.BIANCO


# Lampo rosso a schermo quando il giocatore viene colpito
func flash_damage() -> void:
	if damage_tween != null and damage_tween.is_valid():
		damage_tween.kill()
	damage_flash.color = Color(GameStyle.PINK, 0.5)
	damage_tween = create_tween()
	damage_tween.tween_property(damage_flash, "color:a", 0.0, 0.04)
	damage_tween.tween_property(damage_flash, "color:a", 0.4, 0.0)
	damage_tween.tween_property(damage_flash, "color:a", 0.0, 0.12)
	face_label.text = "(>_<)"
	damage_tween.tween_callback(_update_face)


# Riquadro di dialogo in basso + audio (se il file esiste).
# Resta visibile per tutta la durata dell'audio (minimo min_duration).
func show_dialogue(text: String, sound_path: String = "", min_duration: float = 3.0) -> void:
	var sound_length := _play_sound(dialogue_audio, sound_path)
	# Un solo pannello di dialogo per tutto il gioco (DialogueBox)
	DialogueBox.get_box(self).show_caption("", tr(text), maxf(min_duration, sound_length + 1.0))


# Scritta sopra il dialogo + audio. Restituisce la durata dell'audio (0.0 se manca il file)
func show_drink_message(text: String, sound_path: String = "", min_duration: float = 1.5) -> float:
	drink_label.text = tr(text)
	var sound_length := _play_sound(drink_audio, sound_path)
	drink_tween = _show_for(drink_label, drink_tween, maxf(min_duration, sound_length), 0.3)
	return sound_length


# Grande scritta in alto + audio (se il file esiste)
func show_banner(text: String, sound_path: String = "", min_duration: float = 3.0) -> void:
	banner_label.text = tr(text)
	var sound_length := _play_sound(banner_audio, sound_path)
	banner_tween = _show_for(banner_label, banner_tween, maxf(min_duration, sound_length + 0.5), 0.5)


# Scritta verde sotto il banner + audio, per le missioni completate
func show_mission_complete(text: String, sound_path: String = "", min_duration: float = 4.0) -> void:
	mission_done_label.text = tr(text)
	var sound_length := _play_sound(mission_done_audio, sound_path)
	mission_done_tween = _show_for(mission_done_label, mission_done_tween, maxf(min_duration, sound_length + 0.5), 0.6)


func show_prompt(text: String) -> void:
	prompt_label.text = tr(text)
	prompt_label.visible = true


func hide_prompt() -> void:
	prompt_label.visible = false


# La faccina cambia con la vita, come nei primi Doom
func _update_face() -> void:
	var ratio := health_bar.value / maxf(health_bar.max_value, 1.0)
	face_label.text = "(o_o)" if ratio > 0.66 else ("(o_O)" if ratio > 0.33 else "(x_x)")


func _on_mission_updated(_mission: Mission) -> void:
	_refresh_mission_tracker()


func _on_mission_completed(mission: Mission) -> void:
	show_mission_complete(tr("HUD_MISSION_DONE") % mission.title, GamePaths.SFX_MISSION_COMPLETE)


# Pannello in alto a destra: orario, brano in riproduzione e obiettivi della missione.
# Le righe sono costruite da MissionView, lo stesso pannello usato nel menu di pausa:
# spunta verde per gli obiettivi fatti, testo e progresso in monospace.
func _refresh_mission_tracker() -> void:
	var active := MissionView.refresh_panel(tracker_panel)
	tracker_panel.visible = active
	if active == _tracker_shown:
		return
	_tracker_shown = active
	if _tracker_tween != null and _tracker_tween.is_valid():
		_tracker_tween.kill()
	if active:
		tracker_panel.scale = Vector2.ONE * 0.97
		_tracker_tween = create_tween()
		_tracker_tween.tween_property(tracker_panel, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _refresh_audio_label() -> void:
	var title: String = GamePaths.now_playing
	if title.is_empty() and is_instance_valid(GameRadio) and GameRadio.state == RadioPlayer.State.PLAYING:
		title = GameRadio.current_title()
	audio_label.visible = not title.is_empty()
	if audio_label.visible:
		audio_label.text = "♪ " + title


# Mostra un controllo per "duration" secondi e lo rimuove di colpo, senza dissolvenza.
func _show_for(control: Control, old_tween: Tween, duration: float, _fade: float) -> Tween:
	if old_tween != null and old_tween.is_valid():
		old_tween.kill()
	control.modulate.a = 1.0
	control.visible = true
	control.pivot_offset = control.size / 2.0
	control.scale = Vector2.ONE * 1.12
	create_tween().tween_property(control, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tween := create_tween()
	tween.tween_interval(duration)
	tween.tween_callback(control.hide)
	return tween


# Carica e riproduce un suono. Restituisce la durata in secondi
# (0.0 se il file non c'e': il gioco parte lo stesso)
func _play_sound(audio: AudioStreamPlayer, path: String) -> float:
	# Tutte le voci passano dalla regia audio: una alla volta, la piu' importante vince
	var prio := 1
	if audio == mission_done_audio:
		prio = 4
	elif audio == banner_audio:
		prio = 3
	elif audio == dialogue_audio:
		prio = 2
	return AudioDirector.play(path, 0.0, 1.0, prio)


# Suono "spara e dimentica": ogni chiamata ha il suo player, cosi' i suoni
# (soldi, telefono, sigaretta...) non si tagliano a vicenda
func play_sfx(path: String, volume_db: float = 0.0, pitch: float = 1.0) -> float:
	return AudioDirector.play(path, volume_db, pitch)


func _make_audio() -> AudioStreamPlayer:
	var audio := AudioStreamPlayer.new()
	audio.bus = GameSettings.BUS_SFX
	add_child(audio)
	return audio


# Barra di stato in basso, come nei primi Doom: vita, faccia, munizioni, uccisi
# Interfaccia "a vetro": due pannelli agli angoli (vita e stato a sinistra, munizioni a destra),
# missioni in alto a destra. Grandi, ma trasparenti e senza bordi pesanti.
func _glass(alpha: float = 0.5, margin: float = 22.0) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(GameStyle.NERO, clampf(alpha + 0.3, 0.0, 0.92))
	st.border_color = Color(GameStyle.OCRA, 0.72)
	st.set_border_width_all(1)
	st.border_width_left = 3
	st.set_corner_radius_all(GameStyle.RADIUS)
	st.set_content_margin_all(margin * 0.7)
	st.shadow_color = Color(GameStyle.NERO, 0.22)
	st.shadow_size = 3
	st.shadow_offset = Vector2(0.0, 2.0)
	return st


func _layout_hud() -> void:
	var vp := get_viewport().get_visible_rect().size
	var m := UIStyle.margin(vp)
	status_bar = PanelContainer.new()
	status_bar.add_theme_stylebox_override("panel", _glass(0.5, UIStyle.px(22.0, vp)))
	status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	status_bar.offset_left = m
	status_bar.offset_right = m + UIStyle.px(520.0, vp)
	status_bar.offset_top = -m
	status_bar.offset_bottom = -m
	status_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(status_bar)
	var left_box := VBoxContainer.new()
	left_box.add_theme_constant_override("separation", 12)
	status_bar.add_child(left_box)

	top_row = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 20)
	left_box.add_child(top_row)
	face_label = UIStyle.make_label("(o_o)", 40, GameStyle.OCRA, &"head")
	top_row.add_child(face_label)
	var health_box := VBoxContainer.new()
	health_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	health_box.add_theme_constant_override("separation", 4)
	top_row.add_child(health_box)
	health_value = UIStyle.make_label("100", 34, GameStyle.BIANCO, &"mono_bold")
	health_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	health_box.add_child(health_value)
	health_bar.reparent(health_box)
	health_bar.show_percentage = false
	health_bar.custom_minimum_size = Vector2(0.0, 14.0)
	health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = GameStyle.BORDEAUX
	fill.set_corner_radius_all(GameStyle.RADIUS)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(GameStyle.NERO, 0.9)
	back.border_color = Color(GameStyle.OCRA, 0.4)
	back.set_border_width_all(1)
	back.set_corner_radius_all(GameStyle.RADIUS)
	health_bar.add_theme_stylebox_override("fill", fill)
	health_bar.add_theme_stylebox_override("background", back)
	left_box.set_meta("box", true)
	status_bar.set_meta("left_box", left_box)

	# Munizioni e uccisioni in basso a destra
	ammo_panel = PanelContainer.new()
	ammo_panel.add_theme_stylebox_override("panel", _glass(0.5, UIStyle.px(22.0, vp)))
	ammo_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_panel.offset_left = -(m + UIStyle.px(280.0, vp))
	ammo_panel.offset_right = -m
	ammo_panel.offset_top = -m
	ammo_panel.offset_bottom = -m
	ammo_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(ammo_panel)
	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 2)
	ammo_panel.add_child(right_box)
	ammo_panel.set_meta("right_box", right_box)
	weapon_label = UIStyle.make_label("DIOCANER", 18, GameStyle.OCRA)
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_box.add_child(weapon_label)
	var caption := UIStyle.make_label("CARTUCCE", 16, GameStyle.OCRA)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_box.add_child(caption)
	ammo_label.reparent(right_box)
	ammo_label.custom_minimum_size = Vector2.ZERO
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.add_theme_font_override("font", GameStyle.font(&"mono_bold"))
	ammo_label.add_theme_font_size_override("font_size", UIStyle.fs(52))


# Layout per Android: i pulsanti touch occupano gli angoli di destra e lo joystick quello in basso a sinistra,
# quindi l'HUD si sposta dove non coprono i testi (e viceversa): vita e missioni in alto a sinistra,
# a destra del radar (che sta in 36..266 px), munizioni in basso al centro, messaggi centrali piu' stretti.
func _apply_touch_layout() -> void:
	var ins := TouchControls.safe_insets(get_viewport().get_visible_rect().size)
	var x0 := 36.0 + MiniMap.DIAMETER + 24.0 + ins.x  # subito a destra del radar
	status_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	status_bar.offset_left = x0
	status_bar.offset_right = x0 + UIStyle.px(340.0)
	status_bar.offset_top = 28.0 + ins.y
	status_bar.offset_bottom = 28.0 + ins.y
	status_bar.grow_vertical = Control.GROW_DIRECTION_END
	tracker_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tracker_panel.offset_left = x0
	tracker_panel.offset_right = x0 + UIStyle.px(340.0)
	tracker_panel.offset_top = 230.0 + ins.y
	tracker_panel.offset_bottom = 230.0 + ins.y
	tracker_panel.grow_vertical = Control.GROW_DIRECTION_END
	ammo_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	ammo_panel.offset_left = -150.0
	ammo_panel.offset_right = 150.0
	ammo_panel.offset_top = -28.0 - ins.w
	ammo_panel.offset_bottom = -28.0 - ins.w
	ammo_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for l in [banner_label, mission_done_label]:
		l.offset_left = -330.0
		l.offset_right = 330.0
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner_label.offset_top = 135.0
	banner_label.offset_bottom = 215.0
	banner_label.add_theme_font_size_override("font_size", 52)
	mission_done_label.offset_top = 225.0
	mission_done_label.offset_bottom = 295.0
	mission_done_label.add_theme_font_size_override("font_size", 40)


func _build_damage_flash() -> void:
	damage_flash = ColorRect.new()
	damage_flash.color = Color(GameStyle.BORDEAUX, 0.0)
	damage_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(damage_flash)
	# Sotto barra della vita e munizioni
	move_child(damage_flash, 0)


var reticle: Reticle


# Mirino disegnato al posto del piccolo "+": resta centrato e si allarga col fucile
func _build_reticle() -> void:
	crosshair.text = ""
	reticle = Reticle.new()
	reticle.position = Vector2(10.0, 12.0)
	crosshair.add_child(reticle)
	crosshair.visible = false   # il mirino compare solo tenendo premuto il tasto destro


var _marker_until_msec := 0


func set_aiming(aiming: bool) -> void:
	var want_visible := aiming or Time.get_ticks_msec() < _marker_until_msec
	if crosshair.visible != want_visible:
		crosshair.visible = want_visible


# Hit marker: una X rossa al centro a ogni uccisione, anche senza mirare
func kill_marker() -> void:
	_marker_until_msec = Time.get_ticks_msec() + 220
	if reticle != null:
		reticle.pop()
	crosshair.visible = true


func _build_kill_feed() -> void:
	kill_feed = VBoxContainer.new()
	kill_feed.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	kill_feed.offset_left = 28.0
	kill_feed.offset_right = 330.0
	kill_feed.offset_top = -170.0
	kill_feed.offset_bottom = -142.0
	kill_feed.grow_vertical = Control.GROW_DIRECTION_BEGIN
	kill_feed.alignment = BoxContainer.ALIGNMENT_END
	kill_feed.add_theme_constant_override("separation", 4)
	kill_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(kill_feed)


# Una riga per uccisione, in stile kill feed: resta 2,6 s e scorre verso l'alto.
func add_kill_feed(victim: String, total: int, combo: int = 0) -> void:
	if kill_feed == null:
		return
	var line := Label.new()
	var suffix := "" if combo < 2 else "   ×%d" % combo
	line.text = "✝  %s   [%d]%s" % [victim, total, suffix]
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	line.add_theme_font_override("font", GameStyle.font(&"head"))
	line.add_theme_font_size_override("font_size", 19)
	line.add_theme_color_override("font_color", GameStyle.OCRA if combo < 3 else GameStyle.GOLD)
	line.add_theme_color_override("font_outline_color", GameStyle.NERO)
	line.add_theme_constant_override("outline_size", 6)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kill_feed.add_child(line)
	while kill_feed.get_child_count() > 5:
		var old := kill_feed.get_child(0)
		kill_feed.remove_child(old)
		old.queue_free()
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(2.6)
	tw.tween_property(line, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func():
		if is_instance_valid(line):
			kill_feed.remove_child(line)
			line.queue_free())


# Numero di danno fluttuante proiettato dalla posizione 3D del colpo.
func show_damage(amount: int, world_pos: Vector3, crit: bool = false) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var screen := cam.unproject_position(world_pos)
	var label := Label.new()
	label.text = str(amount) if not crit else str(amount) + "!"
	label.position = screen + Vector2(randf_range(-14.0, 14.0), -26.0)
	label.add_theme_font_override("font", GameStyle.font(&"head"))
	label.add_theme_font_size_override("font_size", 30 if crit else 24)
	label.add_theme_color_override("font_color", GameStyle.GOLD if crit else GameStyle.BIANCO)
	label.add_theme_color_override("font_outline_color", GameStyle.NERO)
	label.add_theme_constant_override("outline_size", 7)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(label, "position", label.position + Vector2(0.0, -54.0), 0.65).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(label, "modulate:a", 0.0, 0.65)
	tw.tween_callback(label.queue_free)


func set_reticle_wide(wide: bool) -> void:
	if reticle != null:
		reticle.gap = 15.0 if wide else 5.0
		reticle.queue_redraw()


func _build_kills_counter() -> void:
	kills_label = UIStyle.make_label(tr("HUD_KILLS") % 0, 20, GameStyle.BIANCO)
	kills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	(ammo_panel.get_meta("right_box") as VBoxContainer).add_child(kills_label)


func _build_prompt() -> void:
	prompt_label = Label.new()
	prompt_label.visible = false
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label.set_anchors_preset(Control.PRESET_CENTER)
	prompt_label.offset_left = -300.0
	prompt_label.offset_right = 300.0
	prompt_label.offset_top = 80.0
	prompt_label.offset_bottom = 130.0
	_style_big_label(prompt_label, 32, GameStyle.BONE)
	add_child(prompt_label)


func _build_mission_tracker() -> void:
	var vp := get_viewport().get_visible_rect().size
	var m := UIStyle.margin(vp)
	tracker_panel = MissionView.create_panel(vp, 0.45)
	tracker_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tracker_panel.offset_left = -(m + UIStyle.px(430.0, vp))
	tracker_panel.offset_right = -m
	tracker_panel.offset_top = m
	tracker_panel.offset_bottom = m
	tracker_panel.grow_vertical = Control.GROW_DIRECTION_END
	add_child(tracker_panel)

	# Orologio e brano in riproduzione sopra le righe degli obiettivi.
	var box := tracker_panel.get_meta("box") as VBoxContainer
	clock_label = UIStyle.make_label("", 22, Color(GameStyle.OCRA, 0.85), &"mono")
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(clock_label)
	box.move_child(clock_label, 0)
	audio_label = UIStyle.make_label("", 15, Color(GameStyle.BIANCO, 0.6), &"mono")
	audio_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	audio_label.visible = false
	box.add_child(audio_label)
	box.move_child(audio_label, 1)


func _build_dialogue() -> void:
	dialogue_audio = _make_audio()


func _build_drink_message() -> void:
	drink_label = Label.new()
	drink_label.visible = false
	drink_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# In basso al centro, subito sopra il riquadro di dialogo
	drink_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	drink_label.offset_left = -300.0
	drink_label.offset_right = 300.0
	drink_label.offset_top = -500.0
	drink_label.offset_bottom = -430.0
	_style_big_label(drink_label, 44)
	add_child(drink_label)

	drink_audio = _make_audio()


func _build_banner() -> void:
	banner_label = Label.new()
	banner_label.visible = false
	banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# In alto al centro
	banner_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_label.offset_left = -600.0
	banner_label.offset_right = 600.0
	banner_label.offset_top = 120.0
	banner_label.offset_bottom = 200.0
	_style_big_label(banner_label, 64)
	add_child(banner_label)

	banner_audio = _make_audio()


func _build_mission_done() -> void:
	mission_done_label = Label.new()
	mission_done_label.visible = false
	mission_done_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# In alto al centro, sotto il banner
	mission_done_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	mission_done_label.offset_left = -600.0
	mission_done_label.offset_right = 600.0
	mission_done_label.offset_top = 210.0
	mission_done_label.offset_bottom = 280.0
	_style_big_label(mission_done_label, 48, GameStyle.GREEN)
	add_child(mission_done_label)

	mission_done_audio = _make_audio()


# Testo grande con contorno nero (leggibile su qualsiasi sfondo)
func _style_big_label(label: Label, font_size: int, color: Color = GameStyle.BONE) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", GameStyle.font(&"head"))
	label.add_theme_font_size_override("font_size", UIStyle.fs(font_size))
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", GameStyle.NERO)
	label.add_theme_constant_override("outline_size", UIStyle.fs(6) as int)


# Lo stesso effetto "smagliante" di MO/TE (show_subtle con strong=true), ma su
# un layer dedicato: resta visibile mentre la HUD normale e' nascosta dalle
# sequenze speciali. Stile e tween sono identici a show_subtle(..., strong=true).
var _cinematic_layer: CanvasLayer
var _cinematic_label: Label
var _cinematic_tween: Tween


func show_cinematic_text(text: String, duration: float = 0.35) -> void:
	if not is_instance_valid(_cinematic_layer):
		_cinematic_layer = CanvasLayer.new()
		_cinematic_layer.layer = 70
		var host := get_tree().current_scene if get_tree() != null else null
		if host == null:
			return
		host.add_child(_cinematic_layer)
		_cinematic_label = Label.new()
		_cinematic_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cinematic_label.set_anchors_preset(Control.PRESET_CENTER)
		_cinematic_label.offset_left = -900.0
		_cinematic_label.offset_right = 900.0
		_cinematic_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_cinematic_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_cinematic_label.add_theme_font_override("font", GameStyle.font(&"title"))
		_cinematic_label.add_theme_font_size_override("font_size", UIStyle.fs(96))
		_cinematic_label.add_theme_color_override("font_color", GameStyle.PEACH)
		_cinematic_label.visible = false
		_cinematic_layer.add_child(_cinematic_label)
	_cinematic_label.text = tr(text)
	_cinematic_label.visible = true
	_cinematic_label.modulate.a = 1.0
	_cinematic_label.scale = Vector2.ONE * 0.90
	if _cinematic_tween != null and _cinematic_tween.is_valid():
		_cinematic_tween.kill()
	_cinematic_tween = create_tween()
	_cinematic_tween.tween_property(_cinematic_label, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_cinematic_tween.tween_interval(duration)
	_cinematic_tween.tween_callback(func():
		if is_instance_valid(_cinematic_label):
			_cinematic_label.visible = false
	)


func hide_cinematic_text() -> void:
	if _cinematic_tween != null and _cinematic_tween.is_valid():
		_cinematic_tween.kill()
	if is_instance_valid(_cinematic_label):
		_cinematic_label.visible = false
