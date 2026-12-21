extends Node3D

# Vista 3D statica alle spalle del Main Menu: tratto di strada bagnata in
# stile PSX al tramonto, derivata dalla scena di validazione grafica
# (rendering/scenes/graphics_test/noir_graphics_test.gd) ma senza HUD/ammo,
# senza input e con il ciclo di NoirRender fermo sul tramonto.
# La cattura avviene offline in PNG (scripts/tools/capture_menu_vista.gd):
# il menu usa il render come backdrop sfocato, non una SubViewport live.

const WET_SHADER := preload("res://rendering/shaders/wet_asphalt.gdshader")
const FLAT_SHADER := preload("res://rendering/shaders/psx_flat.gdshader")

# Stop "tramonto eroico" del ciclo NoirRender (STOPS[3], ambra piena).
const SUNSET_TIME := 1080.0


func _ready() -> void:
	var env_node := WorldEnvironment.new()
	env_node.environment = Environment.new()
	add_child(env_node)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	add_child(sun)

	# Strada: piano grande con wet asphalt (texture bianca neutra: il colore
	# viene da albedo_color nello shader, il noise dal mondo).
	var white := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	var white_tex := ImageTexture.create_from_image(white)
	var road_mat := ShaderMaterial.new()
	road_mat.shader = WET_SHADER
	road_mat.set_shader_parameter("albedo_tex", white_tex)
	road_mat.set_shader_parameter("albedo_color", Color(0.10, 0.09, 0.095, 1.0))
	var road := MeshInstance3D.new()
	var road_mesh := PlaneMesh.new()
	road_mesh.size = Vector2(60.0, 60.0)
	road.mesh = road_mesh
	road.material_override = road_mat
	add_child(road)

	# Palazzi laterali con materiale PSX flat (snap attivo per il test).
	var palette := [Color(0.32, 0.26, 0.24), Color(0.24, 0.22, 0.26), Color(0.36, 0.28, 0.20), Color(0.20, 0.24, 0.24)]
	for i in range(6):
		var side := -1.0 if i % 2 == 0 else 1.0
		var bx := side * (7.0 + float(i) * 0.35)
		var bz := -12.0 + float(i) * 5.0
		var bh := 4.0 + float(i % 3) * 1.6
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(4.5, bh, 4.0)
		b.mesh = bm
		var mat := ShaderMaterial.new()
		mat.shader = FLAT_SHADER
		mat.set_shader_parameter("albedo_tex", white_tex)
		mat.set_shader_parameter("albedo_color", palette[i % palette.size()])
		mat.set_shader_parameter("snap_amount", 0.8)
		b.material_override = mat
		b.position = Vector3(bx, bh * 0.5, bz)
		add_child(b)
		# Finestra emissiva: piccolo box acceso, come le vetrine del kit.
		var win := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(1.2, 0.9, 0.08)
		win.mesh = wm
		var wmat := StandardMaterial3D.new()
		wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wmat.albedo_color = Color(0.95, 0.62, 0.25)
		win.material_override = wmat
		win.position = Vector3(bx - side * 2.28, 1.1, bz)
		win.rotation.y = PI * 0.5
		win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(win)

	# Lampione condiviso (LampFactory): palo, testa, SpotLight e cono fresnel.
	LampFactory.make_lamp(self, Vector3(3.4, 0.0, -1.0), 2.6, Color(1.0, 0.72, 0.35), LampFactory.cone_material())

	# Camera fissa dal basso: strada in fuga, lampione a destra, palazzi ai lati.
	var cam := Camera3D.new()
	cam.fov = 70.0
	add_child(cam)
	cam.global_position = Vector3(-4.5, 1.05, 7.5)
	cam.look_at(Vector3(2.0, 1.9, -4.0), Vector3.UP)
	cam.current = true

	# Tramonto fisso: ciclo fermo (niente avanzamento dell'ora) e pioggia spenta.
	var noir := NoirRender.new()
	noir.world_environment = env_node
	noir.sun = sun
	noir.time = SUNSET_TIME
	noir.cycle_enabled = false
	noir.debug_rain_enabled = false
	add_child(noir)
