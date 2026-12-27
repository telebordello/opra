class_name Gun
extends Node3D

# Arma generica. Ogni arma e' un nodo Gun con i propri parametri e modello 3D.
# Se il modello non e' ancora stato importato da Godot, viene costruito un
# surrogato low-poly: l'arma resta comunque visibile e giocabile.

# --- Identita' / bilanciamento ---
@export var weapon_id: String = "diocaner"
@export var display_name: String = "Diocaner"
@export var damage: int = 10
@export var fire_rate: float = 0.2
@export var max_range: float = 100.0
@export var mag_size: int = 30
@export var melee: bool = false       # true = pugni, nessuna munizione
@export var bullet_scene: PackedScene
@export var shoot_sound: AudioStream

# --- Modello 3D dell'arma (mai le mani: quelle stanno in player.gd) ---
# Pugni: nessun modello esterno, il viewmodel e' costruito in _build_fists_model().
@export var model_path: String = "res://assets/packs/malorian/Malorian.fbx"
@export var model_scale: float = 0.14
@export var model_grip: Vector3 = Vector3(0.002, -0.045, 0.068)
@export var model_muzzle: Vector3 = Vector3(0.0, 0.063, -0.219)
@export var model_yaw: float = PI
@export var texture_base_path: String = "res://assets/packs/malorian/Textures/Malorian_Base.png"
@export var texture_ammo_path: String = "res://assets/packs/malorian/Textures/Malorian_Ammo.png"
@export var fallback_color: Color = Color(0.26, 0.22, 0.34)
@export var use_malorian_materials: bool = true

# Munizioni residue di QUEST'arma. Il Player le mostra nell'HUD e le salva.
var ammo: int = 30

var cooldown: float = 0.0
var flash_time: float = 0.0
var muzzle_light: OmniLight3D
var base_position: Vector3
# Rinculo a molla (T2.2): lo sparo carica _recoil_vel, _physics_process
# integra e scarica. Prima questa variabile veniva azzerata ogni frame.
var recoil: float = 0.0
var _recoil_vel := 0.0
var punch_k := 0.0   # 1 = pugno appena partito, decade fino a 0
var _sway := Vector2.ZERO
var aim_k: float = 0.0   # 0 = fianco, 1 = puntata al centro
var _rest_rotation_y := 0.0
var _rest_rotation_z := 0.0
var _rotation_captured := false
# Fase 7: manipolazioni per famiglia, draw/reload offset, bossoli in pool.
var manip_player: AudioStreamPlayer
var draw_offset := 0.0
var reload_dip := 0.0
const MAX_CASINGS := 12
var _casings: Array[MeshInstance3D] = []
var _casing_vel: Array[Vector3] = []
var _casing_age: Array[float] = []
var _casing_floor: Array[float] = []
var _casing_idx := 0
# Fumo di sparo in pool (E3): 4 puff billboard, vita breve.
const MAX_SMOKE := 4
var _smokes: Array[MeshInstance3D] = []
var _smoke_mats: Array[StandardMaterial3D] = []
var _smoke_vel: Array[Vector3] = []
var _smoke_age: Array[float] = []
var _smoke_idx := 0
var _model_node: Node3D
var _model_base_pos := Vector3.ZERO
# Viewmodel Firearms (Step 4): rig delegato a FpViewmodel.
var fp_kind: String = ""   # "" = modello OPRA, "pistol" / "shotgun" = rig Firearms
var _fp: FpViewmodel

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
		# Stella a 4 punte (E3): forma grafica leggibile, non sfera segnaposto.
		var verts := PackedVector3Array()
		for i in range(8):
			var a0 := TAU * float(i) / 8.0
			var a1 := TAU * float(i + 1) / 8.0
			var r0 := 0.16 if i % 2 == 0 else 0.045
			var r1 := 0.045 if i % 2 == 0 else 0.16
			verts.append(Vector3.ZERO)
			verts.append(Vector3(cos(a0) * r0, sin(a0) * r0, 0.0))
			verts.append(Vector3(cos(a1) * r1, sin(a1) * r1, 0.0))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		var star := ArrayMesh.new()
		star.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		flash.mesh = star
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color(2.4, 1.7, 0.9)
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.cull_mode = BaseMaterial3D.CULL_DISABLED
		flash.material_override = fm
		flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flash.visible = false
		muzzle.add_child(flash)
	muzzle_flash = muzzle.get_node_or_null("MuzzleFlash") as MeshInstance3D
	if get_node_or_null("ShootSound") == null:
		var sp := AudioStreamPlayer.new()
		sp.name = "ShootSound"
		sp.max_polyphony = 4
		add_child(sp)
	shoot_player = get_node_or_null("ShootSound") as AudioStreamPlayer
	if get_node_or_null("ManipSound") == null:
		var mp := AudioStreamPlayer.new()
		mp.name = "ManipSound"
		mp.bus = GameSettings.BUS_SFX
		mp.volume_db = -9.0
		add_child(mp)
	manip_player = get_node_or_null("ManipSound") as AudioStreamPlayer


