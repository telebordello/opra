class_name TerminalStyle
extends RefCounted

## Pelle unica del terminale OPRA (Fase 7).
##
## Il terminale è l'estensione dei menu: avvio, menu principale, sottomenu,
## pausa e game over usano queste stesse regole, costruite sopra la palette
## unica (OpraTokens) e il font mono VT323.
##
## Regole:
##  - sfondo INTERFACE_BLACK, testo fosforo/ambra, nessun pannello pieno;
##  - font mono VT323 per tutto, Bebas solo per i titoli;
##  - righe sottili, angoli quasi invisibili, scanline leggere.

const BLACK := OpraTokens.INTERFACE_BLACK
const PHOSPHOR := OpraTokens.PHOSPHOR
const PHOSPHOR_SOFT := OpraTokens.PHOSPHOR_SOFT
const PHOSPHOR_DEEP := OpraTokens.PHOSPHOR_DEEP
const AMBER := OpraTokens.SIGNAL_AMBER
const DANGER := OpraTokens.OXIDE_RED
const TEXT := OpraTokens.PRIMARY_TEXT
const DIM := OpraTokens.MUTED_TEXT
const TEAL := OpraTokens.FADED_TEAL
const BORDER := OpraTokens.BORDER_ASH

const FONT_TITLE := 40
const FONT_LINE := 26
const FONT_SMALL := 20
const FONT_MICRO := 17

# Riga dei comandi di gioco mostrata nel dossier del menu.
# NIENTE comando della luce portatile: non esiste in questo gioco.
const GAME_CONTROLS: Array[String] = [
	"WASD · MUÒVITI",
	"MOUSE · SPARA / MIRA",
	"E · INTERAZIONI",
	"H · BÌVINI",
	"M · MAPPA",
	"P · TELEFUNU",
	"V · PUGNI",
	"R · CÀRRICA",
	"G · AFFIRRA",
	"B · GUARDA 'N ARRETU",
	"ALT · S'AFFUNNÀ",
	"Q · FUMA",
]

# Etichette delle statistiche: chiave = etichetta di PlayerStats, valore = forma
# mostrata nel terminale. Le etichette sono già sancataldesi; la mappa resta
# come sede unica della forma in maiuscolo.
const STAT_LABELS := {
	"Tempu": "TEMPU",
	"Uccisioni": "UCCISI",
	"Colpi sparati": "COLPI SPARATI",
	"Colpi a segnu": "COLPI A SEGNU",
	"Precisioni": "PRECISIONI",
	"Dannu subitu": "DANNU SUBITU",
	"Birri vivuti": "BIRRI VIVUTI",
	"Sigaretti fumati": "SIGARETTI FUMATI",
	"Guadagnatu": "GUADAGNATU",
	"Spisu": "SPISU",
	"Distanza": "DISTANZA",
	"Sfaso massimu": "SFASO MASSIMU",
	"Mbriacura massima": "MBRIACURA MASSIMA",
	"Notti": "NOTTI",
	"Morti": "MORTI",
}


# --- Testi ---------------------------------------------------------------------

static func label(text: String, size: int = FONT_LINE, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", OpraTokens.font(&"mono"))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func title(text: String, size: int = FONT_TITLE, color: Color = AMBER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", OpraTokens.font(&"title"))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func rule(width: float = 0.0, alpha: float = 0.45) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(PHOSPHOR_DEEP, alpha)
	r.custom_minimum_size = Vector2(width, 1.0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func stat_label(italian: String) -> String:
	return str(STAT_LABELS.get(italian, italian.to_upper()))


static func controls_lines() -> Array[String]:
	return GAME_CONTROLS.duplicate()


# --- Formati -------------------------------------------------------------------

static func format_date(unix: int) -> String:
	if unix <= 0:
		return "—"
	var zone := Time.get_time_zone_from_system()
	var bias_sec := int(zone.get("bias", 0)) * 60
	var d := Time.get_datetime_dict_from_unix_time(unix + bias_sec)
	return "%02d/%02d/%04d %02d:%02d" % [
		int(d.get("day", 0)), int(d.get("month", 0)), int(d.get("year", 0)),
		int(d.get("hour", 0)), int(d.get("minute", 0)),
	]


static func format_playtime(seconds: float) -> String:
	var total := maxi(0, int(seconds))
	return "%02d:%02d:%02d" % [total / 3600, (total % 3600) / 60, total % 60]


# Etichetta con puntini fino a una larghezza fissa (righe allineate in VT323).
static func dotted(text: String, width: int = 26) -> String:
	var clean := text.strip_edges()
	var room := maxi(2, width - clean.length())
	return clean + " " + ".".repeat(room)


# --- Controlli -----------------------------------------------------------------

static func menu_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", OpraTokens.font(&"mono"))
	b.add_theme_font_size_override("font_size", FONT_LINE)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", AMBER)
	b.add_theme_color_override("font_focus_color", AMBER)
	b.add_theme_color_override("font_pressed_color", AMBER)
	b.add_theme_color_override("font_disabled_color", Color(DIM, 0.55))
	b.add_theme_stylebox_override("normal", line_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0)))
	b.add_theme_stylebox_override("hover", line_box(Color(PHOSPHOR, 0.04), Color(PHOSPHOR, 0.55)))
	b.add_theme_stylebox_override("focus", line_box(Color(PHOSPHOR, 0.06), AMBER))
	b.add_theme_stylebox_override("pressed", line_box(Color(AMBER, 0.10), AMBER))
	b.add_theme_stylebox_override("disabled", line_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0)))
	return b


static func line_box(bg: Color, border: Color, left_w: int = 2, bottom_w: int = 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.border_width_left = left_w
	box.border_width_bottom = bottom_w
	box.border_width_top = 0
	box.border_width_right = 0
	box.set_corner_radius_all(0)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 4.0
	box.content_margin_bottom = 4.0
	return box


static func panel_style(alpha: float = 0.72) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(BLACK, clampf(alpha, 0.0, 1.0))
	sb.border_color = Color(PHOSPHOR_DEEP, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)
	sb.set_content_margin_all(18)
	return sb


static func line_edit_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(BLACK, 0.9)
	sb.border_color = Color(PHOSPHOR_DEEP, 0.7)
	sb.border_width_bottom = 1
	sb.border_width_left = 2
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb
