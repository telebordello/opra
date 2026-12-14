extends Node3D

## Sala giochi 3D della missione "Pinball Wizard".
##
## Il guscio della stanza viene assemblato con il kit modulare Kenney Mini
## Arcade (CC0): piastrelle, muri, colonne e cabinati. Il flipper e i tre
## personaggi sono costruiti/animati a codice (vedi pinball_table.gd e
## pinball_figure.gd). Tutte le luci sono create qui: i modelli Kenney non
## contengono luci proprie.
##
## Mappa della stanza (10 x 10 m, muri a 2,6 m):
##
##      z-5  +--------------------------------+
##           |  cab   cab   cab   cab   cab   |
##           |                                |
##      z-2  |   [Totò]      TAVOLO    [Bisc.] |
##           |                                |
##      z+2  |  cab   cab   cab   cab   cab   |
##           |             [Peppe]             |
##      z+5  +---------------[porta]-----------+
##          x-5                              x+5
##
## Corridoio perimetrale largo circa 1,2 m; corridoio centrale attorno al
## tavolo largo circa 1,1 m. Le posizioni dei personaggi passano sempre
## fuori dall'ingombro del tavolo (x +/- 0,75, z -0,95..+1,25).

const ARCADE_DIR := "res://assets/models/arcade/"
const FLOOR_MODEL := ARCADE_DIR + "floor.glb"
const WALL_MODEL := ARCADE_DIR + "wall.glb"
const WINDOW_MODEL := ARCADE_DIR + "wall-window.glb"
const DOOR_MODEL := ARCADE_DIR + "wall-door-rotate.glb"
const COLUMN_MODEL := ARCADE_DIR + "column.glb"
const ARCADE_MODEL := ARCADE_DIR + "arcade-machine.glb"
const CLAW_MODEL := ARCADE_DIR + "claw-machine.glb"
const DANCE_MODEL := ARCADE_DIR + "dance-machine.glb"
const GAMBLING_MODEL := ARCADE_DIR + "gambling-machine.glb"
const BASKET_MODEL := ARCADE_DIR + "basketball-game.glb"
const VENDING_MODEL := ARCADE_DIR + "vending-machine.glb"
const TICKET_MODEL := ARCADE_DIR + "ticket-machine.glb"
const PRIZES_MODEL := ARCADE_DIR + "prizes.glb"
const PRIZE_WHEEL_MODEL := ARCADE_DIR + "prize-wheel.glb"

const FIGURE_SCRIPT := preload("res://scripts/pinball/pinball_figure.gd")
const TABLE_SCRIPT := preload("res://scripts/pinball/pinball_table.gd")

const ROOM_HALF := 5.0
const WALL_HEIGHT := 2.6
const WALL_THICK := 0.72

const P_TOTO := Vector3(-2.05, 0.0, 0.65)
const P_BISCO_START := Vector3(-0.4, 0.0, -2.6)
const P_PEPPE_START := Vector3(3.7, 0.0, -1.8)
const P_BISCO_PLAY := Vector3(1.38, 0.0, 0.35)
const P_PEPPE_PLAY := Vector3(2.9, 0.0, 0.9)
const P_TABLE := Vector3(0.0, 1.0, 0.15)

const GOLD := Color("#D4B84A")
const BORDEAUX := Color("#B03A3A")
const BONE := Color("#F2EBD0")
const INK := Color("#10150F")
const GREEN := Color("#2E9E4F")

var figures: Dictionary = {}
var table
var spot: SpotLight3D
var camera: Camera3D

var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _sabotage_light: OmniLight3D
var _sabotage_energy := 0.0
var _dust: GPUParticles3D
var _labels: Array[Label3D] = []
var _screen_mats: Array[StandardMaterial3D] = []
var _play_camera_base := Vector3.ZERO
var _play_camera_look := Vector3.ZERO


func _ready() -> void:
	_rng.randomize()
	_build_environment()
	_build_room()
	_build_cabinets()
	_build_decor()
	_build_lights()
	_build_beam_and_dust()
	_build_figures()
	_build_table()
	_build_camera()


func _process(delta: float) -> void:
	_time += delta
	if _sabotage_energy > 0.0:
		_sabotage_energy = maxf(0.0, _sabotage_energy - delta * 3.2)
		_sabotage_light.light_energy = _sabotage_energy
	if camera != null and camera.current:
		# Respirazione minima: la stanza non e' mai completamente ferma.
		camera.position += Vector3(sin(_time * 0.31) * 0.0008, sin(_time * 0.47) * 0.0005, 0.0)


# --- Ambiente e guscio ------------------------------------------------------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.003, 0.004, 0.006)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.055, 0.065, 0.085)
	env.ambient_light_energy = 0.20
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.85
	env.glow_strength = 0.9
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.04, 0.05, 0.07)
	env.fog_light_energy = 0.35
	env.fog_density = 0.012
	env.fog_height = 0.0
	env.fog_height_density = 0.0
	var world := WorldEnvironment.new()
	world.name = "PinballRoomEnvironment"
	world.environment = env
	add_child(world)


func _build_room() -> void:
	var floor_mat := _matte(Color(0.035, 0.038, 0.036), 0.55)
	floor_mat.metallic = 0.15
	var wall_mat := _matte(Color(0.055, 0.060, 0.052), 0.92)
	var ceiling_mat := _matte(Color(0.020, 0.022, 0.020), 1.0)

	# Pavimento a piastrelle 2 x 2 m (5 x 5 = 10 x 10 m).
	for ix in range(-2, 3):
		for iz in range(-2, 3):
			_spawn(FLOOR_MODEL, Vector3(ix * 2.0, 0.0, iz * 2.0), 0.0,
				Vector3(2.0, 1.0, 2.0), self, floor_mat)

	# Muri perimetrali: 5 moduli da 2 m per lato.
	for i in range(-2, 3):
		var x := i * 2.0
		_spawn(WALL_MODEL, Vector3(x, 0.0, -ROOM_HALF - WALL_THICK * 0.5), 0.0,
			Vector3(2.0, WALL_HEIGHT, WALL_THICK / 0.6), self, wall_mat)
		_spawn(WALL_MODEL, Vector3(x, 0.0, ROOM_HALF + WALL_THICK * 0.5), PI,
			Vector3(2.0, WALL_HEIGHT, WALL_THICK / 0.6), self, wall_mat)
		var z := i * 2.0
		_spawn(WALL_MODEL, Vector3(-ROOM_HALF - WALL_THICK * 0.5, 0.0, z), PI * 0.5,
			Vector3(2.0, WALL_HEIGHT, WALL_THICK / 0.6), self, wall_mat)
		_spawn(WALL_MODEL, Vector3(ROOM_HALF + WALL_THICK * 0.5, 0.0, z), -PI * 0.5,
			Vector3(2.0, WALL_HEIGHT, WALL_THICK / 0.6), self, wall_mat)

	# Finestre sul fondo: due moduli sostituiti, con vetro freddo dietro.
	for x in [-2.0, 2.0]:
		_spawn(WINDOW_MODEL, Vector3(x, 0.0, -ROOM_HALF - WALL_THICK * 0.5), 0.0,
			Vector3(2.0, WALL_HEIGHT, WALL_THICK / 0.6), self, wall_mat)
		var glass := _box(Vector3(1.55, 1.15, 0.03), Color(0.10, 0.18, 0.24), Vector3(x, 1.45, -ROOM_HALF + 0.01))
		var glass_mat := _emissive(Color(0.24, 0.38, 0.52), 0.35)
		glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass_mat.albedo_color = Color(0.12, 0.20, 0.28, 0.55)
		glass.material_override = glass_mat
		# Telaio.
		_box(Vector3(1.72, 0.06, 0.08), Color(0.12, 0.10, 0.08), Vector3(x, 0.86, -ROOM_HALF + 0.03))
		_box(Vector3(1.72, 0.06, 0.08), Color(0.12, 0.10, 0.08), Vector3(x, 2.04, -ROOM_HALF + 0.03))

	# Porta sul davanti, con luce fredda che filtra dalle fessure.
	_spawn(DOOR_MODEL, Vector3(-2.0, 0.0, ROOM_HALF + WALL_THICK * 0.5), PI,
		Vector3(1.4, WALL_HEIGHT, WALL_THICK / 1.1), self, wall_mat)

	# Soffitto scuro e travi.
	var ceiling := _box(Vector3(10.4, 0.10, 10.4), Color(0.018, 0.020, 0.018), Vector3(0.0, WALL_HEIGHT + 0.05, 0.0))
	ceiling.material_override = ceiling_mat
	for x in [-3.0, 0.0, 3.0]:
		_box(Vector3(0.12, 0.16, 10.2), Color(0.045, 0.048, 0.042), Vector3(x, WALL_HEIGHT - 0.06, 0.0))
	for z in [-3.0, 0.0, 3.0]:
		_box(Vector3(10.2, 0.12, 0.10), Color(0.045, 0.048, 0.042), Vector3(0.0, WALL_HEIGHT - 0.04, z))

	# Colonne angolari, per dare profondita' e ombre dure.
	for x in [-4.35, 4.35]:
		for z in [-4.35, 4.35]:
			_spawn(COLUMN_MODEL, Vector3(x, 0.0, z), 0.0,
				Vector3(1.1, WALL_HEIGHT, 1.1), self, wall_mat)

	# Tappeto sotto il tavolo, con bordo oro.
	_box(Vector3(3.4, 0.018, 3.2), Color(0.075, 0.020, 0.024), Vector3(0.0, 0.025, 0.15))
	_box(Vector3(3.5, 0.008, 0.035), GOLD.darkened(0.45), Vector3(0.0, 0.036, -1.45))
	_box(Vector3(3.5, 0.008, 0.035), GOLD.darkened(0.45), Vector3(0.0, 0.036, 1.75))
	_box(Vector3(0.035, 0.008, 3.2), GOLD.darkened(0.45), Vector3(-1.7, 0.036, 0.15))
	_box(Vector3(0.035, 0.008, 3.2), GOLD.darkened(0.45), Vector3(1.7, 0.036, 0.15))

	# Segnaletica a terra: frecce verso il tavolo.
	for x in [-1.25, 1.25]:
		var arrow := _box(Vector3(0.06, 0.006, 0.46), GOLD.darkened(0.55), Vector3(x, 0.033, 1.95))
		arrow.rotation.y = 0.0


