class_name MissionActor
extends Node3D

## Figura umana low-poly per le sequenze di missione (Totò, comparse).
## Nessuna logica di dialogo propria: i testi li guida la missione.

var display_name := ""
var _tag: Label3D


func setup(nome: String, coat: Color, hair: Color, skin: Color) -> void:
	display_name = nome
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var s := 0.45
	if p != null:
		s = clampf(0.8 * p.scale.y / 1.7, 0.25, 3.0)
	scale = Vector3.ONE * s
	var legs := coat.darkened(0.4)
	PlayerSkins.part(self, PlayerSkins.box(Vector3(0.36, 0.55, 0.22)), coat, Vector3(0.0, 1.05, 0.0))
	for x: float in [-0.09, 0.09]:
		PlayerSkins.part(self, PlayerSkins.box(Vector3(0.15, 0.75, 0.17)), legs, Vector3(x, 0.38, 0.0))
	for x: float in [-0.25, 0.25]:
		PlayerSkins.part(self, PlayerSkins.box(Vector3(0.1, 0.5, 0.1)), coat, Vector3(x, 1.05, 0.0))
	PlayerSkins.part(self, PlayerSkins.ball(0.15), skin, Vector3(0.0, 1.5, 0.0))
	PlayerSkins.part(self, PlayerSkins.box(Vector3(0.28, 0.07, 0.28)), hair, Vector3(0.0, 1.63, 0.0))
	_tag = Label3D.new()
	_tag.text = nome
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.font_size = 40
	_tag.pixel_size = 0.012
	_tag.outline_size = 10
	_tag.modulate = NoirTokens.OCRA
	_tag.position = Vector3(0.0, 1.95, 0.0)
	add_child(_tag)


func face_player(p: Node3D) -> void:
	if p == null:
		return
	var target := Vector3(p.global_position.x, global_position.y, p.global_position.z)
	if target.distance_to(global_position) > 0.05:
		look_at(target, Vector3.UP)
