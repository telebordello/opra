extends SceneTree

# Genera le PNG degli atlas cartografici dalla GEOMETRIA REELE dei modelli.
#   Godot.exe --headless --path <progetto> --script res://scripts/tools/export_map_atlases.gd
# Nessun rendering: si leggono i triangoli dei mesh e si rasterizzano in un'Image.
# Le trasformate si accumulano a mano (qui i nodi non sono ancora "inside tree").

const OUT_DIR := "res://assets/images/maps/"

# Stessi colori dell'interfaccia: solo le tre tinte base e loro sfumature.
const INK   := Color("#10150F")
const INK2  := Color("#1B2015")   # pavimenti/strade: piu' leggibili dell'inchiostro pieno
const GRID  := Color("#28301B")
const BONE  := Color("#F2EBD0")
const STONE := Color("#B8B09A")
const OCHRE := Color("#D4B84A")
const WINE  := Color("#B03A3A")
const VERDE := Color("#2E9E4F")

var W := 0
var H := 0
var ox := 0.0
var oz := 0.0
var sx := 1.0
var sz := 1.0
var data := PackedByteArray()


func _initialize() -> void:
	print("--- EXPORT ATLAS MAPPE ---")
	var only := OS.get_cmdline_user_args()   # es.: -- gas_station
	if only.is_empty() or only.has("town"):
		_export_town()
	if only.is_empty() or only.has("diner"):
		_export_area("diner", 768)
	if only.is_empty() or only.has("gas_station"):
		_export_area("gas_station", 768)
	print("--- FINE ---")
	quit()


# --- paese -----------------------------------------------------------------
func _export_town() -> void:
	var packed := load("res://scenes/world/mappa.tscn") as PackedScene
	if packed == null:
		push_error("mappa.tscn non trovata")
		return
	var map := packed.instantiate() as Node3D
	var meshes: Array = []
	_collect_meshes(map, Transform3D.IDENTITY, meshes)
	# Stesso calcolo di GameMap.get_bounds(): AABB dei mesh + margine 4 m.
	var box := AABB()
	var found := false
	for e in meshes:
		var mi: MeshInstance3D = e["mi"]
		var b: AABB = (e["xf"] as Transform3D) * mi.get_aabb()
		if found:
			box = box.merge(b)
		else:
			box = b
			found = true
	if not found:
		return
	var bounds := Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)).grow(4.0)
	_begin(bounds, 1280)
	_draw_grid(10.0, GRID)
	_rasterize(meshes, true)
	for m in [Vector2(0,38), Vector2(4,34), Vector2(9,34.5), Vector2(3.5,33), Vector2(0,26), Vector2(0,10)]:
		_fill_circle(_px(m.x), _py(m.y), 7, OCHRE)
	_draw_frame()
	_save("atlas_town.png")


# --- aree fuori mappa ------------------------------------------------------
func _export_area(key: String, size: int) -> void:
	var script := load("res://scripts/world/offmap_areas.gd") as GDScript
	if script == null:
		push_error("offmap_areas.gd non trovato")
		return
	var areas := Node3D.new()
	areas.set_script(script)
	root.add_child(areas)
	# In questa fase _ready() non e' ancora girato: inizializziamo _configs a mano.
	areas.call("_ready")
	areas.call("_build_area", key)
	var area := areas.get_node_or_null("OffmapArea_" + key) as Node3D
	if area == null:
		push_error("area " + key + " non costruita")
		return
	var meshes: Array = []
	# L'area e' figlia di OffmapAreas: la sua transform locale include gia' l'origine.
	var parent_of_area: Transform3D = areas.transform
	_collect_meshes(area, parent_of_area, meshes, true)
	# Stesso calcolo di OffmapAreas._build_area: AABB reale -> area quadrata + 4 m.
	var box := AABB()
	var found := false
	for e in meshes:
		var b: AABB = (e["xf"] as Transform3D) * (e["mi"] as MeshInstance3D).get_aabb()
		if found:
			box = box.merge(b)
		else:
			box = b
			found = true
	var span := maxf(box.size.x, box.size.z)
	var half := span * 0.5 + 4.0
	var c := box.get_center()
	var bounds := Rect2(Vector2(c.x - half, c.z - half), Vector2(half * 2.0, half * 2.0))
	print("  %s BOUNDS (%.4f, %.4f) %.4f x %.4f" % [key, bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y])
	_begin(bounds, size)
	_draw_grid(5.0, GRID)
	_rasterize(meshes, false)
	_draw_frame()
	_save("atlas_" + key + ".png")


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
	print("  %s bounds=(%.2f, %.2f) %.2fx%.2f  %dx%d" % ["atlas", ox, oz, sx, sz, W, H])


func _rasterize(meshes: Array, town: bool) -> void:
	for pass_flat in [true, false]:
		for e in meshes:
			_rasterize_mesh(e["mi"] as MeshInstance3D, e["xf"] as Transform3D, pass_flat, town)


func _rasterize_mesh(mi: MeshInstance3D, xf: Transform3D, horizontals: bool, town: bool) -> void:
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
			var col := BONE if absf(n.y) < 0.45 else STONE
			if town:
				col = Color(STONE, 0.8)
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
	minx = maxi(0, minx); maxx = mini(W - 1, maxx)
	miny = maxi(0, miny); maxy = mini(H - 1, maxy)
	for y in range(miny, maxy + 1):
		for x in range(minx, maxx + 1):
			var p := Vector2(x, y)
			if _edge(b, c, p) / area >= 0.0 and _edge(c, a, p) / area >= 0.0 and _edge(a, b, p) / area >= 0.0:
				_put(x, y, col)

func _fill_circle(cx: int, cy: int, r: int, col: Color) -> void:
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			if Vector2(x - cx, y - cy).length() <= float(r):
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
		_put(x, 0, OCHRE); _put(x, 1, OCHRE)
		_put(x, H - 1, OCHRE); _put(x, H - 2, OCHRE)
	for y in range(H):
		_put(0, y, OCHRE); _put(1, y, OCHRE)
		_put(W - 1, y, OCHRE); _put(W - 2, y, OCHRE)

func _save(name: String) -> void:
	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, data)
	var err := img.save_png(ProjectSettings.globalize_path(OUT_DIR + name))
	print("  -> %s (%dx%d) err=%d" % [name, W, H, err])