func _build_cabinets() -> void:
	# Fila sinistra (fronte verso +X, cioe' verso il centro).
	var left_models := [ARCADE_MODEL, ARCADE_MODEL, GAMBLING_MODEL, ARCADE_MODEL, ARCADE_MODEL]
	var left_z := [-3.15, -1.75, -0.35, 1.05, 2.45]
	for i in range(left_z.size()):
		var pos := Vector3(-4.28, 0.0, left_z[i])
		var node := _spawn(str(left_models[i]), pos, PI * 0.5, Vector3.ONE * 2.2, self)
		_add_screen(node, pos + Vector3(0.68, 1.28, 0.0), PI * 0.5, i)

	# Fila destra (fronte verso -X).
	var right_models := [ARCADE_MODEL, ARCADE_MODEL, ARCADE_MODEL, BASKET_MODEL, ARCADE_MODEL]
	var right_z := [-3.15, -1.75, -0.35, 1.05, 2.45]
	for i in range(right_z.size()):
		var pos := Vector3(4.28, 0.0, right_z[i])
		var node := _spawn(str(right_models[i]), pos, -PI * 0.5, Vector3.ONE * 2.2, self)
		_add_screen(node, pos + Vector3(-0.70, 1.28, 0.0), -PI * 0.5, i + 5)

	# Fondo: pezzi grandi, lasciando libero il centro per la scritta.
	_spawn(DANCE_MODEL, Vector3(-2.7, 0.0, -4.35), 0.0, Vector3.ONE * 2.2, self)
	_spawn(CLAW_MODEL, Vector3(2.7, 0.0, -4.35), 0.0, Vector3.ONE * 2.2, self)
	_spawn(GAMBLING_MODEL, Vector3(0.0, 0.0, -4.45), 0.0, Vector3.ONE * 2.2, self)
	_spawn(VENDING_MODEL, Vector3(-4.25, 0.0, 4.05), -PI * 0.5, Vector3.ONE * 2.2, self)
	_spawn(TICKET_MODEL, Vector3(4.25, 0.0, 4.05), PI * 0.5, Vector3.ONE * 2.2, self)
	_spawn(PRIZES_MODEL, Vector3(-3.7, 0.0, -4.55), 0.0, Vector3.ONE * 2.2, self)
	_spawn(PRIZE_WHEEL_MODEL, Vector3(3.75, 0.0, -4.55), 0.0, Vector3.ONE * 2.0, self)


