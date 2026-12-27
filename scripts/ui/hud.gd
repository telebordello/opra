class_name GameUI
extends CanvasLayer

@onready var ammo_label: Label = $AmmoLabel
@onready var crosshair: Label = $Crosshair

# Elementi creati da codice
var ammo_panel: NoirAmmoPanel
var _fx: HudFx
var ammo_max_label: Label
var _bullet_icon: NoirBulletIcon

var _hp_ratio := 1.0
var vitals_label: Label
var shown_cash: float = 20.0
var pending_spend: float = 0.0
var _cash_true: float = 20.0
var _cash_target: float = 20.0
var _cash_tween: Tween
var _haze_v := 0.0
var _last_ammo := -1
var rage_level := 0.0
var _ammo_plain: Label
var _cash_plain: Label
var _dive_box: VBoxContainer
var _dive_bar: ProgressBar
var _mucus_box: VBoxContainer
var _mucus_bar: ProgressBar

# Tracker obiettivi (alto a destra) e prompt di interazione (centro basso).
var _mission_panel: PanelContainer
var _mission_dirty := true
var _prompt_label: Label
var _prompt_poll := 0.0

# Layout dei due nuovi elementi, in coordinate di riferimento 1920x1080.
const MISSION_PANEL_WIDTH := 420.0
const MISSION_PANEL_FRACTION := 0.38   # al massimo questa quota della larghezza schermo
const PROMPT_WIDTH := 360.0            # semilarghezza del prompt
const PROMPT_HEIGHT := 46.0
const PROMPT_BOTTOM := 150.0           # distanza dal bordo inferiore
const PROMPT_POLL_SECONDS := 0.1       # il prompt si aggiorna 10 volte al secondo


# Effetti a schermo dello sfaso: vene negli occhi (shader) con dissolvenza
# in entrata/uscita guidata da _haze_v. Nessuno slider: il valore resta
# leggibile solo dagli archi della minimappa.


func _ready() -> void:
	_layout_hud()
	_fx = HudFx.new()
	add_child(_fx)
	_fx.build(self)
	_build_reticle()
	_build_vitals()
	_build_plain_ammo()
	_build_dive_bar()
	_build_mucus_bar()
	_build_party_panel()
	_build_mission_tracker()
	_build_interaction_prompt()
	_connect_story_signals()
	if TouchControls.is_mobile():
		_apply_touch_layout()
	UIStyle.apply_font(self)
	call_deferred("_maybe_start_tutorial")


# Primo avvio: walkthrough automatico (poi si riapre dalle impostazioni).
func _maybe_start_tutorial() -> void:
	# Mai nei run headless (test/CI): il tutorial mette in pausa l'albero.
	if DisplayServer.get_name() == "headless":
		return
	var t := get_node_or_null("/root/Tutorial")
	if t != null and bool(t.call("should_auto_start")):
		t.call("start", self)




func update_health(current: float, maximum: float = 100.0) -> void:
	_hp_ratio = clampf(current / maxf(maximum, 1.0), 0.0, 1.0)
	# Niente numero/barra vita a schermo: sotto il 35% parla il sangue (HudFx).
func update_ammo(count: int, maximum: int, melee: bool = false) -> void:
	_last_ammo = count
	if melee:
		ammo_label.text = "â€”"
		if ammo_max_label != null:
			ammo_max_label.text = ""
		ammo_label.modulate = NoirTokens.TEXT
		_set_bullet_visible(false)
		if _ammo_plain != null:
			_ammo_plain.text = "—"
		return
	# Numero grande (display), riserva piccola.
	ammo_label.text = str(count)
	_set_bullet_visible(true)
	if ammo_max_label != null:
		ammo_max_label.text = " / %d" % maximum
	# Poche cartucce: il contatore vira al rosso pericolo
	ammo_label.modulate = NoirTokens.PERICOLO if maximum > 0 and float(count) / float(maximum) <= 0.2 else NoirTokens.TEXT
	if _ammo_plain != null:
		_ammo_plain.text = "%d /%d" % [count, maximum]
		_ammo_plain.modulate = ammo_label.modulate


func _set_bullet_visible(v: bool) -> void:
	if _bullet_icon != null:
		_bullet_icon.visible = v


