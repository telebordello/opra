class_name EnemyBolt
extends Node3D

# Proiettile del Maonzese lanciatore: sfera luminosa che vola dritta verso dove
# il nemico ha mirato. Niente Area3D: il contatto si misura a mano sul player.

var velocity: Vector3 = Vector3.FORWARD
var damage: int = 8
var life: float = 4.0
var target: Node3D   # giocatore o compagno del Party


func start(from: Vector3, to: Vector3, dmg: int, who: Node3D) -> void:
	global_position = from
	target = who
	damage = dmg
	var dir := (to - from)
	if dir.length() < 0.01:
		dir = Vector3.FORWARD
	velocity = dir.normalized() * 9.0
	look_at(to, Vector3.UP)


func _ready() -> void:
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.07
	sphere.height = 0.14
	sphere.radial_segments = 8
	sphere.rings = 4
	mesh.mesh = sphere
	# Scia energetica (E3): nucleo allungato lungo la direzione di volo.
	mesh.scale = Vector3(1.0, 1.0, 2.4)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.5, 0.5, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(0.94, 0.60, 0.29)
	mat.emission_energy_multiplier = 3.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	var halo := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.11
	hs.height = 0.22
	hs.radial_segments = 8
	hs.rings = 4
	halo.mesh = hs
	halo.scale = Vector3(1.0, 1.0, 2.2)
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.albedo_color = Color(0.94, 0.28, 0.72, 0.3)
	halo.material_override = hm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	var light := OmniLight3D.new()
	light.light_color = Color(0.91, 0.28, 0.46)
	light.light_energy = 1.5
	light.omni_range = 2.5
	light.light_volumetric_fog_energy = 0.0
	add_child(light)


func _physics_process(delta: float) -> void:
	var from := global_position
	global_position += velocity * delta
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	# Il proiettile non attraversa piu' i muri: colpisce la prima superficie
	# lungo il percorso, il player viene controllato a parte (contatto a mano).
	var space := get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(from, global_position)
		# Il bolt non ha corpo fisico (solo MeshInstance3D), quindi non serve
		# escludersi dal raycast: non puo' colpirsi da solo.
		query.exclude = []
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var collider: Object = hit.get("collider", null)
			if collider == target and _target_alive():
				target.call("take_damage", damage)
			queue_free()
			return
	if _target_alive():
		var hit_point := target.global_position + Vector3.UP * 0.35
		if global_position.distance_to(hit_point) < 0.42:
			target.call("take_damage", damage)
			queue_free()


# Vale per Player (is_dead) e PartyMember (nessun is_dead: vivo se il nodo esiste).
func _target_alive() -> bool:
	if not is_instance_valid(target):
		return false
	var dead: Variant = target.get("is_dead")
	return dead == null or not bool(dead)