func _add_screen(cabinet: Node3D, pos: Vector3, rot_y: float, index: int) -> void:
	var colors := [GOLD, BORDEAUX, Color(0.35, 0.72, 0.55), Color(0.55, 0.62, 0.95)]
	var mat := _emissive(colors[index % colors.size()], 0.9)
	mat.albedo_color = colors[index % colors.size()].darkened(0.25)
	_screen_mats.append(mat)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.52, 0.38)
	var screen := MeshInstance3D.new()
	screen.name = "Screen"
	screen.mesh = quad
	screen.material_override = mat
	screen.position = pos
	screen.rotation.y = rot_y
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(screen)
	# Cornice scura.
	var frame := _box(Vector3(0.60, 0.46, 0.03), Color(0.025, 0.025, 0.030), pos)
	frame.rotation.y = rot_y
	frame.position += Vector3(0.0, 0.0, -0.02).rotated(Vector3.UP, rot_y)


func _build_decor() -> void:
	# Insegna principale sul fondo.
	_neon_sign("PINBALL WIZARD", Vector3(0.0, 2.16, -4.88), 0.0, 0.0042, 96, GOLD)
	_neon_sign("LO SBARATTO", Vector3(-4.88, 2.10, 0.0), PI * 0.5, 0.0036, 72, BORDEAUX)
	_neon_sign("SALA GIOCHI", Vector3(4.88, 2.10, 0.0), -PI * 0.5, 0.0032, 64, GREEN)

	# Strisce neon lungo i muri.
	_neon_strip(Vector3(-4.93, 2.38, 0.0), Vector3(0.035, 0.045, 8.8), GOLD)
	_neon_strip(Vector3(4.93, 2.38, 0.0), Vector3(0.035, 0.045, 8.8), BORDEAUX)
	_neon_strip(Vector3(0.0, 2.38, -4.93), Vector3(8.8, 0.045, 0.035), BONE)
	# Strisce verticali tra i cabinati.
	for z in [-2.45, -1.05, 0.35, 1.75]:
		_neon_strip(Vector3(-4.90, 1.15, z), Vector3(0.03, 1.7, 0.035), GOLD.darkened(0.15))
		_neon_strip(Vector3(4.90, 1.15, z), Vector3(0.03, 1.7, 0.035), BORDEAUX.darkened(0.10))

	# Lampada principale sopra il tavolo.
	var shade := _cylinder(0.30, 0.16, Vector3(0.0, 2.50, 0.15), Color(0.05, 0.05, 0.045), self)
	shade.material_override = _metal(Color(0.08, 0.075, 0.06), 0.45)
	var bulb := _cylinder(0.23, 0.025, Vector3(0.0, 2.415, 0.15), BONE, self)
	bulb.material_override = _emissive(Color(1.0, 0.86, 0.60), 2.6)
	_cylinder(0.018, 0.18, Vector3(0.0, 2.59, 0.15), Color(0.03, 0.03, 0.03), self)

	# Lampade di servizio sopra i corridoi, molto basse.
	for x in [-3.0, 3.0]:
		var fixture := _cylinder(0.16, 0.10, Vector3(x, 2.44, 0.0), Color(0.05, 0.05, 0.045), self)
		fixture.material_override = _metal(Color(0.08, 0.075, 0.06), 0.5)
		var glow := _cylinder(0.12, 0.018, Vector3(x, 2.385, 0.0), GOLD, self)
		glow.material_override = _emissive(GOLD, 0.9)

	# Un paio di sgabelli davanti al tavolo: danno scala e colore.
	for x in [-1.25, 1.25]:
		var seat := _cylinder(0.22, 0.07, Vector3(x, 0.56, 2.15), BORDEAUX.darkened(0.35), self)
		seat.material_override = _metal(BORDEAUX.darkened(0.30), 0.55)
		_cylinder(0.035, 0.54, Vector3(x, 0.28, 2.15), Color(0.08, 0.08, 0.075), self)


