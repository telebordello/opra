class_name DebugOverlay
extends CanvasLayer

# Overlay diagnostico overhaul, esteso in Fase 8.
# F9: pannello + draw 3D (cono visivo, raggio udito, LOS ultimo stimolo,
# etichetta di stato sopra ogni NPC) + controlli EFFETTI (regola: ogni
# effetto nuovo finisce qui). Alt+V/B/N: toggle VFX / audio ambientale /
# reazioni NPC. Draw creati solo alla prima accensione: a overlay spento
# il costo e' zero. Resta attivo in pausa.

const REFRESH_SEC := 0.2

var _label: Label
var _timer := 0.0
var _draw_root: Node3D
var _npc_draws := {}
var _prev_mouse_mode := Input.MOUSE_MODE_CAPTURED
var _rain_check: CheckBox
var _rain_slider: HSlider
var _fog_check: CheckBox
var _traffic_check: CheckBox
var _steam_check: CheckBox
var _grime_slider: HSlider
var _red_slider: HSlider
var _poster_slider: HSlider
var _ink_slider: HSlider
var _tint_check: CheckBox
var _mucus_check: CheckBox
var _mucus_time: HSlider
var _mucus_dmg: HSlider
var _radio_dial_slider: HSlider
var _radio_glow_slider: HSlider
var _atlas_check: CheckBox
var _film_check: CheckBox
var _film_int: HSlider
var _film_contrast: HSlider
var _film_sat: HSlider
var _film_vig: HSlider
var _film_hal: HSlider
var _film_warm: HSlider
var _film_cool: HSlider
var _film_ca: HSlider
var _film_flicker: HSlider
var _film_scan: HSlider
var _film_gate: HSlider
var _film_crush: HSlider
var _film_high: HSlider
var _film_wet: HSlider
var _vhs_int: HSlider
var _vhs_chroma: HSlider
var _vhs_scan: HSlider
var _vhs_track: HSlider
var _vhs_vig: HSlider
var _vhs_distort: HSlider
var _film_distort: HSlider
var _film_soften: HSlider
var _hands_check: CheckBox
var _muzzle_slider: HSlider
var _ssao_check: CheckBox
var _glow_check: CheckBox
var _exp_day: HSlider
var _exp_night: HSlider
var _exp_speed: HSlider
var _film_dust: HSlider
var _film_scratch: HSlider
var _party_combat_check: CheckBox
var _party_barks_check: CheckBox
var _party_spacing: HSlider
var _film_preset_btn: Button
var _audio_label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 90
	visible = false
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = 12.0
	panel.offset_top = 12.0
	panel.add_theme_stylebox_override("panel", UIStyle.glass(0.55, 12.0))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("font", NoirTokens.font(&"mono"))
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", NoirTokens.TEXT)
	box.add_child(_label)
	box.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(370.0, 430.0)
	box.add_child(scroll)
	var fxbox := VBoxContainer.new()
	fxbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fxbox.add_theme_constant_override("separation", 6)
	scroll.add_child(fxbox)
	var fx_title := Label.new()
	fx_title.text = "EFFETTI (controlli live)"
	fx_title.add_theme_font_override("font", NoirTokens.font(&"mono"))
	fx_title.add_theme_font_size_override("font_size", 15)
	fx_title.add_theme_color_override("font_color", NoirTokens.TEXT)
	fxbox.add_child(fx_title)
	_rain_check = _make_check(fxbox, "Pioggia", true, _on_rain_toggled)
	_rain_slider = _make_slider(fxbox, "Intensita' pioggia", 0.0, 2.0, 0.05, 1.0, _on_rain_scale)
	_fog_check = _make_check(fxbox, "Respiro fog", true, _on_fog_toggled)
	_traffic_check = _make_check(fxbox, "Semafori", true, _on_traffic_toggled)
	_steam_check = _make_check(fxbox, "Vapore tombini", true, _on_steam_toggled)
	_grime_slider = _make_slider(fxbox, "Grime edifici", 0.0, 1.0, 0.05, 1.0, _on_grime_changed)
	_red_slider = _make_slider(fxbox, "Desat. rossi", 0.0, 1.0, 0.05, 0.35, _on_red_changed)
	_poster_slider = _make_slider(fxbox, "Poster (locandina)", 0.0, 1.0, 0.05, 0.35, _on_poster_changed)
	_ink_slider = _make_slider(fxbox, "Inchiostro bordi", 0.0, 1.0, 0.05, 0.30, _on_ink_changed)
	_tint_check = _make_check(fxbox, "Tint viewmodel", true, _on_tint_toggled)
	_hands_check = _make_check(fxbox, "Mani foto2 (pelle/manica)", true, _on_hands_toggled)
	_muzzle_slider = _make_slider(fxbox, "Lampo volata", 0.0, 6.0, 0.05, 3.2, _on_muzzle_light_changed)
	_ssao_check = _make_check(fxbox, "SSAO", true, _on_ssao_toggled)
	_glow_check = _make_check(fxbox, "Glow ambientale", true, _on_glow_toggled)
	_exp_day = _make_slider(fxbox, "Esposizione giorno", 0.5, 1.6, 0.01, 0.92, _on_exposure_param.bind(&"debug_exposure_day"))
	_exp_night = _make_slider(fxbox, "Esposizione notte/interni", 0.5, 1.8, 0.01, 1.18, _on_exposure_param.bind(&"debug_exposure_night"))
	_exp_speed = _make_slider(fxbox, "Velocita' adattamento", 0.002, 0.1, 0.001, 0.02, _on_exposure_param.bind(&"debug_exposure_speed"))
	_mucus_check = _make_check(fxbox, "Muco (SHIFT sputa)", true, _on_mucus_toggled)
	_mucus_time = _make_slider(fxbox, "Carica muco (s)", 0.3, 3.0, 0.05, 1.25, _on_mucus_time_changed)
	_mucus_dmg = _make_slider(fxbox, "Danno muco", 1.0, 30.0, 1.0, 8.0, _on_mucus_dmg_changed)
	_radio_dial_slider = _make_slider(fxbox, "Radio quadrante", 0.0, 3.0, 0.05, 1.4, _on_radio_dial_changed)
	_radio_glow_slider = _make_slider(fxbox, "Radio alone", 0.0, 1.5, 0.05, 0.65, _on_radio_glow_changed)
	_atlas_check = _make_check(fxbox, "Planimetria atlas (radar/M)", true, _on_atlas_toggled)
	var film_title := Label.new()
	film_title.text = "FILM FX (NoirFilm)"
	film_title.add_theme_font_override("font", NoirTokens.font(&"mono"))
	film_title.add_theme_font_size_override("font_size", 15)
	film_title.add_theme_color_override("font_color", NoirTokens.TEXT)
	fxbox.add_child(film_title)
	_film_check = _make_check(fxbox, "Film attivo", true, _on_film_toggled)
	_film_int = _make_slider(fxbox, "Intensita' globale", 0.0, 1.5, 0.05, 1.0, _on_film_param.bind(&"intensity"))
	_film_contrast = _make_slider(fxbox, "Contrasto", 0.8, 1.4, 0.01, 1.14, _on_film_param.bind(&"contrast"))
	_film_sat = _make_slider(fxbox, "Saturazione", 0.0, 1.5, 0.01, 0.82, _on_film_param.bind(&"saturation"))
	_film_vig = _make_slider(fxbox, "Vignetta", 0.0, 0.5, 0.01, 0.20, _on_film_param.bind(&"vignette"))
	_film_hal = _make_slider(fxbox, "Halation", 0.0, 1.5, 0.05, 0.55, _on_film_param.bind(&"halation"))
	_film_warm = _make_slider(fxbox, "Luci calde", 0.0, 0.1, 0.005, 0.04, _on_film_param.bind(&"warm_highlights"))
	_film_cool = _make_slider(fxbox, "Ombre fredde", 0.0, 0.1, 0.005, 0.025, _on_film_param.bind(&"cool_shadows"))
	_film_ca = _make_slider(fxbox, "Aberr. crom. (px)", 0.0, 1.0, 0.05, 0.35, _on_film_param.bind(&"chroma_px"))
	_film_flicker = _make_slider(fxbox, "Micro-flicker", 0.0, 0.02, 0.001, 0.006, _on_film_param.bind(&"flicker_amount"))
	_film_scan = _make_slider(fxbox, "Scanline mondo", 0.0, 0.2, 0.005, 0.05, _on_film_param.bind(&"scanline_amount"))
	_film_gate = _make_slider(fxbox, "Gate instability", 0.0, 2.0, 0.1, 0.0, _on_film_param.bind(&"gate_amount"))
	_film_crush = _make_slider(fxbox, "Neri schiacciati", 0.0, 1.0, 0.02, 0.5, _on_film_param.bind(&"crush_amount"))
	_film_high = _make_slider(fxbox, "Highlight espansi", 0.0, 1.0, 0.02, 0.25, _on_film_param.bind(&"highlight_gain"))
	_film_wet = _make_slider(fxbox, "Bagnato globale (scie)", 0.0, 1.0, 0.02, 0.6, _on_film_param.bind(&"wet_amount"))
	_vhs_int = _make_slider(fxbox, "VHS HUD intensita'", 0.0, 1.5, 0.02, 0.7, _on_film_param.bind(&"vhs_intensity"))
	_vhs_chroma = _make_slider(fxbox, "VHS HUD chroma (px)", 0.0, 4.0, 0.05, 1.4, _on_film_param.bind(&"vhs_chroma"))
	_vhs_scan = _make_slider(fxbox, "VHS HUD scanline", 0.0, 0.3, 0.005, 0.10, _on_film_param.bind(&"vhs_scanline"))
	_vhs_track = _make_slider(fxbox, "VHS HUD tracking", 0.0, 1.5, 0.02, 0.5, _on_film_param.bind(&"vhs_tracking"))
	_vhs_vig = _make_slider(fxbox, "VHS HUD vignetta", 0.0, 0.5, 0.01, 0.28, _on_film_param.bind(&"vhs_vignette"))
	_film_distort = _make_slider(fxbox, "Distorsione mondo", 0.0, 1.5, 0.02, 0.5, _on_film_param.bind(&"distort_amount"))
	_film_soften = _make_slider(fxbox, "Morbidezza bordi", 0.0, 1.0, 0.02, 0.3, _on_film_param.bind(&"soften_amount"))
	_vhs_distort = _make_slider(fxbox, "VHS HUD distorsione", 0.0, 1.5, 0.02, 0.8, _on_film_param.bind(&"vhs_distort"))
	_film_dust = _make_slider(fxbox, "Polvere film", 0.0, 1.0, 0.02, 0.0, _on_film_param.bind(&"dust_amount"))
	_film_scratch = _make_slider(fxbox, "Graffi film", 0.0, 1.0, 0.02, 0.0, _on_film_param.bind(&"scratch_amount"))
	_party_combat_check = _make_check(fxbox, "Squadra: combattimento", true, _on_party_combat)
	_party_barks_check = _make_check(fxbox, "Squadra: battute", true, _on_party_barks)
	_party_spacing = _make_slider(fxbox, "Formazione (m)", 0.5, 2.0, 0.05, 1.0, _on_party_spacing)
	var film_row := HBoxContainer.new()
	film_row.add_theme_constant_override("separation", 8)
	fxbox.add_child(film_row)
	_film_preset_btn = _make_button(film_row, "Preset: GIOCO/CINEMA", _on_film_preset)
	_make_button(film_row, "Salva", _on_film_save)
	_make_button(film_row, "Reset preset", _on_film_reset)

	# --- AUDIO: diagnostica della regia (voci, rifiuti, zona acustica) ---
	var audio_title := Label.new()
	audio_title.text = "AUDIO"
	audio_title.add_theme_font_override("font", NoirTokens.font(&"head"))
	audio_title.add_theme_font_size_override("font_size", 18)
	audio_title.add_theme_color_override("font_color", NoirTokens.OCRA)
	fxbox.add_child(audio_title)
	_audio_label = Label.new()
	_audio_label.add_theme_font_override("font", NoirTokens.font(&"mono"))
	_audio_label.add_theme_font_size_override("font_size", 15)
	fxbox.add_child(_audio_label)
	var audio_timer := Timer.new()
	audio_timer.wait_time = 0.5
	audio_timer.autostart = true
	audio_timer.timeout.connect(_refresh_audio_label)
	add_child(audio_timer)
	_refresh_audio_label()


