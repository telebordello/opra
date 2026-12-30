extends Node3D

# Veicolo guidabile universale.
# Fisica: Godot-Easy-Vehicle-Physics (MIT) in addons/gevp -> sospensioni raycast,
# pneumatici brush, sterzo/traction/stability assist, cambio automatico, ABS.
# Tutto il resto (ingresso con F, camera, radio, HUD, interni) resta qui, cosi'
# Pandino e SUV condividono lo stesso controller di prima.

signal entered(vehicle: Node3D)
signal exited(vehicle: Node3D)

# --- Configurazione del mezzo (da impostare prima di add_child) ---
@export var display_name := "VEICOLO"
@export var model_path := ""
@export var target_length := 1.8            # lunghezza reale nel mondo, in metri
@export var model_yaw := PI                 # alcuni GLB hanno muso/coda invertiti
@export var spawn_position := Vector3.ZERO
@export var spawn_yaw := 0.0
@export var interaction_range := 0.0        # 0 = calcolato dalla scala del mezzo
@export var seat_override := Vector3.ZERO
@export var eye_override := Vector3.ZERO
# Quota dei raggi che cercano il terreno. In interni (Sanatorio) partire da 160
# colpirebbe il soffitto: chi spawna il mezzo puo' restringere l'intervallo.
@export var ground_probe_from := 160.0
@export var ground_probe_to := -160.0

const VEHICLE_SCRIPT := preload("res://addons/gevp/scripts/vehicle.gd")
const WHEEL_SCRIPT := preload("res://addons/gevp/scripts/wheel.gd")
const INTERIOR_MODEL := "res://assets/models/interiors/1990s-car-interior-light.glb"

const REFERENCE_LENGTH := 2.85
const INTERIOR_LENGTH := 3.182               # lunghezza del modello interno CC0

var player: Player
var body: RigidBody3D
var model: Node3D
var prompt: Label3D
var interior: Node3D          # abitacolo (modello reale, o telaio di fallback)
var interior_steering: Node3D
var inside := false
var car_scale := 1.0
var seat_local := Vector3.ZERO
var eye_local := Vector3.ZERO
var _cabin_box := Vector3.ONE

# Ruote del modello, agganciate ai perni del controller fisico.
var wheels: Array[Dictionary] = []

var chase_camera := false
var _look_yaw := 0.0
var _look_pitch := 0.0
var speed_hud: CanvasLayer
var speed_label: Label
var _steer_visual := 0.0

var _saved_model_visible := true
var _saved_gun_visible := true
var _saved_physics_processing := true
var _saved_processing := true
var _saved_input_processing := true
var _saved_unhandled_input_processing := true
var _saved_collision_disabled := false
var _saved_story_locked := false
var _saved_camera_transform := Transform3D.IDENTITY

var vehicle_audio := preload("res://scripts/world/vehicle_audio.gd").new()

func _ready() -> void:
	add_child(vehicle_audio)
	add_to_group("drivable_vehicle")
	await get_tree().process_frame
	await get_tree().physics_frame
	player = get_tree().get_first_node_in_group("player") as Player
	_build()
	_after_build()


# --- Costruzione -----------------------------------------------------------

# Mantiene disponibili i veicoli di missione anche nel progetto senza GLB.
func _simple_car() -> Node3D:
	var root := Node3D.new()
	var paint := Blockout.mat(Color("934637") if display_name == "PANDINO" else Color("37424b"), 0.4)
	var glass := Blockout.mat(Color("19202a"), 0.25)
	Blockout.box(root, Vector3(0, 0.22, 0), Vector3(1.13, 0.44, 2.85), paint, false)
	Blockout.box(root, Vector3(0, 0.63, -0.22), Vector3(1.03, 0.38, 1.85), glass, false)
	Blockout.box(root, Vector3(0, 0.84, -0.22), Vector3(1.08, 0.07, 1.92), paint, false)
	for side in [-1, 1]:
		Blockout.box(root, Vector3(side * 0.39, 0.3, 1.43), Vector3(0.25, 0.12, 0.04), Blockout.mat(Color("f6ce86")), false)
		Blockout.box(root, Vector3(side * 0.39, 0.3, -1.43), Vector3(0.25, 0.12, 0.04), Blockout.mat(Color("aa2821")), false)
	return root