func _build_lights() -> void:
	# Luce chiave: parte spenta, il minigioco la accende gradualmente.
	spot = SpotLight3D.new()
	spot.name = "PinballSpot"
	spot.position = Vector3(0.0, 2.40, 0.15)
	spot.light_color = Color(1.0, 0.87, 0.62)
	spot.light_energy = 0.0
	spot.spot_range = 7.0
	spot.spot_angle = deg_to_rad(38.0)
	spot.spot_attenuation = 1.1
	spot.spot_angle_attenuation = 1.2
	spot.shadow_enabled = true
	spot.shadow_bias = 0.04
	add_child(spot)
	spot.rotation.x = -PI * 0.5

	# Practical colorate, tutte deboli: la stanza resta buia.
	_practical(Vector3(-4.2, 2.15, -2.2), BORDEAUX, 0.55, 4.2)
	_practical(Vector3(4.2, 2.15, 1.8), GOLD, 0.45, 4.0)
	_practical(Vector3(-2.8, 2.10, -4.2), Color(0.30, 0.55, 0.75), 0.50, 3.8)
	_practical(Vector3(2.8, 2.10, -4.2), Color(0.30, 0.55, 0.75), 0.45, 3.8)
	_practical(Vector3(-2.0, 2.10, 4.4), Color(0.55, 0.72, 1.0), 0.75, 4.8)
	_practical(Vector3(0.0, 0.55, 0.15), GOLD, 0.30, 2.2)
	# Piccole luci di servizio che staccano Totò e Peppe dal fondo.
	_practical(Vector3(-2.05, 2.24, 1.20), Color(1.0, 0.82, 0.58), 0.55, 2.6)
	_practical(Vector3(3.25, 2.20, -0.60), Color(0.72, 0.85, 1.0), 0.40, 3.0)

	# Luce fredda dalla porta/finestre, direzionale e dura.
	var cold := SpotLight3D.new()
	cold.name = "ColdDoorShaft"
	cold.position = Vector3(-2.0, 2.35, 5.2)
	cold.light_color = Color(0.55, 0.72, 1.0)
	cold.light_energy = 1.40
	cold.spot_range = 9.0
	cold.spot_angle = deg_to_rad(22.0)
	cold.spot_attenuation = 1.0
	cold.shadow_enabled = true
	cold.shadow_bias = 0.05
	add_child(cold)
	cold.look_at(Vector3(-0.5, 0.4, 0.0), Vector3.UP)

	# Luce rossa dedicata al sabotaggio (spenta di default).
	_sabotage_light = OmniLight3D.new()
	_sabotage_light.name = "SabotageLight"
	_sabotage_light.position = Vector3(0.0, 1.55, 0.55)
	_sabotage_light.light_color = BORDEAUX.lightened(0.12)
	_sabotage_light.light_energy = 0.0
	_sabotage_light.omni_range = 2.6
	_sabotage_light.shadow_enabled = false
	add_child(_sabotage_light)


func _practical(pos: Vector3, color: Color, energy: float, range_value: float) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_value
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	add_child(light)


