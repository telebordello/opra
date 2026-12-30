class_name PinballStation
extends Node3D

# Postazione flipper della mappa test: cabina arcade interagibile (F) che
# avvia il PinballMinigame reale (sala 3D, tavolo, sabotaggi). Alla fine
# della partita il minigioco si libera da solo e il giocatore si risveglia.

const CABINET_MODEL := "res://assets/models/arcade/arcade-machine.glb"
const INTERACT_RANGE := 3.0
const TARGET_HEIGHT := 1.85

var _player: Player
var _active: PinballMinigame


func _ready() -> void:
	_build_cabinet()


func _build_cabinet() -> void:
	var packed := load(CABINET_MODEL) as PackedScene if ResourceLoader.exists(CABINET_MODEL) else null
	if packed != null:
		var inst := packed.instantiate() as Node3D
		add_child(inst)
		await get_tree().process_frame
		var box := AABB()
		var has := false
		for mi_v in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := mi_v as MeshInstance3D
			if mi.mesh == null:
				continue
			var b: AABB = mi.global_transform * mi.get_aabb()
			box = b if not has else box.merge(b)
			has = true
		if has and box.size.y > 0.001:
			var k := TARGET_HEIGHT / box.size.y
			inst.scale = inst.scale * k
			inst.position += Vector3(0.0, -box.position.y * k, 0.0)
	else:
		Blockout.box(self, Vector3(0, 0.6, 0), Vector3(0.9, 1.2, 0.75), Blockout.mat(Color("503243")), false)
		Blockout.box(self, Vector3(0, 1.5, 0.2), Vector3(0.85, 0.65, 0.25), Blockout.mat(Color("366369")), false)
	var sign := Label3D.new()
	sign.text = "FLIPPER"
	sign.font = NoirTokens.font(&"head")
	sign.font_size = 72
	sign.pixel_size = 0.006
	sign.modulate = NoirTokens.OCRA
	sign.outline_size = 12
	sign.outline_modulate = Color.BLACK
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = Vector3(0.0, 2.3, 0.0)
	add_child(sign)


func _process(_delta: float) -> void:
	if _active != null or DialogueBox.is_open:
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null:
			return
	if _player.is_dead or global_position.distance_to(_player.global_position) > INTERACT_RANGE:
		return
	if Input.is_action_just_pressed("interact"):
		_open_pinball()


func _open_pinball() -> void:
	_active = PinballMinigame.new()
	get_tree().current_scene.add_child(_active)
	_active.configure(1500, 0.5)
	if is_instance_valid(_player):
		_player.process_mode = Node.PROCESS_MODE_DISABLED
	_active.finished.connect(_on_finished, CONNECT_ONE_SHOT)


func _on_finished() -> void:
	_active = null   # il minigioco si e' gia' liberato da solo in _finish()
	if is_instance_valid(_player):
		_player.process_mode = Node.PROCESS_MODE_INHERIT
