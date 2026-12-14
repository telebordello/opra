class_name Gun
extends Node3D

# Arma generica. Ogni arma e' un nodo Gun con i propri parametri: il modello 3D
# (MANI) resta sempre separato dal modello delle mani (player.gd -> HandsViewmodel).
# Se il modello non e' ancora stato importato da Godot, viene costruito un
# surrogato low-poly: l'arma resta comunque visibile e giocabile.

# --- Identita' / bilanciamento ---
@export var weapon_id: String = "diocaner"
@export var display_name: String = "Diocaner"
@export var damage: int = 10
@export var fire_rate: float = 0.2
@export var max_range: float = 100.0
@export var pellets: int = 1          # >1 = fucile a pompa (piu' raggi per colpo)
@export var spread_deg: float = 0.0   # dispersione dei pallini
@export var mag_size: int = 30
@export var melee: bool = false       # true = mani nude, nessuna munizione
@export var bullet_scene: PackedScene
@export var shoot_sound: AudioStream

# --- Modello 3D dell'arma (mai le mani: quelle stanno in player.gd) ---
@export var model_path: String = "res://assets/packs/malorian/Malorian.fbx"
@export var model_scale: float = 0.14
@export var model_grip: Vector3 = Vector3(0.002, -0.045, 0.068)
@export var model_muzzle: Vector3 = Vector3(0.0, 0.063, -0.219)
@export var model_yaw: float = PI
@export var texture_base_path: String = "res://assets/packs/malorian/Textures/Malorian_Base.png"
@export var texture_ammo_path: String = "res://assets/packs/malorian/Textures/Malorian_Ammo.png"
@export var fallback_color: Color = Color(0.28, 0.30, 0.34)
@export var use_malorian_materials: bool = true

# Munizioni residue di QUEST'arma. Il Player le mostra nell'HUD e le salva.
var ammo: int = 30

var cooldown: float = 0.0
var flash_time: float = 0.0
var muzzle_light: OmniLight3D
var base_position: Vector3
var recoil: float = 0.0
var aim_k: float = 0.0   # 0 = fianco, 1 = puntata al centro
var _rest_rotation_y := 0.0
var _rest_rotation_z := 0.0
var _rotation_captured := false

# Volutamente senza tipo: il genitore e' il Player (Camera3D -> Gun)
@onready var player = get_parent().get_parent()
# Niente @onready con percorsi: i Gun creati da codice non hanno quei figli
# finche' _ensure_children() non li crea, e `$Muzzle` produrrebbe errori in console.
var muzzle: Marker3D
var muzzle_flash: MeshInstance3D
var ray_cast: RayCast3D
var shoot_player: AudioStreamPlayer


func _ready() -> void:
	_ensure_children()
	ray_cast = get_node_or_null("../AimRay") as RayCast3D
	ammo = clampi(ammo, 0, mag_size)
	base_position = position
	if bullet_scene == null:
		bullet_scene = load(GamePaths.SCENE_BULLET) as PackedScene
	# Suono dello sparo (se il file non c'e', il gioco parte lo stesso)
	if shoot_sound == null and not melee:
		shoot_sound = GamePaths.load_sfx(GamePaths.SFX_SHOOT)
	if shoot_player != null:
		shoot_player.stream = shoot_sound
		shoot_player.bus = GameSettings.BUS_SFX
	if ray_cast != null:
		ray_cast.target_position = Vector3(0.0, 0.0, -max_range)
		ray_cast.add_exception(player)
	_setup_muzzle_light()
	_setup_model()


# I gun creati da codice non hanno i figli del .tscn: qui li creiamo noi.
func _ensure_children() -> void:
	if get_node_or_null("Muzzle") == null:
		var m := Marker3D.new()
		m.name = "Muzzle"
		add_child(m)
	muzzle = get_node_or_null("Muzzle") as Marker3D
	if muzzle == null:
		return
	if muzzle.get_node_or_null("MuzzleFlash") == null:
		var flash := MeshInstance3D.new()
		flash.name = "MuzzleFlash"
		var sm := SphereMesh.new()
		sm.radius = 0.03
		sm.height = 0.06
		flash.mesh = sm
		var fm := StandardMaterial3D.new()
		fm.albedo_color = ColorMood.muzzle()
		ColorMood.bind(fm, "albedo_color", "muzzle")
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flash.material_override = fm
		flash.visible = false
		muzzle.add_child(flash)
	muzzle_flash = muzzle.get_node_or_null("MuzzleFlash") as MeshInstance3D
	if get_node_or_null("ShootSound") == null:
		var sp := AudioStreamPlayer.new()
		sp.name = "ShootSound"
		sp.max_polyphony = 4
		add_child(sp)
	shoot_player = get_node_or_null("ShootSound") as AudioStreamPlayer


