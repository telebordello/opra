class_name NoirRender
extends Node

# Sistema grafico unico Noir/Jazz (overhaul 2026-12-18, sostituisce DayNight +
# palette mondo + plugin post/psx). Unico proprietario di Environment, cielo,
# luci, fog e materiali città. Interfaccia pubblica
# compatibile con il vecchio DayNight: gruppo "day_night", time/cycle_enabled,
# clock_text/is_night/set_time_of_day/set_night/toggle_cycle, night_fell/dawn_broke.

signal night_fell
signal dawn_broke

const DAY_LENGTH := 22.0 * 60.0
const NIGHT_LENGTH := 8.0 * 60.0
const CYCLE := DAY_LENGTH + NIGHT_LENGTH
const SKY_SHADER := preload("res://rendering/shaders/noir_sky.gdshader")

# Tappe del ciclo [t, cielo, orizzonte, terreno, sole, energia sole, ambiente, nebbia].
# Energie FINALI (niente smorzamenti x0.42/x0.6 del vecchio DayNight):
# giorno grigio-caldo spento, tramonto ambra eroico, notte prugna leggibile.
const STOPS := [
	[0.0,    Color(0.38, 0.30, 0.28), Color(0.62, 0.42, 0.28), Color(0.12, 0.10, 0.12), Color(0.90, 0.62, 0.32), 0.55, 0.62, Color(0.52, 0.40, 0.34)],
	[240.0,  Color(0.23, 0.53, 0.84), Color(0.76, 0.85, 0.93), Color(0.26, 0.25, 0.23), Color(1.0, 0.95, 0.86), 1.05, 0.82, Color(0.66, 0.77, 0.88)],
	[660.0,  Color(0.23, 0.53, 0.84), Color(0.76, 0.85, 0.93), Color(0.26, 0.25, 0.23), Color(1.0, 0.95, 0.86), 1.05, 0.82, Color(0.66, 0.77, 0.88)],
	[1080.0, Color(0.42, 0.22, 0.24), Color(0.95, 0.50, 0.21), Color(0.11, 0.09, 0.11), Color(0.95, 0.55, 0.22), 1.25, 0.66, Color(0.66, 0.40, 0.26)],
	[1240.0, Color(0.30, 0.16, 0.24), Color(0.62, 0.30, 0.28), Color(0.09, 0.07, 0.10), Color(0.90, 0.48, 0.24), 0.55, 0.52, Color(0.55, 0.32, 0.30)],
	[1320.0, Color(0.16, 0.12, 0.22), Color(0.30, 0.20, 0.30), Color(0.06, 0.05, 0.08), Color(0.65, 0.55, 0.70), 0.0, 0.44, Color(0.30, 0.24, 0.34)],
	[1440.0, Color(0.10, 0.08, 0.16), Color(0.16, 0.12, 0.20), Color(0.04, 0.035, 0.06), Color(0.60, 0.62, 0.78), 0.0, 0.40, Color(0.20, 0.17, 0.26)],
	[1700.0, Color(0.10, 0.08, 0.16), Color(0.16, 0.12, 0.20), Color(0.04, 0.035, 0.06), Color(0.60, 0.62, 0.78), 0.0, 0.40, Color(0.20, 0.17, 0.26)],
	[1780.0, Color(0.38, 0.30, 0.28), Color(0.62, 0.42, 0.28), Color(0.12, 0.10, 0.12), Color(0.90, 0.62, 0.32), 0.0, 0.50, Color(0.52, 0.40, 0.34)],
]

@export var world_environment: WorldEnvironment
@export var sun: DirectionalLight3D
@export var time_scale: float = 1.0

var moon: DirectionalLight3D
var time: float = 0.0
var was_night := false
var cycle_enabled := true
var sky_material: ShaderMaterial
var clock := 0.0
var visual_update_timer := 0.0
var darkness: float = 0.0        # 0 = giorno pieno, 1 = notte fonda
var lamp_factor: float = 0.0     # 0 = lampioni spenti, 1 = pieni (tramonto/notte)
var post: Node   # NoirFilmFX (autoload, layer 0 sotto HUD); ex NoirPost dormiente

