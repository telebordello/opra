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


static func bearing_degrees(from_world: Vector3, to_world: Vector3) -> float:
	var direction: Vector3 = to_world - from_world
	return fposmod(rad_to_deg(atan2(direction.x, -direction.z)), 360.0)


static func world_to_map_uv(world_position: Vector3, bounds: Rect2) -> Vector2:
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return Vector2.ZERO
	var u: float = (world_position.x - bounds.position.x) / bounds.size.x
	var v: float = (world_position.z - bounds.position.y) / bounds.size.y
	return Vector2(clampf(u, 0.0, 1.0), clampf(v, 0.0, 1.0))