func _setup_muzzle_light() -> void:
	if muzzle == null:
		return
	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = ColorMood.muzzle()
	ColorMood.bind(muzzle_light, "light_color", "muzzle")
	muzzle_light.light_energy = 1.6
	muzzle_light.omni_range = 4.5
	muzzle_light.visible = false
	muzzle_light.light_volumetric_fog_energy = 0.0
	muzzle.add_child(muzzle_light)


# Sostituisce il parallelepipedo segnaposto con il modello dell'arma. Il modello
# e' un figlio di Gun: non contiene mai mani ne braccia.
func _setup_model() -> void:
	var placeholder := get_node_or_null("Mesh") as MeshInstance3D
	if placeholder != null:
		placeholder.visible = false
	var model := Node3D.new()
	model.name = "WeaponModel"
	add_child(model)

	var scene: PackedScene = null
	if model_path != "" and ResourceLoader.exists(model_path):
		scene = load(model_path) as PackedScene
	if scene != null:
		model.rotation.y = model_yaw
		model.scale = Vector3.ONE * model_scale
		model.position = -model_grip
		model.add_child(scene.instantiate())
		if muzzle != null:
			muzzle.position = model_muzzle
		if use_malorian_materials:
			_apply_malorian_materials(model)
		else:
			_apply_simple_materials(model)
	else:
		_build_fallback_model(model)
		if muzzle != null:
			muzzle.position = Vector3(0.0, 0.055, -0.19)
	if not melee:
		_add_grip_hand()


# Mano a bassa poligonatura che afferra l'impugnatura: evita l'arma fluttuante
# senza usare le braccia rigged, che hanno una posa a pugni chiusi non adatta.
func _add_grip_hand() -> void:
	var hand := Node3D.new()
	hand.name = "GripHand"
	add_child(hand)
	hand.position = Vector3(0.0, -0.035, 0.012)
	hand.rotation_degrees = Vector3(-18.0, 0.0, -8.0)

	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.58, 0.40, 0.31)
	skin.roughness = 0.92
	var sleeve := StandardMaterial3D.new()
	sleeve.albedo_color = Color(0.075, 0.105, 0.105)
	sleeve.roughness = 0.98

	# Palmo che avvolge la grip.
	var palm := MeshInstance3D.new()
	var palm_mesh := SphereMesh.new()
	palm_mesh.radius = 0.035
	palm_mesh.height = 0.085
	palm.mesh = palm_mesh
	palm.scale = Vector3(0.85, 1.15, 0.75)
	palm.material_override = skin
	hand.add_child(palm)

	# Quattro dita ripiegate davanti all'impugnatura.
	for i in range(4):
		var finger := MeshInstance3D.new()
		var fm := CapsuleMesh.new()
		fm.radius = 0.008
		fm.height = 0.045
		finger.mesh = fm
		finger.position = Vector3(-0.021 + float(i) * 0.014, 0.016, -0.026)
		finger.rotation_degrees = Vector3(62.0, 0.0, 0.0)
		finger.material_override = skin
		hand.add_child(finger)

	# Avambraccio/manica che esce dal basso dello schermo.
	var arm := MeshInstance3D.new()
	var am := CapsuleMesh.new()
	am.radius = 0.032
	am.height = 0.22
	arm.mesh = am
	arm.position = Vector3(0.01, -0.14, 0.035)
	arm.rotation_degrees = Vector3(-16.0, 0.0, -12.0)
	arm.material_override = sleeve
	hand.add_child(arm)


# Materiali originali della pistola Malorian (texture base + carica).
func _apply_malorian_materials(model: Node3D) -> void:
	var base_tex := load(texture_base_path) as Texture2D
	var ammo_tex := load(texture_ammo_path) as Texture2D
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mi as MeshInstance3D
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := StandardMaterial3D.new()
		material.resource_name = "MalorianMat"
		material.albedo_color = Color.WHITE
		material.albedo_texture = ammo_tex if mesh_instance.name.contains("001") else base_tex
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		material.roughness = 0.75
		mesh_instance.material_override = material


# Materiale PSX essenziale per le armi promosse dallo staging.
func _apply_simple_materials(model: Node3D) -> void:
	var tex: Texture2D = null
	if texture_base_path != "" and ResourceLoader.exists(texture_base_path):
		tex = load(texture_base_path) as Texture2D
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mi as MeshInstance3D
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := StandardMaterial3D.new()
		material.resource_name = display_name + "Mat"
		material.albedo_color = Color.WHITE if tex != null else fallback_color
		if tex != null:
			material.albedo_texture = tex
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		material.roughness = 0.7
		mesh_instance.material_override = material


# Surrogato low-poly usato finche' il FBX non e' importato da Godot.
func _build_fallback_model(model: Node3D) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = fallback_color
	material.metallic = 0.3
	material.roughness = 0.7
	var barrel_len := 0.18 if not melee else 0.0
	if not melee:
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.07, barrel_len)
		body.mesh = bm
		body.material_override = material
		model.add_child(body)
		var grip := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(0.042, 0.09, 0.05)
		grip.mesh = gm
		grip.position = Vector3(0.0, -0.07, 0.045)
		grip.rotation.x = deg_to_rad(-18.0)
		grip.material_override = material
		model.add_child(grip)
		var barrel := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.013
		cm.bottom_radius = 0.013
		cm.height = 0.11
		barrel.mesh = cm
		barrel.rotation.x = PI * 0.5
		barrel.position = Vector3(0.0, 0.018, -0.14)
		barrel.material_override = material
		model.add_child(barrel)


# --- Munizioni -------------------------------------------------------------

func setup_ammo(value: int) -> void:
	ammo = clampi(value, 0, mag_size)


func refill_ammo() -> void:
	ammo = mag_size


func consume_ammo() -> bool:
	if melee:
		return true
	if ammo <= 0:
		return false
	ammo -= 1
	return true


func needs_reload() -> bool:
	return not melee and ammo <= 0


# --- Viewmodel / tiro ------------------------------------------------------

func _physics_process(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	if flash_time > 0.0:
		flash_time -= delta
		if flash_time <= 0.0:
			if muzzle_flash != null:
				muzzle_flash.visible = false
			if muzzle_light != null:
				muzzle_light.visible = false
	if player == null or not is_instance_valid(player):
		return
	# Dondolio mentre cammini, respiro e rinculo (stile Doom)
	var bob_amount: float = player.bob_amount
	var bob_time: float = player.bob_time
	recoil = 0.0
	aim_k = move_toward(aim_k, 1.0 if player.aiming else 0.0, delta * 9.0)
	# La posa "a bordo schermo" e' impostata dal Player dopo _ready: catturiamola
	# al primo frame fisico, poi in mira l'arma torna dritta al centro.
	if not _rotation_captured:
		_rest_rotation_y = rotation.y
		_rest_rotation_z = rotation.z
		_rotation_captured = true
	rotation.y = lerpf(_rest_rotation_y, 0.0, aim_k)
	rotation.z = lerpf(_rest_rotation_z, 0.0, aim_k)
	var ads := Vector3(-base_position.x, 0.22, -0.10) * aim_k
	bob_amount *= 1.0 - 0.7 * aim_k
	var breathe := Vector3(0.0, sin(Time.get_ticks_msec() * 0.0016) * 0.004, 0.0) * (1.0 - 0.8 * aim_k)
	# Il dondolio dell'arma segue lo stesso interruttore del wobble della camera
	position = base_position + ads + breathe + Vector3(cos(bob_time * 0.5) * 0.012, -absf(sin(bob_time)) * 0.016, 0.0) * bob_amount * player.wobble_strength
	rotation.x = 0.0


func shoot() -> void:
	if cooldown > 0.0:
		return
	if not player.try_use_ammo():
		return
	var haze := clampf(float(player.sfaso), 0.0, 1.0)
	var drunk := clampf(float(player.drunkenness), 0.0, 1.0)
	cooldown = fire_rate / ((1.0 + haze * 0.55 + drunk * 0.12) * player.fire_rate_multiplier())

	if muzzle_flash != null:
		muzzle_flash.visible = not melee
	if muzzle_light != null:
		muzzle_light.visible = not melee
	flash_time = 0.07
	recoil = 0.0
	player.shot_kick()

	if shoot_player != null and shoot_player.stream != null:
		shoot_player.pitch_scale = randf_range(0.95, 1.07) + float(player.sfaso) * 0.05
		shoot_player.play()

	if melee:
		_punch()
		return

	# Il raggio parte dalla camera, cosi' il colpo va dove punta il mirino
	var from: Vector3 = muzzle.global_position if muzzle != null else global_position
	if ray_cast == null:
		return
	var aim := ray_cast.target_position
	var drunk_spread := deg_to_rad(float(player.drunkenness) * 2.2 + float(player.sfaso) * 1.2)
	var shot_damage := damage + roundi(float(player.sfaso) * 2.0)
	for i in maxi(pellets, 1):
		var spread := deg_to_rad(spread_deg) + drunk_spread
		if spread > 0.0001:
			ray_cast.target_position = Vector3(randf_range(-spread, spread), randf_range(-spread, spread), -1.0).normalized() * max_range
		ray_cast.force_raycast_update()
		var to: Vector3 = ray_cast.global_transform * ray_cast.target_position
		if ray_cast.is_colliding():
			to = ray_cast.get_collision_point()
			var hit = ray_cast.get_collider()
			if hit != null and hit.has_method("take_damage"):
				if hit is Enemy:
					PlayerStats.add(&"hits")
					player.ui.hit_marker()
					BloodFX.spawn_hit(get_tree().current_scene, to, ray_cast.get_collision_normal())
				hit.take_damage(shot_damage)
				if player.ui != null:
					player.ui.show_damage(shot_damage, to, false)
		_spawn_bullet(from, to)
	ray_cast.target_position = aim


# Colpo corpo a corpo: cerca il nemico piu' vicino davanti al giocatore.
# Non usiamo il RayCast dell'arma: parte dagli occhi (~0,6 m) e i nemici sono
# piccoli (~0,4 m), quindi il pugno non li prendeva mai.
func _punch() -> void:
	if player != null and player.has_method("punch_hands"):
		player.punch_hands()
	if player == null:
		return
	var origin: Vector3 = player.global_position
	var forward: Vector3 = -player.global_transform.basis.z
	var flat_forward := Vector2(forward.x, forward.z)
	if flat_forward.length() < 0.001:
		flat_forward = Vector2.DOWN
	flat_forward = flat_forward.normalized()

	var target: Node3D = null
	var nearest := INF
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not is_instance_valid(enemy) or not enemy.has_method("take_damage"):
			continue
		var to: Vector3 = enemy.global_position - origin
		var dist: float = to.length()
		if dist > max_range or dist < 0.01:
			continue
		var flat := Vector2(to.x, to.z)
		if flat.length() < 0.001 or flat.normalized().dot(flat_forward) < 0.25:
			continue   # circa 75 gradi di apertura davanti a noi
		if dist < nearest:
			nearest = dist
			target = enemy

	if target == null:
		return
	if target is Enemy:
		PlayerStats.add(&"hits")
		player.ui.hit_marker()
		BloodFX.spawn_hit(get_tree().current_scene, target.global_position, Vector3.UP)
	var dealt := damage + roundi(float(player.sfaso) * 2.0)
	target.take_damage(dealt)
	if player.ui != null:
		player.ui.show_damage(dealt, target.global_position + Vector3.UP * 0.3, false)


func _spawn_bullet(from: Vector3, to: Vector3) -> void:
	if bullet_scene == null:
		return
	var bullet := bullet_scene.instantiate()
	get_tree().current_scene.add_child(bullet)
	bullet.start(from, to)