func _build() -> void:
	car_scale = target_length / REFERENCE_LENGTH
	if interaction_range <= 0.0:
		interaction_range = maxf(3.4, 5.0 * car_scale)
	# 1. Corpo fisico con il controller MIT. Le ruote vanno create PRIMA di
	#    add_child(body): Vehicle._ready() chiama initialize() e cerca i 4 raggi.
	body = RigidBody3D.new()
	body.name = display_name.to_pascal_case()
	body.set_script(VEHICLE_SCRIPT)
	body.collision_layer = 1
	body.collision_mask = 1
	body.position = _ground_position(spawn_position)
	body.rotation.y = spawn_yaw
	_tune_vehicle(body)

	# Passo piu' lungo: con 0,62 l'auto ruotava di ~170° in 0,8 s a 6 m/s.
	var half_w := 0.50 * car_scale
	var half_l := 0.92 * car_scale
	var wheel_y: float = 0.22
	var fl := _make_wheel("WheelFrontLeft", -half_w, -half_l, wheel_y)
	var fr := _make_wheel("WheelFrontRight", half_w, -half_l, wheel_y)
	var rl := _make_wheel("WheelRearLeft", -half_w, half_l, wheel_y)
	var rr := _make_wheel("WheelRearRight", half_w, half_l, wheel_y)
	body.set("front_left_wheel", fl)
	body.set("front_right_wheel", fr)
	body.set("rear_left_wheel", rl)
	body.set("rear_right_wheel", rr)
	add_child(body)
	_exempt_enemies()

	# 2. Modello visivo e collisione (il corpo e' gia' nel mondo: qualcosa e' successo).
	if not model_path.is_empty() and ResourceLoader.exists(model_path):
		var scene := load(model_path) as PackedScene
		if scene != null:
			model = scene.instantiate() as Node3D
	if model == null:
		model = _simple_car()
	model.name = "Model"
	body.add_child(model)
	_fit_model(model)
	_tune_materials(model)

	var bounds := _model_bounds_in_body()
	# Alcuni GLB (Panda) hanno un AABB che collassa in Y: una scatola (0,0,L)
	# non da' contatti e le ruote non trovano mai terra. In quel caso Usa le
	# dimensioni dell'assetto (ruote/passo), che sono sempre coerenti col modello.
	var box_size: Vector3
	if bounds.size.x > 0.05 and bounds.size.y > 0.05 and bounds.size.z > 0.05:
		box_size = Vector3(bounds.size.x * 0.90, bounds.size.y * 0.88, bounds.size.z * 0.92)
	else:
		box_size = Vector3(1.15 * car_scale, 0.75 * car_scale, 2.0 * car_scale)
	var box := BoxShape3D.new()
	box.size = box_size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	body.add_child(shape)
	# Parcheggio: il corpo resta congelato finche' il giocatore non sale, cosi'
	# la fisica non può catapultare l'auto prima dell'uso. La scatola poggia
	# esattamente sul terreno (il centro e' a meta' altezza).
	body.position.y = _ground_position(spawn_position).y
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.freeze = true

	if seat_override != Vector3.ZERO:
		seat_local = seat_override
	else:
		seat_local = Vector3(-box.size.x * 0.22, box.size.y * 0.52, box.size.z * 0.02)
	if eye_override != Vector3.ZERO:
		eye_local = eye_override
	else:
		eye_local = Vector3(0.0, maxf(box.size.y * 0.18, 0.08), 0.02)
	_cabin_box = box.size

	_collect_wheels(model)
	call_deferred("_attach_wheel_visuals")
	_build_interior()
	# Valido per entrambi gli abitacoli (modello e fallback): occhio abbastanza
	# alto da superare la plancia, cosi' la visuale non e' quasi tutta interni.
	eye_local.y = maxf(eye_local.y, 0.62)
	eye_local.z = minf(eye_local.z, -0.02)
	_add_prompt()
	_build_speed_hud()
	_build_extra()


