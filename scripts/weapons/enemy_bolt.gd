class_name EnemyBolt
extends Node3D

# Proiettile del Maonzese lanciatore: sfera luminosa che vola dritta verso dove
# il nemico ha mirato. Niente Area3D: il contatto si misura a mano sul player.

var velocity: Vector3 = Vector3.FORWARD
var damage: int = 8
var life: float = 4.0
var target: Player


func start(from: Vector3, to: Vector3, dmg: int, who: Player) -> void:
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
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.35, 0.12)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.2, 0.05)
	mat.emission_energy_multiplier = 2.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = mat
	add_child(mesh)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.3, 0.1)
	light.light_energy = 1.5
	light.omni_range = 2.5
	light.light_volumetric_fog_energy = 0.0
	add_child(light)


func _physics_process(delta: float) -> void:
	global_position += velocity * delta
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	if is_instance_valid(target) and not target.is_dead:
		var hit_point := target.global_position + Vector3.UP * 0.35
		if global_position.distance_to(hit_point) < 0.42:
			target.take_damage(damage)
			queue_free()
