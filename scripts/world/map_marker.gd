class_name MapMarker
extends Node3D

# Luogo d'interesse da piazzare in una mappa (anche in una nuova): compare sulla mappa a schermo intero
# con la sua etichetta e, se vuoi, anche sul radar. Basta aggiungere il nodo alla scena e spostarlo.

@export var label: String = ""   # chiave di traduzione o testo semplice
@export var color: Color = NoirTokens.OCRA
@export_enum("diamond", "circle", "square") var shape: String = "diamond"
@export var on_radar: bool = false


func _ready() -> void:
	add_to_group("map_marker")
