class_name PhoneData
extends RefCounted

# Dati del telefono: personaggi evocabili e destinazioni di teletrasporto.
# Per aggiungere un personaggio: una voce in EVOCA; audio in res://assets/audio/evoca/<slug>.wav|ogg|mp3
# e immagine (glimmer) in res://assets/images/evoca/<slug>.png (facoltativi).

const EVOCA := [
	{"name": "Turiḍḍu Scanzu", "slug": "turiddu_scanzu"},
	{"name": "Aldo Bellanca", "slug": "aldo_bellanca"},
	{"name": "Lucio Corsi", "slug": "lucio_corsi"},
	# Modello 3D invece del glimmer: EvocaFX usa "model" e "audio".
	{"name": "zio", "slug": "zio", "model": "res://assets/packs/zio/", "audio": "res://assets/audio/sfx/befehl.wav"},
]

# Teletrasporti di debug. Due tipi:
#  - "key" gestito da scripts/world/offmap_areas.gd (aree vive fuori mappa) + "town";
#  - "pos" = punto fisso sulla mappa principale (coordinate dei waypoint delle missioni),
#    gestito direttamente da Player._on_teleport_requested().
const TELEPORTS := [
	# --- Aree fuori mappa ---
	{"key": "diner", "label": "DINER · FUORI MAPPA"},
	{"key": "gas_station", "label": "DISTRIBUTORE · FUORI MAPPA"},
	{"key": "town", "label": "TORNA IN CITTÀ"},
	# --- Punti chiave della mappa principale ---
	{"key": "pos_spawn", "label": "CASA · SPAWN", "pos": Vector3(0.0, 0.0, 38.0)},
	{"key": "pos_piazza", "label": "PIAZZA · SOGNO", "pos": Vector3(0.0, 0.0, 10.0)},
	{"key": "pos_pandino", "label": "PANDINO · SLA", "pos": Vector3(4.0, 0.0, 34.0)},
	{"key": "pos_barbaglio", "label": "BAR BAGLIO", "pos": Vector3(-10.0, 0.0, 22.0)},
	{"key": "pos_woods", "label": "THE WOODS · ROGO", "pos": Vector3(-18.0, 0.0, 18.0)},
	{"key": "pos_appalto", "label": "APPALTO · CAMORA", "pos": Vector3(12.0, 0.0, 30.0)},
	{"key": "pos_zio", "label": "CASA DELLO ZIO", "pos": Vector3(-6.0, 0.0, 38.0)},
	{"key": "pos_isola", "label": "ISOLA · SANTAERA", "pos": Vector3(-30.0, 0.0, -12.0)},
	{"key": "pos_sottosopra", "label": "SOTTO SOPRA · TRIBUNALE", "pos": Vector3(8.0, 0.0, -24.0)},
	{"key": "pos_caffe", "label": "CAFFÈ DELLA GOTICA", "pos": Vector3(-6.0, 0.0, -14.0)},
	{"key": "pos_comune", "label": "COMUNE · PINK FLOYD", "pos": Vector3(20.0, 0.0, -8.0)},
	{"key": "pos_commissariato", "label": "COMMISSARIATO", "pos": Vector3(4.0, 0.0, -34.0)},
	{"key": "pos_trolling", "label": "TROLLING · HABEMUS PAPAM", "pos": Vector3(8.0, 0.0, 8.0)},
]
