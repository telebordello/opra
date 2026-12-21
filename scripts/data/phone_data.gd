class_name PhoneData
extends RefCounted

# Dati del telefono: personaggi evocabili e destinazioni di teletrasporto.
# Per aggiungere un personaggio: una voce in EVOCA; audio in res://assets/audio/evoca/<slug>.wav|ogg|mp3
# e immagine (glimmer) in res://assets/images/evoca/<slug>.png (facoltativi).

const EVOCA := [
	{"name": "Turiddu Scanzu", "slug": "turiddu_scanzu"},
	{"name": "Aldo Bellanca", "slug": "aldo_bellanca"},
	{"name": "Lucio Corsi", "slug": "lucio_corsi"},
	{"name": "Roger Waters", "slug": "roger_waters"},
	# Modello 3D invece del glimmer: EvocaFX usa "model" e "audio".
	{"name": "zio", "slug": "zio", "model": "res://assets/packs/zio/", "audio": "res://assets/audio/su_evento/befehl.mp3"},
]

# Teletrasporti del telefono: la citta' e' un'unica mappa, quindi resta solo
# il ritorno al punto di partenza.
const TELEPORTS := [
	{"key": "town", "label": "TORNA ALLA PARTENZA"},
]
