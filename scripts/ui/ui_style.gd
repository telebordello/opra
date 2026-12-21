class_name UIStyle
extends RefCounted

# Stile comune dei menu costruiti da codice (pausa, impostazioni, missioni,
# statistiche, telefono, dialoghi) e dei pannelli della HUD.
#
# Linguaggio "NOIR JAZZ / MYSTIC DECAY": superfici carbone, bordi cenere
# sottili, ambra per le azioni, teal sbiadito per conferme/selezione, rosso
# ossido solo per la minaccia. Font di sistema neutro (display ingrassato).
#
# Tutti i colori vengono da NoirTokens/NoirTokens.

const GOLD := NoirTokens.OCRA
const GREEN := NoirTokens.VERDE
const GREY := Color(NoirTokens.BIANCO, 0.65)

const SURFACE := NoirTokens.SMOG
const TEXT := NoirTokens.TEXT
const DIM := NoirTokens.TEXT_DIM
const FAINT := NoirTokens.TEXT_FAINT
const ACCENT := NoirTokens.ACCENT
const SPECTRE := NoirTokens.SPETTRO
const AURA := NoirTokens.ENERGY
const DANGER := NoirTokens.DANGER

# --- SCALABILITA' -----------------------------------------------------------
# Il progetto usa 1920x1080 con stretch canvas_items / expand: in 16:9 le
# coordinate virtuali restano 1920x1080 a QUALSIASI risoluzione, quindi il detect
# vecchio (basato sul viewport virtuale) restituiva sempre 1.0 e l'UI veniva
# semanticamente rimpicciolita in pixel reali alle risoluzioni basse.
# Ora la scala si calcola dai pixel REALI della finestra: a 1280x720 i font
# virtuali crescono di 1.5x, compensando lo stretch e restando leggibili.
const REF_VIEWPORT := Vector2(1920.0, 1080.0)
const SCALE_MIN := 0.72
const SCALE_MAX := 1.85

static var _last_scale := -1.0


static func viewport_size() -> Vector2:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root.get_visible_rect().size
	return REF_VIEWPORT


static func window_size() -> Vector2:
	var real := DisplayServer.window_get_size()
	if real.x > 0 and real.y > 0:
		return Vector2(real)
	return viewport_size()


# Fattore inverso: piu' piccola la finestra, piu' l'UI viene ingrandita in
# coordinate virtuali, cosi' l'altezza dei caratteri in pixel resta costante.
static func scale_for(_size: Vector2 = Vector2.ZERO) -> float:
	var real := window_size()
	if real.x <= 0.0 or real.y <= 0.0:
		return 1.0
	var factor := maxf(REF_VIEWPORT.x / real.x, REF_VIEWPORT.y / real.y)
	return clampf(factor, SCALE_MIN, SCALE_MAX)


# Calcola il rapporto di scala UNA VOLTA per cambio finestra: 0 vuol dire
# "nessun cambiamento", 1.0 vuol dire "primo avvio, non toccare niente".
static func scale_cycle_ratio() -> float:
	var now := scale_for()
	if _last_scale < 0.0:
		_last_scale = now
		return 1.0
	if is_equal_approx(now, _last_scale):
		return 0.0
	var ratio := now / _last_scale
	_last_scale = now
	return ratio


# Riapplica i font di una schermata DOPO un cambio finestra.
# Semantica assoluta (idempotente): "ui_font_base" e' il nominale non scalato
# registrato alla creazione; il valore finale e' nominale * scale_for(ora).
# I controlli che si auto-scalano in assoluto (fit del menu principale) hanno
# meta "ui_font_absolute" e vengono saltati: prima il refresh li rimoltiplicava
# (doppia scala dopo un cambio risoluzione a menu aperto).
static func refresh_fonts(root: Control, ratio: float) -> void:
	if ratio <= 0.0 or is_equal_approx(ratio, 1.0):
		return
	var now_scale := scale_for()
	for node in root.find_children("*", "Control", true, false):
		var control := node as Control
		if control == null or control.has_meta("ui_font_absolute"):
			continue
		var nominal: int = int(control.get_meta("ui_font_base", -1))
		if nominal < 0:
			# Controllo legacy senza nominale: era scalato alla scala precedente
			# (now/ratio), quindi nominale = valore * ratio / now.
			nominal = maxi(1, int(round(float(control.get_theme_font_size("font_size")) * ratio / now_scale)))
			control.set_meta("ui_font_base", nominal)
		var next := maxi(11, int(round(float(nominal) * now_scale)))
		control.add_theme_font_size_override("font_size", next)