# Feedback visivo quando si ricarica o si raccolgono munizioni.
func pulse_ammo() -> void:
	if ammo_label == null:
		return
	ammo_label.pivot_offset = Vector2(0.0, ammo_label.size.y / 2.0)
	ammo_label.scale = Vector2.ONE * 1.3
	var tw := create_tween()
	tw.tween_property(ammo_label, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)





func set_ammo_visible(value: bool) -> void:
	if _ammo_plain != null:
		_ammo_plain.visible = value
	if _cash_plain != null:
		_cash_plain.visible = value


func update_vitals(cash: float, drunk: float, haze: float) -> void:
	if vitals_label == null:
		return
	_cash_true = cash
	_haze_v = haze
	_sync_cash()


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
	_pulse_cash(NoirTokens.GREEN if gained else NoirTokens.BLOOD)


func _set_shown_cash(value: float) -> void:
	shown_cash = value
	vitals_label.text = "â‚¬ %.2f" % value
	if _cash_plain != null:
		_cash_plain.text = "â‚¬ %.2f" % value


# Colpo di colore e di scala sul contatore dei soldi
func _pulse_cash(color: Color) -> void:
	vitals_label.pivot_offset = Vector2(0.0, vitals_label.size.y / 2.0)
	vitals_label.add_theme_color_override("font_color", color)
	vitals_label.scale = Vector2.ONE * 1.35
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(vitals_label, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(c: Color): vitals_label.add_theme_color_override("font_color", c), color, NoirTokens.SODIO, 0.8)


# Registra una spesa: il suono e l'addebito sul display arrivano dopo "delay" secondi
func queue_spend(amount: float, delay: float, sound_path: String = "") -> void:
	pending_spend += amount
	_sync_cash()
	await get_tree().create_timer(delay, true, false, true).timeout
	pending_spend = maxf(0.0, pending_spend - amount)
	if sound_path != "":
		play_sfx(sound_path)
	_sync_cash()
	_floating_text("-â‚¬ %.2f" % amount, NoirTokens.BLOOD)


# Scritta che scivola verso il basso e svanisce, accanto al contatore
func _floating_text(text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.position = vitals_label.global_position + Vector2(190.0, 0.0)
	l.add_theme_font_size_override("font_size", UIStyle.fs(30))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", NoirTokens.NERO)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_font_override("font", NoirTokens.font())
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "position:y", l.position.y + 46.0, 1.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)


# Contatore munizioni nudo (da riferimento): sola scritta bianca in basso a
# destra, niente pannello. Il pannello trapezoidale resta in scena ma nascosto
# (ospita ancora gli-dati interni), i soldi stanno sopra la scritta.
func _build_plain_ammo() -> void:
	if ammo_panel != null:
		ammo_panel.visible = false
	_cash_plain = Label.new()
	_cash_plain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cash_plain.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_cash_plain.offset_left = -230.0
	_cash_plain.offset_right = -24.0
	_cash_plain.offset_top = -98.0
	_cash_plain.offset_bottom = -72.0
	_cash_plain.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_cash_plain.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_cash_plain.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cash_plain.add_theme_font_override("font", NoirTokens.font(&"mono_bold"))
	_cash_plain.add_theme_font_size_override("font_size", 18)
	_cash_plain.add_theme_color_override("font_color", NoirTokens.SODIO)
	add_child(_cash_plain)
	_ammo_plain = Label.new()
	_ammo_plain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_plain.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo_plain.offset_left = -280.0
	_ammo_plain.offset_right = -24.0
	_ammo_plain.offset_top = -66.0
	_ammo_plain.offset_bottom = -14.0
	_ammo_plain.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_ammo_plain.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_ammo_plain.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_plain.add_theme_font_override("font", NoirTokens.font(&"mono_bold"))
	_ammo_plain.add_theme_font_size_override("font_size", 36)
	_ammo_plain.add_theme_color_override("font_color", NoirTokens.TEXT)
	_ammo_plain.add_theme_color_override("font_outline_color", NoirTokens.INK)
	_ammo_plain.add_theme_constant_override("outline_size", 6)
	_ammo_plain.text = ""
	add_child(_ammo_plain)


