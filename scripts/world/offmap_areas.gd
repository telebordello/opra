class_name OffmapAreas
extends Node3D

# Aree fuori dalla mappa, raggiungibili solo dal telefono (STIGLI DEBUG).
# Stessa idea della stanza dell'apertura di Lupo (INTERIOR_ORIGIN a 1000,1000):
# si costruisce un Node3D lontano dal paese, si sposta li' il giocatore e si
# ripristina la trasformata originale al ritorno. Qui pero' le aree restano
# caricate e rivisitabili, e non fanno parte di GameMap: quindi non alterano
# i bounds usati da minimappa, nemici, lampioni e nebbia.

const DINER_ORIGIN := Vector3(400.0, 0.0, 0.0)
const GAS_ORIGIN := Vector3(400.0, 0.0, 220.0)

const PACK_DINER := "res://assets/packs/diner/"
const PACK_GAS := "res://assets/packs/gas_station/"

# MISURA D'UOMO.
# Il Player e' alto ~0,64 unita' di mondo e rappresenta una persona di 1,70 m:
# 1 unita' di mondo = ~2,65 m reali. I kit FBX sono stati modellati in metri
# (una porta e' alta 2,7, un distributore 2,76), quindi vanno moltiplicati per
# 0,376 per rendere un metro del modello un metro di gioco. Alcuni oggetti dei kit
# sono pero' modellati troppo alti (distributore 2,76 m, porte 2,7 m): per quelli
# _correct_props() applica un fattore extra e li riporta a misura d'uomo.
const HUMAN_SCALE := 0.376

const MAX_COLLIDERS := 260

var _configs := {}
var _areas := {}
var _mood_lamps: Array[Dictionary] = []
var _current := ""
var _return_transform := Transform3D.IDENTITY
var _return_camera_rotation := Vector3.ZERO


func _ready() -> void:
	add_to_group("offmap_areas")
	GameSettings.color_mood_changed.connect(_apply_mood)
	_configs = {
		"diner": {
			"origin": DINER_ORIGIN,
			"models": [PACK_DINER + "Models/DINER.fbx", PACK_DINER + "Models/Objects.fbx"],
			"spawn": Vector3(0.0, 0.25, 0.0),
			"lights": [Color(1.0, 0.66, 0.35), Color(1.0, 0.84, 0.58)],
		},
		"gas_station": {
			"origin": GAS_ORIGIN,
			"models": [PACK_GAS + "Models/Gas_station.fbx", PACK_GAS + "Models/Gas_station_Props.fbx"],
			"spawn": Vector3(0.0, 0.25, 0.0),
			"lights": [Color(0.72, 0.86, 1.0), Color(1.0, 0.72, 0.32)],
		},
	}


# Chiamata dal telefono tramite Player. "town" riporta al punto di partenza.
func travel_to(key: String) -> bool:
	if not _configs.has(key):
		return false
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return false

	if not _areas.has(key):
		_build_area(key)
	if not _areas.has(key):
		return false

	if _current.is_empty():
		_return_transform = player.global_transform
		_return_camera_rotation = player.camera.rotation
	_current = key
	var data: Dictionary = _areas[key]
	_place_player(player, data.get("spawn", Vector3.ZERO) as Vector3)
	return true


func return_to_town() -> bool:
	if _current.is_empty():
		return false
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return false
	player.velocity = Vector3.ZERO
	player.global_transform = _return_transform
	player.look_accum = Vector2.ZERO
	player.camera.rotation = _return_camera_rotation
	player.third_person = false
	_current = ""
	return true


func current_area() -> String:
	return _current


# Chiamato quando il giocatore torna sulla mappa principale con un teletrasporto
# a coordinate fisse: senza azzerare _current, un successivo "TORNA IN CITTA'"
# riporterebbe al vecchio punto di ritorno dell'area fuori mappa.
func clear_current() -> void:
	_current = ""