var _dressing := CityDressing.new()
var _wet_cache := {}
var _wet_mats: Array = []   # [dup, roughness base, specular base] superfici orizzontali
var _rain: RainSystem
var _weather_t := 40.0
var _rain_amount := 0.0
var debug_rain_enabled := true
var debug_rain_scale := 1.0
var debug_red_desat := 0.35
var debug_exposure_day := 0.82
var debug_exposure_night := 1.18
var debug_exposure_speed := 0.02
var _exposure_cur := 1.0
var _indoor_w := 0.0
var _indoor_timer := 0.0
var _indoor_now := false
var debug_fog_breath_enabled := true
var debug_poster_amount := 0.35
var debug_ink_amount := 0.30
var _area_zones: Array = []   # [min: Vector3, max: Vector3, fog: Color, amb: float]
var _area_fog := Color(0.0, 0.0, 0.0, 0.0)
var _area_amb := 0.0
var _area_w := 0.0
var _player: Node3D


func _ready() -> void:
	add_to_group("day_night")
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.64, 0.80)
	moon.light_energy = 0.0
	moon.shadow_enabled = false
	moon.light_angular_distance = 1.2
	moon.shadow_blur = 2.0
	moon.light_specular = 0.0
	add_child(moon)
	if sun != null:
		sun.light_specular = 0.25
		sun.light_angular_distance = 0.8
		sun.shadow_blur = 1.05
		sun.directional_shadow_max_distance = 120.0
		sun.directional_shadow_blend_splits = true
	post = get_tree().root.get_node_or_null("NoirFilmFX")
	if post == null:
		post = (load("res://rendering/noir_film_fx.tscn") as PackedScene).instantiate()
		add_child(post)
	post.call("set_poster_amount", debug_poster_amount)
	post.call("set_ink_amount", debug_ink_amount)
	post.call("set_red_desat", debug_red_desat)
	_rain = RainSystem.new()
	add_child(_rain)
	_setup_sky()
	apply_settings()
	was_night = is_night()
	apply(time)
	call_deferred("_apply_city")
	call_deferred("_apply_wet_pass")


func _env() -> Environment:
	if world_environment == null:
		return null
	return world_environment.environment


func _setup_sky() -> void:
	var env := _env()
	if env == null:
		return
	if env.sky == null:
		env.sky = Sky.new()
	sky_material = ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	sky_material.set_shader_parameter("panorama",preload("res://san_cataldo/hd/qwantani_noon_puresky_4k.hdr"))
	env.sky.sky_material = sky_material
	env.background_mode = Environment.BG_SKY
	# INCREMENTAL: REALTIME ricalcolerebbe la radiance ogni frame (crash VRAM su D3D12).
	env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky.radiance_size = Sky.RADIANCE_SIZE_64


# Unico proprietario dell'Environment: chiamato da main.gd a ogni cambio impostazioni.
func apply_settings() -> void:
	var env := _env()
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_scale = 1.0   # niente risoluzione interna: identità via shader/effetti e filtro CRT
	if post != null:
		post.call("set_retro_enabled", GameSettings.retro_look)
	if env == null:
		return
	# Stack finale snello: Filmic fisso, SSAO+glow sotto "Effetti avanzati",
	# niente SSR/SSIL/SDFGI/volumetrica (costo alto, impatto basso a 1080p).
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = false   # il grade vive in NoirFilmFX, un solo strato
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG   # riflessi ambientali globali (bagnato universale)
	env.glow_enabled = GameSettings.glow
	env.glow_hdr_threshold = 1.1
	env.glow_intensity = 0.28
	env.glow_strength = 1.0
	env.glow_bloom = 0.015
	env.ssao_enabled = GameSettings.ssao
	env.ssao_intensity = 1.0
	env.ssao_radius = 0.52
	env.ssil_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = false
	env.fog_sky_affect = 0.25


