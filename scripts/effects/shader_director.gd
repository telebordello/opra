class_name ShaderDirector
extends Node

# Unico punto che decide "quanto" devono essere forti gli effetti narrativi a schermo.
# Non disegna nulla: scrive gli uniform del RetroPost (assets/shaders/retro_post.gdshader)
# in base allo stato reale del gioco. Aggiungere un effetto nuovo significa aggiungere
# una uniform allo shader e una riga qui, senza toccare il resto della logica.

const UPDATE_INTERVAL := 0.1
const MEMORY_FADE_SPEED := 1.1
const WET_APPLY_SPEED := 0.8

const MISSION_DREAM := "buonanotte_biscottino"

var player: Player
var post: RetroPost
var time_v := 0.0
var memory_value := 0.0
var wobble_value := 0.0
var _timer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # funziona anche con l'albero in pausa
	add_to_group("shader_director")


func _process(delta: float) -> void:
	time_v += delta
	_timer += delta
	if _timer < UPDATE_INTERVAL:
		return
	var step := _timer
	_timer = 0.0

	if post == null:
		post = get_tree().get_first_node_in_group("retro_post") as RetroPost
	if post == null:
		return
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Player

	var memory_target := 1.0 if _memory_active() else 0.0
	memory_value = move_toward(memory_value, memory_target, step * MEMORY_FADE_SPEED)

	var wobble_target := 0.0
	if is_instance_valid(player):
		wobble_target = clampf(player.drunkenness, 0.0, 1.0)
	wobble_value = move_toward(wobble_value, wobble_target, step * WET_APPLY_SPEED)

	post.set_story_fx(memory_value, wobble_value, time_v)


# Il sogno di Biscottino e' un ricordo: quando e' in scena, lo schermo vira al seppia.
func _memory_active() -> bool:
	return StoryManager.dialogue_manager.current_mission_id == MISSION_DREAM
