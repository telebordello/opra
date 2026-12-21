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
# Fase 10: stagger da rumore, bonus velocita' da charger ferito, strafing.
var stagger_time: float = 0.0
var speed_bonus: float = 0.0
var _slow_until_msec := 0
var _slow_factor := 1.0
var _strafe_sign := 1.0
var _strafe_timer := 0.0
var _hit_player: AudioStreamPlayer3D
var bt_player: BTPlayer
var _bt_dir := Vector3.ZERO
var _bt_speed := 0.0
var _bt_frenzy := 0.0
var _bt_has_cmd := false

const PAIN_TIME := 0.18
const FLASH_TIME := 0.1

@onready var body_mesh: MeshInstance3D = $Mesh
@onready var _model: CharacterModel = get_node_or_null("Model") as CharacterModel


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("npc_perception")   # sente spari/esplosioni via WorldStimulus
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
	_hit_player = AudioStreamPlayer3D.new()
	_hit_player.bus = GameSettings.BUS_SFX
	_hit_player.volume_db = -12.0
	_hit_player.max_distance = 14.0
	add_child(_hit_player)
	_build_bt()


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
				glow.light_color = Color(0.83, 0.60, 0.29)
				glow.light_energy = 2.2
			&"charger":
				glow.light_color = Color(0.63, 0.26, 0.44)
				glow.light_energy = 2.6
			_:
				glow.light_color = Color(0.63, 0.26, 0.44)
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
	stagger_time = maxf(0.0, stagger_time - delta)
	speed_bonus = maxf(0.0, speed_bonus - delta * 0.05)

	var foe := _foe()
	if foe != null:
		var to_foe := foe.global_position - global_position
		to_foe.y = 0.0
		var dir := to_foe.normalized()
		if dir != Vector3.ZERO:
			# Il viso (asse -Z) guarda il bersaglio ingaggiato (giocatore o compagno)
			rotation.y = atan2(-dir.x, -dir.z)

	# Movimento e attacchi girano sulla Behavior Tree LimboAI
	# (task _bt_stand_still / _bt_attack_ready+_bt_attack / _bt_chase qui sotto).
	knockback = knockback.move_toward(Vector3.ZERO, 22.0 * delta)
	_apply_bt_movement(delta)


# --- Behavior Tree LimboAI ---------------------------------------------------
# Selector: [resta fermo se pain/stagger] -> [attacca se pronto] -> [insegui].
# La logica di movimento/attacco e' quella storica, solo riordinata in task:
# gli stati sono espliciti nell'albero invece che in una cascata di if.

func _build_bt() -> void:
	bt_player = get_node_or_null("BTPlayer") as BTPlayer
	if bt_player == null:
		bt_player = BTPlayer.new()
		bt_player.name = "BTPlayer"
		add_child(bt_player)
	var tree := BehaviorTree.new()
	var root := BTSelector.new()
	var restrain := BTSequence.new()
	restrain.add_child(_bt_condition("res://scripts/ai/enemy_restrain_check.gd"))
	restrain.add_child(_bt_task("res://scripts/ai/enemy_stand_still.gd"))
	var attack := BTSequence.new()
	attack.add_child(_bt_condition("res://scripts/ai/enemy_attack_ready.gd"))
	attack.add_child(_bt_task("res://scripts/ai/enemy_attack.gd"))
	root.add_child(restrain)
	root.add_child(attack)
	root.add_child(_bt_task("res://scripts/ai/enemy_chase.gd"))
	tree.root_task = root
	bt_player.behavior_tree = tree
	bt_player.restart()


func _bt_task(script_path: String) -> BTAction:
	var t := BTAction.new()
	t.set_script(load(script_path))
	return t


func _bt_condition(script_path: String) -> BTCondition:
	var t := BTCondition.new()
	t.set_script(load(script_path))
	return t


func _bt_stand_still() -> void:
	_bt_dir = Vector3.ZERO
	_bt_speed = 0.0
	_bt_frenzy = player.sfaso if is_instance_valid(player) else 0.0
	_bt_has_cmd = true


func _bt_attack_ready() -> bool:
	var foe := _foe()
	if attack_timer > 0.0 or foe == null:
		return false
	if not _has_los_to(foe):
		return false
	var flat_dist := Vector2(foe.global_position.x - global_position.x, foe.global_position.z - global_position.z).length()
	if kind == &"spitter":
		return flat_dist < attack_range and flat_dist > 1.5
	return global_position.distance_to(foe.global_position) < attack_range


func _bt_attack() -> void:
	var foe := _foe()
	if foe == null:
		return
	var frenzy := player.sfaso if is_instance_valid(player) else 0.0
	attack_timer = attack_cooldown / (1.0 + frenzy * 0.3)
	if _model != null:
		_model.play_oneshot(["pistol_shoot", "spell", "punch", "attack"])
	if kind == &"spitter" and foe == player:
		_fire_bolt()
	else:
		lunge = 1.0
		if foe.has_method("take_damage"):
			foe.call("take_damage", damage)


func _bt_chase() -> void:
	var foe := _foe()
	if foe == null:
		return
	var delta := get_physics_process_delta_time()
	var to_foe := foe.global_position - global_position
	to_foe.y = 0.0
	var dir := to_foe.normalized()
	# Piu' il giocatore e' sfasato, piu' i nemici sono rabbiosi
	var frenzy := player.sfaso if is_instance_valid(player) else 0.0
	var flat_dist := Vector2(to_foe.x, to_foe.z).length()
	var slow_k := _slow_factor if Time.get_ticks_msec() < _slow_until_msec else 1.0
	var move_speed := speed * (1.0 + frenzy * 0.25) * (1.0 + speed_bonus * 0.25) * slow_k
	# Movimento per archetipo (Fase 10): spitter kitea, grunt.arca, charger dritto.
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(0.9, 1.5)
		_strafe_sign = -_strafe_sign if randf() < 0.5 else _strafe_sign
	var perp := Vector3(-dir.z, 0.0, dir.x)
	var move_dir := dir
	match kind:
		&"spitter":
			if flat_dist < 6.0:
				move_dir = -dir
			elif flat_dist < 9.0:
				move_dir = perp * _strafe_sign
		&"charger":
			move_dir = dir
		_:
			if flat_dist > 1.4:
				move_dir = (dir + perp * 0.45 * _strafe_sign).normalized()
	_bt_dir = move_dir
	_bt_speed = move_speed
	_bt_frenzy = frenzy
	_bt_has_cmd = true


func _apply_bt_movement(delta: float) -> void:
	# La BT (idle) decide direzione/velocita'; qui in fisica si applica.
	if not _bt_has_cmd:
		return
	_bt_has_cmd = false
	_animate(delta, _bt_speed, _bt_frenzy)
	velocity.x = _bt_dir.x * _bt_speed + knockback.x
	velocity.z = _bt_dir.z * _bt_speed + knockback.z
	# Niente salti d'inseguimento: i Maonzesi restano a terra e non si
	# arrampicano sulla testa del giocatore (ne' sull'auto).
	if not is_on_floor():
		velocity.y -= gravity * delta
	move_and_slide()


# Bersaglio ingaggiato: il piu' vicino tra giocatore e compagni del Party.
# Cosi' i compagni non sono decorativi: attirano davvero i nemici.
func _foe() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	if is_instance_valid(player) and not player.is_dead:
		best = player
		best_d = global_position.distance_to(player.global_position)
	for node in get_tree().get_nodes_in_group("party_member"):
		var m := node as Node3D
		if m == null or not is_instance_valid(m):
			continue
		var d := global_position.distance_to(m.global_position)
		if d < best_d:
			best = m
			best_d = d
	return best


