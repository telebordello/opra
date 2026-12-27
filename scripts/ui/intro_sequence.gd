class_name IntroSequence
extends CanvasLayer

# Introduzione: testo che si scrive a macchina su nero, scena semplificata (due sagome
# in un bar anni '30 in finto 3D, con barre cinematiche), poi nero e il gioco appare mentre le barre escono.
# Invio / Spazio salta tutto. Alla fine emette "finished" (e si elimina).

signal finished

const TEXT_KEY := "INTRO_TEXT"
const LINES := ["INTRO_L1", "INTRO_L2", "INTRO_L3"]   # parlano a turno: sagoma sinistra, destra, sinistra
const BAR_FRACTION := 0.12


# La scena disegnata in finto 3D (prospettiva a punto di fuga): retro di un bar anni '30,
# luce gialla che balla, fumo, due sagome col cappello che parlano al tavolino
class Scene2D extends Control:
	var t := 0.0
	var speaker := -1
	var lamp := 1.0
	var smoke: Array[Vector3] = []   # x, y (0..1) ed eta'

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for i in 45:
			smoke.append(Vector3(randf_range(0.34, 0.66), randf_range(0.2, 0.85), randf()))

	func _process(delta: float) -> void:
		t += delta
		for i in smoke.size():
			var p := smoke[i]
			p.y -= delta * 0.035
			p.x += sin(t * 0.6 + p.z * 9.0) * delta * 0.012
			p.z += delta * 0.12
			if p.z > 1.0 or p.y < 0.12:
				p = Vector3(randf_range(0.4, 0.6), randf_range(0.7, 0.8), 0.0)
			smoke[i] = p
		if randf() < 0.02:
			lamp = randf_range(0.45, 0.75)
		lamp = move_toward(lamp, 1.0, delta * 3.0)
		queue_redraw()

	func _ellipse(c: Vector2, rx: float, ry: float, color: Color) -> void:
		var pts := PackedVector2Array()
		for i in 22:
			var a := TAU * i / 22.0
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		draw_colored_polygon(pts, color)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var bl := Vector2(w * 0.24, h * 0.20)   # parete di fondo: angolo alto-sinistro
		var br := Vector2(w * 0.76, h * 0.60)   # ... e basso-destro (il punto di fuga e' al centro)
		var wall := NoirTokens.NERO.lightened(0.12)
		draw_rect(Rect2(bl, br - bl), wall.darkened(0.1))
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(bl.x, bl.y), Vector2(bl.x, br.y), Vector2(0, h)]), wall.darkened(0.4))
		draw_colored_polygon(PackedVector2Array([Vector2(w, 0), Vector2(br.x, bl.y), Vector2(br.x, br.y), Vector2(w, h)]), wall.darkened(0.4))
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(br.x, bl.y), Vector2(bl.x, bl.y)]), NoirTokens.NERO.darkened(0.1))
		# Pavimento a scacchi in prospettiva
		var rows := 8
		var cols := 10
		for r in rows:
			for c in cols:
				var d0 := pow(float(r) / rows, 1.7)
				var d1 := pow(float(r + 1) / rows, 1.7)
				var quad := PackedVector2Array()
				for cr in [Vector2(c, d0), Vector2(c + 1, d0), Vector2(c + 1, d1), Vector2(c, d1)]:
					var bx := lerpf(bl.x, br.x, cr.x / cols)
					var fx := lerpf(-0.3 * w, 1.3 * w, cr.x / cols)
					quad.append(Vector2(lerpf(bx, fx, cr.y), lerpf(br.y, h, cr.y)))
				draw_colored_polygon(quad, NoirTokens.NERO.lightened(0.06) if (r + c) % 2 == 0 else NoirTokens.NERO)
		# Scaffali con bottiglie e bancone sul fondo
		var cols_b := [NoirTokens.VERDE.darkened(0.2), NoirTokens.OCRA.darkened(0.2), NoirTokens.BORDEAUX.darkened(0.2)]
		for shelf in 2:
			var sy := bl.y + (br.y - bl.y) * (0.28 + shelf * 0.26)
			for i in 18:
				var bx := bl.x + (i + 0.5) * (br.x - bl.x) / 18.0
				var bh := 14.0 + float((i * 37 + shelf * 11) % 5) * 5.0
				draw_rect(Rect2(bx - 5, sy - bh, 10, bh), cols_b[(i + shelf) % 3].darkened(0.3))
			draw_line(Vector2(bl.x, sy), Vector2(br.x, sy), NoirTokens.OCRA.darkened(0.35), 3.0)
		draw_rect(Rect2(bl.x, br.y - h * 0.07, br.x - bl.x, h * 0.07), NoirTokens.NERO.lightened(0.08))
		draw_line(Vector2(bl.x, br.y - h * 0.07), Vector2(br.x, br.y - h * 0.07), Color(NoirTokens.OCRA, 0.35), 2.0)
		# Luce dalle persiane sulla parete sinistra
		for i in 7:
			var y0 := h * (0.2 + i * 0.07)
			draw_line(Vector2(w * 0.01, y0), Vector2(w * 0.21, y0 + h * 0.05), Color(NoirTokens.OCRA, 0.07), 9.0)
		# Lampada a cono e tavolino
		var lx := w * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(lx - 10, h * 0.13), Vector2(lx + 10, h * 0.13), Vector2(lx + w * 0.22, h * 0.84), Vector2(lx - w * 0.22, h * 0.84)]), Color(NoirTokens.OCRA, 0.10 * lamp))
		draw_line(Vector2(lx, 0), Vector2(lx, h * 0.11), NoirTokens.NERO.lightened(0.05), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(lx - 30, h * 0.13), Vector2(lx - 10, h * 0.095), Vector2(lx + 10, h * 0.095), Vector2(lx + 30, h * 0.13)]), NoirTokens.NERO.lightened(0.06))
		draw_circle(Vector2(lx, h * 0.135), 8.0, Color(NoirTokens.BIANCO, lamp))
		draw_circle(Vector2(lx, h * 0.135), 26.0, Color(NoirTokens.OCRA, 0.10 * lamp))
		_ellipse(Vector2(lx, h * 0.84), w * 0.1, h * 0.03, NoirTokens.OCRA.darkened(0.5))
		draw_rect(Rect2(lx - 6, h * 0.84, 12, h * 0.12), NoirTokens.NERO.lightened(0.1))
		draw_rect(Rect2(lx - w * 0.05, h * 0.815, 9, 16), Color(NoirTokens.OCRA, 0.7))
		draw_rect(Rect2(lx + w * 0.035, h * 0.815, 9, 16), Color(NoirTokens.OCRA, 0.7))
		_figure(w * 0.38, h * 0.88, h * 0.0024, 0)
		_figure(w * 0.62, h * 0.88, h * 0.0024, 1)
		for sp in smoke:
			draw_circle(Vector2(sp.x * w, sp.y * h), 12.0 + 38.0 * sp.z, Color(NoirTokens.BIANCO, 0.05 * (1.0 - sp.z)))
		# Sepia, vignetta, grana e graffi da pellicola vecchia
		draw_rect(Rect2(0, 0, w, h), Color(NoirTokens.OCRA, 0.10))
		draw_rect(Rect2(0, 0, w, h), Color(NoirTokens.NERO, (1.0 - lamp) * 0.35))
		var dk := Color(NoirTokens.NERO, 0.8)
		var cl := Color(NoirTokens.NERO, 0.0)
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.22, 0), Vector2(w * 0.22, h), Vector2(0, h)]), PackedColorArray([dk, cl, cl, dk]))
		draw_polygon(PackedVector2Array([Vector2(w * 0.78, 0), Vector2(w, 0), Vector2(w, h), Vector2(w * 0.78, h)]), PackedColorArray([cl, dk, dk, cl]))
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.2), Vector2(0, h * 0.2)]), PackedColorArray([dk, dk, cl, cl]))
		draw_polygon(PackedVector2Array([Vector2(0, h * 0.8), Vector2(w, h * 0.8), Vector2(w, h), Vector2(0, h)]), PackedColorArray([cl, cl, dk, dk]))
		for i in 28:
			draw_rect(Rect2(randf() * w, randf() * h, 2, 2), Color(NoirTokens.BIANCO, 0.07))
		if randf() < 0.06:
			var sx := randf() * w
			draw_line(Vector2(sx, 0), Vector2(sx, h), Color(NoirTokens.BIANCO, 0.12), 1.0)

	# Sagoma col cappello (fedora) e bordo di luce calda; chi parla "annuisce". La seconda fuma.
	func _figure(x: float, base_y: float, s: float, id: int) -> void:
		var nod := sin(t * 8.0) * 3.0 * s if speaker == id else 0.0
		var dir := 1.0 if id == 0 else -1.0   # guarda verso il tavolino
		var dark := NoirTokens.NERO
		_ellipse(Vector2(x, base_y + 6 * s), 70 * s, 10 * s, Color(NoirTokens.NERO, 0.45))
		var pts := PackedVector2Array([
			Vector2(x - 60 * s, base_y), Vector2(x - 48 * s, base_y - 130 * s + nod),
			Vector2(x - 24 * s, base_y - 190 * s + nod), Vector2(x + 24 * s, base_y - 190 * s + nod),
			Vector2(x + 48 * s, base_y - 130 * s + nod), Vector2(x + 60 * s, base_y)])
		draw_colored_polygon(pts, dark)
		var head := Vector2(x + dir * 8 * s, base_y - 216 * s + nod)
		draw_circle(head, 24 * s, dark)
		_ellipse(head + Vector2(0, -14 * s), 46 * s, 7 * s, dark)
		draw_rect(Rect2(head.x - 22 * s, head.y - 42 * s, 44 * s, 30 * s), dark)
		var rim := Color(NoirTokens.OCRA, 0.3 * lamp)
		draw_polyline(pts, rim, 2.0)
		draw_arc(head, 24 * s, 0.0, TAU, 20, rim, 2.0)
		if id == 1:
			var mouth := head + Vector2(dir * 22 * s, 8 * s)
			draw_line(mouth, mouth + Vector2(dir * 16 * s, 3 * s), NoirTokens.BIANCO, 2.0)
			draw_circle(mouth + Vector2(dir * 17 * s, 3 * s), 2.5, Color(NoirTokens.BORDEAUX, 0.6 + 0.4 * sin(t * 5.0)))


var black: ColorRect
var typed: Label
var scene: Scene2D
var subtitle: Label
var bar_top: ColorRect
var bar_bottom: ColorRect
var bars := 0.0
var done := false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	scene = Scene2D.new()
	scene.set_anchors_preset(Control.PRESET_FULL_RECT)
	scene.visible = false
	add_child(scene)
	black = ColorRect.new()
	black.color = NoirTokens.NERO
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	# Ordine: nero (sotto), scena sopra il nero; il nero torna in cima solo per l'oscuramento
	move_child(scene, 1)
	bar_top = ColorRect.new()
	bar_bottom = ColorRect.new()
	for b in [bar_top, bar_bottom]:
		b.color = NoirTokens.NERO
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(b)
	typed = UIStyle.make_label("", 44, NoirTokens.BIANCO, &"title")
	typed.set_anchors_preset(Control.PRESET_FULL_RECT)
	typed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	typed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	typed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	typed.offset_left = 120.0
	typed.offset_right = -120.0
	add_child(typed)
	subtitle = UIStyle.make_label("", 30, NoirTokens.OCRA)
	subtitle.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.grow_vertical = Control.GROW_DIRECTION_BEGIN
	subtitle.offset_top = -150.0
	subtitle.offset_bottom = -100.0
	subtitle.z_index = 5
	add_child(subtitle)


