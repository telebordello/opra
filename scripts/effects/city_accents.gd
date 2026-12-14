class_name CityAccents
extends Node

# Accenti di luce sui muri della citta': contrasto tra il caldo dei lampioni e qualche nota di colore.
#  - Insegna al neon rossa "BAR" (con tremolio e qualche spegnimento)
#  - Croce verde di farmacia
#  - Neon freddo (tubo bianco-azzurro) di un negozio
#  - Applique calde ai muri (fiammella tremolante)
#  - Finestre accese, color ambra, dietro le tende
# I punti vengono scelti con raggi lanciati sulla mappa (muri veri, vicino a terra), quindi funziona con
# qualunque mappa. Tutte le manopole sono le costanti qui sotto. Nessuna ombra: costano poco.

const SEED := 1312
const TRIES := 600                 # tentativi di piazzamento
const MIN_SPACING := 8.0           # distanza minima tra due accenti
const PLAYER_CLEARANCE := 7.0      # niente accenti addosso al punto di partenza
const COUNT_BAR := 2
const COUNT_PHARMACY := 1
const COUNT_COLD := 2
const COUNT_SCONCE := 9
const COUNT_WINDOW := 5
const FADE_BEGIN := 28.0           # le luci lontane si spengono da sole (alleggerisce il rendering)
const FADE_LENGTH := 10.0

const NEON_SHADER_PATH := "res://assets/shaders/neon.gdshader"

var placed: Array[Vector3] = []
var neons: Array[Dictionary] = []
var counts := {}
var _visual_timer := 0.0
var _clock := 0.0
var _rage := 0.0
var _blackout := 0.0
var neon_shader: Shader
var glow_materials: Array[ShaderMaterial] = []
var mood_lights: Array[Dictionary] = []
var mood_materials: Array[Dictionary] = []
var player: Player


func _ready() -> void:
	GameSettings.color_mood_changed.connect(_apply_mood)
	_build()


func _build() -> void:
	# La collisione della mappa nasce nel suo _ready: si aspetta qualche frame di fisica
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	var map := get_tree().get_first_node_in_group("game_map") as GameMap
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if map == null or player == null:
		return
	var b := map.get_bounds().grow(-4.0)
	var ground_y := player.global_position.y
	var space: PhysicsDirectSpaceState3D = (get_parent() as Node3D).get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var kinds: Array[StringName] = []
	for i in range(COUNT_BAR):
		kinds.append(&"bar")
	for i in range(COUNT_PHARMACY):
		kinds.append(&"pharmacy")
	for i in range(COUNT_COLD):
		kinds.append(&"cold")
	for i in range(COUNT_WINDOW):
		kinds.append(&"window")
	for i in range(COUNT_SCONCE):
		kinds.append(&"sconce")
	var next := 0
	for attempt in range(TRIES):
		if next >= kinds.size():
			break
		var p := Vector3(rng.randf_range(b.position.x, b.end.x), ground_y + 30.0, rng.randf_range(b.position.y, b.end.y))
		var down: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p - Vector3(0.0, 60.0, 0.0)))
		if down.is_empty() or down.normal.y < 0.9 or absf(down.position.y - ground_y) > 2.5:
			continue
		var floor_pos: Vector3 = down.position
		if floor_pos.distance_to(player.global_position) < PLAYER_CLEARANCE:
			continue
		# Cerca un muro in una direzione a caso, all'altezza degli occhi
		var start := floor_pos + Vector3(0.0, 1.4, 0.0)
		var angle := rng.randf() * TAU
		var found := false
		var wall_pos := Vector3.ZERO
		var wall_n := Vector3.ZERO
		for k in range(8):
			var dir := Vector3(cos(angle + k * PI * 0.25), 0.0, sin(angle + k * PI * 0.25))
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start + dir * 5.0))
			if not hit.is_empty() and absf(hit.normal.y) < 0.25:
				wall_pos = hit.position
				wall_n = Vector3(hit.normal).normalized()
				found = true
				break
		if not found:
			continue
		var too_close := false
		for q in placed:
			if q.distance_to(wall_pos) < MIN_SPACING:
				too_close = true
				break
		if too_close:
			continue
		placed.append(wall_pos)
		_spawn(kinds[next], wall_pos + wall_n * 0.06, wall_n, floor_pos.y)
		next += 1


