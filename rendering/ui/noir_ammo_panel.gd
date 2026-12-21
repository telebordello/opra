class_name NoirAmmoPanel
extends PanelContainer

# Pannello munizioni a trapezio (reference HUD Noir): guscio angolare con
# bordo sinistro inclinato, disegnato in _draw invece dello StyleBox
# rettangolare. I margini di contenuto stanno nel MarginContainer figlio
# (vedi hud.gd::_layout_hud): qui si disegna solo il guscio.


func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 8.0 or h < 8.0:
		return
	var slant := clampf(h * 0.45, 8.0, 28.0)
	var pts := PackedVector2Array([
		Vector2(slant, 1.0),
		Vector2(w - 1.0, 1.0),
		Vector2(w - 1.0, h - 1.0),
		Vector2(1.0, h - 1.0),
	])
	draw_colored_polygon(pts, Color(0.07, 0.07, 0.08, 0.66))
	var border := PackedVector2Array(pts)
	border.append(pts[0])
	draw_polyline(border, Color("#E6A33B", 0.85), 2.0, true)
	# Accento pieno sul lato inclinato, come nella reference.
	draw_line(pts[3], pts[0], Color("#E6A33B", 0.95), 2.0, true)