func _setup_muzzle_light() -> void:
	if muzzle == null:
		return
	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = NoirTokens.muzzle()
	muzzle_light.light_energy = 3.2
	muzzle_light.omni_range = 7.0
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
	_model_node = model
	if fp_kind != "":
		model.visible = false
		_model_base_pos = model.position
		_start_fp_viewmodel()
		return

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
		if not melee:
			_build_fallback_model(model)
			if muzzle != null:
				muzzle.position = Vector3(0.0, 0.055, -0.19)
	_model_base_pos = _model_node.position
	if melee:
		_build_fists_model(_model_node)
	else:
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
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.07, 0.18)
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


# Pugni in prima persona (nessun modello esterno): due mani chiuse in basso,
# avambracci che escono dallo schermo. Coordinate camera: +X destra, +Y su.
func _build_fists_model(model: Node3D) -> void:
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.74, 0.48, 0.32)
	skin.roughness = 1.0
	var sleeve := StandardMaterial3D.new()
	sleeve.albedo_color = Color(0.075, 0.105, 0.105)
	sleeve.roughness = 0.98
	for side in [1.0, -1.0]:
		var fist := Node3D.new()
		fist.name = "FistR" if side > 0.0 else "FistL"
		fist.scale = Vector3.ONE * 1.55
		fist.position = Vector3(0.34 * side, -0.31, -0.42)
		fist.rotation_degrees = Vector3(-14.0, -18.0 * side, -10.0 * side)
		model.add_child(fist)
		var palm := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.095, 0.10, 0.085)
		palm.mesh = pm
		palm.material_override = skin
		fist.add_child(palm)
		for i in range(4):
			var finger := MeshInstance3D.new()
			var fm := CapsuleMesh.new()
			fm.radius = 0.018
			fm.height = 0.07
			finger.mesh = fm
			finger.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			finger.position = Vector3(-0.034 + float(i) * 0.023, 0.042, -0.028)
			finger.material_override = skin
			fist.add_child(finger)
		var thumb := MeshInstance3D.new()
		var tm := CapsuleMesh.new()
		tm.radius = 0.02
		tm.height = 0.065
		thumb.mesh = tm
		thumb.rotation_degrees = Vector3(65.0, 0.0, 20.0 * side)
		thumb.position = Vector3(-0.058 * side, 0.0, -0.03)
		thumb.material_override = skin
		fist.add_child(thumb)
		var arm := MeshInstance3D.new()
		var am := CapsuleMesh.new()
		am.radius = 0.045
		am.height = 0.34
		arm.mesh = am
		arm.position = Vector3(0.02 * side, -0.16, 0.10)
		arm.rotation_degrees = Vector3(-24.0, 0.0, -14.0 * side)
		arm.material_override = sleeve
		fist.add_child(arm)


# --- Munizioni -------------------------------------------------------------

func enable_fp_viewmodel(kind: String) -> void:
	fp_kind = kind
	if _model_node != null:
		_model_node.visible = false
		var grip := get_node_or_null("GripHand") as Node3D
		if grip != null:
			grip.visible = false
	_start_fp_viewmodel()


func _start_fp_viewmodel() -> void:
	if _fp != null or fp_kind == "":
		return
	var cam := get_parent() as Camera3D
	if cam == null:
		push_warning("Gun: parent non e' una Camera3D, viewmodel Firearms non montato.")
		return
	_fp = FpViewmodel.new()
	cam.add_child(_fp)
	if _fp.setup(fp_kind):
		_fp.set_tint_enabled(WeaponManager.viewmodel_tint_enabled)
		_fp.set_hands_photo2(WeaponManager.hands_photo2_enabled)
		_fp.finished.connect(_on_fp_finished)
		if muzzle != null:
			_fp.align_muzzle(muzzle)


