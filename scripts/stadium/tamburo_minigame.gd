class_name TamburoMinigame
extends RhythmMinigame

# "Maestro del tamburo": sequenze di colpi sempre piu' fitte.
# Stesso motore ritmico della gara di cori (RhythmMinigame), timbro percussivo.


func _game_title() -> String:
	return "MAESTRO DEL TAMBURO"


func _game_subtitle() -> String:
	return "Il tamburista della Curva ti passa la bacchetta"


func _pad_labels() -> Array:
	return ["TAM", "TOM", "TUM", "TA!"]


func _is_drum() -> bool:
	return true


func _beat_seconds() -> float:
	return 0.55


func _pad_freq(pad: int, hit: bool) -> float:
	var freqs := [110.0, 146.0, 98.0, 174.0]
	return float(freqs[pad % freqs.size()]) * (1.0 if hit else 0.7)


func _pattern(round_index: int) -> Array:
	match round_index:
		0:
			return [[0, 0], [1, 0], [2, 1], [3, 0], [4, 2], [5, 0], [6, 1], [7, 3]]
		1:
			return [[0, 0], [0.5, 1], [1, 0], [2, 2], [2.5, 2], [3, 0],
				[4, 1], [4.5, 1], [5, 0], [6, 3], [6.5, 3], [7, 0]]
		_:
			return [[0, 0], [0.5, 1], [1, 0], [1.5, 2], [2, 0], [2.5, 3],
				[3, 1], [3.5, 1], [4, 0], [4.5, 2], [5, 2], [5.5, 0],
				[6, 3], [6.5, 3], [7, 0], [7.5, 1]]


func _round_prompt(round_index: int) -> String:
	match round_index:
		0:
			return "«TAM - TAM - TOM - TAM»: tieni il tempo."
		1:
			return "«TAM TOM TAM-TUM-TUM TAM»: raddoppia."
		_:
			return "«TUTTI INSIEME, SENZA PAURA!»: l'ultima mano."


func _win_threshold() -> int:
	return 60
