class_name VendingMachine
extends Interactable

# Distributore interagibile (Fase 9): ronza (loop fridge), striscia luminosa
# con flicker raro, a F fa un clunk sintetico e mostra un messaggio.
# Nessun cambio di bilanciamento: e' un micro-dettaglio vivo, non un negozio.

var _strip_mat: StandardMaterial3D
var _audio: AudioStreamPlayer3D
var _clunk: AudioStreamPlayer3D
var _ready_at_msec := 0
var _flicker_left := 0.0


func _ready() -> void:
	super()
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.46, 0.14, 0.38)
	red.metallic = 0.35
	red.roughness = 0.5
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.85, 1.7, 0.55)
	body.mesh = bm
	body.material_override = red
	body.position = Vector3(0.0, 0.85, 0.0)
	add_child(body)
	_strip_mat = StandardMaterial3D.new()
	_strip_mat.albedo_color = Color(0.83, 0.60, 0.29)
	_strip_mat.emission_enabled = true
	_strip_mat.emission = Color(0.94, 0.28, 0.72)
	_strip_mat.emission_energy_multiplier = 1.4
	var strip := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.7, 0.12, 0.03)
	strip.mesh = sm
	strip.material_override = _strip_mat
	strip.position = Vector3(0.0, 1.5, -0.29)
	add_child(strip)
	var glass := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.55, 1.0, 0.02)
	glass.mesh = gm
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.33, 0.91, 0.91, 0.45)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.metallic = 0.2
	glass_mat.roughness = 0.15
	glass.material_override = glass_mat
	glass.position = Vector3(0.0, 0.85, -0.29)
	add_child(glass)
	var collider := StaticBody3D.new()
	collider.set_meta(HitSurface.META_KEY, "metallo")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.85, 1.7, 0.55)
	shape.shape = box
	collider.add_child(shape)
	collider.position = Vector3(0.0, 0.85, 0.0)
	add_child(collider)
	_audio = AudioStreamPlayer3D.new()
	_audio.bus = GameSettings.BUS_AMBIENCE
	_audio.stream = AmbienceSynth.make_loop(&"fridge")
	_audio.volume_db = -20.0
	_audio.set_meta("base_db", -20.0)
	_audio.add_to_group("ambience_audio")
	_audio.max_distance = 13.0
	add_child(_audio)
	_audio.stream_paused = not DebugLog.ambience_enabled
	_audio.play()
	_clunk = AudioStreamPlayer3D.new()
	_clunk.bus = GameSettings.BUS_SFX
	_clunk.stream = AmbienceSynth.make_one_shot(&"clunk")
	_clunk.volume_db = -10.0
	_clunk.max_distance = 10.0
	add_child(_clunk)


func _process(delta: float) -> void:
	super(delta)
	if _strip_mat == null:
		return
	_flicker_left -= delta
	if _flicker_left <= 0.0:
		_flicker_left = randf_range(0.08, 0.25) if randf() < 0.06 else randf_range(1.5, 4.0)
		_strip_mat.emission_energy_multiplier = 0.5 if _flicker_left < 0.3 and randf() < 0.4 else randf_range(1.1, 1.6)


func prompt_text() -> String:
	return "F · DISTRIBUTORE"


func interact() -> void:
	var now := Time.get_ticks_msec()
	if now < _ready_at_msec:
		return
	_ready_at_msec = now + 3000
	if _clunk != null:
		_clunk.play()

