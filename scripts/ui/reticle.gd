class_name Reticle
extends Control

# Mirino disegnato: quattro tacche bianche con bordo nero e un punto al centro.
# "gap" e' la distanza delle tacche dal centro (piu' largo col fucile a pompa).

var gap := 5.0
var hit_time := 0.0


func pop() -> void:
	hit_time = 0.22
	queue_redraw()


func _process(delta: float) -> void:
	if hit_time > 0.0:
		hit_time = maxf(0.0, hit_time - delta)
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var length := 8.0
	for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(dir * gap, dir * (gap + length), GameStyle.NERO, 5.0)
	for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(dir * gap, dir * (gap + length), GameStyle.BIANCO, 2.0)
	if hit_time > 0.0:
		var k := hit_time / 0.22
		var r := 6.0 + (1.0 - k) * 8.0
		for diag in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			draw_line(diag * r, diag * (r + 8.0), GameStyle.NERO, 6.0)
			draw_line(diag * r, diag * (r + 8.0), Color(GameStyle.BORDEAUX, k), 3.0)
	draw_circle(Vector2.ZERO, 2.5, GameStyle.NERO)
	draw_circle(Vector2.ZERO, 1.5, GameStyle.BIANCO)