func _build_beam_and_dust() -> void:
	# Fascio volumetrico finto: cono additivo sotto la lampada.
	var beam := MeshInstance3D.new()
	beam.name = "KeyBeam"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.09
	cone.bottom_radius = 1.55
	cone.height = 2.2
	cone.radial_segments = 32
	cone.cap_top = false
	cone.cap_bottom = false
	beam.mesh = cone
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	beam_mat.albedo_color = Color(1.0, 0.86, 0.58, 0.030)
	beam.material_override = beam_mat
	beam.position = Vector3(0.0, 1.30, 0.15)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)

	# Polvere nel fascio.
	_dust = GPUParticles3D.new()
	_dust.name = "BeamDust"
	_dust.amount = 110
	_dust.lifetime = 8.0
	_dust.preprocess = 2.0
	_dust.position = Vector3(0.0, 1.65, 0.15)
	_dust.visibility_aabb = AABB(Vector3(-2.0, -2.0, -2.0), Vector3(4.0, 4.0, 4.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.85, 1.05, 0.85)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.01
	pm.initial_velocity_max = 0.05
	pm.gravity = Vector3(0.0, -0.002, 0.0)
	pm.scale_min = 0.35
	pm.scale_max = 1.0
	pm.color = Color(1.0, 0.90, 0.68, 0.45)
	_dust.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.016, 0.016)
	var dust_mat := StandardMaterial3D.new()
	dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dust_mat.albedo_color = Color(1.0, 0.88, 0.65, 0.55)
	quad.material = dust_mat
	_dust.draw_pass_1 = quad
	add_child(_dust)

	# Fumo basso, appena visibile, per non far sembrare l'aria vuota.
	var haze := GPUParticles3D.new()
	haze.name = "FloorHaze"
	haze.amount = 28
	haze.lifetime = 12.0
	haze.preprocess = 4.0
	haze.position = Vector3(0.0, 0.35, 0.0)
	haze.visibility_aabb = AABB(Vector3(-6.0, -1.0, -6.0), Vector3(12.0, 4.0, 12.0))
	var hm := ParticleProcessMaterial.new()
	hm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	hm.emission_box_extents = Vector3(3.8, 0.2, 3.8)
	hm.direction = Vector3(1.0, 0.1, 0.0)
	hm.spread = 180.0
	hm.initial_velocity_min = 0.01
	hm.initial_velocity_max = 0.04
	hm.gravity = Vector3(0.0, 0.001, 0.0)
	hm.scale_min = 1.8
	hm.scale_max = 3.4
	hm.color = Color(0.35, 0.40, 0.50, 0.06)
	haze.process_material = hm
	var hquad := QuadMesh.new()
	hquad.size = Vector2(0.55, 0.55)
	var hmat := StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hmat.albedo_color = Color(0.30, 0.36, 0.48, 0.035)
	hquad.material = hmat
	haze.draw_pass_1 = hquad
	add_child(haze)


# --- Personaggi -------------------------------------------------------------

func _build_figures() -> void:
	figures["toto"] = _make_figure("Totò Matricer", Color(0.16, 0.16, 0.18),
		BORDEAUX, Color(0.78, 0.60, 0.50), "cap", P_TOTO, 0.0)
	figures["biscottino"] = _make_figure("Biscottino", Color(0.80, 0.79, 0.73),
		BORDEAUX, Color(0.86, 0.70, 0.58), "beanie", P_BISCO_START, 0.0)
	figures["peppe"] = _make_figure("Peppe Esporter", Color(0.12, 0.16, 0.12),
		GREEN, Color(0.74, 0.56, 0.44), "beret", P_PEPPE_START, 0.0)


func _make_figure(figure_name: String, body: Color, accent: Color, skin: Color,
		hat: String, pos: Vector3, rot_y: float) -> Node3D:
	var figure: Node3D = FIGURE_SCRIPT.new()
	figure.name = figure_name.replace(" ", "")
	figure.position = pos
	figure.rotation.y = rot_y
	add_child(figure)
	figure.call("setup", figure_name, body, accent, skin, hat)
	for child in figure.get_children():
		if child is Label3D:
			_labels.append(child)
	return figure


func _face_instant(figure: Node3D, target: Vector3) -> void:
	var to := target - figure.position
	to.y = 0.0
	if to.length() > 0.01:
		figure.rotation.y = atan2(-to.x, -to.z)


func set_labels_visible(value: bool) -> void:
	for label in _labels:
		if is_instance_valid(label):
			label.visible = value


# --- Tavolo ----------------------------------------------------------------

func _build_table() -> void:
	table = TABLE_SCRIPT.new()
	table.name = "PinballTable"
	table.position = Vector3(0.0, 0.0, 0.15)
	add_child(table)


