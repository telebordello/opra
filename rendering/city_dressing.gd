class_name CityDressing
extends RefCounted

# Vestizione della città (estratto da NoirRender): wet-asphalt sulle strade
# del kit e pool di lampioni riposizionati sui più vicini al giocatore.
# NoirRender resta proprietario di Environment/ciclo/post e delega qui
# con apply_city() + update(delta, player, lamp_factor).

const WET_SHADER := preload("res://rendering/shaders/wet_asphalt.gdshader")
const ROAD_KINDS := ["road", "roadtile", "road2way", "road3way", "road4way", "street", "asphalt"]
const POOL_LAMPS := 32
const SHADOW_LAMPS := 5

var _lamp_spots: Array = []
var _lamp_bases: Array = []
var _lamp_cones: Array = []
var _last_lamp_factor := -1.0
var _shadow_timer := 0.0
var _pool_timer := 0.0
var _lamp_heads: Array = []
var _terrain: GameMap
var _lamp_cell := Vector2.INF
var _lamp_factor := 0.0
var _wet_mats: Array = []
var _traffic_heads: Array = []   # [meshes[3], mats[3], offset_fase]
var _traffic_timer := 0.0
var _traffic_enabled := true
var _steam_nodes: Array = []
var _steam_enabled := true
var _cone_mat: ShaderMaterial


func apply_city(map_node: Node, parent: Node) -> void:
	var city_root := map_node.get("city_root") as Node3D
	if city_root == null:
		push_warning("NoirRender: city_root assente, materiali città invariati.")
		return
	if map_node is GameMap:
		_terrain = map_node
		_build_lamp_rig(map_node, city_root, parent)
	else:
		_apply_wet_asphalt(city_root)
		_build_lamp_rig(map_node, city_root, parent)
		_build_traffic(map_node, city_root, parent)
		_build_steam(map_node, parent)


func update(delta: float, player: Node3D, lamp_factor: float) -> void:
	_lamp_factor = lamp_factor
	_update_lamp_intensity()
	# Una lampada "malata" per zona: flicker irregolare solo sullo slot 3,
	# le altre restano stabili (asimmetria da riferimento).
	if _lamp_spots.size() > 3 and _lamp_factor > 0.3:
		var t := Time.get_ticks_msec() * 0.001
		var fl := 0.72 + 0.28 * absf(sin(t * 13.0) * sin(t * 4.7 + 1.3))
		(_lamp_spots[3] as SpotLight3D).light_energy = float(_lamp_bases[3]) * (0.10 + 0.90 * _lamp_factor) * fl
	_update_traffic(delta)
	_shadow_timer -= delta
	if _shadow_timer <= 0.0:
		_shadow_timer = 0.75
		_refresh_lamp_shadows(player)
	_pool_timer -= delta
	if _pool_timer <= 0.0:
		_pool_timer = 1.5
		_refresh_lamp_pool(player)


func _is_road_kind(kind: String) -> bool:
	for k: String in ROAD_KINDS:
		if kind == k or kind.begins_with(k):
			return true
	return false


func _apply_wet_asphalt(city_root: Node3D) -> void:
	var white := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	var white_tex := ImageTexture.create_from_image(white)
	var cache := {}
	var road_surfaces := 0
	for wrapper in city_root.get_children():
		var w3 := wrapper as Node3D
		if w3 == null:
			continue
		var kind := String(w3.name).to_lower().split("_")[0]
		if not _is_road_kind(kind):
			continue
		for node in w3.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for surface in range(mi.mesh.get_surface_count()):
				var tuned := mi.get_surface_override_material(surface) as BaseMaterial3D
				var key := tuned.get_instance_id() if tuned != null else 0
				var wet := cache.get(key) as ShaderMaterial
				if wet == null:
					wet = ShaderMaterial.new()
					wet.shader = WET_SHADER
					if tuned != null:
						wet.set_shader_parameter("albedo_color", tuned.albedo_color)
						if tuned.albedo_texture != null:
							wet.set_shader_parameter("albedo_tex", tuned.albedo_texture)
						else:
							wet.set_shader_parameter("albedo_tex", white_tex)
					else:
						wet.set_shader_parameter("albedo_tex", white_tex)
					cache[key] = wet
				mi.set_surface_override_material(surface, wet)
				road_surfaces += 1
	for v in cache.values():
		_wet_mats.append(v)
	print("NoirRender: wet asphalt applicato a %d superfici stradali." % road_surfaces)


