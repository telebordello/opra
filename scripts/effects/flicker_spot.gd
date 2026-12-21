extends SpotLight3D

# Cono tremolante: la torcia del giocatore. Il Player commuta "enabled" con T.

@export var base_energy: float = 1.2
@export var flicker_amount: float = 0.12
@export var flicker_speed: float = 2.4
@export var jitter: float = 0.015
@export var enabled: bool = true

var intensity: float = 1.0
var _curve := FlickerCurve.new()


func _ready() -> void:
	_curve.reset(base_energy)
	intensity = 1.0 if enabled else 0.0
	light_energy = base_energy * intensity


func _process(delta: float) -> void:
	intensity = lerpf(intensity, 1.0 if enabled else 0.0, minf(1.0, 9.0 * delta))
	light_energy = _curve.step(delta, base_energy, flicker_amount, flicker_speed, jitter) * intensity