# --- Camera ----------------------------------------------------------------

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "PinballCamera"
	camera.fov = 54.0
	camera.near = 0.05
	camera.far = 40.0
	camera.current = true
	add_child(camera)
	set_camera("room")


func camera_pose(target: String) -> Array:
	# [posizione, punto guardato, fov, dolly lento in metri]
	match target:
		"room":
			return [Vector3(4.00, 2.10, 4.35), Vector3(-0.25, 1.00, -0.65), 54.0, 0.38]
		"toto":
			return [Vector3(-0.55, 1.62, 2.45), Vector3(-2.05, 1.42, 0.60), 44.0, 0.12]
		"toto_face":
			return [Vector3(-0.95, 1.68, 1.85), Vector3(-2.05, 1.50, 0.62), 38.0, 0.08]
		"table_detail":
			return [Vector3(0.82, 1.58, 2.22), Vector3(0.0, 1.10, -0.12), 41.0, 0.20]
		"biscottino_walk":
			return [Vector3(3.15, 1.75, 0.60), Vector3(1.10, 1.00, -2.20), 46.0, 0.16]
		"biscottino":
			return [Vector3(2.90, 1.55, -0.25), Vector3(1.35, 1.02, -2.05), 44.0, 0.12]
		"biscottino_close":
			return [Vector3(2.55, 1.50, 1.60), Vector3(1.30, 1.20, 0.25), 40.0, 0.08]
		"peppe":
			return [Vector3(3.25, 1.60, 1.55), Vector3(3.20, 1.05, -1.00), 44.0, 0.12]
		"peppe_point":
			return [Vector3(3.25, 1.65, 2.55), Vector3(2.75, 1.12, 0.15), 43.0, 0.10]
		"sabotage":
			return [Vector3(3.05, 1.90, 3.65), Vector3(0.95, 1.15, 0.10), 47.0, 0.15]
		"table_low":
			return [Vector3(-0.90, 1.35, 2.60), Vector3(0.0, 1.08, 0.0), 44.0, 0.18]
		"table_top":
			return [Vector3(0.0, 2.34, 2.02), Vector3(0.0, 1.05, 0.05), 46.0, 0.16]
		"wide_spot":
			return [Vector3(-3.35, 2.05, 3.30), Vector3(0.15, 1.00, -0.20), 52.0, 0.30]
		"wide_final":
			return [Vector3(0.0, 2.20, 4.55), Vector3(0.0, 1.04, -0.42), 50.0, 0.34]
		"play":
			return [Vector3(0.0, 2.35, 2.75), Vector3(0.0, 1.02, 0.08), 50.0, 0.0]
	return camera_pose("room")


func set_camera(target: String) -> void:
	var pose := camera_pose(target)
	camera.position = pose[0]
	camera.look_at(pose[1], Vector3.UP)
	camera.fov = float(pose[2])


func update_play_camera(delta: float) -> void:
	var pose := camera_pose("play")
	var base: Vector3 = pose[0]
	var look: Vector3 = pose[1]
	var sway := Vector3(sin(_time * 0.37) * 0.035, sin(_time * 0.53) * 0.016, 0.0)
	camera.position = camera.position.lerp(base + sway, minf(1.0, 2.0 * delta))
	_play_camera_base = base
	_play_camera_look = look
	camera.look_at(look + Vector3(sin(_time * 0.29) * 0.025, 0.0, 0.0), Vector3.UP)


func setup_play() -> void:
	set_labels_visible(false)
	if table != null:
		table.sabotage_label = ""
		table.call("reset_ball")
	figures["toto"].position = P_TOTO
	figures["biscottino"].position = P_BISCO_PLAY
	figures["peppe"].position = P_PEPPE_PLAY
	figures["toto"].rotation.y = 0.0
	figures["biscottino"].rotation.y = PI * 0.5
	figures["peppe"].rotation.y = -PI * 0.7
	_face_instant(figures["toto"], P_TABLE)
	_face_instant(figures["biscottino"], P_TABLE)
	_face_instant(figures["peppe"], P_TABLE)
	figures["toto"].call("face", P_TABLE)
	figures["biscottino"].call("face", P_TABLE)
	figures["peppe"].call("face", P_TABLE)
	set_camera("play")


