extends Node3D

# Scena di validazione Noir (Fase 9 del materiale): tratto di strada campione
# costruito in codice — asfalto bagnato, palazzi PSX con snap, lampione con
# cono + SpotLight, marciapiedi, auto stilizzata. Niente asset di mappa:
# serve solo a giudicare il look a camera fissa e in movimento.
# Aprire in editor (GPU) per il confronto before/after; headless valida gli script.

const WET_SHADER := preload("res://rendering/shaders/wet_asphalt.gdshader")
const FLAT_SHADER := preload("res://rendering/shaders/psx_flat.gdshader")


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
	var spot := LampFactory.make_lamp(self, Vector3(3.4, 0.0, -1.0), 2.6, Color(1.0, 0.72, 0.35), LampFactory.cone_material())

	var cam := Camera3D.new()
	cam.fov = 70.0
	add_child(cam)
	cam.global_position = Vector3(-4.5, 1.7, 7.5)
	cam.look_at(Vector3(2.5, 1.2, -3.0), Vector3.UP)
	cam.current = true

	var noir := NoirRender.new()
	noir.world_environment = env_node
	noir.sun = sun
	noir.time = 1080.0   # tramonto eroico esatto (stop del ciclo)
	add_child(noir)

	# Campione pannello munizioni (stessa costruzione di hud.gd): guscio a
	# trapezio auto-dimensionato, icona + numero grande + riserva piccola.
	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)
	var panel := NoirAmmoPanel.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.offset_right = -24.0
	panel.offset_bottom = -24.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud_layer.add_child(panel)
	var margin_box := MarginContainer.new()
	margin_box.add_theme_constant_override("margin_left", 30)
	margin_box.add_theme_constant_override("margin_right", 16)
	margin_box.add_theme_constant_override("margin_top", 10)
	margin_box.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	margin_box.add_child(row)
	var icon := NoirBulletIcon.new()
	icon.custom_minimum_size = Vector2(15.0, 38.0)
	icon.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(icon)
	var num := Label.new()
	num.text = "30"
	num.add_theme_font_override("font", NoirTokens.font(&"title"))
	num.add_theme_font_size_override("font_size", 52)
	num.add_theme_color_override("font_color", Color("#E8DCC5"))
	row.add_child(num)
	var res := Label.new()
	res.text = "/ 30"
	res.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	res.add_theme_font_size_override("font_size", 20)
	res.add_theme_color_override("font_color", Color("#A79E8E"))
	row.add_child(res)
