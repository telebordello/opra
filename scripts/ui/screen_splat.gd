class_name ScreenSplat
extends Control

# Schizzo di sangue sullo schermo: macchia radiale che resta nitida e si stacca senza dissolvenze.

static var _soft: GradientTexture2D
var blobs: Array = []
var color := Color(GameStyle.BORDEAUX, 0.3)


static func _tex() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(GameStyle.BIANCO, 1.0))
		g.set_color(1, Color(GameStyle.BIANCO, 0.0))
		g.add_point(0.45, Color(GameStyle.BIANCO, 0.55))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 128
		_soft.height = 128
	return _soft


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var vp := get_viewport_rect().size
	# Ai bordi dello schermo, mai al centro dove si mira
	var edge := randi() % 4
	var c := Vector2(randf_range(0.05, 0.95) * vp.x, randf_range(0.05, 0.95) * vp.y)
	match edge:
		0: c.x = randf_range(0.0, 0.12) * vp.x
		1: c.x = randf_range(0.88, 1.0) * vp.x
		2: c.y = randf_range(0.0, 0.12) * vp.y
		3: c.y = randf_range(0.8, 0.95) * vp.y
	var big := randf_range(26.0, 48.0)
	blobs.append([c, big])
	for i in randi_range(3, 6):
		var a := randf() * TAU
		blobs.append([c + Vector2(cos(a), sin(a)) * randf_range(big * 0.6, big * 1.8), randf_range(5.0, big * 0.3)])
	modulate.a = 1.0
	var timer := create_tween()
	timer.tween_interval(2.7)
	timer.tween_callback(queue_free)


func _draw() -> void:
	var t := _tex()
	for b in blobs:
		var r: float = b[1] * 1.7
		draw_texture_rect(t, Rect2(b[0] - Vector2(r, r), Vector2(r, r) * 2.0), false, color)