# Una posizione salvata puo' trovarsi in un'area fuori mappa. In quel caso
# l'area va costruita SUBITO al caricamento: il teletrasporto dal telefono e'
# lazy, quindi senza questo passo il giocatore ricadrebbe nel vuoto a X~400.
func area_for_position(pos: Vector3) -> String:
	for key: String in _configs.keys():
		var origin: Vector3 = (_configs[key] as Dictionary)["origin"]
		var d := pos - origin
		if absf(d.x) < 70.0 and absf(d.z) < 70.0:
			return key
	return ""


func restore_player_at(pos: Vector3) -> bool:
	var key := area_for_position(pos)
	if key.is_empty():
		return false
	if not _areas.has(key):
		_build_area(key)
	if not _areas.has(key):
		return false
	# Il ritorno in citta' deve riportare allo spawn, non alla posizione salvata
	# dentro l'area (altrimenti "TORNA IN CITTA'" non funzionerebbe piu').
	_return_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05, 38.0))
	_return_camera_rotation = Vector3.ZERO
	_current = key
	var player := get_tree().get_first_node_in_group("player") as Player
	if player != null:
		player.global_position = pos
		player.velocity = Vector3.ZERO
	return true


# --- costruzione area -------------------------------------------------------

func _build_area(key: String) -> void:
	var cfg: Dictionary = _configs[key]
	var origin: Vector3 = cfg["origin"]
	var area := Node3D.new()
	area.name = "OffmapArea_" + key
	area.position = origin
	add_child(area)

	# 1) Carica TUTTI i modelli con la STESSA scala. Prima venivano adattati
	#    uno per uno a "footprint": DINER.fbx (span 122) e Objects.fbx (span 21)
	#    finivano con scale 0,29 e 1,65, quindi lo stesso distributore era
	#    alto 0,84 in un file e 4,5 nell'altro. Ora la scala e' unica e i due
	#    FBX, che hanno lo stesso sistema di coordinate, restano allineati.
	var models: Array[Node3D] = []
	for path in cfg["models"]:
		var model := _load_model(area, str(path))
		if model != null:
			models.append(model)
	if models.is_empty():
		return

	# 2) Unico spostamento per tutti: centra il complesso e appoggia il piano
	#    visivo a y=0, preservando le posizioni relative degli oggetti.
	var combined := {"aabb": AABB(), "has": false}
	for model in models:
		_accumulate_bounds(model, Transform3D.IDENTITY, combined)
	if not bool(combined["has"]):
		return
	var bounds: AABB = combined["aabb"]
	var center := bounds.get_center()
	var offset := Vector3(-center.x, -bounds.position.y, -center.z)
	for model in models:
		model.position += offset

	# 2b) Allinea la SUPERFICIE camminabile a y=0, non il semplice fondo dell'AABB:
	#     i modelli hanno fondazioni e fondali che scendono piu' basso del pavimento,
	#     quindi senza questo passo il "Tiles" visivo restava ~8 unita' sopra il
	#     collider e il giocatore sembrava spawnare sotto la mappa.
	# Attenzione: _walkable_info(area) includerebbe la transform dell'area (400,0,0)
	# e lo spawn finirebbe a X=798, fuori dal pavimento. Calcolarlo sui modelli.
	var floor_info := {}
	for model in models:
		var info := _walkable_info(model)
		if not info.is_empty():
			floor_info = info
			break
	if not floor_info.is_empty():
		var floor_y := float(floor_info["floor_y"])
		for model in models:
			model.position.y -= floor_y

	# 3) Pavimento e muri invisibili, dimensionati sul modello reale.
	var span := maxf(bounds.size.x, bounds.size.z)
	var half := span * 0.5 + 4.0
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.position.y = -0.5
	area.add_child(ground)
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(half * 2.0, 1.0, half * 2.0)
	ground_shape.shape = ground_box
	ground.add_child(ground_shape)
	_add_wall(area, Vector3(0.0, 2.0, -half), Vector3(half * 2.0, 4.0, 0.5))
	_add_wall(area, Vector3(0.0, 2.0, half), Vector3(half * 2.0, 4.0, 0.5))
	_add_wall(area, Vector3(-half, 2.0, 0.0), Vector3(0.5, 4.0, half * 2.0))
	_add_wall(area, Vector3(half, 2.0, 0.0), Vector3(0.5, 4.0, half * 2.0))

	# 4) Collisioni vere sugli oggetti, porte apribili e spawn.
	_add_meshes_collision(area)
	_add_doors(area)
	var walkable := floor_info
	var spawn_local: Vector3 = cfg["spawn"]
	if not walkable.is_empty():
		spawn_local = _find_clear_spawn(area, Vector3(float(walkable["center_x"]), 0.3, float(walkable["center_z"])))

	var colors: Array = cfg["lights"]
	for i in range(colors.size()):
		var lamp := OmniLight3D.new()
		lamp.name = "AreaLight%d" % i
		lamp.position = Vector3((-0.25 if i == 0 else 0.25) * span, 5.5, 0.0)
		lamp.light_color = _mood_color(key, i)
		lamp.light_energy = 3.0
		lamp.omni_range = maxf(34.0, span * 0.9)
		area.add_child(lamp)
		_mood_lamps.append({"light": lamp, "role": key, "index": i})

	_areas[key] = {"root": area, "spawn": origin + spawn_local}


