class_name Player
extends CharacterBody3D

signal waypoint_reached(world_position: Vector3)

# "speed" e' la velocita' da arena (quella che c'era prima): si attiva con la doppia W.
# "walk_speed" e' il passo normale, molto piu' lento. La transizione e' fluida.
@export var speed: float = 9.0
@export var walk_speed: float = 4.0
const DOUBLE_TAP_WINDOW_MSEC := 550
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

# Tuffo bullet-time (Invio tenuto 1 s): salto in avanti, tempo al 22%, atterraggio
# prono con recupero accovacciato. Durata/cooldown in ms reali (il delta e'
# scalato dal time_scale, quindi qui si usa l'orologio).
const DIVE_TIME_SCALE := 0.22
const DIVE_DURATION_MSEC := 7000
const DIVE_COOLDOWN_MSEC := 1200
const DIVE_RECOVER_MSEC := 900
const DIVE_JUMP_MSEC := 550   # fase 1: salto verticale, poi fase 2: tuffo in avanti
var _dive_fuse_until := 0   # Invio premuto: il tuffo parte 1 s dopo (scoppio ritardato)
var _dive_active := false
var _dive_phase := 0
var _dive_phase_ms := 0
var _dive_until := 0
var _dive_cd_until := 0
var _dive_recover_until := 0
var _dive_prone := 0.0
var _bullet_amt := 0.0
var _dive_last_ms := 0
var _glow_saved: Array = []

# Gola di muco: SHIFT premuto carica, rilascio sopra il 25% sputa.
# (parametri esposti al debug F9)
var mucus_enabled := true
var mucus_charge_seconds := 1.25
var mucus_damage := 8
const MUCUS_MIN_CHARGE := 0.25
var _mucus_charging := false
var _mucus_charge := 0.0
var _mucus_blob: MeshInstance3D
var _mucus_charge_player: AudioStreamPlayer
var _mucus_sfx_player: AudioStreamPlayer
var _dive_sfx_player: AudioStreamPlayer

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
# Camera avanti rispetto alla testa del modello unico (fix playtest):
# allontana le mani dal near-plane e nasconde la testa dietro la camera.
# Compensato sul FOV corrente in _camera_forward_offset().
# Valori misurati (probe _probe_cam): con 0.12/0.055 testa e petto entrano
# nel piano camera guardando in su (pitch -1: Head z=-0.011 davanti).
# Distanza locale (unita' player, prima della scala radice 0.8) tra gli occhi
# e il perno del collo: il pivot ruota attorno al collo col pitch, come gli
# occhi in un teschio vero, invece di stare fisso e farsi attraversare.
const CAMERA_NECK_DROP := 0.09
# Mani nude/telefono: la camera scende alla linea del mento (0.66), NON al
# petto (0.52 = dentro il torso, misurato: clavicole sopra la camera).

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


@onready var camera: Camera3D = $Camera3D
@onready var gun: Gun = $Camera3D/Gun
@onready var ui: GameUI = $UI
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var health: int
var ammo: int
var is_dead: bool = false
var story_movement_locked: bool = false
var current_vehicle: Node3D = null   # impostato dal controller veicoli mentre si e' a bordo
var is_crouching: bool = false
var sliding := false
var _slide_time := 0.0
var _slide_dir := Vector3.ZERO
var _grabbed: RigidBody3D = null
var viewmodel_hidden := false   # true mentre il veicolo nasconde il viewmodel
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
var _footstep_streams := {}   # cache varianti sintetche per superficie (T2.3)
var shake: float = 0.0
var _flinch_k := 0.0

var camera_target_y: float = 0.72
# Prop in mano (birra/sigaretta/telefono): niente arma visibile.
var hands_drinking := false
var zoomed := false   # DA TENERE PREMUTO (Z), non piu' toggle
var current_move_speed: float = 4.0
var dash_until_msec: int = 0
var last_forward_press_msec: int = -10000
var look_back_t := 0.0  # 0 = avanti, 1 = guarda indietro (tasto B / pulsante touch dedicato)
var phone_out := false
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
# Bestemmia quando il personaggio giocabile incassa un colpo vero: almeno
# 1,2 s tra una e l'altra, cosi' i colpi ravvicinati non la ripetono a raffica.
const BASTEMIA_HIT_COOLDOWN_MSEC := 1200
var _last_hit_bastemia_msec := -100000
var aiming := false   # tasto destro: mira nella pistola
var sfaso: float = 0.0
var cigarette_prop: Node3D
var action_tween: Tween
var beer_tween: Tween
var _hitstop_tween: Tween
var lantern   # FlickerSpot (scripts/effects/flicker_spot.gd)
var lantern_on := true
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
		pos = _fallback_spawn()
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
		"money": money,
		"drunkenness": drunkenness,
		"sfaso": sfaso,
		"inventory": Inventory.serialize(),
		"has_waypoint": has_waypoint,
		"waypoint": [map_waypoint.x, map_waypoint.y, map_waypoint.z]
	}


func _sane_position(v: Vector3) -> bool:
	return absf(v.x) < 2000.0 and absf(v.y) < 100.0 and absf(v.z) < 2000.0


# Punto di partenza della citta' (GameMap): usato come fallback per salvataggi
# vecchi o posizioni non valide.
func _fallback_spawn() -> Vector3:
	var map := get_tree().get_first_node_in_group("game_map") as GameMap
	if map != null:
		return map.get_spawn_point()
	return GameMap.SPAWN_LOCAL


func restore_save_state(data: Dictionary) -> void:
	var position_value: Variant = data.get("position", [])
	if position_value is Array and position_value.size() >= 3:
		var saved_pos := Vector3(float(position_value[0]), float(position_value[1]), float(position_value[2]))
		if _sane_position(saved_pos):
			global_position = saved_pos
		else:
			push_warning("Player: posizione salvata non valida, uso lo spawn iniziale.")
			global_position = _fallback_spawn()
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
	# Salvataggi vecchi: l'ammo della pistola stava in weapon_ammo; quelli nuovi
	# lo tengono in "ammo". Si torna sempre con la pistola in mano, mai pugni/fucile.
	var saved_ammo := int(data.get("ammo", max_ammo))
	var legacy_ammo: Variant = data.get("weapon_ammo", {})
	if legacy_ammo is Dictionary and legacy_ammo.has("diocaner"):
		saved_ammo = int(legacy_ammo["diocaner"])
	WeaponManager.restore_state(saved_ammo)
	ui.update_health(health, max_health)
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
	base_fov = GameSettings.fov
	camera.fov = base_fov
	WeaponManager.setup(self, gun)
	_setup_minimap()
	_setup_phone()
