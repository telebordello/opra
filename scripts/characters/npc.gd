class_name Npc
extends Node3D

# Personaggio seduto con cui parlare: vicino a lui compare "F - Parla" e premendo F parte un audio.
# Cambia l'audio da "voice_path" nell'Inspector.

@export_file("*.wav", "*.ogg", "*.mp3") var voice_path: String = GamePaths.SFX_NPC
@export var interact_distance: float = 2.5
@export var prompt_text: String = "PROMPT_TALK"

var voice: AudioStreamPlayer3D
var player: Player
var prompt_shown: bool = false
var head: MeshInstance3D
var idle_clock := 0.0
var idle_pause_left := 0.0
var next_idle_pause := 5.0
var idle_phase := 0.0
var _mood_parts: Array[Dictionary] = []


func _ready() -> void:
	add_to_group("npc")
	scale = Vector3.ONE * 0.8
	_build_model()
	GameSettings.color_mood_changed.connect(_apply_mood)
	voice = AudioStreamPlayer3D.new()
	voice.bus = GameSettings.BUS_SFX
	voice.position = Vector3(0.0, 0.7, 0.0)
	voice.max_distance = 15.0
	add_child(voice)
	voice.stream = GamePaths.load_sfx(voice_path)


func _process(delta: float) -> void:
	# Respiro quasi impercettibile, interrotto da brevi pause innaturali.
	idle_phase += delta
	idle_clock += delta
	if idle_pause_left > 0.0:
		idle_pause_left = maxf(0.0, idle_pause_left - delta)
	elif idle_clock >= next_idle_pause:
		idle_pause_left = randf_range(0.18, 0.48)
		idle_clock = 0.0
		next_idle_pause = randf_range(4.0, 8.0)
	if idle_pause_left <= 0.0:
		head.position.y = 0.6 + sin(idle_phase * 1.6) * 0.004
		head.rotation.z = sin(idle_phase * 0.55) * 0.006

	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
		if player == null:
			return
	var near := not player.is_dead and global_position.distance_to(player.global_position) <= interact_distance
	if near != prompt_shown:
		prompt_shown = near
		if near:
			player.ui.show_prompt(tr(prompt_text))
		else:
			player.ui.hide_prompt()
	if near and Input.is_action_just_pressed("interact") and voice.stream != null:
		if AudioDirector.claim(voice.stream.get_length(), 2):
			voice.play()


func _build_model() -> void:
	# Cassa di legno su cui e' seduto, busto, testa, barba bianca e coppola
	_part(PlayerSkins.box(Vector3(0.4, 0.22, 0.4)), "wood", Vector3(0.0, 0.11, 0.0))
	_part(PlayerSkins.box(Vector3(0.26, 0.3, 0.15)), "coat", Vector3(0.0, 0.37, 0.0))
	head = _part(PlayerSkins.ball(0.1), "skin", Vector3(0.0, 0.6, 0.0))
	_part(PlayerSkins.box(Vector3(0.14, 0.09, 0.04)), "beard", Vector3(0.0, 0.54, -0.08))
	_part(PlayerSkins.cylinder(0.1, 0.11, 0.04), "coat", Vector3(0.0, 0.69, 0.0))
	# Cosce in avanti, stinchi in giu, braccia sulle ginocchia
	for x in [-0.06, 0.06]:
		_part(PlayerSkins.box(Vector3(0.09, 0.09, 0.26)), "coat", Vector3(x, 0.27, -0.17))
		_part(PlayerSkins.box(Vector3(0.09, 0.26, 0.09)), "coat", Vector3(x, 0.13, -0.3))
	for x in [-0.17, 0.17]:
		_part(PlayerSkins.box(Vector3(0.07, 0.07, 0.24)), "coat", Vector3(x, 0.32, -0.1))


func _part(mesh: Mesh, role: String, pos: Vector3) -> MeshInstance3D:
	var node := PlayerSkins.part(self, mesh, ColorMood.npc_color(role), pos)
	_mood_parts.append({"node": node, "role": role})
	return node


func _apply_mood() -> void:
	for entry in _mood_parts:
		var node := entry["node"] as MeshInstance3D
		if not is_instance_valid(node):
			continue
		var mat := node.material_override as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("albedo_color", ColorMood.npc_color(entry["role"]))
