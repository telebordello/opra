class_name Player
extends CharacterBody3D

signal waypoint_reached(world_position: Vector3)

# "speed" e' la velocita' da arena (quella che c'era prima): si attiva con la doppia W.
# "walk_speed" e' il passo normale, molto piu' lento. La transizione e' fluida.
@export var speed: float = 9.0
@export var walk_speed: float = 4.0
const DOUBLE_TAP_WINDOW_MSEC := 320
const SPRINT_BOOST_SECONDS := 20.0
const SPEED_RISE_RATE := 11.0
const SPEED_FALL_RATE := 3.5
@export var jump_velocity: float = 4.4
@export var gravity: float = 15.0
@export var mouse_sensitivity: float = 0.002
@export var max_health: int = 100
@export var max_ammo: int = 30
@export var sprint_multiplier: float = 1.4
@export var crouch_multiplier: float = 0.5

# Feeling FPS ibrido: risposta a terra piu' progressiva e controllata, aria meno permissiva.
# Mantiene la reattivita' arena di OPRA senza lo strafe-jump estremo dei vecchi arena shooter.
const ARENA_GROUND_ACCEL := 22.0
const ARENA_AIR_ACCEL := 6.0
const ARENA_AIR_WISH_CAP := 0.35 # frazione della velocita' desiderata controllabile in aria
const ARENA_GROUND_FRICTION := 8.0
const ARENA_STOP_SPEED := 2.0
const DOOM_LOOK_SMOOTHING := 28.0 # risposta mouse piu' pronta, con un minimo di inerzia
const STRAFE_RUN_BOOST := 1.0    # avanti + laterale insieme e' un po' piu' veloce (strafe-running)
const COYOTE_TIME := 0.10         # si puo' ancora saltare un attimo dopo aver lasciato il bordo
const JUMP_BUFFER := 0.12         # il salto premuto poco prima di atterrare parte comunque
const PAIN_FOV_KICK := 9.0
var coyote_left := 0.0
var jump_buffer_left := 0.0
var last_ground_speed := 0.0   # bunny-hop: conserva lo slancio se salti a terra

# Testi degli eventi (i percorsi degli audio sono in scripts/core/game_paths.gd)
const FIRST_KILL_TEXT := "TXT_FIRST_KILL"
const DRINK_TEXT := "TXT_DRINK"
const THREE_KILLS_TEXT := "TXT_THREE_KILLS"

# Altezze (in unita' locali del Player) per l'accovacciamento
# Posizione della camera in terza persona (dietro e un po' a destra)
const THIRD_PERSON_OFFSET := Vector3(0.4, 0.2, 1.8)
# Campo visivo fisso con il telefono in mano: lo schermo riempie quasi tutta l'altezza e resta leggibile
const PHONE_FOV := 54.0
# Dimensioni fisiche del telefono: ripristinate a quelle della versione "Barbaglio",
# dove il telefono in mano si vedeva meglio.
const PHONE_BODY_SIZE := Vector3(0.145, 0.255, 0.025)
const PHONE_SCREEN_SIZE := Vector2(0.126, 0.225)
const STAND_HEIGHT := 0.8
# Wobble della visuale camminando, come nei primi Doom: cedimento verticale a ogni passo + leggero dondolio laterale
const BOB_VERTICAL := 0.021
const BOB_SWAY := 0.0095
const BOB_RATE := 4.2    # passi piu' o meno frequenti
const BOB_RATE_SPEED := 0.35
const CROUCH_HEIGHT := 0.5
const STAND_CAMERA_Y := 0.72
const CROUCH_CAMERA_Y := 0.44

# --- RESPIRO RETRO': wobble e peso della camera -----------------------------
# Tutto modulabile dall'Inspector: valori gia' tarati per essere "pochini",
# come un vecchio arena shooter che si sente vivo senza ballare da solo.
@export_group("Feel retrò · camera wobble")
@export_range(0.0, 2.0, 0.05) var wobble_strength: float = 1.0          # 1.0 = taratura originale, 0 = spento
@export_range(0.0, 0.03, 0.001) var wobble_step_roll: float = 0.007     # roll alternato a ogni passo (rad)
@export_range(0.0, 0.02, 0.001) var wobble_step_dip: float = 0.006      # tonfo verticale del passo
@export_range(0.0, 5.0, 0.1) var wobble_land_fov: float = 2.0           # schiacciata di FOV all'atterraggio
@export_range(0.0, 0.03, 0.001) var wobble_move_lean: float = 0.010     # inclinazione in accelerazione/frenata (rad)
@export_range(0.0, 0.02, 0.001) var wobble_turn_lean: float = 0.006     # inclinazione nella curva dello sguardo (rad)
@export_group("")

# Viewmodel: braccia rigged del pacchetto PSX (guard_idle = pugni davanti al petto).
# Il polso destro e' portato sull'origine del Gun, cosi' la pistola sta nel pugno.
const ARMS_VIEWMODEL_SCENE := preload("res://assets/packs/psx_arms/arms_rig.glb")
const ARMS_VIEWMODEL_ANIM := &"guard_idle"
const ARMS_VIEWMODEL_SCALE := 0.32   # 1.0 rendeva le braccia (~1.68 unita) enormi davanti alla camera
const ARMS_VIEWMODEL_WRIST := Vector3(-0.227, 1.585, 0.282)   # polso destro nella posa guard_idle

@onready var camera: Camera3D = $Camera3D
@onready var gun: Gun = $Camera3D/Gun
@onready var ui: GameUI = $UI
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var health: int
var ammo: int
var is_dead: bool = false
var story_movement_locked: bool = false
var current_vehicle: Node3D = null   # impostato dal controller veicoli mentre si e' a bordo
var kills: int = 0
var combo_count: int = 0
var combo_until_msec: int = 0
var is_crouching: bool = false
var base_fov: float = 75.0
var capsule: CapsuleShape3D
var ceiling_ray: RayCast3D
var bob_time: float = 0.0
# Stato del wobble: impulsi brevi che si smorzano, non oscillazioni permanenti.
var step_wobble := 0.0
var step_side := 1.0
var move_lean := 0.0
var prev_horizontal_speed := 0.0
# Movimento arena: accelerazione a terra, air-strafing e inerzia in stile Quake/Unreal Tournament.
const LANTERN_REST := Vector3(-0.1, -0.1, -0.9)   # un po' oltre mani e arma: la luce parte da davanti a loro
const LANTERN_NO_LIGHT_LAYER := 1 << 19   # mani e arma stanno su questo livello e la torcia non lo illumina
var look_accum := Vector2.ZERO
var look_vel := Vector2.ZERO
var breath_time := 0.0
var land_dip := 0.0
var pre_slide_vy := 0.0
var was_on_floor := true
var bob_amount: float = 0.0
var next_footstep_phase := PI
var was_moving_for_steps := false
var footstep_player: AudioStreamPlayer
var shake: float = 0.0
var model: Node3D
var model_skin: int = -1
var third_person: bool = false   # legacy: sempre false, prima persona obbligatoria
var camera_target_y: float = 0.72
var weapons: Array[Gun] = []
var weapon_index: int = 0
# Mani e armi sono modelli SEPARATI: le braccia rigged stanno qui, sotto la camera,
# mentre ogni Gun contiene solo il proprio modello (mai braccia o mani).
var hands_root: Node3D
var hands_anim_player: AnimationPlayer
var hands_punch_tween: Tween
var hands_punching := false
var _punch_side := false
var hands_drinking := false
# MO / TE: gesti eseguiti dalle sole mani, senza modello d'arma.
var gesture_active := false
var gesture_timer: SceneTreeTimer
var _saved_weapon_visibility: Array[bool] = []
const HANDS_UNARMED_POS := Vector3(0.0, -0.20, -0.30)  # mani al centro, non decentrate
# Viewmodel in prima persona: pistola appena sotto/destra del mirino, non piu'
# piantata nell'angolo. Il polso delle braccia rigged viene allineato
# all'impugnatura in _sync_hands_viewmodel(), cosi' arma e mani restano insieme.
const PISTOL_SIDE_POS := Vector3(0.16, -0.20, -0.42)
const PISTOL_SIDE_YAW := 6.0
const PISTOL_SIDE_ROLL := 4.0
var zoomed := false   # DA TENERE PREMUTO (Z), non piu' toggle
var current_move_speed: float = 4.0
var dash_until_msec: int = 0
var last_forward_press_msec: int = -10000
var look_back_t := 0.0  # 0 = avanti, 1 = guarda indietro (tasto B / pulsante touch dedicato)
var phone_out := false
var gun_equipped := false
var phone_tween: Tween
var phone_view: SubViewport
var phone_ui: PhoneUI
var radio: RadioPlayer
var phone_screen: MeshInstance3D
var phone_screen_mat: StandardMaterial3D
var phone_beep: AudioStreamPlayer
var phone_clock: Label
var phone_base_time_scale := 1.0
var sway_time := 0.0
var beer_prop: Node3D
var phone_prop: Node3D
var money: float = 20.0
var drunkenness: float = 0.0
# Dopo aver bevuto (E) si spara piu' in fretta per qualche secondo
const RAPID_FIRE_SECONDS := 8.0
const RAPID_FIRE_FACTOR := 2.2
var rapid_fire_until_msec := 0
var last_damage_msec := -100000
const REGEN_DELAY_MSEC := 8000     # senza subire danni per 8 s si recupera un po' di fiato
const REGEN_PER_SECOND := 1.5
const REGEN_CAP := 0.7             # la rigenerazione si ferma al 70% della vita
var _regen_buffer := 0.0
var aiming := false   # tasto destro: mira nella pistola
var sfaso: float = 0.0
var cigarette_prop: Node3D
# Attacchi alle ossa del rig PSX: i prop seguono davvero la mano animata.
var _hand_attach_r: BoneAttachment3D
var _hand_attach_l: BoneAttachment3D
var action_tween: Tween
var beer_tween: Tween
var _hitstop_tween: Tween
var lantern   # FlickerSpot (scripts/effects/flicker_spot.gd)
var lantern_on := true
var stagger_time := 0.0
var lurch := Vector3.ZERO
var lurch_timer := 2.0
var reloading := false
var rage_timer := 0.0
var rage_level := 0.0
var rage_action_timer := 2.0
var last_sfaso := 0.0
var touch_mode := false
var touch_ui: TouchControls
# Mappa: segnaposto scelto dal giocatore (sulla mappa a schermo intero con il tasto M)
var has_waypoint := false
var map_waypoint := Vector3.ZERO
var map_ui: FullMap
var mission_beacon: MissionBeacon
const WAYPOINT_ARRIVE_M := 3.0


func capture_save_state() -> Dictionary:
	# Non salvare mai posizioni impazzite (una fisica esplosa potrebbe corrompere
	# il salvataggio e far partire il gioco sotto la mappa a ogni avvio).
	var pos := global_position
	if not _sane_position(pos):
		pos = Vector3(0.0, 0.05, 38.0)
	var vel := velocity
	if not _sane_position(vel) or vel.length() > 200.0:
		vel = Vector3.ZERO
	return {
		"position": [pos.x, pos.y, pos.z],
		"rotation": [rotation.x, rotation.y, rotation.z],
		"velocity": [vel.x, vel.y, vel.z],
		"camera_rotation": [camera.rotation.x, camera.rotation.y, camera.rotation.z],
		"health": health,
		"ammo": ammo,
		"kills": kills,
		"money": money,
		"drunkenness": drunkenness,
		"sfaso": sfaso,
		"weapon_index": weapon_index,
		"weapon_ammo": _serialize_weapon_ammo(),
		"inventory": Inventory.serialize(),
		"has_waypoint": has_waypoint,
		"waypoint": [map_waypoint.x, map_waypoint.y, map_waypoint.z]
	}