# Un nodo orientato in modo che il suo +Z guardi fuori dal muro
func _anchor(pos: Vector3, normal: Vector3) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = pos
	var up := Vector3.UP if absf(normal.y) < 0.9 else Vector3.FORWARD
	n.look_at(pos - normal, up)
	return n


func _spawn(kind: StringName, pos: Vector3, normal: Vector3, floor_y: float) -> void:
	match kind:
		&"bar":
			_neon_bar(Vector3(pos.x, floor_y + 2.7, pos.z), normal)
		&"pharmacy":
			_pharmacy(Vector3(pos.x, floor_y + 2.6, pos.z), normal)
		&"cold":
			_cold_tube(Vector3(pos.x, floor_y + 2.9, pos.z), normal)
		&"window":
			_window(Vector3(pos.x, floor_y + 2.0, pos.z), normal)
		_:
			_sconce(Vector3(pos.x, floor_y + 2.5, pos.z), normal)


func _glow_material(role: StringName, energy: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _neon_shader()
	m.set_shader_parameter("neon_color", _role_color(role))
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("flicker", 1.0)
	m.set_shader_parameter("blackout", 0.0)
	m.set_shader_parameter("rage_color", ColorMood.rage())
	m.set_shader_parameter("rage", 0.0)
	m.set_shader_parameter("time_v", 0.0)
	glow_materials.append(m)
	mood_materials.append({"material": m, "role": role})
	return m


func _role_color(role: StringName) -> Color:
	if role == &"neon_red":
		return ColorMood.neon_red()
	if role == &"neon_green":
		return ColorMood.neon_green()
	if role == &"cold_white":
		return ColorMood.cold_white()
	if role == &"warm":
		return ColorMood.warm()
	if role == &"window":
		return ColorMood.window()
	return Color.WHITE


# Riapplica i colori correnti dello slider a luci e materiali gia' creati.
func _apply_mood() -> void:
	for entry in mood_lights:
		var l := entry["light"] as Light3D
		if is_instance_valid(l):
			l.light_color = _role_color(entry["role"])
	for entry in mood_materials:
		var m := entry["material"] as ShaderMaterial
		if is_instance_valid(m):
			m.set_shader_parameter("neon_color", _role_color(entry["role"]))
			m.set_shader_parameter("rage_color", ColorMood.rage())


func _neon_shader() -> Shader:
	if neon_shader == null:
		neon_shader = load(NEON_SHADER_PATH) as Shader
		if neon_shader == null:
			push_warning("CityAccents: shader neon non trovato: " + NEON_SHADER_PATH)
	return neon_shader


func _dark_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.04, 0.035, 0.04)
	m.roughness = 0.9
	return m


func _box(parent: Node3D, size: Vector3, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _light(parent: Node3D, role: StringName, energy: float, range_m: float, at: Vector3) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = _role_color(role)
	l.light_energy = energy
	l.omni_range = range_m
	l.light_specular = 0.0
	l.light_volumetric_fog_energy = 0.6
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = FADE_BEGIN
	l.distance_fade_length = FADE_LENGTH
	l.position = at
	parent.add_child(l)
	mood_lights.append({"light": l, "role": role})
	return l


func _neon_bar(pos: Vector3, normal: Vector3) -> void:
	var a := _anchor(pos, normal)
	_box(a, Vector3(1.15, 0.46, 0.05), _dark_material(), Vector3.ZERO)
	var label := Label3D.new()
	label.text = "BAR"
	label.font_size = 128
	label.pixel_size = 0.0055
	label.shaded = false
	label.double_sided = false
	var red := _role_color(&"neon_red")
	label.modulate = Color(red.r * 1.8, red.g * 1.8, red.b * 1.8)
	label.outline_size = 0
	label.position = Vector3(0.0, 0.0, 0.035)
	a.add_child(label)
	var l := _light(a, &"neon_red", 1.6, 7.0, Vector3(0.0, -0.1, 0.9))
	neons.append({"label": label, "light": l, "base": 1.6, "off": 0.0, "phase": randf() * 10.0})


func _pharmacy(pos: Vector3, normal: Vector3) -> void:
	var a := _anchor(pos, normal)
	var mat := _glow_material(&"neon_green", 3.5)
	_box(a, Vector3(0.62, 0.2, 0.06), mat, Vector3.ZERO)
	_box(a, Vector3(0.2, 0.62, 0.06), mat, Vector3.ZERO)
	_light(a, &"neon_green", 1.0, 6.0, Vector3(0.0, -0.1, 0.9))


func _cold_tube(pos: Vector3, normal: Vector3) -> void:
	var a := _anchor(pos, normal)
	_box(a, Vector3(0.9, 0.05, 0.05), _glow_material(&"cold_white", 3.0), Vector3.ZERO)
	_light(a, &"cold_white", 1.0, 6.5, Vector3(0.0, -0.2, 0.7))


func _window(pos: Vector3, normal: Vector3) -> void:
	var a := _anchor(pos, normal)
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.95, 1.35)
	mi.mesh = quad
	mi.material_override = _glow_material(&"window", 1.1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, 0.0, 0.01)
	a.add_child(mi)
	_light(a, &"window", 0.7, 5.5, Vector3(0.0, -0.2, 0.9))