func _mood_color(role: String, index: int) -> Color:
	return ColorMood.diner_light(index) if role == "diner" else ColorMood.gas_light(index)


func _apply_mood() -> void:
	for entry in _mood_lamps:
		var lamp := entry["light"] as OmniLight3D
		if is_instance_valid(lamp):
			lamp.light_color = _mood_color(entry["role"], int(entry["index"]))


# Prova lo spawn scelto e, se cade sopra un oggetto, cerca un punto libero
# vicino: il giocatore deve partire in piedi sul pavimento, non su un tavolo.
func _find_clear_spawn(area: Node3D, wanted: Vector3) -> Vector3:
	var space := area.get_world_3d().direct_space_state
	var offsets: Array[Vector2] = [Vector2.ZERO,
		Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2),
		Vector2(2, 2), Vector2(-2, 2), Vector2(2, -2), Vector2(-2, -2),
		Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5),
		Vector2(9, 0), Vector2(-9, 0), Vector2(0, 9), Vector2(0, -9)]
	for off in offsets:
		var xz := Vector2(wanted.x, wanted.z) + off
		var from := area.global_position + Vector3(xz.x, 4.0, xz.y)
		var to := area.global_position + Vector3(xz.x, -1.0, xz.y)
		var query := PhysicsRayQueryParameters3D.create(from, to)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var collider := hit.get("collider") as Node
		var y := float(hit.get("position", Vector3.ZERO).y) - area.global_position.y
		if (collider != null and collider.name == "Ground") or y < 0.12:
			# Controllo anche davanti: non deve partire con un oggetto incollato al naso.
			var fq := PhysicsRayQueryParameters3D.create(
				area.global_position + Vector3(xz.x, 0.5, xz.y),
				area.global_position + Vector3(xz.x, 0.5, xz.y - 2.5))
			if space.intersect_ray(fq).is_empty():
				return Vector3(xz.x, 0.3, xz.y)
	# Ultima spiaggia: centro dell'area, dove di solito c'e' la strada.
	return Vector3(0.0, 0.3, 0.0)


func _add_wall(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Boundary"
	body.position = at
	parent.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)