func _sane_position(v: Vector3) -> bool:
	return absf(v.x) < 2000.0 and absf(v.y) < 100.0 and absf(v.z) < 2000.0


func _serialize_weapon_ammo() -> Dictionary:
	var out := {}
	for w in weapons:
		out[w.weapon_id] = w.ammo
	return out


func restore_save_state(data: Dictionary) -> void:
	var position_value: Variant = data.get("position", [])
	if position_value is Array and position_value.size() >= 3:
		var saved_pos := Vector3(float(position_value[0]), float(position_value[1]), float(position_value[2]))
		if _sane_position(saved_pos):
			global_position = saved_pos
		else:
			push_warning("Player: posizione salvata non valida, uso lo spawn iniziale.")
			global_position = Vector3(0.0, 0.05, 38.0)
	var rotation_value: Variant = data.get("rotation", [])
	if rotation_value is Array and rotation_value.size() >= 3:
		rotation = Vector3(float(rotation_value[0]), float(rotation_value[1]), float(rotation_value[2]))
	var velocity_value: Variant = data.get("velocity", [])
	if velocity_value is Array and velocity_value.size() >= 3:
		var saved_vel := Vector3(float(velocity_value[0]), float(velocity_value[1]), float(velocity_value[2]))
		velocity = saved_vel if _sane_position(saved_vel) and saved_vel.length() < 200.0 else Vector3.ZERO
	else:
		velocity = Vector3.ZERO
	var camera_value: Variant = data.get("camera_rotation", [])
	if camera_value is Array and camera_value.size() >= 3:
		camera.rotation = Vector3(float(camera_value[0]), float(camera_value[1]), float(camera_value[2]))
	health = clampi(int(data.get("health", max_health)), 1, max_health)
	ammo = clampi(int(data.get("ammo", max_ammo)), 0, max_ammo)
	kills = maxi(0, int(data.get("kills", 0)))
	money = maxf(0.0, float(data.get("money", 20.0)))
	drunkenness = clampf(float(data.get("drunkenness", 0.0)), 0.0, 1.0)
	sfaso = clampf(float(data.get("sfaso", 0.0)), 0.0, 1.0)
	is_dead = false
	story_movement_locked = false
	phone_locked = false
	phone_out = false
	var waypoint_value: Variant = data.get("waypoint", [])
	if waypoint_value is Array and waypoint_value.size() >= 3:
		map_waypoint = Vector3(float(waypoint_value[0]), float(waypoint_value[1]), float(waypoint_value[2]))
	has_waypoint = bool(data.get("has_waypoint", false))
	if has_waypoint:
		_ensure_beacon()
		if is_instance_valid(mission_beacon):
			mission_beacon.global_position = map_waypoint
			mission_beacon.visible = true
	Inventory.deserialize(data.get("inventory", {}))
	var saved_ammo: Variant = data.get("weapon_ammo", {})
	if saved_ammo is Dictionary:
		for w in weapons:
			if saved_ammo.has(w.weapon_id):
				w.setup_ammo(int(saved_ammo[w.weapon_id]))
	var saved_index := int(data.get("weapon_index", 1))
	# Nei salvataggi vecchi l'indice 0 era il Diocaner; ora 0 sono le mani nude.
	if not data.has("weapon_ammo") and saved_index == 0:
		saved_index = 1
	select_weapon(saved_index)
	ui.update_health(health, max_health)
	ui.update_ammo(ammo, max_ammo)
	ui.update_kills(kills)
	ui.update_vitals(money, drunkenness, sfaso)


