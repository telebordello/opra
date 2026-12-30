class_name AmbientEmitters
extends Node3D

# Emitter ambientali sintetici (Fase 9), costruiti a codice intorno al nodo:
# ventola rotante+loop, CRT con schermo tremolante, radio filtrata, tubo che
# perde (gocce in pool + pozza + loop), distributore interagibile, cartelli
# narrativi. Eventi lontani casuali controllati (sirena/vetro/urlo) con
# cooldown lungo. Conteggio fisso per area: 1 per tipo, nessun asset nuovo.
# Piazza della citta': nodo creato da main.gd vicino allo spawn.

const VENDING_SCRIPT := preload("res://scripts/world/vending_machine.gd")
const MAX_DROPS := 5

var _fan_spinner: Node3D
var _crt_mat: StandardMaterial3D
var _radio: AudioStreamPlayer3D
var _drops: Array[MeshInstance3D] = []
var _drop_phase: Array[float] = []
var _built := false
var _crt_timer := 0.0
var _radio_timer := 0.0
var _event_timer := 20.0


func _ready() -> void:
	add_to_group("ambience_emitter")
	call_deferred("_build")


# Adattatori sottili su Blockout (unica implementazione): qui resta solo
# l'ordine argomenti storico di questo file (size prima di pos).
func _mat(color: Color, roughness: float = 0.9, metallic: float = 0.0) -> StandardMaterial3D:
	return Blockout.mat(color, roughness, metallic)


func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return Blockout.box(parent, pos, size, mat, false, "Box", rot)


func _cyl(parent: Node, radius: float, height: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return Blockout.cyl(parent, pos, radius, radius, height, mat, rot)


func _loop(parent: Node, kind: StringName, vol_db: float, max_dist: float, pos: Vector3 = Vector3.ZERO) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = GameSettings.BUS_AMBIENCE
	p.stream = AmbienceSynth.make_loop(kind)
	p.volume_db = vol_db
	p.set_meta("base_db", vol_db)
	p.add_to_group("ambience_audio")
	p.max_distance = max_dist
	p.position = pos
	parent.add_child(p)
	p.stream_paused = not DebugLog.ambience_enabled
	p.play()
	return p


func _build() -> void:
	if _built:
		return
	_built = true
	# Appoggia il nodo sul pavimento vero sotto di se'.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var dark := _mat(Color(0.13, 0.10, 0.16))
	var metal := _mat(Color(0.42, 0.36, 0.50), 0.45, 0.6)
	# --- Ventola a piantana ---
	var fan_holder := Node3D.new()
	fan_holder.position = Vector3(-3.2, 0.0, 1.2)
	add_child(fan_holder)
	_cyl(fan_holder, 0.035, 1.45, Vector3(0.0, 0.72, 0.0), metal)
	_cyl(fan_holder, 0.22, 0.04, Vector3(0.0, 0.02, 0.0), dark)
	var fan_head := Node3D.new()
	fan_head.position = Vector3(0.0, 1.45, 0.0)
	fan_head.rotation.y = PI * 0.5
	fan_holder.add_child(fan_head)
	_fan_spinner = Node3D.new()
	fan_head.add_child(_fan_spinner)
	for i in range(3):
		var pivot := Node3D.new()
		pivot.rotation.z = deg_to_rad(float(i) * 120.0)
		_fan_spinner.add_child(pivot)
		_box(pivot, Vector3(0.52, 0.13, 0.015), Vector3(0.28, 0.0, 0.0), _mat(Color(0.62, 0.54, 0.74)))
	_loop(fan_holder, &"fan", -20.0, 14.0, Vector3(0.0, 1.45, 0.0))
	# --- CRT/TV su cassa ---
	var crt_holder := Node3D.new()
	crt_holder.position = Vector3(3.4, 0.0, -1.2)
	add_child(crt_holder)
	_box(crt_holder, Vector3(0.7, 0.55, 0.7), Vector3(0.0, 0.27, 0.0), _mat(Color(0.30, 0.20, 0.38)))
	_box(crt_holder, Vector3(0.62, 0.45, 0.42), Vector3(0.0, 0.78, 0.0), dark)
	_crt_mat = StandardMaterial3D.new()
	_crt_mat.albedo_color = Color(0.08, 0.20, 0.24)
	_crt_mat.emission_enabled = true
	_crt_mat.emission = Color(0.33, 0.91, 0.91)
	_crt_mat.emission_energy_multiplier = 1.2
	var screen := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.34)
	screen.mesh = quad
	screen.material_override = _crt_mat
	screen.position = Vector3(0.0, 0.78, -0.22)
	screen.rotation.y = PI
	crt_holder.add_child(screen)
	crt_holder.look_at(global_position + Vector3(0.0, 0.4, 0.0), Vector3.UP)
	_loop(crt_holder, &"crt", -24.0, 10.0, Vector3(0.0, 0.8, 0.0))
	# --- Radio su cassa ---
	var radio_holder := Node3D.new()
	radio_holder.position = Vector3(2.4, 0.0, 2.0)
	add_child(radio_holder)
	_box(radio_holder, Vector3(0.6, 0.35, 0.5), Vector3(0.0, 0.17, 0.0), _mat(Color(0.24, 0.16, 0.32)))
	_box(radio_holder, Vector3(0.45, 0.25, 0.16), Vector3(0.0, 0.48, 0.0), _mat(Color(0.38, 0.22, 0.44)))
	_cyl(radio_holder, 0.012, 0.7, Vector3(0.15, 0.85, 0.0), metal, Vector3(0.0, 0.0, deg_to_rad(-35.0)))
	radio_holder.look_at(global_position + Vector3(0.0, 0.3, 0.0), Vector3.UP)
	_radio = _loop(radio_holder, &"radio", -18.0, 12.0, Vector3(0.0, 0.5, 0.0))
	# --- Tubo che perde: gocce in pool + pozza ---
	var leak_holder := Node3D.new()
	leak_holder.position = Vector3(-2.6, 0.0, -2.2)
	add_child(leak_holder)
	_cyl(leak_holder, 0.05, 2.0, Vector3(0.0, 1.0, 0.0), metal)
	_cyl(leak_holder, 0.045, 0.35, Vector3(0.14, 1.95, 0.0), metal, Vector3(0.0, 0.0, PI * 0.5))
	var puddle := _cyl(leak_holder, 0.45, 0.015, Vector3(0.28, 0.01, 0.0), _mat(Color(0.10, 0.12, 0.18), 0.12, 0.1))
	puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.75, 0.62, 1.0, 0.8)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.roughness = 0.1
	for i in range(MAX_DROPS):
		var drop := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.022
		sm.height = 0.05
		sm.radial_segments = 6
		sm.rings = 3
		drop.mesh = sm
		drop.material_override = drop_mat
		drop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		drop.position = Vector3(0.28, 1.9, 0.0)
		leak_holder.add_child(drop)
		_drops.append(drop)
		_drop_phase.append(float(i) / float(MAX_DROPS))
	_loop(leak_holder, &"drip", -16.0, 10.0, Vector3(0.2, 1.2, 0.0))
	# --- Distributore interagibile ---
	var vending: Node3D = VENDING_SCRIPT.new()
	vending.position = Vector3(3.8, 0.0, 2.6)
	add_child(vending)
	vending.look_at(global_position + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	vending.rotation.x = 0.0
	vending.rotation.z = 0.0
	# --- Cartelli narrativi ---
	var texts := ["PIAZZA", "OCIO AI MAONZESI"]
	if name.contains("Diner"):
		texts = ["DINER", "PASTA E CAFFE'"]
	elif name.contains("Gas"):
		texts = ["BENZINA", "OFFICINA"]
	_make_sign(texts[0], Vector3(-4.2, 0.0, -0.6), Color("#D4C9E2"))
	_make_sign(texts[1], Vector3(4.6, 0.0, -2.6), Color("#F044B8"))


	var terrain := get_tree().get_first_node_in_group("game_map") as GameMap
	if terrain != null:
		for item in get_children():
			if item is Node3D:
				var pos := item.global_position as Vector3
				var q := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*1.4,pos-Vector3.UP*2,GameMap.TERRAIN_MASK)
				var hit := get_world_3d().direct_space_state.intersect_ray(q)
				if not hit.is_empty():
					item.global_position.y = hit.position.y
				else:
					item.hide()


func _make_sign(text: String, pos: Vector3, color: Color) -> void:
	var holder := Node3D.new()
	holder.position = pos
	add_child(holder)
	_cyl(holder, 0.03, 1.9, Vector3(0.0, 0.95, 0.0), _mat(Color(0.32, 0.26, 0.42), 0.5, 0.5))
	_box(holder, Vector3(1.5, 0.42, 0.04), Vector3(0.0, 1.7, 0.0), _mat(Color(0.20, 0.12, 0.28)))
	var lab := Label3D.new()
	lab.text = text
	lab.font_size = 96
	lab.pixel_size = 0.004
	lab.modulate = color
	lab.outline_size = 8
	lab.outline_modulate = Color.BLACK
	lab.position = Vector3(0.0, 1.7, -0.03)
	lab.rotation.y = PI
	holder.add_child(lab)
	holder.look_at(global_position + Vector3(0.0, 0.8, 0.0), Vector3.UP)
	holder.rotation.x = 0.0
	holder.rotation.z = 0.0


func _process(delta: float) -> void:
	if not _built:
		return
	if _fan_spinner != null:
		_fan_spinner.rotation.z += delta * (7.0 + sin(Time.get_ticks_msec() * 0.0011) * 1.6)
	_crt_timer -= delta
	if _crt_timer <= 0.0:
		_crt_timer = randf_range(0.1, 0.3)
		if _crt_mat != null:
			_crt_mat.emission_energy_multiplier = 0.25 if randf() < 0.08 else randf_range(0.85, 1.35)
	for i in range(_drops.size()):
		_drop_phase[i] = fmod(_drop_phase[i] + delta * 0.55, 1.0)
		var drop := _drops[i]
		if is_instance_valid(drop):
			drop.position.y = lerpf(1.9, 0.04, _drop_phase[i])
	_radio_timer -= delta
	if _radio_timer <= 0.0 and _radio != null:
		_radio_timer = 0.25
		var base_db := float(_radio.get_meta("base_db", -18.0))
		_radio.volume_db = base_db + randf_range(-3.0, 2.0)
		_radio.pitch_scale = randf_range(0.98, 1.02)
	_event_timer -= delta
	if _event_timer <= 0.0:
		_event_timer = randf_range(35.0, 60.0)
		_trigger_distant_event()


func _trigger_distant_event() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or not is_instance_valid(player):
		return
	var kinds: Array[StringName] = [&"siren", &"glass", &"shout"]
	var kind: StringName = kinds[randi() % kinds.size()]
	var ang := randf() * TAU
	var pos: Vector3 = player.global_position + Vector3(cos(ang), 0.0, sin(ang)) * randf_range(18.0, 26.0) + Vector3(0.0, 1.2, 0.0)
	var p := AudioStreamPlayer3D.new()
	p.bus = GameSettings.BUS_AMBIENCE
	p.stream = AmbienceSynth.make_one_shot(kind)
	p.volume_db = -16.0
	p.set_meta("base_db", -16.0)
	p.add_to_group("ambience_audio")
	p.max_distance = 45.0
	add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
	WorldStimulus.emit(get_tree(), WorldStimulus.make(kind, pos, 0.35, 0, 0, [String(kind)]))
	DebugLog.push(&"ambient", "evento lontano %s" % String(kind))
