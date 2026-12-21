class_name MucusProjectile
extends Area3D

# Proiettile di muco (meccanica "gola di muco", Shift premuto/rilasciato):
# globo viscido con gravita' propria. All'impatto: danno + slow sui nemici,
# schizzo persistente su muri/pavimento (max 24, i piu' vecchi svaniscono).
# Se esiste una scena custom in GamePaths.SCENE_MUCUS_PROJECTILE viene usata
# quella (root Area3D con questo script + mesh propria); altrimenti il globo
# viene costruito a codice qui sotto. Texture schizzo opzionale da
# GamePaths.TEX_MUCUS_SPLAT (PNG con alfa), altrimenti disco colorato.

const GRAVITY := 7.0
const MAX_LIFE := 4.0
const MAX_SPLATS := 24

var velocity := Vector3.ZERO
var owner_player: Node3D
var damage := 8

var _life := MAX_LIFE
var _dead := false
var _spin_mesh: MeshInstance3D

static var _splats: Array = []


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = false   # impatto via raycast manuale in _physics_process (robusto)
	monitorable = false
	body_entered.connect(_on_body_entered)
	if find_children("*", "MeshInstance3D", true, false).is_empty():
		_spin_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.045
		sm.height = 0.09
		sm.radial_segments = 10
		sm.rings = 6
		_spin_mesh.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.52, 0.58, 0.26)
		mat.roughness = 0.25
		mat.emission_enabled = true
		mat.emission = Color(0.35, 0.42, 0.15)
		mat.emission_energy_multiplier = 0.5
		_spin_mesh.material_override = mat
		_spin_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_spin_mesh)
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.06
		cs.shape = sph
		add_child(cs)
	if velocity.length() > 0.1:
		look_at(global_position + velocity, Vector3.UP)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	velocity.y -= GRAVITY * delta
	var prev := global_position
	global_position += velocity * delta
	_check_hit(prev, global_position)
	if _dead:
		return
	if _spin_mesh != null and is_instance_valid(_spin_mesh):
		_spin_mesh.rotation.x += delta * 9.0
		_spin_mesh.rotation.z += delta * 7.0
	_life -= delta
	if _life <= 0.0:
		queue_free()


# Raycast sul segmento percorso in questo tick: niente tunneling, niente
# dipendenze dagli eventi Area (inaffidabili se l'Area nasce nel flush fisico).
func _check_hit(a: Vector3, b: Vector3) -> void:
	if _dead:
		return
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	q.collide_with_bodies = true
	q.collide_with_areas = false
	if owner_player != null and is_instance_valid(owner_player):
		q.exclude = [owner_player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var body := hit.collider as Node3D
	if body == null or body == owner_player:
		return
	_apply_hit(body, hit.position, hit.normal)


func _on_body_entered(body: Node3D) -> void:
	if _dead or body == owner_player:
		return
	_apply_hit(body, global_position, -velocity.normalized())


func _apply_hit(body: Node3D, hit_pos: Vector3, normal: Vector3) -> void:
	if _dead:
		return
	_dead = true
	var is_enemy := body.is_in_group("enemy") or body.has_method("take_damage")
	if is_enemy:
		if body.has_method("apply_slow"):
			body.call("apply_slow", 0.55, 3.0)
		body.call("take_damage", damage, &"mucus")
		hit_pos = body.global_position + Vector3(0.0, 0.2, 0.0)
		normal = Vector3.UP
	spawn_splat(hit_pos, normal)
	_play_splat_sound(global_position)
	queue_free()


static func spawn_splat(pos: Vector3, normal: Vector3) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var scene: Node = null
	if tree != null:
		scene = tree.current_scene if tree.current_scene != null else tree.root
	if scene == null:
		return
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = randf_range(0.12, 0.20)
	cm.bottom_radius = cm.top_radius * randf_range(0.9, 1.25)
	cm.height = 0.006
	cm.radial_segments = 10
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.3
	if ResourceLoader.exists(GamePaths.TEX_MUCUS_SPLAT):
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = load(GamePaths.TEX_MUCUS_SPLAT)
		mat.albedo_color = Color(1, 1, 1, 0.95)
	else:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.48, 0.54, 0.24, 0.92)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(mi)
	var n := normal.normalized()
	if n.length() < 0.5:
		n = Vector3.UP
	mi.global_position = pos + n * 0.012
	mi.global_transform.basis = Basis(Quaternion(Vector3.UP, n))
	mi.rotate_object_local(Vector3.UP, randf() * TAU)
	_splats.append(mi)
	while _splats.size() > MAX_SPLATS:
		var old = _splats.pop_front()
		if old != null and is_instance_valid(old):
			old.queue_free()


func _play_splat_sound(at: Vector3) -> void:
	var p := AudioStreamPlayer3D.new()
	p.bus = GameSettings.BUS_SFX
	p.volume_db = -8.0
	p.max_distance = 18.0
	var file_path := GamePaths.resolve_sfx(GamePaths.SFX_MUCUS_SPLAT)
	if file_path != "":
		p.stream = load(file_path) as AudioStream
	else:
		p.stream = AmbienceSynth.make_one_shot(&"mucus_splat")
	add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	p.play()
