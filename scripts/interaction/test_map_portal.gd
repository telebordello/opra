class_name TestMapPortal
extends Node3D

# Portale di uscita dalla mappa test: interagisci (F) per tornare al
# Sanatorio con il caricamento normale. Lo stesso viaggio (inverso) si fa
# dalla pagina debug del telefono.

const INTERACT_RANGE := 3.0

# Configurabili: la mappa test ne piazza uno verso lo stadio e lo stadio uno
# verso il Sanatorio. I default restano il vecchio comportamento.
@export var target_scene: String = GamePaths.SCENE_MAIN
@export var label_text: String = "USCITA — SANATORIO"
@export var portal_color: Color = Color(0.45, 0.85, 0.65)

var _player: Player


func _ready() -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.05
	ring.mesh = torus
	ring.rotation_degrees.x = 90.0
	ring.position = Vector3(0.0, 1.15, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = portal_color
	ring.material_override = mat
	add_child(ring)
	var sign := Label3D.new()
	sign.text = label_text
	sign.font = NoirTokens.font(&"head")
	sign.font_size = 64
	sign.pixel_size = 0.006
	sign.modulate = NoirTokens.OCRA
	sign.outline_size = 12
	sign.outline_modulate = Color.BLACK
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = Vector3(0.0, 2.6, 0.0)
	add_child(sign)


func _process(_delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null:
			return
	if _player.is_dead or global_position.distance_to(_player.global_position) > INTERACT_RANGE:
		return
	if Input.is_action_just_pressed("interact"):
		SceneTransition.go(target_scene, true)
