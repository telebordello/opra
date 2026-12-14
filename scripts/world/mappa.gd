class_name GameMap
extends Node3D

# Mappa di gioco. Per usare una NUOVA mappa basta una scena con questo script alla radice:
# minimappa e mappa a schermo intero si adattano da sole alle dimensioni (calcolate dai modelli 3D).
# Facoltativo: aggiungi nodi MapMarker per i luoghi d'interesse.

# Crea la collisione (trimesh) per ogni parte della mappa all'avvio.
@export var generate_collision: bool = true
# Nome mostrato sulla mappa (chiave di traduzione o testo)
@export var map_name: String = "MAP_TITLE"
# Area della mappa sul piano XZ in metri (posizione + dimensione). Vuota = calcolata dai mesh.
@export var bounds_override: Rect2 = Rect2()
# Margine aggiunto attorno ai modelli quando l'area e' calcolata in automatico
@export var bounds_margin: float = 4.0


func _ready() -> void:
	add_to_group("game_map")
	if not generate_collision:
		return
	for child in get_children():
		var mesh_instance := child as MeshInstance3D
		if mesh_instance != null:
			mesh_instance.create_trimesh_collision()


# Area coperta dalla mappa (piano XZ, coordinate di mondo)
func get_bounds() -> Rect2:
	if bounds_override.size.x > 0.0 and bounds_override.size.y > 0.0:
		return bounds_override
	var found := false
	var box := AABB()
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		if found:
			box = box.merge(b)
		else:
			box = b
			found = true
	if not found:
		return Rect2(Vector2(-40.0, -40.0), Vector2(80.0, 80.0))
	var rect := Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))
	return rect.grow(bounds_margin)