func _ready() -> void:
	_setup_input_actions()
	add_to_group("player")
	touch_mode = TouchControls.is_mobile()
	if touch_mode:
		var touch := TouchControls.new()
		touch.player = self
		touch_ui = touch
		add_child(touch)
	health = max_health
	ammo = max_ammo
	current_move_speed = walk_speed
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ui.update_health(health, max_health)
	ui.update_ammo(ammo, max_ammo)
	ui.update_kills(kills)
	base_fov = GameSettings.fov
	camera.fov = base_fov
	GameSettings.settings_changed.connect(_refresh_model)
	_refresh_model()
	_setup_weapons()
	_setup_minimap()
	_setup_phone()
	# Il rig va creato PRIMA dei prop: bottiglia, sigaretta e telefono si agganciano
	# alle osse hand.R / hand.L, che altrimenti non esisterebbero ancora.
	_setup_viewmodel_hands()
	_setup_beer()
	_setup_cigarette()
	_setup_ambient_dust()
	_setup_footsteps()

	# Copia della capsula: cosi' accovacciarsi non modifica la risorsa condivisa della scena
	capsule = (collision_shape.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
	collision_shape.shape = capsule

	# Raggio verso l'alto: impedisce di rialzarsi sotto un soffitto basso
	ceiling_ray = RayCast3D.new()
	ceiling_ray.position = Vector3(0.0, CROUCH_HEIGHT - 0.05, 0.0)
	ceiling_ray.target_position = Vector3(0.0, STAND_HEIGHT - CROUCH_HEIGHT + 0.1, 0.0)
	add_child(ceiling_ray)

	# Lanterna: luce calda e tremolante che segue lo sguardo
	lantern = preload("res://scripts/effects/flicker_spot.gd").new()
	lantern.light_color = GameStyle.EMBER
	lantern.base_energy = 1.3
	lantern.flicker_amount = 0.3
	lantern.spot_range = 14.0
	lantern.spot_angle = 34.0
	lantern.spot_angle_attenuation = 1.6
	lantern.light_cull_mask = 0xFFFFFFFF ^ LANTERN_NO_LIGHT_LAYER
	lantern.position = LANTERN_REST
	camera.add_child(lantern)
	# Nota: Camera3D.cull_mask di default e' 1048575 = tutti i layer 1..20,
	# quindi arma/mani (layer 20) e HorizonGlitch (layer 19) sono gia' visibili.
	_exclude_viewmodel_from_lantern()
	get_tree().process_frame.connect(_exclude_viewmodel_from_lantern, CONNECT_ONE_SHOT)   # anche cio' che compare dopo



# Pulviscolo discreto vicino al cono della torcia: dà profondità agli spazi bui.
func _setup_ambient_dust() -> void:
	var particles := GPUParticles3D.new()
	particles.name = "AmbientDust"
	particles.amount = 28
	particles.lifetime = 9.0
	particles.preprocess = 5.0
	particles.explosiveness = 0.0
	particles.local_coords = false
	particles.position = Vector3(0.0, 1.35, 0.0)
	particles.emitting = true

	var process_material := ParticleProcessMaterial.new()
	process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process_material.emission_box_extents = Vector3(2.8, 1.8, 3.5)
	process_material.direction = Vector3(0.0, 0.0, 0.0)
	process_material.spread = 180.0
	process_material.initial_velocity_min = 0.012
	process_material.initial_velocity_max = 0.045
	process_material.gravity = Vector3(0.0, -0.004, 0.0)
	process_material.scale_min = 0.35
	process_material.scale_max = 0.8
	process_material.color = Color(0.78, 0.72, 0.58, 0.22)
	particles.process_material = process_material

	var mote := QuadMesh.new()
	mote.size = Vector2(0.018, 0.018)
	var mote_material := StandardMaterial3D.new()
	mote_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mote_material.albedo_color = Color(0.82, 0.76, 0.64, 0.20)
	mote_material.emission_enabled = true
	mote_material.emission = Color(0.24, 0.19, 0.11)
	mote.material = mote_material
	particles.draw_pass_1 = mote
	add_child(particles)


# Mani, arma e oggetti in mano non ricevono la luce della torcia (niente riflessi sull'arma)
func _exclude_viewmodel_from_lantern() -> void:
	for n in camera.find_children("*", "VisualInstance3D", true, false):
		if n is Light3D:
			continue
		(n as VisualInstance3D).layers = LANTERN_NO_LIGHT_LAYER


# beer_prop/cigarette_prop sono Node3D: "layers" va impostato sulle mesh figlie.
func _set_viewmodel_layers(root: Node3D, layer: int) -> void:
	if root == null:
		return
	for n in root.find_children("*", "VisualInstance3D", true, false):
		(n as VisualInstance3D).layers = layer


# Tasto T: accende/spegne la torcia. La dissolvenza e' gestita da FlickerSpot,
# cosi' anche se LightingFX aggiorna l'energia in base al buio lo stato resta.
func toggle_lantern() -> void:
	if lantern == null or not is_instance_valid(lantern):
		return
	lantern_on = not lantern_on
	lantern.enabled = lantern_on
	if ui != null:
		ui.show_subtle("TORCIA " + ("ON" if lantern_on else "OFF"), 1.2)


# Sguardo con un filo di inerzia e lanterna che oscilla e ritarda rispetto alla testa
func _process(delta: float) -> void:
	_sync_hands_viewmodel(delta)
	if is_dead or phone_out:
		look_accum = Vector2.ZERO
		return
	var step := look_accum * minf(1.0, DOOM_LOOK_SMOOTHING * delta)
	look_accum -= step
	rotate_y(-step.x)
	camera.rotation.x = clampf(camera.rotation.x - step.y, -1.5, 1.5)
	look_vel = look_vel.lerp(step / maxf(delta, 0.001), minf(1.0, 10.0 * delta))
	var target := LANTERN_REST
	target += Vector3(clampf(-look_vel.x * 0.02, -0.06, 0.06), clampf(look_vel.y * 0.02, -0.05, 0.05), 0.0)
	target += Vector3(cos(bob_time * 0.5) * 0.018, sin(bob_time) * 0.014, 0.0) * bob_amount
	target.y += sin(breath_time) * 0.004
	lantern.position = lantern.position.lerp(target, minf(1.0, 5.0 * delta))


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if story_movement_locked:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		return

	# Velocita' fluida: doppia W -> 20 s da arena, poi rientro graduale al passo.
	var boosting := Time.get_ticks_msec() < dash_until_msec and not phone_out
	var speed_target := speed if boosting else walk_speed
	var speed_rate := SPEED_RISE_RATE if boosting else SPEED_FALL_RATE
	current_move_speed = move_toward(current_move_speed, speed_target, speed_rate * delta)

	# Gravita'
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Salto, con coyote time e buffer: i comandi non vanno mai persi per un fotogramma
	coyote_left = COYOTE_TIME if is_on_floor() else maxf(0.0, coyote_left - delta)
	if is_on_floor():
		last_ground_speed = Vector2(velocity.x, velocity.z).length()
	jump_buffer_left = JUMP_BUFFER if Input.is_action_just_pressed("jump") or (Input.is_action_pressed("jump") and is_on_floor()) else maxf(0.0, jump_buffer_left - delta)
	if jump_buffer_left > 0.0 and coyote_left > 0.0 and not phone_out:
		velocity.y = jump_velocity
		# Bunny-hop: se salti mentre corri, non disperdere lo slancio a terra.
		if last_ground_speed > speed:
			var flat := Vector2(velocity.x, velocity.z)
			if flat.length() > 0.1:
				flat = flat.normalized() * minf(last_ground_speed, speed * 1.6)
				velocity.x = flat.x
				velocity.z = flat.y
		coyote_left = 0.0
		jump_buffer_left = 0.0

	_update_crouch(delta)
	_update_camera(delta)

	# Movimento
	var input_dir := Vector2.ZERO if phone_out else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_update_stagger(delta)
	# Ebbrezza: il corpo ondeggia piano a destra e sinistra, ma la direzione resta tua
	var drift := _stagger_drift()
	if not phone_out and drunkenness > 0.05:
		input_dir = (input_dir + drift).limit_length(1.0)
	# Sfaso = frenesia moderata: piu' sei sfasato, un po' piu' veloce
	var current_speed := _get_move_speed(input_dir) * lerpf(1.0, 0.96, _drunk_k()) * (1.0 + sfaso * 0.22)
	# Quando si corre il campo visivo si allarga un po'
	base_fov = GameSettings.fov
	var target_fov := (base_fov * 0.58) if zoomed else (base_fov * 0.78) if aiming else base_fov + (3.0 if current_speed > speed else 0.0) * 2.0 + _drunk_k() * 1.5 + sfaso * 4.0 - rage_level * 3.0
	if not phone_out:
		camera.fov = lerpf(camera.fov, target_fov, minf(1.0, 6.5 * delta))  # col telefono il fov e' bloccato (tween)
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	# Strafe-running alla Doom: in diagonale (avanti + laterale) si e' un po' piu' veloci
	if absf(input_dir.x) > 0.5 and input_dir.y < -0.5 and not is_crouching:
		current_speed *= STRAFE_RUN_BOOST
	# Fisica arena: attrito a terra, accelerazione Quake in aria e inerzia conservata.
	# Cambiare direzione non azzera la velocita': lo strafe-jump permette di costruirla.
	if is_on_floor():
		_apply_arena_ground_friction(delta)
	_apply_arena_acceleration(direction, current_speed, delta)
	# Spintarelle improvvise da ubriaco (inciampi)
	velocity.x += lurch.x
	velocity.z += lurch.z
	lurch = lurch.lerp(Vector3.ZERO, minf(1.0, 12.0 * delta))

	var before := global_position
	var impact_speed := Vector2(velocity.x, velocity.z).length()
	pre_slide_vy = velocity.y
	move_and_slide()
	# Un urto contro un muro restituisce un piccolo colpo alla visuale: feedback fisico, non una scossa arcade.
	if impact_speed > 3.0:
		for collision_index in range(get_slide_collision_count()):
			var collision := get_slide_collision(collision_index)
			if absf(collision.get_normal().y) < 0.35:
				shake = maxf(shake, clampf((impact_speed - 2.5) * 0.012, 0.025, 0.09))
				break
	PlayerStats.add(&"distance", Vector2(global_position.x - before.x, global_position.z - before.z).length())
	_update_bob(delta)
	_animate_model(delta)

	# Sparo (tieni premuto per fuoco automatico) e ricarica
	if gun_equipped and not phone_out and Input.is_action_pressed("shoot") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var active := current_weapon()
		if active != null:
			active.shoot()
	if not phone_out and Input.is_action_just_pressed("reload"):
		reload()
	if not phone_out and Input.is_action_just_pressed("drink"):
		drink()
	if not phone_out and Input.is_action_just_pressed("smoke"):
		smoke()
	# MO / TE: animazioni delle mani (ex armi rimosse), mostrate a schermo.
	if not phone_out:
		if Input.is_action_just_pressed("mo"):
			play_hand_gesture("grab_L", "MO")
		if Input.is_action_just_pressed("te"):
			play_hand_gesture("push_R", "TE")
	_regen_health(delta)
	drunkenness = maxf(0.0, drunkenness - delta * 0.012)
	sfaso = maxf(0.0, sfaso - delta * 0.006)
	_update_rage(delta)
	_check_waypoint()
	PlayerStats.record_max(&"max_sfaso", sfaso)
	PlayerStats.record_max(&"max_drunk", drunkenness)
	ui.update_vitals(money, drunkenness, sfaso)
	# Terza persona rimossa: il gioco e' sempre in prima persona. V non fa piu' nulla.
	# Mirino: solo con il tasto destro del mouse premuto (sempre visibile su touch)
	aiming = not phone_out and not touch_mode and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	ui.set_aiming(not phone_out and (touch_mode or aiming))
	# Zoom in modalità HOLD: lo tieni premuto per ingrandire, lo rilasci e torna indietro.
	zoomed = Input.is_action_pressed("zoom") and not phone_out


func _apply_arena_ground_friction(delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var current_speed := horizontal.length()
	if current_speed <= 0.001:
		return
	var control := maxf(current_speed, ARENA_STOP_SPEED)
	var drop := control * ARENA_GROUND_FRICTION * delta
	var next_speed := maxf(0.0, current_speed - drop)
	if next_speed < current_speed:
		horizontal *= next_speed / current_speed
		velocity.x = horizontal.x
		velocity.z = horizontal.z


func _apply_arena_acceleration(wish_dir: Vector3, wish_speed: float, delta: float) -> void:
	if wish_dir == Vector3.ZERO or wish_speed <= 0.0:
		return
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var air_control := not is_on_floor()
	var capped_wish_speed := wish_speed * ARENA_AIR_WISH_CAP if air_control else wish_speed
	var current_speed_in_direction := horizontal.dot(wish_dir)
	var add_speed := capped_wish_speed - current_speed_in_direction
	if add_speed <= 0.0:
		return
	var acceleration := ARENA_AIR_ACCEL if air_control else ARENA_GROUND_ACCEL
	var acceleration_speed := acceleration * capped_wish_speed * delta
	if air_control:
		acceleration_speed = minf(acceleration_speed, add_speed)
	else:
		acceleration_speed = minf(acceleration_speed, add_speed)
	horizontal += wish_dir * acceleration_speed
	velocity.x = horizontal.x
	velocity.z = horizontal.z


# Se la finestra perde il focus (alt-tab) il mouse viene liberato: niente puntatore intrappolato
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not is_dead and not touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	# Doppia W (o doppio tocco avanti): 20 secondi di velocita' da arena.
	if event.is_action_pressed("move_forward") and not (event is InputEventKey and event.echo) \
		and not is_dead and not phone_out and not get_tree().paused:
		var now := Time.get_ticks_msec()
		if now - last_forward_press_msec <= DOUBLE_TAP_WINDOW_MSEC:
			dash_until_msec = now + int(SPRINT_BOOST_SECONDS * 1000.0)
			if ui != null:
				ui.show_subtle("VELOCITÀ ARENA · 20s", 1.4, GameStyle.OCRA)
		last_forward_press_msec = now
	# Comandi del telefono (nuovi): FRECCIA SU lo tira fuori, FRECCIA GIU' lo rimette
	# in tasca. Il blocco del movimento durante una missione non deve disabilitare
	# il telefono: toggle_phone() gestisce gia' phone_locked quando una sequenza
	# richiede che il telefono resti aperto.
	if event is InputEventKey and event.pressed and not event.echo and not is_dead and not get_tree().paused:
		if event.keycode == KEY_UP and not phone_out and not story_movement_locked:
			toggle_phone()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_DOWN and phone_out:
			toggle_phone()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_T and not phone_out:
			toggle_lantern()
			get_viewport().set_input_as_handled()
			return
	# M (o pulsante touch): apre/chiude la mappa a schermo intero (atlas di paese /
	# diner / distributore). La mappa mette in pausa il gioco, quindi va gestita da
	# evento: in _process non si riceverebbe piu' il tasto una volta aperta.
	# is_action_pressed copre sia KEY_M sia l'Input.action_press del touch.
	if event.is_action_pressed("map") and not is_dead and not phone_out and map_ui != null:
		if map_ui.is_open or not get_tree().paused:
			map_ui.toggle()
			get_viewport().set_input_as_handled()
			return
	# Invio: entra/esce dalla modalita' combattimento (mostra o nasconde l'arma).
	# Da evento, cosi' non va perso quando il tempo e' rallentato dal telefono.
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ENTER:
		if not is_dead and not story_movement_locked and not phone_out:
			gun_equipped = not gun_equipped
			_refresh_model_visibility()
			_apply_hands_pose()  # mani visibili solo a mani nude: ripristina la posa "relax"
			var w := current_weapon()
			ui.set_ammo_visible(gun_equipped and w != null and not w.melee)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.pressed and not is_dead and not phone_out:
		# Rotellina: scorre le armi dell'inventario (le mani nude sono sempre la prima).
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cycle_weapon(-1)
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cycle_weapon(1)
			get_viewport().set_input_as_handled()
			return
	if phone_out and (event is InputEventMouseMotion or event is InputEventMouseButton):
		_phone_forward(event)
		return
	if touch_mode and event is InputEventMouseMotion:
		return  # su Android lo sguardo arriva dal touch, non dal mouse emulato
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not phone_out:
		var sensitivity := mouse_sensitivity * GameSettings.mouse_sensitivity_scale
		look_accum += event.relative * sensitivity  # applicato con un po' di inerzia in _process
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not is_dead and not phone_out:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED



# Sguardo da touch (chiamata da TouchControls): rel e' gia' scalato
func touch_look(rel: Vector2) -> void:
	# In auto e' il veicolo a guidare la camera: qui ruotare il Player creerebbe
	# un jitter di un frame e uno sguardo che non risponde.
	if phone_out or is_dead or current_vehicle != null:
		return
	var k := GameSettings.mouse_sensitivity_scale
	rotate_y(-rel.x * k)
	camera.rotation.x = clampf(camera.rotation.x - rel.y * k, -1.5, 1.5)


func _setup_minimap() -> void:
	var map := MiniMap.new()
	map.player = self
	var ins := TouchControls.safe_insets(get_viewport().get_visible_rect().size)
	map.position = Vector2(36.0 + ins.x, 36.0 + ins.y)
	ui.add_child(map)
	# Mappa a schermo intero (tasto M), sopra l'HUD e sotto il menu di pausa
	map_ui = FullMap.new()
	map_ui.player = self
	ui.add_child(map_ui)


func set_waypoint(world: Vector3) -> void:
	has_waypoint = true
	map_waypoint = world
	_ensure_beacon()
	if is_instance_valid(mission_beacon):
		mission_beacon.global_position = world
		mission_beacon.visible = true


func clear_waypoint(arrived: bool = false) -> void:
	if not has_waypoint:
		return
	has_waypoint = false
	if is_instance_valid(mission_beacon):
		mission_beacon.visible = false
	if arrived:
		ui.show_subtle("MAP_ARRIVED", 3.0)


# Il faro vive nel mondo, non sotto al player (altrimenti si muoverebbe con lui).
func _ensure_beacon() -> void:
	if is_instance_valid(mission_beacon):
		return
	mission_beacon = MissionBeacon.new()
	mission_beacon.name = "MissionBeacon"
	var world: Node = get_tree().get_first_node_in_group("game_world")
	if world == null:
		world = get_tree().current_scene
	if world == null:
		world = get_tree().root
	world.add_child(mission_beacon)
	mission_beacon.global_position = map_waypoint


# Arrivato al segnaposto: sparisce con una frase sussurrata sull'HUD
func _check_waypoint() -> void:
	if not has_waypoint:
		return
	var d := Vector2(global_position.x - map_waypoint.x, global_position.z - map_waypoint.z).length()
	if d < WAYPOINT_ARRIVE_M:
		var reached_position: Vector3 = map_waypoint
		waypoint_reached.emit(reached_position)
		clear_waypoint(true)


func _setup_weapons() -> void:
	# Le mani nude sono la prima "arma": non hanno un modello propio, usano solo
	# il viewmodel delle mani in player.gd (modelli SEMPRE separati).
	var fists := Gun.new()
	fists.weapon_id = "mani_nude"
	fists.display_name = "MANI NUDE"
	fists.melee = true
	fists.model_path = ""
	fists.damage = 18
	fists.fire_rate = 0.42
	fists.max_range = 2.2
	fists.mag_size = 0
	fists.name = "ManiNude"
	camera.add_child(fists)
	fists.base_position = HANDS_UNARMED_POS
	fists.position = HANDS_UNARMED_POS

	# Il Diocaner e' il Gun del .tscn: modello e texture sono quelli caricati da
	# assets/packs/malorian (Malorian.fbx + Textures/*.png) in Gun._ready().
	gun.name = "Diocaner"
	gun.weapon_id = "diocaner"
	gun.display_name = "DIOCANER"
	gun.mag_size = max_ammo
	gun.setup_ammo(max_ammo)
	# Viewmodel in stile FPS: pistola ancorata all'angolo in basso a destra,
	# inclinata verso il centro (yaw) e con la canna che sale a sinistra (roll).
	gun.base_position = PISTOL_SIDE_POS
	gun.position = PISTOL_SIDE_POS
	gun.rotation.y = deg_to_rad(PISTOL_SIDE_YAW)
	gun.rotation.z = deg_to_rad(PISTOL_SIDE_ROLL)

	# Il fucile a canna liscia: sei pallettoni, utili nelle mischie ravvicinate.
	# Usa lo stesso viewmodel delle mani (nessun modello dedicato) come le mani nude.
	var shotgun := Gun.new()
	shotgun.weapon_id = "fucile"
	shotgun.display_name = "FUCILE A CANNA LISCIA"
	shotgun.damage = 9
	shotgun.fire_rate = 0.85
	shotgun.max_range = 14.0
	shotgun.pellets = 6
	shotgun.spread_deg = 7.0
	shotgun.mag_size = 6
	shotgun.melee = false
	shotgun.model_path = ""
	shotgun.name = "Fucile"
	camera.add_child(shotgun)
	shotgun.base_position = PISTOL_SIDE_POS
	shotgun.position = PISTOL_SIDE_POS
	shotgun.setup_ammo(shotgun.mag_size)

	weapons = [fists, gun, shotgun]

	gun_equipped = false
	select_weapon(1)


func current_weapon() -> Gun:
	if weapons.is_empty():
		return null
	return weapons[clampi(weapon_index, 0, weapons.size() - 1)]


# Usato dai veicoli e dalle sequenze: nasconde/mostra il viewmodel (armi + mani).
func set_viewmodel_visible(value: bool) -> void:
	if not value:
		for w in weapons:
			w.visible = false
		if hands_root != null:
			hands_root.visible = false
		return
	_refresh_model_visibility()


func is_viewmodel_visible() -> bool:
	var w := current_weapon()
	return w != null and w.visible


func refill_current_weapon() -> void:
	var w := current_weapon()
	if w != null:
		w.refill_ammo()
		ammo = w.ammo
		max_ammo = w.mag_size
		ui.update_ammo(ammo, max_ammo, w.melee)


func weapon_by_id(id: String) -> Gun:
	for w in weapons:
		if w.weapon_id == id:
			return w
	return null


# Rotellina del mouse: scorre solo le armi che sono nell'inventario.
func cycle_weapon(direction: int) -> void:
	if is_dead or phone_out or story_movement_locked:
		return
	var owned: Array[String] = Inventory.weapon_ids()
	var current := current_weapon()
	var current_id := current.weapon_id if current != null else "mani_nude"
	var idx := owned.find(current_id)
	if idx < 0:
		idx = 0
	else:
		idx = wrapi(idx + direction, 0, owned.size())
	equip_weapon_id(owned[idx])


func equip_weapon_id(id: String) -> void:
	var w := weapon_by_id(id)
	if w == null or (id != "mani_nude" and not Inventory.has(id)):
		return
	var index := weapons.find(w)
	if index < 0:
		return
	select_weapon(index)
	if ui != null:
		ui.show_subtle(w.display_name, 1.4)


func select_weapon(index: int) -> void:
	if weapons.is_empty():
		return
	weapon_index = clampi(index, 0, weapons.size() - 1)
	var selected: Gun = weapons[weapon_index]
	for i in range(weapons.size()):
		var w: Gun = weapons[i]
		w.visible = gun_equipped and i == weapon_index and not third_person and not phone_out and not w.melee
	var target: Vector3 = selected.base_position
	selected.position = target + Vector3(0.0, -0.12, 0.0)
	var tween := create_tween()
	tween.tween_property(selected, "position", target, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	ammo = selected.ammo
	max_ammo = selected.mag_size
	ui.set_reticle_wide(selected.pellets > 1)
	if ui.has_method("update_weapon"):
		ui.update_weapon(selected.display_name, selected.melee)
	ui.update_ammo(ammo, max_ammo, selected.melee)
	ui.set_ammo_visible(gun_equipped and not phone_out and not selected.melee)
	_apply_hands_pose()


func _reveal_phone_screen() -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	if is_instance_valid(phone_screen):
		phone_screen.visible = true


func _setup_phone() -> void:
	# Lo schermo del telefono e' un SubViewport: la UI vive li' dentro e il mouse le viene inoltrato
	phone_view = SubViewport.new()
	phone_view.size = Vector2i(540, 960)
	phone_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	radio = GameRadio
	phone_ui = PhoneUI.new()
	phone_ui.player = self
	phone_view.add_child(phone_ui)
	add_child(phone_view)
	phone_ui.evoca_requested.connect(_on_evoca_requested)
	phone_ui.armali_spawn_requested.connect(_on_armali_spawn_requested)
	phone_ui.armali_auto_requested.connect(_on_armali_auto_requested)
	phone_ui.map_requested.connect(_on_map_requested)
	phone_ui.teleport_requested.connect(_on_teleport_requested)
	phone_ui.mission_launch_requested.connect(_on_mission_launch_requested)
	phone_beep = AudioStreamPlayer.new()
	phone_beep.bus = GameSettings.BUS_SFX
	ui.add_child(phone_beep)
	phone_beep.stream = _make_phone_tone()


# Passi sintetici: non richiedono asset esterni e restano discreti.
func _setup_footsteps() -> void:
	footstep_player = AudioStreamPlayer.new()
	footstep_player.name = "ProceduralFootsteps"
	footstep_player.bus = GameSettings.BUS_SFX
	footstep_player.volume_db = -13.0
	footstep_player.stream = _make_footstep_sound()
	add_child(footstep_player)


func _make_footstep_sound() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	var rate := 22050
	var duration := 0.105
	var count := int(rate * duration)
	var samples := PackedByteArray()
	for i in range(count):
		var t := float(i) / rate
		var envelope := pow(1.0 - float(i) / count, 3.2)
		var frequency := lerpf(105.0, 58.0, float(i) / count)
		var tone := sin(TAU * frequency * t) * 0.58
		var grit := randf_range(-1.0, 1.0) * 0.22
		var value := clampf((tone + grit) * envelope * 0.42, -1.0, 1.0)
		var sample := int(value * 32767.0)
		samples.append(sample & 0xff)
		samples.append((sample >> 8) & 0xff)
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = samples
	return wav


func _play_footstep(horizontal_speed: float) -> void:
	if phone_out or not is_on_floor() or footstep_player == null:
		return
	footstep_player.pitch_scale = randf_range(0.92, 1.06) * clampf(horizontal_speed / maxf(speed, 0.1), 0.82, 1.28)
	footstep_player.play()


func _setup_viewmodel_hands() -> void:
	# Braccia rigged in prima persona (1176 triangoli, 52 ossa, texture PSX incorporata).
	# IMPORTANTE: le mani stanno in un nodo TUTTO LORO sotto la camera. I modelli delle
	# armi (Gun/WeaponModel) sono figli separati: non mischiamo mai i due modelli.
	# _sync_hands_viewmodel() allinea i due nodi senza fonderli.
	hands_root = Node3D.new()
	hands_root.name = "HandsViewmodel"
	camera.add_child(hands_root)
	_attach_arms_viewmodel(hands_root)
	# Nessuna mano procedurale: i prop stanno davanti alla camera, dove il rig
	# PSX mostra i pugni, e le animazioni grab_L/grab_R accompagnano il gesto.
	phone_prop = Node3D.new()
	phone_prop.name = "PhoneViewmodel"
	phone_prop.position = Vector3(-0.30, -0.30, -0.58)
	phone_prop.rotation_degrees = Vector3(-7.0, 5.0, 8.0)
	camera.add_child(phone_prop)
	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = PHONE_BODY_SIZE
	body.mesh = body_mesh
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.055, 0.075, 0.085)
	body_mat.metallic = 0.35
	body.material_override = body_mat
	phone_prop.add_child(body)
	var screen := MeshInstance3D.new()
	var screen_mesh := QuadMesh.new()
	screen_mesh.size = PHONE_SCREEN_SIZE
	screen.position.z = 0.0135
	screen.mesh = screen_mesh
	phone_screen_mat = StandardMaterial3D.new()
	phone_screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	phone_screen_mat.albedo_color = Color(0.22, 0.72, 0.64)
	screen.material_override = phone_screen_mat
	phone_screen = screen
	phone_prop.add_child(screen)
	phone_prop.visible = false
	_apply_hands_pose()


# Istanzia le braccia rigged dell'arma. Ruotate di 180 gradi su Y: il modello guarda verso +Z,
# la camera verso -Z. Il polso destro finisce esattamente nell'origine del Gun (impugnatura).
func _attach_arms_viewmodel(parent: Node3D) -> void:
	var arms: Node3D = ARMS_VIEWMODEL_SCENE.instantiate()
	arms.name = "ArmsViewmodel"
	arms.rotation.y = PI
	arms.scale = Vector3.ONE * ARMS_VIEWMODEL_SCALE
	arms.position = Vector3(ARMS_VIEWMODEL_WRIST.x, -ARMS_VIEWMODEL_WRIST.y, ARMS_VIEWMODEL_WRIST.z) * ARMS_VIEWMODEL_SCALE
	parent.add_child(arms)
	# Attacchi ossei: i prop (bottiglia, sigaretta, telefono) vengono agganciati
	# qui, cosi' seguono le animazioni del rig invece di fluttuare davanti alla camera.
	var skeleton := arms.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton != null:
		_hand_attach_r = BoneAttachment3D.new()
		_hand_attach_r.name = "HandAttachR"
		_hand_attach_r.bone_name = "hand.R"
		skeleton.add_child(_hand_attach_r)
		_hand_attach_l = BoneAttachment3D.new()
		_hand_attach_l.name = "HandAttachL"
		_hand_attach_l.bone_name = "hand.L"
		skeleton.add_child(_hand_attach_l)
	for mi in arms.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mi as MeshInstance3D
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh_instance.mesh == null:
			continue
		for i in range(mesh_instance.mesh.get_surface_count()):
			var mat := mesh_instance.mesh.surface_get_material(i)
			if mat is BaseMaterial3D:
				var dup := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				dup.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				mesh_instance.set_surface_override_material(i, dup)
	var players := arms.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var anim_player := players[0] as AnimationPlayer
	hands_anim_player = anim_player
	if anim_player.has_animation(ARMS_VIEWMODEL_ANIM):
		var anim := anim_player.get_animation(ARMS_VIEWMODEL_ANIM)
		anim.loop_mode = Animation.LOOP_LINEAR
		anim_player.play(ARMS_VIEWMODEL_ANIM)


# Ogni arma ha una posa diversa delle mani: cambia animazione (e leggermente
# posizione) quando scorri le armi, cosi' il viewmodel non resta identico.
func _hands_anim_for(id: String) -> String:
	match id:
		"mani_nude": return "relax"
		"diocaner": return "guard_idle"
	return "guard_idle"


func _apply_hands_pose() -> void:
	if hands_anim_player == null or gesture_active:
		return
	var w := current_weapon()
	var anim := _hands_anim_for(w.weapon_id if w != null else "mani_nude")
	if hands_anim_player.has_animation(anim):
		hands_anim_player.play(anim)


# MO / TE: le vecchie animazioni del fucile d'assalto (grab_L) e della
# mitragliatrice (push_R) ora sono semplici gesti delle mani, senza arma in mano.
# Mostrano "MO" / "TE" su schermo e, a fine animazione, ripristinano la posa.
func play_hand_gesture(anim: String, label: String) -> void:
	if is_dead or gesture_active or hands_root == null:
		return
	if hands_anim_player == null or not hands_anim_player.has_animation(anim):
		if ui != null:
			ui.show_subtle(label, 1.4)
		return
	gesture_active = true
	# Nessun modello d'arma durante il gesto: restano solo le mani (come per mani nude).
	for w in weapons:
		w.visible = false
	hands_root.position = HANDS_UNARMED_POS
	hands_root.rotation.x = 0.0
	hands_anim_player.play(anim)
	if not hands_anim_player.animation_finished.is_connected(_on_hand_gesture_finished):
		hands_anim_player.animation_finished.connect(_on_hand_gesture_finished, CONNECT_ONE_SHOT)
	# Rete di sicurezza: se l'animazione e' loop o non emette finished, il gesto
	# si chiude comunque a fine durata (in tempo reale, non dilatato dal telefono).
	if gesture_timer != null and gesture_timer.timeout.is_connected(_on_hand_gesture_timeout):
		gesture_timer.timeout.disconnect(_on_hand_gesture_timeout)
	var length := hands_anim_player.current_animation_length
	gesture_timer = get_tree().create_timer(maxf(length, 0.4) + 0.15, true, false, true)
	gesture_timer.timeout.connect(_on_hand_gesture_timeout, CONNECT_ONE_SHOT)
	if ui != null:
		ui.show_subtle(label, 1.4)


func _on_hand_gesture_timeout() -> void:
	_on_hand_gesture_finished()


func _on_hand_gesture_finished(_anim_name: StringName = "") -> void:
	if not gesture_active:
		return
	gesture_active = false
	gesture_timer = null
	_refresh_model_visibility()
	_apply_hands_pose()


# Le mani si vedono SOLO quando servono da sole: mani nude, MO/TE e azioni
# come pugni / birra / sigaretta. Con una pistola in mano resta visibile il solo
# modello dell'arma: niente braccia che sembrano reggerla.
func _hands_should_be_visible() -> bool:
	if is_dead or phone_out or third_person:
		return false
	if gesture_active or hands_punching or hands_drinking:
		return true
	# Le braccia rigged hanno una posa a pugni chiusi (guard_idle / relax): non
	# sanno reggere una pistola e sembravano fluttuare accanto all'arma. Con
	# un'arma in mano si mostra solo il modello del Gun, come in uno FPS.
	var w := current_weapon()
	return w == null or w.melee or not gun_equipped


# Modelli separati (HandsViewmodel vs Gun/WeaponModel), ma allineati: il polso
# destro del rig sta nell'origine di hands_root, quindi basta portare quest'ultimo
# sulla posizione dell'arma per avere la pistola davvero nel pugno.
func _sync_hands_viewmodel(_delta: float) -> void:
	if hands_root == null:
		return
	hands_root.visible = _hands_should_be_visible()
	if not hands_root.visible:
		return
	# Pugni, birra e gesti guidano loro la posizione: non sovrascriverla qui.
	if gesture_active or hands_punching or hands_drinking:
		return
	var w := current_weapon()
	# Polso destro = origine di hands_root: allinearlo all'arma tiene mani e
	# pistola centrate insieme, e segue automaticamente bob, rimbalzo e mira.
	if gun_equipped and w != null and not w.melee and is_instance_valid(gun):
		hands_root.position = gun.position
		hands_root.rotation = Vector3.ZERO
	else:
		hands_root.position = HANDS_UNARMED_POS
		hands_root.rotation = Vector3.ZERO


# Pugno con LE STESSE mani rigged: animazione jab_L/jab_R + spinta in avanti.
func punch_hands() -> void:
	if hands_root == null:
		return
	_punch_side = not _punch_side
	var anim := "jab_L" if _punch_side else "jab_R"
	if hands_anim_player != null and hands_anim_player.has_animation(anim):
		hands_anim_player.play(anim)
	hands_punching = true
	if hands_punch_tween != null and hands_punch_tween.is_valid():
		hands_punch_tween.kill()
	hands_punch_tween = create_tween()
	hands_punch_tween.tween_property(hands_root, "position", HANDS_UNARMED_POS + Vector3(0.0, 0.0, -0.16), 0.06)
	hands_punch_tween.tween_property(hands_root, "position", HANDS_UNARMED_POS + Vector3(0.0, 0.0, -0.18), 0.05)
	hands_punch_tween.tween_property(hands_root, "position", HANDS_UNARMED_POS, 0.14)
	hands_punch_tween.tween_callback(func():
		hands_punching = false
		_apply_hands_pose())


func _make_phone_tone() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	var rate := 22050
	var samples := PackedByteArray()
	for i in range(int(rate * 0.16)):
		var envelope := 1.0 - float(i) / (rate * 0.16)
		var value := sin(TAU * 660.0 * float(i) / rate) * envelope * 0.22
		var sample := int(clampf(value, -1.0, 1.0) * 32767.0)
		samples.append(sample & 0xff)
		samples.append((sample >> 8) & 0xff)
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = samples
	return wav


var phone_locked := false   # true: il telefono non si chiude (es. offerta della missione)


func toggle_phone() -> void:
	if phone_locked and phone_out:
		return
	phone_out = not phone_out
	if phone_out:
		zoomed = false
		look_back_t = 0.0
	if phone_tween != null and phone_tween.is_valid():
		phone_tween.kill()
	var dn := get_tree().get_first_node_in_group("day_night") as DayNight
	if dn != null:
		phone_ui.set_clock(dn.clock_text())
	phone_screen_mat.albedo_texture = phone_view.get_texture()
	phone_screen_mat.albedo_color = Color.WHITE
	phone_screen_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if phone_out:
		# Rete di sicurezza: se qualche sequenza ha lasciato la UI nascosta, lo schermo del
		# SubViewport mostrerebbe solo il suo grigio di sfondo (telefono "grigio" in missione).
		phone_ui.visible = true
		phone_ui.reset()
		phone_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		# Il viewport era spento: nei primi fotogrammi la texture e' vuota (schermo grigio).
		# Lo schermo resta nascosto finche' non ha disegnato almeno un fotogramma.
		phone_screen.visible = false
		_reveal_phone_screen()
	var phone_sound := GamePaths.SFX_PHONE_OPEN if phone_out else GamePaths.SFX_PHONE_CLOSE
	if ui.play_sfx(phone_sound, 0.0, 1.0 / maxf(Engine.time_scale, 0.5)) <= 0.0:
		phone_beep.play()
	ui.visible = not phone_out  # niente HUD: solo la mano e il telefono
	ui.set_ammo_visible(not phone_out)
	phone_prop.visible = true
	# La mano rigged regge il telefono: niente mano low-poly separata.
	if hands_anim_player != null:
		var pose: String = str("grab_L" if phone_out else ARMS_VIEWMODEL_ANIM)
		if hands_anim_player.has_animation(pose):
			hands_anim_player.play(pose)
	if phone_out:
		phone_prop.position = Vector3(-0.34, -0.62, -0.50)
		phone_prop.rotation_degrees = Vector3(-32.0, 6.0, 26.0)
	phone_tween = create_tween()
	phone_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	phone_tween.set_ignore_time_scale(true)
	# Il tempo rallenta quasi fino a fermarsi (ma non si ferma)
	phone_tween.tween_method(func(v: float): Engine.time_scale = v, Engine.time_scale, 0.04 if phone_out else 1.0, 0.35)
	phone_tween.parallel().tween_property(camera, "fov", minf(PHONE_FOV, base_fov) if phone_out else base_fov, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	phone_tween.parallel().tween_property(camera, "rotation:x", 0.0, 0.5)
	# La mano porta il telefono in primo piano, davanti alla camera
	var end_pos := Vector3(0.0, -0.005, -0.25) if phone_out else Vector3(-0.34, -0.62, -0.50)
	var end_rot := Vector3(-3.0, 0.0, 0.0) if phone_out else Vector3(-32.0, 6.0, 26.0)
	phone_tween.parallel().tween_property(phone_prop, "position", end_pos, 0.55).set_trans(Tween.TRANS_EXPO if phone_out else Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if phone_out else Tween.EASE_IN)
	phone_tween.parallel().tween_property(phone_prop, "rotation_degrees", end_rot, 0.55)
	phone_tween.tween_callback(func():
		if not phone_out:
			phone_prop.visible = false
			phone_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_apply_time_scale())
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(GameSettings.BUS_MUSIC), linear_to_db(maxf(0.001, GameSettings.music_volume * (0.42 if phone_out else 1.0))))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(GameSettings.BUS_SFX), linear_to_db(maxf(0.001, GameSettings.sfx_volume * (0.55 if phone_out else 1.0))))
	_refresh_model_visibility()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if phone_out else Input.MOUSE_MODE_CAPTURED
	if phone_out:
		get_viewport().warp_mouse(get_viewport().get_visible_rect().size / 2.0)
	var post := get_tree().get_first_node_in_group("retro_post") as RetroPost
	if post != null:
		post.set_phone(0.0)
		# Con il telefono in mano il filtro resta spento (testo leggibile), ma la
		# visibilita' la decide RetroPost: cosi' gli effetti narrativi non vengono cancellati.
		post.set_phone_mode(phone_out)
	var psx := get_tree().get_first_node_in_group("psx_style")
	if psx != null and psx.has_method("set_phone"):
		# Stessa regola del filtro retro: niente dithering sopra il testo del telefono.
		psx.set_phone(phone_out)


# Il mouse (o il tocco) cade sul telefono 3D: lo converto in un punto dello schermo e lo giro alla UI
func _phone_forward(event: InputEvent) -> void:
	var m := event as InputEventMouse
	var xf := phone_screen.global_transform
	var hit = Plane(xf.basis.z.normalized(), xf.origin).intersects_ray(camera.project_ray_origin(m.position), camera.project_ray_normal(m.position))
	if hit == null:
		return
	var l: Vector3 = xf.affine_inverse() * (hit as Vector3)
	var uv := Vector2(l.x / PHONE_SCREEN_SIZE.x + 0.5, 0.5 - l.y / PHONE_SCREEN_SIZE.y)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return
	var p := uv * Vector2(phone_view.size)
	var e := event.duplicate() as InputEventMouse
	e.position = p
	e.global_position = p
	phone_view.push_input(e, true)
	get_viewport().set_input_as_handled()


func _on_evoca_requested(entry: Dictionary) -> void:
	toggle_phone()
	await get_tree().create_timer(0.6, true, false, true).timeout
	EvocaFX.spawn(self, entry)


# Dal telefono: chiude il telefono e apre la mappa a schermo intero (M).
func _on_map_requested() -> void:
	if is_dead or map_ui == null:
		return
	if phone_out:
		toggle_phone()
		await get_tree().create_timer(0.6, true, false, true).timeout
	if is_instance_valid(map_ui) and not map_ui.is_open:
		map_ui.open()


# Teletrasporti di debug: le aree vive fuori dalla mappa sono gestite da OffmapAreas.
func _on_mission_launch_requested(mission_id: String) -> void:
	if phone_out:
		toggle_phone()
	StoryManager.mission_manager.launch_debug(mission_id)


func _on_teleport_requested(destination: String) -> void:
	# Se siamo a bordo, scendiamo prima: il controller veicolo riscriverebbe la
	# posizione del player a ogni physics frame, riportandolo indietro.
	if current_vehicle != null and is_instance_valid(current_vehicle) and current_vehicle.has_method("exit_vehicle"):
		current_vehicle.call("exit_vehicle")
	# Punti fissi sulla mappa principale (coordinate dei waypoint delle missioni).
	# Prima esistevano solo DINER/DISTRIBUTORE/TORNA IN CITTA': per questo non si
	# poteva raggiungere il resto delle aree di gioco.
	for entry: Dictionary in PhoneData.TELEPORTS:
		if str(entry.get("key", "")) != destination or not entry.has("pos"):
			continue
		var target: Vector3 = entry["pos"]
		var ground_y := 0.05
		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(target.x, 40.0, target.z),
			Vector3(target.x, -40.0, target.z),
			1
		)
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			ground_y = float(hit["position"].y) + 0.05
		global_position = Vector3(target.x, ground_y, target.z)
		velocity = Vector3.ZERO
		look_accum = Vector2.ZERO
		var offmap := get_tree().get_first_node_in_group("offmap_areas")
		if offmap != null and offmap.has_method("clear_current"):
			offmap.call("clear_current")
		if phone_out:
			toggle_phone()
		return
	var areas := get_tree().get_first_node_in_group("offmap_areas")
	if areas == null or (not areas.has_method("travel_to") and not areas.has_method("return_to_town")):
		phone_ui.show_toast("SISTEMA AREE NON DISPONIBILE")
		return
	var ok: bool
	if destination == "town":
		if not areas.has_method("return_to_town"):
			phone_ui.show_toast("RITORNO NON DISPONIBILE")
			return
		ok = bool(areas.call("return_to_town"))
	else:
		if not areas.has_method("travel_to"):
			phone_ui.show_toast("TELETRASPORTO NON DISPONIBILE")
			return
		ok = bool(areas.call("travel_to", destination))
	if not ok:
		phone_ui.show_toast("TELETRASPORTO NON RIUSCITO")
		return
	if phone_out:
		toggle_phone()