func _refresh_audio_label() -> void:
	if _audio_label == null or not is_instance_valid(_audio_label):
		return
	var st: Dictionary = AudioDirector.stats()
	_audio_label.text = "voci %d/14 | %s\nrifiuti: cooldown %d · limite %d · priorità %d\nzona: %s" % [
		int(st["active"]), str(st["kinds"]),
		int(st["rejected_cooldown"]), int(st["rejected_limit"]), int(st["rejected_priority"]),
		AudioEnv.active_profile()]


func _make_check(parent: Container, text: String, initial: bool, handler: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = initial
	c.add_theme_font_override("font", NoirTokens.font(&"mono"))
	c.add_theme_font_size_override("font_size", 15)
	c.toggled.connect(handler)
	parent.add_child(c)
	return c


func _make_slider(parent: Container, text: String, lo: float, hi: float, step: float, initial: float, handler: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lab := Label.new()
	lab.text = text
	lab.custom_minimum_size = Vector2(150.0, 0.0)
	lab.add_theme_font_override("font", NoirTokens.font(&"mono"))
	lab.add_theme_font_size_override("font_size", 15)
	row.add_child(lab)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = initial
	s.custom_minimum_size = Vector2(170.0, 0.0)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(handler)
	row.add_child(s)
	parent.add_child(row)
	return s


func _noir() -> Node:
	return get_tree().get_first_node_in_group("day_night")


func _on_rain_toggled(on: bool) -> void:
	var n := _noir()
	if n != null:
		n.set("debug_rain_enabled", on)


func _on_rain_scale(v: float) -> void:
	var n := _noir()
	if n != null:
		n.set("debug_rain_scale", v)


func _on_fog_toggled(on: bool) -> void:
	var n := _noir()
	if n != null:
		n.set("debug_fog_breath_enabled", on)


func _on_traffic_toggled(on: bool) -> void:
	var n := _noir()
	if n != null and n.has_method("set_traffic_enabled"):
		n.call("set_traffic_enabled", on)


func _on_steam_toggled(on: bool) -> void:
	var n := _noir()
	if n != null and n.has_method("set_steam_enabled"):
		n.call("set_steam_enabled", on)


func _on_grime_changed(v: float) -> void:
	var map_node := get_tree().get_first_node_in_group("game_map")
	if map_node != null and map_node.has_method("set_grime_amount"):
		map_node.call("set_grime_amount", v)


func _on_red_changed(v: float) -> void:
	var n := _noir()
	if n != null and n.has_method("set_red_desat"):
		n.call("set_red_desat", v)


func _on_poster_changed(v: float) -> void:
	var n := _noir()
	if n != null and n.has_method("set_poster_amount"):
		n.call("set_poster_amount", v)


func _on_ink_changed(v: float) -> void:
	var n := _noir()
	if n != null and n.has_method("set_ink_amount"):
		n.call("set_ink_amount", v)


func _make_button(parent: Container, text: String, handler: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", NoirTokens.font(&"mono"))
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(handler)
	parent.add_child(b)
	return b


func _on_film_toggled(on: bool) -> void:
	var n := _noir()
	if n != null and n.has_method("set_film_enabled"):
		n.call("set_film_enabled", on)


func _on_film_param(v: float, param: StringName) -> void:
	var n := _noir()
	if n != null and n.has_method("set_film_param"):
		n.call("set_film_param", param, v)


func _film_btn_text() -> void:
	var n := _noir()
	if _film_preset_btn != null and n != null and n.has_method("film_preset_name"):
		_film_preset_btn.text = "Preset: " + ("CINEMA" if str(n.call("film_preset_name")) == "cinema" else "GIOCO")


func _on_film_preset() -> void:
	var n := _noir()
	if n != null and n.has_method("cycle_film_preset"):
		n.call("cycle_film_preset")
	_film_btn_text()
	_sync_controls()


func _on_film_save() -> void:
	var n := _noir()
	if n != null and n.has_method("save_film_settings"):
		n.call("save_film_settings")


func _on_film_reset() -> void:
	var n := _noir()
	if n != null and n.has_method("reset_film_preset"):
		n.call("reset_film_preset")
	_film_btn_text()
	_sync_controls()


func _on_tint_toggled(on: bool) -> void:
	WeaponManager.set_viewmodel_tint(on)


func _on_hands_toggled(on: bool) -> void:
	WeaponManager.set_hands_photo2(on)


func _on_ssao_toggled(on: bool) -> void:
	GameSettings.set_ssao(on)


func _on_glow_toggled(on: bool) -> void:
	GameSettings.set_glow(on)


func _on_exposure_param(v: float, key: StringName) -> void:
	var n := _noir()
	if n != null:
		n.set(key, v)


func _party_node() -> Node:
	return get_tree().root.get_node_or_null("Party")


func _on_party_combat(on: bool) -> void:
	var party := _party_node()
	if party != null:
		party.call("set_combat_enabled", on)


func _on_party_barks(on: bool) -> void:
	var party := _party_node()
	if party != null:
		party.call("set_barks_enabled", on)


func _on_party_spacing(v: float) -> void:
	var party := _party_node()
	if party != null:
		party.call("set_formation_spacing", v)


func _on_muzzle_light_changed(v: float) -> void:
	for gun in [WeaponManager.primary, WeaponManager.shotgun]:
		if gun == null:
			continue
		var l := gun.get("muzzle_light") as OmniLight3D
		if l != null:
			l.light_energy = v


func _player_node() -> Node:
	return get_tree().get_first_node_in_group("player")


func _on_mucus_toggled(on: bool) -> void:
	var p := _player_node()
	if p != null:
		p.set("mucus_enabled", on)


func _on_mucus_time_changed(v: float) -> void:
	var p := _player_node()
	if p != null:
		p.set("mucus_charge_seconds", v)


func _on_mucus_dmg_changed(v: float) -> void:
	var p := _player_node()
	if p != null:
		p.set("mucus_damage", int(round(v)))


func _on_radio_dial_changed(v: float) -> void:
	for n in get_tree().get_nodes_in_group("radio_dial"):
		var mi := n as MeshInstance3D
		if mi != null:
			var m := mi.material_override as StandardMaterial3D
			if m != null:
				m.emission_energy_multiplier = v


func _on_radio_glow_changed(v: float) -> void:
	for n in get_tree().get_nodes_in_group("radio_glow"):
		var l := n as OmniLight3D
		if l != null:
			l.light_energy = v


func _on_atlas_toggled(on: bool) -> void:
	MapAtlas.atlas_enabled = on


# Allinea i controlli allo stato reale (apertura pannello).
func _sync_controls() -> void:
	var n := _noir()
	if n != null:
		if _rain_check != null:
			_rain_check.set_pressed_no_signal(bool(n.get("debug_rain_enabled")))
		if _rain_slider != null:
			_rain_slider.set_value_no_signal(float(n.get("debug_rain_scale")))
		if _fog_check != null:
			_fog_check.set_pressed_no_signal(bool(n.get("debug_fog_breath_enabled")))
		if _red_slider != null:
			_red_slider.set_value_no_signal(float(n.get("debug_red_desat")))
		if _poster_slider != null:
			_poster_slider.set_value_no_signal(float(n.get("debug_poster_amount")))
		if _ink_slider != null:
			_ink_slider.set_value_no_signal(float(n.get("debug_ink_amount")))
		if n.has_method("film_values"):
			var fv: Dictionary = n.call("film_values")
			var pairs := [[_film_int, &"intensity"], [_film_contrast, &"contrast"], [_film_sat, &"saturation"], [_film_vig, &"vignette"], [_film_hal, &"halation"], [_film_warm, &"warm_highlights"], [_film_cool, &"cool_shadows"], [_film_ca, &"chroma_px"], [_film_flicker, &"flicker_amount"], [_film_scan, &"scanline_amount"], [_film_gate, &"gate_amount"], [_film_crush, &"crush_amount"], [_film_high, &"highlight_gain"], [_film_wet, &"wet_amount"], [_vhs_int, &"vhs_intensity"], [_vhs_chroma, &"vhs_chroma"], [_vhs_scan, &"vhs_scanline"], [_vhs_track, &"vhs_tracking"], [_vhs_vig, &"vhs_vignette"], [_film_distort, &"distort_amount"], [_film_soften, &"soften_amount"], [_vhs_distort, &"vhs_distort"], [_film_dust, &"dust_amount"], [_film_scratch, &"scratch_amount"]]
			for pr in pairs:
				var s := pr[0] as HSlider
				if s != null and fv.has(pr[1]):
					s.set_value_no_signal(float(fv[pr[1]]))
			if _film_check != null and n.has_method("film_enabled"):
				_film_check.set_pressed_no_signal(bool(n.call("film_enabled")))
			_film_btn_text()
	if _tint_check != null:
		_tint_check.set_pressed_no_signal(WeaponManager.viewmodel_tint_enabled)
	if _hands_check != null:
		_hands_check.set_pressed_no_signal(WeaponManager.hands_photo2_enabled)
	if _ssao_check != null:
		_ssao_check.set_pressed_no_signal(GameSettings.ssao)
	if _glow_check != null:
		_glow_check.set_pressed_no_signal(GameSettings.glow)
	var nn := _noir()
	if nn != null:
		if _exp_day != null:
			_exp_day.set_value_no_signal(float(nn.get("debug_exposure_day")))
		if _exp_night != null:
			_exp_night.set_value_no_signal(float(nn.get("debug_exposure_night")))
		if _exp_speed != null:
			_exp_speed.set_value_no_signal(float(nn.get("debug_exposure_speed")))
	if _muzzle_slider != null and WeaponManager.primary != null:
		var ml := WeaponManager.primary.get("muzzle_light") as OmniLight3D
		if ml != null:
			_muzzle_slider.set_value_no_signal(ml.light_energy)
	var pl := _player_node()
	if pl != null:
		if _mucus_check != null:
			_mucus_check.set_pressed_no_signal(bool(pl.get("mucus_enabled")))
		if _mucus_time != null:
			_mucus_time.set_value_no_signal(float(pl.get("mucus_charge_seconds")))
		if _mucus_dmg != null:
			_mucus_dmg.set_value_no_signal(float(pl.get("mucus_damage")))
	if _atlas_check != null:
		_atlas_check.set_pressed_no_signal(MapAtlas.atlas_enabled)
	for rn in get_tree().get_nodes_in_group("radio_dial"):
		var mi := rn as MeshInstance3D
		if mi != null and _radio_dial_slider != null:
			var m := mi.material_override as StandardMaterial3D
			if m != null:
				_radio_dial_slider.set_value_no_signal(m.emission_energy_multiplier)
	for ln in get_tree().get_nodes_in_group("radio_glow"):
		var l := ln as OmniLight3D
		if l != null and _radio_glow_slider != null:
			_radio_glow_slider.set_value_no_signal(l.light_energy)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_F9:
			set_debug_visible(not visible)
			get_viewport().set_input_as_handled()
		elif k.is_alt_pressed() and k.keycode == KEY_V:
			DebugLog.set_vfx_enabled(not DebugLog.vfx_enabled)
			get_viewport().set_input_as_handled()
		elif k.is_alt_pressed() and k.keycode == KEY_B:
			DebugLog.set_ambience_enabled(not DebugLog.ambience_enabled)
			_apply_ambience_toggle()
			get_viewport().set_input_as_handled()
		elif k.is_alt_pressed() and k.keycode == KEY_N:
			DebugLog.set_npc_reactions_enabled(not DebugLog.npc_reactions_enabled)
			get_viewport().set_input_as_handled()





func set_debug_visible(value: bool) -> void:
	visible = value
	if value:
		_prev_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE   # serve il cursore per i controlli effetti
		_ensure_draw_root()
		_rebuild_npc_draws()
		_set_draws_visible(true)
		_sync_controls()
		_timer = 0.0
		_refresh()
	else:
		Input.mouse_mode = _prev_mouse_mode
		_set_draws_visible(false)


func _apply_ambience_toggle() -> void:
	for node in get_tree().get_nodes_in_group("ambience_audio"):
		var p := node as AudioStreamPlayer3D
		if p == null:
			continue
		var base_db := float(p.get_meta("base_db", p.volume_db))
		p.set_meta("base_db", base_db)
		p.volume_db = base_db if DebugLog.ambience_enabled else -80.0
		p.stream_paused = not DebugLog.ambience_enabled


func _ensure_draw_root() -> void:
	if is_instance_valid(_draw_root):
		return
	_draw_root = Node3D.new()
	_draw_root.name = "NpcDebugDraws"
	var host: Node = get_tree().current_scene
	if host == null:
		host = get_tree().root
	host.add_child(_draw_root)


func _set_draws_visible(value: bool) -> void:
	if is_instance_valid(_draw_root):
		_draw_root.visible = value


func _cone_mesh(radius: float, cone_deg: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var steps := 10
	var half := deg_to_rad(cone_deg * 0.5)
	for i in range(steps):
		var a0 := -half + (2.0 * half) * float(i) / float(steps)
		var a1 := -half + (2.0 * half) * float(i + 1) / float(steps)
		verts.append(Vector3.ZERO)
		verts.append(Vector3(sin(a0), 0.0, -cos(a0)) * radius)
		verts.append(Vector3(sin(a1), 0.0, -cos(a1)) * radius)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _flat_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m


func _rebuild_npc_draws() -> void:
	for key in _npc_draws.keys():
		var old: Dictionary = _npc_draws[key]
		for part in ["cone", "ring", "label"]:
			var n := old.get(part) as Node
			if n != null and is_instance_valid(n):
				n.queue_free()
	_npc_draws.clear()
	if not is_instance_valid(_draw_root):
		return
	for child in _draw_root.get_children():
		child.queue_free()
	for node in get_tree().get_nodes_in_group("npc"):
		var npc := node as Node3D
		if npc == null or not is_instance_valid(npc):
			continue
		var prof = npc.get("profile")
		var vision_r := 18.0
		var cone_deg := 100.0
		var hearing_r := 26.0
		if prof != null:
			vision_r = float(prof.get("vision_radius"))
			cone_deg = float(prof.get("vision_cone_deg"))
			hearing_r = float(prof.get("hearing_radius"))
		var cone := MeshInstance3D.new()
		cone.name = "DebugCone"
		cone.mesh = _cone_mesh(vision_r, cone_deg)
		cone.material_override = _flat_material(Color(1.0, 0.85, 0.3, 0.10))
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.position = Vector3(0.0, 0.55, 0.0)
		npc.add_child(cone)
		var ring := MeshInstance3D.new()
		ring.name = "DebugRing"
		var torus := TorusMesh.new()
		torus.inner_radius = 0.97
		torus.outer_radius = 1.0
		torus.rings = 40
		torus.ring_segments = 4
		ring.mesh = torus
		ring.material_override = _flat_material(Color(1.0, 0.5, 0.15, 0.35))
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.scale = Vector3(hearing_r, 1.0, hearing_r)
		ring.position = Vector3(0.0, 0.08, 0.0)
		npc.add_child(ring)
		var lab := Label3D.new()
		lab.name = "DebugLabel"
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.pixel_size = 0.008
		lab.font_size = 72
		lab.modulate = Color.WHITE
		lab.outline_size = 12
		lab.outline_modulate = Color.BLACK
		lab.position = Vector3(0.0, 1.15, 0.0)
		npc.add_child(lab)
		var los := MeshInstance3D.new()
		los.name = "DebugLOS"
		los.mesh = ImmediateMesh.new()
		los.material_override = _flat_material(Color(1.0, 1.0, 0.4, 0.8))
		los.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		los.top_level = true
		_draw_root.add_child(los)
		_npc_draws[npc.get_instance_id()] = {"npc": npc, "cone": cone, "ring": ring, "label": lab, "los": los}


func _refresh_draws() -> void:
	for key in _npc_draws.keys():
		var d: Dictionary = _npc_draws[key]
		var npc := d.get("npc") as Node3D
		if npc == null or not is_instance_valid(npc):
			continue
		var lab := d.get("label") as Label3D
		if lab != null:
			var prof = npc.get("profile")
			var pname := str(prof.get("display_name")) if prof != null else "npc"
			var sname := str(npc.call("state_name")) if npc.has_method("state_name") else "?"
			lab.text = "%s %s" % [pname, sname]
		var los := d.get("los") as MeshInstance3D
		if los != null:
			var im := los.mesh as ImmediateMesh
			if im != null:
				im.clear_surfaces()
				var eye: Vector3 = npc.global_position + Vector3(0.0, 0.55, 0.0)
				var stim: Dictionary = npc.get("last_stimulus")
				var target: Vector3 = stim.get("position", npc.global_position - npc.global_transform.basis.z * 3.0)
				im.surface_begin(Mesh.PRIMITIVE_LINES)
				im.surface_add_vertex(eye)
				im.surface_add_vertex(target)
				im.surface_end()


func _process(delta: float) -> void:
	if not visible:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = REFRESH_SEC
	_refresh()


func _refresh() -> void:
	if _npc_draws.size() != get_tree().get_nodes_in_group("npc").size():
		_rebuild_npc_draws()
	_refresh_draws()
	var lines: Array[String] = []
	lines.append("DEBUG OVERHAUL  (F9)")
	lines.append("FPS %.0f   draw call %d" % [
		Engine.get_frames_per_second(),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
	])
	if ImpactFeedback.last_surface >= 0:
		var age := (Time.get_ticks_msec() - ImpactFeedback.last_msec) / 1000.0
		lines.append("ultimo hit[%d]: %s a %s (%.1fs fa)" % [
			ImpactFeedback.hit_count,
			HitSurface.name_of(ImpactFeedback.last_surface),
			str(ImpactFeedback.last_position.round()),
			age,
		])
	else:
		lines.append("ultimo hit: nessuno")
	lines.append("nemici %d   npc %d   story_npc %d" % [
		get_tree().get_nodes_in_group("enemy").size(),
		get_tree().get_nodes_in_group("npc").size(),
		get_tree().get_nodes_in_group("story_npc").size(),
	])
	lines.append("VFX %s (Alt+V)  AMB %s (Alt+B)  NPC %s (Alt+N)" % [
		"ON" if DebugLog.vfx_enabled else "OFF",
		"ON" if DebugLog.ambience_enabled else "OFF",
		"ON" if DebugLog.npc_reactions_enabled else "OFF",
	])
	if _rain_check != null:
		lines.append("EFFETTI: pioggia %s x%.2f  fog %s  semi %s  vap %s" % [
			"ON" if _rain_check.button_pressed else "OFF",
			_rain_slider.value,
			"ON" if _fog_check.button_pressed else "OFF",
			"ON" if _traffic_check.button_pressed else "OFF",
			"ON" if _steam_check.button_pressed else "OFF",
		])
		lines.append("grime %.2f  rossi %.2f  tintVM %s" % [
			_grime_slider.value,
			_red_slider.value,
			"ON" if _tint_check.button_pressed else "OFF",
		])
	var heat_node := get_tree().get_first_node_in_group("world_heat")
	if heat_node != null and heat_node.has_method("current_heat"):
		lines.append("heat %.2f  tensione %.2f" % [float(heat_node.call("current_heat")), float(heat_node.get("tension_level"))])
	for node in get_tree().get_nodes_in_group("npc"):
		var npc := node as Node3D
		if npc != null and npc.has_method("state_name"):
			var prof = npc.get("profile")
			var pname := str(prof.get("display_name")) if prof != null else "npc"
			lines.append(" %s: %s" % [pname, str(npc.call("state_name"))])
	lines.append("-- log --")
	for entry in DebugLog.recent(5):
		lines.append(entry)
	_label.text = "\n".join(lines)
