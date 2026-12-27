class_name GamePaths
extends RefCounted

# Tutti i percorsi di scene e audio usati dal codice, in un posto solo.
# Se sposti un file, cambi la riga qui e non devi cercare nel codice.
# La musica di gameplay passa dal RadioPlayer; i menu possono avere un brano dedicato.

# Scene
# Tutte le vecchie mappe (città, sanatorio, test, stadio, ospedale, catacombe)
# sono state rimosse: l'unica scena di gioco è main.tscn.
const SCENE_CITY := "res://scenes/main.tscn"
const SCENE_MAIN := SCENE_CITY
const SCENE_SANATORIO := SCENE_MAIN
# Asset usati da codice: percorsi in un posto solo (audit: niente path hardcoded).
const VFX_BLOOD_SPLAT := "res://assets/effects/vefects/Free Blood VFX/VFX/Particles/Once/VFX_Splat_01_Floor_Once.tscn"
const TEX_EVOCA_HEAD := "res://assets/packs/zio/hitlerhead_colspec-2.png"
const SCENE_START_MENU := "res://scenes/menus/start_menu.tscn"
const SCENE_TEST_MAP := SCENE_MAIN   # vecchia mappa di test rimossa: reset = ricarica main
const SCENE_STADIUM := SCENE_MAIN    # vecchio stadio rimosso
# Menu terminale (da "opra test"): boot -> menu -> pausa/game over, un solo guscio.
const SCENE_BOOT_TERMINAL := "res://scenes/menus/boot_terminal.tscn"
const SCENE_TERMINAL_MENU := "res://scenes/menus/terminal_menu.tscn"
const SCENE_TERMINAL_PAUSE := "res://scenes/menus/terminal_pause.tscn"
const SCENE_TERMINAL_GAME_OVER := "res://scenes/menus/terminal_game_over.tscn"
const SCENE_GAME_OVER := "res://scenes/menus/game_over.tscn"
const SCENE_SETTINGS := "res://scenes/menus/settings_menu.tscn"
const SCENE_MISSIONS := "res://scenes/menus/missions_panel.tscn"
const SCENE_BULLET := "res://scenes/weapons/bullet.tscn"

# Effetti sonori
const SFX_SHOOT := "res://assets/audio/interfaccia/coddi.mp3"
const SFX_DRINK := "res://assets/audio/interfaccia/tennents.wav"
const SFX_NPC := "res://assets/audio/interfaccia/npc.wav"
const SFX_MISSION_COMPLETE := "res://assets/audio/interfaccia/dino-missione.wav"

# Meccanica "gola di muco": effetti veri da mettere nelle cartelle mucus/
# (se mancano, il codice usa fallback procedurali). Vedi i README nelle cartelle.
const SFX_MUCUS_CHARGE := "res://assets/audio/interfaccia/mucus/charge.wav"
const SFX_MUCUS_SPIT := "res://assets/audio/interfaccia/spit.mp3"
const SFX_MUCUS_SPLAT := "res://assets/audio/interfaccia/mucus/splat.wav"
const SCENE_MUCUS_PROJECTILE := "res://assets/effects/mucus/mucus_projectile.tscn"
const TEX_MUCUS_SPLAT := "res://assets/effects/mucus/mucus_splat.png"
# Suono del tuffo (barra «S'AFFUNNA'!!!»): file utente affunnu.mp3 nel drop-in.
const SFX_DIVE := "res://assets/audio/interfaccia/affunnu.mp3"

# Nuovi effetti (file da registrare nella cartella indicata)
const SFX_CASH_FAIL := "res://assets/audio/interfaccia/cash_fail.wav"
const SFX_SMOKE := "res://assets/audio/interfaccia/smoke.wav"
const SFX_PHONE_OPEN := "res://assets/audio/interfaccia/phone_open.wav"
const SFX_PHONE_TAP := "res://assets/audio/interfaccia/phone_tap.wav"
const SFX_PHONE_CLOSE := "res://assets/audio/interfaccia/phone_close.wav"
const SFX_CASH_SPEND := "res://assets/audio/interfaccia/cash_spend.wav"
# Telefonata di Totò all'inizio della storia. Se il file ha un'altra estensione
# (.ogg/.mp3) resolve_sfx lo trova lo stesso.
const SFX_PHONE_CALL_TOTO := "res://assets/audio/interfaccia/telefonata_toto.wav"


# --- Caricamento robusto degli effetti sonori ---
# Se il percorso esatto non esiste prova le altre estensioni (.wav .ogg .mp3) e
# poi cerca nella cartella un file con lo stesso nome ignorando maiuscole/minuscole.
# Cosi' non importa se il file e' stato salvato come .mp3 invece di .wav.
const SFX_DIR := "res://assets/audio/interfaccia/"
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
const VOICE_ALDO_DIR := "res://assets/audio/voci/aldo_bellanca/"
const VOICE_ROGER_DIR := "res://assets/audio/voci/roger_waters/"
const VOICE_LUCIO_DIR := "res://assets/audio/voci/lucio_corsi/"   # facoltativa: se vuota, nessuna voce
const VOICE_TURIDDU_DIR := "res://assets/audio/voci/turiddu_scanzu/"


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
const BASTEMII_DIR := "res://assets/audio/bastemii/"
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
const STORY_MUSIC_DIR := "res://assets/audio/radio/"   # cutscenes/ non esiste piu': le musiche narrative stanno nella radio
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


# I .wav non hanno il loop di default: ne restituisce una copia con il loop
# attivo sull'intera traccia (unica implementazione per musica e radio).
static func with_loop(track: AudioStream) -> AudioStream:
	if track is AudioStreamWAV:
		var wav := track.duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
		return wav
	if track is AudioStreamOggVorbis:
		var ogg := track.duplicate() as AudioStreamOggVorbis
		ogg.loop = true
		return ogg
	if track is AudioStreamMP3:
		var mp3 := track.duplicate() as AudioStreamMP3
		mp3.loop = true
		return mp3
	return track
