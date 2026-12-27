class_name MinimapOverlay
extends Control

# Strato di disegno SOPRA la texture della minimappa: prima l'overlay viveva
# nel _draw() della minimappa stessa e la sua TextureRect (figlia) lo copriva,
# rendendo invisibili anello valori, bussola e segnaposto.
# Si ridisegna da solo ogni frame: il queue_redraw() della minimappa madre
# non si propaga ai figli, quindi senza questo l'overlay resta congelato
# al primo disegno.

var map: MiniMap


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if map != null and map.player != null:
		map.draw_overlay(self)