func _process(_delta: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	var bh := vp.y * BAR_FRACTION * bars
	bar_top.position = Vector2.ZERO
	bar_top.size = Vector2(vp.x, bh)
	bar_bottom.size = Vector2(vp.x, bh)
	bar_bottom.position = Vector2(0.0, vp.y - bh)


func _unhandled_input(event: InputEvent) -> void:
	if not done and (event.is_action_pressed("ui_accept") or event.is_action_pressed("jump")):
		get_viewport().set_input_as_handled()
		_finish()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func run() -> void:
	# 1. Testo che si scrive man mano
	typed.text = tr(TEXT_KEY)
	typed.visible_characters = 0
	await _wait(1.0)
	for i in typed.text.length():
		if done:
			return
		typed.visible_characters = i + 1
		await _wait(0.4 if typed.text[i] in ".?" else 0.07)
	await _wait(1.8)
	if done:
		return
	# 2. Scena con barre cinematiche
	typed.visible = false
	scene.visible = true
	var bars_in := create_tween()
	bars_in.tween_property(self, "bars", 1.0, 0.55).set_trans(Tween.TRANS_SINE)
	await bars_in.finished
	for i in LINES.size():
		if done:
			return
		scene.speaker = i % 2
		subtitle.text = tr(LINES[i])
		await _wait(2.8)
	subtitle.text = ""
	scene.speaker = -1
	await _wait(0.6)
	if done:
		return
	# 3. Lo schermo si annerisce
	black.color.a = 0.0
	move_child(black, get_child_count() - 1)
	move_child(bar_top, get_child_count() - 1)
	move_child(bar_bottom, get_child_count() - 1)
	black.color.a = 1.0
	if done:
		return
	scene.visible = false
	await _wait(0.8)
	# 4. Compare il gioco (barre ancora presenti), 5. le barre escono
	black.color.a = 0.0
	if done:
		return
	var tw3 := create_tween()
	tw3.tween_property(self, "bars", 0.0, 1.4).set_trans(Tween.TRANS_SINE)
	await tw3.finished
	_finish()


func _finish() -> void:
	if done:
		return
	done = true
	finished.emit()
	queue_free()