func _process(delta: float) -> void:
	clock += delta
	if cycle_enabled:
		time = fposmod(time + delta * time_scale, CYCLE)
	visual_update_timer += delta
	if visual_update_timer >= 0.05:
		visual_update_timer = fposmod(visual_update_timer, 0.05)
		apply(time)
	var night := time >= DAY_LENGTH
	if night and not was_night:
		night_fell.emit()
	elif was_night and not night:
		dawn_broke.emit()
	was_night = night
	_update_post_from_player()
	_update_area_tint(delta)
	# Meteo: alternanza pioggia leggera/pause su ciclo lungo, piu' intensa di notte.
	_weather_t += delta
	var _phase := fposmod(_weather_t, 180.0) / 180.0
	var _pulse := clampf(sin(_phase * TAU * 2.0 - 1.2) * 1.6 - 0.35, 0.0, 1.0)
	var _rain_target := _pulse * (0.35 + 0.65 * darkness) * (debug_rain_scale if debug_rain_enabled else 0.0)
	_rain_amount = move_toward(_rain_amount, _rain_target, delta * 0.15)
	_rain.set_intensity(_rain_amount)
	_dressing.set_rain_amount(_rain_amount)
	LampFactory.cone_material().set_shader_parameter("rain_density", 0.75 + _rain_amount * 0.9)
	_dressing.update(delta, _player, lamp_factor)
	# Interno rilevato via raycast verso l'alto (sonda ogni 0.5 s): guida
	# esposizione adattiva e attenuazione ambiente/sole negli interni.
	_indoor_timer -= delta
	if _indoor_timer <= 0.0:
		_indoor_timer = 0.5
		_indoor_now = _check_indoor()
	_indoor_w = lerpf(_indoor_w, 1.0 if _indoor_now else 0.0, clampf(delta * 1.5, 0.0, 1.0))


func _check_indoor() -> bool:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return false
	var from: Vector3 = Vector3(0.0, 0.3, 0.0) + _player.global_position
	var hits := 0
	for off in [Vector3.ZERO, Vector3(3.0, 0.0, 0.0), Vector3(-3.0, 0.0, 0.0), Vector3(0.0, 0.0, 3.0), Vector3(0.0, 0.0, -3.0)]:
		var f: Vector3 = from + off
		var query := PhysicsRayQueryParameters3D.create(f, f + Vector3(0.0, 15.0, 0.0))
		query.collide_with_areas = false
		query.exclude = [_player.get_rid()]
		var result := _player.get_world_3d().direct_space_state.intersect_ray(query)
		if not result.is_empty():
			hits += 1
	return hits >= 3


func _update_post_from_player() -> void:
	if post == null:
		return
	if post.has_method("get_values"):
		var vals: Dictionary = post.call("get_values")
		_apply_wet_amount(float(vals.get("wet_amount", 0.6)))
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	post.call("set_sfaso", float(_player.get("sfaso")))
	if post.has_method("set_madness_amount"):
		post.call("set_madness_amount", clampf((float(_player.get("sfaso")) - 0.25) / 0.70, 0.0, 1.0))
	# (La vita bassa la segnala la vignetta sangue dell'HUD: niente duplicato nel post.)


func is_night() -> bool:
	return time >= DAY_LENGTH


func set_time_of_day(value: float) -> void:
	time = fposmod(value, CYCLE)
	was_night = is_night()
	apply(time)


func set_night(enabled: bool) -> void:
	set_time_of_day(DAY_LENGTH + NIGHT_LENGTH * 0.25 if enabled else DAY_LENGTH * 0.5)


func toggle_cycle() -> bool:
	cycle_enabled = not cycle_enabled
	return cycle_enabled


