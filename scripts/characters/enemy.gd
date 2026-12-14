class_name Enemy
extends CharacterBody3D

@export var health: int = 30
@export var speed: float = 3.6
@export var damage: int = 10
@export var attack_range: float = 0.75
@export var attack_cooldown: float = 0.8
@export var gravity: float = 9.0
@export var kind: StringName = &"grunt"

# Tre archetipi: il grunt corre, il lanciatore tiene le distanze, il caricatore
# salta addosso a chi si rifugia in alto. La scala e' la stessa del giocatore.
const TYPES := {
	&"grunt": {"hp": 24, "speed": 4.4, "damage": 9, "range": 0.85, "cooldown": 0.75},
	&"spitter": {"hp": 20, "speed": 2.8, "damage": 8, "range": 16.0, "cooldown": 2.2},
	&"charger": {"hp": 48, "speed": 3.4, "damage": 16, "range": 1.05, "cooldown": 1.3},
}
var player: Player
var attack_timer: float = 0.0
var is_dead: bool = false
var training: bool = false   # nemico evocato in modalita' ARMALI
var pain_time: float = 0.0
var flash_time: float = 0.0
var body_material: ShaderMaterial
var anim_time: float = randf() * 10.0
var mesh_base_pos: Vector3
var mesh_base_scale: Vector3
var lunge: float = 0.0
var knockback := Vector3.ZERO   # spinta all'indietro quando vieni colpito (come i mostri di Doom)
const KNOCKBACK_FORCE := 5.5
var spawn_t: float = 0.0
var glow: OmniLight3D
var _shader_materials: Array[ShaderMaterial] = []

const PAIN_TIME := 0.18
const FLASH_TIME := 0.1

@onready var body_mesh: MeshInstance3D = $Mesh


func _ready() -> void:
	add_to_group("enemy")
	# I nemici non urtano le auto parcheggiate: una spinta puo' ribaltarle e
	# inoltre il giocatore a bordo non deve subire danni da contatto.
	for node in get_tree().get_nodes_in_group("drivable_vehicle"):
		var vehicle_body: Variant = node.get("body")
		if vehicle_body is PhysicsBody3D:
			add_collision_exception_with(vehicle_body as PhysicsBody3D)
			(vehicle_body as PhysicsBody3D).add_collision_exception_with(self)
			# Anche i raggi delle ruote non devono vedere il nemico: altrimenti
			# lo scambiano per una superficie e la fisica dell'auto impazzisce.
			for wheel_name: String in ["front_left_wheel", "front_right_wheel", "rear_left_wheel", "rear_right_wheel"]:
				var ray := vehicle_body.get(wheel_name) as RayCast3D
				if ray == null:
					continue
				ray.add_exception_rid(get_rid())
	# Ogni nemico ha la sua copia dei materiali, cosi' lampo e dissolvenza non
	# coinvolgono gli altri. Il corpo e le corna condividono lo stesso shader.
	_shader_materials.clear()
	for node: Node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null:
			continue
		var source := mi.material_override as ShaderMaterial
		if source == null:
			continue
		var copy := source.duplicate() as ShaderMaterial
		copy.set_shader_parameter("dissolve", 0.0)
		mi.material_override = copy
		_shader_materials.append(copy)
	body_material = body_mesh.material_override as ShaderMaterial
	mesh_base_pos = body_mesh.position
	mesh_base_scale = body_mesh.scale
	glow = get_node_or_null("GlowLight") as OmniLight3D
	if glow != null:
		glow.light_volumetric_fog_energy = 0.0


# Chiamato dallo spawner: applica l'archetipo e la scala dell'ondata.
func setup(what: StringName, wave: int) -> void:
	kind = what
	var t: Dictionary = TYPES.get(kind, TYPES[&"grunt"])
	var bump := maxi(0, wave - 1)
	health = int(t["hp"]) + bump * 3
	speed = float(t["speed"]) + minf(bump * 0.12, 1.0)
	damage = int(t["damage"]) + bump
	attack_range = float(t["range"])
	attack_cooldown = float(t["cooldown"])
	# Il lanciatore si riconosce dal bagliore rosso, il caricatore e' piu' grande.
	if glow != null:
		match kind:
			&"spitter":
				glow.light_color = Color(1.0, 0.35, 0.1)
				glow.light_energy = 2.2
			&"charger":
				glow.light_color = Color(0.9, 0.1, 0.45)
				glow.light_energy = 2.6
			_:
				glow.light_color = Color(1.0, 0.15, 0.1)
	# La scala finale (0,8 del world + eventuale bump del caricatore) e' applicata
	# dallo spawner dopo aver settato la global_transform.


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	pain_time = maxf(0.0, pain_time - delta)
	flash_time = maxf(0.0, flash_time - delta)
	body_material.set_shader_parameter("flash", flash_time / FLASH_TIME)

	# Il Player si registra nel gruppo "player" nel proprio _ready()
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
		if player == null:
			return
	if player.is_dead:
		return

	attack_timer = maxf(0.0, attack_timer - delta)

	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var dir := to_player.normalized()
	if dir != Vector3.ZERO:
		# Il viso (asse -Z) guarda sempre il giocatore
		rotation.y = atan2(-dir.x, -dir.z)

	# Piu' il giocatore e' sfasato, piu' i nemici sono rabbiosi
	var frenzy := player.sfaso
	# Colpito: si blocca un attimo, come i demoni di Doom
	var move_speed := 0.0 if pain_time > 0.0 else speed * (1.0 + frenzy * 0.25)
	_animate(delta, move_speed, frenzy)
	knockback = knockback.move_toward(Vector3.ZERO, 22.0 * delta)
	velocity.x = dir.x * move_speed + knockback.x
	velocity.z = dir.z * move_speed + knockback.z
	var flat_dist := Vector2(to_player.x, to_player.z).length()
	# Niente salti d'inseguimento: i Maonzesi restano a terra e non si
	# arrampicano sulla testa del giocatore (ne' sull'auto).
	if not is_on_floor():
		velocity.y -= gravity * delta
	move_and_slide()

	# Attacco con cooldown, non a ogni frame
	if attack_timer <= 0.0 and not player.is_dead:
		if kind == &"spitter":
			if flat_dist < attack_range and flat_dist > 1.5:
				attack_timer = attack_cooldown / (1.0 + frenzy * 0.3)
				_fire_bolt()
		elif global_position.distance_to(player.global_position) < attack_range:
			attack_timer = attack_cooldown / (1.0 + frenzy * 0.3)
			lunge = 1.0
			player.take_damage(damage)