func _load_model(area: Node3D, path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		push_warning("OffmapAreas: modello mancante " + path)
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("OffmapAreas: impossibile caricare " + path)
		return null
	var model := packed.instantiate() as Node3D
	if model == null:
		return null
	model.name = "Model_" + path.get_file().get_basename()
	model.scale = Vector3.ONE * HUMAN_SCALE
	area.add_child(model)

	# I kit contengono mesh "Collision"/proxy che non sono geometria visiva:
	# prima restavano a schermo (parse) e non generavano fisica. Ora si nascondono
	# e al loro posto mettiamo collisioni a scatola calcolate sulle mesh reali.
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null:
			continue
		var lower := String(mi.name).to_lower()
		if lower.contains("collision") or lower.contains("proxy"):
			mi.visible = false
		# Il kit ha tre copie sovrapposte dell'asfalto: ne teniamo una sola per
		# evitare lo z-fighting che faceva "lampeggiare" il pavimento del diner.
		if lower.begins_with("asphalt_") or lower == "grass":
			mi.visible = false
	_correct_props(model)
	_tune_materials(model)
	return model


# Il distributore e le porte dei kit sono modellati piu' alti di un oggetto reale:
# li riportiamo a ~1,9 m (distributore) e ~2,1 m (porte) senza staccarli da terra.
func _correct_props(model: Node3D) -> void:
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var lower := String(mi.name).to_lower()
		var factor := 1.0
		if lower.contains("vending_machine"):
			factor = 0.68
		elif lower.contains("soft_drink_dispenser"):
			factor = 0.72
		elif lower.contains("fuel_pump") or lower == "dispenser":
			factor = 0.75
		elif lower == "door" or lower.begins_with("door_") or lower.contains("cubicles_door"):
			factor = 0.80
		if is_equal_approx(factor, 1.0):
			continue
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		var bottom := box.position.y
		var bottom_center := Vector3(box.get_center().x, bottom, box.get_center().z)
		var pivot := Node3D.new()
		pivot.name = "ScaleFix_" + mi.name
		mi.get_parent().add_child(pivot)
		pivot.global_position = bottom_center
		var world_transform := mi.global_transform
		mi.reparent(pivot)
		mi.global_transform = world_transform
		pivot.scale = Vector3.ONE * factor


# Collisioni a scatola: Jolt non riesce a costruire trimesh dai FBX di questi
# kit (triangoli degenerati), ma le scatole AABB funzionano sempre.
func _add_meshes_collision(area: Node3D) -> void:
	var inv := area.global_transform.affine_inverse()
	var candidates: Array[Dictionary] = []
	for node in area.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		var lower := String(mi.name).to_lower()
		if _is_decorative(lower) or _is_openable(lower):
			continue
		var box: AABB = inv * (mi.global_transform * mi.mesh.get_aabb())
		var size := box.size
		var foot := size.x * size.z
		if size.x < 0.08 or size.z < 0.08 or size.y < 0.08:
			continue
		# Fondamentale: i FBX contengono gusci d'edificio, tettoie e lastre di
		# asfalto. Una scatola AABB di quei mesh trasforma intere stanze in un
		# blocco invisibile (si vedeva come un rettangolo di # nella pianta).
		# Teniamo solo oggetti a misura d'uomo; il resto e' decorazione.
		if foot > 30.0 or size.y > 4.0:
			continue
		if size.y < 0.22 and foot > 3.0:
			continue   # pavimento: ci pensa il Ground
		candidates.append({"box": box, "score": foot * maxf(size.y, 0.2)})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"]))
	var count := mini(MAX_COLLIDERS, candidates.size())
	for i in range(count):
		var box: AABB = candidates[i]["box"]
		var body := StaticBody3D.new()
		body.name = "PropCollision"
		body.position = box.get_center()
		area.add_child(body)
		var shape := CollisionShape3D.new()
		var shape_box := BoxShape3D.new()
		shape_box.size = box.size * 0.96
		shape.shape = shape_box
		body.add_child(shape)


func _is_decorative(name: String) -> bool:
	for word in ["bush", "tree", "background", "grass", "sky", "fence", "light", "sign", "collision", "proxy"]:
		if name.contains(word):
			return true
	return false


# Queste mesh diventano porte/interactions e non devono avere una collisione fissa.
func _is_openable(name: String) -> bool:
	return name == "door" or name.begins_with("door_") or name.contains("cubicles_door") \
		or name.contains("refrigerator_door") or name.contains("oven_door") \
		or name.contains("vending_machine") or name.contains("locker")


func _add_doors(area: Node3D) -> void:
	for node in area.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if not _is_openable(String(mi.name).to_lower()):
			continue
		var inv := area.global_transform.affine_inverse()
		var box: AABB = inv * (mi.global_transform * mi.mesh.get_aabb())
		if box.size.y < 0.35 or box.size.y > 2.2 or box.size.x < 0.15:
			continue
		var door := Door.new()
		door.name = "Openable_" + mi.name
		area.add_child(door)
		door.setup(mi, box)


# Trova il piano camminabile: il gruppo piu' numeroso di mesh larghe e basse,
# escludendo alberi e fondali che gonfiano l'AABB.
func _walkable_info(root: Node3D) -> Dictionary:
	var candidates: Array = []
	var blockers: Array = []
	_collect_walkable(root, Transform3D.IDENTITY, candidates, blockers)
	if candidates.is_empty():
		return {}
	var best: Array = []
	for c: Dictionary in candidates:
		var y := float(c["y"])
		var group: Array = []
		for other: Dictionary in candidates:
			if absf(float(other["y"]) - y) <= 0.6:
				group.append(other)
		if group.size() > best.size():
			best = group
	var floor_y := 0.0
	var total := 0.0
	for c: Dictionary in best:
		var weight := float(c["area"])
		floor_y += float(c["y"]) * weight
		total += weight
	if total <= 0.0:
		return {}
	var chosen: Dictionary = best[0]
	var best_clearance := -1.0
	for c: Dictionary in best:
		var clearance := _clearance(float(c["x"]), float(c["z"]), blockers)
		if clearance > best_clearance:
			best_clearance = clearance
			chosen = c
	return {"floor_y": floor_y / total, "center_x": chosen["x"], "center_z": chosen["z"]}


func _clearance(x: float, z: float, blockers: Array) -> float:
	var nearest := 1e9
	for box: AABB in blockers:
		var center := box.get_center()
		var dx := maxf(absf(x - center.x) - box.size.x * 0.5, 0.0)
		var dz := maxf(absf(z - center.z) - box.size.z * 0.5, 0.0)
		nearest = minf(nearest, sqrt(dx * dx + dz * dz))
	return nearest if nearest < 1e8 else 100.0


func _collect_walkable(node: Node3D, parent_xform: Transform3D, out: Array, blockers: Array) -> void:
	var here := parent_xform * node.transform
	var mesh_instance := node as MeshInstance3D
	if mesh_instance != null and mesh_instance.mesh != null:
		var lower := String(mesh_instance.name).to_lower()
		if not _is_decorative(lower) and not _is_openable(lower) and mesh_instance.visible:
			var box := here * mesh_instance.mesh.get_aabb()
			var footprint_area := box.size.x * box.size.z
			if footprint_area >= 0.6 and box.size.y <= 3.0:
				out.append({"y": box.position.y, "x": box.get_center().x, "z": box.get_center().z, "area": footprint_area})
			elif box.size.y > 0.6 and footprint_area >= 0.3:
				blockers.append(box)
	for child in node.get_children():
		if child is Node3D:
			_collect_walkable(child as Node3D, here, out, blockers)


func _accumulate_bounds(node: Node3D, parent_xform: Transform3D, state: Dictionary) -> void:
	var here := parent_xform * node.transform
	var mesh_instance := node as MeshInstance3D
	if mesh_instance != null and mesh_instance.mesh != null:
		var lower := String(mesh_instance.name).to_lower()
		# Le collision proxy e i fondali non devono gonfiare l'AABB usata per centrare.
		if not lower.contains("collision") and not lower.contains("background") and not lower.contains("sky"):
			var box := here * mesh_instance.mesh.get_aabb()
			if bool(state["has"]):
				state["aabb"] = (state["aabb"] as AABB).merge(box)
			else:
				state["aabb"] = box
				state["has"] = true
	for child in node.get_children():
		if child is Node3D:
			_accumulate_bounds(child as Node3D, here, state)


# Stile coerente con il resto del gioco: texture nearest, superfici opache.
func _tune_materials(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var source := mesh_instance.get_active_material(surface) as BaseMaterial3D
			if source == null:
				continue
			var material := source.duplicate() as BaseMaterial3D
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			material.roughness = 1.0
			if material is StandardMaterial3D:
				(material as StandardMaterial3D).metallic = 0.0
			mesh_instance.set_surface_override_material(surface, material)


func _place_player(player: Player, at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at
	player.rotation = Vector3.ZERO
	player.look_accum = Vector2.ZERO
	player.camera.rotation = Vector3.ZERO
	player.camera.fov = player.base_fov
	player.third_person = false