# Barra tuffo bullet-time (W+S): label sopra lo slider, si svuota alla fine.
func _build_dive_bar() -> void:
	_dive_box = VBoxContainer.new()
	_dive_box.add_to_group("tutorial_dive")
	_dive_box.add_theme_constant_override("separation", 2)
	_dive_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_dive_box.offset_left = -170.0
	_dive_box.offset_right = 170.0
	_dive_box.offset_top = 16.0
	_dive_box.offset_bottom = 86.0
	_dive_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_dive_box.grow_vertical = Control.GROW_DIRECTION_END
	var lab := UIStyle.make_label("S'AFFUNNÀ!!!", 40, NoirTokens.PERICOLO, &"title")
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dive_box.add_child(lab)
	_dive_bar = ProgressBar.new()
	_dive_bar.custom_minimum_size = Vector2(340.0, 16.0)
	_dive_bar.min_value = 0.0
	_dive_bar.max_value = 100.0
	_dive_bar.value = 100.0
	_dive_bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.04, 0.04, 0.85)
	bg.border_color = NoirTokens.OCRA
	bg.set_border_width_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = NoirTokens.BLOOD
	_dive_bar.add_theme_stylebox_override("background", bg)
	_dive_bar.add_theme_stylebox_override("fill", fill)
	_dive_box.add_child(_dive_bar)
	_dive_box.visible = false
	_dive_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dive_box)


# Barra carica muco (SHIFT premuto): si riempie tenendo premuto, sputi rilasciando.
func _build_mucus_bar() -> void:
	_mucus_box = VBoxContainer.new()
	_mucus_box.add_theme_constant_override("separation", 1)
	_mucus_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_mucus_box.offset_left = -150.0
	_mucus_box.offset_right = 150.0
	_mucus_box.offset_top = -150.0
	_mucus_box.offset_bottom = -104.0
	_mucus_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_mucus_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var lab := UIStyle.make_label("MUCO", 20, NoirTokens.ACIDO, &"mono_bold")
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mucus_box.add_child(lab)
	_mucus_bar = ProgressBar.new()
	_mucus_bar.custom_minimum_size = Vector2(300.0, 12.0)
	_mucus_bar.min_value = 0.0
	_mucus_bar.max_value = 100.0
	_mucus_bar.value = 0.0
	_mucus_bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.05, 0.04, 0.85)
	bg.border_color = NoirTokens.BORDER_ASH
	bg.set_border_width_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = NoirTokens.ACIDO
	_mucus_bar.add_theme_stylebox_override("background", bg)
	_mucus_bar.add_theme_stylebox_override("fill", fill)
	_mucus_box.add_child(_mucus_bar)
	_mucus_box.visible = false
	_mucus_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mucus_box)


func set_mucus_charge(frac: float) -> void:
	if _mucus_box == null:
		return
	_mucus_box.visible = frac > 0.001
	if _mucus_bar != null:
		_mucus_bar.value = clampf(frac, 0.0, 1.0) * 100.0


func set_dive_progress(frac: float) -> void:
	if _dive_box == null:
		return
	_dive_box.visible = frac > 0.001
	if _dive_bar != null:
		_dive_bar.value = clampf(frac, 0.0, 1.0) * 100.0


# --- Squadra: pannello persistente (compare solo col Party attivo) -----------

var _party_panel: VBoxContainer
var _party_rows: Array[Label] = []


func _build_party_panel() -> void:
	_party_panel = VBoxContainer.new()
	_party_panel.add_to_group("tutorial_party")
	_party_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_party_panel.offset_left = UIStyle.px(24.0)
	_party_panel.offset_bottom = -UIStyle.px(150.0)
	_party_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_party_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party_panel.add_theme_constant_override("separation", 2)
	_party_panel.visible = false
	add_child(_party_panel)
	for i in range(3):
		var l := UIStyle.make_label("", 17, NoirTokens.TEXT, &"mono")
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.visible = false
		_party_panel.add_child(l)
		_party_rows.append(l)


func _update_party_panel() -> void:
	if _party_panel == null:
		return
	var party := get_node_or_null("/root/Party")
	var members: Array = party.members if party != null else []
	_party_panel.visible = not members.is_empty()
	for i in range(_party_rows.size()):
		var row := _party_rows[i]
		if i >= members.size():
			row.visible = false
			continue
		var m = members[i]
		if m == null or not is_instance_valid(m):
			row.visible = false
			continue
		row.visible = true
		var hp_ratio := float(m.health) / maxf(1.0, float(m.profile.max_health))
		var state := "A TERRA" if bool(m.get("downed")) else PartyMember.order_name(m.order)
		row.text = "%s  %d%%  %s" % [m.profile.display_name.to_upper(), roundi(hp_ratio * 100.0), state]
		row.add_theme_color_override("font_color", NoirTokens.PERICOLO if hp_ratio < 0.35 else NoirTokens.TEXT)


# --- Tracker obiettivi attivi: pannello sempre acceso in alto a destra --------

func _build_mission_tracker() -> void:
	var vp := get_viewport().get_visible_rect().size
	var m := UIStyle.margin(vp)
	var ins := TouchControls.safe_insets(vp)
	var width := minf(UIStyle.px(MISSION_PANEL_WIDTH, vp), vp.x * MISSION_PANEL_FRACTION)
	_mission_panel = MissionView.create_panel(vp, 0.42)
	_mission_panel.name = "MissionTracker"
	_mission_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mission_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_mission_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_mission_panel.grow_vertical = Control.GROW_DIRECTION_END
	_mission_panel.offset_top = m + ins.y
	_mission_panel.offset_bottom = m + ins.y
	_mission_panel.offset_right = -m - ins.z
	_mission_panel.offset_left = -m - ins.z - width
	_mission_panel.visible = false
	add_child(_mission_panel)


# Il pannello si ricostruisce solo quando la storia lo segnala: niente polling.
func _connect_story_signals() -> void:
	var story := get_node_or_null("/root/StoryManager")
	if story == null:
		return
	var on_progress := Callable(self, "_on_story_progress_changed")
	if not story.is_connected("story_progress_changed", on_progress):
		story.connect("story_progress_changed", on_progress)
	var missions := story.get("mission_manager") as Node
	if missions == null:
		return
	var on_mission := Callable(self, "_on_mission_progress_changed")
	if missions.has_signal("mission_progress_changed"):
		if not missions.is_connected("mission_progress_changed", on_mission):
			missions.connect("mission_progress_changed", on_mission)


func _on_story_progress_changed() -> void:
	_mission_dirty = true


func _on_mission_progress_changed(_mission_id: String, _objective_id: String, _progress: int, _target: int) -> void:
	_mission_dirty = true


# Aggiornamento differito a _process: piu' segnali nello stesso frame non
# duplicano le righe (MissionView le libera a fine frame).
func _refresh_mission_tracker_if_dirty() -> void:
	if not _mission_dirty:
		return
	_mission_dirty = false
	if _mission_panel == null:
		return
	var missions: Node = null
	var story := get_node_or_null("/root/StoryManager")
	if story != null:
		missions = story.get("mission_manager") as Node
	var active: Array = []
	if missions != null:
		var active_value: Variant = missions.get("active_missions")
		if active_value is Array:
			active = active_value
	_mission_panel.visible = not active.is_empty()
	if _mission_panel.visible:
		MissionView.refresh_panel(_mission_panel)


# --- Prompt di interazione: etichetta vicino al centro basso -------------------

func _build_interaction_prompt() -> void:
	var vp := get_viewport().get_visible_rect().size
	var ins := TouchControls.safe_insets(vp)
	var half_w := minf(UIStyle.px(PROMPT_WIDTH, vp), vp.x * 0.40)
	var bottom := minf(UIStyle.px(PROMPT_BOTTOM, vp) + ins.w, vp.y * 0.30)
	var height := minf(UIStyle.px(PROMPT_HEIGHT, vp), vp.y * 0.08)
	_prompt_label = UIStyle.make_label("", 24, NoirTokens.SODIO, &"mono_bold")
	_prompt_label.name = "InteractionPrompt"
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.clip_text = true
	_prompt_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_prompt_label.add_theme_color_override("font_outline_color", NoirTokens.INK)
	_prompt_label.add_theme_constant_override("outline_size", UIStyle.fs(6, vp))
	_prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt_label.offset_left = -half_w
	_prompt_label.offset_right = half_w
	_prompt_label.offset_top = -bottom - height
	_prompt_label.offset_bottom = -bottom
	_prompt_label.visible = false
	add_child(_prompt_label)


