class_name ShadowSystem
extends Node

# Sistema di ombre del mondo:
#  - Qualita' delle ombre direzionali (sole e luna) legata a "Effetti grafici avanzati":
#    piu' split e piu' distanza quando la grafica e' alta, due split e 60 m quando e' bassa.
#  - La luna proietta ombre solo con la grafica avanzata (di notte il sole e' spento).
#  - Ombre di contatto morbide sotto giocatore e nemici: un disco sfumato proiettato
#    sul terreno con un raggio, che li "incolla" a terra anche dove la luce diretta
#    non arriva. Costo: pochi raggi al secondo, nessuna texture esterna.

const UPDATE_INTERVAL := 0.1
const BLOB_MARGIN := 0.02
# Diametro del disco d'ombra. Il personaggio e' piccolo (capsula del giocatore r=0.18,
# nemico r=0.2): un disco ~1,5-2 volte il corpo basta a "incollarlo" a terra senza
# sembrare una macchia enorme.
const PLAYER_BLOB_SIZE := 0.62
const ENEMY_BLOB_SIZE := 0.46
const BLOB_ALPHA := 0.42

var world: Node3D
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var player: Node3D
var _blob_material: StandardMaterial3D
var _blobs: Dictionary = {}
var _timer := 0.0


func _ready() -> void:
	add_to_group("shadow_system")
	GameSettings.settings_changed.connect(_apply_quality)
	call_deferred("_setup")


func _setup() -> void:
	world = get_parent() as Node3D
	if world == null:
		return
	sun = world.get("sun") as DirectionalLight3D
	var day_night := get_tree().get_first_node_in_group("day_night") as DayNight
	if day_night != null:
		moon = day_night.moon
	_build_blob_material()
	_apply_quality()


# Sole e luna: stessa scena, qualita' diversa in base alle impostazioni.
func _apply_quality() -> void:
	var advanced := GameSettings.advanced_graphics
	if sun != null:
		sun.shadow_enabled = true
		sun.directional_shadow_mode = (
			DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if advanced
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		)
		sun.directional_shadow_max_distance = 130.0 if advanced else 60.0
		sun.shadow_blur = 1.5 if advanced else 2.2
		sun.shadow_bias = 0.03
		sun.shadow_normal_bias = 1.2
	if moon != null:
		moon.shadow_enabled = advanced
		moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		moon.directional_shadow_max_distance = 55.0
		moon.shadow_blur = 2.6
		moon.shadow_opacity = 0.55


func _build_blob_material() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.45),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.gradient = gradient

	_blob_material = StandardMaterial3D.new()
	_blob_material.albedo_texture = texture
	_blob_material.albedo_color = Color(0.0, 0.0, 0.0, BLOB_ALPHA)
	_blob_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blob_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blob_material.disable_receive_shadows = true
	_blob_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_blob_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_blob_material.roughness = 1.0


func _process(delta: float) -> void:
	_timer += delta
	if _timer < UPDATE_INTERVAL:
		return
	_timer = 0.0
	if _blob_material == null or world == null:
		return

	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node3D
	var alive: Dictionary = {}
	if is_instance_valid(player):
		alive[player.get_instance_id()] = true
		_update_blob(player, PLAYER_BLOB_SIZE)
	for node: Node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or enemy.is_queued_for_deletion():
			continue
		if bool(enemy.get("is_dead")):
			continue
		alive[enemy.get_instance_id()] = true
		_update_blob(enemy, ENEMY_BLOB_SIZE)

	for id: int in _blobs.keys():
		if alive.has(id):
			continue
		var stale := _blobs[id] as MeshInstance3D
		if is_instance_valid(stale):
			stale.queue_free()
		_blobs.erase(id)


func _update_blob(character: Node3D, size: float) -> void:
	var id := character.get_instance_id()
	var blob := _blobs.get(id) as MeshInstance3D
	if blob == null or not is_instance_valid(blob):
		blob = _make_blob()
		if blob == null:
			return
		_blobs[id] = blob

	var query := PhysicsRayQueryParameters3D.create(
		character.global_position + Vector3.UP * 0.6,
		character.global_position - Vector3.UP * 2.4
	)
	var body := character as CollisionObject3D
	if body != null:
		query.exclude = [body.get_rid()]
	var hit := get_viewport().world_3d.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		blob.visible = false
		return

	var normal: Vector3 = hit["normal"]
	if normal.length() < 0.01:
		normal = Vector3.UP
	normal = normal.normalized()
	var align := Basis(Quaternion(Vector3.UP, normal))
	var flat := Basis(Vector3.RIGHT, -PI * 0.5)
	var scaled := Basis().scaled(Vector3(size, size, 1.0))
	blob.global_transform = Transform3D(
		align * flat * scaled,
		(hit["position"] as Vector3) + normal * BLOB_MARGIN
	)
	blob.visible = true


func _make_blob() -> MeshInstance3D:
	if world == null:
		return null
	var blob := MeshInstance3D.new()
	blob.name = "ContactShadow"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	blob.mesh = quad
	blob.material_override = _blob_material
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blob.visible = false
	world.add_child(blob)
	return blob
