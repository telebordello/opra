class_name GameStyle
extends RefCounted

# LINGUA GRAFICA: tre soli colori base, da cui derivano tutte le sfumature
# dell'interfaccia. NERO e BIANCO sono rispettivamente il verde quasi nero e
# l'oro chiarissimo: cosi' nessun elemento "stona" fuori palette.

# PALETTE UFFICIALE DELL'INTERFACCIA (le altre costanti sono alias, tenuti per compatibilita')
const BORDEAUX := Color("#B03A3A")   # rosso: danni, allerta e stati ostili
const OCRA := Color("#D4B84A")       # oro: accento, titoli e denaro
const VERDE := Color("#2E9E4F")      # verde: stati positivi e superfici scure
const NERO := Color("#10150F")       # verde quasi nero: superfici e ombre
const BIANCO := Color("#F2EBD0")     # oro chiarissimo: testo e luce

const RADIUS := 2   # angoli quasi vivi (stile retro) di pannelli e pulsanti
const INK := NERO
const PANEL := NERO
const BUTTON := NERO
const BONE := BIANCO
const BLOOD := BORDEAUX
const PINK := BORDEAUX
const FLESH := OCRA
const GREEN := VERDE
const EMBER := OCRA
const PEACH := OCRA
const LAVENDER := BIANCO
const SKY := VERDE
const GOLD := OCRA

# Font del gioco (assets/fonts), uno per ruolo. Tre famiglie, tutte con copertura
# completa di lettere, numeri, accenti ed euro:
#  title/body/chronicle -> Doto (pixel tecnologico)
#  head/flavor/edition  -> Handjet (griglia condensata)
#  pixel/mono/mono_bold -> VT323 / Doto Bold (terminale retrò)
# I nomi dei file rispettano la maiuscola/originale dei font scaricati.
const FONT_DIR := "res://assets/fonts/"
const FONT_FILES := {
	&"title": "Doto-Bold.ttf",
	&"head": "Handjet-Bold.ttf",
	&"body": "Doto-Regular.ttf",
	&"flavor": "Handjet-Regular.ttf",
	&"edition": "Handjet-Regular.ttf",
	&"pixel": "VT323-Regular.ttf",
	&"mono": "VT323-Regular.ttf",
	&"mono_bold": "Doto-Bold.ttf",
	&"chronicle": "Doto-Bold.ttf",
}

static var _fonts := {}


static func font(role: StringName = &"body") -> Font:
	if not _fonts.has(role):
		_fonts[role] = _make_font(role)
	return _fonts[role]


static func _make_font(role: StringName) -> Font:
	var symbols: SystemFont = SystemFont.new()
	symbols.font_names = PackedStringArray(["Segoe UI Symbol", "Noto Sans Symbols", "DejaVu Sans", "sans-serif"])

	var main: FontFile = _load_file(role)
	if main == null:
		return symbols

	# Catena di fallback a senso unico: evita il ciclo head -> body -> head
	# che Godot segnala come "Cyclic font fallback".
	var chain: Array[Font] = []
	# Il font body (Doto) fa da fallback per gli altri, ma non puo' essere fallback
	# di se' stesso: diversi ruoli condividono la stessa risorsa FontFile.
	var body_font: FontFile = _load_file(&"body")
	if body_font != null and body_font != main:
		chain.append(body_font)
	chain.append(symbols)
	main.fallbacks = chain
	return main


static func _load_file(role: StringName) -> FontFile:
	return load(FONT_DIR + str(FONT_FILES.get(role, FONT_FILES[&"body"]))) as FontFile