func react_sabotage(kind: String) -> void:
	var bisco: Node3D = figures.get("biscottino", null)
	if bisco != null:
		match kind:
			"shake":
				bisco.call("gesture", "shake", 2.2)
			"invert":
				bisco.call("gesture", "throw", 1.5)
			"lock":
				bisco.call("gesture", "slam", 1.7)
			"cap":
				bisco.call("gesture", "throw", 1.2)
	match kind:
		"invert":
			flash_sabotage(GOLD)
		"cap":
			flash_sabotage(GOLD)
		_:
			flash_sabotage(BORDEAUX)


func flash_sabotage(color: Color) -> void:
	if _sabotage_light == null:
		return
	_sabotage_light.light_color = color.lightened(0.10)
	_sabotage_energy = 1.7
	_sabotage_light.light_energy = _sabotage_energy


# --- Helper di costruzione -------------------------------------------------

func _spawn(path: String, pos: Vector3, rot_y: float, scl: Vector3,
		parent: Node3D, override: Material = null) -> Node3D:
	if not ResourceLoader.exists(path):
		return _placeholder(pos, scl, parent)
	var packed := load(path) as PackedScene
	if packed == null:
		return _placeholder(pos, scl, parent)
	var node := packed.instantiate() as Node3D
	if node == null:
		return _placeholder(pos, scl, parent)
	node.position = pos
	node.rotation.y = rot_y
	node.scale = scl
	if override != null:
		_apply_override(node, override)
	parent.add_child(node)
	return node


func _apply_override(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_apply_override(child, mat)


func _placeholder(pos: Vector3, scl: Vector3, parent: Node3D) -> Node3D:
	# Placeholder dichiarato: scatola magenta con etichetta, usata solo se un
	# GLB del kit dovesse mancare.
	var root := Node3D.new()
	root.position = pos
	root.scale = scl
	parent.add_child(root)
	var box := _box(Vector3(1.0, 1.0, 1.0), Color(0.8, 0.05, 0.7), Vector3.ZERO)
	box.reparent(root)
	var tag := Label3D.new()
	tag.text = "PLACEHOLDER"
	tag.font_size = 32
	tag.pixel_size = 0.004
	tag.modulate = Color(1.0, 0.2, 0.9)
	tag.position = Vector3(0.0, 1.2, 0.0)
	root.add_child(tag)
	return root


func _neon_sign(text: String, pos: Vector3, rot_y: float, pixel: float,
		size: int, color: Color) -> void:
	var back := _box(Vector3(2.9, 0.55, 0.06), Color(0.025, 0.018, 0.020), pos)
	back.rotation.y = rot_y
	back.position += Vector3(0.0, 0.0, -0.04).rotated(Vector3.UP, rot_y)
	var frame_mat := _emissive(color.darkened(0.25), 0.55)
	for offset in [Vector3(0.0, 0.29, 0.0), Vector3(0.0, -0.29, 0.0)]:
		var bar := _box(Vector3(2.9, 0.025, 0.035), color, pos + offset.rotated(Vector3.UP, rot_y))
		bar.rotation.y = rot_y
		bar.material_override = frame_mat
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = pixel
	label.modulate = color
	label.outline_size = 18
	label.outline_modulate = Color(0.03, 0.015, 0.015, 0.9)
	label.position = pos
	label.rotation.y = rot_y
	add_child(label)
	_labels.append(label)


func _neon_strip(pos: Vector3, size: Vector3, color: Color) -> void:
	var strip := _box(size, color, pos)
	strip.material_override = _emissive(color, 1.3)
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _box(size: Vector3, color: Color, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = pos
	node.material_override = _matte(color, 0.8)
	add_child(node)
	return node


func _cylinder(radius: float, height: float, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius
	mesh.height = height
	mesh.radial_segments = 18
	node.mesh = mesh
	node.position = pos
	node.material_override = _matte(color, 0.75)
	parent.add_child(node)
	return node


func _matte(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat


func _metal(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.7
	mat.roughness = roughness
	return mat


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.5
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat
