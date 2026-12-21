@tool
extends SceneTree

# Genera la PNG dell'atlas cartografico della citta' dalla GEOMETRIA REALE del modello.
#   Godot.exe --headless --path <progetto> --script res://scripts/tools/export_map_atlases.gd
# Nessun rendering: si leggono i triangoli dei mesh e si rasterizzano in un'Image.
# Le trasformate si accumulano a mano (qui i nodi non sono ancora "inside tree").

const OUT_DIR := "res://assets/images/maps/"
const CITY_SCENE := "res://assets/models/mappa/city.glb"

# Palette NOIR JAZZ (stessi colori dell'interfaccia, ui_palette.gd).
const INK   := Color("#17131F")   # nero violetto: sfondo
const INK2  := Color("#27262A")   # carbone: strade, tetti e prato
const GRID  := Color("#343137")   # superficie alzata: griglia secondaria
const BONE  := Color("#D5CEC3")   # avorio (testo)
const STONE := Color("#514A50")   # bordo cenere: profili degli edifici
const OCHRE := Color("#D49A4A")   # ambra spenta: cornice
const WINE  := Color("#B75A5D")   # ossido rosso: pericolo
const VERDE := Color("#78A69F")   # teal sbiadito

var W := 0
var H := 0
var ox := 0.0
var oz := 0.0
var sx := 1.0
var sz := 1.0
var data := PackedByteArray()


func _initialize() -> void:
	print("--- EXPORT ATLAS MAPPA ---")
	_export_town()
	print("--- FINE ---")
	quit()


func _export_town() -> void:
	var packed := load(CITY_SCENE) as PackedScene
	if packed == null:
		push_error("city.glb non trovato")
		return
	var city := packed.instantiate() as Node3D
	if city == null:
		push_error("city.glb non istanziabile")
		return
	city.scale = Vector3.ONE * GameMap.CITY_SCALE
	var meshes: Array = []
	_collect_meshes(city, Transform3D.IDENTITY, meshes, true)
	# Stessi bounds di mappa.tscn (GameMap.bounds_override).
	var bounds := Rect2(-76.0, -67.0, 152.0, 134.0)
	_begin(bounds, 1280)
	_draw_grid(8.0, GRID)
	_rasterize(meshes)
	_draw_frame()
	_save("atlas_town.png")


# --- raccolta mesh ---------------------------------------------------------
func _collect_meshes(node: Node3D, parent: Transform3D, out: Array, filter_decor: bool = false) -> void:
	var here: Transform3D = parent * node.transform
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		var n := String(mi.name).to_lower()
		var decorative := n.contains("tree") or n.contains("bush") or n.contains("grass") \
			or n.contains("plant") or n.contains("background") or n.contains("fence") \
			or n.contains("sky") or n.contains("leaf") or n.contains("flower")
		if not (filter_decor and decorative):
			out.append({"mi": mi, "xf": here})
	for child in node.get_children():
		if child is Node3D:
			_collect_meshes(child as Node3D, here, out, filter_decor)


# --- rasterizzazione -------------------------------------------------------
func _begin(b: Rect2, width: int) -> void:
	ox = b.position.x
	oz = b.position.y
	sx = b.size.x
	sz = b.size.y
	W = maxi(64, width)
	H = maxi(64, int(round(float(W) * sz / maxf(sx, 0.001))))
	data = PackedByteArray()
	data.resize(W * H * 4)
	for i in range(0, data.size(), 4):
		data[i] = int(INK.r * 255.0)
		data[i + 1] = int(INK.g * 255.0)
		data[i + 2] = int(INK.b * 255.0)
		data[i + 3] = 255
	print("  atlas bounds=(%.2f, %.2f) %.2fx%.2f  %dx%d" % [ox, oz, sx, sz, W, H])


func _rasterize(meshes: Array) -> void:
	for pass_flat in [true, false]:
		for e in meshes:
			_rasterize_mesh(e["mi"] as MeshInstance3D, e["xf"] as Transform3D, pass_flat)


