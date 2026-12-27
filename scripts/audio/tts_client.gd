extends Node

## Sintesi vocale con ElevenLabs (REST, nessuna libreria esterna).
##
## Configurazione (la chiave NON va mai messa nel repo):
##   - variabile d'ambiente ELEVENLABS_API_KEY, oppure
##   - file user://tts.cfg con [elevenlabs] api_key="..." voice_id="..." model_id="..."
## Uso:  var stream: AudioStream = await TTS.synthesize("ciao")   # null se fallisce
##       TTS.speak("ciao", "ID_VOCE")                              # sintetizza e riproduce
## Le frasi gia' generate restano in cache su disco: ogni testo costa una sola chiamata.

signal speech_ready(text: String, stream: AudioStream)
signal speech_failed(text: String, reason: String)

const API_URL := "https://api.elevenlabs.io/v1/text-to-speech/%s?output_format=mp3_44100_128"
const CONFIG_PATH := "user://tts.cfg"
const CACHE_DIR := "user://tts_cache/"
const DEFAULT_MODEL := "eleven_multilingual_v2"
const MAX_TEXT_LENGTH := 800     # limite di sicurezza per non bruciare crediti
const TIMEOUT_SECONDS := 20.0

var api_key := ""
var voice_id := ""
var model_id := DEFAULT_MODEL
var _player: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	_load_config()
	_player = AudioStreamPlayer.new()
	_player.bus = GameSettings.BUS_SFX
	add_child(_player)


func is_configured() -> bool:
	return not api_key.is_empty() and not voice_id.is_empty()


func _load_config() -> void:
	api_key = OS.get_environment("ELEVENLABS_API_KEY")
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		if api_key.is_empty():
			api_key = str(cfg.get_value("elevenlabs", "api_key", ""))
		voice_id = str(cfg.get_value("elevenlabs", "voice_id", ""))
		model_id = str(cfg.get_value("elevenlabs", "model_id", DEFAULT_MODEL))


## Restituisce l'AudioStream della frase (da cache o da ElevenLabs), oppure null.
func synthesize(text: String, voice: String = "") -> AudioStream:
	text = text.strip_edges()
	var use_voice := voice if not voice.is_empty() else voice_id
	if text.is_empty() or text.length() > MAX_TEXT_LENGTH:
		speech_failed.emit(text, "testo vuoto o troppo lungo")
		return null
	var cache_file := CACHE_DIR + (use_voice + "|" + model_id + "|" + text).md5_text() + ".mp3"
	if FileAccess.file_exists(cache_file):
		var cached := _mp3_from_bytes(FileAccess.get_file_as_bytes(cache_file))
		if cached != null:
			speech_ready.emit(text, cached)
			return cached
	if not (is_configured() or (not api_key.is_empty() and not voice.is_empty())):
		speech_failed.emit(text, "ElevenLabs non configurato (chiave o voice_id mancanti)")
		return null

	var http := HTTPRequest.new()
	http.timeout = TIMEOUT_SECONDS
	add_child(http)
	var body := JSON.stringify({
		"text": text,
		"model_id": model_id,
		"voice_settings": {"stability": 0.45, "similarity_boost": 0.8}
	})
	var headers := PackedStringArray([
		"xi-api-key: " + api_key,
		"Content-Type: application/json",
		"Accept: audio/mpeg"
	])
	var err := http.request(API_URL % use_voice.uri_encode(), headers, HTTPClient.METHOD_POST, body)
	if err != OK:
		http.queue_free()
		speech_failed.emit(text, "richiesta non inviata (errore %d)" % err)
		return null
	var result: Array = await http.request_completed
	http.queue_free()
	var code: int = result[1]
	var bytes: PackedByteArray = result[3]
	if int(result[0]) != HTTPRequest.RESULT_SUCCESS or code != 200:
		speech_failed.emit(text, "ElevenLabs ha risposto con errore (HTTP %d)" % code)
		return null
	var stream := _mp3_from_bytes(bytes)
	if stream == null:
		speech_failed.emit(text, "audio ricevuto non valido")
		return null
	var file := FileAccess.open(cache_file, FileAccess.WRITE)
	if file != null:
		file.store_buffer(bytes)
		file.close()
	speech_ready.emit(text, stream)
	return stream


## Sintetizza e riproduce subito (interrompe la frase precedente).
func speak(text: String, voice: String = "") -> void:
	var stream := await synthesize(text, voice)
	if stream == null or not is_instance_valid(_player):
		return
	_player.stop()
	_player.stream = stream
	_player.play()


func stop() -> void:
	if is_instance_valid(_player):
		_player.stop()


func _mp3_from_bytes(bytes: PackedByteArray) -> AudioStreamMP3:
	if bytes.size() < 128:
		return null
	var mp3 := AudioStreamMP3.new()
	mp3.data = bytes
	return mp3 if mp3.get_length() > 0.0 else null
