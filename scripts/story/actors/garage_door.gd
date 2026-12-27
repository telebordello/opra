class_name GarageDoor
extends Interactable

## Serranda del garage: si apre una volta con F e riporta "garage_opened".
## È un prop di missione: nessuna collisione, nessun vincolo sul livello.

var _shutter: MeshInstance3D
var _opened := false
var _reported := false


func _ready() -> void:
	super._ready()
	interact_range = 3.0
	scale = Vector3.ONE * Interactable.fit_scale(get_tree())
	_build()


func _build() -> void:
	_shutter = MeshInstance3D.new()
	_shutter.mesh = PlayerSkins.box(Vector3(2.6, 2.4, 0.14))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.28, 0.24, 0.20)
	mat.metallic = 0.3
	mat.roughness = 0.8
	_shutter.material_override = mat
	_shutter.position = Vector3(0.0, 1.2, 0.0)
	add_child(_shutter)
	for x: float in [-1.36, 1.36]:
		PlayerSkins.part(self, PlayerSkins.box(Vector3(0.12, 2.5, 0.16)), Color(0.16, 0.14, 0.12), Vector3(x, 1.25, 0.0))


func prompt_text() -> String:
	return "F · CHIUDI" if _opened else "F · APRI IL GARAGE"


func interact() -> void:
	if _opened:
		return
	_opened = true
	if _shutter != null:
		var tw := create_tween()
		tw.tween_property(_shutter, "position:y", 3.6, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	AudioDirector.play(GamePaths.SFX_PHONE_TAP, -8.0, 0.6)
	if not _reported:
		_reported = true
		StoryManager.report_event("garage_opened")
