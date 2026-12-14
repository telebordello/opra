class_name GamePaths
extends RefCounted

# Tutti i percorsi di scene e audio usati dal codice, in un posto solo.
# Se sposti un file, cambi la riga qui e non devi cercare nel codice.
# La musica di gameplay passa dal RadioPlayer; i menu possono avere un brano dedicato.

# Scene
const SCENE_MAIN := "res://scenes/main.tscn"
const SCENE_START_MENU := "res://scenes/menus/start_menu.tscn"
const SCENE_GAME_OVER := "res://scenes/menus/game_over.tscn"
const SCENE_SETTINGS := "res://scenes/menus/settings_menu.tscn"
const SCENE_MISSIONS := "res://scenes/menus/missions_panel.tscn"
const SCENE_BULLET := "res://scenes/weapons/bullet.tscn"

# Aree fuori mappa (caricate al primo accesso dal telefono)
const MODEL_DINER := "res://assets/packs/diner/Models/DINER.fbx"
const MODEL_DINER_PROPS := "res://assets/packs/diner/Models/Objects.fbx"
const MODEL_GAS_STATION := "res://assets/packs/gas_station/Models/Gas_station.fbx"
const MODEL_GAS_STATION_PROPS := "res://assets/packs/gas_station/Models/Gas_station_Props.fbx"

# Effetti sonori
const SFX_SHOOT := "res://assets/audio/sfx/coddi.mp3"
const SFX_FIRST_KILL := "res://assets/audio/sfx/voci/aldo_bellanca/suttaincapu.wav"
const SFX_DRINK := "res://assets/audio/sfx/tennents.wav"
const SFX_THREE_KILLS := "res://assets/audio/sfx/evviva.wav"
const SFX_NPC := "res://assets/audio/sfx/npc.wav"
const SFX_MISSION_COMPLETE := "res://assets/audio/sfx/dino-missione.wav"

# Nuovi effetti (file da registrare nella cartella indicata)
const SFX_CASH_FAIL := "res://assets/audio/sfx/cash_fail.wav"
const SFX_SMOKE := "res://assets/audio/sfx/smoke.wav"
const SFX_PHONE_OPEN := "res://assets/audio/sfx/phone_open.wav"
const SFX_PHONE_TAP := "res://assets/audio/sfx/phone_tap.wav"
const SFX_PHONE_CLOSE := "res://assets/audio/sfx/phone_close.wav"
const SFX_CASH_SPEND := "res://assets/audio/sfx/cash_spend.wav"
# Telefonata di Totò all'inizio della storia. Se il file ha un'altra estensione
# (.ogg/.mp3) resolve_sfx lo trova lo stesso.
const SFX_PHONE_CALL_TOTO := "res://assets/audio/sfx/telefonata_toto.wav"


# --- Caricamento robusto degli effetti sonori ---
# Se il percorso esatto non esiste prova le altre estensioni (.wav .ogg .mp3) e
# poi cerca nella cartella un file con lo stesso nome ignorando maiuscole/minuscole.
# Cosi' non importa se il file e' stato salvato come .mp3 invece di .wav.
const SFX_DIR := "res://assets/audio/sfx/"
const SFX_EXTENSIONS := ["wav", "ogg", "mp3"]

static var _sfx_cache: Dictionary = {}
static var _sfx_index: Dictionary = {}


static func _build_sfx_index() -> void:
	if not _sfx_index.is_empty():
		return
	var dir := DirAccess.open(SFX_DIR)
	if dir == null:
		return
	for file_name in dir.get_files():
		# Nell'export i file compaiono come "nome.wav.import" / "nome.wav.remap"
		var clean := file_name.trim_suffix(".import").trim_suffix(".remap")
		if clean.get_extension().to_lower() in SFX_EXTENSIONS:
			_sfx_index[clean.get_basename().to_lower()] = SFX_DIR + clean


static func resolve_sfx(path: String) -> String:
	if path == "":
		return ""
	if ResourceLoader.exists(path):
		return path
	var base := path.get_basename()
	for ext in SFX_EXTENSIONS:
		if ResourceLoader.exists(base + "." + ext):
			return base + "." + ext
	# Stessa cartella, ignorando maiuscole/minuscole (su Android e Linux "Papa.wav" != "papa.wav")
	var found := _find_in_folder(path.get_base_dir(), path.get_file().get_basename().to_lower())
	if found != "":
		return found
	_build_sfx_index()
	return _sfx_index.get(path.get_file().get_basename().to_lower(), "")


static func _find_in_folder(folder: String, lower_name: String) -> String:
	var dir := DirAccess.open(folder)
	if dir == null:
		return ""
	for file_name in dir.get_files():
		var clean := file_name.trim_suffix(".import").trim_suffix(".remap")
		if clean.get_extension().to_lower() in SFX_EXTENSIONS and clean.get_basename().to_lower() == lower_name:
			return folder.path_join(clean)
	return ""