func _sconce(pos: Vector3, normal: Vector3) -> void:
	var a := _anchor(pos, normal)
	var dark := _dark_material()
	_box(a, Vector3(0.1, 0.18, 0.05), dark, Vector3.ZERO)
	_box(a, Vector3(0.05, 0.05, 0.14), dark, Vector3(0.0, 0.0, 0.08))
	var bulb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.055
	sphere.height = 0.11
	bulb.mesh = sphere
	bulb.material_override = _glow_material(&"warm", 5.0)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulb.position = Vector3(0.0, 0.07, 0.17)
	a.add_child(bulb)
	var l := FlickerLight.new()
	l.light_color = _role_color(&"warm")
	l.base_energy = 0.95
	l.flicker_amount = 0.14
	l.omni_range = 5.5
	l.light_specular = 0.0
	l.light_volumetric_fog_energy = 0.6
	l.distance_fade_enabled = true
	l.distance_fade_begin = FADE_BEGIN
	l.distance_fade_length = FADE_LENGTH
	l.position = Vector3(0.0, 0.07, 0.4)
	a.add_child(l)
	mood_lights.append({"light": l, "role": &"warm"})


# Neon: tremolio del BAR e due manopole dinamiche per tutti i materiali luminosi.
#  - rage: lo sfaso del giocatore tinge i tubi di rosso
#  - blackout: durante le sequenze narrative la citta' resta al buio
func _process(delta: float) -> void:
	_visual_timer += delta
	if _visual_timer < 0.08:
		return
	var step_delta := _visual_timer
	_visual_timer = 0.0
	_clock += step_delta
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
	var rage_target := clampf(player.sfaso, 0.0, 1.0) if is_instance_valid(player) else 0.0
	var blackout_target := 0.0
	_rage = move_toward(_rage, rage_target, step_delta * 1.6)
	_blackout = move_toward(_blackout, blackout_target, step_delta * 2.2)
	for material in glow_materials:
		material.set_shader_parameter("rage", _rage)
		material.set_shader_parameter("blackout", _blackout)
		material.set_shader_parameter("time_v", _clock)
	var live := 1.0 - _blackout
	var tint := ColorMood.neon_red().lerp(ColorMood.rage(), _rage)
	for n in neons:
		var label := n["label"] as Label3D
		var l := n["light"] as OmniLight3D
		if label == null or l == null:
			continue
		n["phase"] += step_delta
		n["off"] = maxf(0.0, float(n["off"]) - step_delta)
		if randf() < 0.25 * step_delta:
			n["off"] = randf_range(0.05, 0.2)
		var k := 0.0 if float(n["off"]) > 0.0 else 0.92 + sin(float(n["phase"]) * 9.0) * 0.05
		l.light_energy = float(n["base"]) * k * live
		l.light_color = tint
		var v := 1.8 * k * live
		label.modulate = Color(tint.r * v, tint.g * v, tint.b * v)