# Vede il bersaglio? Un raggio occhio-to-corpo, esclusi se stesso e il bersaglio.
func _has_los_to(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var from := global_position + Vector3(0.0, 0.35, 0.0)
	var to := target.global_position + Vector3(0.0, 0.5, 0.0)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid(), target.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var hp: Vector3 = hit["position"]
	return from.distance_to(hp) >= from.distance_to(to) - 0.3


func _has_los_to_player() -> bool:
	return _has_los_to(player)





func _fire_bolt() -> void:
	var foe := _foe()
	if foe == null:
		return
	var bolt := EnemyBolt.new()
	var host: Node = get_tree().current_scene
	if host == null:
		host = get_tree().root
	host.add_child(bolt)
	var from := global_position + Vector3.UP * 0.35
	var to := foe.global_position + Vector3.UP * 0.35
	# Contro il giocatore mira dove sta andando, non dove è: obbliga a cambiare direzione.
	if foe is CharacterBody3D:
		var vel: Vector3 = (foe as CharacterBody3D).velocity
		to += Vector3(vel.x, 0.0, vel.z) * 0.22
	bolt.start(from, to, damage, foe)
	if is_instance_valid(player):
		player.ui.play_sfx(GamePaths.SFX_NPC, -8.0, 1.4)


# Rumori forti del mondo (sparo, esplosione): lo scoppio lo fa barcollare
# e scostare dalla sorgente, con caduta in base alla distanza (raggio 45 m).
func receive_stimulus(stim: Dictionary) -> void:
	if is_dead:
		return
	var kind := StringName(str(stim.get("type", "")))
	if kind != &"gunshot" and kind != &"explosion":
		return
	var from_pos: Vector3 = stim.get("position", global_position)
	var dist := global_position.distance_to(from_pos)
	var falloff := clampf(1.0 - dist / 45.0, 0.0, 1.0)
	if falloff <= 0.0:
		return
	apply_noise_wave(0.4 * float(stim.get("intensity", 1.0)) * falloff)


func apply_noise_wave(strength: float = 0.4) -> void:
	if is_dead:
		return
	stagger_time = maxf(stagger_time, strength)
	if is_instance_valid(player):
		var away := global_position - player.global_position
		away.y = 0.0
		if away != Vector3.ZERO:
			knockback += away.normalized() * 2.5


# Slow da effetti (muco sputacchiato, ecc.): fattore moltiplicativo per durata.
func apply_slow(factor: float, duration_sec: float) -> void:
	var now := Time.get_ticks_msec()
	_slow_factor = minf(_slow_factor, factor) if now < _slow_until_msec else factor
	_slow_until_msec = now + int(duration_sec * 1000.0)


func take_damage(amount: int, source_kind: StringName = &"") -> void:
	if is_dead or amount <= 0:
		return
	health -= amount
	flash_time = FLASH_TIME
	if _model != null:
		_model.play_oneshot(["hit"])
	# Risposta differenziata per tipo e gravita' colpo (Fase 10).
	var pain_k := 1.0
	var knock_k := 1.0
	match kind:
		&"spitter":
			pain_k = 0.5
			knock_k = 0.5
		&"charger":
			if amount < 12:
				pain_k = 0.25
				knock_k = 0.25
				speed_bonus = minf(speed_bonus + 0.35, 1.2)
	pain_time = PAIN_TIME * pain_k
	if is_instance_valid(player) and player.has_method("hitstop"):
		player.hitstop(0.02 if health > 0 else 0.06)
	if is_instance_valid(player):
		var away := global_position - player.global_position
		away.y = 0.0
		if away != Vector3.ZERO:
			knockback = away.normalized() * KNOCKBACK_FORCE * knock_k
	if health > 0 and _hit_player != null:
		_hit_player.stream = AmbienceSynth.make_one_shot(StringName(String(kind) + "_hit"))
		_hit_player.pitch_scale = randf_range(0.92, 1.08)
		_hit_player.play()
	if health <= 0:
		is_dead = true
		if _model != null:
			_model.play_oneshot(["death"])
		var heat_node := get_tree().get_first_node_in_group("world_heat")
		if heat_node != null and heat_node.has_method("report_violence"):
			heat_node.call("report_violence", global_position, 0.3)
		BloodFX.spawn_death(get_tree().current_scene, global_position)
		# Avvisa il Player: serve per l'evento "primo nemico ucciso"
		var killer: Player = player if is_instance_valid(player) else null
		if not is_instance_valid(killer):
			killer = get_tree().get_first_node_in_group("player") as Player
		if is_instance_valid(killer):
			killer.on_enemy_killed(not training)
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