func _kind_label() -> String:
	match kind:
		&"spitter": return "LANCIATORE"
		&"charger": return "CARICATORE"
	return "MAONZESE"


func _fire_bolt() -> void:
	if not is_instance_valid(player):
		return
	var bolt := EnemyBolt.new()
	get_tree().current_scene.add_child(bolt)
	var from := global_position + Vector3.UP * 0.35
	var to := player.global_position + Vector3.UP * 0.35
	# Mira dove stai andando, non dove sei: obbliga a cambiare direzione.
	to += Vector3(player.velocity.x, 0.0, player.velocity.z) * 0.22
	bolt.start(from, to, damage, player)
	player.ui.play_sfx(GamePaths.SFX_NPC, -8.0, 1.4)


func take_damage(amount: int) -> void:
	if is_dead or amount <= 0:
		return
	health -= amount
	flash_time = FLASH_TIME
	pain_time = PAIN_TIME
	if is_instance_valid(player) and player.has_method("hitstop"):
		player.hitstop(0.02 if health > 0 else 0.06)
	if is_instance_valid(player):
		var away := global_position - player.global_position
		away.y = 0.0
		if away != Vector3.ZERO:
			knockback = away.normalized() * KNOCKBACK_FORCE
	if health <= 0:
		is_dead = true
		BloodFX.spawn_death(get_tree().current_scene, global_position)
		# Avvisa il Player: serve per l'evento "primo nemico ucciso"
		var killer: Player = player if is_instance_valid(player) else null
		if not is_instance_valid(killer):
			killer = get_tree().get_first_node_in_group("player") as Player
		if is_instance_valid(killer):
			killer.on_enemy_killed(not training)
			if killer.ui != null:
				killer.ui.add_kill_feed(_kind_label(), killer.kills, killer.combo_count)
		_dissolve_and_free()


# Morte "a cenere": lo shader consuma il corpo in mezzo secondo, poi il nodo sparisce.
# La collisione si spegne subito, cosi' il cadavere non blocca piu' il giocatore.
func _dissolve_and_free() -> void:
	set_physics_process(false)
	var shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape != null:
		shape.set_deferred("disabled", true)
	var tween := create_tween()
	tween.set_parallel(true)
	var animated := false
	for material in _shader_materials:
		tween.tween_method(_set_dissolve.bind(material), 0.0, 1.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		animated = true
	if glow != null:
		tween.tween_property(glow, "light_energy", 0.0, 0.2)
		animated = true
	if not animated:
		# Nessun materiale/tween: niente da animare, sparisci subito (un tween vuoto non finisce mai).
		queue_free()
		return
	await tween.finished
	queue_free()


func _set_dissolve(value: float, material: ShaderMaterial) -> void:
	if is_instance_valid(material):
		material.set_shader_parameter("dissolve", value)


# Animazione procedurale: ondeggia mentre corre, scatta in avanti quando attacca,
# si schiaccia quando viene colpito, occhi/luce pulsanti
func _animate(delta: float, move_speed: float, frenzy: float) -> void:
	anim_time += delta * (3.2 + move_speed * 1.0)
	lunge = move_toward(lunge, 0.0, delta * 3.5)
	var run := clampf(move_speed / maxf(speed, 0.01), 0.0, 1.5)
	# Emerge dal terreno senza rimbalzi; andatura lenta e pesante
	spawn_t = minf(1.0, spawn_t + delta / 1.4)
	var rise := (1.0 - smoothstep(0.0, 1.0, spawn_t)) * 0.45
	body_mesh.position = mesh_base_pos + Vector3(0.0, absf(sin(anim_time)) * 0.03 * run - rise, -lunge * 0.14)
	body_mesh.rotation.z = sin(anim_time * 0.5) * 0.05 * run
	body_mesh.rotation.x = -lunge * 0.2
	var squash := (pain_time / PAIN_TIME) * 0.04
	body_mesh.scale = mesh_base_scale * Vector3(1.0 + squash, 1.0 - squash, 1.0 + squash)
	if glow != null:
		glow.visible = player == null or global_position.distance_squared_to(player.global_position) < 400.0   # luci dei lontani spente
		glow.light_energy = (1.4 + frenzy * 2.0) * (0.7 + 0.3 * sin(anim_time * 2.0)) + flash_time * 8.0
		glow.omni_range = 4.5
