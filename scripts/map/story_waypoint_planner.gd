class_name StoryWaypointPlanner
extends RefCounted

## Piccolo helper per scegliere un punto casuale nei limiti della mappa e calcolare
## direzione/distanza sul piano XZ. La mappa usa nord = -Z ed est = +X.

static func random_map_point(tree: SceneTree, rng: RandomNumberGenerator, margin: float = 5.0) -> Vector3:
	var map: GameMap = tree.get_first_node_in_group("game_map") as GameMap
	var bounds: Rect2
	if map != null:
		bounds = map.get_bounds()
	else:
		bounds = Rect2(Vector2(-45.0, -30.0), Vector2(90.0, 60.0))

	var safe_x: float = minf(maxf(margin, 0.0), bounds.size.x * 0.2)
	var safe_z: float = minf(maxf(margin, 0.0), bounds.size.y * 0.2)
	var x_min: float = bounds.position.x + safe_x
	var x_max: float = bounds.position.x + bounds.size.x - safe_x
	var z_min: float = bounds.position.y + safe_z
	var z_max: float = bounds.position.y + bounds.size.y - safe_z
	var x: float = rng.randf_range(x_min, maxf(x_min, x_max))
	var z: float = rng.randf_range(z_min, maxf(z_min, z_max))
	return Vector3(x, 0.1, z)


# Riporta un waypoint nell'area giocabile della scena corrente.
# - Se il game_world espone i dati pavimento (Sanatorio), il punto viene
#   agganciato alla piastrella calpestabile piu' vicina.
# - Altrimenti, nella citta', si usano i bounds della GameMap e un raycast.
# Logga un warning con posizione originale e corretta quando interviene.
static func snap_to_playable_floor(tree: SceneTree, point: Vector3) -> Vector3:
	var world := tree.get_first_node_in_group("game_world")
	if tree.has_group("game_map") and world != null and world.has_method("snap_waypoint_to_floor"):
		return world.call("snap_waypoint_to_floor", point)
	if world != null and world.has_method("get_waypoint_bounds") and world.has_method("get_waypoint_floor_points"):
		var bounds: Rect2 = world.call("get_waypoint_bounds")
		var floors: Array = world.call("get_waypoint_floor_points")
		if not floors.is_empty() and not _near_floor(point, floors, bounds):
			var snapped: Vector3 = world.call("snap_waypoint_to_floor", point)
			push_warning("StoryWaypointPlanner: waypoint fuori area giocabile %s -> %s" % [point, snapped])
			return snapped
		return point
	var map := tree.get_first_node_in_group("game_map") as GameMap
	if map == null:
		return point
	var map_bounds := map.get_bounds()
	if map_bounds.has_point(Vector2(point.x, point.z)):
		return point
	var clamped := Vector2(
		clampf(point.x, map_bounds.position.x + 1.0, map_bounds.end.x - 1.0),
		clampf(point.z, map_bounds.position.y + 1.0, map_bounds.end.y - 1.0)
	)
	var corrected := Vector3(clamped.x, point.y, clamped.y)
	var space := (map as Node3D).get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(clamped.x, 160.0, clamped.y),
		Vector3(clamped.x, -160.0, clamped.y),
		1
	))
	if not hit.is_empty():
		corrected.y = float(hit["position"].y)
	push_warning("StoryWaypointPlanner: waypoint fuori mappa %s -> %s" % [point, corrected])
	return corrected


static func _near_floor(point: Vector3, floors: Array, bounds: Rect2) -> bool:
	if not bounds.has_point(Vector2(point.x, point.z)):
		return false
	for floor_point: Variant in floors:
		var p: Vector3 = floor_point
		if Vector2(p.x - point.x, p.z - point.z).length() <= 3.0:
			return true
	return false


static func bearing_degrees(from_world: Vector3, to_world: Vector3) -> float:
	var direction: Vector3 = to_world - from_world
	return fposmod(rad_to_deg(atan2(direction.x, -direction.z)), 360.0)



