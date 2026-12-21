class_name AcousticZone
extends Area3D

# Volume acustico: mentre il giocatore è dentro, AudioEnv applica il profilo
# (riverbero sul bus Reverb). Le aree sovrapposte si risolvono per priorità
# esplicita, con parità risolta dall'id d'istanza: ordine d'ingresso irrilevante.
# Uso: aggiungi un'Area3D alla scena, assegna questo script, scegli il profilo.

@export var ac_profile := "stanza_piccola"
# La priorità usa la proprietà nativa Area3D.priority (pensata apposta per le
# aree audio): non dichiararne una seconda, andrebbe in conflitto.


func _ready() -> void:
	add_to_group("acoustic_zone")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		AudioEnv.enter_zone(self)


func _on_body_exited(body: Node3D) -> void:
	if body is Player:
		AudioEnv.exit_zone(self)
