class_name Reticle
extends Control

# Mirino disegnato: quattro tacche bianche con bordo nero e un punto al centro.
# "gap" e' la distanza delle tacche dal centro.

var gap := 5.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var length := 8.0
	for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(dir * gap, dir * (gap + length), NoirTokens.NERO, 5.0)
	for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(dir * gap, dir * (gap + length), NoirTokens.BIANCO, 2.0)
	draw_circle(Vector2.ZERO, 2.5, NoirTokens.NERO)
	draw_circle(Vector2.ZERO, 1.5, NoirTokens.BIANCO)