func clock_text() -> String:
	var minutes: float
	if time < DAY_LENGTH:
		minutes = 330.0 + time / DAY_LENGTH * 840.0
	else:
		minutes = 1170.0 + (time - DAY_LENGTH) / NIGHT_LENGTH * 600.0
	var m := int(minutes) % 1440
	return "%02d:%02d" % [m / 60, m % 60]


func apply(t: float) -> void:
	var env := _env()
	if env == null or sky_material == null:
		return
	var a: Array = STOPS[STOPS.size() - 1]
	var b: Array = STOPS[0]
	var span := CYCLE - float(a[0])
	var k := 0.0
	var found := false
	for i in range(STOPS.size() - 1):
		if t >= float(STOPS[i][0]) and t < float(STOPS[i + 1][0]):
			a = STOPS[i]
			b = STOPS[i + 1]
			span = float(b[0]) - float(a[0])
			k = (t - float(a[0])) / span
			found = true
			break
	if not found:
		k = (t - float(a[0])) / span
	k = smoothstep(0.0, 1.0, k)

	var top: Color = (a[1] as Color).lerp(b[1], k)
	var horizon: Color = (a[2] as Color).lerp(b[2], k)
	var ground: Color = (a[3] as Color).lerp(b[3], k)
	var sun_color: Color = (a[4] as Color).lerp(b[4], k)
	var fog_color: Color = (a[7] as Color).lerp(b[7], k)
	var sun_energy: float = lerpf(float(a[5]), float(b[5]), k)
	var amb_energy: float = lerpf(float(a[6]), float(b[6]), k)

	var golden := 0.0
	if t < DAY_LENGTH:
		golden = 1.0 - smoothstep(0.0, 0.35, sin(t / DAY_LENGTH * PI))
	else:
		var nn := (t - DAY_LENGTH) / NIGHT_LENGTH
		golden = 1.0 - smoothstep(0.0, 0.15, minf(nn, 1.0 - nn))
	darkness = clampf((0.78 - amb_energy) / 0.38, 0.0, 1.0)
	lamp_factor = clampf(smoothstep(0.30, 0.70, darkness), 0.0, 1.0)

	var orange := horizon.lerp(Color(0.88, 0.44, 0.20), 0.35 * golden).darkened(0.30 * darkness)
	var red := top.lerp(Color(0.64, 0.26, 0.44), 0.35).darkened(0.25 * darkness)
	var glow_amt := clampf(0.45 + 0.40 * golden + 0.18 * darkness, 0.0, 1.0)
	sky_material.set_shader_parameter("sky_top", top)
	sky_material.set_shader_parameter("sky_horizon", horizon)
	sky_material.set_shader_parameter("ground_color", ground)
	sky_material.set_shader_parameter("warm_orange", orange)
	sky_material.set_shader_parameter("warm_red", red)
	sky_material.set_shader_parameter("cloud_light", horizon.lerp(Color(0.70, 0.60, 0.55), 0.5).darkened(0.35 * darkness))
	sky_material.set_shader_parameter("cloud_dark", top.lerp(horizon, 0.25).darkened(0.10))
	sky_material.set_shader_parameter("glow", glow_amt)
	sky_material.set_shader_parameter("cloud_cover", lerpf(0.62, 0.58, darkness))
	sky_material.set_shader_parameter("stars", clampf((darkness - 0.45) * 2.2, 0.0, 1.0))
	if _area_w > 0.02:
		fog_color = fog_color.lerp(Color(_area_fog.r, _area_fog.g, _area_fog.b), _area_w * 0.55)
		amb_energy = lerpf(amb_energy, _area_amb, _area_w * 0.45)
	# Interni senza zona registrata: ambiente e sole attutiti (il cielo non
	# deve lavare le stanze), esposizione che si adatta in ~2-3 s.
	var indoor_nz := _indoor_w * (1.0 - _area_w)
	amb_energy *= lerpf(1.0, 0.55, indoor_nz)
	var exp_target := lerpf(debug_exposure_day, debug_exposure_night, darkness)
	exp_target = lerpf(exp_target, debug_exposure_night * 1.08, indoor_nz)
	_exposure_cur = lerpf(_exposure_cur, exp_target, clampf(debug_exposure_speed, 0.001, 0.5))
	env.tonemap_exposure = _exposure_cur
	var cinematic_amount := darkness   # notte cinematografica sempre attiva (niente toggle)
	sky_material.set_shader_parameter("cinematic", clampf(cinematic_amount * 1.35, 0.0, 1.0))

	env.ambient_light_energy = amb_energy
	env.ambient_light_color = Color(.85,.91,1.0).lerp(Color(.56,.62,.84),darkness)
	# Fog unica: depth+height calda; volumetrica solo se da setting (Forward+).
	env.fog_enabled = true   # fog sempre attiva (niente toggle)
	env.fog_light_color = fog_color
	env.fog_light_energy = 0.85
	env.fog_sun_scatter = 0.25
	env.fog_density = lerpf(0.0014, 0.006, darkness) * (1.0 + golden * 0.3) * (1.0 + 0.12 * sin(clock * 0.22) * (1.0 if debug_fog_breath_enabled else 0.0))
	env.fog_height = 0.0
	env.fog_height_density = 0.0


	if sun != null:
		if t < DAY_LENGTH:
			var d := t / DAY_LENGTH
			var elev := maxf(deg_to_rad(2.5), sin(d * PI) * deg_to_rad(62.0))
			var azim := lerpf(deg_to_rad(110.0), deg_to_rad(-110.0), d)
			sun.rotation = Vector3(-elev, azim, 0.0)
			sun.light_color = sun_color
			sun.light_energy = sun_energy * clampf(sin(d * PI) * 4.0, 0.15, 1.0) * lerpf(1.0, 0.35, _indoor_w * (1.0 - _area_w))
			sun.visible = true
			moon.light_energy = 0.0
			moon.visible = false
		else:
			var n := (t - DAY_LENGTH) / NIGHT_LENGTH
			sun.visible = false
			moon.visible = true
			var m_elev := maxf(deg_to_rad(8.0), sin(n * PI) * deg_to_rad(55.0))
			moon.rotation = Vector3(-m_elev, lerpf(deg_to_rad(100.0), deg_to_rad(-100.0), n), 0.0)
			moon.light_energy = 0.42 * smoothstep(0.0, 0.12, n) * (1.0 - smoothstep(0.88, 1.0, n))
		if t >= DAY_LENGTH - 20.0 and t < DAY_LENGTH and sun.visible:
			sun.light_energy *= (DAY_LENGTH - t) / 20.0