static func px(base: float, size: Vector2 = Vector2.ZERO) -> float:
	return base * scale_for(size)


static func fs(base: int, size: Vector2 = Vector2.ZERO) -> int:
	return maxi(11, int(round(float(base) * scale_for(size))))


# Margine standard dei pannelli, scalato.
static func margin(size: Vector2 = Vector2.ZERO) -> float:
	return px(30.0, size)


# --- Superfici --------------------------------------------------------------

# Pannello: vetro scuro (smog sopra inchiostro), filetto di spettro appena
# accennato, angoli vivi. Niente bordi pesanti: il contenuto fa da cornice.
static func panel_style(alpha: float = NoirTokens.PANEL_ALPHA) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = NoirTokens.glass(alpha)
	style.border_color = NoirTokens.BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(margin())
	style.shadow_color = Color(NoirTokens.INCHIOSTRO, 0.5)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0.0, 3.0)
	return style


# Pannello "a vetro" della HUD: meno profondo, senza ombra marcata.
static func glass(alpha: float = NoirTokens.GLASS_ALPHA, margin_px: float = 18.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = NoirTokens.glass(alpha)
	style.border_color = Color(NoirTokens.MAUVE, 0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(margin_px)
	style.shadow_color = Color(NoirTokens.INCHIOSTRO, 0.45)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0.0, 2.0)
	return style


# Schermata storia condivisa dai menu (pausa/start): istanzia e aggancia.
# Il menu resta proprietario del riferimento per richiuderla alla chiusura.
static func spawn_story_screen(host: Node) -> Node:
	var screen := (load("res://scenes/story/story_screen.tscn") as PackedScene).instantiate()
	host.add_child(screen)
	return screen


# Linea sottile per separare le sezioni (al posto del separatore di default, troppo marcato)
static func separator() -> HSeparator:
	var sep := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = Color(NoirTokens.LINE, 0.9)
	line.thickness = 1
	sep.add_theme_stylebox_override("separator", line)
	sep.add_theme_constant_override("separation", 10)
	return sep


# Campo di testo coerente con il resto
static func style_line_edit(edit: LineEdit) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(NoirTokens.SMOG, 0.9)
	normal.border_color = Color(NoirTokens.MAUVE, 0.5)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(2)
	normal.set_content_margin_all(10.0)
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = Color(NoirTokens.HOVER, 0.85)
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_color_override("font_color", NoirTokens.TEXT)
	edit.add_theme_color_override("font_placeholder_color", NoirTokens.TEXT_FAINT)
	edit.add_theme_color_override("caret_color", NoirTokens.SPECTRE)
	edit.add_theme_font_size_override("font_size", fs(19))
	edit.set_meta("ui_font_base", 19)


# --- Testi ------------------------------------------------------------------

static func make_label(text: String, font_size: int, color: Color = NoirTokens.BIANCO, role: StringName = &"body") -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", fs(font_size))
	label.set_meta("ui_font_base", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_override("font", NoirTokens.font(role))
	return label


# Titolo display: maiuscolo, avorio. Serve a colpire, non a spiegare.
static func make_heading(text: String, size: int, color: Color = NoirTokens.BIANCO) -> Label:
	var label := make_label(text.to_upper(), size, color, &"title")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_constant_override("line_spacing", 0)
	return label


# Occhiello: etichetta piccola e spaziata sopra un dato (stile "OBIETTIVO").
static func eyebrow(text: String, color: Color = NoirTokens.TEXT_DIM) -> Label:
	var label := Label.new()
	label.text = text.to_upper()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_font_override("font", NoirTokens.font(&"head", 2))
	label.add_theme_font_size_override("font_size", fs(14))
	label.set_meta("ui_font_base", 14)
	label.add_theme_color_override("font_color", color)
	return label





# Filetto di spettro usato per separare sezioni nei menu e nella HUD.
static func rule(width: float = 240.0, height: float = 1.0, alpha: float = 0.55) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(NoirTokens.SPETTRO, alpha)
	r.custom_minimum_size = Vector2(px(width), maxf(1.0, px(height)))
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# --- Pulsanti ---------------------------------------------------------------

static func _button_box(bg: Color, border: Color, border_w: int = 1) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(border_w)
	b.set_corner_radius_all(2)
	b.set_content_margin_all(14.0)
	b.content_margin_left = px(30.0)
	b.content_margin_right = px(30.0)
	b.content_margin_top = px(14.0)
	b.content_margin_bottom = px(14.0)
	return b


static func make_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(px(470.0), px(66.0))
	restyle(button, 23)
	return button


# Applica lo stile del gioco a un pulsante (anche creato nell'editor)
static func restyle(button: Button, font_size: int = 23) -> void:
	# Riposo: vetro tenue. Passaggio: si accende di sodio. Pressione: sodio pieno.
	var normal := _button_box(Color(NoirTokens.SMOG, 0.55), Color(NoirTokens.MAUVE, 0.45))
	var hover := _button_box(Color(NoirTokens.SECONDARY, 0.92), Color(NoirTokens.HOVER, 0.85))
	# Pressed tenuto leggero: per i CheckButton resta attivo a lungo e non
	# deve trasformare la riga in un blocco giallo pieno.
	var pressed := _button_box(Color(NoirTokens.ACCENT, 0.18), Color(NoirTokens.ACCENT, 1.0))
	var disabled := _button_box(Color(NoirTokens.INCHIOSTRO, 0.6), Color(NoirTokens.TEXT, 0.06))
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", NoirTokens.TEXT)
	button.add_theme_color_override("font_hover_color", NoirTokens.TEXT)
	button.add_theme_color_override("font_focus_color", NoirTokens.TEXT)
	button.add_theme_color_override("font_pressed_color", NoirTokens.INCHIOSTRO)
	button.add_theme_color_override("font_disabled_color", Color(NoirTokens.TEXT, 0.28))
	button.add_theme_font_size_override("font_size", fs(font_size))
	button.set_meta("ui_font_base", font_size)
	button.add_theme_font_override("font", NoirTokens.font(&"head", 1))





# Voce di menu "leggera": niente riquadro, solo una barretta di sodio a sinistra
# quando il cursore passa o il bottone ha il fuoco.
static func restyle_ghost(button: Button, font_size: int = 22) -> void:
	restyle(button, font_size)
	var clear := _button_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	clear.border_width_left = 3
	var active := _button_box(Color(NoirTokens.ACCENT, 0.12), Color(NoirTokens.ACCENT, 0.8))
	active.set_border_width_all(0)
	active.border_width_left = 3
	button.add_theme_stylebox_override("normal", clear)
	button.add_theme_stylebox_override("hover", active)
	button.add_theme_stylebox_override("focus", active)


# Pulsante principale: accento caldo, si nota subito
static func restyle_primary(button: Button, font_size: int = 26) -> void:
	restyle(button, font_size)
	button.add_theme_stylebox_override("normal", _button_box(Color(NoirTokens.ACCENT, 0.16), Color(NoirTokens.ACCENT, 0.85)))
	button.add_theme_stylebox_override("hover", _button_box(Color(NoirTokens.ACCENT, 0.32), Color(NoirTokens.ACCENT, 1.0)))
	button.add_theme_stylebox_override("focus", _button_box(Color(NoirTokens.ACCENT, 0.32), Color(NoirTokens.ACCENT, 1.0)))
	button.add_theme_color_override("font_color", NoirTokens.ACCENT)
	button.add_theme_color_override("font_hover_color", NoirTokens.TEXT)
	button.add_theme_color_override("font_focus_color", NoirTokens.TEXT)


# Controlli a scorrimento: traccia di smog, riempimento di spettro.
static func style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(NoirTokens.TEXT, 0.10)
	track.set_corner_radius_all(0)
	track.set_content_margin_all(3.0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = NoirTokens.SPECTRE
	fill.set_corner_radius_all(0)
	fill.set_content_margin_all(3.0)
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)


# Apertura tattile: micro-zoom elastico, senza modificare l'opacita' o il layout.
static func pop_in(node: Control, duration: float = 0.18) -> void:
	node.pivot_offset = node.size * 0.5
	node.modulate.a = 1.0
	node.scale = Vector2.ONE * 0.955
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Applica il font del corpo solo a etichette e pulsanti che non ne hanno gia' uno loro
static func apply_font(root: Node) -> void:
	var font := NoirTokens.font()
	for node in root.find_children("*", "Control", true, false):
		if (node is Label or node is Button) and not node.has_theme_font_override("font"):
			node.add_theme_font_override("font", font)