func _on_armali_spawn_requested(count: int) -> void:
	var world := get_tree().get_first_node_in_group("game_world")
	if world == null or not world.has_method("spawn_armali_enemies"):
		phone_ui.show_toast("AREA ARMALI NON DISPONIBILE")
		return
	var spawned: int = int(world.call("spawn_armali_enemies", count))
	if spawned <= 0:
		phone_ui.show_toast("NESSUN MAONZESE EVOCATO · CONTROLLA LO SPAZIO")
	else:
		phone_ui.show_toast("MAONZESI EVOCATI: %d" % spawned)


func _on_armali_auto_requested(enabled: bool) -> void:
	var world := get_tree().get_first_node_in_group("game_world")
	if world == null or not world.has_method("set_armali_auto_spawn"):
		phone_ui.show_toast("AREA ARMALI NON DISPONIBILE")
		return
	var active: bool = bool(world.call("set_armali_auto_spawn", enabled))
	if active != enabled:
		phone_ui.set_armali_auto_state(active)
		phone_ui.show_toast("ONDATA NON AVVIABILE")
		return
	phone_ui.show_toast("ONDATA AUTOMATICA ATTIVA" if enabled else "ONDATA AUTOMATICA FERMATA")


func _setup_beer() -> void:
	beer_prop = Node3D.new()
	# Davanti al pugno destro del rig PSX, in coordinate camera: qui il viewmodel
	# e' visibile, e l'animazione grab_R accompagna il gesto della bevuta.
	camera.add_child(beer_prop)
	beer_prop.position = Vector3(-0.15, -0.42, -0.50)
	beer_prop.rotation_degrees = Vector3(0.0, 0.0, -18.0)
	var bottle := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.035
	mesh.bottom_radius = 0.045
	mesh.height = 0.22
	bottle.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.38, 0.12)
	mat.metallic = 0.15
	bottle.material_override = mat
	beer_prop.add_child(bottle)
	var neck := MeshInstance3D.new()
	var neck_mesh := CylinderMesh.new()
	neck_mesh.top_radius = 0.018
	neck_mesh.bottom_radius = 0.025
	neck_mesh.height = 0.07
	neck.mesh = neck_mesh
	neck.position.y = 0.14
	neck.material_override = mat
	beer_prop.add_child(neck)
	var label_mesh := MeshInstance3D.new()
	var label := BoxMesh.new()
	label.size = Vector3(0.071, 0.07, 0.006)
	label_mesh.mesh = label
	label_mesh.position = Vector3(0, 0, -0.042)
	var label_mat := StandardMaterial3D.new()
	label_mat.albedo_color = Color(0.85, 0.78, 0.56)
	label_mesh.material_override = label_mat
	beer_prop.add_child(label_mesh)
	beer_prop.visible = false


