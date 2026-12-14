class_name UIStyle
extends RefCounted

# Stile comune dei menu costruiti da codice (pausa, impostazioni, missioni, statistiche).
# Linguaggio retro: pannelli piatti sul verde quasi nero della palette, filetto oro,
# angoli quasi vivi, testo oro chiaro, verde per il positivo, rosso per il pericolo.
# Tutti i colori vengono da GameStyle (solo le tre tinte base e loro sfumature).

const GOLD := GameStyle.OCRA
const GREEN := GameStyle.VERDE
const GREY := Color(GameStyle.BIANCO, 0.65)


const SURFACE := Color("#171B12")   # verde quasi nero, appena distinto dall'inchiostro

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


# Riapplica i font di una schermata con il rapporto calcolato una volta per
# tutte: i valori base sono nei metadata, quindi la scala non si accumula.
static func refresh_fonts(root: Control, ratio: float) -> void:
	if ratio <= 0.0 or is_equal_approx(ratio, 1.0):
		return
	for node in root.find_children("*", "Control", true, false):
		var control := node as Control
		if control == null:
			continue
		var current: int = int(control.get_meta("ui_font_base", control.get_theme_font_size("font_size")))
		var next := maxi(11, int(round(float(current) * ratio)))
		control.add_theme_font_size_override("font_size", next)
		control.set_meta("ui_font_base", next)


static func px(base: float, size: Vector2 = Vector2.ZERO) -> float:
	return base * scale_for(size)


static func fs(base: int, size: Vector2 = Vector2.ZERO) -> int:
	return maxi(11, int(round(float(base) * scale_for(size))))


# Margine standard dei pannelli, scalato.
static func margin(size: Vector2 = Vector2.ZERO) -> float:
	return px(28.0, size)


# Pannello: lastra d'inchiostro, filetto d'ottone e ombra scura appena percettibile.
static func panel_style(alpha: float = 0.8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(SURFACE, clampf(alpha + 0.1, 0.0, 0.97))
	style.border_color = Color(GameStyle.OCRA, 0.62)
	style.set_border_width_all(1)
	style.border_width_left = 3
	style.set_corner_radius_all(2)
	style.set_content_margin_all(margin())
	style.shadow_color = Color(GameStyle.NERO, 0.22)
	style.shadow_size = 3
	style.shadow_offset = Vector2(0.0, 2.0)
	return style


# Linea sottile per separare le sezioni (al posto del separatore di default, troppo marcato)
static func separator() -> HSeparator:
	var sep := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = Color(GameStyle.OCRA, 0.25)
	line.thickness = 1
	sep.add_theme_stylebox_override("separator", line)
	sep.add_theme_constant_override("separation", 8)
	return sep


# Campo di testo coerente con il resto
static func style_line_edit(edit: LineEdit) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = SURFACE
	normal.border_color = Color(GameStyle.BIANCO, 0.12)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)
	normal.set_content_margin_all(10.0)
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = Color(GameStyle.OCRA, 0.8)
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_color_override("font_color", GameStyle.BIANCO)
	edit.add_theme_color_override("font_placeholder_color", Color(GameStyle.BIANCO, 0.4))
	edit.add_theme_color_override("caret_color", GameStyle.OCRA)
	edit.add_theme_font_size_override("font_size", fs(20))


static func make_label(text: String, font_size: int, color: Color = GameStyle.BIANCO, role: StringName = &"body") -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", fs(font_size))
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_override("font", GameStyle.font(role))
	return label


# Intestazione con il font display (Doto Bold), distinto dal font dei pulsanti.
static func make_heading(text: String, size: int, color: Color = GameStyle.OCRA) -> Label:
	var label := make_label(text, size, color, &"title")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


# Filetto d'ottone usato per separare sezioni nei menu e nella HUD.
static func rule(width: float = 240.0, height: float = 2.0, alpha: float = 0.8) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(GameStyle.OCRA, alpha)
	r.custom_minimum_size = Vector2(px(width), maxf(1.0, px(height)))
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _button_box(bg: Color, border: Color, border_w: int = 1) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(border_w)
	b.set_corner_radius_all(4)
	b.set_content_margin_all(10.0)
	b.content_margin_left = px(22.0)
	b.content_margin_right = px(22.0)
	return b


