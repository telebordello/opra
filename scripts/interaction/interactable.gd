class_name Interactable
extends Node3D

# Sistema generico per tutto cio' che si puo' aprire/usare con F.
# Funziona per prossimita' (come gli NPC): solo l'oggetto piu' vicino mostra
# il prompt e reagisce al tasto, cosi' due porte vicine non litigano.

@export var interact_range: float = 2.2
var player: Player


func _ready() -> void:
	add_to_group("interactable")


func prompt_text() -> String:
	return "F · INTERAGISCI"


func interact() -> void:
	pass


func _process(_delta: float) -> void:
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	var nearest := Interactable.nearest(get_tree(), player.global_position)
	var i_am := nearest == self and _flat_distance(player.global_position) <= interact_range

	if i_am and Input.is_action_just_pressed("interact") \
		and not player.phone_out and not player.is_dead and not player.story_movement_locked:
		interact()


func _flat_distance(pos: Vector3) -> float:
	var dx := global_position.x - pos.x
	var dz := global_position.z - pos.z
	return sqrt(dx * dx + dz * dz)


static func nearest(tree: SceneTree, pos: Vector3) -> Interactable:
	var best: Interactable = null
	var best_d := INF
	for node in tree.get_nodes_in_group("interactable"):
		var item := node as Interactable
		if item == null:
			continue
		var d := item._flat_distance(pos)
		if d < best_d:
			best_d = d
			best = item
	return best


# Scala dei prop interattivi abbinata al giocatore in scena: il mondo città
# usa un player piccolo (0.8), il Sanatorio uno grande (2.25). Le missioni
# costruiscono mobili e oggetti a runtime e devono avere la misura giusta.
static func fit_scale(tree: SceneTree) -> float:
	var p := tree.get_first_node_in_group("player") as Node3D
	if p == null:
		return 1.0
	return clampf(0.8 * p.scale.y / 1.7, 0.25, 3.0)