# Il telefono va creato prima dei prop birra/sigaretta:
	_setup_viewmodel_hands()
	# Listener audio esplicito: i suoni 3D si percepiscono dalla testa del giocatore.
	var listener := AudioListener3D.new()
	camera.add_child(listener)
	listener.make_current()
	_setup_beer()
	_setup_cigarette()
	_setup_ambient_dust()
	_setup_footsteps()
	_setup_mucus()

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
	lantern.light_color = NoirTokens.EMBER
	lantern.base_energy = 1.3
	lantern.flicker_amount = 0.3
	lantern.spot_range = 14.0
	lantern.spot_angle = 34.0
	lantern.spot_angle_attenuation = 1.6
	lantern.light_cull_mask = 0xFFFFFFFF ^ LANTERN_NO_LIGHT_LAYER
	lantern.position = LANTERN_REST
	camera.add_child(lantern)
	# Nota: Camera3D.cull_mask di default e' 1048575 = tutti i layer 1..20,
	# quindi arma/mani (layer 20) sono gia' visibili.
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
	process_material.color = Color(0.94, 0.88, 0.80, 0.18)
	particles.process_material = process_material

	var mote := QuadMesh.new()
	mote.size = Vector2(0.018, 0.018)
	var mote_material := StandardMaterial3D.new()
	mote_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mote_material.albedo_color = Color(0.90, 0.82, 0.72, 0.18)
	mote_material.emission_enabled = true
	mote_material.emission = Color(0.40, 0.30, 0.20)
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
func toggle_lantern() -> void:
	if lantern == null or not is_instance_valid(lantern):
		return
	lantern_on = not lantern_on
	lantern.enabled = lantern_on



# Sguardo con un filo di inerzia e lanterna che oscilla e ritarda rispetto alla testa
func _process(delta: float) -> void:
	_update_dive()
	if is_dead or phone_out:
		look_accum = Vector2.ZERO
		return
	# In slow-mo il consumo del mouse usa il tempo reale: il delta scalato
	# renderebbe lo sguardo in ritardo e incontrollabile durante il tuffo.
	var real_delta := delta / maxf(Engine.time_scale, 0.05)
	var step := look_accum * minf(1.0, DOOM_LOOK_SMOOTHING * real_delta)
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
	# Rete di sicurezza: mai cadere nel vuoto (salvataggi vecchi o mappa assente).
	if global_position.y < (-65.0 if get_tree().has_group("game_map") else -10.0):
		velocity = Vector3.ZERO
		global_position = _fallback_spawn()
	if story_movement_locked:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		return

	# Doppia W: due premute di avanti entro la finestra -> velocita' arena
	# per SPRINT_BOOST_SECONDS, poi rientro graduale al passo.
	if not phone_out and Input.is_action_just_pressed("move_forward"):
		var now_ms := Time.get_ticks_msec()
		if now_ms - last_forward_press_msec <= DOUBLE_TAP_WINDOW_MSEC:
			dash_until_msec = now_ms + int(SPRINT_BOOST_SECONDS * 1000.0)
		last_forward_press_msec = now_ms

	# S'AFFUNNA' a scoppio ritardato: premi Invio una volta e il tuffo parte
	# esattamente 1 secondo dopo (orologio reale, non delta).
	var now_ms := Time.get_ticks_msec()
	if not DialogueBox.is_open and not phone_out and Input.is_action_just_pressed("dive"):
		_dive_fuse_until = now_ms + 1000
		# Solo audio subito; il testo/barra «S'AFFUNNA'» compare con l'effetto.
		_play_dive_voice()
		if ui != null and ui.has_method("set_dive_progress"):
			ui.set_dive_progress(0.0)
	if _dive_fuse_until > 0 and now_ms >= _dive_fuse_until:
		_dive_fuse_until = 0
		_start_dive()
	_update_mucus(delta)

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
	# Sfaso = frenesia moderata: piu' sei sfasato, un po' piu' veloce
	var current_speed := _get_move_speed(input_dir)  * (1.0 + sfaso * 0.22)
	# Quando si corre il campo visivo si allarga un po'
	base_fov = GameSettings.fov
	var target_fov := (base_fov * 0.58) if zoomed else (base_fov * 0.78) if aiming else base_fov + (3.0 if current_speed > speed else 0.0) * 2.0  + sfaso * 4.0 - rage_level * 3.0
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
	if sliding:
		var slide_remain := clampf(_slide_time / 0.6, 0.0, 1.0)
		var slide_speed := lerpf(5.0, 11.0, slide_remain)
		velocity.x = _slide_dir.x * slide_speed
		velocity.z = _slide_dir.z * slide_speed

	# Col tuffo attivo la velocita' orizzontale ha un tetto: niente razzi
	# incontrollabili in slow-mo, si governa il personaggio come il mondo.
	if _dive_active:
		var flat_now := Vector3(velocity.x, 0.0, velocity.z)
		var cap := maxf(current_move_speed * 1.25, 5.0)
		if flat_now.length() > cap:
			flat_now = flat_now.normalized() * cap
			velocity.x = flat_now.x
			velocity.z = flat_now.z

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

	_update_grab(delta)

	# Pugni <-> pistola (click centrale o pulsante touch); la rotellina del
	# mouse passa da _input -> WeaponManager.cycle_weapon().
	if not phone_out and Input.is_action_just_pressed("melee"):
		WeaponManager.toggle_melee()
	# Sparo (tieni premuto per fuoco automatico) e ricarica: con un prop in
	# mano il click lancia il prop invece di sparare.
	if not phone_out and not is_viewmodel_busy() and Input.is_action_pressed("shoot") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var active := WeaponManager.current
		if active != null:
			active.shoot()
	if not phone_out:
		# Slot armi sulla fila numerica superiore (1/2/3).
		for slot in range(3):
			if Input.is_action_just_pressed("weapon_%d" % (slot + 1)):
				WeaponManager.select_slot(slot)
	if not phone_out and _grabbed == null and Input.is_action_just_pressed("reload"):
		reload()
	if not phone_out and Input.is_action_just_pressed("drink"):
		drink()
	if not phone_out and Input.is_action_just_pressed("smoke"):
		smoke()
	if not phone_out and Input.is_action_just_pressed("weapon_inspect"):
		if WeaponManager.current != null:
			WeaponManager.current.play_inspect()
	if not phone_out and Input.is_action_just_pressed("flashlight"):
		WeaponManager.toggle_flashlight()
	# Gesti a mani nude ripristinati: + = MO (grab_L sinistra),
	# - = TE (push_R destra). Passano ai pugni se serve.
	if not phone_out and Input.is_action_just_pressed("mo"):
		_do_hand_gesture("mo")
	if not phone_out and Input.is_action_just_pressed("te"):
		_do_hand_gesture("te")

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
	WeaponManager.refresh()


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
	# Comando del telefono: P lo tira fuori e lo rimette
	# in tasca. Il blocco del movimento durante una missione non deve disabilitare
	# il telefono: toggle_phone() gestisce gia' phone_locked quando una sequenza
	# richiede che il telefono resti aperto.
	if event is InputEventKey and event.pressed and not event.echo and not is_dead and not get_tree().paused:
		# P: unico tasto del telefono (apre e chiude). Niente frecce dedicate.
		if event.is_action_pressed("phone"):
			if not (phone_out and phone_locked):
				toggle_phone()
			get_viewport().set_input_as_handled()
			return
		# I: inventario = telefono aperto direttamente sulla pagina.
		if event.is_action_pressed("inventory") and not phone_out and not story_movement_locked:
			toggle_phone()
			if phone_out:
				phone_ui.show_page("inventario")
			get_viewport().set_input_as_handled()
			return
		# J: diario = pannello missioni esistente, in pausa finché è aperto.
		if event.is_action_pressed("journal") and not phone_out:
			_open_journal()
			get_viewport().set_input_as_handled()
			return
		# 0: prova della meccanica Vice - cambia il personaggio giocabile.
		# (physical_keycode: sulle tastiere italiane la riga numeri e' Shift+tasto)
		if (event.keycode == KEY_0 or event.physical_keycode == KEY_0 or event.keycode == KEY_KP_0) and not phone_out:
			_cycle_vice_character()
			get_viewport().set_input_as_handled()
			return
		# 9 (debug): evoca Roger davanti al giocatore, sul pavimento.
		if (event.keycode == KEY_9 or event.physical_keycode == KEY_9 or event.keycode == KEY_KP_9) and not phone_out:
			var fwd := -global_transform.basis.z
			fwd.y = 0.0
			fwd = fwd.normalized()
			var at := global_position + fwd * 2.0
			var from := at + Vector3.UP * 3.0
			var q := PhysicsRayQueryParameters3D.create(from, at - Vector3.UP * 5.0)
			q.exclude = [get_rid()]
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.7:
				at = hit["position"] as Vector3
			StoryNpc.spawn_roger(get_parent(), at)
			get_viewport().set_input_as_handled()
			return
	# M (o pulsante touch): apre/chiude la mappa a schermo intero (atlas della
	# citta'). La mappa mette in pausa il gioco, quindi va gestita da
	# evento: in _process non si riceverebbe piu' il tasto una volta aperta.
	# is_action_pressed copre sia KEY_M sia l'Input.action_press del touch.
	if event.is_action_pressed("map") and not is_dead and not phone_out and map_ui != null:
		if map_ui.is_open or not get_tree().paused:
			map_ui.toggle()
			get_viewport().set_input_as_handled()
			return
	if phone_out and (event is InputEventMouseMotion or event is InputEventMouseButton):
		_phone_forward(event)
		return
	# Rotellina del mouse: cambia arma (pistola <-> pugni). Ignorata con
	# telefono aperto, da morti o durante i movimenti bloccati dalla storia.
	if event is InputEventMouseButton and event.pressed and not is_dead and not phone_out:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			WeaponManager.cycle_weapon(-1)
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			WeaponManager.cycle_weapon(1)
			get_viewport().set_input_as_handled()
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


var minimap: MiniMap

# Minimappa in alto a sinistra (riferimento definitivo).
func _setup_minimap() -> void:
	minimap = MiniMap.new()
	minimap.add_to_group("tutorial_minimap")   # bersaglio stabile del tutorial
	minimap.player = self
	ui.add_child(minimap)
	_layout_minimap()
	get_viewport().size_changed.connect(_layout_minimap)
	# Mappa a schermo intero (tasto M), sopra l'HUD e sotto il menu di pausa
	map_ui = FullMap.new()
	map_ui.player = self
	ui.add_child(map_ui)


func _layout_minimap() -> void:
	if not is_instance_valid(minimap):
		return
	var vp := get_viewport().get_visible_rect().size
	var ins := TouchControls.safe_insets(vp)
	minimap.position = Vector2(
		MiniMap.RADAR_MARGIN + ins.x,
		MiniMap.RADAR_MARGIN + ins.y
	)


func set_waypoint(world: Vector3) -> void:
	has_waypoint = true
	# Il faro sta sul terreno vero: il paese scalato ha dislivelli di decine di
	# unita' e un waypoint lasciato a Y=0 sparirebbe sotto le colline.
	var space := get_world_3d().direct_space_state
	# Prima si cerca il pavimento vicino alla quota richiesta: negli interni
	# (Sanatorio) il raggio lungo colpisce il soffitto e il faro sparisce.
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(world.x, world.y + 2.0, world.z),
		Vector3(world.x, world.y - 6.0, world.z),
		1
	))
	if hit.is_empty():
		hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(world.x, 160.0, world.z),
			Vector3(world.x, -160.0, world.z),
			1
		))
	if not hit.is_empty():
		world.y = float(hit["position"].y)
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
		# Prima si chiude il segnaposto raggiunto, poi si annuncia l'arrivo:
		# cosi' un gestore che imposta il segnaposto successivo (missioni a piu'
		# tappe) non se lo vede cancellare subito dopo.
		clear_waypoint(true)
		waypoint_reached.emit(reached_position)


# Usato dai veicoli: nasconde/mostra il viewmodel (pistola/pugni/prop).
func set_viewmodel_visible(value: bool) -> void:
	viewmodel_hidden = not value
	WeaponManager.refresh()


func is_viewmodel_visible() -> bool:
	return not viewmodel_hidden


# True mentre le mani sono occupate (prop in mano, oggetto afferrato, bevuta).
func is_viewmodel_busy() -> bool:
	return _grabbed != null or hands_drinking or WeaponManager.survivor_active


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
	phone_ui.scene_requested.connect(_on_scene_requested)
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


func _make_footstep_sound(kind: int = HitSurface.Kind.CONCRETE) -> AudioStreamWAV:
	if _footstep_streams.has(kind):
		return _footstep_streams[kind]
	var wav := AudioStreamWAV.new()
	var rate := 22050
	var duration := 0.105
	var count := int(rate * duration)
	var samples := PackedByteArray()
	for i in range(count):
		var t := float(i) / rate
		var frac := float(i) / count
		var value := 0.0
		match kind:
			HitSurface.Kind.METAL:
				# Lamiera: botta piu' alta, scricchiolio e un ping residuo.
				var env_m := pow(1.0 - frac, 2.6)
				var freq_m := lerpf(260.0, 150.0, frac)
				value = (sin(TAU * freq_m * t) * 0.34 + sin(TAU * 2093.0 * t) * exp(-t * 30.0) * 0.16
					+ randf_range(-1.0, 1.0) * 0.3) * env_m
			HitSurface.Kind.WOOD:
				# Legno: thock secco, meno grana, decadimento medio.
				var env_w := pow(1.0 - frac, 2.2)
				var freq_w := lerpf(210.0, 95.0, frac)
				value = (sin(TAU * freq_w * t) * 0.62 + randf_range(-1.0, 1.0) * 0.1) * env_w
			_:
				# Cemento/asfalto/default: il suono di sempre, invariato.
				var envelope := pow(1.0 - frac, 3.2)
				var frequency := lerpf(105.0, 58.0, frac)
				var tone := sin(TAU * frequency * t) * 0.58
				var grit := randf_range(-1.0, 1.0) * 0.22
				value = (tone + grit) * envelope / 0.42
		value = clampf(value * 0.42, -1.0, 1.0)
		var sample := int(value * 32767.0)
		samples.append(sample & 0xff)
		samples.append((sample >> 8) & 0xff)
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = samples
	_footstep_streams[kind] = wav
	return wav


# Superficie sotto i piedi: stesso resolver degli impatti (meta/gruppo/default).
func _floor_surface() -> int:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 0.4, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -1.4, 0.0))
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return HitSurface.Kind.CONCRETE
	return HitSurface.resolve(hit["collider"])


func _play_footstep(horizontal_speed: float, heavy: bool = false) -> void:
	if phone_out or not is_on_floor() or footstep_player == null:
		return
	footstep_player.stream = _make_footstep_sound(_floor_surface())
	footstep_player.volume_db = -9.0 if heavy else -13.0
	var speed_factor := 0.72 if heavy else clampf(horizontal_speed / maxf(speed, 0.1), 0.82, 1.28)
	footstep_player.pitch_scale = randf_range(0.92, 1.06) * speed_factor
	footstep_player.play()


