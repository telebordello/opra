class_name FlickerCurve
extends RefCounted

# Calcolo della fiamma tremolante della torcia del giocatore (FlickerSpot):
# onde lente sovrapposte + jitter minimo + dissolvenza sui cambi di energia.

var noise_time: float = randf() * 100.0
var smooth_energy: float = 0.0


func reset(energy: float) -> void:
	smooth_energy = energy


func step(delta: float, base: float, amount: float, speed: float, jitter: float) -> float:
	noise_time += delta * speed
	var noise := sin(noise_time) * 0.55 + sin(noise_time * 2.31 + 1.7) * 0.3 + sin(noise_time * 5.1 + 0.4) * 0.15
	var target := base * (1.0 + noise * amount + randf_range(-jitter, jitter))
	smooth_energy = lerpf(smooth_energy, target, minf(1.0, 6.0 * delta))
	return maxf(0.0, smooth_energy)