static func load_sfx(path: String) -> AudioStream:
	if _sfx_cache.has(path):
		return _sfx_cache[path]
	var real := resolve_sfx(path)
	var stream: AudioStream = null
	if real != "":
		stream = load(real) as AudioStream
	if stream == null:
		push_warning("Audio non trovato o non valido: " + path)
		return null   # niente cache dei fallimenti: al prossimo tentativo si riprova
	_sfx_cache[path] = stream
	return stream


# Voice line dei personaggi: una cartella per ciascuno, ne parte una a caso a ogni riga
const VOICE_ALDO_DIR := "res://assets/audio/sfx/voci/aldo_bellanca/"
const VOICE_ROGER_DIR := "res://assets/audio/sfx/voci/roger_waters/"
const VOICE_LUCIO_DIR := "res://assets/audio/sfx/voci/lucio_corsi/"   # facoltativa: se vuota, nessuna voce


# Un file audio a caso dalla cartella (stringa vuota se non ce n'e')
static func random_voice_in(dir_path: String) -> String:
	var found: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir != null:
		for file_name in dir.get_files():
			var clean := file_name.trim_suffix(".import").trim_suffix(".remap")
			if clean.get_extension().to_lower() in SFX_EXTENSIONS and not (dir_path + clean) in found:
				found.append(dir_path + clean)
	return "" if found.is_empty() else found.pick_random()


# --- Cartella delle bestemmie: assets/audio/sfx/bastemii (ne parte una a caso) ---
const BASTEMII_DIR := "res://assets/audio/sfx/bastemii/"
static var _bastemii: Array[String] = []
static var _bastemii_loaded := false
static var _last_bastemia := ""


static func random_bastemia() -> String:
	if not _bastemii_loaded:
		_bastemii_loaded = true
		var dir := DirAccess.open(BASTEMII_DIR)
		if dir != null:
			for file_name in dir.get_files():
				var clean := file_name.trim_suffix(".import").trim_suffix(".remap")
				if clean.get_extension().to_lower() in SFX_EXTENSIONS and not (BASTEMII_DIR + clean) in _bastemii:
					_bastemii.append(BASTEMII_DIR + clean)
		if _bastemii.is_empty():
			push_warning("Nessun audio in " + BASTEMII_DIR)
	if _bastemii.is_empty():
		return ""
	var pick: String = _bastemii.pick_random()
	if _bastemii.size() > 1:
		while pick == _last_bastemia:
			pick = _bastemii.pick_random()
	_last_bastemia = pick
	return pick


# --- Radio del telefono: assets/audio/radio (ogni .ogg/.mp3/.wav diventa una traccia) ---
const RADIO_DIR := "res://assets/audio/radio/"

# Traccia narrativa riprodotta dal RadioPlayer, ma non aggiunta alla playlist
# dell'app RADIO. Le tracce narrative stanno nella stessa cartella della radio.
const DEFAULT_RADIO_TRACK := "res://assets/audio/radio/Riders_on_The_Storm.wav"


# Elenco ordinato (alfabetico, senza badare alle maiuscole) delle tracce presenti nella cartella
static func radio_tracks() -> Array[String]:
	var found: Array[String] = []
	# La colonna sonora originale e' la prima traccia della radio universale.
	var default_path := resolve_sfx(DEFAULT_RADIO_TRACK)
	if default_path != "":
		found.append(default_path)
	var dir := DirAccess.open(RADIO_DIR)
	if dir == null:
		return found
	for file_name in dir.get_files():
		# Nell'export i file compaiono come "nome.ogg.import" / "nome.ogg.remap"
		var clean := file_name.trim_suffix(".import").trim_suffix(".remap")
		var path := RADIO_DIR + clean
		if clean.get_extension().to_lower() in SFX_EXTENSIONS and not path in found:
			found.append(path)
	var default_track := default_path if found.has(default_path) else ""
	found.erase(default_path)
	found.sort_custom(func(a: String, b: String) -> bool: return a.get_file().to_lower() < b.get_file().to_lower())
	if default_track != "":
		found.push_front(default_track)
	return found


# --- Musica narrativa: assets/audio/cutscenes/<nome>.ogg|mp3|wav (cartella dati storica) ---
const STORY_MUSIC_DIR := "res://assets/audio/cutscenes/"
# Titolo del brano narrativo in corso: lo mostra il pannello dell'HUD
static var now_playing := ""


static func resolve_story_radio_track(track: String) -> String:
	if track.is_empty() or track.get_file() != track:
		return ""
	# Prima la cartella della playlist radio, poi quella delle musiche narrative.
	for folder: String in [RADIO_DIR, STORY_MUSIC_DIR]:
		var found := _find_in_folder(folder, track.to_lower())
		if found != "":
			return found
		for extension in SFX_EXTENSIONS:
			var candidate := folder.path_join(track + "." + extension)
			if ResourceLoader.exists(candidate):
				return candidate
	return ""
