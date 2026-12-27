class_name Bleed
extends Control

# "Sanguinamento" dell'interfaccia: gocce che colano lente da un bordo di un controllo.
# Uso: Bleed.attach(controllo, colore, quante_gocce, dal_basso, lunghezza_max)

var color := NoirTokens.GREEN
var from_bottom := true
var max_len := 70.0
var drips: Array[Dictionary] = []
var t := 0.0


static func attach(target: Control, drip_color: Color = NoirTokens.GREEN, count: int = 8, bottom: bool = true, length: float = 70.0) -> Bleed:
	var b := Bleed.new()
	b.color = drip_color
	b.from_bottom = bottom
	b.max_len = length
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.set_anchors_preset(Control.PRESET_FULL_RECT)
	target.add_child(b)
	b._make(count)
	return b


func _make(count: int) -> void:
	for i in range(count):
		drips.append({
			"x": (i + randf_range(0.15, 0.85)) / float(count),   # posizione relativa 0..1
			"w": randf_range(3.0, 7.0),
			"len": randf_range(0.3, 1.0) * max_len,
			"speed": randf_range(6.0, 22.0),
			"offset": randf_range(0.0, 8.0),
			"hold": randf_range(2.0, 6.0),
		})


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	var y0 := size.y if from_bottom else 0.0
	var dir := 1.0 if from_bottom else 1.0   # le gocce scendono sempre verso il basso
	for d in drips:
		var life := t - float(d["offset"])
		if life <= 0.0:
			continue
		var grow_time: float = float(d["len"]) / float(d["speed"])
		var cycle: float = grow_time + float(d["hold"]) + 1.5
		life = fposmod(life, cycle)
		var length: float = minf(life * float(d["speed"]), float(d["len"]))
		var alpha := 1.0 if life < grow_time + float(d["hold"]) else 1.0 - (life - grow_time - float(d["hold"])) / 1.5
		var x: float = float(d["x"]) * size.x
		var w: float = float(d["w"]) * 0.7
		length *= 0.6
		# alone morbido (finta sfocatura) + nucleo molto tenue
		draw_rect(Rect2(x - w * 1.6, y0, w * 3.2, length * dir), Color(color, 0.07 * alpha))
		draw_circle(Vector2(x, y0 + length * dir), w * 2.0, Color(color, 0.06 * alpha))
		draw_rect(Rect2(x - w * 0.5, y0, w, length * dir), Color(color, 0.22 * alpha))
		draw_circle(Vector2(x, y0 + length * dir), w * 0.9, Color(color, 0.22 * alpha))