# Polling leggero (10 Hz): si paga il giro nel gruppo solo quando serve.
func _update_interaction_prompt(delta: float) -> void:
	if _prompt_label == null:
		return
	_prompt_poll -= delta
	if _prompt_poll > 0.0:
		return
	_prompt_poll = PROMPT_POLL_SECONDS
	var text := _nearest_prompt()
	_prompt_label.visible = not text.is_empty()
	if _prompt_label.visible:
		_prompt_label.text = text


# Testo del prompt piu' vicino, vuoto quando non va mostrato.
func _nearest_prompt() -> String:
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	if player == null:
		return ""
	if bool(player.get("is_dead")) or bool(player.get("phone_out")) or bool(player.get("story_movement_locked")):
		return ""
	if _dialogue_open():
		return ""
	var target := Interactable.nearest(get_tree(), player.global_position)
	if target == null or target.is_queued_for_deletion():
		return ""
	var dx := target.global_position.x - player.global_position.x
	var dz := target.global_position.z - player.global_position.z
	if sqrt(dx * dx + dz * dz) > target.interact_range:
		return ""
	return target.prompt_text()


# DialogueBox aperta sia nei dialoghi bloccanti sia in quelli di missione.
func _dialogue_open() -> bool:
	var box := get_tree().get_first_node_in_group("dialogue_box")
	if box == null:
		return false
	var panel := box.get("panel") as Control
	return panel != null and panel.visible


func _process(delta: float) -> void:
	_update_party_panel()
	_refresh_mission_tracker_if_dirty()
	_update_interaction_prompt(delta)
	if ammo_panel != null:
		ammo_panel.rotation = deg_to_rad(-2.0)
		ammo_panel.pivot_offset = ammo_panel.size * Vector2(0.5, 0.5)
	if _fx != null:
		_fx.update_screen(delta, _haze_v, rage_level, _hp_ratio)
	# con dissolvenza morbida in entrata e in uscita.
	# Munizioni quasi finite: lampeggiano
	if _last_ammo >= 0 and _last_ammo <= 5:
		ammo_label.modulate = NoirTokens.PERICOLO.lerp(NoirTokens.TEXT, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012))
		if _ammo_plain != null:
			_ammo_plain.modulate = ammo_label.modulate
	elif _last_ammo > 5:
		ammo_label.modulate = NoirTokens.TEXT
		if _ammo_plain != null:
			_ammo_plain.modulate = NoirTokens.TEXT


# Rabbia (0..1): velo rosa pulsante sullo schermo e faccina arrabbiata
func set_rage(level: float) -> void:
	rage_level = level
	if _fx != null:
		_fx.set_rage(level)
func hit_marker() -> void:
	crosshair.pivot_offset = crosshair.size / 2.0
	crosshair.modulate = NoirTokens.OCRA
	crosshair.scale = Vector2.ONE * 1.8
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(crosshair, "scale", Vector2.ONE, 0.18)
	tw.tween_property(crosshair, "modulate", NoirTokens.BIANCO, 0.18)


func _build_vitals() -> void:
	# Soldi: riga piccola in cima al pannello munizioni. Niente pannello vita:
	# ebbrezza e sfaso stanno sugli archi della minimappa, la vita nel sangue.
	var right_box := ammo_panel.get_meta("right_box") as VBoxContainer
	vitals_label = UIStyle.make_label("â‚¬ 20.00", 17, NoirTokens.SODIO, &"mono_bold")
	vitals_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_box.add_child(vitals_label)
	right_box.move_child(vitals_label, 0)

	update_vitals(20.0, 0.0, 0.0)


# (Le barre ebbrezza/sfaso non esistono piu': i valori stanno sugli archi
# della minimappa, vedi scripts/map/minimap.gd.)


func flash_damage() -> void:
	if _fx != null:
		_fx.flash_damage()
func play_sfx(path: String, volume_db: float = 0.0, pitch: float = 1.0) -> float:
	return AudioDirector.play(path, volume_db, pitch)


