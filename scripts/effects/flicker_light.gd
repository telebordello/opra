class_name FlickerLight
extends OmniLight3D

# Luce omnidirezionale tremolante (lampade, fuochi).

@export var base_energy: float = 1.2
@export var flicker_amount: float = 0.12
@export var flicker_speed: float = 2.4
@export var jitter: float = 0.015

var _curve := FlickerCurve.new()


func _ready() -> void:
	_curve.reset(base_energy)
	light_energy = base_energy


func _process(delta: float) -> void:
	light_energy = _curve.step(delta, base_energy, flicker_amount, flicker_speed, jitter)
