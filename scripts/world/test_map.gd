extends Node3D

# Mappa di test (solo via debug dal telefono): terreno piano con postazioni
# per provare i sistemi reali — mercante di ferro, distruttibili, flipper,
# NPC seduti, Aldo, veicolo, nemici. Costruita in _ready: ricaricando la
# scena tutto torna allo stato iniziale. I salvataggi sono protetti a monte
# (guardie in StoryManager/PlayerStats su questa scena).

const PLAYER_SCENE := preload("res://scenes/characters/player.tscn")
const ENEMY_SCENE := preload("res://scenes/characters/enemy.tscn")
const PLAYER_SCALE := 2.25   # stessa scala del Sanatorio: mondo in metri veri
const SPAWN := Vector3(0.0, 0.1, 14.0)
const WORLD_SIZE := 44.0

var _enemies: Node3D


func _ready() -> void:
	add_to_group("game_world")
	_enemies = Node3D.new()
	_enemies.name = "Enemies"
	add_child(_enemies)
	add_child((load("res://scenes/menus/pause_menu.tscn") as PackedScene).instantiate())
	_build_ground()
	_build_lights()
	add_child(preload("res://scripts/debug/debug_overlay.gd").new())
	var player := PLAYER_SCENE.instantiate() as Node3D
	player.scale = Vector3.ONE * PLAYER_SCALE
	add_child(player)
	player.global_position = SPAWN
	player.rotation_degrees = Vector3(0.0, 0.0, 0.0)
	_place_postazioni()


func _build_ground() -> void:
	var body := StaticBody3D.new()
	body.name = "TestGround"
	add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WORLD_SIZE, 0.5, WORLD_SIZE)
	shape.shape = box
	shape.position = Vector3(0.0, -0.25, 0.0)
	body.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(WORLD_SIZE, 0.5, WORLD_SIZE)
	floor_mesh.mesh = fm
	floor_mesh.position = Vector3(0.0, -0.25, 0.0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.16, 0.17, 0.18)
	fmat.roughness = 1.0
	floor_mesh.material_override = fmat
	body.add_child(floor_mesh)
	# Muri perimetrali (collisione + bordo visibile scuro).
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.10, 0.11, 0.12)
	wall_mat.roughness = 1.0
	var half := WORLD_SIZE * 0.5
	for spec in [
		[Vector3(0.0, 1.5, -half), Vector3(WORLD_SIZE + 1.0, 3.0, 0.6)],
		[Vector3(0.0, 1.5, half), Vector3(WORLD_SIZE + 1.0, 3.0, 0.6)],
		[Vector3(-half, 1.5, 0.0), Vector3(0.6, 3.0, WORLD_SIZE + 1.0)],
		[Vector3(half, 1.5, 0.0), Vector3(0.6, 3.0, WORLD_SIZE + 1.0)],
	]:
		var wshape := CollisionShape3D.new()
		var wbox := BoxShape3D.new()
		wbox.size = spec[1]
		wshape.shape = wbox
		wshape.position = spec[0]
		body.add_child(wshape)
		var wmesh := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = spec[1]
		wmesh.mesh = wm
		wmesh.position = spec[0]
		wmesh.material_override = wall_mat
		body.add_child(wmesh)


func _build_lights() -> void:
	var env_node := WorldEnvironment.new()
	env_node.environment = Environment.new()
	add_child(env_node)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	var noir := NoirRender.new()
	noir.world_environment = env_node
	noir.sun = sun
	noir.time = NoirRender.DAY_LENGTH + NoirRender.NIGHT_LENGTH * 0.45
	add_child(noir)


func _place_postazioni() -> void:
	# --- Aldo (battaglia a soglie) a nord-ovest del centro.
	var aldo := StoryNpc.new()
	aldo.kind = &"aldo"
	aldo.rotation.y = atan2(-3.0 - SPAWN.x, -2.0 - SPAWN.z)
	add_child(aldo)
	aldo.global_position = Vector3(-3.0, 0.0, -2.0)
	_sign("ALDO — BATTAGLIA A SOGLIE", Vector3(-3.0, 2.9, -2.0))

	# --- Mercante di ferro vecchio (nord-ovest).
	var merchant := ScrapMerchant.new()
	merchant.position = Vector3(-8.0, 0.0, -6.0)
	add_child(merchant)
	_pad(Color(0.45, 0.32, 0.10), Vector3(-8.0, 0.02, -6.0))
	_sign("MERCANTE — FERRO VECCHIO", Vector3(-8.0, 3.7, -6.0))

	# --- Oggetti distruttibili (ovest): rompendoli si raccoglie ferro.
	var prop_specs := [
		[Vector3(-11.0, 0.0, 6.0), 30, 2, Color(0.45, 0.32, 0.18)],
		[Vector3(-9.5, 0.0, 5.0), 20, 1, Color(0.30, 0.38, 0.22)],
		[Vector3(-8.0, 0.0, 6.5), 40, 3, Color(0.20, 0.30, 0.42)],
		[Vector3(-10.0, 0.0, 2.0), 25, 2, Color(0.42, 0.20, 0.20)],
		[Vector3(-7.0, 0.0, 3.0), 15, 1, Color(0.35, 0.35, 0.35)],
	]
	for spec in prop_specs:
		var prop := BreakableProp.new()
		prop.max_health = int(spec[1])
		prop.scrap_amount = int(spec[2])
		prop.prop_color = spec[3]
		prop.position = spec[0]
		add_child(prop)
	_pad(Color(0.38, 0.16, 0.12), Vector3(-9.0, 0.02, 4.5))
	_sign("DISTRUTTIBILI — FERRO", Vector3(-9.0, 2.6, 4.5))

	# --- NPC seduti (est): profili esistenti, conversazioni e reazioni.
	var npc_specs := [
		["curioso", Vector3(6.0, 0.0, 3.0)],
		["guardia", Vector3(8.5, 0.0, 0.0)],
		["eccentrico", Vector3(6.0, 0.0, -3.5)],
	]
	for spec in npc_specs:
		var npc := Npc.new()
		npc.profile = load("res://resources/npc_profiles/%s.tres" % str(spec[0])) as NpcProfile
		var pos: Vector3 = spec[1]
		npc.rotation.y = atan2(pos.x - SPAWN.x, pos.z - SPAWN.z)
		add_child(npc)
		npc.global_position = pos
	_pad(Color(0.14, 0.28, 0.24), Vector3(7.0, 0.02, 0.0))
	_sign("NPC — PARLA CON F", Vector3(7.0, 2.6, 0.0))

	# --- Flipper (sud-est).
	var pinball := PinballStation.new()
	pinball.position = Vector3(8.0, 0.0, 10.0)
	pinball.rotation.y = atan2(8.0 - SPAWN.x, 10.0 - SPAWN.z)
	add_child(pinball)
	_pad(Color(0.30, 0.16, 0.38), Vector3(8.0, 0.02, 10.0))
	_sign("FLIPPER — F PER GIOCARE", Vector3(8.0, 2.8, 10.0))

	# --- Veicolo guidabile (nord-est).
	var vehicle := (preload("res://scripts/world/drivable_vehicle.gd") as GDScript).new() as Node3D
	vehicle.set("display_name", "SUV TEST")
	vehicle.set("model_path", "res://assets/packs/suv/suv.glb")
	vehicle.set("target_length", 4.2)
	vehicle.set("model_yaw", PI)
	vehicle.set("spawn_position", Vector3(10.0, 0.0, -10.0))
	vehicle.set("spawn_yaw", 0.4)
	add_child(vehicle)
	_pad(Color(0.16, 0.20, 0.32), Vector3(10.0, 0.02, -10.0))
	_sign("VEICOLO — ENTRA CON F", Vector3(10.0, 3.3, -10.0))

	# --- Nemici di prova (nord), stessa scala del Sanatorio.
	_spawn_enemy_at(Vector3(0.0, 0.3, -14.0))
	_spawn_enemy_at(Vector3(3.0, 0.3, -16.0))
	_sign("NEMICI DI PROVA", Vector3(1.5, 2.8, -15.0))

	# --- Spawn e portale di uscita (sud).
	_sign("SPAWN", Vector3(0.0, 2.6, 14.0))
	var portal := TestMapPortal.new()
	portal.position = Vector3(0.0, 0.0, 17.0)
	add_child(portal)
	# --- Portale verso lo stadio (stessa classe, destinazione configurabile).
	var stadium_portal := TestMapPortal.new()
	stadium_portal.target_scene = GamePaths.SCENE_STADIUM
	stadium_portal.label_text = "STADIO SAN CATALDO"
	stadium_portal.portal_color = NoirTokens.SIGNAL_AMBER
	stadium_portal.position = Vector3(-6.0, 0.0, 17.0)
	add_child(stadium_portal)
	_sign("STADIO", Vector3(-6.0, 2.6, 17.0))


func _spawn_enemy_at(pos: Vector3) -> void:
	var enemy := ENEMY_SCENE.instantiate() as Node3D
	enemy.scale = Vector3.ONE * 1.7
	_enemies.add_child(enemy)
	enemy.global_position = pos
	if enemy.has_method("setup"):
		enemy.call("setup", &"grunt", 1)


func _sign(text: String, pos: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = NoirTokens.font(&"head")
	label.font_size = 72
	label.pixel_size = 0.006
	label.modulate = NoirTokens.OCRA
	label.outline_size = 12
	label.outline_modulate = Color.BLACK
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = pos
	add_child(label)


func _pad(color: Color, pos: Vector3) -> void:
	var pad := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(5.0, 0.04, 5.0)
	pad.mesh = bm
	pad.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	pad.material_override = mat
	add_child(pad)
