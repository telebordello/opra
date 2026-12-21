class_name NoirBulletIcon
extends Control

# Icona proiettile color ottone per il contatore munizioni (spec HUD):
# punta in rame, bossolo ottone con due anelli, fondello scuro.
# Disegnata in codice: nessun asset esterno da importare.

const BRASS := Color("#D9B878")
const BRASS_DARK := Color("#A37F3F")
const COPPER := Color("#E3C491")
const COPPER_DARK := Color("#9C7440")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(13.0, 34.0)


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 4.0 or h < 10.0:
		return
	var cx := w * 0.5
	# Punta (ogiva semplificata: triangolo smussato)
	var tip := PackedVector2Array([
		Vector2(cx, 0.0),
		Vector2(w * 0.78, h * 0.34),
		Vector2(w * 0.22, h * 0.34),
	])
	draw_colored_polygon(tip, COPPER)
	draw_line(Vector2(cx, 0.0), Vector2(w * 0.78, h * 0.34), COPPER_DARK, 1.0, true)
	# Spalla bossolo
	draw_colored_polygon(PackedVector2Array([
		Vector2(w * 0.22, h * 0.34),
		Vector2(w * 0.78, h * 0.34),
		Vector2(w * 0.86, h * 0.52),
		Vector2(w * 0.14, h * 0.52),
	]), BRASS.darkened(0.12))
	# Corpo bossolo con anelli
	draw_rect(Rect2(w * 0.14, h * 0.52, w * 0.72, h * 0.40), BRASS)
	draw_line(Vector2(w * 0.14, h * 0.64), Vector2(w * 0.86, h * 0.64), BRASS_DARK, 1.2, true)
	draw_line(Vector2(w * 0.14, h * 0.80), Vector2(w * 0.86, h * 0.80), BRASS_DARK, 1.2, true)
	# Fondello
	draw_rect(Rect2(w * 0.10, h * 0.92, w * 0.80, h * 0.08), COPPER_DARK)
