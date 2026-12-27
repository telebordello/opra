extends StoryMissionBase

## 1. Buonanotte, Biscottino (demo narrativa).
## Catena: chiamata sconosciuta -> luogo d'infanzia -> apparizione, dialogo e
## dissolvenza di Biscottino -> coppola raccoglibile -> completamento.
## Gli eventi riportati sono anche gli obiettivi del JSON:
## waypoint_reached:buonanotte_biscottino, biscottino_faded, coppola_taken.

const SPOT_FRACTION := 0.22
const LINES := [
	"Peppe... sei cresciuto storto, ma sei ancora tu.",
	"Non chiedermi come sono arrivato qua: io ci sono sempre stato, come questo posto.",
	"Tieni i piedi per terra, stasera. E occhio a tuo cugino Totò: quando ti sorride, ti sta già contando qualcosa.",
	"La coppola lasciala a te. A me non serve più.",
]

var _stage := 0
var _apparition: BiscottinoApparition
var _pickup: CoppolaPickup


func _begin(_ctx: Dictionary) -> void:
	if _stage > 0:
		return
	set_waypoint(pick_floor_spot(SPOT_FRACTION))
	caption("Il numero sconosciuto ha riattaccato. La voce conosceva il posto dove giocavi da bambino.", 6.0)
	Tutorial.hint_once("waypoint", "Il faro ambra segna la destinazione: entra nel cerchio per arrivarci.", 5.0)


func _on_waypoint(world_position: Vector3) -> void:
	super._on_waypoint(world_position)
	if _stage != 0:
		return
	_stage = 1
	_play_encounter(world_position)


func _play_encounter(at: Vector3) -> void:
	_apparition = BiscottinoApparition.new()
	mission_world().add_child(_apparition)
	_apparition.global_position = at + Vector3(1.2, 0.05, 0.0)
	_apparition.face_player(_player)
	await _apparition.appear()
	await talk("Biscottino", LINES)
	var ground: Vector3 = await _apparition.vanish()
	report("biscottino_faded")
	_spawn_pickup(ground)
	_stage = 2
	Tutorial.hint_once("pickup", "Avvicinati alla coppola e premi F per raccoglierla.", 5.0)


func _spawn_pickup(at: Vector3) -> void:
	if is_instance_valid(_pickup):
		return
	_pickup = CoppolaPickup.new()
	mission_world().add_child(_pickup)
	_pickup.global_position = Vector3(at.x, at.y + 0.02, at.z)


func serialize() -> Dictionary:
	var data := super.serialize()
	data["stage"] = _stage
	return data


func restore(data: Dictionary) -> void:
	super.restore(data)
	_stage = int(data.get("stage", 0))


func _on_restored(data: Dictionary) -> void:
	var stage := int(data.get("stage", _stage))
	_stage = stage
	if stage <= 1:
		# Il dialogo non e' ripristinabile: si riparte dal segnaposto.
		_stage = 0
		set_waypoint(pick_floor_spot(SPOT_FRACTION))
	elif stage == 2:
		_spawn_pickup(pick_floor_spot(SPOT_FRACTION))


func on_complete(ctx: Dictionary) -> void:
	_stage = 3
	super.on_complete(ctx)