# Barra di stato in basso, come nei primi Doom: vita, faccia, munizioni, uccisi
# Interfaccia "a vetro": due pannelli agli angoli (vita e stato a sinistra, munizioni a destra),
# missioni in alto a destra. Grandi, ma trasparenti e senza bordi pesanti.
func _layout_hud() -> void:
	# Niente pannello vita/ebbrezza: la vita si legge dal sangue a schermo
	# (vignetta + schizzi sotto il 35%), ebbrezza/sfaso dagli archi della
	# minimappa. Resta solo il pannello munizioni, piccolo e traslucido.
	var vp := get_viewport().get_visible_rect().size
	var m := UIStyle.margin(vp)
	# La barra vita di scena resta nel codice (valore per faccia/danger del
	# filtro retro) ma non si vede piu'.

	# Munizioni compatte in basso a destra: soldi sopra (aggiunti da
	# _build_vitals), arma piccola, numero, uccisioni piccole sotto.
	ammo_panel = NoirAmmoPanel.new()
	ammo_panel.add_to_group("tutorial_ammo")
	ammo_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Compatto: ancorato all'angolo e auto-dimensionato sul contenuto.
	ammo_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_panel.offset_left = 0.0
	ammo_panel.offset_right = -m
	ammo_panel.offset_top = 0.0
	ammo_panel.offset_bottom = -m
	ammo_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ammo_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(ammo_panel)
	var margin_box := MarginContainer.new()
	margin_box.add_theme_constant_override("margin_left", int(UIStyle.px(30.0, vp)))
	margin_box.add_theme_constant_override("margin_right", int(UIStyle.px(16.0, vp)))
	margin_box.add_theme_constant_override("margin_top", int(UIStyle.px(10.0, vp)))
	margin_box.add_theme_constant_override("margin_bottom", int(UIStyle.px(10.0, vp)))
	ammo_panel.add_child(margin_box)
	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 1)
	margin_box.add_child(right_box)
	ammo_panel.set_meta("right_box", right_box)
	var ammo_row := HBoxContainer.new()
	ammo_row.alignment = BoxContainer.ALIGNMENT_END
	ammo_row.add_theme_constant_override("separation", 5)
	right_box.add_child(ammo_row)
	_bullet_icon = NoirBulletIcon.new()
	_bullet_icon.custom_minimum_size = Vector2(UIStyle.px(15.0, vp), UIStyle.px(38.0, vp))
	_bullet_icon.size_flags_vertical = Control.SIZE_SHRINK_END
	ammo_row.add_child(_bullet_icon)
	ammo_label.reparent(ammo_row)
	ammo_label.text = "30"
	ammo_label.custom_minimum_size = Vector2.ZERO
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	ammo_label.add_theme_font_override("font", NoirTokens.font(&"title"))
	ammo_label.add_theme_font_size_override("font_size", UIStyle.fs(48))
	ammo_max_label = UIStyle.make_label(" / 30", 19, NoirTokens.TEXT_DIM, &"mono_bold")
	ammo_max_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	ammo_row.add_child(ammo_max_label)


# Layout per Android: i pulsanti touch occupano il lato destro, joystick e
# minimappa il basso a sinistra (minimappa nell'angolo, joystick appena sopra).
# Munizioni in basso al centro.
func _apply_touch_layout() -> void:
	var ins := TouchControls.safe_insets(get_viewport().get_visible_rect().size)
	ammo_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	ammo_panel.offset_left = -120.0
	ammo_panel.offset_right = 120.0
	ammo_panel.offset_top = -28.0 - ins.w
	ammo_panel.offset_bottom = -28.0 - ins.w
	ammo_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN


var reticle: Reticle


func _build_reticle() -> void:
	crosshair.text = ""
	reticle = Reticle.new()
	reticle.position = Vector2(10.0, 12.0)
	crosshair.add_child(reticle)
	crosshair.visible = false


func set_aiming(aiming: bool) -> void:
	if crosshair.visible != aiming:
		crosshair.visible = aiming







# Vene negli occhi da sfaso: shader canvas a tutto schermo, intensita'
# pilotata da _update_screen_fx con dissolvenza in entrata e in uscita.
func splat_screen(count: int = 1) -> void:
	for i in count:
		var sp := ScreenSplat.new()
		add_child(sp)
		move_child(sp, 2)


