static func make_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(px(380.0), px(54.0))
	restyle(button, 22)
	animate_button(button)
	return button


# Applica lo stile del gioco a un pulsante (anche creato nell'editor)
static func restyle(button: Button, font_size: int = 22) -> void:
	# Normale: ardesia; hover: vino; focus: ottone; pressione: ottone pieno.
	var normal := _button_box(SURFACE, Color(GameStyle.BIANCO, 0.1))
	var hover := _button_box(Color(GameStyle.BORDEAUX, 0.34), Color(GameStyle.OCRA, 0.95), 2)
	var pressed := _button_box(GameStyle.OCRA, GameStyle.OCRA, 2)
	var disabled := _button_box(Color(GameStyle.NERO, 0.72), Color(GameStyle.BIANCO, 0.05))
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", GameStyle.BIANCO)
	button.add_theme_color_override("font_hover_color", GameStyle.BIANCO)
	button.add_theme_color_override("font_focus_color", GameStyle.OCRA)
	button.add_theme_color_override("font_pressed_color", GameStyle.NERO)
	button.add_theme_color_override("font_disabled_color", Color(GameStyle.BIANCO, 0.3))
	button.add_theme_font_size_override("font_size", fs(font_size))
	button.add_theme_font_override("font", GameStyle.font(&"head"))


# Scheda cliccabile (es. uno slot di salvataggio); selezionata = bordo ocra pieno
static func restyle_card(button: Button, selected: bool) -> void:
	restyle(button, 20)
	var base := _button_box(SURFACE, Color(GameStyle.OCRA, 0.9) if selected else Color(GameStyle.BIANCO, 0.08))
	base.set_content_margin_all(14.0)
	var hover := _button_box(Color(GameStyle.OCRA, 0.12), Color(GameStyle.OCRA, 0.9))
	hover.set_content_margin_all(14.0)
	button.add_theme_stylebox_override("normal", base)
	button.add_theme_stylebox_override("pressed", base)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_color_override("font_pressed_color", GameStyle.BIANCO)
	button.add_theme_font_override("font", GameStyle.font())
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT


# Voce di menu "leggera": niente riquadro, solo una barretta ocra a sinistra al passaggio
static func restyle_ghost(button: Button, font_size: int = 24) -> void:
	restyle(button, font_size)
	var clear := _button_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	clear.border_width_left = 3
	var active := _button_box(Color(GameStyle.OCRA, 0.1), GameStyle.OCRA)
	active.set_border_width_all(0)
	active.border_width_left = 3
	button.add_theme_stylebox_override("normal", clear)
	button.add_theme_stylebox_override("hover", active)
	button.add_theme_stylebox_override("focus", active)


# Pulsante principale: riempito di ocra tenue, si nota subito
static func restyle_primary(button: Button, font_size: int = 28) -> void:
	restyle(button, font_size)
	button.add_theme_stylebox_override("normal", _button_box(Color(GameStyle.OCRA, 0.18), Color(GameStyle.OCRA, 0.9)))
	button.add_theme_stylebox_override("hover", _button_box(Color(GameStyle.OCRA, 0.34), GameStyle.OCRA))
	button.add_theme_stylebox_override("focus", _button_box(Color(GameStyle.OCRA, 0.34), GameStyle.OCRA))
	button.add_theme_color_override("font_color", GameStyle.OCRA)
	button.add_theme_color_override("font_hover_color", GameStyle.BIANCO)
	button.add_theme_color_override("font_focus_color", GameStyle.BIANCO)


# I pulsanti non cambiano posizione o dimensione: hover, focus e pressione
# sono comunicati dagli StyleBox/colori del tema. Manteniamo la funzione per compatibilita'.
static func animate_button(_button: Button) -> void:
	pass


# Controlli a scorrimento: traccia d'ardesia, riempimento vino, accento d'ottone.
static func style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(GameStyle.BIANCO, 0.13)
	track.set_corner_radius_all(2)
	track.set_content_margin_all(3.0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = GameStyle.BORDEAUX
	fill.set_corner_radius_all(2)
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
	var font := GameStyle.font()
	for node in root.find_children("*", "Control", true, false):
		if (node is Label or node is Button) and not node.has_theme_font_override("font"):
			node.add_theme_font_override("font", font)