# Bevuta con le mani rigged: la bottiglia e' un prop separato che segue la mano
# destra (il polso del rig sta nell'origine di hands_root). Niente mano procedurale
# duplicata, nessun mix tra modelli di mani e di armi.
func _animate_beer() -> void:
	if beer_prop == null or hands_root == null or hands_drinking:
		return
	hands_drinking = true
	_saved_weapon_visibility.clear()
	for w in weapons:
		_saved_weapon_visibility.append(w.visible)
		w.visible = false   # durante la bevuta l'arma resta nel fodero

	var rest_pos := Vector3(-0.15, -0.42, -0.50)
	var drink_pos := Vector3(-0.06, -0.10, -0.34)   # verso la bocca
	beer_prop.visible = true
	_set_viewmodel_layers(beer_prop, 1)   # visibile alla camera anche dopo _exclude_viewmodel_from_lantern()
	beer_prop.position = rest_pos
	beer_prop.rotation_degrees = Vector3(0.0, 0.0, -18.0)
	if hands_anim_player != null and hands_anim_player.has_animation("grab_R"):
		hands_anim_player.play("grab_R")
	if beer_tween != null and beer_tween.is_valid():
		beer_tween.kill()
	var tw := create_tween()
	beer_tween = tw
	# La mano sale con grab_R; la bottiglia si inclina e si avvicina alle labbra.
	tw.tween_property(beer_prop, "position", drink_pos, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(beer_prop, "rotation_degrees", Vector3(-62.0, 0.0, -8.0), 0.38).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.55)
	tw.tween_property(beer_prop, "position", rest_pos, 0.35).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(beer_prop, "rotation_degrees", Vector3(0.0, 0.0, -18.0), 0.35)
	tw.tween_callback(_finish_beer)


