extends Node3D

## Flipper 3D della missione "Pinball Wizard".
## Il corpo e il vetro vengono dal modello statico Kenney (CC0); palette, leva,
## bumper, bersagli, pallina e display sono ricostruiti qui come parti mobili.
## La fisica e' 2D nel piano del playfield (x, z) e viene mappata sul 3D: cosi'
## i rimbalzi sono stabili ma la scena resta completamente tridimensionale.

signal bumper_hit(index: int)
signal sling_hit(side: int)
signal target_hit(index: int)
signal flipper_hit(side: int)
signal ball_drained
signal launched
signal score_changed(value: int)
signal sabotage_started(kind: String)

const PINBALL_MODEL := "res://assets/models/pinball/pinball.glb"

const PLAY_HALF_W := 0.46
const PLAY_TOP := -0.76
const PLAY_DRAIN := 0.86
const BALL_RADIUS := 0.042
const GRAVITY := 2.55
const WALL_RESTITUTION := 0.72
const FLIPPER_LEN := 0.33
const FLIPPER_RADIUS := 0.032
const FLIPPER_PIVOT_L := Vector2(-0.27, 0.58)
const FLIPPER_PIVOT_R := Vector2(0.27, 0.58)
const FLIPPER_REST := 0.35
const FLIPPER_ACTIVE := -0.55
const BUMPERS := [Vector2(0.0, -0.35), Vector2(-0.25, -0.06), Vector2(0.25, -0.06)]
const BUMPER_RADIUS := 0.085
const TARGETS := [Vector2(-0.18, -0.57), Vector2(0.0, -0.61), Vector2(0.18, -0.57)]
const TARGET_RADIUS := 0.045
const SLING_L_A := Vector2(-0.41, 0.26)
const SLING_L_B := Vector2(-0.25, 0.44)
const SLING_R_A := Vector2(0.41, 0.26)
const SLING_R_B := Vector2(0.25, 0.44)
const PLUNGER_POS := Vector2(0.38, 0.70)

const GOLD := Color("#D4B84A")
const PEACH := Color("#E0B96A")
const BORDEAUX := Color("#B03A3A")
const BONE := Color("#F2EBD0")
const INK := Color("#0B0C10")

var score := 0
var target_score := 1500
var sabotage_difficulty := 0.5
var ball_number := 1
var sabotage_label := ""

var ball_pos := PLUNGER_POS
var ball_vel := Vector2.ZERO
var left_angle := FLIPPER_REST
var right_angle := FLIPPER_REST
var invert_left := 0.0
var freeze_left := 0.0
var shake_left := 0.0
var shake_strength := 0.0
var tilt := 0.0
var cap_active := false
var cap_pos := Vector2.ZERO
var cap_vel := Vector2.ZERO
var cap_left := 0.0

var _ball_waiting := true
var _launch_timer := 1.0
var _accum := 0.0
var _time := 0.0
var _plunger_t := 0.0
var _left_cd := 0.0
var _right_cd := 0.0
var _sling_cd_l := 0.0
var _sling_cd_r := 0.0
var _bumper_flash: Array[float] = [0.0, 0.0, 0.0]
var _sling_flash := 0.0
var _target_down: Array[bool] = [false, false, false]
var _target_reset := 0.0
var _stuck_time := 0.0

var _playfield: Node3D
var _ball_mesh: MeshInstance3D
var _flipper_l_pivot: Node3D
var _flipper_r_pivot: Node3D
var _flipper_mats: Array[StandardMaterial3D] = []
var _clamp_l: Node3D
var _clamp_r: Node3D
var _bumper_nodes: Array[Node3D] = []
var _bumper_caps: Array[MeshInstance3D] = []
var _bumper_mats: Array[StandardMaterial3D] = []
var _sling_mats: Array[StandardMaterial3D] = []
var _target_nodes: Array[Node3D] = []
var _target_mats: Array[StandardMaterial3D] = []
var _plunger_node: Node3D
var _cap_node: Node3D
var _display_label: Label3D
var _display_panel: MeshInstance3D
var _table_light: OmniLight3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	set_process(false)
	_build()


