class_name OpraTokens
extends RefCounted

# PALETTE UNICA dell'interfaccia: oro, amaranto e nero.
# Un solo vocabolario di colori per HUD, telefono, menu e finestre di dialogo.
# Nessun avorio, verde o teal: il testo e' oro pallido, gli accenti sono
# oro (dati/azioni) e amaranto (vita, danno, pericolo, anomalie).

const INTERFACE_BLACK := Color("#0A0806")
const PANEL_CHARCOAL := Color("#140F0A")
const RAISED_SURFACE := Color("#1E1610")
const BORDER_ASH := Color("#4A3418")

const PRIMARY_TEXT := Color("#F2DCA8")
const SECONDARY_TEXT := Color("#C9A24B")
const MUTED_TEXT := Color("#8C6D2F")

const SIGNAL_AMBER := Color("#C9A24B")
const FADED_TEAL := Color("#E8C56A")
const OXIDE_RED := Color("#A62F40")
const MUTANT_OLIVE := Color("#8C6D2F")
const MUTED_ORCHID := Color("#7E1F2D")

const PHOSPHOR := Color("#F2DCA8")
const PHOSPHOR_SOFT := Color("#D9BC7A")
const PHOSPHOR_DEEP := Color("#8C6D2F")

# Famiglia esplicita, per chi vuole nominare i tre colori senza alias.
# (GOLD e' gia' definito sotto, negli alias storici: stesso valore.)
const GOLD_BRIGHT := Color("#E8C56A")
const GOLD_PALE := Color("#F2DCA8")
const GOLD_DEEP := Color("#8C6D2F")
const AMARANTO := Color("#7E1F2D")
const AMARANTO_BRIGHT := Color("#A62F40")
const AMARANTO_DEEP := Color("#4A1018")

# Alias storici del progetto originale (stessi valori, un solo vocabolario).
const PANEL := PANEL_CHARCOAL
const TEXT_FAINT := MUTED_TEXT
const SECONDARY := SECONDARY_TEXT
const INCHIOSTRO := INTERFACE_BLACK
const SMOG := PANEL_CHARCOAL
const SPECTRE := FADED_TEAL
const AURA := MUTED_ORCHID
const OSSO := PRIMARY_TEXT
const ORCHIDEA := MUTED_ORCHID
const CORALLO := OXIDE_RED
const MENTA := FADED_TEAL
const CREPUSCOLO := MUTED_ORCHID
const MAUVE := BORDER_ASH
const BORDEAUX := OXIDE_RED
const BUTTON := INTERFACE_BLACK
const BONE := PRIMARY_TEXT
const BLOOD := OXIDE_RED
const PINK := MUTED_ORCHID
const FLESH := SIGNAL_AMBER
const GREEN := FADED_TEAL
const EMBER := SIGNAL_AMBER
const PEACH := SIGNAL_AMBER
const LAVENDER := MUTED_ORCHID
const SKY := FADED_TEAL
const GOLD := SIGNAL_AMBER

# Alias semantici usati dal codice.
const BACKGROUND := INTERFACE_BLACK
const SURFACE := PANEL_CHARCOAL
const TEXT := PRIMARY_TEXT
const TEXT_DIM := MUTED_TEXT
const ACCENT := SIGNAL_AMBER
const DANGER := OXIDE_RED
const INK := INTERFACE_BLACK
const BIANCO := PRIMARY_TEXT
const OCRA := SIGNAL_AMBER
const SODIO := SIGNAL_AMBER
const PERICOLO := OXIDE_RED
const SPETTRO := FADED_TEAL
const ACIDO := MUTANT_OLIVE
const VERDE := FADED_TEAL
const NERO := INTERFACE_BLACK
const RADIUS := 2

const FONT_DIR := "res://assets/fonts/"
const FONT_FILES := {
	&"title": "BebasNeue-Regular.ttf",
	&"head": "BebasNeue-Regular.ttf",
	&"body": "Barlow-Regular.ttf",
	&"chronicle": "Barlow-Medium.ttf",
	&"mono": "VT323-Regular.ttf",
	&"mono_bold": "Barlow-SemiBold.ttf",
}

static var _fonts := {}


static func font(role: StringName = &"body") -> Font:
	if _fonts.has(role):
		return _fonts[role]
	var file_name := str(FONT_FILES.get(role, FONT_FILES[&"body"]))
	var path := FONT_DIR + file_name
	if ResourceLoader.exists(path):
		_fonts[role] = load(path) as Font
	else:
		_fonts[role] = ThemeDB.fallback_font
	return _fonts[role]


static func modal_color(alpha: float = 0.92) -> Color:
	return Color(INTERFACE_BLACK.r, INTERFACE_BLACK.g, INTERFACE_BLACK.b, alpha)