func _setup_viewmodel_hands() -> void:
	# Telefono in vista: prop sotto la camera, animato in toggle_phone.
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
	body_mat.albedo_color = Color(0.10, 0.09, 0.08)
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
	phone_screen_mat.albedo_color = Color(0.30, 0.22, 0.26)
	screen.material_override = phone_screen_mat
	phone_screen = screen
	phone_prop.add_child(screen)
	phone_prop.visible = false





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


# Diario/obiettivi: riusa il pannello missioni del menu di pausa.
func _open_journal() -> void:
	var host: Node = get_tree().current_scene
	if host == null:
		return
	var panel := (load(GamePaths.SCENE_MISSIONS) as PackedScene).instantiate() as MissionsPanel
	if panel == null:
		return
	host.add_child(panel)
	panel.closed.connect(func() -> void:
		get_tree().paused = false
		panel.queue_free()
		if not is_dead:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	panel.open()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# Prova della meccanica Vice (tasto 0): alterna il personaggio giocabile e lo
# annuncia. La predisposizione vera sta in scripts/characters/vice.gd.
func _cycle_vice_character() -> void:
	var next: StringName = &"toto" if Vice.current_id() == &"peppe" else &"peppe"
	if Vice.set_character(next):
		UIFeedback.notify("PERSONAGGIO: %s" % str(Vice.current_character().get("name", next)), {"kind": "info", "id": "vice"})


func toggle_phone() -> void:
	if phone_locked and phone_out:
		return
	phone_out = not phone_out
	if phone_out:
		zoomed = false
		look_back_t = 0.0
	else:
		MusicUnlockController.reset()   # sequenza cheat azzerata uscendo dal telefono
	if phone_tween != null and phone_tween.is_valid():
		phone_tween.kill()
	var dn := get_tree().get_first_node_in_group("day_night") as NoirRender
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
	ui.visible = not phone_out  # niente HUD: solo il telefono
	phone_prop.visible = true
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
	# Vecchia animazione: il telefono sale dal basso a destra al centro, davanti agli occhi.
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
	WeaponManager.sync()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if phone_out else Input.MOUSE_MODE_CAPTURED
	if phone_out:
		get_viewport().warp_mouse(get_viewport().get_visible_rect().size / 2.0)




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


# Teletrasporti di debug: "town" riporta al punto di partenza della citta'.
# Dal telefono (debug): cambio mappa con transizione/caricamento esistenti.
func _on_scene_requested(path: String) -> void:
	if is_dead or path == "":
		return
	var cur := get_tree().current_scene
	if cur != null and cur.scene_file_path == path:
		# Reset della mappa test: ricarica la scena (stateless per costruzione).
		if path == GamePaths.SCENE_TEST_MAP:
			Engine.time_scale = 1.0
			get_tree().reload_current_scene()
		return
	if phone_out:
		toggle_phone()
	if path == GamePaths.SCENE_TEST_MAP and cur != null and cur.has_method("capture_save_state"):
		StoryManager.pending_game_state = cur.call("capture_save_state")
	SceneTransition.go(path, true)


func _on_mission_launch_requested(mission_id: String) -> void:
	if phone_out:
		toggle_phone()
	StoryManager.mission_manager.launch_debug(mission_id)


func _on_teleport_requested(destination: String) -> void:
	# Se siamo a bordo, scendiamo prima: il controller veicolo riscriverebbe la
	# posizione del player a ogni physics frame, riportandolo indietro.
	if current_vehicle != null and is_instance_valid(current_vehicle) and current_vehicle.has_method("exit_vehicle"):
		current_vehicle.call("exit_vehicle")
	var map := get_tree().get_first_node_in_group("game_map") as GameMap
	if map == null:
		phone_ui.show_toast("MAPPA NON DISPONIBILE")
		return
	for entry: Dictionary in PhoneData.TELEPORTS:
		if str(entry.get("key", "")) != destination or not entry.has("pos"):
			continue
		var target: Vector3 = entry["pos"]
		var ground_y := 0.07
		var space := get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(target.x, 160.0, target.z),
			Vector3(target.x, -160.0, target.z),
			1
		)
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			ground_y = float(hit["position"].y) + 0.05
		global_position = Vector3(target.x, ground_y, target.z)
		velocity = Vector3.ZERO
		look_accum = Vector2.ZERO
		if phone_out:
			toggle_phone()
		return
	global_position = map.get_spawn_point()
	velocity = Vector3.ZERO
	look_accum = Vector2.ZERO
	rotation.y = 0.0
	camera.rotation = Vector3.ZERO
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
	mat.albedo_color = Color(0.46, 0.32, 0.22)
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
	label_mat.albedo_color = Color(0.83, 0.78, 0.70)
	var tennent_tex := load("res://assets/images/props/tennents_label.png") as Texture2D if ResourceLoader.exists("res://assets/images/props/tennents_label.png") else null
	if tennent_tex != null:
		label_mat.albedo_texture = tennent_tex
		label_mat.albedo_color = Color.WHITE
	label_mesh.material_override = label_mat
	beer_prop.add_child(label_mesh)
	beer_prop.visible = false


# Bevuta: la bottiglia e' un prop sotto la camera che sale verso la bocca.
func _animate_beer() -> void:
	if beer_prop == null or hands_drinking:
		return
	hands_drinking = true
	WeaponManager.refresh()

	var rest_pos := Vector3(-0.15, -0.42, -0.50)
	var drink_pos := Vector3(-0.06, -0.10, -0.34)   # verso la bocca
	beer_prop.visible = true
	_set_viewmodel_layers(beer_prop, 1)   # visibile alla camera anche dopo _exclude_viewmodel_from_lantern()
	beer_prop.position = rest_pos
	beer_prop.rotation_degrees = Vector3(0.0, 0.0, -18.0)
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
	WeaponManager.refresh()


var _gesture_tween: Tween


