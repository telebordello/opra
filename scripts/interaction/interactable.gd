class_name Interactable
extends Node3D

# Sistema generico per tutto cio' che si puo' aprire/usare con F.
# Funziona per prossimita' (come gli NPC): solo l'oggetto piu' vicino mostra
# il prompt e reagisce al tasto, cosi' due porte vicine non litigano.

@export var interact_range: float = 2.2
var player: Player
var _near := false


func _ready() -> void:
	add_to_group("interactable")


# Testo gia' in italiano: Hud.show_prompt() lo passa a tr(), che restituisce
# la chiave stessa quando non esiste una traduzione.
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
	if i_am != _near:
		_near = i_am
		if i_am:
			player.ui.show_prompt(prompt_text())
		else:
			player.ui.hide_prompt()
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
