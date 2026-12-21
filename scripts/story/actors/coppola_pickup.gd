class_name CoppolaPickup
extends Interactable

## La coppola di Biscottino: oggetto narrativo raccoglibile con F.
## Va in inventario (persistito dal salvataggio del player) e riporta
## l'evento "coppola_taken" da cui dipende la missione.

const ITEM_ID := "coppola_biscottino"

var _taken := false
var _t := 0.0
var _hat: Node3D


func _ready() -> void:
	super._ready()
	interact_range = 2.2
	add_to_group("mission_pickup")
	scale = Vector3.ONE * Interactable.fit_scale(get_tree())
	_build_hat()


func _build_hat() -> void:
	_hat = Node3D.new()
	_hat.position = Vector3(0.0, 0.35, 0.0)
	add_child(_hat)
	PlayerSkins.part(_hat, PlayerSkins.cylinder(0.16, 0.18, 0.10), Color(0.92, 0.90, 0.84), Vector3.ZERO)
	PlayerSkins.part(_hat, PlayerSkins.cylinder(0.24, 0.24, 0.02), Color(0.85, 0.82, 0.74), Vector3(0.0, -0.05, 0.02))
	PlayerSkins.part(_hat, PlayerSkins.cylinder(0.165, 0.165, 0.025), Color(0.25, 0.22, 0.20), Vector3(0.0, 0.02, 0.0))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.92, 0.7)
	light.light_energy = 0.5
	light.omni_range = 1.6
	_hat.add_child(light)


func prompt_text() -> String:
	return "F · RACCOGLI LA COPPOLA"


func interact() -> void:
	if _taken:
		return
	_taken = true
	if not Inventory.has(ITEM_ID):
		Inventory.add(ITEM_ID, 1)
	AudioDirector.play(GamePaths.SFX_PHONE_TAP, -4.0, 1.0, 1)
	UIFeedback.notify_story("Hai raccolto: COPPOLA DI BISCOTTINO", "coppola_taken")
	StoryManager.report_event("coppola_taken")
	queue_free()


func _process(delta: float) -> void:
	super._process(delta)
	_t += delta
	if is_instance_valid(_hat) and not _taken:
		_hat.position.y = 0.35 + sin(_t * 2.0) * 0.05
		_hat.rotation.y = _t * 0.6