# MO (+) grab con la sinistra, TE (-) spinta con la destra: animazione
# procedurale sul viewmodel pugni di WeaponManager (niente rig esterno).
func _do_hand_gesture(kind: String) -> void:
	if phone_out or is_dead or story_movement_locked or current_vehicle != null:
		return
	WeaponManager.set_melee(true)
	var fists := WeaponManager.fists
	if fists == null:
		return
	var fist_name := "FistL" if kind == "mo" else "FistR"
	var fist := fists.find_child(fist_name, true, false) as Node3D
	if fist == null:
		return
	var base_pos := fist.position
	var base_rot := fist.rotation
	if _gesture_tween != null and _gesture_tween.is_valid():
		_gesture_tween.kill()
	fist.position = base_pos
	fist.rotation = base_rot
	var tw := create_tween()
	_gesture_tween = tw
	if kind == "mo":
		var grab_pos := base_pos + Vector3(0.10, 0.14, -0.10)
		tw.tween_property(fist, "position", grab_pos, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(fist, "rotation:x", base_rot.x - deg_to_rad(38.0), 0.13)
		tw.tween_interval(0.16)
		tw.tween_property(fist, "position", base_pos, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(fist, "rotation:x", base_rot.x, 0.28)
	else:
		var push_pos := base_pos + Vector3(-0.06, 0.05, -0.22)
		tw.tween_property(fist, "position", push_pos, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(fist, "rotation:x", base_rot.x - deg_to_rad(22.0), 0.09)
		tw.tween_interval(0.10)
		tw.tween_property(fist, "position", base_pos, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(fist, "rotation:x", base_rot.x, 0.32)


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
	ember.material_override = _simple_material(Color(0.85, 0.32, 0.10), true)
	cigarette_prop.add_child(ember)
	# Pacchetto Lucky Strike accanto alla sigaretta.
	var pack := MeshInstance3D.new()
	var pack_mesh := BoxMesh.new()
	pack_mesh.size = Vector3(0.055, 0.08, 0.018)
	pack.mesh = pack_mesh
	pack.position = Vector3(0.065, -0.035, 0.015)
	pack.rotation_degrees = Vector3(0.0, -18.0, -8.0)
	var pack_mat := StandardMaterial3D.new()
	pack_mat.albedo_color = Color.WHITE
	var pack_tex := load("res://assets/images/props/lucky_strike_pack.png") as Texture2D if ResourceLoader.exists("res://assets/images/props/lucky_strike_pack.png") else null
	if pack_tex != null:
		pack_mat.albedo_texture = pack_tex
	pack.material_override = pack_mat
	cigarette_prop.add_child(pack)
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
		UIFeedback.notify_warn("hai finito le sigarette", "no_cigarettes")
		return
	Inventory.remove("sigaretta", 1)
	sfaso = maxf(0.0, sfaso - 0.30)
	PlayerStats.add(&"cigarettes")
	var used_survivor := WeaponManager.show_survivor_context("lighter_ignite", "")
	var rest_pos := Vector3(0.0, -0.42, -0.50)
	var smoke_pos := Vector3(-0.02, -0.10, -0.34)
	cigarette_prop.visible = true
	_set_viewmodel_layers(cigarette_prop, 1)

	cigarette_prop.position = rest_pos
	cigarette_prop.rotation_degrees = Vector3(0.0, 0.0, -24.0)
	if action_tween != null and action_tween.is_valid():
		action_tween.kill()
	action_tween = create_tween()
	action_tween.tween_property(cigarette_prop, "position", smoke_pos, 0.24).set_trans(Tween.TRANS_EXPO)
	action_tween.parallel().tween_property(cigarette_prop, "rotation_degrees", Vector3(-12, 0, -8), 0.24)
	action_tween.tween_interval(0.55)
	if used_survivor:
		action_tween.tween_callback(func(): WeaponManager.show_survivor_context("lighter_close", ""))
	action_tween.tween_property(cigarette_prop, "position", rest_pos, 0.25)
	action_tween.tween_callback(func():
		cigarette_prop.visible = false
		)
	ui.play_sfx(GamePaths.SFX_SMOKE)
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
	# Flinch limitato (Fase 7): roll/decay in _update_bob, non ruba la mira.
	_flinch_k = 0.4 if GameSettings.reduce_shake else 1.0
	if randf() < 0.5:
		ui.splat_screen(1)
	# Bestemmia di dolore: parte anche sul colpo mortale, perche' die() non
	# riproduce nulla di suo (solo slow-mo e transizione al game over).
	_say_hit_bastemia()
	if health <= 0:
		die()


func die() -> void:
	is_dead = true
	WeaponManager.refresh()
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


# Chiamata dall'arma: consuma un colpo della pistola (i pugni non consumano).
func try_use_ammo() -> bool:
	if WeaponManager.is_melee:
		return true
	var w := WeaponManager.primary
	if w == null or reloading:
		return false
	if not w.consume_ammo():
		return false
	PlayerStats.add(&"shots")
	WeaponManager.refresh_hud()
	# Caricatore vuoto: ricarica automatica
	if w.needs_reload():
		reload.call_deferred()
	return true


# Barks del protagonista (Fase 7): brevi, contestuali, cooldown globale,
# mai la stessa frase due volte di fila. Priorita' gestita dal cooldown.



func reload() -> void:
	if WeaponManager.is_melee:
		return
	var w := WeaponManager.current
	if w == null or reloading or w.ammo >= w.mag_size or is_dead:
		return
	reloading = true
	# Animazione: l'arma scende, si ricarica (dip + manipolazioni), risale
	var base: Vector3 = w.base_position
	var duration := 0.7 / (1.0 + sfaso * 0.3)
	w.reload_dip = 0.13
	w.play_manipulation(&"reload")
	w.play_reload_anim()
	var tw := create_tween()
	tw.tween_property(w, "base_position", base + Vector3(0.0, -0.22, 0.05), duration * 0.4).set_trans(Tween.TRANS_QUAD)
	tw.tween_interval(duration * 0.2)
	tw.tween_property(w, "base_position", base, duration * 0.4).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	var dtw := create_tween()
	dtw.tween_property(w, "reload_dip", 0.04, duration * 0.55)
	dtw.tween_property(w, "reload_dip", 0.0, duration * 0.45)
	await get_tree().create_timer(duration, false).timeout
	w.base_position = base
	w.reload_dip = 0.0
	w.play_manipulation(&"draw")
	w.refill_ammo()
	reloading = false
	WeaponManager.sync()
	ui.pulse_ammo()


func add_ammo(count: int) -> void:
	var w := WeaponManager.primary
	if w == null:
		return
	w.setup_ammo(w.ammo + count)
	WeaponManager.sync()
	ui.pulse_ammo()


# Chiamata da Enemy quando muore: statistiche e avanzamento missioni, basta.
func on_enemy_killed(counts_for_missions: bool = true) -> void:
	ui.splat_screen(1)
	money += 2.50
	PlayerStats.add(&"kills")
	PlayerStats.add(&"money_earned", 2.5)
	sfaso = clampf(sfaso + 0.015, 0.0, 1.0)
	ui.update_vitals(money, drunkenness, sfaso)
	if counts_for_missions:
		StoryManager.report_event("kill")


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
		ui.play_sfx(GamePaths.SFX_CASH_FAIL)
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
	StoryManager.report_event("drink")
	PlayerStats.add(&"beers")
	if paid:
		PlayerStats.add(&"money_spent", 3.5)
		# Il pagamento compare e suona sul display solo dopo 10 secondi
		ui.queue_spend(3.5, 10.0, GamePaths.SFX_CASH_SPEND)
	var sound_length := ui.play_sfx(GamePaths.SFX_DRINK)
	_animate_beer()
	ui.update_vitals(money, drunkenness, sfaso)
	# La musica di sottofondo si abbassa per un attimo e poi risale
	var music := get_tree().get_first_node_in_group("music") as MusicPlayer
	if music != null:
		music.duck(maxf(1.5, sound_length))


# Camera: in prima persona sta negli occhi, in terza dietro le spalle (senza finire dentro i muri).
# Il click della rotellina apre il telefono; il tasto centrale non e' piu' dedicato allo sguardo all'indietro.
# Col telefono in mano la camera e' bloccata sugli occhi del personaggio (anche dalla terza persona).
# Offset avanti della camera, compensato sul FOV: a FOV largo la camera
# sta piu' vicina alla testa (le mani restano alla stessa taglia a schermo),
# a FOV stretto/ADS piu' avanti (mani meno deformate). Clamp minimo per
# tenere la testa fuori dal near-plane anche a 110 gradi.
func _camera_forward_offset() -> float:
	return 0.0


# Altezza occhi locale: in mira (corpo unico) scende verso la linea dell'arma
# (la posa Aim_Neutral tiene la pistola al petto, non agli occhi); mani nude /
# telefono scendono solo alla linea del mento, mai dentro il torace.
func _camera_eye_y() -> float:
	return camera_target_y


# Pivot camera: gli occhi ruotano attorno al collo col pitch della visuale
# (stesso quaternione della camera), cosi' testa e petto restano dietro il
# piano camera a ogni inclinazione invece di venir attraversati guardando
# in su. Usato da _update_camera:
# un solo punto di verita' per la posizione degli occhi.
func _camera_pivot() -> Vector3:
	var eye_y := _camera_eye_y()
	var rest := Vector3(0.0, eye_y, -_camera_forward_offset())
	var center := Vector3(0.0, eye_y - CAMERA_NECK_DROP, 0.0)
	var q := Quaternion(Vector3.RIGHT, camera.rotation.x)
	return center + q * (rest - center)


func _update_camera(delta: float) -> void:
	var pivot := _camera_pivot()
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
	# Respiro: lento da fermo, affannoso quando corri, sei sfasato o ferito (Fase 7)
	var hp_frac_b := clampf(float(health) / maxf(float(max_health), 1.0), 0.0, 1.0)
	breath_time += delta * (1.2 + sfaso * 0.9 + bob_amount * 0.9 + (1.0 - hp_frac_b) * 1.3)
	var breath_amp := 0.002 * (1.0 + bob_amount * 0.6 + (1.0 - hp_frac_b) * 1.2)
	# Atterraggio: la visuale "cede" in proporzione alla caduta
	if is_on_floor() and not was_on_floor:
		land_dip = clampf(-pre_slide_vy * 0.002, 0.0, 0.018)
		# Tonfo d'atterraggio: variante pesante del passo, sulla superficie vera.
		if -pre_slide_vy > 2.0:
			_play_footstep(0.0, true)
		# Botta di FOV all'impatto: stessa logica dei kick di dolore/sparo, si riassorbe da sola.
		camera.fov += wobble_land_fov * wobble_strength * clampf(-pre_slide_vy / 6.0, 0.3, 1.0)
	was_on_floor = is_on_floor()
	land_dip = move_toward(land_dip, 0.0, delta * 0.2)
	var wobble := wobble_strength
	camera.v_offset = (absf(sin(bob_time * 0.5)) * 2.0 - 1.0) * BOB_VERTICAL * wobble * bob_amount * run_bob + sin(breath_time) * breath_amp - land_dip
	camera.h_offset = cos(bob_time * 0.5) * BOB_SWAY * wobble * bob_amount * run_bob + sin(sway_time * 0.48) * 0.0015
	# Tonfo del passo: un affondamento secco e uno scarto laterale che si spengono in un attimo.
	camera.v_offset -= step_wobble * wobble_step_dip * wobble * bob_amount
	camera.h_offset += step_side * step_wobble * wobble_step_dip * 0.6 * wobble * bob_amount
	# Il busto accompagna le curve: una lieve inclinazione segue la velocità laterale,
	# non soltanto il tasto premuto, così il movimento conserva inerzia anche quando molli lo stick.
	var lateral_speed := velocity.dot(global_transform.basis.x)
	var lateral_ratio := clampf(lateral_speed / maxf(speed * sprint_multiplier, 0.1), -1.0, 1.0)
	var strafe_lean := -lateral_ratio * 0.008   # inclinazione minima: si corre dritti, come in Doom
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
	var target_roll := step_lean + strafe_lean + input_lean + dream_roll
	target_roll += step_side * step_wobble * wobble_step_roll * wobble * bob_amount
	target_roll += move_lean * wobble_move_lean * wobble
	target_roll -= turn_lean * wobble_turn_lean * wobble
	camera.rotation.z = lerpf(camera.rotation.z, target_roll, minf(1.0, 4.8 * delta))
	camera.h_offset += -lateral_speed * 0.0015
	camera.h_offset += sin(sway_time * 0.31 + 0.8) * 0.0022 * idle_amount
	camera.v_offset += sin(sway_time * 0.22) * 0.0012 * idle_amount
	# Flinch da danno: piccolo roll + affondo, decade in ~0.25s (Fase 7).
	_flinch_k = move_toward(_flinch_k, 0.0, delta * 4.0)
	if _flinch_k > 0.0:
		camera.rotation.z += _flinch_k * 0.04
		camera.v_offset += _flinch_k * 0.008
	if shake > 0.0:
		# decay in tempo reale: con l'hit-stop (time_scale 0.02) lo shake scalato
		# resterebbe bloccato fuori centro per secondi. Same pattern di back_dt.
		shake = maxf(0.0, shake - delta / maxf(Engine.time_scale, 0.05))
		var st := Time.get_ticks_msec() * 0.001
		var shake_k := 0.25 if GameSettings.reduce_shake else 1.0
		camera.h_offset += (sin(st * 47.0) * 0.6 + sin(st * 31.0 + 1.3) * 0.4) * shake * 0.12 * shake_k
		camera.v_offset += (sin(st * 41.0 + 0.7) * 0.6 + sin(st * 27.0) * 0.4) * shake * 0.12 * shake_k


# Presa prop (adattata dal GrabController del kit FPS Controller): G prende/
# lascia un RigidBody3D del gruppo "movable" davanti alla camera, click = lancio.
func _update_grab(delta: float) -> void:
	if _grabbed != null and (phone_out or is_dead or story_movement_locked or current_vehicle != null):
		_drop_grabbed(false)
		return
	if not phone_out and Input.is_action_just_pressed("grab"):
		if _grabbed != null:
			_drop_grabbed(false)
		else:
			_try_grab()
	if _grabbed == null:
		return
	if Input.is_action_just_pressed("shoot") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_drop_grabbed(true)
		return
	var cam_dir := -camera.global_transform.basis.z
	var target := camera.global_position + cam_dir * 1.7 + Vector3.DOWN * 0.15
	var w := 1.0 - exp(-18.0 * delta)
	_grabbed.global_position = _grabbed.global_position.lerp(target, w)


func _try_grab() -> void:
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * 2.6
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var body := hit.collider as RigidBody3D
	if body == null or not body.is_in_group("movable"):
		return
	_grabbed = body
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.freeze = true
	body.linear_velocity = Vector3.ZERO
	WeaponManager.refresh()


func _drop_grabbed(thrown: bool) -> void:
	if _grabbed == null:
		return
	var b := _grabbed
	_grabbed = null
	b.freeze = false
	if thrown:
		b.linear_velocity = -camera.global_transform.basis.z * 8.0 + Vector3.UP * 2.0
	WeaponManager.refresh()


# Tieni premuto C (o Ctrl) per accovacciarti; ci si rialza solo se sopra la testa c'e' spazio
func _update_crouch(delta: float) -> void:
	# Slide (innesto dal kit FPS Controller): crouch a tutta velocita' = scivolata.
	if sliding:
		_slide_time -= delta
		if _slide_time <= 0.0 or not is_on_floor() or Input.is_action_just_pressed("jump"):
			sliding = false
	elif Input.is_action_just_pressed("crouch") and is_on_floor() and not phone_out and not Input.is_action_just_pressed("jump"):
		var flat_spd := Vector2(velocity.x, velocity.z)
		if flat_spd.length() > current_move_speed * 1.05:
			sliding = true
			_slide_time = 0.6
			_slide_dir = Vector3(flat_spd.x, 0.0, flat_spd.y).normalized()
	if _dive_prone > 0.55:
		is_crouching = true   # atterrato prono: resta giu' finche' non si rialza
	elif sliding:
		is_crouching = true
	elif Input.is_action_pressed("crouch"):
		is_crouching = true
	elif is_crouching and not ceiling_ray.is_colliding():
		is_crouching = false

	var target_height := CROUCH_HEIGHT if is_crouching else STAND_HEIGHT
	var target_camera_y := CROUCH_CAMERA_Y if is_crouching else STAND_CAMERA_Y
	# Aggiorno la capsula solo quando cambia, non a ogni frame
	if not is_equal_approx(capsule.height, target_height):
		capsule.height = target_height
		collision_shape.position.y = target_height / 2.0
	camera_target_y = target_camera_y - 0.20 * _dive_prone


# Velocita': piu' lenta da accovacciati, piu' veloce tenendo premuto Shift (solo avanzando)
# --- Gola di muco (SHIFT: carica/rilascia) ------------------------------------
# Effetti veri (se presenti) stanno in assets/audio/interfaccia/ (spit.mp3) e
# assets/effects/mucus/ (vedi i README li' dentro); qui fallback procedurali.

func _mucus_file_stream(path: String) -> AudioStream:
	var p := GamePaths.resolve_sfx(path)
	if p != "":
		return load(p) as AudioStream
	return null


func _setup_mucus() -> void:
	_mucus_charge_player = AudioStreamPlayer.new()
	_mucus_charge_player.name = "MucusCharge"
	_mucus_charge_player.bus = GameSettings.BUS_SFX
	_mucus_charge_player.volume_db = -12.0
	var charge_file := _mucus_file_stream(GamePaths.SFX_MUCUS_CHARGE)
	_mucus_charge_player.stream = charge_file if charge_file != null else AmbienceSynth.make_loop(&"mucus_charge")
	add_child(_mucus_charge_player)
	_mucus_sfx_player = AudioStreamPlayer.new()
	_mucus_sfx_player.name = "MucusSfx"
	_mucus_sfx_player.bus = GameSettings.BUS_SFX
	_mucus_sfx_player.volume_db = -8.0
	add_child(_mucus_sfx_player)
	_dive_sfx_player = AudioStreamPlayer.new()
	_dive_sfx_player.name = "DiveSfx"
	_dive_sfx_player.bus = GameSettings.BUS_SFX
	_dive_sfx_player.volume_db = -4.0
	add_child(_dive_sfx_player)
	# Globo in vista che cresce con la carica (feedback fisico, stile mani).
	_mucus_blob = MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.018
	bm.height = 0.036
	bm.radial_segments = 10
	bm.rings = 6
	_mucus_blob.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.45, 0.50, 0.22)
	bmat.roughness = 0.35
	bmat.emission_enabled = true
	bmat.emission = Color(0.30, 0.36, 0.13)
	bmat.emission_energy_multiplier = 0.3
	_mucus_blob.material_override = bmat
	_mucus_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mucus_blob.position = Vector3(0.20, -0.20, -0.38)
	_mucus_blob.visible = false
	camera.add_child(_mucus_blob)


func _update_mucus(delta: float) -> void:
	var want := mucus_enabled and not phone_out and not is_dead and not story_movement_locked and Input.is_action_pressed("spit")
	if want and not _mucus_charging:
		_mucus_charging = true
		_mucus_charge = 0.0
		_mucus_charge_player.play()
	if _mucus_charging:
		if want:
			_mucus_charge = minf(1.0, _mucus_charge + delta / maxf(mucus_charge_seconds, 0.05))
			_mucus_charge_player.pitch_scale = 0.75 + _mucus_charge * 0.7
			shake = maxf(shake, _mucus_charge * 0.012)
		else:
			_mucus_charging = false
			_mucus_charge_player.stop()
			if _mucus_charge >= MUCUS_MIN_CHARGE:
				_spit_mucus(_mucus_charge)
			_mucus_charge = 0.0
	if _mucus_blob != null and is_instance_valid(_mucus_blob):
		_mucus_blob.visible = _mucus_charging and _mucus_charge > 0.04
		if _mucus_blob.visible:
			# Compensazione FOV come le mani: stessa dimensione/punto a schermo.
			var bk := clampf(tan(deg_to_rad(clampf(camera.fov, 20.0, 150.0) * 0.5)) / tan(deg_to_rad(clampf(float(GameSettings.fov), 40.0, 120.0) * 0.5)), 0.6, 1.45)
			var s := (0.3 + _mucus_charge * 0.55) * bk * (1.0 + sin(Time.get_ticks_msec() * 0.03) * 0.06 * _mucus_charge)
			_mucus_blob.scale = Vector3.ONE * s
			_mucus_blob.position = Vector3(0.20, -0.20, -0.38) / bk
	if ui != null and ui.has_method("set_mucus_charge"):
		ui.set_mucus_charge(_mucus_charge if _mucus_charging else 0.0)


func _spit_mucus(charge: float) -> void:
	var proj: MucusProjectile
	if ResourceLoader.exists(GamePaths.SCENE_MUCUS_PROJECTILE):
		proj = (load(GamePaths.SCENE_MUCUS_PROJECTILE) as PackedScene).instantiate() as MucusProjectile
	if proj == null:
		proj = MucusProjectile.new()
	var dir := -camera.global_transform.basis.z
	proj.velocity = dir * (13.0 + charge * 9.0) + camera.global_transform.basis.y * 0.8
	proj.damage = mucus_damage
	proj.owner_player = self
	var host: Node = get_tree().current_scene
	if host == null:
		host = get_tree().root
	host.add_child(proj)
	proj.global_position = camera.global_position + dir * 0.45 + Vector3.DOWN * 0.05
	# (niente collision exception: l'Area3D non le ha; il proiettile ignora
	# il proprietario nel suo _on_body_entered.)
	var spit_file := _mucus_file_stream(GamePaths.SFX_MUCUS_SPIT)
	_mucus_sfx_player.stream = spit_file if spit_file != null else AmbienceSynth.make_one_shot(&"mucus_spit")
	_mucus_sfx_player.pitch_scale = randf_range(0.95, 1.08)
	_mucus_sfx_player.play()
	camera.rotation.x = clampf(camera.rotation.x + 0.012 * charge, -1.5, 1.5)


# --- Tuffo bullet-time (Invio tenuto 1 s) ------------------------------------

func _film_node() -> Node:
	return get_tree().root.get_node_or_null("NoirFilmFX")


func _start_dive() -> void:
	var now := Time.get_ticks_msec()
	if _dive_active or now < _dive_cd_until or is_dead or phone_out or story_movement_locked:
		return
	if not is_on_floor():
		return
	_dive_active = true
	_dive_phase = 0
	_dive_phase_ms = now
	_dive_until = now + DIVE_DURATION_MSEC
	Engine.time_scale = DIVE_TIME_SCALE
	# Fase 1 (salto): su verticale, il tuffo in avanti arriva alla fase 2.
	velocity.y = 5.0
	_set_enemy_glow(true)
	if ui != null and ui.has_method("set_dive_progress"):
		ui.set_dive_progress(1.0)


# «S'AFFUNNA'!!!»: voce utente affunnu.mp3 nel drop-in, se presente.
# Parte all'istante della pressione, un secondo prima dell'effetto.
func _play_dive_voice() -> void:
	if _dive_sfx_player == null:
		return
	var dive_stream := GamePaths.load_sfx(GamePaths.SFX_DIVE)
	if dive_stream != null:
		_dive_sfx_player.stream = dive_stream
		_dive_sfx_player.play()


func _end_dive(now: int) -> void:
	_dive_active = false
	_dive_cd_until = now + DIVE_COOLDOWN_MSEC
	_dive_recover_until = now + DIVE_RECOVER_MSEC
	Engine.time_scale = 1.0
	_set_enemy_glow(false)


func _update_dive() -> void:
	var now := Time.get_ticks_msec()
	var real_dt := clampf(float(now - _dive_last_ms) / 1000.0, 0.0, 0.1)
	_dive_last_ms = now
	if _dive_active and (is_dead or now >= _dive_until):
		_end_dive(now)
	# Fase 2 (tuffo): dal culmine del salto, balzo in avanti e giu'.
	if _dive_active and _dive_phase == 0 and now - _dive_phase_ms >= DIVE_JUMP_MSEC:
		_dive_phase = 1
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		flat = fwd * maxf(flat.length(), current_move_speed) + fwd * 3.5
		velocity.x = flat.x
		velocity.z = flat.z
		velocity.y = minf(velocity.y, 1.0) - 2.0
	# Prono: in aria meta' affondo, a terra (o in recupero) tutto giu'.
	var prone_target := 0.0
	if _dive_active:
		prone_target = 0.45 if not is_on_floor() else 1.0
	elif now < _dive_recover_until:
		prone_target = 1.0
	_dive_prone = move_toward(_dive_prone, prone_target, real_dt * 3.0)
	# Oscuramento schermo (FilmFX) + barra S'AFFUNNA che si svuota.
	var bullet_target := 1.0 if _dive_active else 0.0
	_bullet_amt = move_toward(_bullet_amt, bullet_target, real_dt * 3.0)
	var film := _film_node()
	if film != null and film.has_method("set_bullet_amount"):
		film.call("set_bullet_amount", _bullet_amt)
	if ui != null and ui.has_method("set_dive_progress"):
		var frac := clampf(float(_dive_until - now) / float(DIVE_DURATION_MSEC), 0.0, 1.0) if _dive_active else 0.0
		ui.set_dive_progress(frac)


# Glow nemici durante il tuffo: duplicati per-istanza con emissione rossa,
# originali ripristinati a fine effetto (mai i materiali condivisi del kit).
func _set_enemy_glow(on: bool) -> void:
	if not on:
		for entry in _glow_saved:
			var raw = entry[0]
			if raw == null or not is_instance_valid(raw):
				continue   # nemico morto/liberato durante il tuffo: mai castarlo
			if raw is OmniLight3D:
				var l := raw as OmniLight3D
				l.light_energy = float(entry[1])
				l.light_color = entry[2]
			else:
				var m3 := raw as MeshInstance3D
				if m3 != null:
					m3.set_surface_override_material(int(entry[1]), entry[2])
		_glow_saved.clear()
		return
	# Luci dei nemici: il corpo e' uno ShaderMaterial (niente emissione via
	# duplicato), ma la sua OmniLight si potenzia e tinge tutto di rosso caldo.
	for e in get_tree().get_nodes_in_group("enemy"):
		for l in e.find_children("*", "OmniLight3D", true, false):
			var ol := l as OmniLight3D
			if ol != null:
				_glow_saved.append([ol, ol.light_energy, ol.light_color])
				ol.light_energy = ol.light_energy * 4.0 + 1.5
				ol.light_color = Color(1.0, 0.35, 0.12)
	for e in get_tree().get_nodes_in_group("enemy"):
		for mi in e.find_children("*", "MeshInstance3D", true, false):
			var m3 := mi as MeshInstance3D
			if m3 == null or m3.mesh == null:
				continue
			for s in range(m3.mesh.get_surface_count()):
				var active := m3.get_active_material(s)
				if active is StandardMaterial3D:
					var dup := (active as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup.emission_enabled = true
					dup.emission = Color(1.0, 0.25, 0.08)
					dup.emission_energy_multiplier = 1.6
					_glow_saved.append([m3, s, m3.get_surface_override_material(s)])
					m3.set_surface_override_material(s, dup)
				elif active is ShaderMaterial:
					# Corpo nemico (lowpoly): tinta calda + flash = bagliore a schermo.
					var ssrc := active as ShaderMaterial
					var sdup := ssrc.duplicate() as ShaderMaterial
					var oc = ssrc.get_shader_parameter("albedo_color")
					if oc is Color:
						sdup.set_shader_parameter("albedo_color", (oc as Color).lerp(Color(1.0, 0.32, 0.10), 0.85))
					sdup.set_shader_parameter("flash", 0.5)
					_glow_saved.append([m3, s, m3.get_surface_override_material(s)])
					m3.set_surface_override_material(s, sdup)


func _get_move_speed(input_dir: Vector2) -> float:
	if _dive_active:
		return current_move_speed * 0.9   # rallentato anche il personaggio: stesso tempo del mondo
	if _mucus_charging:
		return current_move_speed * 0.45   # gola carica: si cammina lenti, niente sprint
	if is_crouching:
		return current_move_speed * crouch_multiplier
	if Input.is_action_pressed("sprint") and input_dir.y < 0.0:
		return current_move_speed * sprint_multiplier
	return current_move_speed


# --- Input map creata da codice, cosi' non serve configurarla a mano ---

func _setup_input_actions() -> void:
	# Tutte le azioni vengono dal registro centrale (scripts/core/input_registry.gd):
	# un input = un'azione, preferenze utente in user://controls.cfg.
	InputRegistry.ensure_actions()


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


# --- Rabbia: quando lo sfaso SALE il personaggio si arrabbia, il tempo rallenta
# e fa cose a caso (telefono, spari, bestemmie dalla cartella sfx/bastemii) ---

func _apply_time_scale() -> void:
	if is_dead:
		return
	# Arbitro unico del time_scale (chiamato ogni frame fisico da _update_rage):
	# telefono (0.04) > tuffo bullet-time (0.22) > rabbia > normale.
	var target := 1.0
	if phone_out:
		target = 0.04
	elif _dive_active:
		target = DIVE_TIME_SCALE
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


# Versione "da colpo subito": stessa regia audio (la cartella bastemii rende
# il suono una voce a bassa priorita'), con un cooldown minimo dedicato.
func _say_hit_bastemia() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_hit_bastemia_msec < BASTEMIA_HIT_COOLDOWN_MSEC:
		return
	if AudioDirector.voice_busy():
		return   # una voce in corso vince: si riprova al prossimo colpo
	_last_hit_bastemia_msec = now
	var path := GamePaths.random_bastemia()
	if path != "":
		AudioDirector.play(path, -3.0, randf_range(0.92, 1.06))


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
