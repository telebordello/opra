class_name CoriMinigame
extends RhythmMinigame

# "Gara di cori": stesse corsie del tamburo ma con i richiami della Curva.
# Il gruppo si guarda: la precisione decide se il coro tiene o si sfiata.


func _game_title() -> String:
	return "GARA DI CORI"


func _game_subtitle() -> String:
	return "Il Tifoso Esaltato alza il megafono: segui il coro"


func _pad_labels() -> Array:
	return ["OLE'", "FORZA", "DAAAI", "EHI"]


func _is_drum() -> bool:
	return false


func _beat_seconds() -> float:
	return 0.7


func _pad_freq(pad: int, hit: bool) -> float:
	var freqs := [261.6, 329.6, 392.0, 523.25]
	return float(freqs[pad % freqs.size()]) * (1.0 if hit else 0.62)


func _pattern(round_index: int) -> Array:
	match round_index:
		0:
			return [[0, 0], [1, 0], [2, 1], [3, 0], [4, 1], [5, 1]]
		1:
			return [[0, 0], [0.5, 1], [1, 2], [2, 0], [2.5, 1], [3, 2],
				[4, 3], [4.5, 3], [5, 0], [6, 1]]
		_:
			return [[0, 0], [0.5, 1], [1, 2], [1.5, 3], [2, 0], [2.5, 0],
				[3, 1], [3.5, 2], [4, 3], [4.5, 3], [5, 0], [5.5, 1],
				[6, 2], [6.5, 2], [7, 0], [7.5, 1]]


func _round_prompt(round_index: int) -> String:
	match round_index:
		0:
			return "«OLE' OLE' FORZA OLE'...»: parti piano."
		1:
			return "«OLE' FORZA DAAAI... EHI EHI!»: il coro si allarga."
		_:
			return "«TUTTA LA CURVA INSIEME!»: l'ultima mano."


func _win_threshold() -> int:
	return 65
