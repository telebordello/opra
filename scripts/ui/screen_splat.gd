class_name ScreenSplat
extends Control

# Schizzo di sangue sullo schermo: macchia ai bordi (mai al centro dove si
# mira) che resta un attimo e poi si dissolve con una dissolvenza morbida.

static var _soft: GradientTexture2D
var blobs: Array = []
var color := Color(NoirTokens.BORDEAUX, 0.55)


static func _tex() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(NoirTokens.BIANCO, 1.0))
		g.set_color(1, Color(NoirTokens.BIANCO, 0.0))
		g.add_point(0.45, Color(NoirTokens.BIANCO, 0.55))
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
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vp := get_viewport_rect().size
	var edge := randi() % 4
	var c := Vector2(randf_range(0.05, 0.95) * vp.x, randf_range(0.05, 0.95) * vp.y)
	match edge:
		0: c.x = randf_range(0.0, 0.12) * vp.x
		1: c.x = randf_range(0.88, 1.0) * vp.x
		2: c.y = randf_range(0.0, 0.12) * vp.y
		3: c.y = randf_range(0.8, 0.95) * vp.y
	var big := randf_range(30.0, 56.0)
	blobs.append([c, big])
	for i in randi_range(3, 6):
		var a := randf() * TAU
		blobs.append([c + Vector2(cos(a), sin(a)) * randf_range(big * 0.6, big * 1.8), randf_range(5.0, big * 0.3)])
	modulate.a = 1.0
	# Dissolvenza alla fine: resta nitido ~1,8 s, poi sfuma in 0,9 s.
	var tw := create_tween()
	tw.tween_interval(1.8)
	tw.tween_property(self, "modulate:a", 0.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(queue_free)


func _draw() -> void:
	var t := _tex()
	for b in blobs:
		var r: float = b[1] * 1.7
		draw_texture_rect(t, Rect2(b[0] - Vector2(r, r), Vector2(r, r) * 2.0), false, color)
