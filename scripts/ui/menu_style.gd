class_name MenuStyle
extends RefCounted

# Layer di stile SOLO per i menu (overhaul UI): pannelli inclinati, pulsanti,
# veli modali, dialoghi e intestazioni di sezione costruiti sopra la palette
# Noir esistente (NoirTokens, valori invariati) e gli helper neutri di
# UIStyle (invariato, condiviso con HUD). Le label/headings restano factory
# di UIStyle: qui non vengono duplicate.


# Pannello a parallelogramma: contenitore reale (i figli restano gestiti dal
# PanelContainer), sfondo/bordo disegnati da _draw() perche' lo StyleBox
# ritaglia sempre rettangoli. bg_alpha/slant vanno impostati dalla factory
# prima dell'ingresso nell'albero.
class SlantedPanel:
	extends PanelContainer

	var bg_alpha: float = 0.9
	var slant: float = 18.0

	func _init() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		var s := minf(slant, w * 0.45)
		var points := PackedVector2Array([
			Vector2(s, 0.0),
			Vector2(w, 0.0),
			Vector2(w - s, h),
			Vector2(0.0, h),
		])
		draw_colored_polygon(points, Color(NoirTokens.PANEL_CHARCOAL, bg_alpha))
		var outline := points
		outline.append(points[0])
		draw_polyline(outline, NoirTokens.BORDER_ASH, 1.0, true)


# Look "terminale" coerente per i menu: font mono (VT323) su testi e controlli,
# mantenendo colori e gerarchie già costruiti dalle schermate.
static func apply_terminal(root: Node) -> void:
	if root == null:
		return
	var mono := NoirTokens.font(&"mono")
	for n in root.find_children("*", "Control", true, false):
		var c := n as Control
		if c is Label or c is Button or c is CheckBox or c is CheckButton or c is OptionButton or c is LineEdit:
			c.add_theme_font_override("font", mono)


static func make_slanted_panel(alpha: float = 0.9, slant_px: float = 18.0) -> PanelContainer:
	var panel := SlantedPanel.new()
	panel.bg_alpha = alpha
	panel.slant = slant_px
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	return panel


static func make_button(text: String, primary: bool = false) -> Button:
	var b := UIStyle.make_button(text)
	style_button(b, primary)
	if not b.pressed.is_connected(_play_tap):
		b.pressed.connect(_play_tap)
	return b


# StyleBoxFlat nuovi per ogni stato, corner radius da NoirTokens.RADIUS,
# margini di contenuto 14 orizzontali / 8 verticali.
static func _flat(bg: Color, border: Color, border_w: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_w)
	box.set_corner_radius_all(NoirTokens.RADIUS)
	box.content_margin_left = 14.0
	box.content_margin_right = 14.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0
	return box


static func style_button(b: Button, primary: bool = false) -> void:
	if primary:
		var hover_bg := NoirTokens.SIGNAL_AMBER.lightened(0.12)
		b.add_theme_stylebox_override("normal",
			_flat(Color(NoirTokens.SIGNAL_AMBER, 0.92), NoirTokens.SIGNAL_AMBER, 1))
		b.add_theme_stylebox_override("hover",
			_flat(hover_bg, NoirTokens.SIGNAL_AMBER, 2))
		b.add_theme_stylebox_override("pressed",
			_flat(NoirTokens.SIGNAL_AMBER.darkened(0.12), NoirTokens.SIGNAL_AMBER, 2))
		b.add_theme_stylebox_override("focus",
			_flat(hover_bg, NoirTokens.SIGNAL_AMBER, 3))
		b.add_theme_stylebox_override("disabled",
			_flat(Color(NoirTokens.PANEL_CHARCOAL, 0.5), Color(NoirTokens.BORDER_ASH, 0.5), 1))
	else:
		b.add_theme_stylebox_override("normal",
			_flat(Color(NoirTokens.PANEL_CHARCOAL, 0.78), NoirTokens.BORDER_ASH, 1))
		b.add_theme_stylebox_override("hover",
			_flat(Color(NoirTokens.RAISED_SURFACE, 0.9), NoirTokens.SIGNAL_AMBER, 1))
		b.add_theme_stylebox_override("pressed",
			_flat(NoirTokens.RAISED_SURFACE, NoirTokens.SIGNAL_AMBER, 2))
		b.add_theme_stylebox_override("focus",
			_flat(Color(0, 0, 0, 0), NoirTokens.SIGNAL_AMBER, 2))
		b.add_theme_stylebox_override("disabled",
			_flat(Color(NoirTokens.PANEL_CHARCOAL, 0.5), Color(NoirTokens.BORDER_ASH, 0.5), 1))

	var normal_text := NoirTokens.INTERFACE_BLACK if primary else NoirTokens.PRIMARY_TEXT
	b.add_theme_color_override("font_color", normal_text)
	b.add_theme_color_override("font_hover_color", normal_text)
	b.add_theme_color_override("font_pressed_color", normal_text)
	b.add_theme_color_override("font_focus_color", normal_text)
	b.add_theme_color_override("font_disabled_color", NoirTokens.MUTED_TEXT)


static func style_slider(s: HSlider) -> void:
	UIStyle.style_slider(s)
	# UIStyle.style_slider crea StyleBoxFlat nuovi a ogni chiamata (nessuna
	# istanza statica/condivisa fra slider): gli override sono per-istanza e
	# sicuri da sostituire con copie ritinteggiate in ambra segnale.
	for item in ["slider", "grabber_area", "grabber_area_highlight"]:
		var original := s.get_theme_stylebox(item) as StyleBoxFlat
		if original == null:
			continue
		var copy := original.duplicate() as StyleBoxFlat
		copy.bg_color = NoirTokens.SIGNAL_AMBER
		s.add_theme_stylebox_override(item, copy)


static func modal_dim(alpha: float) -> ColorRect:
	var dim := ColorRect.new()
	dim.color = Color(NoirTokens.NERO, alpha)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	return dim


static func apply_to_dialog(d: ConfirmationDialog) -> void:
	var ok := d.get_ok_button()
	var cancel := d.get_cancel_button()
	style_button(ok, true)
	style_button(cancel, false)
	for btn in [ok, cancel]:
		if not btn.pressed.is_connected(_play_tap):
			btn.pressed.connect(_play_tap)


static func section_header(text: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.add_child(UIStyle.make_heading(text, 26, NoirTokens.SODIO))
	box.add_child(UIStyle.rule(240.0, 2.0, 0.55))
	return box


# Tap sonoro dei menu: nessun errore se l'autoload manca (test/editor).
# AudioDirector.play(path, volume_db=0.0, pitch=1.0, ...) ha default per gli
# altri parametri, quindi basta il percorso.
static func _play_tap() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var root := tree.root
	if root == null:
		return
	var ad := root.get_node_or_null("AudioDirector")
	if ad != null and ad.has_method("play"):
		ad.call("play", GamePaths.SFX_PHONE_TAP)