# --- Toggle debug (menu F9): ogni effetto nuovo espone qui il suo controllo.
func set_red_desat(v: float) -> void:
	debug_red_desat = clampf(v, 0.0, 1.0)
	if post != null:
		post.call("set_red_desat", debug_red_desat)


func set_traffic_enabled(on: bool) -> void:
	_dressing.set_traffic_enabled(on)


func set_steam_enabled(on: bool) -> void:
	_dressing.set_steam_enabled(on)


# --- FilmFX (pannello debug F9): delega al controller autoload ----------------

func film_values() -> Dictionary:
	if post != null and post.has_method("get_values"):
		return post.call("get_values") as Dictionary
	return {}


func set_film_enabled(on: bool) -> void:
	if post != null and post.has_method("set_enabled"):
		post.call("set_enabled", on)


func film_enabled() -> bool:
	return bool(post.call("is_film_enabled")) if post != null and post.has_method("is_film_enabled") else true


func set_film_param(param: StringName, v: float) -> void:
	if post != null and post.has_method("set_param"):
		post.call("set_param", param, v)


func cycle_film_preset() -> String:
	if post != null and post.has_method("cycle_preset"):
		return str(post.call("cycle_preset"))
	return "gameplay"


func film_preset_name() -> String:
	if post != null and post.has_method("preset_name"):
		return str(post.call("preset_name"))
	return "gameplay"