func _finish_beer() -> void:
	beer_prop.visible = false
	hands_drinking = false
	for i in range(weapons.size()):
		if i < _saved_weapon_visibility.size():
			weapons[i].visible = _saved_weapon_visibility[i]
	_apply_hands_pose()


func _setup_cigarette() -> void:
	cigarette_prop = Node3D.new()
	# Davanti al pugno sinistro del rig PSX: niente mano low-poly, grab_L
	# accompagna il gesto mentre la sigaretta sale verso la bocca.
	camera.add_child(cigarette_prop)
	cigarette_prop.position = Vector3(0.0, -0.42, -0.50)
	cigarette_prop.rotation_degrees = Vector3(0.0, 0.0, -24.0)
	var cig := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.006
	mesh.bottom_radius = 0.006
	mesh.height = 0.105
	cig.mesh = mesh
	cig.material_override = _simple_material(Color(0.78, 0.70, 0.58))
	cigarette_prop.add_child(cig)
	var ember := MeshInstance3D.new()
	var emesh := SphereMesh.new()
	emesh.radius = 0.008
	emesh.height = 0.016
	ember.mesh = emesh
	ember.position.y = 0.055
	ember.material_override = _simple_material(Color(0.9, 0.12, 0.035), true)
	cigarette_prop.add_child(ember)
	cigarette_prop.visible = false


func _simple_material(color: Color, emissive: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if emissive:
		mat.emission_enabled = true
		mat.emission = color
	return mat


func smoke() -> void:
	if cigarette_prop == null or phone_out:
		return
	if Inventory.count("sigaretta") <= 0:
		ui.show_subtle("NON HAI SIGARETTE", 1.6)
		return
	Inventory.remove("sigaretta", 1)
	sfaso = maxf(0.0, sfaso - 0.30)
	PlayerStats.add(&"cigarettes")
	var rest_pos := Vector3(0.0, -0.42, -0.50)
	var smoke_pos := Vector3(-0.02, -0.10, -0.34)
	cigarette_prop.visible = true
	_set_viewmodel_layers(cigarette_prop, 1)
	cigarette_prop.position = rest_pos
	cigarette_prop.rotation_degrees = Vector3(0.0, 0.0, -24.0)
	if hands_anim_player != null and hands_anim_player.has_animation("grab_L"):
		hands_anim_player.play("grab_L")
	if action_tween != null and action_tween.is_valid():
		action_tween.kill()
	action_tween = create_tween()
	action_tween.tween_property(cigarette_prop, "position", smoke_pos, 0.24).set_trans(Tween.TRANS_EXPO)
	action_tween.parallel().tween_property(cigarette_prop, "rotation_degrees", Vector3(-12, 0, -8), 0.24)
	action_tween.tween_interval(0.55)
	action_tween.tween_property(cigarette_prop, "position", rest_pos, 0.25)
	action_tween.tween_callback(func():
		cigarette_prop.visible = false
		_apply_hands_pose())
	ui.show_drink_message("TXT_SMOKE", GamePaths.SFX_SMOKE)
	ui.update_vitals(money, drunkenness, sfaso)


func take_damage(amount: int) -> void:
	if is_dead or amount <= 0:
		return
	if current_vehicle != null:
		return   # a bordo l'auto fa da scudo: niente danno ne' scossoni
	if get_meta("debug_god_mode", false):
		return   # opzione di debug: invulnerabilita' (pannello F1 / tasto F2)
	health = maxi(0, health - amount)
	last_damage_msec = Time.get_ticks_msec()
	PlayerStats.add(&"damage_taken", amount)
	sfaso = clampf(sfaso + 0.02, 0.0, 1.0)
	if not phone_out:
		camera.fov += PAIN_FOV_KICK   # scatto di visuale quando ti colpiscono, come il "pain" di Doom
	ui.update_health(health, max_health)
	ui.flash_damage()
	shake = 0.3
	if randf() < 0.5:
		ui.splat_screen(1)
	if health <= 0:
		die()


func die() -> void:
	is_dead = true
	PlayerStats.add(&"deaths")
	PlayerStats.stop_run()
	if phone_out:
		phone_out = false
		if phone_prop != null:
			phone_prop.visible = false
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(GameSettings.BUS_MUSIC), linear_to_db(maxf(0.001, GameSettings.music_volume)))
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(GameSettings.BUS_SFX), linear_to_db(maxf(0.001, GameSettings.sfx_volume)))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Morte al rallentatore: la camera cade e si inclina, poi dissolvenza
	Engine.time_scale = 0.35
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(camera, "position:y", 0.12, 0.6).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(camera, "rotation:z", 0.9, 0.6).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(camera, "fov", base_fov * 0.8, 0.6)
	await get_tree().create_timer(1.1, true, false, true).timeout

	# Durante Puliziari la prima morte avvia la sequenza Biscottino invece
	# della schermata Game Over. Le morti successive tornano al Game Over.
	var story_director := get_tree().get_first_node_in_group("story_mission_director")
	if story_director != null and story_director.has_method("handle_player_death"):
		var handled: bool = await story_director.call("handle_player_death")
		if handled:
			return

	SceneTransition.go(GamePaths.SCENE_GAME_OVER)


# Calcio dello sparo: la visuale scatta all'indietro, come il colpo di una pistola in Doom
# Hitstop: micro-freeze su colpo/uccisione. Il tween ignora time_scale, altrimenti
# con il tempo rallentato 50 ms diventerebbero 2 secondi reali.
func hitstop(seconds: float = 0.05) -> void:
	if is_dead:
		return
	if _hitstop_tween != null and _hitstop_tween.is_valid():
		_hitstop_tween.kill()
	Engine.time_scale = 0.02
	_hitstop_tween = create_tween()
	_hitstop_tween.set_ignore_time_scale(true)
	_hitstop_tween.tween_interval(seconds)
	_hitstop_tween.tween_callback(func():
		if is_dead:
			Engine.time_scale = 1.0
		else:
			_apply_time_scale())


func shot_kick(strength: float = 1.0) -> void:
	if phone_out:
		return
	# Micro-impulso di camera: leggibile, ma non strappa la mira al giocatore.
	var kick := clampf(strength, 0.0, 1.5)
	camera.fov = minf(camera.fov + 0.65 * kick, base_fov + 2.5)
	shake = maxf(shake, 0.035 * kick)


# Chiamata dall'arma: consuma un colpo dell'arma corrente (le mani nude non consumano).
func try_use_ammo() -> bool:
	var w := current_weapon()
	if w == null or reloading:
		return false
	if not w.consume_ammo():
		return false
	if not w.melee:
		PlayerStats.add(&"shots")
	ammo = w.ammo
	max_ammo = w.mag_size
	ui.update_ammo(ammo, max_ammo, w.melee)
	# Caricatore vuoto: ricarica automatica
	if w.needs_reload():
		reload.call_deferred()
	return true


func reload() -> void:
	var w := current_weapon()
	if w == null or w.melee or reloading or w.ammo >= w.mag_size or is_dead:
		return
	reloading = true
	ui.show_prompt("TXT_RELOAD")
	# Animazione: l'arma scende, si ricarica, risale
	var base: Vector3 = w.base_position
	var duration := 0.7 / (1.0 + sfaso * 0.3)
	var tw := create_tween()
	tw.tween_property(w, "base_position", base + Vector3(0.0, -0.22, 0.05), duration * 0.4).set_trans(Tween.TRANS_QUAD)
	tw.tween_interval(duration * 0.2)
	tw.tween_property(w, "base_position", base, duration * 0.4).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(duration, false).timeout
	w.base_position = base
	w.refill_ammo()
	ammo = w.ammo
	max_ammo = w.mag_size
	reloading = false
	ui.hide_prompt()
	ui.update_ammo(ammo, max_ammo, w.melee)
	ui.pulse_ammo()


func add_ammo(count: int) -> void:
	var w := current_weapon()
	if w == null or w.melee:
		return
	w.setup_ammo(w.ammo + count)
	ammo = w.ammo
	max_ammo = w.mag_size
	ui.update_ammo(ammo, max_ammo, false)
	ui.pulse_ammo()


# Chiamata da Enemy quando muore: al primo nemico ucciso parte il dialogo
func on_enemy_killed(counts_for_missions: bool = true) -> void:
	kills += 1
	combo_count = combo_count + 1 if Time.get_ticks_msec() < combo_until_msec else 1
	combo_until_msec = Time.get_ticks_msec() + 4000
	ui.splat_screen(1)
	money += 2.50
	PlayerStats.add(&"kills")
	PlayerStats.add(&"money_earned", 2.5)
	sfaso = clampf(sfaso + 0.015, 0.0, 1.0)
	ui.update_vitals(money, drunkenness, sfaso)
	ui.update_kills(kills)
	if counts_for_missions:
		MissionManager.report(&"kill")
	# Un po' di spezia a ogni uccisione: hit marker, calcio di FOV, scossa e qualche punto vita
	ui.kill_marker()
	camera.fov -= 4.0
	shake = maxf(shake, 0.06)
	health = mini(max_health, health + 2)
	ui.update_health(health, max_health)
	if kills == 1:
		ui.show_dialogue(FIRST_KILL_TEXT, GamePaths.SFX_FIRST_KILL)
	# Contatore alla "Unreal": a 3, 5, 7, 9... uccisioni compare il totale e parte una bastemia a caso
	if kills >= 3 and kills % 2 == 1:
		var label := tr(THREE_KILLS_TEXT) if kills == 3 else "%d maunzisi ammazzati" % kills
		var sfx := GamePaths.random_bastemia()
		ui.show_banner(label, sfx if sfx != "" else GamePaths.SFX_THREE_KILLS)


# Tasto E: un sorso di tennent's
func _regen_health(delta: float) -> void:
	var limit := int(max_health * REGEN_CAP)
	if health <= 0 or health >= limit or Time.get_ticks_msec() - last_damage_msec < REGEN_DELAY_MSEC:
		return
	_regen_buffer += REGEN_PER_SECOND * delta
	if _regen_buffer >= 1.0:
		var gain := int(_regen_buffer)
		_regen_buffer -= gain
		health = mini(limit, health + gain)
		ui.update_health(health, max_health)


func fire_rate_multiplier() -> float:
	return RAPID_FIRE_FACTOR if Time.get_ticks_msec() < rapid_fire_until_msec else 1.0


func drink() -> void:
	# Una birra dell'inventario si beve gratis; altrimenti si paga al bar.
	var paid := true
	if Inventory.count("birra") > 0:
		Inventory.remove("birra", 1)
		paid = false
	elif money < 3.50:
		ui.show_drink_message("TXT_NO_MONEY", GamePaths.SFX_CASH_FAIL)
		return
	if paid:
		money = snappedf(money - 3.50, 0.01)
	rapid_fire_until_msec = Time.get_ticks_msec() + int(RAPID_FIRE_SECONDS * 1000.0)
	drunkenness = clampf(drunkenness + 0.24, 0.0, 1.0)
	# Ogni birra fa salire lo sfaso (e lo sfaso spinge verso la frenesia)
	sfaso = clampf(sfaso + 0.10, 0.0, 1.0)
	# La birra sgonfia un po' il danno preso: piccolo incentivo a usarla.
	health = mini(max_health, health + 8)
	ui.update_health(health, max_health)
	MissionManager.report(&"drink")
	PlayerStats.add(&"beers")
	if paid:
		PlayerStats.add(&"money_spent", 3.5)
		# Il pagamento compare e suona sul display solo dopo 10 secondi
		ui.queue_spend(3.5, 10.0, GamePaths.SFX_CASH_SPEND)
	var suffix: String = "  (-3,50 €)" if paid else "  (DALL'INVENTARIO)"
	var sound_length := ui.show_drink_message(DRINK_TEXT + suffix, GamePaths.SFX_DRINK)
	_animate_beer()
	ui.update_vitals(money, drunkenness, sfaso)
	# La musica di sottofondo si abbassa per un attimo e poi risale
	var music := get_tree().get_first_node_in_group("music") as MusicPlayer
	if music != null:
		music.duck(maxf(1.5, sound_length))


# Costruisce il modello della skin scelta nelle impostazioni (visibile solo in terza persona)
func _refresh_model() -> void:
	if model != null and model_skin == GameSettings.skin:
		return
	if model != null:
		model.queue_free()
	model_skin = GameSettings.skin
	model = PlayerSkins.build(model_skin)
	add_child(model)
	_refresh_model_visibility()


func _refresh_model_visibility() -> void:
	model.visible = third_person and not phone_out
	for i in range(weapons.size()):
		var w: Gun = weapons[i]
		w.visible = gun_equipped and not third_person and not phone_out and i == weapon_index and not w.melee
	if hands_root != null:
		hands_root.visible = _hands_should_be_visible()


# Camera: in prima persona sta negli occhi, in terza dietro le spalle (senza finire dentro i muri).
# Il click della rotellina apre il telefono; il tasto centrale non e' piu' dedicato allo sguardo all'indietro.
# Col telefono in mano la camera e' bloccata sugli occhi del personaggio (anche dalla terza persona).
func _update_camera(delta: float) -> void:
	var pivot := Vector3(0.0, camera_target_y, 0.0)
	if phone_out:
		look_back_t = 0.0
		camera.rotation.y = 0.0
		camera.position = pivot
		return
	# Il tempo che rallenta (rabbia) non deve far diventare lento il ritorno della visuale
	var back_dt := delta / maxf(Engine.time_scale, 0.5)
	var want_back := Input.is_action_pressed("look_back") and not is_dead
	look_back_t = move_toward(look_back_t, 1.0 if want_back else 0.0, back_dt * 6.0)
	camera.rotation.y = PI * smoothstep(0.0, 1.0, look_back_t)
	# Sempre prima persona: la camera resta negli occhi, nessun offset di terza persona.
	var target := pivot
	camera.position = camera.position.lerp(target, minf(1.0, 10.0 * delta))


# Gambe e braccia oscillano camminando; da accovacciati il modello si abbassa
func _animate_model(delta: float) -> void:
	if model == null or not model.visible:
		return
	var swing := sin(bob_time) * 0.42 * bob_amount
	for leg in model.get_meta("legs", []):
		var leg_node := leg as Node3D
		leg_node.rotation.x = swing if leg_node.position.x < 0.0 else -swing
	for arm in model.get_meta("arms", []):
		var arm_node := arm as Node3D
		arm_node.rotation.x = (-swing if arm_node.position.x < 0.0 else swing) * 0.5
	model.scale.y = lerpf(model.scale.y, 0.75 if is_crouching else 1.0, minf(1.0, 10.0 * delta))


# Dondolio della testa mentre cammini e scossone quando vieni colpito (stile Doom)
func _update_bob(delta: float) -> void:
	if phone_out:
		# Camera ferma: niente dondolio, respiro, scosse o barcollamento che sposterebbero lo schermo
		shake = 0.0
		camera.v_offset = 0.0
		camera.h_offset = 0.0
		camera.rotation.z = 0.0
		step_wobble = 0.0
		move_lean = 0.0
		prev_horizontal_speed = 0.0
		return
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var moving := is_on_floor() and horizontal_speed > 0.5
	var gait_intensity := clampf(horizontal_speed / maxf(speed, 0.1), 0.0, 1.5)
	var run_bob := 1.0 + maxf(0.0, gait_intensity - 1.0) * 0.32
	bob_amount = move_toward(bob_amount, 1.0 if moving else 0.0, delta * 4.2)
	if moving:
		bob_time += delta * (BOB_RATE + horizontal_speed * BOB_RATE_SPEED)
		if not was_moving_for_steps:
			next_footstep_phase = bob_time + PI * 0.45
		if bob_time >= next_footstep_phase:
			_play_footstep(horizontal_speed)
			# Ogni passo lascia un piccolo impulso: il roll alterna destra/sinistra
			# e la camera affonda un attimo. E' il "wobble" retrò, non un'oscillazione libera.
			step_wobble = 1.0
			step_side = -step_side
			next_footstep_phase += PI
	else:
		was_moving_for_steps = false
	was_moving_for_steps = moving
	step_wobble = move_toward(step_wobble, 0.0, delta * 9.0)
	sway_time += delta
	# Respiro: lento da fermo, affannoso quando corri o sei sfasato
	breath_time += delta * (1.2 + sfaso * 0.9 + bob_amount * 0.9)
	# Atterraggio: la visuale "cede" in proporzione alla caduta
	if is_on_floor() and not was_on_floor:
		land_dip = clampf(-pre_slide_vy * 0.002, 0.0, 0.018)
		# Botta di FOV all'impatto: stessa logica dei kick di dolore/sparo, si riassorbe da sola.
		camera.fov += wobble_land_fov * wobble_strength * clampf(-pre_slide_vy / 6.0, 0.3, 1.0)
	was_on_floor = is_on_floor()
	land_dip = move_toward(land_dip, 0.0, delta * 0.2)
	var wobble := wobble_strength
	camera.v_offset = (absf(sin(bob_time * 0.5)) * 2.0 - 1.0) * BOB_VERTICAL * wobble * bob_amount * run_bob + sin(breath_time) * 0.002 - land_dip
	camera.h_offset = cos(bob_time * 0.5) * BOB_SWAY * wobble * bob_amount * run_bob + sin(sway_time * 0.48) * 0.0015 + sin(sway_time * 1.7) * 0.0005 * _drunk_k()
	# Tonfo del passo: un affondamento secco e uno scarto laterale che si spengono in un attimo.
	camera.v_offset -= step_wobble * wobble_step_dip * wobble * bob_amount
	camera.h_offset += step_side * step_wobble * wobble_step_dip * 0.6 * wobble * bob_amount
	# Ubriaco: la visuale ondeggia, si inclina e "scivola" come se barcollassi
	# Il busto accompagna le curve: una lieve inclinazione segue la velocità laterale,
	# non soltanto il tasto premuto, così il movimento conserva inerzia anche quando molli lo stick.
	var lateral_speed := velocity.dot(global_transform.basis.x)
	var lateral_ratio := clampf(lateral_speed / maxf(speed * sprint_multiplier, 0.1), -1.0, 1.0)
	var strafe_lean := -lateral_ratio * 0.008   # inclinazione minima: si corre dritti, come in Doom
	var drunk_lean := sin(stagger_time * 0.9) * 0.004 * _drunk_k()
	var step_lean := sin(bob_time * 0.5) * 0.003 * bob_amount
	var input_lean := -(0.0 if phone_out else Input.get_axis("move_left", "move_right")) * 0.004
	# Da fermi la visuale non si congela: una deriva organica quasi impercettibile,
	# come il respiro del personaggio. Si ritira automaticamente mentre ci si muove.
	var idle_amount := 1.0 - bob_amount
	var dream_roll := sin(sway_time * 0.27) * 0.0018 * idle_amount
	# Peso dell'arena: accelerando la testa arretra di un filo, frenando si protende in avanti.
	var accel := (horizontal_speed - prev_horizontal_speed) / maxf(delta, 0.001)
	prev_horizontal_speed = horizontal_speed
	move_lean = lerpf(move_lean, clampf(accel / 18.0, -1.0, 1.0), minf(1.0, 8.0 * delta))
	# La curva dello sguardo inclina appena la camera, come sui vecchi mouse-look.
	var turn_lean := clampf(look_vel.x / 5.0, -1.0, 1.0)
	var target_roll := drunk_lean + step_lean + strafe_lean + input_lean + dream_roll
	target_roll += step_side * step_wobble * wobble_step_roll * wobble * bob_amount
	target_roll += move_lean * wobble_move_lean * wobble
	target_roll -= turn_lean * wobble_turn_lean * wobble
	camera.rotation.z = lerpf(camera.rotation.z, target_roll, minf(1.0, 4.8 * delta))
	camera.h_offset += sin(stagger_time * 1.3) * 0.002 * _drunk_k() - lateral_speed * 0.0015
	camera.h_offset += sin(sway_time * 0.31 + 0.8) * 0.0022 * idle_amount
	camera.v_offset += cos(stagger_time * 1.7) * 0.0012 * _drunk_k()
	camera.v_offset += sin(sway_time * 0.22) * 0.0012 * idle_amount
	if drunkenness > 0.05:
		rotate_y(sin(stagger_time * 0.8) * 0.006 * _drunk_k() * delta)
	if shake > 0.0:
		# decay in tempo reale: con l'hit-stop (time_scale 0.02) lo shake scalato
		# resterebbe bloccato fuori centro per secondi. Same pattern di back_dt.
		shake = maxf(0.0, shake - delta / maxf(Engine.time_scale, 0.05))
		var st := Time.get_ticks_msec() * 0.001
		camera.h_offset += (sin(st * 47.0) * 0.6 + sin(st * 31.0 + 1.3) * 0.4) * shake * 0.12
		camera.v_offset += (sin(st * 41.0 + 0.7) * 0.6 + sin(st * 27.0) * 0.4) * shake * 0.12


# Tieni premuto C (o Ctrl) per accovacciarti; ci si rialza solo se sopra la testa c'e' spazio
func _update_crouch(delta: float) -> void:
	if Input.is_action_pressed("crouch"):
		is_crouching = true
	elif is_crouching and not ceiling_ray.is_colliding():
		is_crouching = false

	var target_height := CROUCH_HEIGHT if is_crouching else STAND_HEIGHT
	var target_camera_y := CROUCH_CAMERA_Y if is_crouching else STAND_CAMERA_Y
	# Aggiorno la capsula solo quando cambia, non a ogni frame
	if not is_equal_approx(capsule.height, target_height):
		capsule.height = target_height
		collision_shape.position.y = target_height / 2.0
	camera_target_y = target_camera_y


# Velocita': piu' lenta da accovacciati, piu' veloce tenendo premuto Shift (solo avanzando)
func _get_move_speed(input_dir: Vector2) -> float:
	if is_crouching:
		return current_move_speed * crouch_multiplier
	if Input.is_action_pressed("sprint") and input_dir.y < 0.0:
		return current_move_speed * sprint_multiplier
	return current_move_speed


# --- Input map creata da codice, cosi' non serve configurarla a mano ---

func _setup_input_actions() -> void:
	_add_key_action("move_forward", KEY_W)
	_add_key_action("move_back", KEY_S)
	_add_key_action("move_left", KEY_A)
	_add_key_action("move_right", KEY_D)
	_add_key_action("jump", KEY_SPACE)
	_add_key_action("reload", KEY_R)
	_add_key_action("drink", KEY_E)
	_add_key_action("sprint", KEY_SHIFT)
	_add_key_action("interact", KEY_F)
	_add_key_action("zoom", KEY_Z)
	_add_key_action("map", KEY_M)
	_add_key_action("smoke", KEY_Q)
	_add_key_action("crouch", KEY_C, KEY_CTRL)
	_add_key_action("look_back", KEY_B)
	# Gesti con le sole mani: + = MO (grab_L), - = TE (push_R).
	# KEY_KP_* copre il tastierino, KEY_EQUAL/KEY_MINUS la fila principale
	# (su molte layout italiane il "+" e' Shift+").
	_add_key_action("mo", KEY_KP_ADD, KEY_EQUAL)
	_add_key_action("te", KEY_KP_SUBTRACT, KEY_MINUS)
	_add_mouse_action("shoot", MOUSE_BUTTON_LEFT)


func _add_key_action(action: StringName, keycode: Key, extra_keycode: Key = KEY_NONE) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	InputMap.action_add_event(action, event)
	if extra_keycode != KEY_NONE:
		var extra_event := InputEventKey.new()
		extra_event.physical_keycode = extra_keycode
		InputMap.action_add_event(action, extra_event)


func _add_mouse_action(action: StringName, button: MouseButton) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)


# --- Ebbrezza: barcollamento controllato ---

# Curva di progressione: pochi effetti ai primi livelli, piu' marcati solo verso l'alto
func _drunk_k() -> float:
	# Barcollamento disattivato: funzione mantenuta per compatibilita' con le chiamate esistenti.
	return 0.0


func _update_stagger(delta: float) -> void:
	# Mantiene il timer aggiornato, ma non applica piu' inciampi o spinte.
	stagger_time += delta
	lurch = Vector3.ZERO


# Barcollamento disattivato: la funzione resta disponibile e restituisce drift nullo.
func _stagger_drift() -> Vector2:
	return Vector2.ZERO


# --- Rabbia: quando lo sfaso SALE il personaggio si arrabbia, il tempo rallenta
# e fa cose a caso (telefono, spari, bestemmie dalla cartella sfx/bastemii) ---

func _apply_time_scale() -> void:
	if is_dead:
		return
	var target := 1.0
	if phone_out:
		target = 0.04
	elif rage_level > 0.0:
		target = lerpf(1.0, 0.75, rage_level)
	Engine.time_scale = target


func _update_rage(delta: float) -> void:
	# Lo sfaso e' appena aumentato? (birra, uccisione, colpo subito)
	if sfaso > last_sfaso + 0.0005 and sfaso > 0.5:
		if rage_timer <= 0.0:
			_rage_burst()
		rage_timer = maxf(rage_timer, 3.0 + sfaso * 3.0)
	last_sfaso = sfaso
	var real_delta := delta / maxf(Engine.time_scale, 0.05)
	rage_timer = maxf(0.0, rage_timer - real_delta)
	var target_level := clampf(0.2 + sfaso * 0.4, 0.0, 0.6) if rage_timer > 0.0 else 0.0
	# Entra di scatto, esce piano
	rage_level = target_level if target_level > rage_level else move_toward(rage_level, target_level, real_delta * 0.6)
	_apply_time_scale()
	ui.set_rage(rage_level)
	if rage_level <= 0.0:
		return
	shake = maxf(shake, 0.015 * rage_level)
	rage_action_timer -= real_delta
	if rage_action_timer <= 0.0:
		# Reazioni di rabbia MOLTO rare: niente raffiche di audio senza causa.
		rage_action_timer = randf_range(10.0, 18.0)
		_random_action()


func _say_bastemia() -> void:
	# Non sovrapporre bestemmie a dialoghi o ad altre voci in corso.
	if AudioDirector.voice_busy():
		return
	var path := GamePaths.random_bastemia()
	if path != "":
		ui.play_sfx(path, 0.0, randf_range(0.9, 1.05) / maxf(Engine.time_scale, 0.6))


func _rage_burst() -> void:
	_say_bastemia()
	shake = 0.15
	if not phone_out:
		camera.fov += 4.0


func _random_action() -> void:
	# Rigore: niente spari a caso. Il giocatore non perde mai il controllo di
	# telefono, mira o salto, e nessun audio parte senza una causa chiara.
	# Solo una bestemmia occasionale (che a sua volta non parla sopra le voci)
	# o un innocuo scatto di testa, entrambi solo se non si ha il telefono in mano.
	if phone_out:
		return
	match randi() % 2:
		0:
			_say_bastemia()
		1:
			rotate_y(randf_range(-0.2, 0.2))
			shake = 0.15