func _rasterize_mesh(mi: MeshInstance3D, xf: Transform3D, horizontals: bool) -> void:
	var faces := mi.mesh.get_faces()
	if faces.is_empty():
		return
	var count := faces.size() / 3
	for i in range(count):
		var a: Vector3 = xf * faces[i * 3]
		var b: Vector3 = xf * faces[i * 3 + 1]
		var c: Vector3 = xf * faces[i * 3 + 2]
		var n := (b - a).cross(c - a)
		if n.length_squared() < 0.000001:
			continue
		n = n.normalized()
		var flat := absf(n.y) > 0.82
		if flat != horizontals:
			continue
		var pa := Vector2i(_px(a.x), _py(a.z))
		var pb := Vector2i(_px(b.x), _py(b.z))
		var pc := Vector2i(_px(c.x), _py(c.z))
		if flat:
			_fill_tri(pa, pb, pc, INK2)
		else:
			var col := Color(STONE, 0.85)
			_line(pa, pb, col)
			_line(pb, pc, col)
			_line(pc, pa, col)


# --- primitive -------------------------------------------------------------
func _px(x: float) -> int:
	return int(round((x - ox) / sx * float(W)))


func _py(z: float) -> int:
	return int(round((z - oz) / sz * float(H)))


# Il nome _set e' riservato da Object: usa _put.
func _put(x: int, y: int, c: Color) -> void:
	if x < 0 or x >= W or y < 0 or y >= H:
		return
	var i := (y * W + x) * 4
	data[i] = int(c.r * 255.0)
	data[i + 1] = int(c.g * 255.0)
	data[i + 2] = int(c.b * 255.0)
	data[i + 3] = 255


func _line(a: Vector2i, b: Vector2i, c: Color) -> void:
	var x0 := a.x
	var y0 := a.y
	var x1 := b.x
	var y1 := b.y
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var s0 := 1 if x0 < x1 else -1
	var s1 := 1 if y0 < y1 else -1
	var err := dx + dy
	var guard := 0
	while guard < 4096:
		guard += 1
		_put(x0, y0, c)
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += s0
		if e2 <= dx:
			err += dx
			y0 += s1


func _edge(a: Vector2i, b: Vector2i, p: Vector2) -> float:
	return float(b.x - a.x) * (p.y - float(a.y)) - float(b.y - a.y) * (p.x - float(a.x))


func _fill_tri(a: Vector2i, b: Vector2i, c: Vector2i, col: Color) -> void:
	var area := _edge(a, b, Vector2(c))
	if absf(area) < 0.5:
		return
	var minx := mini(mini(a.x, b.x), c.x)
	var maxx := maxi(maxi(a.x, b.x), c.x)
	var miny := mini(mini(a.y, b.y), c.y)
	var maxy := maxi(maxi(a.y, b.y), c.y)
	minx = maxi(0, minx)
	maxx = mini(W - 1, maxx)
	miny = maxi(0, miny)
	maxy = mini(H - 1, maxy)
	for y in range(miny, maxy + 1):
		for x in range(minx, maxx + 1):
			var p := Vector2(x, y)
			if _edge(b, c, p) / area >= 0.0 and _edge(c, a, p) / area >= 0.0 and _edge(a, b, p) / area >= 0.0:
				_put(x, y, col)


func _draw_grid(step: float, col: Color) -> void:
	var x := ceilf(ox / step) * step
	while x <= ox + sx:
		var px := _px(x)
		for y in range(H):
			_put(px, y, col)
		x += step
	var z := ceilf(oz / step) * step
	while z <= oz + sz:
		var py := _py(z)
		for x2 in range(W):
			_put(x2, py, col)
		z += step


func _draw_frame() -> void:
	for x in range(W):
		_put(x, 0, OCHRE)
		_put(x, 1, OCHRE)
		_put(x, H - 1, OCHRE)
		_put(x, H - 2, OCHRE)
	for y in range(H):
		_put(0, y, OCHRE)
		_put(1, y, OCHRE)
		_put(W - 1, y, OCHRE)
		_put(W - 2, y, OCHRE)


func _save(name: String) -> void:
	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, data)
	var err := img.save_png(ProjectSettings.globalize_path(OUT_DIR + name))
	print("  -> %s (%dx%d) err=%d" % [name, W, H, err])