func save_film_settings() -> void:
	if post != null and post.has_method("save_settings"):
		post.call("save_settings")


func reset_film_preset() -> void:
	if post != null and post.has_method("reset_preset"):
		post.call("reset_preset")


func set_poster_amount(v: float) -> void:
	debug_poster_amount = clampf(v, 0.0, 1.0)
	if post != null:
		post.call("set_poster_amount", debug_poster_amount)


func set_ink_amount(v: float) -> void:
	debug_ink_amount = clampf(v, 0.0, 1.0)
	if post != null:
		post.call("set_ink_amount", debug_ink_amount)


# Tinta fog/ambiente per volume (locandina: un colore-area per stanza).
func register_area_tint(min_v: Vector3, max_v: Vector3, fog: Color, amb: float) -> void:
	_area_zones.append([min_v, max_v, fog, amb])


func _update_area_tint(delta: float) -> void:
	var target_fog := Color(0.0, 0.0, 0.0, 0.0)
	var target_amb := 0.0
	var target_w := 0.0
	if _player != null and is_instance_valid(_player):
		var p := _player.global_position
		for z in _area_zones:
			var lo: Vector3 = z[0]
			var hi: Vector3 = z[1]
			if p.x >= lo.x and p.x <= hi.x and p.y >= lo.y and p.y <= hi.y and p.z >= lo.z and p.z <= hi.z:
				var zc: Color = z[2]
				target_fog = Color(zc.r, zc.g, zc.b, 1.0)
				target_amb = float(z[3])
				target_w = 1.0
				break
	var k := minf(1.0, delta * 1.6)
	_area_fog = _area_fog.lerp(target_fog, k)
	_area_amb = lerpf(_area_amb, target_amb, k)
	_area_w = lerpf(_area_w, target_w, k)


# Bagnato universale, engine-side: sulle sole superfici ORIZZONTALI della
# scena (mesh schiacciate in Y) si duplica il materiale e si abbassa la
# roughness / alza la specularita'. Niente pass extra e niente next_pass:
# le texture originali restano intatte, qualsiasi mappa lo eredita.
func _apply_wet_pass() -> void:
	var scene: Node = get_tree().current_scene
	if scene == null:
		scene = get_parent()
	if scene == null:
		return
	_wet_mats.clear()
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		if m3 == null or m3.mesh == null:
			continue
		var aabb := m3.mesh.get_aabb()
		if aabb.size.y > 0.4:   # non e' un pavimento/pianale: lascia com'e'
			continue
		for s in range(m3.mesh.get_surface_count()):
			var src := m3.get_active_material(s) as BaseMaterial3D
			if src == null or src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var key := str(src.get_instance_id())
			if not _wet_cache.has(key):
				var dup := src.duplicate() as BaseMaterial3D
				if dup == null:
					continue
				_wet_cache[key] = dup
				_wet_mats.append([dup, dup.roughness, dup.metallic_specular])
			m3.set_surface_override_material(s, _wet_cache[key] as Material)


# Slider F9 "Bagnato globale": aggiorna le superfici gia' raccolte.
func _apply_wet_amount(amount: float) -> void:
	var w := clampf(amount, 0.0, 1.0)
	for e in _wet_mats:
		var m := e[0] as BaseMaterial3D
		if m == null:
			continue
		m.roughness = lerpf(float(e[1]), 0.15, w)
		m.metallic_specular = lerpf(float(e[2]), 0.85, w)


# Città: materiali e lampioni delegati a CityDressing.
func _apply_city() -> void:
	var map_node := get_tree().get_first_node_in_group("game_map")
	if map_node == null:
		push_warning("NoirRender: GameMap non trovata, materiali città invariati.")
		return
	_dressing.apply_city(map_node, self)