func _build_lamp_rig(map_node: Node, city_root: Node3D, parent: Node) -> void:
	var scale_y := city_root.scale.y
	var seen := {}
	for wrapper in city_root.get_children():
		var w3 := wrapper as Node3D
		if w3 == null:
			continue
		var kind := String(w3.name).to_lower().split("_")[0]
		if not kind.contains("lamp"):
			continue
		var box: AABB = map_node.call("_wrapper_aabb", w3, city_root)
		if box.size == Vector3.ZERO:
			continue
		var top_local := box.get_center() + Vector3(0.0, box.size.y * 0.5, 0.0)
		var head := city_root.to_global(top_local)
		var key := Vector3i(roundi(head.x), roundi(head.y), roundi(head.z))
		if seen.has(key):
			continue
		seen[key] = true
		_lamp_heads.append([head, box.size.y * scale_y])
	if _lamp_heads.is_empty() and _terrain == null:
		print("NoirRender: nessun lampione trovato nella città.")
		return
	var rig := Node3D.new()
	rig.name = "NoirStreetLighting"
	parent.add_child(rig)
	var cone_mat := ShaderMaterial.new()
	cone_mat.shader = preload("res://rendering/shaders/lamp_cone.gdshader") as Shader
	_cone_mat = cone_mat
	# Pool fisso di luci: riposizionato sui lampioni più vicini al giocatore
	# (la città ne ha centinaia: niente centinaia di SpotLight statiche).
	for i in range(POOL_LAMPS):
		var spot := SpotLight3D.new()
		# Varieta' sbilanciata: una lampada su quattro e' LED fredda, le altre
		# sodio calde; energie base diverse per lampione (alcune quasi spente).
		spot.light_color = Color(0.88, 0.92, 1.0) if i % 4 == 0 else Color(1.0, 0.68, 0.30)
		spot.light_energy = 0.0
		spot.spot_range = 9.0
		spot.spot_angle = 52.0
		spot.spot_attenuation = 1.2
		spot.spot_angle_attenuation = 0.7
		spot.shadow_enabled = false
		rig.add_child(spot)
		_lamp_spots.append(spot)
		_lamp_bases.append(randf_range(1.9, 3.1))
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.07
		cm.bottom_radius = 0.55
		cm.height = 1.0
		cm.radial_segments = 12
		cone.mesh = cm
		cone.material_override = cone_mat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(cone)
		cone.visible = false
		_lamp_cones.append(cone)
	print("NoirRender: %d luci mobili sul terreno." % POOL_LAMPS)
	_last_lamp_factor = -1.0
	_update_lamp_intensity()


# Riposiziona il pool sui lampioni più vicini al giocatore (chiamato a timer).
func _refresh_lamp_pool(player: Node3D) -> void:
	if _lamp_spots.is_empty():
		return
	if player == null or not is_instance_valid(player):
		return
	var origin := player.global_position
	# Come nella passeggiata originale, una griglia di 30 metri segue il rilievo.
	if is_instance_valid(_terrain):
		var spacing := 30.0 * GameMap.CITY_SCALE
		var cell := Vector2(origin.x, origin.z).snapped(Vector2.ONE * spacing)
		if cell == _lamp_cell:
			return
		_lamp_cell = cell
		_lamp_heads.clear()
		for x in range(-4, 5):
			for z in range(-4, 5):
				var ground := _terrain.surface(Vector3(cell.x + x * spacing, 0, cell.y + z * spacing))
				if ground.is_finite():
					var height := 7.0 * GameMap.CITY_SCALE
					_lamp_heads.append([ground + Vector3.UP * height, height])
	var ranked: Array = []
	for i in range(_lamp_heads.size()):
		ranked.append([(_lamp_heads[i][0] as Vector3).distance_squared_to(origin), i])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for slot in range(_lamp_spots.size()):
		var spot := _lamp_spots[slot] as SpotLight3D
		var cone := _lamp_cones[slot] as MeshInstance3D
		if slot >= ranked.size():
			spot.light_energy = 0.0
			cone.visible = false
			continue
		var entry: Array = _lamp_heads[int(ranked[slot][1])]
		var head: Vector3 = entry[0]
		var h: float = maxf(float(entry[1]), 0.8)
		spot.global_position = head
		spot.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)
		cone.global_position = head + Vector3(0.0, -h * 0.5, 0.0)
		cone.scale = Vector3(h, h, h)
	_refresh_lamp_shadows(player)


func _update_lamp_intensity() -> void:
	if _lamp_spots.is_empty() or absf(_lamp_factor - _last_lamp_factor) < 0.02:
		return
	_last_lamp_factor = _lamp_factor
	var f := 0.10 + 0.90 * _lamp_factor
	for i in range(_lamp_spots.size()):
		(_lamp_spots[i] as SpotLight3D).light_energy = float(_lamp_bases[i]) * f
		(_lamp_cones[i] as Node3D).visible = _lamp_factor > 0.25


func _refresh_lamp_shadows(player: Node3D) -> void:
	if _lamp_spots.is_empty():
		return
	if player == null or not is_instance_valid(player):
		return
	var origin := player.global_position
	var ranked: Array = []
	for i in range(_lamp_spots.size()):
		var s := _lamp_spots[i] as SpotLight3D
		ranked.append([s.global_position.distance_squared_to(origin), i])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for rank in range(ranked.size()):
		var idx := int(ranked[rank][1])
		(_lamp_spots[idx] as SpotLight3D).shadow_enabled = rank < SHADOW_LAMPS


# --- Semafori ciclici (overlay emissivi sulle teste del kit) -----------------

func _build_traffic(map_node: Node, city_root: Node3D, parent: Node) -> void:
	var phase_colors := [Color(0.85, 0.16, 0.10), Color(0.95, 0.62, 0.12), Color(0.20, 0.80, 0.35)]
	for wrapper in city_root.get_children():
		var w3 := wrapper as Node3D
		if w3 == null:
			continue
		var lname := String(w3.name).to_lower()
		if not (lname.contains("traffic") or lname.contains("signal") or lname.contains("semafor")):
			continue
		var box: AABB = map_node.call("_wrapper_aabb", w3, city_root)
		if box.size == Vector3.ZERO:
			continue
		var head := city_root.to_global(box.get_center() + Vector3(0.0, box.size.y * 0.30, 0.0))
		var fwd := -w3.global_transform.basis.z.normalized()
		var meshes: Array = []
		var mats: Array = []
		for i in range(3):
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = phase_colors[i]
			mat.emission_enabled = true
			mat.emission = phase_colors[i]
			mat.emission_energy_multiplier = 0.12
			mats.append(mat)
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.09, 0.09, 0.05)
			mi.mesh = bm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)
			mi.global_position = head + fwd * 0.32 + Vector3(0.0, 0.26 - float(i) * 0.26, 0.0)
			meshes.append(mi)
		_traffic_heads.append([meshes, mats, randf() * 9.0])
	print("NoirRender: semafori overlay su %d teste." % _traffic_heads.size())


func _update_traffic(delta: float) -> void:
	if _traffic_heads.is_empty():
		return
	_traffic_timer += delta
	for entry in _traffic_heads:
		var meshes: Array = entry[0]
		var mats: Array = entry[1]
		var t := fposmod(_traffic_timer + float(entry[2]), 9.0)
		var active := 2 if t < 4.0 else (1 if t < 5.0 else 0)
		for i in range(3):
			(meshes[i] as MeshInstance3D).visible = _traffic_enabled
			(mats[i] as StandardMaterial3D).emission_energy_multiplier = 3.0 if (i == active and _traffic_enabled) else 0.12


func set_traffic_enabled(on: bool) -> void:
	_traffic_enabled = on
	for entry in _traffic_heads:
		for mi in entry[0]:
			(mi as MeshInstance3D).visible = on


# --- Vapore dai tombini vicino allo spawn ------------------------------------

func _build_steam(map_node: Node, parent: Node) -> void:
	var spawn: Vector3 = map_node.call("get_spawn_point")
	var grad := Gradient.new()
	grad.set_color(0, Color(0.72, 0.74, 0.78, 0.0))
	grad.set_color(1, Color(0.72, 0.74, 0.78, 0.30))
	grad.add_point(0.5, Color(0.72, 0.74, 0.78, 0.30))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	gtex.width = 64
	gtex.height = 64
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = gtex
	mat.albedo_color = Color(0.72, 0.74, 0.78, 0.30)
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var grate_mat := StandardMaterial3D.new()
	grate_mat.albedo_color = Color(0.10, 0.10, 0.11)
	grate_mat.roughness = 0.6
	grate_mat.metallic = 0.4
	for off in [Vector3(-2.5, 0.0, -3.5), Vector3(3.5, 0.0, 4.5), Vector3(-6.0, 0.0, 7.0)]:
		var base: Vector3 = spawn + off
		var grate := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(1.3, 0.07, 1.3)
		grate.mesh = gm
		grate.material_override = grate_mat
		grate.position = base + Vector3(0.0, 0.035, 0.0)
		parent.add_child(grate)
		var p := GPUParticles3D.new()
		p.amount = 36
		p.lifetime = 2.6
		p.preprocess = 2.6
		p.visibility_aabb = AABB(Vector3(-3.0, -1.0, -3.0), Vector3(6.0, 5.0, 6.0))
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0.0, 1.0, 0.0)
		pm.spread = 16.0
		pm.gravity = Vector3(0.0, 0.25, 0.0)
		pm.initial_velocity_min = 0.45
		pm.initial_velocity_max = 0.8
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.45
		pm.scale_min = 1.2
		pm.scale_max = 2.4
		p.process_material = pm
		var quad := QuadMesh.new()
		quad.size = Vector2(0.9, 0.9)
		quad.material = mat
		p.draw_pass_1 = quad
		p.position = base + Vector3(0.0, 0.15, 0.0)
		p.emitting = _steam_enabled
		parent.add_child(p)
		_steam_nodes.append(p)
	print("NoirRender: vapore su %d tombini vicino allo spawn." % _steam_nodes.size())


func set_steam_enabled(on: bool) -> void:
	_steam_enabled = on
	for n in _steam_nodes:
		(n as GPUParticles3D).emitting = on


# Intensita' pioggia condivisa con le increspature del wet-asphalt e con
# la densita' dei coni di luce (nella pioggia i fasci si vedono di piu').
func set_rain_amount(v: float) -> void:
	for m in _wet_mats:
		(m as ShaderMaterial).set_shader_parameter("rain_amount", v)
	if _cone_mat != null:
		_cone_mat.set_shader_parameter("rain_density", 0.75 + v * 0.9)