func _on_fp_finished(clip: StringName) -> void:
	var c := String(clip)
	if c == "fire" and fp_kind == "shotgun" and ammo > 0 and _fp != null and _fp.has_clip(&"pump"):
		_fp.play_clip(&"pump", true)
		return
	if c in ["draw", "reload", "inspect", "pump"] and _fp != null:
		_fp.play_clip(&"idle", false)


func play_inspect() -> void:
	if melee or (_fp != null and _fp.blocking):
		return
	if _fp != null:
		_fp.play_clip(&"inspect", true)


func play_reload_anim() -> void:
	if melee or (_fp != null and _fp.blocking):
		return
	if _fp != null:
		_fp.play_clip(&"reload", true)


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
	if _fp != null and is_instance_valid(_fp):
		_fp.visible = visible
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
	# Molla del rinculo: spinta indietro + recupero, mai sotto il riposo.
	var accel := -180.0 * recoil - 22.0 * _recoil_vel
	_recoil_vel += accel * delta
	recoil = clampf(recoil + _recoil_vel * delta, -0.01, 0.085)
	# Sway dello sguardo: l'arma insegue la rotazione con ritardo, come la
	# lanterna del player (stessi segni di player.gd look_vel).
	var lv: Vector2 = player.look_vel
	var sway_target := Vector2(clampf(-lv.x * 0.02, -0.06, 0.06), clampf(lv.y * 0.02, -0.05, 0.05))
	_sway = _sway.lerp(sway_target, minf(1.0, 9.0 * delta))
	aim_k = move_toward(aim_k, 1.0 if player.aiming else 0.0, delta * 9.0)
	# La posa "a bordo schermo" e' impostata dal Player dopo _ready: catturiamola
	# al primo frame fisico, poi in mira l'arma torna dritta al centro.
	if not _rotation_captured:
		_rest_rotation_y = rotation.y
		_rest_rotation_z = rotation.z
		_rotation_captured = true
	var sway_amount := 1.0 - 0.65 * aim_k
	rotation.y = lerpf(_rest_rotation_y, 0.0, aim_k) + _sway.x * 0.6 * sway_amount
	rotation.z = lerpf(_rest_rotation_z, 0.0, aim_k)
	var ads := Vector3(-base_position.x, 0.22, -0.10) * aim_k
	bob_amount *= 1.0 - 0.7 * aim_k
	# Respiro arma: piu' ampio se ferito o in movimento (Fase 7).
	var hp_frac := clampf(float(player.health) / maxf(float(player.max_health), 1.0), 0.0, 1.0)
	var breathe_amp := 0.004 * (1.0 + (1.0 - hp_frac) * 1.6 + float(player.bob_amount) * 0.8)
	var breathe := Vector3(0.0, sin(Time.get_ticks_msec() * 0.0016) * breathe_amp, 0.0) * (1.0 - 0.8 * aim_k)
	draw_offset = move_toward(draw_offset, 0.0, delta * 1.3)
	punch_k = move_toward(punch_k, 0.0, delta * 6.5)
	var punch := Vector3(-0.03, 0.035, -0.16) * punch_k if melee else Vector3.ZERO
	# Il dondolio dell'arma segue lo stesso interruttore del wobble della camera;
	# in piu' sway da sguardo, rinculo a molla, draw offset e dip da ricarica.
	position = base_position + ads + breathe + punch + Vector3(0.0, draw_offset - reload_dip, 0.0) + Vector3(cos(bob_time * 0.5) * 0.012, -absf(sin(bob_time)) * 0.016, 0.0) * bob_amount * player.wobble_strength \
		+ Vector3(_sway.x * 1.4 * sway_amount, _sway.y * 1.2 * sway_amount, recoil)
	rotation.x = recoil * 0.9 + _sway.y * 0.6 * sway_amount + reload_dip * 1.4
	if _fp != null and is_instance_valid(_fp):
		_fp.follow(position - base_position)
	if melee and _model_node != null and is_instance_valid(_model_node):
		# Compensazione FOV per traslazione (mai scala): i pugni (a 0.42 m)
		# si avvicinano/allontanano per restare uguali a schermo a ogni FOV.
		var cam2 := get_parent() as Camera3D
		if cam2 != null:
			var base_fov2 := clampf(float(GameSettings.fov), 40.0, 120.0)
			var k2 := clampf(tan(deg_to_rad(clampf(cam2.fov, 20.0, 150.0) * 0.5)) / tan(deg_to_rad(base_fov2 * 0.5)), 0.6, 1.45)
			_model_node.position.z = 0.42 * (1.0 - 1.0 / k2)
	_update_casings(delta)
	_update_smokes(delta)


func shoot() -> void:
	if cooldown > 0.0:
		return
	if (_fp != null and _fp.blocking) or WeaponManager.survivor_active:
		return
	if not player.try_use_ammo():
		return
	var haze := clampf(float(player.sfaso), 0.0, 1.0)
	var drunk := clampf(float(player.drunkenness), 0.0, 1.0)
	cooldown = fire_rate / ((1.0 + haze * 0.55 + drunk * 0.12) * player.fire_rate_multiplier())

	if not melee:
		if muzzle_flash != null:
			muzzle_flash.visible = true
			muzzle_flash.rotation.z = randf() * TAU
			muzzle_flash.scale = Vector3.ONE * randf_range(0.8, 1.35)
		if muzzle_light != null:
			muzzle_light.visible = true
		flash_time = 0.07
		if _fp != null and _fp.has_clip("fire"):
			_fp.play_clip("fire", false)
		_recoil_vel += 1.9
		player.shot_kick()

	if shoot_player != null and shoot_player.stream != null:
		shoot_player.pitch_scale = randf_range(0.95, 1.07) + float(player.sfaso) * 0.05
		shoot_player.play()

	if melee:
		_punch()
		return

	_eject_casing()
	_spawn_smoke()
	# Rumore dello sparo: stimolo strutturato, chi puo' sentirlo decide da
	# distanza/occlusione. Sorgente = corpo del tiratore, non il viewmodel.
	var noise_pos: Vector3 = player.global_position + Vector3(0.0, 1.2, 0.0)
	var stim := WorldStimulus.make(&"gunshot", noise_pos, 1.0, player.get_instance_id(), 0, ["gunshot", weapon_id])
	WorldStimulus.emit(get_tree(), stim)
	var heat_node := get_tree().get_first_node_in_group("world_heat")
	if heat_node != null and heat_node.has_method("report_noise"):
		heat_node.call("report_noise", noise_pos, 0.3)

	# Il raggio parte dalla camera, cosi' il colpo va dove punta il mirino.
	var from: Vector3 = muzzle.global_position if muzzle != null else global_position
	if ray_cast == null:
		return
	var drunk_spread := deg_to_rad(float(player.drunkenness) * 2.2 + float(player.sfaso) * 1.2)
	var shot_damage := damage + roundi(float(player.sfaso) * 2.0)
	var dir := Vector3(0.0, 0.0, -1.0)
	if drunk_spread > 0.0001:
		dir = Vector3(randf_range(-drunk_spread, drunk_spread), randf_range(-drunk_spread, drunk_spread), -1.0).normalized()
	ray_cast.target_position = dir * max_range
	ray_cast.force_raycast_update()
	var to: Vector3 = ray_cast.global_transform * ray_cast.target_position
	if ray_cast.is_colliding():
		to = ray_cast.get_collision_point()
		var hit = ray_cast.get_collider()
		if hit != null:
			var result := HitResult.new()
			result.position = to
			result.normal = ray_cast.get_collision_normal()
			result.collider = hit
			result.surface = HitSurface.resolve(hit)
			result.damage = shot_damage
			result.attacker = player
			if hit is Enemy:
				PlayerStats.add(&"hits")
				player.ui.hit_marker()
				(hit as Enemy).take_damage(shot_damage, &"pistol")
			elif _is_friendly(hit):
				# Ricochet: rimbalza senza fare male ai personaggi amici.
				_friendly_ricochet(hit as Node3D, to)
			elif hit.has_method("take_damage"):
				hit.take_damage(shot_damage)
			ImpactFeedback.play(get_tree(), result)
	_spawn_bullet(from, to)


var _friendly_hits := {}   # instance_id del personaggio -> colpi ricevuti


# Personaggi amici: il colpo rimbalza, non toglie vita.
func _is_friendly(node: Object) -> bool:
	return node is Player or node is StoryNpc or node is PartyMember or node is Npc


# Rimbalzo su un amico: scintilla visiva, battuta del personaggio e avviso
# periodico "COMPORTATI PULITU..." ogni tre colpi allo stesso personaggio.
func _friendly_ricochet(target: Node3D, at: Vector3) -> void:
	var id := target.get_instance_id()
	_friendly_hits[id] = int(_friendly_hits.get(id, 0)) + 1
	if target.has_method("_bark"):
		target.call("_bark", "friendly")
	elif target.has_method("_speak"):
		target.call("_speak", 1)
	_spawn_ricochet(at)
	if int(_friendly_hits[id]) % 3 == 0:
		UIFeedback.notify_warn("COMPORTATI PULITU...", "friendly_fire")


# Scintilla + rimbalzo del proiettile: sfera luminosa che schizza via e svanisce.
func _spawn_ricochet(at: Vector3) -> void:
	var host := get_tree().current_scene
	if host == null:
		return
	var spark := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.03
	sm.height = 0.06
	spark.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.9, 0.5)
	spark.material_override = mat
	host.add_child(spark)
	spark.global_position = at
	var dir := Vector3(randf_range(-0.6, 0.6), randf_range(0.3, 0.8), randf_range(-0.6, 0.6)).normalized()
	var tw := spark.create_tween().set_parallel(true)
	tw.tween_property(spark, "global_position", at + dir * 1.4, 0.18)
	tw.tween_property(spark, "scale", Vector3.ONE * 0.1, 0.18)
	tw.chain().tween_callback(spark.queue_free)
	var ping := AudioStreamPlayer.new()
	ping.stream = AmbienceSynth.make_one_shot(&"blip")
	ping.bus = GameSettings.BUS_SFX
	ping.pitch_scale = randf_range(1.4, 1.9)
	host.add_child(ping)
	ping.finished.connect(ping.queue_free)
	ping.play()


# Colpo corpo a corpo: cerca il nemico piu' vicino davanti al giocatore.
# Non usiamo il RayCast dell'arma: parte dagli occhi (~0,6 m) e i nemici sono
# piccoli (~0,4 m), quindi il pugno non li prendeva mai.
func _punch() -> void:
	punch_k = 1.0
	play_manipulation(&"whoosh")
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
	var dealt := damage + roundi(float(player.sfaso) * 2.0)
	if target is Enemy:
		PlayerStats.add(&"hits")
		player.ui.hit_marker()
	target.take_damage(dealt, &"fists")
	var result := HitResult.new()
	result.position = target.global_position
	result.normal = Vector3.UP
	result.collider = target
	result.surface = HitSurface.resolve(target)
	result.damage = dealt
	result.attacker = player
	ImpactFeedback.play(get_tree(), result)


# --- Manipolazioni e bossoli -----------------------------------------------

func play_manipulation(action: StringName) -> void:
	if manip_player == null:
		return
	var kind: StringName = &"fists_whoosh" if melee else StringName("pistol_" + String(action))
	manip_player.stream = AmbienceSynth.make_one_shot(kind)
	manip_player.pitch_scale = randf_range(0.94, 1.06)
	manip_player.play()


func play_draw() -> void:
	if melee:
		return
	if _fp != null:
		_fp.play_clip("draw", true)
		play_manipulation(&"draw")
		return
	draw_offset = -0.16
	play_manipulation(&"draw")


func _eject_casing() -> void:
	if melee:
		return
	var host: Node = get_tree().current_scene
	if host == null:
		host = get_tree().root
	if _casings.size() < MAX_CASINGS:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.005
		cm.bottom_radius = 0.005
		cm.height = 0.02
		cm.radial_segments = 6
		mi.mesh = cm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.85, 0.62, 0.2)
		mat.metallic = 0.7
		mat.roughness = 0.35
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		host.add_child(mi)
		_casings.append(mi)
		_casing_vel.append(Vector3.ZERO)
		_casing_age.append(0.0)
		_casing_floor.append(0.0)
	if _casings.is_empty():
		return
	var idx := _casing_idx % _casings.size()
	_casing_idx += 1
	var mi2 := _casings[idx]
	if not is_instance_valid(mi2):
		return
	var from: Vector3 = muzzle.global_position if muzzle != null else global_position
	mi2.global_position = from
	mi2.rotation = Vector3(randf() * TAU, randf() * TAU, 0.0)
	var basis: Basis = player.global_transform.basis if player != null else Basis.IDENTITY
	_casing_vel[idx] = basis * Vector3(randf_range(0.7, 1.1), randf_range(1.3, 1.9), randf_range(-0.2, 0.2))
	_casing_age[idx] = 0.0
	_casing_floor[idx] = from.y - 1.45
	mi2.visible = true


func _update_casings(delta: float) -> void:
	for i in range(_casings.size()):
		var mi := _casings[i]
		if mi == null or not is_instance_valid(mi) or not mi.visible:
			continue
		_casing_age[i] += delta
		if _casing_age[i] > 6.0:
			mi.visible = false
			continue
		var v := _casing_vel[i]
		v.y -= 9.8 * delta
		_casing_vel[i] = v
		var p := mi.global_position + v * delta
		if p.y <= _casing_floor[i]:
			p.y = _casing_floor[i]
			_casing_vel[i] = Vector3.ZERO
		mi.global_position = p
		mi.rotation.x += delta * 9.0





func _spawn_smoke() -> void:
	if melee:
		return
	var host: Node = get_tree().current_scene
	if host == null:
		host = get_tree().root
	if _smokes.size() < MAX_SMOKE:
		var mi := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		mi.mesh = quad
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_texture = _smoke_texture()
		mat.albedo_color = Color(0.75, 0.72, 0.68, 0.22)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		host.add_child(mi)
		_smokes.append(mi)
		_smoke_mats.append(mat)
		_smoke_vel.append(Vector3.ZERO)
		_smoke_age.append(0.0)
	if _smokes.is_empty():
		return
	var idx := _smoke_idx % _smokes.size()
	_smoke_idx += 1
	var mi2 := _smokes[idx]
	if not is_instance_valid(mi2):
		return
	var from: Vector3 = muzzle.global_position if muzzle != null else global_position
	var basis: Basis = player.global_transform.basis if player != null else Basis.IDENTITY
	var fwd := -basis.z
	mi2.global_position = from + fwd * 0.35 + Vector3(0.0, 0.02, 0.0)
	mi2.scale = Vector3.ONE * 0.03
	_smoke_vel[idx] = fwd * randf_range(0.3, 0.6) + Vector3(randf_range(-0.08, 0.08), randf_range(0.15, 0.3), randf_range(-0.08, 0.08))
	_smoke_age[idx] = 0.0
	_smoke_mats[idx].albedo_color.a = 0.22
	mi2.visible = true


func _update_smokes(delta: float) -> void:
	for i in range(_smokes.size()):
		var mi := _smokes[i]
		if mi == null or not is_instance_valid(mi) or not mi.visible:
			continue
		_smoke_age[i] += delta
		var life := 0.65
		if _smoke_age[i] >= life:
			mi.visible = false
			continue
		var v := _smoke_vel[i]
		v = v.move_toward(Vector3(0.0, 0.25, 0.0), delta * 1.5)
		_smoke_vel[i] = v
		mi.global_position += v * delta
		var f := _smoke_age[i] / life
		mi.scale = Vector3.ONE * lerpf(0.03, 0.15, f)
		_smoke_mats[i].albedo_color.a = 0.22 * (1.0 - f)





static var _smoke_tex: GradientTexture2D


static func _smoke_texture() -> GradientTexture2D:
	if _smoke_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.85))
		g.set_color(1, Color(1, 1, 1, 0.0))
		g.add_point(0.55, Color(1, 1, 1, 0.4))
		_smoke_tex = GradientTexture2D.new()
		_smoke_tex.gradient = g
		_smoke_tex.fill = GradientTexture2D.FILL_RADIAL
		_smoke_tex.fill_from = Vector2(0.5, 0.5)
		_smoke_tex.fill_to = Vector2(1.0, 0.5)
		_smoke_tex.width = 64
		_smoke_tex.height = 64
	return _smoke_tex


func _spawn_bullet(from: Vector3, to: Vector3) -> void:
	if bullet_scene == null:
		return
	var bullet := bullet_scene.instantiate()
	var host: Node = get_tree().current_scene
	if host == null:
		host = get_tree().root
	host.add_child(bullet)
	bullet.start(from, to)