# I nemici non devono mai urtare la scocca: con la fisica raycast una spinta
# laterale può ribaltare l'auto. Li escludiamo dalle collisioni in entrambe le
# direzioni; i danni da corpo a corpo vengono bloccati in Player.take_damage().
func _exempt_enemies() -> void:
	if not is_instance_valid(body):
		return
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy_body := node as PhysicsBody3D
		if enemy_body == null or enemy_body == body:
			continue
		body.add_collision_exception_with(enemy_body)
		enemy_body.add_collision_exception_with(body)
		_exclude_from_wheels(enemy_body)


func _exclude_from_wheels(physics_body: PhysicsBody3D) -> void:
	var rid := physics_body.get_rid()
	for wheel_name: String in ["front_left_wheel", "front_right_wheel", "rear_left_wheel", "rear_right_wheel"]:
		var ray := body.get(wheel_name) as RayCast3D
		if ray == null:
			continue
		# RayCast3D non ha una proprieta' "exclude": si usano i metodi dedicati.
		ray.add_exception_rid(rid)


func _tune_vehicle(v: RigidBody3D) -> void:
	# Auto da citta': leggera, ripida nei cambi, molto grip (stile arcade/GTA).
	v.set("vehicle_mass", 420.0)
	v.set("max_torque", 620.0)
	v.set("max_rpm", 6500.0)
	# Curva di coppia: serve per forza altrimenti il motore chiama sample_baked sul null.
	var torque := Curve.new()
	torque.add_point(Vector2(0.0, 0.55))
	torque.add_point(Vector2(0.62, 1.0))
	torque.add_point(Vector2(1.0, 0.70))
	torque.bake()
	v.set("torque_curve", torque)
	v.set("automatic_transmission", true)
	# Sterzo piu' dolce: 42° faceva ruotare l'auto di ~170° in meno di un secondo.
	v.set("max_steering_angle", deg_to_rad(22.0))
	v.set("steering_speed", 4.0)
	v.set("brake_force_multiplier", 1.8)
	v.set("front_tire_radius", maxf(0.12, 0.20 * car_scale))
	v.set("rear_tire_radius", maxf(0.12, 0.20 * car_scale))
	v.set("front_wheel_mass", 8.0)
	v.set("rear_wheel_mass", 8.0)
	v.set("front_spring_length", 0.18)
	v.set("rear_spring_length", 0.18)
	v.set("stability_yaw_strength", 6.0)
	v.set("lateral_grip_assist", {"Road": 0.12, "Dirt": 0.0, "Grass": 0.0})


func _make_wheel(wheel_name: String, x: float, z: float, y: float) -> Node:
	var ray := RayCast3D.new()
	ray.name = wheel_name
	ray.set_script(WHEEL_SCRIPT)
	ray.position = Vector3(x, y, z)
	ray.collision_mask = 1
	var pivot := Node3D.new()
	pivot.name = "Visual"
	ray.add_child(pivot)
	ray.set("wheel_node", pivot)
	body.add_child(ray)
	return ray


func _attach_wheel_visuals() -> void:
	if not is_instance_valid(body) or wheels.is_empty():
		_create_fallback_tires()
		return
	var mapping := {
		&"fl": "WheelFrontLeft", &"fr": "WheelFrontRight",
		&"rl": "WheelRearLeft", &"rr": "WheelRearRight",
	}
	var attached := 0
	for w in wheels:
		var mi := w["node"] as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		var prefix := str(w["prefix"])
		var wheel_name: String = str(mapping.get(StringName(prefix), ""))
		if wheel_name.is_empty():
			continue
		var ray := body.get_node_or_null(NodePath(wheel_name)) as RayCast3D
		if ray == null:
			continue
		var pivot := ray.get_node_or_null(NodePath("Visual")) as Node3D
		if pivot == null:
			continue
		var keep := pivot.global_transform.affine_inverse() * mi.global_transform
		var old_parent := mi.get_parent()
		if old_parent != null:
			old_parent.remove_child(mi)
		pivot.add_child(mi)
		mi.transform = keep
		attached += 1
	if attached < 4:
		_create_fallback_tires()


