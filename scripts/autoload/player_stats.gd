extends Node

# Statistiche del giocatore. "run" = partita in corso, "total" = somma di tutte le partite (salvata su disco).
# PER AGGIUNGERNE UNA: aggiungi una riga in DEFS e chiama PlayerStats.add(&"chiave", valore) dove serve.
# Formati: "int", "money", "time", "meters", "percent"

const SAVE_PATH := "user://stats.cfg"

const DEFS := [
	{"key": &"time", "label": "STAT_TIME", "format": "time"},
	{"key": &"kills", "label": "STAT_KILLS", "format": "int"},
	{"key": &"shots", "label": "STAT_SHOTS", "format": "int"},
	{"key": &"hits", "label": "STAT_HITS", "format": "int"},
	{"key": &"accuracy", "label": "STAT_ACCURACY", "format": "percent", "derived": true},
	{"key": &"damage_taken", "label": "STAT_DAMAGE", "format": "int"},
	{"key": &"beers", "label": "STAT_BEERS", "format": "int"},
	{"key": &"cigarettes", "label": "STAT_CIGS", "format": "int"},
	{"key": &"money_earned", "label": "STAT_EARNED", "format": "money"},
	{"key": &"money_spent", "label": "STAT_SPENT", "format": "money"},
	{"key": &"distance", "label": "STAT_DISTANCE", "format": "meters"},
	{"key": &"max_sfaso", "label": "STAT_MAX_SFASO", "format": "percent", "max": true},
	{"key": &"max_drunk", "label": "STAT_MAX_DRUNK", "format": "percent", "max": true},
	{"key": &"nights", "label": "STAT_NIGHTS", "format": "int"},
	{"key": &"deaths", "label": "STAT_DEATHS", "format": "int"},
]

var run: Dictionary = {}
var total: Dictionary = {}
var running := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_load()
	reset_run()


func _process(delta: float) -> void:
	if running:
		add(&"time", delta)


func reset_run() -> void:
	run.clear()
	running = false


func start_run() -> void:
	reset_run()
	running = true


func stop_run() -> void:
	running = false
	save()


func add(key: StringName, amount: float = 1.0) -> void:
	run[key] = float(run.get(key, 0.0)) + amount
	total[key] = float(total.get(key, 0.0)) + amount


# Per i record (massimi): tiene il valore piu' alto
func record_max(key: StringName, value: float) -> void:
	run[key] = maxf(float(run.get(key, 0.0)), value)
	total[key] = maxf(float(total.get(key, 0.0)), value)


func get_value(key: StringName, source: Dictionary) -> float:
	if key == &"accuracy":
		var s := float(source.get(&"shots", 0.0))
		return float(source.get(&"hits", 0.0)) / s if s > 0.0 else 0.0
	return float(source.get(key, 0.0))


func format_value(value: float, format: String) -> String:
	match format:
		"time":
			return "%d:%02d" % [int(value) / 60, int(value) % 60]
		"money":
			return "€ %.2f" % value
		"meters":
			return "%.0f m" % value if value < 1000.0 else "%.2f km" % (value / 1000.0)
		"percent":
			return "%d%%" % roundi(value * 100.0)
	return str(roundi(value))


# Righe [etichetta, valore partita, valore totale] pronte per essere mostrate
func rows() -> Array:
	var out := []
	for def in DEFS:
		var key: StringName = def["key"]
		out.append([tr(def["label"]), format_value(get_value(key, run), def["format"]), format_value(get_value(key, total), def["format"])])
	return out


func save() -> void:
	# Mappa test (debug): le statistiche totali non si sporcano con i test.
	var cur := get_tree().current_scene
	if cur != null and cur.scene_file_path == GamePaths.SCENE_TEST_MAP:
		return
	var config := ConfigFile.new()
	for key in total:
		config.set_value("total", str(key), total[key])
	config.save(SAVE_PATH)


func _load() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	for k in config.get_section_keys("total"):
		total[StringName(k)] = float(config.get_value("total", k))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()


func delete_all_data() -> void:
	# Cancella statistiche totali e partita corrente. Le impostazioni di gioco restano intatte.
	run.clear()
	total.clear()
	running = false
	var absolute_path: String = ProjectSettings.globalize_path(SAVE_PATH)
	if FileAccess.file_exists(SAVE_PATH):
		var error: Error = DirAccess.remove_absolute(absolute_path)
		if error != OK:
			push_warning("PlayerStats: impossibile eliminare il file delle statistiche.")
