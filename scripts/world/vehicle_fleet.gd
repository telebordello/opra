extends Node3D

# Parco veicoli della citta': ogni mezzo e' un nodo con scripts/world/drivable_vehicle.gd.
# Per aggiungere un'auto basta una voce in VEHICLES: modello, lunghezza reale e qualche
# punto candidato. La prima posizione libera (senza muri addosso) viene usata.
# I punti vengono anche pubblicati al CityClutter, che evita di metterci sopra sporcizia.

const VEHICLE_SCRIPT := preload("res://scripts/world/drivable_vehicle.gd")
const SUV_MODEL := "res://assets/packs/suv/suv.glb"

# target_length e' la lunghezza nel mondo: il protagonista e' alto ~0,64 m,
# quindi un'auto di 1,9 m resta grande e credibile senza sembrare un giocattolo.
const VEHICLES := [
	{
		"name": "SUV",
		"model": SUV_MODEL,
		"length": 1.9,
		"yaw": 0.0,
		"candidates": [
			Vector3(-7.5, 0.0, 30.0),
			Vector3(-7.0, 0.0, 24.0),
			Vector3(9.0, 0.0, 21.0),
			Vector3(-9.0, 0.0, 36.0)
		]
	},
	{
		"name": "SUV NERO",
		"model": SUV_MODEL,
		"length": 1.9,
		"yaw": PI * 0.5,
		"candidates": [
			Vector3(11.0, 0.0, 26.0),
			Vector3(12.0, 0.0, 33.0),
			Vector3(-12.0, 0.0, 28.0),
			Vector3(7.5, 0.0, 40.0)
		]
	}
]

var vehicles: Array[Node3D] = []


func _ready() -> void:
	# Il CityClutter legge questo elenco per tenere libere le piazzole delle auto.
	var parent := get_parent()
	if parent != null:
		var spots: Array[Vector3] = []
		for entry: Dictionary in VEHICLES:
			for candidate: Vector3 in entry["candidates"]:
				spots.append(candidate)
		parent.set_meta("vehicle_spots", spots)
	# La collisione trimesh della mappa viene creata nel _ready dei suoi nodi:
	# aspettiamo un paio di frame fisici prima di cercare il terreno.
	await get_tree().physics_frame
	await get_tree().physics_frame
	for entry: Dictionary in VEHICLES:
		_spawn_vehicle(entry)


func _spawn_vehicle(entry: Dictionary) -> void:
	var spot := _find_free_spot(entry["candidates"], float(entry["yaw"]))
	if spot.is_empty():
		push_warning("VehicleFleet: nessuna piazzola libera per %s." % str(entry["name"]))
		return
	var vehicle := VEHICLE_SCRIPT.new() as Node3D
	if vehicle == null:
		return
	vehicle.name = str(entry["name"]).to_pascal_case()
	vehicle.set("display_name", str(entry["name"]))
	vehicle.set("model_path", str(entry["model"]))
	vehicle.set("target_length", float(entry["length"]))
	vehicle.set("model_yaw", PI)
	vehicle.set("spawn_position", spot["position"])
	vehicle.set("spawn_yaw", spot["yaw"])
	add_child(vehicle)
	vehicles.append(vehicle)


# Cerca un punto con terreno piano e spazio a sufficienza per la scatola dell'auto.
func _find_free_spot(candidates: Array, preferred_yaw: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	if space == null:
		return {}
	for candidate: Vector3 in candidates:
		var from := Vector3(candidate.x, 45.0, candidate.z)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 90.0, 1))
		if hit.is_empty():
			continue
		if (hit["normal"] as Vector3).y < 0.85:
			continue
		var ground: Vector3 = hit["position"]
		for yaw in [preferred_yaw, preferred_yaw + PI * 0.5, preferred_yaw + PI]:
			if _is_clear(space, ground, float(yaw)):
				return {"position": ground, "yaw": float(yaw)}
	return {}


func _is_clear(space: PhysicsDirectSpaceState3D, ground: Vector3, yaw: float) -> bool:
	var shape := BoxShape3D.new()
	# La camera in prima persona sta sul parabrezza, ~1 m davanti al centro
	# dell'auto: il vecchio box (2 m) diceva "libero" mentre l'occhio finiva
	# dentro il muro. Controlla un volume piu' grande e spostato avanti.
	shape.size = Vector3(1.4, 1.4, 2.9)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	var forward := -Basis(Vector3.UP, yaw).z
	var center := ground + Vector3.UP * 0.75 + forward * 0.35
	params.transform = Transform3D(Basis(Vector3.UP, yaw), center)
	params.collision_mask = 1
	return space.intersect_shape(params, 1).is_empty()