func _create_fallback_tires() -> void:
	if not is_instance_valid(body):
		return
	for wheel_name: String in ["WheelFrontLeft", "WheelFrontRight", "WheelRearLeft", "WheelRearRight"]:
		var ray := body.get_node_or_null(NodePath(wheel_name)) as RayCast3D
		if ray == null:
			continue
		var pivot := ray.get_node_or_null(NodePath("Visual")) as Node3D
		if pivot == null or pivot.get_child_count() > 0:
			continue
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = maxf(0.10, 0.15 * car_scale)
		cyl.bottom_radius = cyl.top_radius
		cyl.height = 0.09 * car_scale
		mi.mesh = cyl
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.05, 0.05, 0.06)
		mi.material_override = mat
		mi.rotation.z = PI * 0.5
		pivot.add_child(mi)


# Ruote separate nel modello (FLWheel, FRWheel, ...): vengono agganciate ai
# perni fisici cosi' girano e sterzano davvero.
func _collect_wheels(root: Node3D) -> void:
	wheels.clear()
	if not is_instance_valid(root):
		return
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var n := mi.name.to_lower()
		if not (n.contains("wheel") or n.contains("ruota") or n.contains("pneu") or n.contains("tire")):
			continue
		var prefix := "fl"
		if n.begins_with("fr") or (n.contains("front") and n.contains("right")):
			prefix = "fr"
		elif n.begins_with("rl") or n.begins_with("bl") or (n.contains("rear") and n.contains("left")):
			prefix = "rl"
		elif n.begins_with("rr") or n.begins_with("br") or (n.contains("rear") and n.contains("right")):
			prefix = "rr"
		elif n.contains("front"):
			prefix = "fl"
		wheels.append({"node": mi, "prefix": prefix})


func _build_interior() -> void:
	# L'abitacolo CC0 e' la scelta principale per tutti i mezzi: il telaio
	# procedurale resta solo di ripiego se il modello non e' disponibile.
	if not ResourceLoader.exists(INTERIOR_MODEL):
		interior = VehicleInterior.build(body, seat_local, eye_local, _cabin_box, model)
		return
	var packed := load(INTERIOR_MODEL) as PackedScene
	if packed == null:
		interior = VehicleInterior.build(body, seat_local, eye_local, _cabin_box, model)
		return
	interior = packed.instantiate() as Node3D
	if interior == null:
		interior = VehicleInterior.build(body, seat_local, eye_local, _cabin_box, model)
		return
	interior.name = "Interior"
	# Il modello e' a dimensione reale (3,18 m): lo adatto al mezzo di gioco.
	var s := target_length / INTERIOR_LENGTH
	interior.scale = Vector3.ONE * s
	# Il GLB ha parabrezza e plancia verso +Z; la camera di Godot guarda -Z.
	# Senza questo mezzo giro si guarda il sedile posteriore invece della strada.
	interior.rotation.y = PI
	interior.position = Vector3(seat_local.x * 0.5, _cabin_box.y * 0.06, 0.0)
	# Occhio del guidatore: dietro il volante e abbastanza alto da vedere
	# attraverso il parabrezza. Il GLB e' ruotato di PI, quindi il suo +Z
	# (parabrezza, z ~0,74..1,48) diventa -Z davanti alla camera: "indietro"
	# rispetto al volante e' +Z in coordinate del corpo.
	var steering_center := Vector3(0.0, 0.015, -0.03)   # centro volante nel modello
	var steering_in_body := interior.transform * steering_center
	eye_local = steering_in_body + Vector3(0.0, 0.85 * s, 0.12 * s) - seat_local
	# La plancia del modello e' alta: il calcolo dal volante lasciava l'occhio
	# dentro il cruscotto e la visuale era quasi tutta abitacolo. Altezza minima
	# e leggero spostamento in avanti per vedere oltre il parabrezza.
	eye_local.y = maxf(eye_local.y, 0.62)
	eye_local.z = minf(eye_local.z, -0.02)
	_tune_materials(interior, true)
	for node in interior.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mi.name.contains("steering"):
				interior_steering = mi
	interior.visible = inside   # visibile solo mentre si guida
	body.add_child(interior)


func _build_speed_hud() -> void:
	speed_hud = CanvasLayer.new()
	speed_hud.name = "SpeedHUD"
	speed_hud.layer = 20
	add_child(speed_hud)
	speed_label = UIStyle.make_label("0 km/h", 34, NoirTokens.OCRA, &"head")
	speed_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_label.offset_left = -240.0
	speed_label.offset_right = -30.0
	speed_label.offset_top = -120.0
	speed_label.offset_bottom = -60.0
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	speed_hud.add_child(speed_label)
	speed_hud.visible = false


func _add_prompt() -> void:
	prompt = Label3D.new()
	prompt.name = "InteractionPrompt"
	prompt.text = InputRegistry.binding_label("interact") + "  ·  " + display_name
	prompt.position = Vector3(0.0, 2.0 * car_scale, 0.0)
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt.no_depth_test = true
	prompt.font_size = 48
	prompt.pixel_size = 0.0035
	prompt.outline_size = 8
	prompt.modulate = NoirTokens.OCRA
	prompt.visible = false
	body.add_child(prompt)


# Aggancia il modello al centro del mezzo, appoggiato a terra e lungo target_length.
func _fit_model(root: Node3D) -> void:
	root.rotation = Vector3(0.0, model_yaw, 0.0)
	root.scale = Vector3.ONE
	root.position = Vector3.ZERO
	var local_bounds := _combined_local_mesh_bounds(root)
	if local_bounds.size.length() <= 0.001:
		root.scale = Vector3.ONE * 0.48
		return
	var footprint := maxf(local_bounds.size.x, local_bounds.size.z)
	var model_scale := target_length / maxf(footprint, 0.001)
	root.scale = Vector3.ONE * model_scale
	var center := local_bounds.get_center()
	var offset := root.basis * Vector3(-center.x, -local_bounds.position.y, -center.z)
	root.position = offset + Vector3.UP * 0.025


func _combined_local_mesh_bounds(root: Node3D) -> AABB:
	var combined := AABB()
	var found := false
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		var mesh_bounds := mesh_node.get_aabb()
		for x_index in range(2):
			for y_index in range(2):
				for z_index in range(2):
					var corner := mesh_bounds.position + Vector3(
						mesh_bounds.size.x * float(x_index),
						mesh_bounds.size.y * float(y_index),
						mesh_bounds.size.z * float(z_index)
					)
					var point := root.to_local(mesh_node.to_global(corner))
					if not found:
						combined = AABB(point, Vector3.ZERO)
						found = true
					else:
						combined = combined.expand(point)
	return combined


func _model_bounds_in_body() -> AABB:
	if not is_instance_valid(model) or not is_instance_valid(body):
		return AABB()
	var combined := AABB()
	var found := false
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		var mesh_bounds := mesh_node.get_aabb()
		for x_index in range(2):
			for y_index in range(2):
				for z_index in range(2):
					var corner := mesh_bounds.position + Vector3(
						mesh_bounds.size.x * float(x_index),
						mesh_bounds.size.y * float(y_index),
						mesh_bounds.size.z * float(z_index)
					)
					var point := body.to_local(mesh_node.to_global(corner))
					if not found:
						combined = AABB(point, Vector3.ZERO)
						found = true
					else:
						combined = combined.expand(point)
	return combined


func _tune_materials(root: Node, preserve_emission := false) -> void:
	for child in root.get_children():
		var mesh_node := child as MeshInstance3D
		if mesh_node != null and mesh_node.mesh != null:
			for surface in range(mesh_node.mesh.get_surface_count()):
				var source := mesh_node.get_active_material(surface)
				if source is BaseMaterial3D:
					var material := (source as BaseMaterial3D).duplicate() as BaseMaterial3D
					material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					if material is StandardMaterial3D:
						var standard := material as StandardMaterial3D
						if not preserve_emission:
							standard.emission_enabled = false
						standard.metallic = minf(standard.metallic, 0.25)
					mesh_node.set_surface_override_material(surface, material)
		_tune_materials(child, preserve_emission)


# --- Input e ciclo di vita -------------------------------------------------

var _enemy_exempt_tick := 0


func _process(_delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(body):
		return
	# I nemici possono essere generati dopo il veicolo: rinnova le eccezioni
	# periodicamente, cosi' non urtano mai la scocca.
	_enemy_exempt_tick += 1
	if _enemy_exempt_tick >= 30:
		_enemy_exempt_tick = 0
		_exempt_enemies()
	if inside:
		if Input.is_action_just_pressed("interact"):
			exit_vehicle()
		return
	if player.phone_out or player.is_dead or player.story_movement_locked or player.current_vehicle != null:
		if prompt != null:
			prompt.visible = false
		return
	var distance := Vector2(player.global_position.x - body.global_position.x, player.global_position.z - body.global_position.z).length()
	if prompt != null:
		prompt.visible = distance <= interaction_range and _is_nearest_vehicle()
	if prompt != null and prompt.visible and Input.is_action_just_pressed("interact") and _is_nearest_vehicle():
		enter_vehicle()


func _is_nearest_vehicle() -> bool:
	var best: Node3D = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("drivable_vehicle"):
		var vehicle := node as Node3D
		if vehicle == null or bool(vehicle.get("inside")):
			continue
		var other_body := vehicle.get("body") as Node3D
		if other_body == null:
			continue
		var distance := Vector2(player.global_position.x - other_body.global_position.x, player.global_position.z - other_body.global_position.z).length()
		if distance < best_distance:
			best_distance = distance
			best = vehicle
	return best == self


func enter_vehicle() -> bool:
	if inside or not is_instance_valid(player) or not is_instance_valid(body):
		return false
	inside = true
	if prompt != null:
		prompt.visible = false
	player.current_vehicle = self
	_save_player_state()
	player.story_movement_locked = true
	player.velocity = Vector3.ZERO
	player.collision_shape.set_deferred("disabled", true)
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_input(false)
	player.set_process_unhandled_input(false)
	player.global_position = body.to_global(seat_local)
	player.global_rotation.y = body.global_rotation.y
	player.camera.position = eye_local
	player.camera.rotation = Vector3.ZERO
	# Stato "a piedi" da azzerare: offset del bob e FOV di mira altrimenti
	# restano ereditati dentro l'abitacolo e la vista risulta storta.
	player.camera.h_offset = 0.0
	player.camera.v_offset = 0.0
	player.camera.fov = player.base_fov
	player.look_accum = Vector2.ZERO
	player.camera.current = true
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.freeze = false   # sblocca la fisica solo durante la guida
	# Prima persona dentro l'abitacolo di default (gli interni sono gia' configurati).
	# Con V si passa alla telecamera in terza persona dietro l'auto.
	chase_camera = false
	_look_yaw = 0.0
	_look_pitch = 0.0
	if interior != null:
		interior.visible = true
	if is_instance_valid(model):
		# Nascondi l'intera scocca: isolate_model lasciava i vetri e parte del
		# telaio davanti alla camera, ostruendo la vista dell'abitacolo.
		model.visible = false
	if speed_hud != null:
		speed_hud.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_update_driver_camera()
	# Evento universale a ogni salita: le missioni che lo consumano non devono
	# restare bloccate se il giocatore era già salito su un altro veicolo.
	if is_instance_valid(StoryManager):
		StoryManager.report_event("vehicle_entered")
	vehicle_audio.start()
	_on_enter()
	entered.emit(self)
	return true


func exit_vehicle() -> void:
	if not inside or not is_instance_valid(player) or not is_instance_valid(body):
		return
	inside = false
	vehicle_audio.stop()
	if player.current_vehicle == self:
		player.current_vehicle = null
	player.story_movement_locked = _saved_story_locked
	player.velocity = Vector3.ZERO
	player.global_position = body.global_position + body.global_transform.basis.x * (1.35 * car_scale) + Vector3.UP * 0.08
	player.global_rotation.y = body.global_rotation.y
	_restore_player_state()
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.freeze = true   # torna parcheggiata, senza deriva
	if interior != null:
		interior.visible = false
	if is_instance_valid(model):
		model.visible = true
	if speed_hud != null:
		speed_hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if prompt != null:
		prompt.visible = false
	_on_exit()
	exited.emit(self)


func _save_player_state() -> void:
	if not is_instance_valid(player):
		return
	var player_model := player.get_node_or_null("Model") as Node3D
	_saved_model_visible = player_model.visible if is_instance_valid(player_model) else true
	_saved_gun_visible = player.is_viewmodel_visible() if is_instance_valid(player) else true
	_saved_processing = player.is_processing()
	_saved_physics_processing = player.is_physics_processing()
	_saved_input_processing = player.is_processing_input()
	_saved_unhandled_input_processing = player.is_processing_unhandled_input()
	_saved_story_locked = player.story_movement_locked
	_saved_collision_disabled = player.collision_shape.disabled
	_saved_camera_transform = player.camera.transform
	if is_instance_valid(player_model):
		player_model.visible = false
	player.set_viewmodel_visible(false)


func _restore_player_state() -> void:
	if not is_instance_valid(player):
		return
	player.camera.transform = _saved_camera_transform
	player.collision_shape.set_deferred("disabled", _saved_collision_disabled)
	player.set_process(_saved_processing)
	player.set_physics_process(_saved_physics_processing)
	player.set_process_input(_saved_input_processing)
	player.set_process_unhandled_input(_saved_unhandled_input_processing)
	var player_model := player.get_node_or_null("Model") as Node3D
	if is_instance_valid(player_model):
		player_model.visible = _saved_model_visible
	player.set_viewmodel_visible(_saved_gun_visible)


# --- Guida (input -> Vehicle) ---------------------------------------------

func _input(event: InputEvent) -> void:
	if not inside or not is_instance_valid(player):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_V:
				chase_camera = not chase_camera
				get_viewport().set_input_as_handled()
			KEY_Q:
				if player.radio != null:
					player.radio.previous()
				get_viewport().set_input_as_handled()
			KEY_E:
				if player.radio != null:
					player.radio.next()
				get_viewport().set_input_as_handled()
			KEY_R:
				if player.radio != null:
					player.radio.toggle()
				get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look_yaw = clampf(_look_yaw - event.relative.x * 0.003, -1.1, 1.1)
		_look_pitch = clampf(_look_pitch - event.relative.y * 0.002, -0.35, 0.30)
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not inside or not is_instance_valid(player) or not is_instance_valid(body):
		return
	_update_inputs()
	vehicle_audio.update_engine(float(body.get("motor_rpm")),delta)
	var steer_value: float = float(body.get("steering_input"))
	_steer_visual = lerpf(_steer_visual, steer_value, minf(1.0, 10.0 * delta))
	if is_instance_valid(interior_steering):
		interior_steering.rotation.y = _steer_visual * 0.95
	player.global_position = body.to_global(seat_local)
	player.global_rotation.y = body.global_rotation.y
	_update_driver_camera(delta)
	if speed_label != null:
		var meters_per_second: float = absf(float(body.get("speed")))
		speed_label.text = "%d km/h" % roundi(meters_per_second * 3.6)
		# Sterzo piu' stretto quando si va forte: l'auto resta stabile in curva.
		var grip: float = clampf(meters_per_second / 18.0, 0.0, 1.0)
		body.set("max_steering_angle", deg_to_rad(lerpf(22.0, 13.0, grip)))
		speed_label.modulate = Color.WHITE if grip < 0.75 else Color(1.0, 0.72, 0.35)


func _update_inputs() -> void:
	var throttle_axis := Input.get_axis("move_back", "move_forward")
	var steer_axis := Input.get_axis("move_left", "move_right")
	var speed_value: float = absf(float(body.get("speed")))
	var current_gear: int = int(body.get("current_gear"))
	var reversing: bool = current_gear == -1

	var throttle_value := 0.0
	var brake_value := 0.0

	if reversing:
		# GIA' in retromarcia: S/Indietro e' il GAS indietro, W/Avanti frena
		# e (da fermo) innesta la marcia avanti. Prima qui si azzerava sempre
		# il gas e si lasciava il freno premuto: la retro s'innestava ma non
		# partiva mai, e il freno la rispingeva subito in avanti.
		if throttle_axis < -0.05:
			throttle_value = absf(throttle_axis)
		elif throttle_axis > 0.05:
			brake_value = absf(throttle_axis) if speed_value > 0.6 else maxf(0.85, absf(throttle_axis))
	else:
		# In avanti: W/Avanti da' gas, S/Indietro frena; da fermo innesta la retro
		# (GEVP vuole brake_input > 0.75 con speed < 1.0 per passare a gear -1).
		if throttle_axis > 0.05:
			throttle_value = throttle_axis
		elif throttle_axis < -0.05:
			brake_value = absf(throttle_axis) if speed_value > 0.6 else maxf(0.85, absf(throttle_axis))

	body.set("throttle_input", throttle_value)
	body.set("steering_input", steer_axis)
	body.set("brake_input", brake_value)
	# Usa l'azione dell'InputMap: funziona anche su touch e se si rimappa il tasto.
	body.set("handbrake_input", 1.0 if Input.is_action_pressed("jump") else 0.0)


func _update_driver_camera(delta: float = 0.016) -> void:
	if not is_instance_valid(player) or not is_instance_valid(player.camera):
		return
	player.camera.current = true
	var roll: float = clampf(body.angular_velocity.z * 0.12, -0.12, 0.12)
	if chase_camera:
		# Il player siede a seat_local.x (lato guida): compenso per centrare
		# l'auto nel frame, e arretro abbastanza da non vedere solo il tettuccio.
		var target := Vector3(-seat_local.x, maxf(0.85, _cabin_box.y * 1.25), maxf(2.4, _cabin_box.z * 1.8))
		player.camera.position = player.camera.position.lerp(target, minf(1.0, 8.0 * delta))
		player.camera.rotation = Vector3(_look_pitch - 0.09, -_look_yaw * 0.16, roll)
	else:
		player.camera.position = eye_local
		player.camera.rotation = Vector3(_look_pitch, _look_yaw, roll)


func _ground_position(position_xz: Vector3) -> Vector3:
	var ray_from := Vector3(position_xz.x, ground_probe_from, position_xz.z)
	var ray_to := Vector3(position_xz.x, ground_probe_to, position_xz.z)
	var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to, 1)
	var exclude: Array[RID] = []
	if is_instance_valid(player):
		exclude.append(player.get_rid())
	# Il corpo del mezzo stesso non deve mai contare come "terreno": la seconda
	# chiamata (dopo add_child) altrimenti si appoggia sulla propria scocca.
	if is_instance_valid(body):
		exclude.append(body.get_rid())
	query.exclude = exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		return Vector3(position_xz.x, float(hit["position"].y) + 0.02, position_xz.z)
	return Vector3(position_xz.x, 0.0, position_xz.z)


func _exit_tree() -> void:
	if inside and is_instance_valid(player):
		inside = false
		if player.current_vehicle == self:
			player.current_vehicle = null
		player.story_movement_locked = _saved_story_locked
		_restore_player_state()
		if is_instance_valid(body):
			body.linear_velocity = Vector3.ZERO
	if interior != null and is_instance_valid(interior):
		interior.visible = false
	if is_instance_valid(model):
		VehicleInterior.restore_model()
	if speed_hud != null and is_instance_valid(speed_hud):
		speed_hud.visible = false


# --- Punti di estensione per i veicoli speciali (Pandino, ...) -------------

func _build_extra() -> void:
	pass


func _after_build() -> void:
	pass


func _on_enter() -> void:
	pass


func _on_exit() -> void:
	pass
