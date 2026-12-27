class_name NoirTokens
extends RefCounted

# PALETTE UNICA "NOIR / JAZZ" (overhaul 2026-12-18, sostituisce UIPalette +
# GameStyle + ColorMood). Un solo vocabolario di colori per HUD, menu e mondo:
# i call-site migrano qui e cambiano colore in un punto solo.
# Valori da spec HUD (01_SPEC_HUD.md): ambra #E6A33B, verde acqua #70C7B7,
# avorio #E8DCC5, freccia #F2F0E9, fondi nero/antracite.

# --- Superfici e testi -------------------------------------------------------
const INTERFACE_BLACK := Color("#101511")   # fondo pannelli e overlay (verde-nero da riferimento)
const PANEL_CHARCOAL  := Color("#1A201C")   # pannelli principali
const RAISED_SURFACE  := Color("#252D28")   # elementi selezionati / livelli superiori
const BORDER_ASH      := Color("#4E554B")   # bordi e separatori sottili

const PRIMARY_TEXT    := Color("#E8DCC5")   # testo principale e icone
const SECONDARY_TEXT  := Color("#A8A294")   # testo secondario
const MUTED_TEXT      := Color("#767A6E")   # informazioni disabilitate

# --- Colori funzionali -------------------------------------------------------
const SIGNAL_AMBER := Color("#C9903B")  # arco ebbrezza, munizioni, obiettivi, interazioni
const FADED_TEAL   := Color("#6FA08E")  # arco sfaso, conferme, feedback secondari
const OXIDE_RED    := Color("#B04A42")  # salute, danni, pericolo
const MUTANT_OLIVE := Color("#9A9B62")  # risorse fisiche
const MUTED_ORCHID := Color("#7A5570")  # anomalie, solo quando pertinenti

# Ruoli semantici (nomi compatibili con i call-site storici)
const BACKGROUND := INTERFACE_BLACK
const SURFACE := PANEL_CHARCOAL
const PANEL := PANEL_CHARCOAL
const SECONDARY := SECONDARY_TEXT
const TEXT := PRIMARY_TEXT
const TEXT_DIM := MUTED_TEXT
const TEXT_FAINT := MUTED_TEXT
const ACCENT := SIGNAL_AMBER
const HOVER := SIGNAL_AMBER
const DATA := FADED_TEAL
const POSITIVE := FADED_TEAL
const CONFIRM := FADED_TEAL
const WARNING := MUTANT_OLIVE
const NOTICE := SIGNAL_AMBER
const DANGER := OXIDE_RED
const ENERGY := MUTED_ORCHID
const LINE := BORDER_ASH
const SELECTED := RAISED_SURFACE
const BORDER := Color("#4E554B", 0.6)

# Alias storici italiani / GameStyle (stessi valori, un solo vocabolario)
const INCHIOSTRO := INTERFACE_BLACK
const SMOG := PANEL_CHARCOAL
const SPETTRO := FADED_TEAL
const SPECTRE := FADED_TEAL
const AURA := MUTED_ORCHID
const SODIO := SIGNAL_AMBER
const PERICOLO := OXIDE_RED
const OSSO := PRIMARY_TEXT
const ORCHIDEA := MUTED_ORCHID
const CORALLO := OXIDE_RED
const MENTA := FADED_TEAL
const ACIDO := MUTANT_OLIVE
const CREPUSCOLO := MUTED_ORCHID
const MAUVE := BORDER_ASH
const BORDEAUX := DANGER
const OCRA := ACCENT
const VERDE := POSITIVE
const NERO := BACKGROUND
const BIANCO := TEXT
const INK := NERO
const BUTTON := NERO
const BONE := BIANCO
const BLOOD := BORDEAUX
const PINK := MUTED_ORCHID
const FLESH := OCRA
const GREEN := VERDE
const EMBER := OCRA
const PEACH := OCRA
const LAVENDER := AURA
const SKY := VERDE
const GOLD := OCRA
const RADIUS := 2     # angoli leggermente squadrati

# Opacità veli
const MODAL_DIM_ALPHA := 0.92
const PANEL_ALPHA := 0.94
const GLASS_ALPHA := 0.86

# --- Font di gioco (sistema neutro, display ingrassato) ----------------------
const FONT_DIR := "res://assets/fonts/"
const FONT_FILES := {
	&"title": "BebasNeue-Regular.ttf",
	&"edition": "BebasNeue-Regular.ttf",
	&"head": "BebasNeue-Regular.ttf",
	&"alarm": "BebasNeue-Regular.ttf",
	&"body": "Barlow-Regular.ttf",
	&"flavor": "Barlow-Regular.ttf",
	&"chronicle": "Barlow-Medium.ttf",
	&"caption": "Barlow-Regular.ttf",
	&"pixel": "VT323-Regular.ttf",
	&"mono": "VT323-Regular.ttf",
	&"mono_bold": "Barlow-SemiBold.ttf",
}

static var _fonts := {}


static func font(role: StringName = &"body", glyph_spacing: int = 0) -> Font:
	var key := StringName("%s|%d" % [role, glyph_spacing])
	if not _fonts.has(key):
		_fonts[key] = _make_font(role, glyph_spacing)
	return _fonts[key]


static func _make_font(role: StringName, glyph_spacing: int) -> Font:
	var symbols: SystemFont = SystemFont.new()
	symbols.font_names = PackedStringArray(["Segoe UI Symbol", "Noto Sans Symbols", "DejaVu Sans", "sans-serif"])
	var main: FontFile = _load_file(role)
	if main == null:
		var fb := FontVariation.new()
		fb.base_font = symbols
		if role in [&"title", &"head", &"edition", &"alarm", &"mono_bold"]:
			fb.variation_embolden = 0.7
		if glyph_spacing != 0:
			fb.spacing_glyph = glyph_spacing
		return fb
	var variation := FontVariation.new()
	variation.base_font = main
	variation.fallbacks = [symbols]
	if glyph_spacing != 0:
		variation.spacing_glyph = glyph_spacing
	return variation


static func _load_file(role: StringName) -> FontFile:
	var path := FONT_DIR + str(FONT_FILES.get(role, FONT_FILES[&"body"]))
	if not ResourceLoader.exists(path):
		return null
	return load(path) as FontFile


static func modal_color() -> Color:
	return Color(BACKGROUND.r, BACKGROUND.g, BACKGROUND.b, MODAL_DIM_ALPHA)


static func glass(alpha: float = GLASS_ALPHA) -> Color:
	return Color(PANEL.r, PANEL.g, PANEL.b, clampf(alpha, 0.0, 1.0))


# --- Mood binding (ex ColorMood): colori dinamici registrati ----------------
const PRIMARY   := Color("#E6A33B")
const DARK      := Color("#121014")
const BROWN     := Color("#78604A")




static func muzzle() -> Color: return PRIMARY
static func blood() -> Color: return OXIDE_RED


static func npc_color(role: String) -> Color:
	match role:
		"wood": return BROWN
		"skin": return PRIMARY_TEXT
		"coat": return DARK
		"beard": return PRIMARY_TEXT
	return PRIMARY_TEXT