func _build() -> void:
	_build_body()
	_build_playfield()
	_build_flippers()
	_build_bumpers()
	_build_slingshots()
	_build_targets()
	_build_plunger()
	_build_ball()
	_build_display()
	_build_lights()
	_update_visuals(0.0)


func _build_body() -> void:
	var packed := load(PINBALL_MODEL) as PackedScene
	if packed != null:
		var model := packed.instantiate() as Node3D
		if model != null:
			model.name = "KenneyPinballBody"
			model.scale = Vector3.ONE * 2.8
			add_child(model)
			_darken_model(model)
	# Piedini metallici appena visibili sotto il corpo.
	for x in [-0.52, 0.52]:
		for z in [-0.55, 0.72]:
			var leg := _box_mesh(Vector3(0.055, 0.12, 0.055), Vector3(x, 0.06, z), Color(0.08, 0.08, 0.09), self)
			leg.material_override = _metal(Color(0.10, 0.10, 0.12), 0.5)


func _darken_model(root: Node) -> void:
	# Il kit Kenney usa un atlante molto chiaro. Lo scuriamo per la sala buia
	# e nascondiamo il vetro statico, che altrimenti copre il playfield mobile.
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if mi.name.to_lower().contains("ignore") or mi.name.to_lower().contains("glass"):
			mi.visible = false
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(s)
			if mat is StandardMaterial3D:
				var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				if dup.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or dup.albedo_color.a < 0.95:
					mi.visible = false
					continue
				dup.albedo_color = dup.albedo_color.darkened(0.60)
				dup.roughness = maxf(dup.roughness, 0.55)
				dup.metallic = minf(dup.metallic, 0.25)
				mi.set_surface_override_material(s, dup)


func _build_playfield() -> void:
	_playfield = Node3D.new()
	_playfield.name = "Playfield"
	# Sopra il vetro del modello (alto circa 1,10 m): cosi' il playfield scuro
	# ricostruito non viene coperto dalla superficie chiara del GLB.
	_playfield.position = Vector3(0.0, 1.17, 0.06)
	_playfield.rotation.x = -0.06
	add_child(_playfield)

	# Superficie scura sopra il vetro del modello statico.
	_box_mesh(Vector3(0.92, 0.035, 1.60), Vector3.ZERO, Color(0.035, 0.045, 0.040), _playfield)
	# Bordi laterali e arco superiore.
	_box_mesh(Vector3(0.035, 0.07, 1.60), Vector3(-0.46, 0.04, 0.0), Color(0.16, 0.13, 0.09), _playfield)
	_box_mesh(Vector3(0.035, 0.07, 1.60), Vector3(0.46, 0.04, 0.0), Color(0.16, 0.13, 0.09), _playfield)
	_box_mesh(Vector3(0.92, 0.07, 0.035), Vector3(0.0, 0.04, -0.76), Color(0.16, 0.13, 0.09), _playfield)
	# Guida di lancio a destra.
	_box_mesh(Vector3(0.025, 0.05, 0.62), Vector3(0.445, 0.035, 0.42), GOLD.darkened(0.35), _playfield)
	# Linee decorative sul playfield.
	_box_mesh(Vector3(0.012, 0.006, 1.18), Vector3(0.0, 0.021, -0.12), GOLD.darkened(0.55), _playfield)
	_box_mesh(Vector3(0.62, 0.006, 0.012), Vector3(0.0, 0.021, 0.22), BORDEAUX.darkened(0.45), _playfield)
	for x in [-0.28, 0.28]:
		_box_mesh(Vector3(0.012, 0.006, 0.42), Vector3(x, 0.021, 0.30), GOLD.darkened(0.6), _playfield)
	# Buca di drenaggio.
	_box_mesh(Vector3(0.22, 0.01, 0.10), Vector3(0.0, 0.012, 0.78), Color(0.005, 0.005, 0.006), _playfield)
	# Scritta sul playfield, sdraiata.
	var mark := Label3D.new()
	mark.text = "PINBALL WIZARD"
	mark.font_size = 26
	mark.pixel_size = 0.0026
	mark.modulate = GOLD.darkened(0.15)
	mark.outline_size = 0
	mark.position = Vector3(0.0, 0.024, -0.58)
	mark.rotation.x = -PI * 0.5
	_playfield.add_child(mark)


func _build_flippers() -> void:
	_flipper_l_pivot = Node3D.new()
	_flipper_l_pivot.position = Vector3(FLIPPER_PIVOT_L.x, 0.045, FLIPPER_PIVOT_L.y)
	_playfield.add_child(_flipper_l_pivot)
	_flipper_r_pivot = Node3D.new()
	_flipper_r_pivot.position = Vector3(FLIPPER_PIVOT_R.x, 0.045, FLIPPER_PIVOT_R.y)
	_playfield.add_child(_flipper_r_pivot)

	var left_mat := _metal(PEACH, 0.35)
	var right_mat := _metal(PEACH, 0.35)
	_flipper_mats.clear()
	_flipper_mats.append(left_mat)
	_flipper_mats.append(right_mat)
	var rubber_mat := StandardMaterial3D.new()
	rubber_mat.albedo_color = Color(0.22, 0.08, 0.08)
	rubber_mat.roughness = 0.9

	var left_body := _box_mesh(Vector3(FLIPPER_LEN, 0.045, 0.075), Vector3(FLIPPER_LEN * 0.5, 0.0, 0.0), PEACH, _flipper_l_pivot)
	left_body.material_override = left_mat
	var left_rubber := _box_mesh(Vector3(FLIPPER_LEN, 0.014, 0.018), Vector3(FLIPPER_LEN * 0.5, 0.025, -0.038), Color(0.22, 0.08, 0.08), _flipper_l_pivot)
	left_rubber.material_override = rubber_mat
	_box_mesh(Vector3(0.055, 0.06, 0.075), Vector3.ZERO, BORDEAUX, _flipper_l_pivot)

	var right_body := _box_mesh(Vector3(FLIPPER_LEN, 0.045, 0.075), Vector3(-FLIPPER_LEN * 0.5, 0.0, 0.0), PEACH, _flipper_r_pivot)
	right_body.material_override = right_mat
	var right_rubber := _box_mesh(Vector3(FLIPPER_LEN, 0.014, 0.018), Vector3(-FLIPPER_LEN * 0.5, 0.025, -0.038), Color(0.22, 0.08, 0.08), _flipper_r_pivot)
	right_rubber.material_override = rubber_mat
	_box_mesh(Vector3(0.055, 0.06, 0.075), Vector3.ZERO, BORDEAUX, _flipper_r_pivot)

	# Morsetti rossi visibili quando Biscottino blocca le palette.
	_clamp_l = _make_clamp(_flipper_l_pivot, 1.0)
	_clamp_r = _make_clamp(_flipper_r_pivot, -1.0)
	_clamp_l.visible = false
	_clamp_r.visible = false


func _make_clamp(parent: Node3D, side: float) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(0.10 * side, 0.035, 0.0)
	parent.add_child(root)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = BORDEAUX
	mat.emission_enabled = true
	mat.emission = BORDEAUX
	mat.emission_energy_multiplier = 1.6
	for x in [-0.035, 0.035]:
		var bar := _box_mesh(Vector3(0.018, 0.10, 0.12), Vector3(x, 0.0, 0.0), BORDEAUX, root)
		bar.material_override = mat
	var bolt := _cylinder_mesh(0.035, 0.02, Vector3(0.0, 0.06, 0.0), BORDEAUX, root)
	bolt.material_override = mat
	return root


func _build_bumpers() -> void:
	for i in range(BUMPERS.size()):
		var pos: Vector2 = BUMPERS[i]
		var root := Node3D.new()
		root.position = Vector3(pos.x, 0.03, pos.y)
		_playfield.add_child(root)
		_bumper_nodes.append(root)

		var base := _cylinder_mesh(BUMPER_RADIUS, 0.06, Vector3(0.0, 0.0, 0.0), BORDEAUX.darkened(0.35), root)
		var ring_mat := _emissive(GOLD, 0.8)
		var ring := _cylinder_mesh(BUMPER_RADIUS * 0.92, 0.018, Vector3(0.0, 0.035, 0.0), GOLD, root)
		ring.material_override = ring_mat
		var cap_mat := _emissive(BORDEAUX.lightened(0.15), 1.1)
		var cap := _cylinder_mesh(BUMPER_RADIUS * 0.62, 0.045, Vector3(0.0, 0.055, 0.0), BORDEAUX, root)
		cap.material_override = cap_mat
		_bumper_mats.append(cap_mat)
		_bumper_caps.append(cap)
		# Piccola luce colorata sul bumper: rende il colpo leggibile nel buio.
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.42, 0.30)
		light.light_energy = 0.35
		light.omni_range = 0.55
		light.position = Vector3(0.0, 0.13, 0.0)
		root.add_child(light)


func _build_slingshots() -> void:
	_sling_mats.clear()
	_make_sling(SLING_L_A, SLING_L_B, true)
	_make_sling(SLING_R_A, SLING_R_B, false)


func _make_sling(a: Vector2, b: Vector2, left: bool) -> void:
	var mid := (a + b) * 0.5
	var length := a.distance_to(b)
	var angle := atan2(b.y - a.y, b.x - a.x)
	var root := Node3D.new()
	root.position = Vector3(mid.x, 0.03, mid.y)
	root.rotation.y = -angle
	_playfield.add_child(root)
	var mat := _emissive(BORDEAUX.lightened(0.10), 0.55)
	var bar := _box_mesh(Vector3(length, 0.055, 0.05), Vector3.ZERO, BORDEAUX, root)
	bar.material_override = mat
	_sling_mats.append(mat)
	var glow := _box_mesh(Vector3(length * 0.8, 0.008, 0.02), Vector3(0.0, 0.031, -0.02), GOLD, root)
	glow.material_override = _emissive(GOLD, 0.5)


func _build_targets() -> void:
	for i in range(TARGETS.size()):
		var pos: Vector2 = TARGETS[i]
		var root := Node3D.new()
		root.position = Vector3(pos.x, 0.03, pos.y)
		_playfield.add_child(root)
		_target_nodes.append(root)
		var mat := _emissive(GOLD.lightened(0.08), 0.5)
		var face := _box_mesh(Vector3(0.09, 0.075, 0.022), Vector3(0.0, 0.037, 0.0), GOLD, root)
		face.material_override = mat
		_target_mats.append(mat)
		var stripe := _box_mesh(Vector3(0.07, 0.018, 0.004), Vector3(0.0, 0.045, -0.013), BORDEAUX, root)
		stripe.material_override = _emissive(BORDEAUX, 0.7)


func _build_plunger() -> void:
	_plunger_node = Node3D.new()
	_plunger_node.position = Vector3(PLUNGER_POS.x, 0.04, PLUNGER_POS.y + 0.10)
	_playfield.add_child(_plunger_node)
	var rod := _cylinder_mesh(0.018, 0.22, Vector3(0.0, 0.0, 0.0), Color(0.55, 0.55, 0.58), _plunger_node)
	rod.rotation.x = PI * 0.5
	rod.material_override = _metal(Color(0.55, 0.55, 0.58), 0.3)
	var knob := _sphere_mesh(0.035, Vector3(0.0, 0.0, 0.13), BORDEAUX, _plunger_node)
	knob.material_override = _emissive(BORDEAUX, 0.4)
	# La pallina parte appoggiata alla leva.
	_ball_waiting = true
	_launch_timer = 1.0


func _build_ball() -> void:
	_ball_mesh = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = BALL_RADIUS
	sphere.height = BALL_RADIUS * 2.0
	sphere.radial_segments = 20
	sphere.rings = 12
	_ball_mesh.mesh = sphere
	var ball_mat := StandardMaterial3D.new()
	ball_mat.albedo_color = Color(0.92, 0.94, 0.98)
	ball_mat.metallic = 0.30
	ball_mat.roughness = 0.22
	ball_mat.emission_enabled = true
	ball_mat.emission = Color(0.55, 0.60, 0.72)
	ball_mat.emission_energy_multiplier = 0.28
	_ball_mesh.material_override = ball_mat
	_ball_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_playfield.add_child(_ball_mesh)
	_ball_mesh.position = Vector3(ball_pos.x, BALL_RADIUS + 0.025, ball_pos.y)

	# Tappo di birra usato dal sabotaggio "cap".
	_cap_node = Node3D.new()
	_cap_node.position = Vector3(0.0, 0.045, 0.0)
	_playfield.add_child(_cap_node)
	var cap := _cylinder_mesh(0.055, 0.014, Vector3.ZERO, BORDEAUX, _cap_node)
	cap.material_override = _emissive(BORDEAUX.lightened(0.12), 0.9)
	var ring := _cylinder_mesh(0.060, 0.007, Vector3(0.0, -0.005, 0.0), BONE, _cap_node)
	ring.material_override = _metal(BONE, 0.5)
	# Denti della corona: rendono il tappo riconoscibile anche in movimento.
	for i in range(10):
		var a := TAU * float(i) / 10.0
		var tooth := _box_mesh(Vector3(0.016, 0.016, 0.022),
			Vector3(cos(a) * 0.058, 0.0, sin(a) * 0.058), BONE, _cap_node)
		tooth.rotation.y = -a
		tooth.material_override = _metal(BONE.darkened(0.12), 0.45)
	_cap_node.visible = false


func _build_display() -> void:
	_display_panel = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.56, 0.26)
	_display_panel.mesh = quad
	var panel_mat := StandardMaterial3D.new()
	panel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	panel_mat.albedo_color = Color(0.012, 0.018, 0.020)
	_display_panel.material_override = panel_mat
	_display_panel.position = Vector3(0.0, 1.62, -0.305)
	add_child(_display_panel)

	_display_label = Label3D.new()
	_display_label.text = "PUNTEGGIO 0000\nPALLA 1"
	_display_label.font_size = 32
	_display_label.pixel_size = 0.0017
	_display_label.outline_size = 8
	_display_label.modulate = GOLD
	_display_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_display_label.position = Vector3(0.0, 1.62, -0.298)
	add_child(_display_label)


func _build_lights() -> void:
	_table_light = OmniLight3D.new()
	_table_light.light_color = Color(1.0, 0.82, 0.58)
	_table_light.light_energy = 0.30
	_table_light.omni_range = 2.4
	_table_light.position = Vector3(0.0, 1.45, 0.35)
	_table_light.shadow_enabled = false
	add_child(_table_light)


func configure(target: int, difficulty: float) -> void:
	target_score = maxi(100, target)
	sabotage_difficulty = clampf(difficulty, 0.0, 1.0)


func reset_ball() -> void:
	ball_number = 1
	score = 0
	ball_pos = PLUNGER_POS
	ball_vel = Vector2.ZERO
	_ball_waiting = true
	_launch_timer = 1.0
	_stuck_time = 0.0
	cap_active = false
	cap_left = 0.0
	invert_left = 0.0
	freeze_left = 0.0
	shake_left = 0.0
	shake_strength = 0.0
	sabotage_label = ""
	_target_down[0] = false
	_target_down[1] = false
	_target_down[2] = false
	_target_reset = 0.0
	_update_visuals(0.0)
	score_changed.emit(score)


func tick(delta: float, left: bool, right: bool, launch: bool) -> void:
	_time += delta
	_accum += delta

	# I timer dei sabotaggi scorrono anche prima che la pallina sia in gioco.
	invert_left = maxf(0.0, invert_left - delta)
	freeze_left = maxf(0.0, freeze_left - delta)
	shake_left = maxf(0.0, shake_left - delta)
	cap_left = maxf(0.0, cap_left - delta)
	if cap_left <= 0.0:
		cap_active = false
	if _target_reset > 0.0:
		_target_reset -= delta
		if _target_reset <= 0.0:
			_target_down[0] = false
			_target_down[1] = false
			_target_down[2] = false

	if invert_left > 0.0:
		var swap := left
		left = right
		right = swap
	if freeze_left > 0.0:
		left = false
		right = false
	var left_target := FLIPPER_ACTIVE if left else FLIPPER_REST
	var right_target := FLIPPER_ACTIVE if right else FLIPPER_REST
	left_angle = move_toward(left_angle, left_target, 13.0 * delta)
	right_angle = move_toward(right_angle, right_target, 13.0 * delta)

	if _ball_waiting:
		_launch_timer -= delta
		if launch or _launch_timer <= 0.0:
			_launch()
	else:
		var steps := 0
		while _accum >= 1.0 / 120.0 and steps < 10:
			_step(1.0 / 120.0)
			_accum -= 1.0 / 120.0
			steps += 1
		# Anti-blocco: se la pallina resta ferma troppo a lungo, la si sblocca.
		if ball_vel.length() < 0.02:
			_stuck_time += delta
			if _stuck_time > 2.4:
				ball_vel = Vector2(_rng.randf_range(-0.5, 0.5), -0.65)
				_stuck_time = 0.0
		else:
			_stuck_time = 0.0
	_update_visuals(delta)


func _launch() -> void:
	_ball_waiting = false
	ball_pos = PLUNGER_POS
	ball_vel = Vector2(-0.30, -2.55)
	_plunger_t = 0.24
	launched.emit()


func _step(dt: float) -> void:
	_left_cd = maxf(0.0, _left_cd - dt)
	_right_cd = maxf(0.0, _right_cd - dt)
	_sling_cd_l = maxf(0.0, _sling_cd_l - dt)
	_sling_cd_r = maxf(0.0, _sling_cd_r - dt)

	ball_vel.y += GRAVITY * dt
	ball_pos += ball_vel * dt

	# Pareti laterali e arco superiore.
	if ball_pos.x - BALL_RADIUS < -PLAY_HALF_W:
		ball_pos.x = -PLAY_HALF_W + BALL_RADIUS
		ball_vel.x = absf(ball_vel.x) * WALL_RESTITUTION
	if ball_pos.x + BALL_RADIUS > PLAY_HALF_W:
		ball_pos.x = PLAY_HALF_W - BALL_RADIUS
		ball_vel.x = -absf(ball_vel.x) * WALL_RESTITUTION
	if ball_pos.y - BALL_RADIUS < PLAY_TOP:
		ball_pos.y = PLAY_TOP + BALL_RADIUS
		ball_vel.y = absf(ball_vel.y) * WALL_RESTITUTION

	# Bumper.
	for i in range(BUMPERS.size()):
		var bumper: Vector2 = BUMPERS[i]
		var d := ball_pos - bumper
		if d.length() < BALL_RADIUS + BUMPER_RADIUS and d.length() > 0.001:
			ball_pos = bumper + d.normalized() * (BALL_RADIUS + BUMPER_RADIUS + 0.002)
			ball_vel = d.normalized() * maxf(1.35, ball_vel.length() * 0.92)
			_bumper_flash[i] = 1.0
			add_score(60)
			bumper_hit.emit(i)

	# Slingshot.
	_sling_collide(SLING_L_A, SLING_L_B, 0, true)
	_sling_collide(SLING_R_A, SLING_R_B, 1, false)

	# Palette.
	_flipper_collide(FLIPPER_PIVOT_L, left_angle, 1.0, true)
	_flipper_collide(FLIPPER_PIVOT_R, right_angle, -1.0, false)

	# Bersagli.
	for i in range(TARGETS.size()):
		if _target_down[i]:
			continue
		var target: Vector2 = TARGETS[i]
		var d := ball_pos - target
		if d.length() < BALL_RADIUS + TARGET_RADIUS:
			_target_down[i] = true
			add_score(50)
			target_hit.emit(i)
			ball_vel = d.normalized() * maxf(0.75, ball_vel.length() * 0.7)
			if _target_down[0] and _target_down[1] and _target_down[2]:
				add_score(200)
				_target_reset = 2.2

	# Tappo lanciato da Biscottino.
	if cap_active:
		cap_pos += cap_vel * dt
		if cap_pos.x < -PLAY_HALF_W + 0.05:
			cap_pos.x = -PLAY_HALF_W + 0.05
			cap_vel.x = absf(cap_vel.x) * 0.8
		elif cap_pos.x > PLAY_HALF_W - 0.05:
			cap_pos.x = PLAY_HALF_W - 0.05
			cap_vel.x = -absf(cap_vel.x) * 0.8
		if cap_pos.y < PLAY_TOP + 0.08:
			cap_pos.y = PLAY_TOP + 0.08
			cap_vel.y = absf(cap_vel.y) * 0.8
		elif cap_pos.y > 0.68:
			cap_pos.y = 0.68
			cap_vel.y = -absf(cap_vel.y) * 0.8
		var d := ball_pos - cap_pos
		if d.length() < BALL_RADIUS + 0.055 and d.length() > 0.001:
			ball_pos = cap_pos + d.normalized() * (BALL_RADIUS + 0.057)
			ball_vel = d.normalized() * maxf(0.95, ball_vel.length() * 0.85)
			cap_vel = -cap_vel * 0.7
			add_score(20)

	# Drenaggio.
	if ball_pos.y > PLAY_DRAIN:
		_drain()


func _sling_collide(a: Vector2, b: Vector2, side: int, is_left: bool) -> void:
	var closest := _closest_on_segment(ball_pos, a, b)
	var d := ball_pos - closest
	if d.length() < BALL_RADIUS + 0.022 and d.length() > 0.001:
		ball_pos = closest + d.normalized() * (BALL_RADIUS + 0.024)
		var cd := _sling_cd_l if is_left else _sling_cd_r
		if cd <= 0.0:
			ball_vel = d.normalized() * maxf(1.05, ball_vel.length() * 0.9)
			_sling_flash = 1.0
			add_score(30)
			sling_hit.emit(side)
			if is_left:
				_sling_cd_l = 0.18
			else:
				_sling_cd_r = 0.18


func _flipper_collide(pivot: Vector2, angle: float, side: float, is_left: bool) -> void:
	var dir := Vector2(cos(angle) * side, sin(angle))
	var tip := pivot + dir * FLIPPER_LEN
	var closest := _closest_on_segment(ball_pos, pivot, tip)
	var d := ball_pos - closest
	if d.length() >= BALL_RADIUS + FLIPPER_RADIUS or d.length() <= 0.001:
		return
	var n := d.normalized()
	ball_pos = closest + n * (BALL_RADIUS + FLIPPER_RADIUS + 0.002)
	var cd := _left_cd if is_left else _right_cd
	var pressed := (left_angle < FLIPPER_REST - 0.12) if is_left else (right_angle < FLIPPER_REST - 0.12)
	if pressed:
		ball_vel = n * 1.15 + Vector2(0.0, -0.72)
		if cd <= 0.0:
			add_score(5)
			flipper_hit.emit(0 if is_left else 1)
			if is_left:
				_left_cd = 0.16
			else:
				_right_cd = 0.16
	else:
		ball_vel = ball_vel.bounce(n) * 0.62


func _drain() -> void:
	if _ball_waiting:
		return
	ball_number += 1
	_ball_waiting = true
	_launch_timer = 0.9
	ball_pos = PLUNGER_POS
	ball_vel = Vector2.ZERO
	cap_active = false
	cap_left = 0.0
	sabotage_label = ""
	ball_drained.emit()


func shake(duration: float, strength: float) -> void:
	shake_left = maxf(shake_left, duration)
	shake_strength = maxf(shake_strength, strength)
	if not _ball_waiting:
		ball_vel.x += _rng.randf_range(-0.45, 0.45) * strength
		ball_vel.y += 0.05


func start_sabotage(kind: String, duration: float, strength: float) -> void:
	match kind:
		"shake":
			sabotage_label = "BISCOTTINO SCUOTE IL FLIPPER!"
			shake(duration, strength)
		"invert":
			sabotage_label = "BISCOTTINO INVERTE I COMANDI!"
			invert_left = maxf(invert_left, duration)
		"lock":
			sabotage_label = "BISCOTTINO BLOCCA LE PALETTE!"
			freeze_left = maxf(freeze_left, duration)
		"cap":
			sabotage_label = "BISCOTTINO LANCIA UN TAPPO!"
			cap_active = true
			cap_pos = Vector2(0.30, 0.42)
			cap_vel = Vector2(-0.90, -0.30)
			cap_left = maxf(cap_left, duration)
		_:
			return
	sabotage_started.emit(kind)


func add_score(points: int) -> void:
	score += points
	score_changed.emit(score)


func set_display(ball_value: int) -> void:
	if _display_label == null:
		return
	_display_label.text = "PUNTEGGIO %04d\nPALLA %d" % [score, ball_value]


func _update_visuals(delta: float) -> void:
	if _playfield == null:
		return
	# Palette: rotazione visibile e coerente con la fisica.
	_flipper_l_pivot.rotation.y = -left_angle
	_flipper_r_pivot.rotation.y = right_angle
	_clamp_l.visible = freeze_left > 0.0
	_clamp_r.visible = freeze_left > 0.0
	# Comandi invertiti: le palette diventano rosse e pulsano.
	for mat in _flipper_mats:
		mat.emission_enabled = invert_left > 0.0
		mat.emission = BORDEAUX
		mat.emission_energy_multiplier = (1.2 + sin(_time * 18.0) * 0.4) if invert_left > 0.0 else 0.0

	# Pallina.
	_ball_mesh.position = Vector3(ball_pos.x, BALL_RADIUS + 0.025, ball_pos.y)
	_ball_mesh.visible = true

	# Plunger: colpo all'indietro e ritorno.
	_plunger_t = maxf(0.0, _plunger_t - delta)
	var pull := sin((1.0 - _plunger_t / 0.24) * PI) * 0.055 if _plunger_t > 0.0 else 0.0
	_plunger_node.position.z = PLUNGER_POS.y + 0.10 + pull

	# Flash dei bumper e degli slingshot.
	for i in range(_bumper_flash.size()):
		_bumper_flash[i] = maxf(0.0, _bumper_flash[i] - delta * 3.2)
		var f := _bumper_flash[i]
		if i < _bumper_caps.size():
			_bumper_caps[i].scale = Vector3.ONE * (1.0 + f * 0.18)
		if i < _bumper_mats.size():
			_bumper_mats[i].emission_energy_multiplier = 0.7 + f * 3.2
	_sling_flash = maxf(0.0, _sling_flash - delta * 3.5)
	for mat in _sling_mats:
		mat.emission_energy_multiplier = 0.35 + _sling_flash * 2.8

	# Bersagli: cadono visibilmente.
	for i in range(_target_nodes.size()):
		var target_rot := -1.18 if _target_down[i] else 0.0
		_target_nodes[i].rotation.x = lerpf(_target_nodes[i].rotation.x, target_rot, minf(1.0, 12.0 * delta))
		if i < _target_mats.size():
			_target_mats[i].emission_energy_multiplier = 0.25 if _target_down[i] else 0.55

	# Tappo.
	_cap_node.visible = cap_active
	if cap_active:
		_cap_node.position = Vector3(cap_pos.x, 0.045, cap_pos.y)

	# Tremolio del tavolo quando Biscottino lo scuote.
	if shake_left > 0.0:
		rotation.z = sin(_time * 42.0) * 0.020 * shake_strength
		rotation.x = sin(_time * 33.0) * 0.008 * shake_strength
	else:
		rotation.z = lerpf(rotation.z, 0.0, minf(1.0, 8.0 * delta))
		rotation.x = lerpf(rotation.x, 0.0, minf(1.0, 8.0 * delta))
	tilt = rotation.z

	# Display del flipper.
	set_display(ball_number)


func _closest_on_segment(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab := b - a
	var denom := ab.length_squared()
	if denom <= 0.000001:
		return a
	var t := clampf((p - a).dot(ab) / denom, 0.0, 1.0)
	return a + ab * t


func _box_mesh(size: Vector3, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = pos
	node.material_override = _matte(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(node)
	return node


func _cylinder_mesh(radius: float, height: float, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius
	mesh.height = height
	mesh.radial_segments = 18
	node.mesh = mesh
	node.position = pos
	node.material_override = _matte(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(node)
	return node


func _sphere_mesh(radius: float, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 10
	node.mesh = mesh
	node.position = pos
	node.material_override = _matte(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(node)
	return node


func _matte(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.82
	return mat


func _metal(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.65
	mat.roughness = roughness
	return mat


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.55
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat
