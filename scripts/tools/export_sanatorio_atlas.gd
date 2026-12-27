@tool
extends SceneTree

# Genera la PNG dell'atlas cartografico del Sanatorio dalla GEOMETRIA REALE
# della scena Imersa Demo_Free (mesh rasterizzate, come il tool della città).
#   Godot.exe --headless --path <progetto> --script res://scripts/tools/export_sanatorio_atlas.gd

const OUT_DIR := "res://assets/images/maps/"
const SAN_SCENE := "res://assets/third_party/psx-abandoned-hospital-imersa/glTF/Assembled/Scene/Demo_Free.gltf"

# Palette (Noir Jazz): bg darkest, room fills mid-dark, walls brightest.
const BG     := Color("#101511")
const ROOM   := Color("#2A322D")
const WALL   := Color("#9D958C")
const DOOR   := Color("#6F655C")
const GRID   := Color("#343137")

var W := 0
var H := 0
var ox := 0.0
var oz := 0.0
var sx := 0.0
var sz := 0.0
var data := PackedByteArray()


func _initialize() -> void:
	print("--- EXPORT ATLAS SANATORIO (Demo_Free Imersa) ---")
	var packed := load(SAN_SCENE) as PackedScene
	if packed == null:
		push_error("Demo_Free non caricabile: " + SAN_SCENE)
		quit()
		return
	var inst := packed.instantiate() as Node3D
	root.add_child(inst)
	for i in range(6):
		await process_frame
	_begin(Rect2(0.0, -12.1, 16.1, 18.4), 1280)
	var meshes := []
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null:
			meshes.append(mi)
	# Prima le superfici orizzontali (riempimento stanze), poi i muri sopra.
	for flat in [true, false]:
		for mi in meshes:
			_rasterize_mesh(mi as MeshInstance3D, flat)
	_draw_grid(2.0, GRID)   # griglia ogni 2 m = modulo del kit
	_draw_frame()
	_save("atlas_sanatorio.png")
	print("--- FINE ---")
	quit()


func _rasterize_mesh(mi: MeshInstance3D, horizontals: bool) -> void:
	var faces := mi.mesh.get_faces()
	if faces.is_empty():
		return
	var xf := mi.global_transform
	for i in range(faces.size() / 3):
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
			_fill_tri(pa, pb, pc, ROOM)
		else:
			_line(pa, pb, WALL)
			_line(pb, pc, WALL)
			_line(pc, pa, WALL)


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
		data[i] = int(BG.r * 255.0)
		data[i + 1] = int(BG.g * 255.0)
		data[i + 2] = int(BG.b * 255.0)
		data[i + 3] = 255
	print("  atlas bounds=(%.2f, %.2f) %.2fx%.2f  %dx%d" % [ox, oz, sx, sz, W, H])


func _px(x: float) -> int:
	return int(round((x - ox) / sx * float(W)))


func _py(z: float) -> int:
	return int(round((z - oz) / sz * float(H)))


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
		_put(x, 0, DOOR)
		_put(x, 1, DOOR)
		_put(x, H - 1, DOOR)
		_put(x, H - 2, DOOR)
	for y in range(H):
		_put(0, y, DOOR)
		_put(1, y, DOOR)
		_put(W - 1, y, DOOR)
		_put(W - 2, y, DOOR)


func _save(name: String) -> void:
	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, data)
	var err := img.save_png(ProjectSettings.globalize_path(OUT_DIR + name))
	print("  -> %s (%dx%d) err=%d" % [name, W, H, err])
