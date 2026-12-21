extends Node3D

# STADIO COMUNALE SAN CATALDO - mappa dimostrativa della Curva.
# Costruita a codice come la mappa test: aree piatte A-E (piazzale, portone e
# corridoio, Curva, vista campo, baracchino), portale d'uscita, NPC completi
# limitati, folla scenica a MultiMesh, loop audio per gruppi sulle zone
# acustiche. L'ammissione e la reputazione vivono in StoryManager.story_flags
# (curva_admitted, curva_reputation): nessuna progressione parallela.

const PLAYER_SCENE := preload("res://scenes/characters/player.tscn")
const CURVA_NPC := preload("res://scripts/stadium/curva_npc.gd")
const BASTEMIE_GAME := preload("res://scripts/stadium/bastimie_minigame.gd")
const TAMBURO_GAME := preload("res://scripts/stadium/tamburo_minigame.gd")
const CORI_GAME := preload("res://scripts/stadium/cori_minigame.gd")
const PROFILE_DIR := "res://resources/npc_profiles/"
const PORTAL_SCRIPT := preload("res://scripts/interaction/test_map_portal.gd")
const PLAYER_SCALE := 2.25   # stessa scala del Sanatorio: mondo in metri veri
const SPAWN := Vector3(0.0, 0.1, 24.0)
const FLAG_ADMITTED := "curva_admitted"
const FLAG_REPUTATION := "curva_reputation"
const CHEER_SFX := "res://assets/audio/voci/party/evviva.wav"

var player: Node3D
var _collision: StaticBody3D
var _gate_body: StaticBody3D
var _gate_shape: CollisionShape3D
var _gate_mesh: Node3D
var _gate_open := false
var _trial_running := false
var _active_minigame: StadiumMinigame = null
var _chants: Array[AudioStreamPlayer3D] = []
var _chant_timer := 10.0
var _rng := RandomNumberGenerator.new()

var _m_concrete: StandardMaterial3D
var _m_dark: StandardMaterial3D
var _m_metal: StandardMaterial3D
var _m_grass: StandardMaterial3D
var _m_amber: StandardMaterial3D
var _m_teal: StandardMaterial3D
var _m_oxide: StandardMaterial3D
var _m_bone: StandardMaterial3D
var _m_wood: StandardMaterial3D


func _ready() -> void:
	add_to_group("game_world")
	add_to_group("stadium")
	_rng.randomize()
	_build_materials()
	_collision = StaticBody3D.new()
	_collision.name = "StadiumCollision"
	add_child(_collision)
	_build_ground()
	_build_plaza()
	_build_gate_corridor()
	_build_curva()
	_build_pitch()
	_build_baracchino()
	_build_lights()
	add_child((load("res://scenes/menus/pause_menu.tscn") as PackedScene).instantiate())
	add_child(preload("res://scripts/debug/debug_overlay.gd").new())
	_spawn_player()
	_build_npcs()
	_build_audio()
	_build_acoustic_zones()
	_build_exit_portal()
	_gate_set(is_admitted(), false)


# --- Stato persistente (solo StoryManager) -----------------------------------
func is_admitted() -> bool:
	return bool(StoryManager.story_flags.get(FLAG_ADMITTED, false))


func get_reputation() -> int:
	return clampi(int(StoryManager.story_flags.get(FLAG_REPUTATION, 0)), 0, 3)


func add_reputation(amount: int) -> int:
	return _set_reputation(get_reputation() + amount)


func _set_reputation(value: int) -> int:
	var clamped := clampi(value, 0, 3)
	StoryManager.story_flags[FLAG_REPUTATION] = clamped
	StoryManager.save_progress()
	return clamped


func gate_is_open() -> bool:
	return _gate_open


# --- Minigiochi ---------------------------------------------------------------
func _make_minigame(kind: StringName) -> StadiumMinigame:
	match kind:
		&"bastimie":
			return BASTEMIE_GAME.new() as StadiumMinigame
		&"tamburo":
			return TAMBURO_GAME.new() as StadiumMinigame
		&"cori":
			return CORI_GAME.new() as StadiumMinigame
	return null


# Apre il minigioco come overlay, ferma il giocatore e restituisce {win, score}.
func play_minigame(kind: StringName) -> Dictionary:
	if _active_minigame != null and is_instance_valid(_active_minigame):
		return {"win": false, "score": 0, "busy": true}
	var game := _make_minigame(kind)
	if game == null:
		return {"win": false, "score": 0}
	_active_minigame = game
	add_child(game)
	var p := get_tree().get_first_node_in_group("player") as Node
	if p != null:
		p.process_mode = Node.PROCESS_MODE_DISABLED
	var result: Array = await game.finished
	if p != null and is_instance_valid(p):
		p.process_mode = Node.PROCESS_MODE_INHERIT
	_active_minigame = null
	var win := bool(result[0]) if result.size() > 0 else false
	var score := int(result[1]) if result.size() > 1 else 0
	if win:
		add_reputation(1)
		_crowd_cheer()
	else:
		_crowd_groan()
	return {"win": win, "score": score}


# Prova d'ammissione: due prove, ne basta una vinta ("best of 2").
func run_admission_trial() -> Dictionary:
	if _trial_running:
		return {"admitted": is_admitted(), "wins": 0, "score": 0, "busy": true}
	_trial_running = true
	var wins := 0
	var total := 0
	for kind in [&"bastimie", &"cori"]:
		var res := await play_minigame(kind)
		if bool(res.get("win", false)):
			wins += 1
		total += int(res.get("score", 0))
	var admitted := wins >= 1
	if admitted:
		StoryManager.set_story_flag(FLAG_ADMITTED, true)
		if get_reputation() < 1:
			_set_reputation(1)
		_gate_set(true, true)
		_crowd_cheer()
	_trial_running = false
	return {"admitted": admitted, "wins": wins, "score": total}


func _crowd_cheer() -> void:
	AudioDirector.play(CHEER_SFX, -6.0)


func _crowd_groan() -> void:
	var path := GamePaths.random_bastemia()
	if not path.is_empty():
		AudioDirector.play(path, -9.0, 1.12)


# --- Materiali e geometria ----------------------------------------------------
func _build_materials() -> void:
	_m_concrete = _mat(Color(0.17, 0.18, 0.17))
	_m_dark = _mat(Color(0.09, 0.10, 0.10))
	_m_metal = _mat(Color(0.30, 0.32, 0.31), 0.5, 0.6)
	_m_grass = _mat(Color(0.10, 0.17, 0.09), 1.0)
	_m_amber = _mat(NoirTokens.SIGNAL_AMBER)
	_m_teal = _mat(NoirTokens.FADED_TEAL)
	_m_oxide = _mat(NoirTokens.OXIDE_RED)
	_m_bone = _mat(NoirTokens.PRIMARY_TEXT)
	_m_wood = _mat(Color(0.28, 0.20, 0.13))


func _mat(color: Color, roughness: float = 0.95, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _glow_mat(color: Color) -> StandardMaterial3D:
	var m := _mat(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.6
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, collide: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	if collide:
		_collider(size, pos)
	return mi


func _box_rot(parent: Node3D, size: Vector3, pos: Vector3, rot: Vector3, mat: Material, collide: bool = false) -> MeshInstance3D:
	var mi := _box(parent, size, pos, mat, false)
	mi.rotation = rot
	if collide:
		var cs := _collider(size, pos)
		cs.rotation = rot
	return mi


func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _collider(size: Vector3, pos: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	_collision.add_child(cs)
	return cs


func _wall(size: Vector3, pos: Vector3, mat: Material) -> void:
	_box(self, size, pos, mat, true)


func _sign(text: String, pos: Vector3, size: int = 72, pixel: float = 0.006, color: Color = Color.TRANSPARENT) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = NoirTokens.font(&"head")
	label.font_size = size
	label.pixel_size = pixel
	label.modulate = NoirTokens.OCRA if color == Color.TRANSPARENT else color
	label.outline_size = 12
	label.outline_modulate = Color.BLACK
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = pos
	add_child(label)
	return label


func _banner(text: String, pos: Vector3, size: Vector2, color: Color) -> void:
	var cloth := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, size.y, 0.06)
	cloth.mesh = bm
	cloth.position = pos
	cloth.material_override = _mat(color)
	add_child(cloth)
	var label := Label3D.new()
	label.text = text
	label.font = NoirTokens.font(&"head")
	label.font_size = 56
	label.pixel_size = 0.005
	label.modulate = NoirTokens.PRIMARY_TEXT
	label.outline_size = 8
	label.outline_modulate = Color.BLACK
	label.position = pos + Vector3(0.0, 0.0, 0.06)
	add_child(label)


# --- A. Piazzale esterno -------------------------------------------------------
func _build_ground() -> void:
	var asphalt := _mat(Color(0.11, 0.11, 0.12))
	_box(self, Vector3(50.0, 0.5, 70.0), Vector3(0.0, -0.25, -5.0), asphalt, true)
	_box(self, Vector3(44.0, 0.04, 22.0), Vector3(0.0, 0.02, 13.0), _m_concrete)
	_box(self, Vector3(44.0, 0.04, 16.0), Vector3(0.0, 0.02, -6.0), _m_concrete)
	# Perimetro: muri esterni (nessuna caduta fuori mappa).
	_wall(Vector3(50.0, 4.0, 0.6), Vector3(0.0, 2.0, 30.0), _m_dark)
	_wall(Vector3(50.0, 4.0, 0.6), Vector3(0.0, 2.0, -40.0), _m_dark)
	_wall(Vector3(0.6, 4.0, 70.0), Vector3(-25.0, 2.0, -5.0), _m_dark)
	_wall(Vector3(0.6, 4.0, 70.0), Vector3(25.0, 2.0, -5.0), _m_dark)


func _build_plaza() -> void:
	# Facciata dello stadio: due ali con l'arco centrale verso il corridoio.
	_wall(Vector3(21.0, 7.0, 0.8), Vector3(-14.5, 3.5, 8.0), _m_concrete)
	_wall(Vector3(21.0, 7.0, 0.8), Vector3(14.5, 3.5, 8.0), _m_concrete)
	_wall(Vector3(8.0, 3.0, 0.8), Vector3(0.0, 5.5, 8.0), _m_concrete)
	# Architrave a strisce: ambra e verde acqua.
	_box(self, Vector3(22.0, 0.35, 0.9), Vector3(-14.5, 6.4, 7.95), _m_amber)
	_box(self, Vector3(22.0, 0.35, 0.9), Vector3(14.5, 6.4, 7.95), _m_teal)
	_sign("STADIO COMUNALE SAN CATALDO", Vector3(0.0, 8.3, 8.2), 96, 0.008)
	_sign("CURVA NORD - SETTORE POPOLARE", Vector3(0.0, 4.6, 8.2), 56, 0.006, NoirTokens.FADED_TEAL)
	# Banco del Capo Curva e cassa.
	_box(self, Vector3(3.4, 1.05, 0.9), Vector3(-7.0, 0.52, 12.2), _m_wood, true)
	_box(self, Vector3(3.6, 0.12, 1.1), Vector3(-7.0, 1.1, 12.2), _m_amber)
	_sign("AMMISSIONE CURVA", Vector3(-7.0, 2.3, 12.2), 52, 0.005, NoirTokens.SIGNAL_AMBER)
	# Panche e casse per i tifosi.
	for spec in [[Vector3(-15.0, 0.0, 18.0), 0.3], [Vector3(13.0, 0.0, 16.0), -0.5]]:
		var pos: Vector3 = spec[0]
		_box(self, Vector3(4.0, 0.12, 0.7), pos + Vector3(0.0, 0.55, 0.0), _m_wood, true)
		_box(self, Vector3(0.3, 0.55, 0.6), pos + Vector3(-1.6, 0.27, 0.0), _m_metal)
		_box(self, Vector3(0.3, 0.55, 0.6), pos + Vector3(1.6, 0.27, 0.0), _m_metal)
	for i in 4:
		_box(self, Vector3(0.8, 0.8, 0.8), Vector3(-17.5 + i * 1.0, 0.4, 12.5 + i * 0.3), _m_wood, true)
	# Bandiere ai lati del piazzale.
	for x in [-20.0, 20.0]:
		_cyl(self, 0.06, 5.5, Vector3(x, 2.75, 14.0), _m_metal)
		var cloth := _box(self, Vector3(1.6, 1.0, 0.05), Vector3(x + 0.85, 4.6, 14.0), _m_amber if x < 0.0 else _m_teal)
		cloth.rotation.y = 0.2
	_banner("CURVA SAN CATALDO", Vector3(-14.0, 3.0, 8.45), Vector2(7.0, 1.0), NoirTokens.OXIDE_RED)
	_banner("QUI SI URLA", Vector3(14.0, 3.0, 8.45), Vector2(6.0, 1.0), NoirTokens.FADED_TEAL)


# --- B. Portone e corridoio ----------------------------------------------------
func _build_gate_corridor() -> void:
	# Corridoio tra piazzale e Curva.
	_wall(Vector3(0.8, 4.5, 6.0), Vector3(-4.4, 2.25, 5.0), _m_concrete)
	_wall(Vector3(0.8, 4.5, 6.0), Vector3(4.4, 2.25, 5.0), _m_concrete)
	# Manifesti sulle pareti.
	for z in [4.0, 6.2]:
		_box(self, Vector3(0.04, 1.4, 1.0), Vector3(-3.95, 2.2, z), _m_amber if z < 5.0 else _m_teal)
		_box(self, Vector3(0.04, 1.4, 1.0), Vector3(3.95, 2.2, z), _m_teal if z < 5.0 else _m_amber)
	# Arco d'ingresso alla Curva (z=2).
	_wall(Vector3(1.0, 4.2, 1.0), Vector3(-5.0, 2.1, 2.0), _m_concrete)
	_wall(Vector3(1.0, 4.2, 1.0), Vector3(5.0, 2.1, 2.0), _m_concrete)
	_box(self, Vector3(11.0, 1.2, 1.0), Vector3(0.0, 4.8, 2.0), _m_concrete)
	_sign("CURVA", Vector3(0.0, 5.9, 2.2), 88, 0.007, NoirTokens.SIGNAL_AMBER)
	# Cancello d'ammissione (si apre da solo per chi e' gia' ammesso).
	_gate_body = StaticBody3D.new()
	_gate_body.name = "AdmissionGate"
	add_child(_gate_body)
	_gate_shape = CollisionShape3D.new()
	var gate_box := BoxShape3D.new()
	gate_box.size = Vector3(8.0, 3.4, 0.3)
	_gate_shape.shape = gate_box
	_gate_shape.position = Vector3(0.0, 1.7, 7.2)
	_gate_body.add_child(_gate_shape)
	_gate_mesh = Node3D.new()
	_gate_mesh.position = Vector3(0.0, 0.0, 7.2)
	add_child(_gate_mesh)
	for i in range(-4, 5):
		_box(_gate_mesh, Vector3(0.07, 3.3, 0.07), Vector3(float(i), 1.65, 0.0), _m_metal)
	for y in [0.4, 1.7, 3.1]:
		_box(_gate_mesh, Vector3(8.0, 0.08, 0.08), Vector3(0.0, y, 0.0), _m_metal)
	_sign("INGRESSO CURVA", Vector3(0.0, 3.9, 7.2), 44, 0.005, NoirTokens.FADED_TEAL)


func _gate_set(open: bool, animate: bool) -> void:
	_gate_open = open
	if _gate_shape != null:
		_gate_shape.set_deferred("disabled", open)
	if _gate_mesh == null:
		return
	var target_y := 3.6 if open else 0.0
	if animate and is_inside_tree():
		var tw := create_tween()
		tw.tween_property(_gate_mesh, "position:y", target_y, 1.2).set_trans(Tween.TRANS_SINE)
	else:
		_gate_mesh.position.y = target_y


# --- C. Curva ------------------------------------------------------------------
func _build_curva() -> void:
	# Muri laterali della Curva.
	_wall(Vector3(0.8, 7.0, 17.0), Vector3(-22.0, 3.5, -6.0), _m_concrete)
	_wall(Vector3(0.8, 7.0, 17.0), Vector3(22.0, 3.5, -6.0), _m_concrete)
	# Gradinate: tre file di blocchi pieni con corsia centrale.
	for i in 3:
		var z := -9.5 - i * 1.8
		var top := 0.55 * float(i + 1)
		for span in [[-20.0, -4.0], [4.0, 20.0]]:
			var width: float = float(span[1]) - float(span[0])
			var cx: float = (float(span[0]) + float(span[1])) * 0.5
			_box(self, Vector3(width, top, 1.8), Vector3(cx, top * 0.5, z), _m_concrete, true)
			_box(self, Vector3(width, 0.06, 1.7), Vector3(cx, top + 0.03, z), _m_oxide)
	# Corsia centrale: scalini verso la balconata.
	for i in 3:
		var top := 0.55 * float(i + 1)
		_box(self, Vector3(8.0, top, 1.8), Vector3(0.0, top * 0.5, -9.5 - i * 1.8), _m_concrete, true)
	# Balconata/piattaforma e ringhiera.
	_box(self, Vector3(8.0, 1.65, 1.8), Vector3(0.0, 0.825, -14.2), _m_concrete, true)
	_box(self, Vector3(8.0, 0.1, 1.8), Vector3(0.0, 1.7, -14.2), _m_teal)
	_box(self, Vector3(8.0, 1.1, 0.14), Vector3(0.0, 2.25, -15.0), _m_metal, true)
	_sign("VISTA CAMPO", Vector3(0.0, 2.8, -15.0), 48, 0.005, NoirTokens.FADED_TEAL)
	# Muro di fondo ai lati della balconata.
	_wall(Vector3(18.0, 6.0, 0.8), Vector3(-13.0, 3.0, -14.8), _m_concrete)
	_wall(Vector3(18.0, 6.0, 0.8), Vector3(13.0, 3.0, -14.8), _m_concrete)
	# Striscioni sui muri.
	_banner("NORD E' NOSTRA", Vector3(-11.0, 4.2, -14.35), Vector2(7.0, 1.1), NoirTokens.OXIDE_RED)
	_banner("QUI SI BESTEMMIA IN CORO", Vector3(11.0, 4.2, -14.35), Vector2(9.0, 1.1), NoirTokens.SIGNAL_AMBER)
	# Podio del Bastemmiatore al centro.
	_box(self, Vector3(4.0, 0.25, 4.0), Vector3(0.0, 0.13, -3.0), _m_wood)
	_box(self, Vector3(4.2, 0.05, 4.2), Vector3(0.0, 0.28, -3.0), _m_amber)
	_sign("RING DELLE BASTIMIE", Vector3(0.0, 2.0, -5.2), 44, 0.005, NoirTokens.SIGNAL_AMBER)
	# Tamburo gigante e impianto ritmico.
	_cyl(self, 0.9, 1.1, Vector3(-10.0, 0.55, -6.5), _m_oxide)
	_cyl(self, 0.92, 0.06, Vector3(-10.0, 1.13, -6.5), _m_bone)
	_cyl(self, 0.5, 0.02, Vector3(-10.0, 1.17, -6.5), _m_oxide)
	_sign("TAMBURO", Vector3(-10.0, 1.8, -6.5), 44, 0.005, NoirTokens.OXIDE_RED)
	# Megafono del Tifoso Esaltato.
	_cyl(self, 0.18, 0.6, Vector3(8.0, 1.4, -4.6), _m_amber, Vector3(PI * 0.5, 0.0, 0.0))
	_box(self, Vector3(0.5, 0.5, 0.12), Vector3(8.0, 1.4, -4.95), _m_metal)
	# Panche e tavoli sparsi.
	_box(self, Vector3(3.2, 0.14, 0.7), Vector3(11.0, 0.55, 2.4), _m_wood, true)
	_box(self, Vector3(0.25, 0.55, 0.6), Vector3(9.7, 0.27, 2.4), _m_metal)
	_box(self, Vector3(0.25, 0.55, 0.6), Vector3(12.3, 0.27, 2.4), _m_metal)
	_box(self, Vector3(2.0, 0.8, 1.0), Vector3(-16.0, 0.4, 0.0), _m_wood, true)
	# Folla scenica sulle gradinate.
	var seats: Array[Vector3] = []
	var palette := [NoirTokens.SIGNAL_AMBER, NoirTokens.FADED_TEAL, NoirTokens.OXIDE_RED,
		NoirTokens.PRIMARY_TEXT, NoirTokens.MUTANT_OLIVE, NoirTokens.MUTED_ORCHID]
	for i in 3:
		var top := 0.55 * float(i + 1)
		var z := -9.2 - i * 1.8
		for x in range(-19, 20, 2):
			if absi(x) < 5:
				continue
			seats.append(Vector3(float(x) + _rng.randf_range(-0.4, 0.4), top + 0.25, z + _rng.randf_range(-0.4, 0.4)))
	_scenic_crowd(seats, palette, 0.42)


# --- D. Vista sul campo ---------------------------------------------------------
func _build_pitch() -> void:
	_box(self, Vector3(34.0, 0.04, 20.0), Vector3(0.0, 0.03, -27.0), _m_grass)
	var line := _mat(Color(0.82, 0.84, 0.78), 0.8)
	for spec in [
		[Vector3(32.0, 0.03, 0.14), Vector3(0.0, 0.07, -17.5)],
		[Vector3(32.0, 0.03, 0.14), Vector3(0.0, 0.07, -36.5)],
		[Vector3(0.14, 0.03, 19.0), Vector3(-16.0, 0.07, -27.0)],
		[Vector3(0.14, 0.03, 19.0), Vector3(16.0, 0.07, -27.0)],
		[Vector3(32.0, 0.03, 0.14), Vector3(0.0, 0.07, -27.0)],
		[Vector3(12.0, 0.03, 0.14), Vector3(0.0, 0.07, -22.0)],
		[Vector3(0.14, 0.03, 10.0), Vector3(-6.0, 0.07, -27.0)],
		[Vector3(0.14, 0.03, 10.0), Vector3(6.0, 0.07, -27.0)],
	]:
		_box(self, spec[0], spec[1], line)
	var circle := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 3.9
	torus.outer_radius = 4.05
	circle.mesh = torus
	circle.position = Vector3(0.0, 0.07, -27.0)
	circle.material_override = line
	add_child(circle)
	# Porta a nord.
	for x in [-3.6, 3.6]:
		_cyl(self, 0.08, 2.4, Vector3(x, 1.2, -36.4), _m_bone)
	_cyl(self, 0.08, 7.2, Vector3(0.0, 2.4, -36.4), _m_bone, Vector3(0.0, 0.0, PI * 0.5))
	# Tribuna lontana dietro la porta.
	_box(self, Vector3(44.0, 4.0, 1.2), Vector3(0.0, 2.0, -38.5), _m_dark, true)
	for i in 2:
		_box(self, Vector3(44.0, 0.6 + i * 0.6, 1.0), Vector3(0.0, 4.0 + i * 0.6, -37.6), _m_concrete, true)
	var far_seats: Array[Vector3] = []
	for i in 26:
		far_seats.append(Vector3(_rng.randf_range(-20.0, 20.0), 4.55 + float(i % 2) * 0.6, -37.4))
	_scenic_crowd(far_seats, [NoirTokens.FADED_TEAL, NoirTokens.OXIDE_RED, NoirTokens.PRIMARY_TEXT], 0.38)
	# Torri faro.
	for corner in [Vector3(-21.0, 0.0, -18.0), Vector3(21.0, 0.0, -18.0),
			Vector3(-21.0, 0.0, -36.0), Vector3(21.0, 0.0, -36.0)]:
		_cyl(self, 0.12, 10.0, corner + Vector3(0.0, 5.0, 0.0), _m_metal)
		_box(self, Vector3(2.2, 0.9, 0.4), corner + Vector3(0.0, 10.2, 0.0), _m_bone)
		var spot := SpotLight3D.new()
		spot.position = corner + Vector3(0.0, 10.4, 0.0)
		spot.light_energy = 6.0
		spot.light_color = Color(1.0, 0.92, 0.75)
		spot.spot_range = 46.0
		spot.spot_angle = 42.0
		spot.shadow_enabled = false
		spot.look_at_from_position(corner + Vector3(0.0, 10.4, 0.0), Vector3(0.0, 0.0, -27.0), Vector3.UP)
		add_child(spot)


# --- E. Baracchino -------------------------------------------------------------
func _build_baracchino() -> void:
	var base := Vector3(16.0, 0.0, 1.0)
	# Tettoia su quattro pali.
	for dx in [-3.4, 3.4]:
		for dz in [-2.2, 2.2]:
			_cyl(self, 0.08, 3.0, base + Vector3(dx, 1.5, dz), _m_metal)
	_box(self, Vector3(8.0, 0.25, 5.4), base + Vector3(0.0, 3.1, 0.0), _m_oxide)
	_box(self, Vector3(8.0, 0.12, 5.4), base + Vector3(0.0, 2.95, 0.0), _m_bone)
	# Banco e casse.
	_box(self, Vector3(6.0, 1.1, 0.9), base + Vector3(0.0, 0.55, 2.0), _m_wood, true)
	_box(self, Vector3(6.2, 0.08, 1.05), base + Vector3(0.0, 1.14, 2.0), _m_amber)
	_box(self, Vector3(1.0, 0.9, 0.8), base + Vector3(-2.0, 0.45, -1.4), _m_wood, true)
	for i in 5:
		_cyl(self, 0.07, 0.28, base + Vector3(-2.5 + float(i) * 0.28, 1.3, 2.0), _m_teal if i % 2 == 0 else _m_amber)
	_sign("BARACCHINO", base + Vector3(0.0, 3.7, 0.0), 64, 0.006, NoirTokens.SIGNAL_AMBER)


# --- Luci e atmosfera -----------------------------------------------------------
func _build_lights() -> void:
	var env_node := WorldEnvironment.new()
	env_node.environment = Environment.new()
	add_child(env_node)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	var noir := NoirRender.new()
	noir.world_environment = env_node
	noir.sun = sun
	# Pomeriggio: lo stadio deve leggersi subito (la Curva poi scurisce).
	noir.time = NoirRender.DAY_LENGTH * 0.42
	add_child(noir)
	# Tinte-area: piazzale neutro, corridoio freddo, Curva calda.
	noir.register_area_tint(Vector3(-25.0, -1.0, 8.0), Vector3(25.0, 8.0, 30.0), Color(0.13, 0.12, 0.11), 0.25)
	noir.register_area_tint(Vector3(-5.0, -1.0, 2.0), Vector3(5.0, 8.0, 8.0), Color(0.10, 0.16, 0.14), 0.35)
	noir.register_area_tint(Vector3(-22.0, -1.0, -15.0), Vector3(22.0, 8.0, 2.0), Color(0.30, 0.22, 0.12), 0.28)


# --- Giocatore e folla -----------------------------------------------------------
func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as Node3D
	player.scale = Vector3.ONE * PLAYER_SCALE
	add_child(player)
	player.global_position = SPAWN
	player.rotation_degrees = Vector3.ZERO


func _build_npcs() -> void:
	# Folla "completa" ma limitata: 10 Npc veri (percezione e conversazioni).
	var crowd := [
		["curioso", Vector3(-14.0, 0.0, 20.0), 0.4],
		["guardia", Vector3(12.0, 0.0, 19.0), -0.6],
		["eccentrico", Vector3(-17.0, 0.0, 14.5), 0.9],
		["pauroso", Vector3(15.0, 0.0, 24.0), -0.2],
		["curioso", Vector3(-8.0, 0.55, -9.2), 0.0],
		["guardia", Vector3(-4.5, 0.55, -9.2), 0.0],
		["eccentrico", Vector3(6.0, 0.55, -9.2), 0.0],
		["pauroso", Vector3(9.0, 1.10, -11.0), 0.0],
		["aggressore", Vector3(-12.0, 1.10, -11.0), 0.0],
		["curioso", Vector3(12.0, 1.65, -12.8), 0.0],
	]
	for spec in crowd:
		var npc := Npc.new()
		npc.profile = load(PROFILE_DIR + str(spec[0]) + ".tres") as NpcProfile
		npc.position = spec[1]
		npc.rotation.y = float(spec[2])
		add_child(npc)
	# Interpreti della Curva: dialoghi veri con F (StoryNpc).
	var named := [
		[&"capo", Vector3(-7.0, 0.0, 10.0), PI],
		[&"bastemmiatore", Vector3(0.0, 0.0, -4.4), 0.0],
		[&"tamburista", Vector3(-10.0, 0.0, -4.6), 0.4],
		[&"esaltato", Vector3(8.0, 0.0, -5.2), -0.3],
		[&"abbonato", Vector3(10.0, 0.0, 3.6), PI],
		[&"venditore", Vector3(16.0, 0.0, -0.2), PI],
	]
	for spec in named:
		var npc := CURVA_NPC.new() as CurvaNpc
		npc.role = spec[0]
		npc.position = spec[1]
		npc.rotation.y = float(spec[2])
		add_child(npc)


func _scenic_crowd(positions: Array[Vector3], palette: Array, scale_k: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3(0.34, 0.55, 0.30) * scale_k / 0.42
	mm.mesh = bm
	mm.instance_count = positions.size()
	for i in positions.size():
		var p := positions[i]
		var basis := Basis(Vector3.UP, _rng.randf_range(-0.5, 0.5))
		mm.set_instance_transform(i, Transform3D(basis, p))
		mm.set_instance_color(i, palette[i % palette.size()])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mmi.material_override = mat
	add_child(mmi)


# --- Audio per gruppi -----------------------------------------------------------
func _build_audio() -> void:
	_group_loop(Vector3(-10.0, 2.2, 18.0), -22.0, 34.0)
	_group_loop(Vector3(0.0, 2.2, 5.0), -27.0, 20.0)
	_group_loop(Vector3(0.0, 3.0, -6.0), -16.0, 40.0)
	_group_loop(Vector3(10.0, 3.0, -13.0), -20.0, 36.0)


func _group_loop(pos: Vector3, db: float, max_dist: float) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = AmbienceSynth.make_loop(&"city")
	p.bus = GameSettings.BUS_AMBIENCE
	p.volume_db = db
	p.max_distance = max_dist
	p.position = pos
	add_child(p)
	p.play()
	_chants.append(p)


func _process(delta: float) -> void:
	if _active_minigame != null and is_instance_valid(_active_minigame):
		return
	_chant_timer -= delta
	if _chant_timer <= 0.0:
		_chant_timer = _rng.randf_range(9.0, 16.0)
		_chant()


# I cori passano dalla regia audio (una voce alla volta), mai un loop per NPC.
func _chant() -> void:
	var path := CHEER_SFX
	if _rng.randf() < 0.45:
		path = GamePaths.random_bastemia()
	if path.is_empty():
		return
	AudioDirector.play(path, -14.0, _rng.randf_range(0.9, 1.15))


# --- Zone acustiche -------------------------------------------------------------
func _build_acoustic_zones() -> void:
	_add_acoustic_zone("esterno", 0, Vector3(0.0, 0.0, 19.0), Vector3(48.0, 8.0, 22.0))
	_add_acoustic_zone("corridoio", 2, Vector3(0.0, 0.0, 5.0), Vector3(9.0, 8.0, 8.0))
	_add_acoustic_zone("stanza_grande", 1, Vector3(0.0, 0.0, -6.0), Vector3(44.0, 10.0, 18.0))


# center_bottom: centro dell'area a livello del pavimento (y ignorata).
func _add_acoustic_zone(profile: String, priority: int, center_bottom: Vector3, size: Vector3) -> void:
	var zone := AcousticZone.new()
	zone.ac_profile = profile
	zone.priority = priority   # proprieta' nativa Area3D
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	zone.add_child(shape)
	zone.position = center_bottom + Vector3(0.0, size.y * 0.5, 0.0)
	zone.collision_layer = 0
	zone.collision_mask = 1
	add_child(zone)


# --- Portale d'uscita -----------------------------------------------------------
func _build_exit_portal() -> void:
	var portal := PORTAL_SCRIPT.new() as Node3D
	portal.position = Vector3(8.0, 0.0, 27.0)
	add_child(portal)
