extends CharacterBody3D

# Fiat Punto 75 1.1 Fire (55 CV, 1108 cc): 5 marce, spinta dolce, 0-100 ~16 s
const ESTERNO := "res://vehicles/punto/auto_esterno.glb"
const INTERNI := "res://vehicles/punto/auto_interni.glb"
const RPM: Array[int] = [1000, 2000, 3000, 4000, 5000, 6000]
const COLORI: Array[Color] = [
	Color(0.06, 0.28, 0.62),  # blu Fiat
	Color(0.72, 0.07, 0.06),  # rosso
	Color(0.88, 0.88, 0.85),  # bianco
	Color(0.07, 0.07, 0.08),  # nero
	Color(0.10, 0.42, 0.22),  # verde
	Color(0.85, 0.62, 0.06),  # giallo
	Color(0.45, 0.48, 0.52),  # grigio
	Color(0.88, 0.40, 0.05),  # arancio
]
# Rapporto normalizzato e velocita' massima della marcia a 6000 giri (m/s)
const MARCE: Array[Dictionary] = [
	{"nome": "1ª", "ratio": 1.0,  "vmax": 6.2},
	{"nome": "2ª", "ratio": 0.62, "vmax": 11.0},
	{"nome": "3ª", "ratio": 0.42, "vmax": 16.5},
	{"nome": "4ª", "ratio": 0.30, "vmax": 23.0},
	{"nome": "5ª", "ratio": 0.21, "vmax": 38.0},
]

@export var occhi_auto := Vector3(-0.36, 1.15, 0.05)  # testa del guidatore
@export var scala_interni := 0.5      # interni rimpiccioliti attorno agli occhi
@export var vel_max := 38.0           # ~137 km/h
@export var vel_retro := 7.0
@export var accelerazione_base := 3.2 # m/s² in 1ª a coppia piena
@export var freno := 9.5
@export var freno_mano := 14.0
@export var sterzo_max := 0.55        # radianti
@export var passo := 2.3
@export var raggio_ruota := 0.26
@export var rotazione_volante := 420.0
@export var asse_volante := Vector3(0, 0, -1)
@export var corsa_sospensione := 0.14
@export var rigidezza_sospensione := 42.0
@export var smorzamento_sospensione := 9.0
@export var motion_blur := true # Sempre attivo durante la guida; nessun tasto per disattivarlo
@export var effetto_movimento := true
@export var intensita_fx := 1.0

const UNIT := GameMap.CITY_SCALE
var player: Player
var body: CharacterBody3D:
	get: return self
var inside: bool:
	get: return guida
var prompt: Label3D
var status: Label
var saved_state: Dictionary
var last_safe: Vector3
var _can_enter := false

var limiti := AABB()
var margine := 90.0
var guida := false
var motore_accesso := false
var avvio_timer := 0.0
var vista := 0                # 0 guidatore, 1 cofano, 2 terza persona
var colore_indice := 0
var marcia := 0
var frizione := 0.0
var rpm := 0.0
var vel := 0.0
var sterzo := 0.0
var giro := 0.0
var guarda := Vector2.ZERO    # yaw/pitch mouse
var mouse_impulso := 0.0
var clacson_cooldown := 0.0
var player_layer := 1
var player_mask := 1
var mouse_catturato := false
var sosp_y := 0.0
var sosp_vy := 0.0
var sosp_pitch := 0.0
var sosp_vpitch := 0.0
var sosp_roll := 0.0
var sosp_vroll := 0.0
var accel_reale := 0.0
var sosp_comp := [0.0, 0.0, 0.0, 0.0]
const MOUNT_SOSP: Array[Vector3] = [
	Vector3(-0.68, 0.55, -1.17), Vector3(0.68, 0.55, -1.17),
	Vector3(-0.675, 0.55, 1.135), Vector3(0.675, 0.55, 1.135),
]

var corpo: Node3D
var esterno: Node3D
var interni: Node3D
var cam: Camera3D
var volante: Node3D
var volante_base: Basis
var ruote: Array = []          # [nodo, basis iniziale, è anteriore, y iniziale]
var luci: Array[SpotLight3D] = []
var fari_on: Node3D
var cruscotto_on: Node3D
var stop_on: Node3D
var fari := false
var snd_avvio: AudioStreamPlayer
var snd_clacson: AudioStreamPlayer
var motore: Array[AudioStreamPlayer] = []
var esterni_audio: Array[AudioStreamPlayer] = []
var porte := preload("res://scripts/world/vehicle_audio.gd").new()
var mix_esterno := 0.0
var vernice: Array[StandardMaterial3D] = []
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	add_child(porte)
	add_to_group("drivable_vehicle")
	player = get_tree().get_first_node_in_group("player") as Player
	var city := get_tree().get_first_node_in_group("game_map") as GameMap
	if city != null:
		var b := city.get_bounds()
		limiti = AABB(Vector3(b.position.x, -70, b.position.y),Vector3(b.size.x,140,b.size.y))
		margine = 2.0
	last_safe = global_position
	prompt = Label3D.new()
	prompt.text = InputRegistry.binding_label("interact") + "  ·  FIAT PUNTO 75"
	prompt.position.y = 0.9
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt.font_size = 40
	prompt.pixel_size = 0.0025
	prompt.outline_size = 10
	prompt.modulate = NoirTokens.OCRA
	prompt.hide()
	add_child(prompt)
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	status = Label.new()
	status.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	status.offset_left = -500
	status.offset_right = 500
	status.offset_top = -115
	status.offset_bottom = -60
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 22)
	status.add_theme_constant_override("outline_size", 8)
	status.hide()
	layer.add_child(status)
	# Due sfere (davanti e dietro): scavalcano le irregolarità meglio di una scatola
	for z in [-1.2, 1.2]:
		var col := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = 0.8 * UNIT
		col.shape = s
		col.position = Vector3(0.0, 0.8, z) * UNIT
		add_child(col)
	floor_snap_length = 0.6 * UNIT
	floor_max_angle = deg_to_rad(50.0)

	corpo = Node3D.new()
	corpo.scale = Vector3.ONE * UNIT
	add_child(corpo)

	cam = Camera3D.new()
	cam.near = 0.008
	cam.far = 3000.0
	cam.fov = 75.0
	add_child(cam)

	esterno = _carica(ESTERNO)
	esterno.rotation.y = PI            # fronte di Blender (-Y) = avanti in Godot

	interni = _carica(INTERNI)
	var occhi := interni.find_child("Occhi", true, false) as Node3D
	var occhi_loc := Vector3(0.0, 1.2, 0.0)
	if occhi != null:
		occhi_loc = interni.global_transform.affine_inverse() * occhi.global_position
	else:
		push_warning("Manca l'Empty 'Occhi' negli interni")
	interni.rotation.y = PI
	interni.scale = Vector3.ONE * scala_interni
	interni.position = occhi_auto - Basis(Vector3.UP, PI) * occhi_loc * scala_interni
	interni.visible = false

	for nome in ["Ruota_AS", "Ruota_AD", "Ruota_PS", "Ruota_PD"]:
		var r := esterno.find_child(nome, true, false) as Node3D
		if r != null:
			ruote.append([r, r.basis, nome.begins_with("Ruota_A"), r.position.y])
		else:
			push_warning("Ruota non trovata: " + nome)
	volante = interni.find_child("Volante", true, false) as Node3D
	if volante != null:
		volante_base = volante.basis

	# Materiali della carrozzeria duplicati per cambiar colore senza toccare gli altri
	for mi in esterno.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as StandardMaterial3D
			if m != null and (m.resource_name.begins_with("Body") or m.resource_name.begins_with("Mirror")):
				var dup := m.duplicate() as StandardMaterial3D
				mi.set_surface_override_material(i, dup)
				vernice.append(dup)

	fari_on = _accesa(esterno, "Fari_ON")
	cruscotto_on = _accesa(interni, "Cruscotto_ON")
	stop_on = _accesa(esterno, "Stop_ON")
	for x in [-0.6, 0.6]:
		var l := SpotLight3D.new()
		l.position = Vector3(x, 0.7, -2.0)
		l.rotation.x = -0.05
		l.spot_range = 40.0 * UNIT
		l.spot_angle = 32.0
		l.light_energy = 6.0
		l.light_color = Color(1.0, 0.93, 0.8)
		l.visible = false
		corpo.add_child(l)
		luci.append(l)

	snd_avvio = _suono("res://vehicles/punto/Starter.wav", false)
	snd_clacson = _suono("res://vehicles/punto/Horn.wav", false)
	for r in RPM:
		esterni_audio.append(_suono("res://vehicles/punto/%d.wav" % r,true))
		motore.append(_suono("res://vehicles/punto/%d_In.wav" % r, true))

	_cambia_colore(1)
	_applica_vista()


func _carica(path: String) -> Node3D:
	var scena := load(path) as PackedScene
	var n: Node3D
	if scena == null:
		push_error("Non trovo " + path)
		n = Node3D.new()
	else:
		n = scena.instantiate() as Node3D
	corpo.add_child(n)
	return n


# Copie sovrapposte: senza ombreggiatura e in additive (il nero diventa trasparente)
func _accesa(radice: Node3D, nome: String) -> Node3D:
	var n := radice.find_child(nome, true, false) as MeshInstance3D
	if n == null:
		push_warning("Manca " + nome)
		return null
	for i in n.mesh.get_surface_count():
		var m := n.get_active_material(i).duplicate() as StandardMaterial3D
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		n.set_surface_override_material(i, m)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visible = false
	return n


func _suono(path: String, loop: bool) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	add_child(p)
	if not ResourceLoader.exists(path):
		push_warning("Audio non trovato: " + path)
		return p
	var s := (load(path) as AudioStreamWAV).duplicate() as AudioStreamWAV
	if s != null and loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
	p.stream = s
	return p


func _set_bus(p: AudioStreamPlayer, nome: String) -> void:
	if p == null:
		return
	if AudioServer.get_bus_index(nome) < 0 and nome == "Interno":
		AudioServer.add_bus()
		var idx := AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(idx, "Interno")
		AudioServer.set_bus_send(idx, GameSettings.BUS_SFX)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 650.0
		AudioServer.add_bus_effect(idx, lp)
		AudioServer.set_bus_volume_db(idx, -2.0)
	if AudioServer.get_bus_index(nome) >= 0:
		p.bus = nome


# Audio ovattato quando si è dentro l'abitacolo (bus "Interno" con low-pass creato da main.gd)
func _aggiorna_audio_interno() -> void:
	var dentro := guida and vista == 0
	var bus: String = "Interno" if dentro else GameSettings.BUS_SFX
	_set_bus(snd_avvio, bus)
	_set_bus(snd_clacson, bus)
	for p in motore + esterni_audio:
		_set_bus(p, bus)
	var parent := get_parent()
	if parent != null and parent.has_method("set_muffled"):
		parent.call("set_muffled", dentro)


func _input(event: InputEvent) -> void:
	if player == null:
		return
	var map_open := player.map_ui != null and player.map_ui.is_open
	if map_open:
		return

	if guida and event.is_action_pressed("map"):
		player.map_ui.open()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F:
		if guida:
			_scendi()
		elif _available():
			_sali()
		return
	if not guida:
		return
	# Come in BeamNG: la visuale si muove SOLO mentre tieni premuto
	# il tasto destro del mouse.
	if guida and event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			mouse_catturato = mouse_event.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mouse_catturato else Input.MOUSE_MODE_VISIBLE
			return

	if guida and mouse_catturato and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel: Vector2 = (event as InputEventMouseMotion).relative
		# In abitacolo la sensibilita' e piu' bassa per evitare movimenti eccessivi.
		var sensibilita_mouse := 0.0012 if vista == 0 else 0.003
		var dx: float = rel.x * sensibilita_mouse
		var dy: float = rel.y * sensibilita_mouse
		guarda.x = clampf(guarda.x - dx, -2.4, 2.4)
		guarda.y = clampf(guarda.y - dy, -0.9, 0.75)
		mouse_impulso = minf(mouse_impulso + absf(dx) + absf(dy), 1.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_I:
				if guida:
					_accendi()
			KEY_L:
				if guida:
					_fari(not fari)
			KEY_H:
				if guida and clacson_cooldown <= 0.0:
					_clacson()
			KEY_C:
				if guida:
					_cambia_vista()
			KEY_K:
				if guida:
					_cambia_colore(colore_indice + 1)
			KEY_BRACKETLEFT:
				intensita_fx = maxf(0.25, intensita_fx - 0.25)
			KEY_BRACKETRIGHT:
				intensita_fx = minf(2.0, intensita_fx + 0.25)
			KEY_ESCAPE:
				if guida:
					mouse_catturato = false
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _available() -> bool:
	if not is_instance_valid(player) or player.is_dead or player.story_movement_locked or player.phone_out or player.current_vehicle != null:
		return false
	var d := player.global_position.distance_to(global_position)
	if d > 1.85:
		return false
	for vehicle in get_tree().get_nodes_in_group("drivable_vehicle"):
		var other := vehicle.get("body") as Node3D
		if other != null and other != self and other.global_position.distance_to(player.global_position) < d:
			return false
	return true

func _process(_delta: float) -> void:
	if not is_instance_valid(player):
		return
	_can_enter = _available()
	prompt.visible = _can_enter
	status.visible = guida and not player.map_ui.is_open
	if guida:
		status.text = stato_hud()
	if Input.is_action_just_pressed("interact") and not Input.is_physical_key_pressed(KEY_F):
		if guida:
			_scendi()
		elif _can_enter:
			_sali()

func _sali() -> void:
	if not _available():
		return
	guida = true
	porte.door_sound(true)
	mix_esterno = 0
	saved_state = {"process":player.is_processing(), "physics":player.is_physics_processing(), "input":player.is_processing_input(), "unhandled":player.is_processing_unhandled_input(), "collision":player.collision_shape.disabled, "model":player.is_viewmodel_visible()}
	player.current_vehicle = self
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_input(false)
	player.set_process_unhandled_input(false)
	player.set_viewmodel_visible(false)
	player.collision_shape.set_deferred("disabled",true)
	player.velocity = Vector3.ZERO
	player.global_position = global_position
	StoryManager.report_event("vehicle_entered")
	vista = 0
	guarda = Vector2.ZERO
	motore_accesso = false
	avvio_timer = 0.0
	rpm = 0.0
	_applica_vista()
	mouse_catturato = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if cruscotto_on != null:
		cruscotto_on.visible = false          # cruscotto spento finché non accendi con I
	for p in motore + esterni_audio:
		p.volume_db = -80.0
		p.stop()
	_aggiorna_audio_interno()


func _scendi() -> void:
	if not guida or absf(vel) > 2.0:
		return
	guida = false
	porte.door_sound(false)
	mouse_catturato = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	motore_accesso = false
	avvio_timer = 0.0
	vel = 0.0
	rpm = 0.0
	if cruscotto_on != null:
		cruscotto_on.visible = false
	snd_avvio.stop()
	snd_clacson.stop()
	for p in motore + esterni_audio:
		p.stop()
	esterno.visible = true
	interni.visible = false
	_applica_fx(Vector2.ZERO, 0.0, 0.0)
	_aggiorna_audio_interno()

	var city := get_tree().get_first_node_in_group("game_map") as GameMap
	var dest := last_safe
	for axis: Vector3 in [-global_basis.x, global_basis.x, global_basis.z]:
		var p := global_position + axis * 0.95
		var ground := city.surface(p, 0.7) if city != null else p
		if ground.is_finite() and absf(ground.y - global_position.y) < 0.4:
			dest = ground
			break
	player.global_position = dest + Vector3.UP * 0.09
	player.velocity = Vector3.ZERO
	player.current_vehicle = null
	player.set_process(saved_state.process)
	player.set_physics_process(saved_state.physics)
	player.set_process_input(saved_state.input)
	player.set_process_unhandled_input(saved_state.unhandled)
	player.set_viewmodel_visible(saved_state.model)
	player.collision_shape.set_deferred("disabled",saved_state.collision)
	player.camera.current = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	status.hide()


func exit_vehicle() -> void:
	_scendi()


# I: accende/spegne il motore. Il cruscotto segue lo stato del motore
func _accendi() -> void:
	if motore_accesso:
		motore_accesso = false
		avvio_timer = 0.0
		rpm = 0.0
		snd_avvio.stop()
		for p in motore + esterni_audio:
			p.volume_db = -80.0
			p.stop()
		if cruscotto_on != null:
			cruscotto_on.visible = false
		return
	if avvio_timer > 0.0:
		return
	rpm = 0.0
	snd_avvio.play()
	avvio_timer = 0.45


func _avvio_completato() -> void:
	motore_accesso = true
	rpm = 900.0
	if cruscotto_on != null:
		cruscotto_on.visible = vista == 0
	for p in motore + esterni_audio:
		if p.stream != null:
			p.play()


func _clacson() -> void:
	clacson_cooldown = 0.55
	if snd_clacson.stream != null:
		snd_clacson.play()


func _cambia_colore(indice: int) -> void:
	colore_indice = indice % COLORI.size()
	for m in vernice:
		m.albedo_color = COLORI[colore_indice]


func _cambia_vista() -> void:
	vista = (vista + 1) % 3
	guarda = Vector2.ZERO
	_applica_vista()
	_aggiorna_audio_interno()


func _applica_vista() -> void:
	var dentro := guida and vista == 0
	esterno.visible = not dentro
	interni.visible = dentro
	cam.current = guida
	if cruscotto_on != null:
		cruscotto_on.visible = dentro and motore_accesso
	match vista:
		0: cam.position = occhi_auto * UNIT
		1: cam.position = Vector3(0.0, 1.0, -1.35) * UNIT
		2: cam.position = Vector3(0.0, 2.0, 4.0) * UNIT
	cam.rotation = Vector3(-0.2 if vista == 2 else 0.0, 0.0, 0.0)


func _fari(on: bool) -> void:
	fari = on
	if fari_on != null:
		fari_on.visible = on
	for l in luci:
		l.visible = on


func stato_hud() -> String:
	var engine := "%s   %d km/h   %d giri" % [MARCE[marcia].nome, roundi(absf(vel)*3.6), roundi(rpm)] if motore_accesso else "I · ACCENDI"
	return "PUNTO 75     %s      C · Vista    L · Fari    H · Clacson    K · Colore    %s · Esci" % [engine, InputRegistry.binding_label("interact")]


func _tasto(k: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0


func _physics_process(delta: float) -> void:
	if player == null:
		return
	var map_open := player.map_ui != null and player.map_ui.is_open
	if map_open and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		mouse_catturato = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	clacson_cooldown = maxf(0.0, clacson_cooldown - delta)
	if avvio_timer > 0.0:
		avvio_timer -= delta
		if avvio_timer <= 0.0:
			_avvio_completato()

	var gas := 0.0
	var dir := 0.0
	var mano := false
	if guida and not map_open:
		mano = Input.is_physical_key_pressed(KEY_SPACE)
		dir = _tasto(KEY_A) - _tasto(KEY_D)
		if motore_accesso:
			gas = _tasto(KEY_W) - _tasto(KEY_S)

	# Cambio marcia automatico: sale a 5500 giri, scende sotto 2200 (con frizione breve)
	frizione = maxf(0.0, frizione - delta)
	var v := absf(vel)
	var vmax_marcia: float = float(MARCE[marcia]["vmax"])
	rpm = clampf(900.0 + (v / vmax_marcia) * 5100.0, 900.0, 6200.0)
	if motore_accesso and frizione <= 0.0:
		if rpm > 5500.0 and marcia < MARCE.size() - 1:
			marcia += 1
			frizione = 0.22
		elif rpm < 2200.0 and marcia > 0:
			marcia -= 1
			frizione = 0.18
	vmax_marcia = float(MARCE[marcia]["vmax"])
	rpm = clampf(900.0 + (v / vmax_marcia) * 5100.0, 900.0, 6200.0) if motore_accesso else 0.0

	# Coppia del 1.1 Fire: piena intorno ai 3200 giri, più debole ai regimi estremi
	var coppia := clampf(0.68 + 0.32 * (1.0 - absf(rpm - 3200.0) / 2800.0), 0.48, 1.0)
	var accel: float = accelerazione_base * float(MARCE[marcia]["ratio"]) * coppia
	if frizione > 0.0:
		accel *= 0.15
	var resist := 0.00035 * v * v + 0.12      # aria + attrito rotolamento (m/s²)
	var vel_prima := vel
	if mano or not guida:
		vel = move_toward(vel, 0.0, freno_mano * delta)
	elif gas == 0.0:
		var frena_motore := (1.1 if motore_accesso else 0.35) + resist
		vel = move_toward(vel, 0.0, frena_motore * delta)
	elif gas * vel < 0.0 and absf(vel) > 0.25:
		vel = move_toward(vel, 0.0, freno * delta)
	else:
		var spinta := accel if gas > 0.0 else accelerazione_base * 0.55
		vel = clampf(vel + gas * maxf(spinta - resist, 0.0) * delta, -vel_retro, vel_max)
	accel_reale = (vel - vel_prima) / maxf(delta, 0.0001)

	if stop_on != null:
		stop_on.visible = guida and (mano or (gas * vel < 0.0 and absf(vel) > 0.2) or (gas < 0.0 and absf(vel) < 0.2 and motore_accesso))

	# Meno sterzo ad alta velocità
	var limite := sterzo_max * lerpf(1.0, 0.28, absf(vel) / vel_max)
	sterzo = move_toward(sterzo, dir * limite, 1.4 * delta)
	rotate_y(vel / passo * tan(sterzo) * delta)

	var f := -global_basis.z
	velocity.x = f.x * vel * UNIT
	velocity.z = f.z * vel * UNIT
	if not is_on_floor():
		velocity.y -= gravity * delta
	move_and_slide()
	if is_on_wall():
		vel = get_real_velocity().dot(f) / UNIT

	if global_position.y < -65.0:
		global_position = last_safe + Vector3.UP * 0.15
		velocity = Vector3.ZERO
		vel = 0.0
	elif is_on_floor():
		last_safe = global_position
	_sospensioni(delta)
	_anima(delta)
	_fx_camera(delta)

	if guida:
		var p := global_position
		if limiti.size.x > margine * 2.0 + 10.0 and limiti.size.z > margine * 2.0 + 10.0:
			p.x = clampf(p.x, limiti.position.x + margine, limiti.end.x - margine)
			p.z = clampf(p.z, limiti.position.z + margine, limiti.end.z - margine)
			global_position = p
		# Il player segue l'auto: così minimappa, mappa e lampioni funzionano
		player.global_position = global_position
		player.rotation.y = rotation.y
		_suono_motore(gas, delta)


# Quattro raycast alle ruote: molle + ammortizzatori, beccheggio in frenata e rollio in curva
func _sospensioni(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var ex := [get_rid()]
	if player != null:
		ex.append(player.get_rid())
	var comp_tot := 0.0
	var comp_ant := 0.0
	var comp_post := 0.0
	var comp_sin := 0.0
	var comp_des := 0.0
	for i in MOUNT_SOSP.size():
		var start := global_transform * (MOUNT_SOSP[i] * UNIT)
		var end := start - global_basis.y * (0.55 + corsa_sospensione) * UNIT
		var q := PhysicsRayQueryParameters3D.create(start, end)
		q.exclude = ex
		var hit := space.intersect_ray(q)
		var c := -0.05
		if not hit.is_empty():
			c = clampf(0.55 - start.distance_to(hit.position) / UNIT, -0.05, corsa_sospensione)
		sosp_comp[i] = lerpf(sosp_comp[i], c, clampf(delta * 18.0, 0.0, 1.0))
		comp_tot += sosp_comp[i]
		if i < 2:
			comp_ant += sosp_comp[i] * 0.5
		else:
			comp_post += sosp_comp[i] * 0.5
		if i % 2 == 0:
			comp_sin += sosp_comp[i] * 0.5
		else:
			comp_des += sosp_comp[i] * 0.5
		if i < ruote.size():
			ruote[i][0].position.y = ruote[i][3] + sosp_comp[i] * 0.75

	var target_y := -(comp_tot * 0.25) * 0.6
	var laterale := vel * tan(sterzo) / passo
	var target_pitch := (comp_ant - comp_post) * 0.45 - accel_reale * 0.012
	var target_roll := (comp_des - comp_sin) * 0.45 + laterale * 0.016
	var k := rigidezza_sospensione
	var c_s := smorzamento_sospensione
	sosp_vy += (k * (target_y - sosp_y) - c_s * sosp_vy) * delta
	sosp_y = clampf(sosp_y + sosp_vy * delta, -0.16, 0.12)
	sosp_vpitch += (k * (target_pitch - sosp_pitch) - c_s * sosp_vpitch) * delta
	sosp_pitch = clampf(sosp_pitch + sosp_vpitch * delta, -0.10, 0.10)
	sosp_vroll += (k * (target_roll - sosp_roll) - c_s * sosp_vroll) * delta
	sosp_roll = clampf(sosp_roll + sosp_vroll * delta, -0.10, 0.10)
	corpo.position.y = sosp_y * UNIT

	# Inclinazione sul terreno + molle
	var n: Vector3 = global_basis.inverse() * get_floor_normal() if is_on_floor() else Vector3.UP
	var floor_q := Quaternion(Vector3.UP, n.normalized())
	var dyn_q := Quaternion(Vector3.RIGHT, sosp_pitch) * Quaternion(Vector3.FORWARD, sosp_roll)
	corpo.quaternion = corpo.quaternion.slerp(floor_q * dyn_q, clampf(delta * 8.0, 0.0, 1.0))


func _anima(delta: float) -> void:
	giro = fposmod(giro + vel / raggio_ruota * delta, TAU)
	for r in ruote:
		var b: Basis = Basis(Vector3.RIGHT, giro) * r[1]
		if r[2]:
			b = Basis(Vector3.UP, sterzo) * b
		r[0].basis = b
	if volante != null:
		var a := deg_to_rad(rotazione_volante) * sterzo / sterzo_max
		volante.basis = volante_base * Basis(asse_volante.normalized(), a)


# Visuale, FOV dinamico, bob della sospensione e motion blur
func _fx_camera(delta: float) -> void:
	var vn := clampf(absf(vel) / vel_max, 0.0, 1.0)
	var base := Vector3.ZERO
	var pitch := 0.0
	var yaw := guarda.x

	match vista:
		0:
			base = occhi_auto
			pitch = guarda.y
		1:
			base = Vector3(0.0, 1.0, -1.35)
			pitch = -0.04 + guarda.y * 0.6
		2:
			# Terza persona: la camera orbita attorno a un punto fisso
			# al centro dell'auto e ruota insieme all'orbita per guardarla.
			var punto_mira := Vector3(0.0, 0.9, 0.0)
			var altezza_orbita := 1.8 + guarda.y * 1.5
			var offset := Basis(Vector3.UP, guarda.x) * Vector3(0.0, altezza_orbita, 4.0)
			base = punto_mira + offset
			yaw = guarda.x
			pitch = -atan2(altezza_orbita, 4.0)
	if effetto_movimento:
		# Abitacolo: movimento molto leggero, giusto per dare sensazione
		# di strada senza far oscillare la visuale insieme alla carrozzeria.
		var fattore_camera := 0.045 if vista == 0 else 1.0
		if vista == 0:
			base.y += (sosp_y * 0.25 + sosp_vy * 0.004) * intensita_fx * fattore_camera
			var fov_interno := 75.0 + 2.0 * vn * intensita_fx
			cam.fov = lerpf(cam.fov, fov_interno, clampf(delta * 2.0, 0.0, 1.0))
			var roll_interno := (sosp_roll * 0.16 - sterzo * 0.012) * intensita_fx
			cam.rotation.z = lerpf(cam.rotation.z, roll_interno, clampf(delta * 3.0, 0.0, 1.0))
		else:
			base.y += (sosp_y * 0.45 + sosp_vy * 0.010) * intensita_fx
			cam.fov = lerpf(cam.fov, 74.0 + 13.0 * vn * intensita_fx, clampf(delta * 3.0, 0.0, 1.0))
			cam.rotation.z = lerpf(cam.rotation.z, (sosp_roll * 0.4 - sterzo * 0.035) * intensita_fx, clampf(delta * 6.0, 0.0, 1.0))
	else:
		cam.fov = lerpf(cam.fov, 75.0, clampf(delta * 3.0, 0.0, 1.0))
		cam.rotation.z = 0.0
	cam.position = base * UNIT
	cam.rotation.x = pitch
	cam.rotation.y = yaw

	var blur := 0.0
	var rad := 0.0
	var d := Vector2.ZERO
	if guida:
		blur = (0.004 * vn + 0.002 * mouse_impulso) * intensita_fx
		rad = 0.010 * vn * intensita_fx
		d = Vector2(-sterzo * 0.6 - guarda.x * 0.12, 0.0) * intensita_fx
	_applica_fx(d, blur, rad)
	mouse_impulso = maxf(0.0, mouse_impulso - delta * 3.0)


func _applica_fx(d: Vector2, blur: float, rad: float) -> void:
	var parent := get_parent()
	if parent != null and parent.has_method("set_car_fx"):
		parent.call("set_car_fx", d, blur, rad)


# Marce automatiche: i giri salgono dentro la marcia e si sfumano i due campioni più vicini
func _suono_motore(gas: float, delta: float) -> void:
	if not motore_accesso:
		for p in motore + esterni_audio:
			p.volume_db = lerpf(p.volume_db, -80.0, clampf(delta * 8.0, 0.0, 1.0))
			if p.volume_db < -55.0:
				p.stop()
		return
	var meta := clampf(rpm, 900.0, 6000.0)
	if gas == 0.0:
		meta = lerpf(900.0, meta, 0.8)
	mix_esterno = move_toward(mix_esterno,0.0 if vista == 0 else 1.0,delta*5.0)
	for i in motore.size():
		var peso := clampf(1.0 - absf(maxf(meta, 1000.0) - RPM[i]) / 1000.0, 0.0, 1.0)
		motore[i].volume_linear = maxf(.0001,sqrt(peso*(1.0-mix_esterno))*.58)
		esterni_audio[i].volume_linear = maxf(.0001,sqrt(peso*mix_esterno)*.52)
		esterni_audio[i].pitch_scale = maxf(meta,1000.0)/RPM[i]
		motore[i].pitch_scale = maxf(meta, 1000.0) / RPM[i]
